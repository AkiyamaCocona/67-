extends RefCounted

## 局域网 UDP 广播发现。
## 经典房主向 255.255.255.255:27016 广播、客机监听同端口；
## 酒馆经济房间（S19）用 27018 + mode_tag 过滤双保险隔离。
## 同机双实例时广播端口可能冲突，测试保留手动 IP 入口。

const MAGIC := "ZQ67D"
const DISCOVERY_PORT := 27016
const BROADCAST_INTERVAL := 1.0
const ROOM_EXPIRE_SEC := 3.0
const LanBackend := preload("res://autoload/net/lan_backend.gd")

## 由 LanFlow 按当前房间/浏览模式配置；缺省兼容经典 LAN。
var discovery_port: int = DISCOVERY_PORT
var expected_mode_tag: String = LanBackend.STANDARD_MODE_TAG

var _udp: PacketPeerUDP = null
var _broadcasting := false
var _listening := false
var _room_info: Dictionary = {}
var _broadcast_timer := 0.0
var _now := 0.0
var _rooms: Dictionary = {}


func configure(port: int, mode_tag: String) -> void:
	discovery_port = port
	expected_mode_tag = mode_tag


func start_broadcast(info: Dictionary) -> Error:
	stop()
	_udp = PacketPeerUDP.new()
	_udp.set_broadcast_enabled(true)
	var error := _udp.set_dest_address("255.255.255.255", discovery_port)
	if error != OK:
		stop()
		return error
	_broadcasting = true
	_room_info = info.duplicate(true)
	_broadcast_timer = BROADCAST_INTERVAL
	return OK


func update_room_info(info: Dictionary) -> void:
	_room_info = info.duplicate(true)


func start_listen() -> Error:
	stop()
	_udp = PacketPeerUDP.new()
	var error := _udp.bind(discovery_port, "0.0.0.0")
	if error != OK:
		stop()
		return error
	_listening = true
	_broadcast_timer = 0.0
	_now = 0.0
	_rooms.clear()
	return OK


func stop() -> void:
	if _udp != null:
		_udp.close()
	_udp = null
	_broadcasting = false
	_listening = false
	_room_info.clear()
	_rooms.clear()
	_broadcast_timer = 0.0


func stop_broadcast() -> void:
	if _broadcasting:
		stop()


func stop_listen() -> void:
	if _listening:
		stop()


func is_broadcasting() -> bool:
	return _broadcasting


func is_listening() -> bool:
	return _listening


func tick(delta: float) -> void:
	if _udp == null:
		return

	if _broadcasting:
		_broadcast_timer += delta
		if _broadcast_timer >= BROADCAST_INTERVAL:
			_broadcast_timer = 0.0
			_send_broadcast()

	if _listening:
		_now += delta
		_read_packets()
		_prune_rooms()


func get_rooms() -> Array:
	var result: Array = []
	for key in _rooms:
		var room: Dictionary = (_rooms[key] as Dictionary).duplicate(true)
		# 双保险 ①：读取时再按当前 mode_tag 过滤，切换浏览模式也即时生效。
		if str(room.get("mode_tag", LanBackend.STANDARD_MODE_TAG)) != expected_mode_tag:
			continue
		room.erase("last_seen")
		result.append(room)
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("room_name", "")) < str(b.get("room_name", ""))
	)
	return result


func get_room_count() -> int:
	return _rooms.size()


func _send_broadcast() -> void:
	if _udp == null or _room_info.is_empty():
		return
	var payload := _room_info.duplicate(true)
	payload["magic"] = MAGIC
	_udp.put_packet(JSON.stringify(payload).to_utf8_buffer())


func _read_packets() -> void:
	while _udp.get_available_packet_count() > 0:
		var packet := _udp.get_packet()
		var source_ip := _udp.get_packet_ip()
		var parsed: Variant = JSON.parse_string(packet.get_string_from_utf8())
		if typeof(parsed) != TYPE_DICTIONARY:
			continue
		var data: Dictionary = parsed
		if str(data.get("magic", "")) != MAGIC:
			continue
		# 双保险 ①：发现列表按 mode_tag 过滤；无 mode_tag 的旧广播视为 standard_lan。
		if str(data.get("mode_tag", LanBackend.STANDARD_MODE_TAG)) != expected_mode_tag:
			continue
		data["ip"] = source_ip
		data["last_seen"] = _now
		var game_port := int(data.get("game_port", 27015))
		var key := "%s:%d" % [source_ip, game_port]
		_rooms[key] = data


func _prune_rooms() -> void:
	var expired: Array = []
	for key in _rooms:
		var room: Dictionary = _rooms[key]
		if _now - float(room.get("last_seen", 0.0)) > ROOM_EXPIRE_SEC:
			expired.append(key)
	for key in expired:
		_rooms.erase(key)
