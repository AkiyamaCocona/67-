extends Node

## 数据加载与校验服务。
## 只负责读 data/、校验结构/引用，并把只读字典暴露给上层。
## 玩法规则不写在这里。

const DATA_ROOT := "res://data"
const ActionRulesScript := preload("res://core/rules/action_rules.gd")
const ImmobilizeRulesScript := preload("res://core/rules/immobilize_rules.gd")
const FatianRulesDataScript := preload("res://core/rules/fatian_rules_data.gd")
const ShenwaiRulesDataScript := preload("res://core/rules/shenwai_rules_data.gd")
const CoinFlipRulesDataScript := preload("res://core/rules/coin_flip_rules_data.gd")
const GoldCapBonusRulesScript := preload("res://core/rules/gold_cap_bonus_rules.gd")
const XiaoxueValidationScript := preload("res://core/validation/xiaoxue_validation.gd")
const SummonHpAuraValidationScript := preload("res://core/validation/summon_hp_aura_validation.gd")
const TurnStartHealValidationScript := preload("res://core/validation/turn_start_heal_validation.gd")
const DivineShieldEchoValidationScript := preload("res://core/validation/divine_shield_echo_validation.gd")
const ZheyuValidationScript := preload("res://core/validation/zheyu_validation.gd")

var manifest: Dictionary = {}
var pieces: Dictionary = {}
var heroes: Dictionary = {}
var abilities: Dictionary = {}
var keywords: Dictionary = {}
var statuses: Dictionary = {}
var factions: Dictionary = {}
var shop_pools: Dictionary = {}
var economies: Dictionary = {}
var boards: Dictionary = {}
var matches: Dictionary = {}
var rewards: Dictionary = {}
var treasures: Dictionary = {}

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
	_load_dir("keywords", keywords)
	_load_dir("statuses", statuses)
	_load_dir("factions", factions)
	_load_dir("shop_pools", shop_pools)
	_load_dir("economy", economies)
	_load_dir("boards", boards)
	_load_dir("match", matches)
	_load_dir("rewards", rewards)
	_load_dir("treasures", treasures)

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


func get_keyword(id: String) -> Dictionary:
	return keywords.get(id, {})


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


func get_reward(id := "chest_reward") -> Dictionary:
	return rewards.get(id, {})


func get_treasure(id: String) -> Dictionary:
	return treasures.get(id, {})


func _reset() -> void:
	manifest.clear()
	pieces.clear()
	heroes.clear()
	abilities.clear()
	keywords.clear()
	statuses.clear()
	factions.clear()
	shop_pools.clear()
	economies.clear()
	boards.clear()
	matches.clear()
	rewards.clear()
	treasures.clear()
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

	for reward_id in rewards:
		_validate_reward(reward_id, rewards[reward_id])

	for id in treasures:
		_validate_treasure(id, treasures[id])

	for id in abilities:
		if _contains_revive(abilities[id]):
			_error("ability '%s': revive is disabled in v0.5" % id)
		_validate_treasure_grants(abilities[id], "ability '%s'" % id)
		_validate_protection_shield_effects(abilities[id], "ability '%s'" % id)
		_validate_action_quota_effects(abilities[id], "ability '%s'" % id)
		_validate_immobilize_effects(abilities[id], "ability '%s'" % id)
		_validate_incoming_damage_halve_effects(abilities[id], "ability '%s'" % id)
		_validate_coin_flip_effects(abilities[id], "ability '%s'" % id)
		_validate_gold_cap_bonus_effects(abilities[id], "ability '%s'" % id)
		_validate_fatian_effects(abilities[id], "ability '%s'" % id)
		_validate_shenwai_clone_effects(abilities[id], "ability '%s'" % id)
		_validate_wall_placement_effects(abilities[id], "ability '%s'" % id)
		_validate_attack_misdirect_effects(abilities[id], "ability '%s'" % id)
		_validate_target_confusion_effects(abilities[id], "ability '%s'" % id)
		_validate_summon_unit_effects(abilities[id], "ability '%s'" % id)
		_validate_friendly_stat_buff_effects(abilities[id], "ability '%s'" % id)
		_validate_self_damage_temp_gold_effects(abilities[id], "ability '%s'" % id)
		_validate_hp_threshold_move_effects(abilities[id], "ability '%s'" % id)
		_validate_heal_unit_effects(abilities[id], "ability '%s'" % id)
		_validate_divine_shield_echo_effects(abilities[id], "ability '%s'" % id)
		_validate_zheyu_shot_effects(abilities[id], "ability '%s'" % id)
		_validate_zheyu_chase_effects(abilities[id], "ability '%s'" % id)
		_validate_zheyu_yanzhisanfen_effects(abilities[id], "ability '%s'" % id)
		_validate_description_key_by_star(abilities[id], "ability '%s'" % id)
		_validate_gold_cost_by_star(abilities[id], "ability '%s'" % id)
		_validate_enhancement_pools(abilities[id], "ability '%s'" % id)

	for id in keywords:
		_validate_keyword(id, keywords[id])

	for id in statuses:
		if _contains_revive(statuses[id]):
			_error("status '%s': revive is disabled in v0.5" % id)


func _validate_piece(id: String, data: Dictionary) -> void:
	var label := "piece '%s'" % id
	_require(data, ["name_key", "faction", "class", "rarity", "cost", "stats", "abilities"], label)
	_validate_stats(data, label)
	if data.has("sell_gold"):
		var sell_gold = data.get("sell_gold", null)
		if typeof(sell_gold) != TYPE_INT and typeof(sell_gold) != TYPE_FLOAT:
			_error("%s: sell_gold must be numeric" % label)
		elif float(sell_gold) < 0.0:
			_error("%s: sell_gold must be >= 0" % label)

	var faction_id := str(data.get("faction", ""))
	if not factions.has(faction_id):
		_error("%s: unknown faction '%s'" % [label, faction_id])

	var ability_list: Array = data.get("abilities", [])
	# 仅召唤物（如身外化身分身）允许空 abilities：它的自动行为由效果规则驱动，
	# 不进入玩家的技能栏 / 普攻命令体系。
	var flags = data.get("flags", {})
	var summon_only: bool = typeof(flags) == TYPE_DICTIONARY \
		and bool((flags as Dictionary).get("summon_only", false))
	if ability_list.is_empty() and not summon_only:
		_error("%s: abilities must not be empty" % label)
	for ability_id in ability_list:
		if not abilities.has(str(ability_id)):
			_error("%s: unknown ability '%s'" % [label, str(ability_id)])
	_validate_ability_unlocks(data, label)
	_validate_keyword_unlocks(data, label)

	# 词条（traits）是可复用的规则关键词；每个 id 必须在 data/keywords/ 有定义。
	var trait_list = data.get("traits", [])
	if typeof(trait_list) != TYPE_ARRAY:
		_error("%s: traits must be an array" % label)
		return
	for trait_id in trait_list:
		if not keywords.has(str(trait_id)):
			_error("%s: unknown trait '%s'" % [label, str(trait_id)])
	_validate_keyword_values_by_star(data, label)


