extends TestCase

const Protocol := preload("res://core/net/net_protocol.gd")


func test_roundtrip_hello() -> void:
	var packed := Protocol.pack_message(Protocol.Message.HELLO, {
		"player_name": "棋手",
		"protocol": Protocol.VERSION,
	})
	assert_gt(packed.size(), Protocol.HEADER_SIZE, "packet should have a body")

	var result := Protocol.unpack_message(packed)
	assert_true(bool(result.get("ok", false)), "packet should decode")
	assert_eq(int(result.get("type", 0)), Protocol.Message.HELLO, "message type")
	var body: Dictionary = result.get("body", {})
	assert_eq(str(body.get("player_name", "")), "棋手", "UTF-8 payload")
	assert_eq(int(body.get("protocol", 0)), Protocol.VERSION, "protocol field")


func test_bad_magic_rejected() -> void:
	var packed := Protocol.pack_message(Protocol.Message.PING, {})
	packed[0] = 0
	var result := Protocol.unpack_message(packed)
	assert_false(bool(result.get("ok", true)), "bad magic must fail")
	assert_eq(int(result.get("code", 0)), Protocol.ErrorCode.PROTOCOL_ERROR, "error code")


func test_version_mismatch_rejected() -> void:
	assert_eq(int(Protocol.VERSION), 4, "protocol VERSION is 4")
	var packed := Protocol.pack_message(Protocol.Message.WELCOME, {"side": "enemy"})
	packed.encode_u16(4, Protocol.VERSION + 1)
	var result := Protocol.unpack_message(packed)
	assert_false(bool(result.get("ok", true)), "version mismatch must fail")
	assert_eq(int(result.get("code", 0)), Protocol.ErrorCode.VERSION_MISMATCH, "error code")
	assert_eq(int(result.get("type", 0)), Protocol.Message.WELCOME, "type survives version error")
	packed.encode_u16(4, 3)
	var old := Protocol.unpack_message(packed)
	assert_false(bool(old.get("ok", true)), "legacy version 3 must fail")
	assert_eq(int(old.get("code", 0)), Protocol.ErrorCode.VERSION_MISMATCH, "legacy mismatch code")


func test_length_mismatch_rejected() -> void:
	var packed := Protocol.pack_message(Protocol.Message.PING, {"x": 1})
	packed.encode_u32(7, 9999)
	var result := Protocol.unpack_message(packed)
	assert_false(bool(result.get("ok", true)), "length mismatch must fail")


func test_short_packet_rejected() -> void:
	var result := Protocol.unpack_message(PackedByteArray([90, 81]))
	assert_false(bool(result.get("ok", true)), "short packet must fail")


func test_oversize_body_rejected() -> void:
	var packed := Protocol.pack_message(Protocol.Message.HELLO, {
		"blob": "x".repeat(Protocol.MAX_PACKET_SIZE + 1),
	})
	assert_eq(packed.size(), 0, "oversize body must not pack")


func test_message_names() -> void:
	assert_eq(Protocol.message_name(Protocol.Message.HELLO), "HELLO", "hello name")
	assert_eq(Protocol.message_name(Protocol.Message.MATCH_COMMAND), "MATCH_COMMAND", "command name")
	assert_eq(Protocol.message_name(Protocol.Message.MATCH_SNAPSHOT), "MATCH_SNAPSHOT", "snapshot name")
	assert_eq(Protocol.message_name(Protocol.Message.REMATCH), "REMATCH", "rematch name")
	assert_eq(Protocol.message_name(999), "UNKNOWN", "unknown name")


func test_rematch_message_roundtrip() -> void:
	var packed := Protocol.pack_message(Protocol.Message.REMATCH, {
		"action": "start",
		"seed": 123456,
	})
	var result := Protocol.unpack_message(packed)
	assert_true(bool(result.get("ok", false)), "rematch roundtrip")
	var body: Dictionary = result.get("body", {})
	assert_eq(str(body.get("action", "")), "start", "rematch action")
	assert_eq(int(body.get("seed", 0)), 123456, "rematch seed")


func test_match_messages_roundtrip() -> void:
	var packed := Protocol.pack_message(Protocol.Message.MATCH_COMMAND, {
		"command": "end_turn",
		"payload": {},
	})
	var result := Protocol.unpack_message(packed)
	assert_true(bool(result.get("ok", false)), "command roundtrip")
	assert_eq(str(result.get("body", {}).get("command", "")), "end_turn", "command body")
