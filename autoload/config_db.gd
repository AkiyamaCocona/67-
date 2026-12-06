extends Node

## 数据加载与校验服务。
## 只负责读 data/、校验结构/引用，并把只读字典暴露给上层。
## 玩法规则不写在这里。

const DATA_ROOT := "res://data"

var manifest: Dictionary = {}
var pieces: Dictionary = {}
var heroes: Dictionary = {}
var abilities: Dictionary = {}
var statuses: Dictionary = {}
var factions: Dictionary = {}
var shop_pools: Dictionary = {}
var economies: Dictionary = {}
var boards: Dictionary = {}
var matches: Dictionary = {}

var errors: Array[String] = []
var loaded := false
var content_hash := ""


func _ready() -> void:
	load_all()


func load_all() -> bool:
	_reset()
	manifest = _load_json(DATA_ROOT.path_join("manifest.json"))
	if manifest.is_empty():
		_error("manifest.json missing or invalid")

	_load_dir("pieces", pieces)
	_load_dir("heroes", heroes)
	_load_dir("abilities", abilities)
	_load_dir("statuses", statuses)
	_load_dir("factions", factions)
	_load_dir("shop_pools", shop_pools)
	_load_dir("economy", economies)
	_load_dir("boards", boards)
	_load_dir("match", matches)

	_validate()
	content_hash = _compute_content_hash()
	loaded = errors.is_empty()
	if not loaded:
		for message in errors:
			push_error("[ConfigDB] " + message)
	return loaded


func get_piece(id: String) -> Dictionary:
	return pieces.get(id, {})


func get_hero(id: String) -> Dictionary:
	return heroes.get(id, {})


func get_ability(id: String) -> Dictionary:
	return abilities.get(id, {})


func get_status(id: String) -> Dictionary:
	return statuses.get(id, {})


func get_economy(id: String) -> Dictionary:
	return economies.get(id, {})


func get_board(id: String) -> Dictionary:
	return boards.get(id, {})


func get_shop_pool(id: String) -> Dictionary:
	return shop_pools.get(id, {})


func get_match(id := "standard_match") -> Dictionary:
	return matches.get(id, {})


func _reset() -> void:
	manifest.clear()
	pieces.clear()
	heroes.clear()
	abilities.clear()
	statuses.clear()
	factions.clear()
	shop_pools.clear()
	economies.clear()
	boards.clear()
	matches.clear()
	errors.clear()
	content_hash = ""
	loaded = false


func _load_dir(subdir: String, target: Dictionary) -> void:
	var path := DATA_ROOT.path_join(subdir)
	var dir := DirAccess.open(path)
	if dir == null:
		_error("missing data dir: " + path)
		return
	dir.list_dir_end()
	_walk(path, target)


func _walk(path: String, target: Dictionary) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if entry.begins_with("."):
			entry = dir.get_next()
			continue

		var full_path := path.path_join(entry)
		if dir.current_is_dir():
			_walk(full_path, target)
		elif entry.ends_with(".json"):
			var data := _load_json(full_path)
			if data.is_empty():
				entry = dir.get_next()
				continue

			var id := str(data.get("id", ""))
			if id == "":
				_error("%s: missing id" % full_path)
			elif target.has(id):
				_error("%s: duplicate id '%s'" % [full_path, id])
			else:
				target[id] = data
		entry = dir.get_next()
	dir.list_dir_end()


func _load_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		_error("missing file: " + path)
		return {}

	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		_error("cannot open: " + path)
		return {}

	var text := file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		_error("%s: JSON root must be an object" % path)
		return {}
	return parsed


func _validate() -> void:
	if manifest.is_empty():
		return

	for id in pieces:
		_validate_piece(id, pieces[id])

	for id in heroes:
		_validate_hero(id, heroes[id])

	for pool_id in shop_pools:
		_validate_shop_pool(pool_id, shop_pools[pool_id])

	for match_id in matches:
		_validate_match(match_id, matches[match_id])

	for id in abilities:
		if _contains_revive(abilities[id]):
			_error("ability '%s': revive is disabled in v0.5" % id)

	for id in statuses:
		if _contains_revive(statuses[id]):
			_error("status '%s': revive is disabled in v0.5" % id)