## 可选字段：按星级覆盖固有词条数值，键 "1"/"2"/"3"，值为 {keyword_id: N}（N >= 1）。
func _validate_keyword_values_by_star(data: Dictionary, label: String) -> void:
	if not data.has("keyword_values_by_star"):
		return
	var raw_table = data.get("keyword_values_by_star")
	if typeof(raw_table) != TYPE_DICTIONARY:
		_error("%s: keyword_values_by_star must be an object" % label)
		return
	var table: Dictionary = raw_table
	for key in table:
		var star_text := str(key)
		if star_text != "1" and star_text != "2" and star_text != "3":
			_error("%s: keyword_values_by_star key '%s' must be 1/2/3" % [label, star_text])
			continue
		var entry = table[key]
		if typeof(entry) != TYPE_DICTIONARY:
			_error("%s: keyword_values_by_star.%s must be an object" % [label, star_text])
			continue
		for keyword_id in entry:
			var keyword_text := str(keyword_id)
			if keyword_text == "" or not keywords.has(keyword_text):
				_error(
					"%s: keyword_values_by_star.%s unknown keyword '%s'"
					% [label, star_text, keyword_text]
				)
				continue
			var value = entry[keyword_id]
			if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
				_error(
					"%s: keyword_values_by_star.%s.%s must be numeric"
					% [label, star_text, keyword_text]
				)
			elif int(value) < 1:
				_error(
					"%s: keyword_values_by_star.%s.%s must be >= 1"
					% [label, star_text, keyword_text]
				)


## 可选字段：ability_unlocks = [{ability, min_star}]（按星级解锁技能）。
## ability 非空且在 abilities 存在；min_star 整数 1..3；同一 ability 不允许重复项。
func _validate_ability_unlocks(data: Dictionary, label: String) -> void:
	if not data.has("ability_unlocks"):
		return
	var raw = data.get("ability_unlocks")
	if typeof(raw) != TYPE_ARRAY:
		_error("%s: ability_unlocks must be an array" % label)
		return
	var seen: Dictionary = {}
	for entry in raw:
		if typeof(entry) != TYPE_DICTIONARY:
			_error("%s: ability_unlocks entries must be objects" % label)
			continue
		var unlock: Dictionary = entry
		var ability_id = unlock.get("ability", null)
		if typeof(ability_id) != TYPE_STRING or str(ability_id) == "":
			_error("%s: ability_unlocks.ability must be a non-empty string" % label)
		elif not abilities.has(str(ability_id)):
			_error("%s: ability_unlocks unknown ability '%s'" % [label, str(ability_id)])
		elif seen.has(str(ability_id)):
			_error("%s: duplicate ability_unlocks ability '%s'" % [label, str(ability_id)])
		else:
			seen[str(ability_id)] = true
		var min_star = unlock.get("min_star", null)
		if typeof(min_star) != TYPE_INT and typeof(min_star) != TYPE_FLOAT:
			_error("%s: ability_unlocks.min_star must be integer 1..3" % label)
		elif float(min_star) != floor(float(min_star)) \
			or int(min_star) < 1 or int(min_star) > 3:
			_error("%s: ability_unlocks.min_star must be integer 1..3" % label)


## 安检墙放置效果（effects 中 type=wall_placement）：
## 至多 1 条；active 技能；gold_cost 0..99；action_cost 必须 "action"；
## target.selector "empty_cell" / pattern "chebyshev" / range 整数 1..7；
## wall_cells 奇数 1..5（1/3/5）；可选 wall_cells_by_star / hp_per_cell_by_star（键 1..3）；
## hp_per_cell 1..9999；max_active_per_caster 1..16；
## blocks_enemy_movement / ally_pass_through 若存在必须 bool，且当前仅支持 true
## （快照 walls[] 不携带墙移动 flags，false 暂不支持，未来格式支持后再开放）；
## 可选 description_key_by_star（键 1/2/3，值非空字符串）按星级覆盖技能描述键。
func _validate_wall_placement_effects(data: Dictionary, label: String) -> void:
	_validate_description_key_by_star(data, label)
	var raw = data.get("effects", [])
	if typeof(raw) != TYPE_ARRAY:
		return
	var count := 0
	for item in raw:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var effect: Dictionary = item
		if str(effect.get("type", "")) != "wall_placement":
			continue
		count += 1
		if count > 1:
			_error("%s: duplicate wall_placement effect" % label)
		_validate_wall_placement_fields(effect, label)
	if count == 0:
		return
	if str(data.get("type", "")) != "active":
		_error("%s: wall_placement ability must be active" % label)
	if not data.has("gold_cost"):
		_error("%s: wall_placement ability missing gold_cost" % label)
	else:
		var gold = data.get("gold_cost")
		if typeof(gold) != TYPE_INT and typeof(gold) != TYPE_FLOAT:
			_error("%s: wall_placement gold_cost must be numeric" % label)
		elif float(gold) < 0.0 or float(gold) > 99.0:
			_error("%s: wall_placement gold_cost must be 0..99" % label)
	if str(data.get("action_cost", "")) != "action":
		_error("%s: wall_placement action_cost must be 'action'" % label)
	var target_raw = data.get("target", null)
	if typeof(target_raw) != TYPE_DICTIONARY:
		_error("%s: wall_placement target must be an object" % label)
		return
	var target: Dictionary = target_raw
	if str(target.get("selector", "")) != "empty_cell":
		_error("%s: wall_placement target.selector must be 'empty_cell'" % label)
	if str(target.get("pattern", "")) != "chebyshev":
		_error("%s: wall_placement target.pattern must be 'chebyshev'" % label)
	var range_value = target.get("range", null)
	if typeof(range_value) != TYPE_INT and typeof(range_value) != TYPE_FLOAT:
		_error("%s: wall_placement target.range must be integer 1..7" % label)
	elif float(range_value) != floor(float(range_value)) \
		or int(range_value) < 1 or int(range_value) > 7:
		_error("%s: wall_placement target.range must be integer 1..7" % label)


