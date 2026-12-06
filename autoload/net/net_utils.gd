extends RefCounted

## 联机通用小工具：内容哈希、本机 UID、匹配 ID/种子、昵称清洗。


static func content_hash(node: Node) -> String:
	var config_db := node.get_node_or_null("/root/ConfigDB")
	if config_db == null:
		return ""
	return str(config_db.content_hash)


static func local_uid(api: MultiplayerAPI) -> String:
	if Engine.has_singleton("Steam"):
		var steam := Engine.get_singleton("Steam")
		if steam != null:
			return str(steam.call("getSteamID"))
	return "local_%d" % api.get_unique_id()


static func new_match_id(prefix: String) -> String:
	return "%s_%d" % [prefix, int(Time.get_unix_time_from_system())]


static func new_seed() -> int:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return rng.randi()


static func sanitize_name(value: String) -> String:
	var cleaned := value.strip_edges().replace("\n", " ").replace("\r", " ")
	if cleaned.length() > 16:
		cleaned = cleaned.substr(0, 16)
	return cleaned