func _validate_piece(id: String, data: Dictionary) -> void:
	var label := "piece '%s'" % id
	_require(data, ["name_key", "faction", "class", "rarity", "cost", "stats", "abilities"], label)
	_validate_stats(data, label)

	var faction_id := str(data.get("faction", ""))
	if not factions.has(faction_id):
		_error("%s: unknown faction '%s'" % [label, faction_id])

	var ability_list: Array = data.get("abilities", [])
	if ability_list.is_empty():
		_error("%s: abilities must not be empty" % label)
	for ability_id in ability_list:
		if not abilities.has(str(ability_id)):
			_error("%s: unknown ability '%s'" % [label, str(ability_id)])


func _validate_hero(id: String, data: Dictionary) -> void:
	var label := "hero '%s'" % id
	_validate_piece(id, data)
	if bool(data.get("is_hero", false)) != true:
		_error("%s: is_hero must be true" % label)
	if int(data.get("cost", -1)) != 0:
		_error("%s: cost must be 0" % label)
	var flags: Dictionary = data.get("flags", {})
	if bool(flags.get("shop_eligible", true)) != false:
		_error("%s: flags.shop_eligible must be false" % label)


func _validate_stats(data: Dictionary, label: String) -> void:
	var stats: Dictionary = data.get("stats", {})
	for key in ["hp", "atk", "def", "res", "spd", "mov", "rng"]:
		if not stats.has(key):
			_error("%s: missing stats.%s" % [label, key])


func _validate_shop_pool(id: String, data: Dictionary) -> void:
	var label := "shop_pool '%s'" % id
	_require(data, ["slots", "refresh_cost", "rarity_odds", "entries"], label)
	var entries: Array = data.get("entries", [])
	if entries.is_empty():
		_error("%s: entries must not be empty" % label)
	for entry in entries:
		var piece_id := str(entry.get("piece_id", ""))
		if not pieces.has(piece_id):
			_error("%s: unknown piece '%s'" % [label, piece_id])
		if heroes.has(piece_id):
			_error("%s: hero '%s' must not appear in shop" % [label, piece_id])


func _validate_match(id: String, data: Dictionary) -> void:
	var label := "match '%s'" % id
	_require(data, ["first_side", "heroes", "board_id", "economy_id", "shop_pool_id"], label)

	var hero_map: Dictionary = data.get("heroes", {})
	for side in ["player", "enemy"]:
		var hero_id := str(hero_map.get(side, ""))
		if not heroes.has(hero_id):
			_error("%s: unknown %s hero '%s'" % [label, side, hero_id])

	if not boards.has(str(data.get("board_id", ""))):
		_error("%s: unknown board '%s'" % [label, str(data.get("board_id", ""))])
	if not economies.has(str(data.get("economy_id", ""))):
		_error("%s: unknown economy '%s'" % [label, str(data.get("economy_id", ""))])
	if not shop_pools.has(str(data.get("shop_pool_id", ""))):
		_error("%s: unknown shop_pool '%s'" % [label, str(data.get("shop_pool_id", ""))])

	if data.has("max_rounds") and int(data.get("max_rounds", 0)) < 1:
		_error("%s: max_rounds must be >= 1" % label)


func _require(data: Dictionary, fields: Array, label: String) -> void:
	for field in fields:
		if not data.has(field):
			_error("%s: missing field '%s'" % [label, str(field)])


func _contains_revive(value: Variant) -> bool:
	if typeof(value) == TYPE_DICTIONARY:
		if str(value.get("type", "")) == "revive":
			return true
		for key in value:
			if _contains_revive(value[key]):
				return true
	elif typeof(value) == TYPE_ARRAY:
		for item in value:
			if _contains_revive(item):
				return true
	return false


func _compute_content_hash() -> String:
	var files: Array[String] = []
	_collect_json_files(DATA_ROOT, files)
	files.sort()

	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	for path in files:
		var relative := path.trim_prefix(DATA_ROOT + "/")
		if relative.begins_with("localization/"):
			continue
		context.update(relative.to_utf8_buffer())
		context.update(FileAccess.get_file_as_bytes(path))
	return context.finish().hex_encode()


func _collect_json_files(path: String, target: Array[String]) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if entry.begins_with("."):
			entry = dir.get_next()
			continue

		var full_path := path.path_join(entry)
		if dir.current_is_dir():
			if entry != "localization":
				_collect_json_files(full_path, target)
		elif entry.ends_with(".json"):
			target.append(full_path)
		entry = dir.get_next()
	dir.list_dir_end()


func _error(message: String) -> void:
	errors.append(message)