func _validate_wall_placement_fields(effect: Dictionary, label: String) -> void:
	for field in ["wall_cells", "hp_per_cell", "max_active_per_caster"]:
		if not effect.has(field):
			_error("%s: wall_placement.%s missing" % [label, field])
	if effect.has("wall_cells"):
		var cells_value = effect.get("wall_cells")
		if typeof(cells_value) != TYPE_INT and typeof(cells_value) != TYPE_FLOAT:
			_error("%s: wall_placement.wall_cells must be 1, 3 or 5" % label)
		elif float(cells_value) != floor(float(cells_value)) \
			or (int(cells_value) != 1 and int(cells_value) != 3 and int(cells_value) != 5):
			_error("%s: wall_placement.wall_cells must be 1, 3 or 5" % label)
	_validate_wall_cells_by_star(effect, label)
	_validate_hp_per_cell_by_star(effect, label)
	for field in ["hp_per_cell", "max_active_per_caster"]:
		if not effect.has(field):
			continue
		var value = effect.get(field)
		var limit_max := 9999 if field == "hp_per_cell" else 16
		if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
			_error("%s: wall_placement.%s must be an integer" % [label, field])
		elif float(value) != floor(float(value)) \
			or int(value) < 1 or int(value) > limit_max:
			_error("%s: wall_placement.%s must be an integer 1..%d" % [label, field, limit_max])
	for field in ["blocks_enemy_movement", "ally_pass_through"]:
		if not effect.has(field):
			continue
		var flag = effect.get(field)
		if typeof(flag) != TYPE_BOOL:
			_error("%s: wall_placement.%s must be bool" % [label, field])
		elif not bool(flag):
			_error(
				"%s: wall_placement.%s=false not supported yet (snapshot walls do not carry movement flags; future format)" % [label, field]
			)


## 可选 wall_cells_by_star：Dictionary；键仅 1/2/3（兼容 int 键）；值整数 ∈ {1,3,5}。
func _validate_wall_cells_by_star(effect: Dictionary, label: String) -> void:
	if not effect.has("wall_cells_by_star"):
		return
	var raw = effect.get("wall_cells_by_star")
	if typeof(raw) != TYPE_DICTIONARY:
		_error("%s: wall_placement.wall_cells_by_star must be an object" % label)
		return
	for key in (raw as Dictionary):
		var star_text := str(key)
		if star_text != "1" and star_text != "2" and star_text != "3":
			_error("%s: wall_placement.wall_cells_by_star key '%s' must be 1/2/3" % [label, star_text])
			continue
		var value = (raw as Dictionary)[key]
		if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
			_error("%s: wall_placement.wall_cells_by_star.%s must be 1, 3 or 5" % [label, star_text])
		elif float(value) != floor(float(value)) \
			or (int(value) != 1 and int(value) != 3 and int(value) != 5):
			_error("%s: wall_placement.wall_cells_by_star.%s must be 1, 3 or 5" % [label, star_text])


## 可选 hp_per_cell_by_star：Dictionary；键仅 1/2/3（兼容 int 键）；值整数 1..9999。
func _validate_hp_per_cell_by_star(effect: Dictionary, label: String) -> void:
	if not effect.has("hp_per_cell_by_star"):
		return
	var raw = effect.get("hp_per_cell_by_star")
	if typeof(raw) != TYPE_DICTIONARY:
		_error("%s: wall_placement.hp_per_cell_by_star must be an object" % label)
		return
	for key in (raw as Dictionary):
		var star_text := str(key)
		if star_text != "1" and star_text != "2" and star_text != "3":
			_error("%s: wall_placement.hp_per_cell_by_star key '%s' must be 1/2/3" % [label, star_text])
			continue
		var value = (raw as Dictionary)[key]
		if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
			_error("%s: wall_placement.hp_per_cell_by_star.%s must be an integer 1..9999" % [label, star_text])
		elif float(value) != floor(float(value)) or int(value) < 1 or int(value) > 9999:
			_error("%s: wall_placement.hp_per_cell_by_star.%s must be an integer 1..9999" % [label, star_text])


## 可选 description_key_by_star：Dictionary；键仅 1/2/3；值非空 String。
func _validate_description_key_by_star(data: Dictionary, label: String) -> void:
	if not data.has("description_key_by_star"):
		return
	var raw = data.get("description_key_by_star")
	if typeof(raw) != TYPE_DICTIONARY:
		_error("%s: description_key_by_star must be an object" % label)
		return
	for key in (raw as Dictionary):
		var star_text := str(key)
		if star_text != "1" and star_text != "2" and star_text != "3":
			_error("%s: description_key_by_star key '%s' must be 1/2/3" % [label, star_text])
			continue
		var value = (raw as Dictionary)[key]
		if typeof(value) != TYPE_STRING or str(value) == "":
			_error("%s: description_key_by_star.%s must be a non-empty string" % [label, star_text])


func _validate_keyword(id: String, data: Dictionary) -> void:
	var label := "keyword '%s'" % id
	_require(data, ["name_key", "description_key"], label)


func _validate_treasure(id: String, data: Dictionary) -> void:
	var label := "treasure '%s'" % id
	_require(data, ["name_key", "description_key"], label)
	if data.has("type") and str(data.get("type", "")) != "treasure":
		_error("%s: type must be 'treasure'" % label)
	if data.has("unique") and typeof(data.get("unique")) != TYPE_BOOL:
		_error("%s: unique must be bool" % label)
	if data.has("effects"):
		_validate_treasure_effects(data.get("effects"), label)
	if data.has("deathrattle"):
		_validate_treasure_deathrattle(data.get("deathrattle"), label)
	_validate_treasure_visual(data.get("visual"), label)


## 宝器亡语：ground_treasure 留在阵亡格；max_retained_enhancements 为 0..32 的整数。
func _validate_treasure_deathrattle(raw, label: String) -> void:
	if typeof(raw) != TYPE_DICTIONARY:
		_error("%s: deathrattle must be an object" % label)
		return
	var data: Dictionary = raw
	var effect_type := str(data.get("type", ""))
	if effect_type != "ground_treasure":
		_error("%s: unknown treasure deathrattle '%s'" % [label, effect_type])
	if data.has("max_retained_enhancements"):
		var amount = data.get("max_retained_enhancements")
		if typeof(amount) != TYPE_INT and typeof(amount) != TYPE_FLOAT:
			_error("%s: deathrattle max_retained_enhancements must be numeric" % label)
		elif float(amount) < 0.0 or float(amount) > 32.0:
			_error("%s: deathrattle max_retained_enhancements must be 0..32" % label)


