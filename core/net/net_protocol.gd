extends RefCounted

## 联机协议：纯数据编码/校验，不依赖节点、RPC、文件 IO。
## 包格式：magic(4) + protocol_version(u16) + type(u8) + body_length(u32) + body(var_to_bytes)

const MAGIC := "ZQ67"
## v4（S19 酒馆经济局域网入口）：仅提升版本号；消息枚举、命令、快照契约不变。
const VERSION := 4
const HEADER_SIZE := 11
const MAX_PACKET_SIZE := 256 * 1024

enum Message {
	HELLO = 1,
	WELCOME = 2,
	LOBBY_STATE = 3,
	READY = 4,
	START = 5,
	ERROR = 6,
	LEAVE = 7,
	PING = 8,
	PONG = 9,
	MATCH_COMMAND = 10,
	MATCH_SNAPSHOT = 11,
	REMATCH = 12,
}

enum ErrorCode {
	OK = 0,
	VERSION_MISMATCH = 1,
	CONTENT_MISMATCH = 2,
	ROOM_FULL = 3,
	INVALID_MESSAGE = 4,
	NOT_HOST = 5,
	NOT_READY = 6,
	NOT_ENOUGH_PLAYERS = 7,
	PROTOCOL_ERROR = 8,
	MESSAGE_TOO_LARGE = 9,
	CONNECTION_FAILED = 10,
	NOT_YOUR_TURN = 11,
	UNKNOWN = 99,
}


static func pack_message(type: int, body: Dictionary) -> PackedByteArray:
	var body_bytes := var_to_bytes(body)
	if body_bytes.size() > MAX_PACKET_SIZE:
		return PackedByteArray()

	var out := PackedByteArray()
	out.resize(HEADER_SIZE)
	var magic_bytes := MAGIC.to_utf8_buffer()
	for i in magic_bytes.size():
		out[i] = magic_bytes[i]
	out.encode_u16(4, VERSION)
	out.encode_u8(6, type)
	out.encode_u32(7, body_bytes.size())
	out.append_array(body_bytes)
	return out


static func unpack_message(data: PackedByteArray) -> Dictionary:
	if data.size() < HEADER_SIZE:
		return _error(ErrorCode.PROTOCOL_ERROR, "packet too short")

	if data.slice(0, 4).get_string_from_utf8() != MAGIC:
		return _error(ErrorCode.PROTOCOL_ERROR, "bad magic")

	var version := data.decode_u16(4)
	var type := data.decode_u8(6)
	var body_length := data.decode_u32(7)

	if version != VERSION:
		return {
			"ok": false,
			"code": ErrorCode.VERSION_MISMATCH,
			"message": "protocol version mismatch",
			"version": version,
			"type": type,
		}

	if body_length > MAX_PACKET_SIZE:
		return _error(ErrorCode.MESSAGE_TOO_LARGE, "packet body too large")
	if data.size() != HEADER_SIZE + body_length:
		return _error(ErrorCode.PROTOCOL_ERROR, "packet length mismatch")

	var body: Variant = bytes_to_var(data.slice(HEADER_SIZE))
	if typeof(body) != TYPE_DICTIONARY:
		return _error(ErrorCode.PROTOCOL_ERROR, "packet body must be a dictionary")

	return {
		"ok": true,
		"code": ErrorCode.OK,
		"type": type,
		"body": body,
		"version": version,
	}


static func message_name(type: int) -> String:
	match type:
		Message.HELLO:
			return "HELLO"
		Message.WELCOME:
			return "WELCOME"
		Message.LOBBY_STATE:
			return "LOBBY_STATE"
		Message.READY:
			return "READY"
		Message.START:
			return "START"
		Message.ERROR:
			return "ERROR"
		Message.LEAVE:
			return "LEAVE"
		Message.PING:
			return "PING"
		Message.PONG:
			return "PONG"
		Message.MATCH_COMMAND:
			return "MATCH_COMMAND"
		Message.MATCH_SNAPSHOT:
			return "MATCH_SNAPSHOT"
		Message.REMATCH:
			return "REMATCH"
		_:
			return "UNKNOWN"


static func _error(code: int, message: String) -> Dictionary:
	return {"ok": false, "code": code, "message": message}
