extends RefCounted

## 联机大厅的纯状态：成员、房主、准备状态、满员判断。
## 不碰节点、网络、UI；房主和客机都可用同一份结构。

const PROTOCOL := preload("res://core/net/net_protocol.gd")
const MAX_PLAYERS := 2

var host_peer_id := 0
var players: Array = []


func reset() -> void:
	host_peer_id = 0
	players.clear()


func setup_host(peer_id: int, display_name: String) -> void:
	reset()
	host_peer_id = peer_id
	players.append({
		"id": peer_id,
		"name": display_name,
		"is_host": true,
		"ready": false,
	})


func add_player(peer_id: int, display_name: String, is_host := false) -> Dictionary:
	if peer_id <= 0:
		return {"ok": false, "code": PROTOCOL.ErrorCode.INVALID_MESSAGE}
	if has_player(peer_id):
		return update_player_name(peer_id, display_name)
	if players.size() >= MAX_PLAYERS:
		return {"ok": false, "code": PROTOCOL.ErrorCode.ROOM_FULL}

	players.append({
		"id": peer_id,
		"name": display_name,
		"is_host": is_host,
		"ready": false,
	})
	if is_host:
		host_peer_id = peer_id
	return {"ok": true, "code": PROTOCOL.ErrorCode.OK}


func update_player_name(peer_id: int, display_name: String) -> Dictionary:
	for player in players:
		if int(player.get("id", 0)) == peer_id:
			player["name"] = display_name
			return {"ok": true, "code": PROTOCOL.ErrorCode.OK}
	return {"ok": false, "code": PROTOCOL.ErrorCode.INVALID_MESSAGE}


func remove_player(peer_id: int) -> void:
	for i in range(players.size() - 1, -1, -1):
		if int(players[i].get("id", 0)) == peer_id:
			players.remove_at(i)
	if host_peer_id == peer_id:
		host_peer_id = 0


func has_player(peer_id: int) -> bool:
	return not get_player(peer_id).is_empty()


func get_player(peer_id: int) -> Dictionary:
	for player in players:
		if int(player.get("id", 0)) == peer_id:
			return player
	return {}


func get_host() -> Dictionary:
	return get_player(host_peer_id)


func set_ready(peer_id: int, ready: bool) -> bool:
	for player in players:
		if int(player.get("id", 0)) == peer_id:
			player["ready"] = ready
			return true
	return false


func is_ready(peer_id: int) -> bool:
	var player := get_player(peer_id)
	return bool(player.get("ready", false))


func is_host(peer_id: int) -> bool:
	return peer_id == host_peer_id


func is_full() -> bool:
	return players.size() >= MAX_PLAYERS


func all_ready() -> bool:
	if players.size() < MAX_PLAYERS:
		return false
	for player in players:
		if not bool(player.get("ready", false)):
			return false
	return true


func to_dict() -> Dictionary:
	var out_players: Array = []
	for player in players:
		out_players.append({
			"id": int(player.get("id", 0)),
			"name": str(player.get("name", "")),
			"is_host": bool(player.get("is_host", false)),
			"ready": bool(player.get("ready", false)),
		})
	return {
		"host_peer_id": host_peer_id,
		"players": out_players,
		"max_players": MAX_PLAYERS,
		"both_ready": all_ready(),
	}


func apply_dict(data: Dictionary) -> void:
	reset()
	host_peer_id = int(data.get("host_peer_id", 0))
	var raw_players: Array = data.get("players", [])
	for raw in raw_players:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		players.append({
			"id": int(raw.get("id", 0)),
			"name": str(raw.get("name", "")),
			"is_host": bool(raw.get("is_host", false)),
			"ready": bool(raw.get("ready", false)),
		})