## 宝器 visual：可选对象；attack_fx 为可选非空字符串（普攻表现 id，纯表现）。
func _validate_treasure_visual(raw, label: String) -> void:
	if raw == null:
		return
	if typeof(raw) != TYPE_DICTIONARY:
		_error("%s: visual must be an object" % label)
		return
	if not (raw as Dictionary).has("attack_fx"):
		return
	var fx = (raw as Dictionary).get("attack_fx")
	if typeof(fx) != TYPE_STRING or str(fx) == "":
		_error("%s: visual.attack_fx must be a non-empty string" % label)


## 宝器效果：effects 是带 type 的对象数组；attack_modifier 可带 range_bonus（非负数字）。
func _validate_treasure_effects(raw, label: String) -> void:
	if typeof(raw) != TYPE_ARRAY:
		_error("%s: effects must be an array" % label)
		return
	for effect in raw:
		if typeof(effect) != TYPE_DICTIONARY:
			_error("%s: effects entries must be objects" % label)
			continue
		var effect_type := str(effect.get("type", ""))
		if effect_type == "":
			_error("%s: effect missing type" % label)
			continue
		if effect_type != "attack_modifier":
			_error("%s: unknown treasure effect '%s'" % [label, effect_type])
			continue
		if effect.has("range_bonus"):
			var bonus = effect.get("range_bonus")
			if typeof(bonus) != TYPE_INT and typeof(bonus) != TYPE_FLOAT:
				_error("%s: effect range_bonus must be numeric" % label)
			elif float(bonus) < 0.0:
				_error("%s: effect range_bonus must be >= 0" % label)
		if effect.has("ignore_taunt") and typeof(effect.get("ignore_taunt")) != TYPE_BOOL:
			_error("%s: effect ignore_taunt must be bool" % label)
		if effect.has("damage_type"):
			var damage_type := str(effect.get("damage_type", ""))
			if damage_type != "physical" and damage_type != "true":
				_error("%s: effect damage_type must be 'physical' or 'true'" % label)


## 技能数据里的 treasure_grants：[{treasure_id, chance}]；宝器必须存在，概率 0..1。
func _validate_treasure_grants(data: Dictionary, label: String) -> void:
	if not data.has("treasure_grants"):
		return
	var grants = data.get("treasure_grants")
	if typeof(grants) != TYPE_ARRAY:
		_error("%s: treasure_grants must be an array" % label)
		return
	for grant in grants:
		if typeof(grant) != TYPE_DICTIONARY:
			_error("%s: treasure_grants entries must be objects" % label)
			continue
		var treasure_id := str(grant.get("treasure_id", ""))
		if treasure_id == "" or not treasures.has(treasure_id):
			_error("%s: unknown treasure '%s'" % [label, treasure_id])
		if grant.has("chance"):
			var chance = grant.get("chance")
			if typeof(chance) != TYPE_INT and typeof(chance) != TYPE_FLOAT:
				_error("%s: treasure grant chance must be numeric" % label)
			elif float(chance) < 0.0 or float(chance) > 1.0:
				_error("%s: treasure grant chance must be 0..1" % label)


## 通用保护罩效果（画地为牢等）：effects 中 type=protection_shield 的字段校验。
func _validate_protection_shield_effects(data: Dictionary, label: String) -> void:
	var raw = data.get("effects", [])
	if typeof(raw) != TYPE_ARRAY:
		return
	for item in raw:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var effect: Dictionary = item
		if str(effect.get("type", "")) != "protection_shield":
			continue
		for field in ["duration_turns", "hero_duration_turns", "max_per_side", "casts_per_turn"]:
			if not effect.has(field):
				continue
			var value = effect.get(field)
			if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
				_error("%s: protection_shield.%s must be numeric" % [label, field])
			elif int(value) < 1:
				_error("%s: protection_shield.%s must be >= 1" % [label, field])
		for field in [
			"blocks_targeting", "immune_to_damage", "nullifies_taunt",
			"ends_on_leave_cell", "ends_on_merge",
		]:
			if effect.has(field) and typeof(effect.get(field)) != TYPE_BOOL:
				_error("%s: protection_shield.%s must be bool" % [label, field])


## 通用行动额度效果（如三头六臂）：effects 中 type=action_quota 时，
## quotas 必须是非空字符串数组，取值仅限 move / attack / action_skill，且不可重复。
func _validate_action_quota_effects(data: Dictionary, label: String) -> void:
	var raw = data.get("effects", [])
	if typeof(raw) != TYPE_ARRAY:
		return
	for item in raw:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var effect: Dictionary = item
		if str(effect.get("type", "")) != "action_quota":
			continue
		var quotas = effect.get("quotas", null)
		if typeof(quotas) != TYPE_ARRAY:
			_error("%s: action_quota.quotas must be an array" % label)
			continue
		if (quotas as Array).is_empty():
			_error("%s: action_quota.quotas must not be empty" % label)
			continue
		var seen: Dictionary = {}
		for value in quotas:
			if typeof(value) != TYPE_STRING:
				_error("%s: action_quota.quotas entries must be strings" % label)
				continue
			var category := str(value)
			if not ActionRulesScript.ACTION_CATEGORIES.has(category):
				_error("%s: unknown action_quota category '%s'" % [label, category])
				continue
			if seen.has(category):
				_error("%s: duplicate action_quota category '%s'" % [label, category])
				continue
			seen[category] = true


## 通用「受到伤害减半」被动效果（猴哥 3★ 金刚不坏等）：
## effects 中 type=incoming_damage_halve 时，rounding 仅支持 "ceil"、min 为 >=1 数字；
## 可选 status_seal 为非空字符串（状态印章容器键，交给 StatusSealRules 登记）。
func _validate_incoming_damage_halve_effects(data: Dictionary, label: String) -> void:
	var raw = data.get("effects", [])
	if typeof(raw) != TYPE_ARRAY:
		return
	for item in raw:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var effect: Dictionary = item
		if str(effect.get("type", "")) != "incoming_damage_halve":
			continue
		if not effect.has("rounding") or str(effect.get("rounding", "")) != "ceil":
			_error("%s: incoming_damage_halve.rounding must be 'ceil'" % label)
		if effect.has("min"):
			var minimum = effect.get("min")
			if typeof(minimum) != TYPE_INT and typeof(minimum) != TYPE_FLOAT:
				_error("%s: incoming_damage_halve.min must be numeric" % label)
			elif int(minimum) < 1:
				_error("%s: incoming_damage_halve.min must be >= 1" % label)
		if effect.has("status_seal"):
			var seal = effect.get("status_seal")
			if typeof(seal) != TYPE_STRING or str(seal) == "":
				_error("%s: incoming_damage_halve.status_seal must be a non-empty string" % label)


## 卵神抛硬币伤害修正（decisions/0044）：effects 中 type=coin_flip_damage_modifier 时校验
## direction / heads / tails 的 num-den / rounding；同时校验 passive 的 trigger 与 condition。
func _validate_coin_flip_effects(data: Dictionary, label: String) -> void:
	var raw = data.get("effects", [])
	if typeof(raw) != TYPE_ARRAY:
		return
	var has_coin_flip := false
	for item in raw:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var effect: Dictionary = item
		if str(effect.get("type", "")) != CoinFlipRulesDataScript.EFFECT_TYPE:
			continue
		has_coin_flip = true
		var direction := str(effect.get("direction", ""))
		if direction != CoinFlipRulesDataScript.DIRECTION_OUT \
			and direction != CoinFlipRulesDataScript.DIRECTION_IN:
			_error("%s: coin_flip_damage_modifier.direction must be 'out' or 'in'" % label)
		for side in [CoinFlipRulesDataScript.RESULT_HEADS, CoinFlipRulesDataScript.RESULT_TAILS]:
			var branch = effect.get(side, null)
			if typeof(branch) != TYPE_DICTIONARY:
				_error("%s: coin_flip_damage_modifier.%s must be an object" % [label, side])
				continue
			var num = (branch as Dictionary).get("num", null)
			var den = (branch as Dictionary).get("den", null)
			if typeof(num) != TYPE_INT and typeof(num) != TYPE_FLOAT:
				_error("%s: coin_flip_damage_modifier.%s.num must be numeric" % [label, side])
			elif int(num) < 1:
				_error("%s: coin_flip_damage_modifier.%s.num must be >= 1" % [label, side])
			if typeof(den) != TYPE_INT and typeof(den) != TYPE_FLOAT:
				_error("%s: coin_flip_damage_modifier.%s.den must be numeric" % [label, side])
			elif int(den) < 1:
				_error("%s: coin_flip_damage_modifier.%s.den must be >= 1" % [label, side])
		if str(effect.get("rounding", "")) != CoinFlipRulesDataScript.ROUNDING_CEIL:
			_error("%s: coin_flip_damage_modifier.rounding must be 'ceil'" % label)
	if not has_coin_flip:
		return
	if str(data.get("type", "")) != "passive":
		_error("%s: coin_flip_damage_modifier ability must be passive" % label)
	var trigger := str(data.get("trigger", ""))
	if trigger != CoinFlipRulesDataScript.TRIGGER_OUT \
		and trigger != CoinFlipRulesDataScript.TRIGGER_IN:
		_error("%s: coin_flip ability trigger must be on_basic_attack/on_basic_attacked" % label)
	var condition := str(data.get("condition", ""))
	if condition != CoinFlipRulesDataScript.CONDITION_TARGET_GTE \
		and condition != CoinFlipRulesDataScript.CONDITION_SOURCE_LTE:
		_error("%s: unknown coin_flip condition '%s'" % [label, condition])


## 肾王被动「补肾」（2026-12-29 下单 / 2026-12-30 改名）：effects 中 type=gold_cap_bonus 时校验。
## 仅该效果触发：ability 必须 passive、trigger 缺省或 on_turn_end；
## min_atk_by_star / bonus_by_star 必须为对象、键恰为 1/2/3，值为整数
## （min_atk >= 1、bonus 1..99）。
func _validate_gold_cap_bonus_effects(data: Dictionary, label: String) -> void:
	var raw = data.get("effects", [])
	if typeof(raw) != TYPE_ARRAY:
		return
	var has_bonus := false
	for item in raw:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var effect: Dictionary = item
		if str(effect.get("type", "")) != GoldCapBonusRulesScript.EFFECT_GOLD_CAP_BONUS:
			continue
		has_bonus = true
		_validate_gold_cap_star_map(effect, "min_atk_by_star", 1, 999, label)
		_validate_gold_cap_star_map(effect, "bonus_by_star", 1, 99, label)
	if not has_bonus:
		return
	if str(data.get("type", "")) != "passive":
		_error("%s: gold_cap_bonus ability must be passive" % label)
	var trigger := str(data.get("trigger", GoldCapBonusRulesScript.TRIGGER_TURN_END))
	if trigger != GoldCapBonusRulesScript.TRIGGER_TURN_END:
		_error("%s: gold_cap_bonus ability trigger must be on_turn_end" % label)


func _validate_gold_cap_star_map(
	effect: Dictionary, field: String, min_value: int, max_value: int, label: String
) -> void:
	if not effect.has(field):
		_error("%s: gold_cap_bonus.%s missing" % [label, field])
		return
	var raw = effect.get(field)
	if typeof(raw) != TYPE_DICTIONARY:
		_error("%s: gold_cap_bonus.%s must be an object" % [label, field])
		return
	var table: Dictionary = raw
	for star_key in ["1", "2", "3"]:
		if not table.has(star_key) and not table.has(int(star_key)):
			_error("%s: gold_cap_bonus.%s missing star %s" % [label, field, star_key])
	for key in table:
		var star_text := str(key)
		if star_text != "1" and star_text != "2" and star_text != "3":
			_error("%s: gold_cap_bonus.%s key '%s' must be 1/2/3" % [label, field, star_text])
			continue
		var value = table[key]
		if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
			_error("%s: gold_cap_bonus.%s.%s must be an integer" % [label, field, star_text])
		elif float(value) != floor(float(value)) \
			or int(value) < min_value or int(value) > max_value:
			_error(
				"%s: gold_cap_bonus.%s.%s must be an integer %d..%d"
				% [label, field, star_text, min_value, max_value]
			)


## 法天象地形态效果（猴哥 3★）：effects 中 type=fatian_form 时字段校验。
## amplifier / min / 三个 radius 必须是 >=1 数字（radius 可 >=0 但展开至少 1）；
## rounding 仅支持 "ceil"；landing.allow_pickup_ground / suspend_action_quotas 须 bool；
## revert.gold_cost / revert.action_cost 校验（变回 0 金、耗行动）。
func _validate_fatian_effects(data: Dictionary, label: String) -> void:
	var raw = data.get("effects", [])
	if typeof(raw) != TYPE_ARRAY:
		return
	var has_fatian := false
	for item in raw:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var effect: Dictionary = item
		if str(effect.get("type", "")) != FatianRulesDataScript.EFFECT_TYPE:
			continue
		has_fatian = true
		for field in ["amplifier", "min", "footprint_radius", "attack_radius", "move_radius"]:
			if not effect.has(field):
				continue
			var value = effect.get(field)
			if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
				_error("%s: fatian_form.%s must be numeric" % [label, field])
			elif int(value) < 1:
				_error("%s: fatian_form.%s must be >= 1" % [label, field])
		if effect.has("rounding") and str(effect.get("rounding", "")) != "ceil":
			_error("%s: fatian_form.rounding must be 'ceil'" % label)
		if effect.has("landing"):
			var landing = effect.get("landing")
			if typeof(landing) != TYPE_DICTIONARY:
				_error("%s: fatian_form.landing must be an object" % label)
			elif (landing as Dictionary).has("allow_pickup_ground") \
				and typeof((landing as Dictionary).get("allow_pickup_ground")) != TYPE_BOOL:
				_error("%s: fatian_form.landing.allow_pickup_ground must be bool" % label)
		if effect.has("suspend_action_quotas") \
			and typeof(effect.get("suspend_action_quotas")) != TYPE_BOOL:
			_error("%s: fatian_form.suspend_action_quotas must be bool" % label)
		if effect.has("revert"):
			var revert = effect.get("revert")
			if typeof(revert) != TYPE_DICTIONARY:
				_error("%s: fatian_form.revert must be an object" % label)
			else:
				var revert_dict: Dictionary = revert
				if revert_dict.has("gold_cost") \
					and (typeof(revert_dict.get("gold_cost")) != TYPE_INT \
						and typeof(revert_dict.get("gold_cost")) != TYPE_FLOAT):
					_error("%s: fatian_form.revert.gold_cost must be numeric" % label)
				if revert_dict.has("action_cost") \
					and str(revert_dict.get("action_cost", "")) != "action":
					_error("%s: fatian_form.revert.action_cost must be 'action'" % label)
	if not has_fatian:
		return
	if data.has("action_cost") and str(data.get("action_cost", "")) != "action":
		_error("%s: fatian ability action_cost must be 'action'" % label)


## 通用定身效果（定身术等）：effects 中 type=immobilize 的字段校验。
## duration_turns / consecutive_turns 必须为 >=1 数字；blocks 必须是字符串的封锁类别数组；
## 声明定身效果时 action_cost 仅支持 "action"、target.selector 仅支持 "enemy_board_any"。
func _validate_immobilize_effects(data: Dictionary, label: String) -> void:
	var raw = data.get("effects", [])
	if typeof(raw) != TYPE_ARRAY:
		return
	var has_immobilize := false
	for item in raw:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var effect: Dictionary = item
		if str(effect.get("type", "")) != ImmobilizeRulesScript.EFFECT_KIND:
			continue
		has_immobilize = true
		for field in ["duration_turns", "consecutive_turns"]:
			if not effect.has(field):
				continue
			var value = effect.get(field)
			if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
				_error("%s: immobilize.%s must be numeric" % [label, field])
			elif int(value) < 1:
				_error("%s: immobilize.%s must be >= 1" % [label, field])
			elif int(value) > ImmobilizeRulesScript.MAX_TURNS:
				_error("%s: immobilize.%s must be <= %d" % [
					label, field, ImmobilizeRulesScript.MAX_TURNS
				])
		if effect.has("blocks"):
			var blocks = effect.get("blocks")
			if typeof(blocks) != TYPE_ARRAY:
				_error("%s: immobilize.blocks must be an array" % label)
			else:
				for value in blocks:
					if typeof(value) != TYPE_STRING \
						or not ImmobilizeRulesScript.DEFAULT_BLOCKS.has(str(value)):
						_error("%s: unknown immobilize block '%s'" % [label, str(value)])
	if not has_immobilize:
		return
	if data.has("action_cost") and str(data.get("action_cost", "")) != "action":
		_error("%s: immobilize ability action_cost must be 'action'" % label)
	var target_raw = data.get("target", null)
	if target_raw != null:
		if typeof(target_raw) != TYPE_DICTIONARY:
			_error("%s: immobilize ability target must be an object" % label)
		else:
			var target: Dictionary = target_raw
			if target.has("selector") \
				and str(target.get("selector", "")) \
					!= ImmobilizeRulesScript.TARGET_SELECTOR_ENEMY_BOARD_ANY:
				_error("%s: immobilize target.selector must be 'enemy_board_any'" % label)
			for field in ["global", "include_hero"]:
				if target.has(field) and typeof(target.get(field)) != TYPE_BOOL:
					_error("%s: immobilize target.%s must be bool" % [label, field])


## 身外化身效果（猴哥 3★）：effects 中 type=shenwai_clones 时字段校验。
## 数字必须为 >=1；布尔字段必须为 bool；clone_def_id 必须指向已定义的棋子。
func _validate_shenwai_clone_effects(data: Dictionary, label: String) -> void:
	var raw = data.get("effects", [])
	if typeof(raw) != TYPE_ARRAY:
		return
	var has_shenwai := false
	for item in raw:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var effect: Dictionary = item
		if str(effect.get("type", "")) != ShenwaiRulesDataScript.EFFECT_TYPE:
			continue
		has_shenwai = true
		for field in [
			"enemy_threshold", "count_radius", "attack_radius",
			"summon_rows", "summon_half_width", "summon_side_cols",
			"max_clones", "hp_divisor", "atk_divisor"
		]:
			if not effect.has(field):
				continue
			var value = effect.get(field)
			if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
				_error("%s: shenwai_clones.%s must be numeric" % [label, field])
			elif int(value) < 1:
				_error("%s: shenwai_clones.%s must be >= 1" % [label, field])
		if effect.has("rounding") and str(effect.get("rounding", "")) != "ceil":
			_error("%s: shenwai_clones.rounding must be 'ceil'" % label)
		for field in [
			"once_per_turn", "one_batch_per_side", "forbid_fatian", "respect_board_cap",
			"attack_include_hero", "attack_include_clone", "attack_exclude_stealth",
			"attack_exclude_shield", "honor_taunt"
		]:
			if effect.has(field) and typeof(effect.get(field)) != TYPE_BOOL:
				_error("%s: shenwai_clones.%s must be bool" % [label, field])
		if effect.has("move_blocked_by") and typeof(effect.get("move_blocked_by")) != TYPE_ARRAY:
			_error("%s: shenwai_clones.move_blocked_by must be an array" % label)
		if effect.has("summon_blocked_by") and typeof(effect.get("summon_blocked_by")) != TYPE_ARRAY:
			_error("%s: shenwai_clones.summon_blocked_by must be an array" % label)
		if effect.has("summon_shape") \
			and str(effect.get("summon_shape", "")) != "front_band":
			_error("%s: shenwai_clones.summon_shape must be 'front_band'" % label)
		if effect.has("entry_seq_order") \
			and str(effect.get("entry_seq_order", "")) != "front_to_back":
			_error("%s: shenwai_clones.entry_seq_order must be 'front_to_back'" % label)
		if effect.has("forward_step_by_side") \
			and typeof(effect.get("forward_step_by_side")) != TYPE_DICTIONARY:
			_error("%s: shenwai_clones.forward_step_by_side must be an object" % label)
		if effect.has("clone_def_id"):
			var def_id := str(effect.get("clone_def_id", ""))
			if def_id == "" or not pieces.has(def_id):
				_error("%s: shenwai_clones.clone_def_id '%s' is not defined" % [label, def_id])
	if not has_shenwai:
		return
	if data.has("action_cost") and str(data.get("action_cost", "")) != "action":
		_error("%s: shenwai ability action_cost must be 'action'" % label)


## 筋斗云强化池：enhancement_pools 的星级键 1/2/3，条目必须是已定义的强化。
func _validate_enhancement_pools(data: Dictionary, label: String) -> void:
	if not data.has("enhancement_pools"):
		return
	var raw = data.get("enhancement_pools")
	if typeof(raw) != TYPE_DICTIONARY:
		_error("%s: enhancement_pools must be an object" % label)
		return
	var pools: Dictionary = raw
	for key in pools:
		var star_text := str(key)
		if star_text != "1" and star_text != "2" and star_text != "3":
			_error("%s: enhancement_pools key '%s' must be 1/2/3" % [label, star_text])
			continue
		var entries = pools[key]
		if typeof(entries) != TYPE_ARRAY:
			_error("%s: enhancement_pools.%s must be an array" % [label, star_text])
			continue
		for value in entries:
			var ability_id := str(value)
			if ability_id == "" or not abilities.has(ability_id):
				_error(
					"%s: enhancement_pools.%s unknown ability '%s'"
					% [label, star_text, ability_id]
				)
				continue
			var referenced = abilities.get(ability_id, {})
			if typeof(referenced) == TYPE_DICTIONARY \
				and str((referenced as Dictionary).get("type", "")) != "enhancement":
				_error(
					"%s: enhancement_pools.%s '%s' is not an enhancement"
					% [label, star_text, ability_id]
				)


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
	for key in ["hp", "atk", "mov", "rng"]:
		if not stats.has(key):
			_error("%s: missing stats.%s" % [label, key])
	_validate_stats_by_star(data, label)


## 可选字段：按星级覆盖默认 hp/atk（缺省）与 mov/rng（可选）；实现见 XiaoxueValidation。
func _validate_stats_by_star(data: Dictionary, label: String) -> void:
	for message in XiaoxueValidationScript.validate_stats_by_star(data, label):
		_error(message)


func _validate_keyword_unlocks(data: Dictionary, label: String) -> void:
	for message in XiaoxueValidationScript.validate_keyword_unlocks(data, label, keywords):
		_error(message)


func _validate_attack_misdirect_effects(data: Dictionary, label: String) -> void:
	for message in XiaoxueValidationScript.validate_attack_misdirect_effects(data, label):
		_error(message)


func _validate_target_confusion_effects(data: Dictionary, label: String) -> void:
	for message in XiaoxueValidationScript.validate_target_confusion_effects(data, label):
		_error(message)


func _validate_summon_unit_effects(data: Dictionary, label: String) -> void:
	for message in SummonHpAuraValidationScript.validate_summon_unit_effects(data, label):
		_error(message)


func _validate_friendly_stat_buff_effects(data: Dictionary, label: String) -> void:
	for message in SummonHpAuraValidationScript.validate_friendly_stat_buff_effects(data, label):
		_error(message)


func _validate_gold_cost_by_star(data: Dictionary, label: String) -> void:
	for message in SummonHpAuraValidationScript.validate_gold_cost_by_star(data, label):
		_error(message)


func _validate_self_damage_temp_gold_effects(data: Dictionary, label: String) -> void:
	for message in TurnStartHealValidationScript.validate_self_damage_temp_gold_effects(data, label):
		_error(message)


func _validate_hp_threshold_move_effects(data: Dictionary, label: String) -> void:
	for message in TurnStartHealValidationScript.validate_hp_threshold_move_effects(data, label):
		_error(message)


func _validate_heal_unit_effects(data: Dictionary, label: String) -> void:
	for message in TurnStartHealValidationScript.validate_heal_unit_effects(data, label):
		_error(message)


func _validate_divine_shield_echo_effects(data: Dictionary, label: String) -> void:
	for message in DivineShieldEchoValidationScript.validate(data, label):
		_error(message)


func _validate_zheyu_shot_effects(data: Dictionary, label: String) -> void:
	for message in ZheyuValidationScript.validate_shot_effects(data, label):
		_error(message)


func _validate_zheyu_chase_effects(data: Dictionary, label: String) -> void:
	for message in ZheyuValidationScript.validate_chase_effects(data, label):
		_error(message)


func _validate_zheyu_yanzhisanfen_effects(data: Dictionary, label: String) -> void:
	for message in ZheyuValidationScript.validate_yanzhisanfen_effects(data, label):
		_error(message)


func _validate_shop_pool(id: String, data: Dictionary) -> void:
	var label := "shop_pool '%s'" % id
	_require(data, ["slots", "refresh_cost", "draw_mode", "copies_by_rarity", "entries"], label)
	if int(data.get("slots", 0)) < 1:
		_error("%s: slots must be >= 1" % label)
	if float(data.get("refresh_cost", -1.0)) < 0.0:
		_error("%s: refresh_cost must be >= 0" % label)
	if data.has("sell_gold"):
		var sell_gold = data.get("sell_gold", null)
		if typeof(sell_gold) != TYPE_INT and typeof(sell_gold) != TYPE_FLOAT:
			_error("%s: sell_gold must be numeric" % label)
		elif float(sell_gold) < 0.0:
			_error("%s: sell_gold must be >= 0" % label)
	if int(data.get("free_manual_refreshes_per_turn", 0)) != 0:
		_error("%s: free_manual_refreshes_per_turn must be 0 (not implemented)" % label)
	if data.has("allow_duplicates") and not bool(data.get("allow_duplicates")):
		_error("%s: allow_duplicates=false is not implemented" % label)
	if data.has("upgrade_costs"):
		var upgrade_costs = data.get("upgrade_costs", null)
		if typeof(upgrade_costs) != TYPE_ARRAY or (upgrade_costs as Array).size() != 4:
			_error("%s: upgrade_costs must contain 4 entries (1→5 stars)" % label)
		else:
			for cost in upgrade_costs:
				if typeof(cost) != TYPE_INT and typeof(cost) != TYPE_FLOAT:
					_error("%s: upgrade_costs entries must be numeric" % label)
					break
				if float(cost) < 0.0:
					_error("%s: upgrade_costs entries must be >= 0" % label)
					break

	var draw_mode := str(data.get("draw_mode", ""))
	if draw_mode != "flat_copies" and draw_mode != "tier_odds":
		_error("%s: draw_mode must be 'flat_copies' or 'tier_odds'" % label)

	var copies_by_rarity = data.get("copies_by_rarity", null)
	if typeof(copies_by_rarity) != TYPE_DICTIONARY:
		_error("%s: copies_by_rarity must be an object" % label)
	else:
		for rarity_key in ["1", "2", "3", "4", "5"]:
			if not copies_by_rarity.has(rarity_key):
				_error("%s: copies_by_rarity missing rarity %s" % [label, rarity_key])
				continue
			var value = copies_by_rarity[rarity_key]
			if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
				_error("%s: copies_by_rarity.%s must be numeric" % [label, rarity_key])
			elif int(value) < 1:
				_error("%s: copies_by_rarity.%s must be >= 1" % [label, rarity_key])

	if draw_mode == "tier_odds":
		var odds = data.get("rarity_odds", null)
		if typeof(odds) != TYPE_DICTIONARY:
			_error("%s: rarity_odds is required when draw_mode is 'tier_odds'" % label)

	var entries: Array = data.get("entries", [])
	if entries.is_empty():
		_error("%s: entries must not be empty" % label)
	for entry in entries:
		if typeof(entry) != TYPE_DICTIONARY:
			_error("%s: entries must be objects" % label)
			continue
		var piece_id := str(entry.get("piece_id", ""))
		if not pieces.has(piece_id):
			_error("%s: unknown piece '%s'" % [label, piece_id])
			continue
		if heroes.has(piece_id):
			_error("%s: hero '%s' must not appear in shop" % [label, piece_id])
		var flags: Dictionary = pieces[piece_id].get("flags", {})
		if not bool(flags.get("shop_eligible", true)):
			_error("%s: piece '%s' is not shop_eligible" % [label, piece_id])
		if entry.has("copies"):
			var copies = entry.get("copies")
			if typeof(copies) != TYPE_INT and typeof(copies) != TYPE_FLOAT:
				_error("%s: entry '%s' copies must be numeric" % [label, piece_id])
			elif int(copies) < 1:
				_error("%s: entry '%s' copies must be >= 1" % [label, piece_id])


func _validate_reward(id: String, data: Dictionary) -> void:
	var label := "reward '%s'" % id
	_require(data, [
		"rarity_offset", "max_rarity", "choice_count", "reward_star", "consume_pool"
	], label)
	for key in ["rarity_offset", "max_rarity", "choice_count", "reward_star"]:
		if data.has(key) and (typeof(data[key]) != TYPE_INT and typeof(data[key]) != TYPE_FLOAT):
			_error("%s: %s must be numeric" % [label, key])
	if data.has("max_rarity") and (int(data.get("max_rarity", 0)) < 1 or int(data.get("max_rarity", 0)) > 5):
		_error("%s: max_rarity must be 1..5" % label)
	if data.has("choice_count") and int(data.get("choice_count", 0)) < 1:
		_error("%s: choice_count must be >= 1" % label)
	if data.has("reward_star") and (int(data.get("reward_star", 0)) < 1 or int(data.get("reward_star", 0)) > 3):
		_error("%s: reward_star must be 1..3" % label)
	if data.has("consume_pool") and typeof(data.get("consume_pool")) != TYPE_BOOL:
		_error("%s: consume_pool must be bool" % label)
	if data.has("allow_duplicates") and bool(data.get("allow_duplicates")):
		_error("%s: allow_duplicates=true is not implemented" % label)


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
	if data.has("chest_reward_id") and not rewards.has(str(data.get("chest_reward_id", ""))):
		_error("%s: unknown chest_reward '%s'" % [label, str(data.get("chest_reward_id", ""))])

	if data.has("max_rounds") and int(data.get("max_rounds", 0)) < 1:
		_error("%s: max_rounds must be >= 1" % label)

	if data.has("board_piece_cap"):
		var cap = data.get("board_piece_cap", null)
		if typeof(cap) != TYPE_DICTIONARY:
			_error("%s: board_piece_cap must be an object" % label)
		else:
			if int(cap.get("base", 0)) < 0:
				_error("%s: board_piece_cap.base must be >= 0" % label)
			var order = cap.get("bench_unlock_order", [])
			var costs = cap.get("bench_unlock_costs", [])
			if typeof(order) != TYPE_ARRAY:
				_error("%s: board_piece_cap.bench_unlock_order must be an array" % label)
			if typeof(costs) != TYPE_ARRAY:
				_error("%s: board_piece_cap.bench_unlock_costs must be an array" % label)
			if typeof(order) == TYPE_ARRAY and typeof(costs) == TYPE_ARRAY:
				if (order as Array).size() != (costs as Array).size():
					_error("%s: bench unlock order/costs must have the same length" % label)
				var seen: Dictionary = {}
				for index in order:
					if typeof(index) != TYPE_INT and typeof(index) != TYPE_FLOAT:
						_error("%s: bench unlock index must be numeric" % label)
						break
					var slot := int(index)
					if slot < 0 or slot > 7 or seen.has(slot):
						_error("%s: bench unlock index must be unique in 0..7" % label)
						break
					seen[slot] = true
				for cost in costs:
					if typeof(cost) != TYPE_INT and typeof(cost) != TYPE_FLOAT:
						_error("%s: bench unlock cost must be numeric" % label)
						break
					if int(cost) < 0:
						_error("%s: bench unlock cost must be >= 0" % label)
						break

	if data.has("star_scaling"):
		var scaling = data.get("star_scaling", null)
		if typeof(scaling) != TYPE_DICTIONARY:
			_error("%s: star_scaling must be an object" % label)
		else:
			for key in ["hp", "atk"]:
				var values = scaling.get(key, null)
				if typeof(values) != TYPE_ARRAY or (values as Array).size() != 3:
					_error("%s: star_scaling.%s must contain 3 multipliers" % [label, key])
					continue
				for value in values:
					if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
						_error("%s: star_scaling.%s entries must be numeric" % [label, key])
						break
					if float(value) <= 0.0:
						_error("%s: star_scaling.%s entries must be > 0" % [label, key])
						break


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
