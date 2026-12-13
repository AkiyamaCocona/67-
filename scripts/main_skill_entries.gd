extends RefCounted

## 技能条目组装：英雄 skills、棋子筋斗云/强化、明细与可用状态。
## 由 main.gd 持有；只读配置与对局状态，不建节点。

const AbilityRulesScript := preload("res://core/rules/ability_rules.gd")
const CloudRulesScript := preload("res://core/rules/cloud_rules.gd")

var _m = null


## main 是 main.gd 实例；配置与对局状态都借用它。
func setup(main) -> void:
	_m = main


func piece_data(piece_id: String) -> Dictionary:
	var config = _m.get_node_or_null("/root/ConfigDB")
	return config.get_piece(piece_id) if config != null else {}


func hero_actionable_now(side: String) -> bool:
	var director = null
	if is_instance_valid(_m._local_turn_flow) and _m._local_turn_flow.director != null:
		director = _m._local_turn_flow.director
	elif is_instance_valid(_m._online_turn_flow) and _m._online_turn_flow.director != null:
		director = _m._online_turn_flow.director
	if director == null:
		return false
	return director.highlightable_unit_ids().has("%s_hero" % side)


func skill_ui() -> float:
	if not is_instance_valid(_m._board):
		return 1.0
	return clampf(_m._board.size.x / _m.REFERENCE_BOARD_SIZE, 0.72, 2.6)


func hero_display_name(hero) -> String:
	var config = _m.get_node_or_null("/root/ConfigDB")
	if config == null or hero == null:
		return "英 雄"
	var hero_data: Dictionary = config.get_hero(str(hero.def_id))
	return _m._piece_display_name(hero_data, str(hero.def_id))


## data 驱动：英雄的 skills 数组 → 菜单条目。cost 优先读英雄条目，缺省读技能。
func hero_skill_entries(side: String) -> Array:
	var state = _m._current_match_state()
	var config = _m.get_node_or_null("/root/ConfigDB")
	if state == null or config == null:
		return []
	var hero = state.get_hero(side)
	if hero == null:
		return []
	var hero_data: Dictionary = config.get_hero(str(hero.def_id))
	var raw = hero_data.get("skills", [])
	if typeof(raw) != TYPE_ARRAY:
		return []

	var entries: Array = []
	for item in raw:
		var skill_id := ""
		var cost := -1
		if typeof(item) == TYPE_DICTIONARY:
			skill_id = str(item.get("id", ""))
			if item.has("gold_cost"):
				cost = int(item.get("gold_cost", 0))
		else:
			skill_id = str(item)
		if skill_id == "":
			continue
		var ability: Dictionary = config.get_ability(skill_id)
		if ability.is_empty():
			continue
		if cost < 0:
			cost = maxi(0, int(ability.get("gold_cost", 0)))
		entries.append(hero_skill_entry(hero, ability, skill_id, cost))
	return entries


func hero_skill_entry(hero, ability: Dictionary, skill_id: String, cost: int) -> Dictionary:
	# 占位技能没有正式描述：描述框显示「暂无」；真实技能才读 description_key。
	var desc_key := str(ability.get("description_key", ""))
	var desc := ""
	if desc_key != "" and not bool(ability.get("placeholder", false)):
		desc = tr(desc_key)
	# 当前伤害（含恰好击杀累积的永久 +N）直接显示在技能行上。
	var detail := ""
	var preview := AbilityRulesScript.flat_damage_preview(hero, ability)
	if preview > 0:
		detail = "伤 %d" % preview
	return {
		"id": skill_id,
		"name": _m._piece_display_name(ability, skill_id),
		"cost": cost,
		"desc": desc,
		"detail": detail,
		"kind": "hero",
		"available": true,
	}


## 普通棋子的技能栏：筋斗云（含激活/已用状态）+ 已获得的强化按钮。
## 强化效果尚未接入，按钮只显示名称并提示；不做任何数值改动。
func piece_skill_entries(unit) -> Array:
	var state = _m._current_match_state()
	var config = _m.get_node_or_null("/root/ConfigDB")
	if state == null or config == null or unit == null:
		return []
	var entries: Array = []
	for ability_id in unit.abilities:
		var ability: Dictionary = config.get_ability(str(ability_id))
		if not CloudRulesScript.is_cloud_ability(ability):
			continue
		var code: String = CloudRulesScript.check(state, unit, ability)
		var desc_key := str(ability.get("description_key", ""))
		entries.append({
			"id": str(ability_id),
			"name": _m._piece_display_name(ability, str(ability_id)),
			"cost": maxi(0, int(ability.get("gold_cost", 0))),
			"desc": tr(desc_key) if desc_key != "" else "",
			"detail": cloud_detail(code),
			"kind": "cloud",
			"available": code == "",
		})
	for enhancement_id in unit.enhancements:
		var ability: Dictionary = config.get_ability(str(enhancement_id))
		if ability.is_empty():
			continue
		var desc_key := str(ability.get("description_key", ""))
		entries.append({
			"id": str(enhancement_id),
			"name": _m._piece_display_name(ability, str(enhancement_id)),
			"cost": 0,
			"desc": tr(desc_key) if desc_key != "" else "",
			"detail": "未接入",
			"kind": "enhancement",
			"available": true,
		})
	return entries


func cloud_detail(code: String) -> String:
	match code:
		CloudRulesScript.ERR_ALREADY_USED:
			return "已用"
		CloudRulesScript.ERR_NOT_ACTIVATED:
			return "未激活"
		CloudRulesScript.ERR_SUMMONING_SICK:
			return "失调"
		"":
			return ""
		_:
			return "不可用"


func current_skill_entries() -> Array:
	match _m._skill_actor_kind:
		"hero":
			return hero_skill_entries(_m._skill_side)
		"piece":
			var state = _m._current_match_state()
			var unit = state.find_unit(_m._skill_unit_id) if state != null else null
			return piece_skill_entries(unit)
	return []


## 技能主所在的屏幕矩形：英雄取所在格，普通棋子取单位格。
func actor_global_rect(unit) -> Rect2:
	if not is_instance_valid(_m._board) or unit == null:
		return Rect2()
	if _m._skill_actor_kind == "hero":
		return _m._board.cell_global_rect(_m._board.hero_cell(_m._skill_side))
	return _m._board.cell_global_rect(unit.pos)


func entry_by_id(skill_id: String) -> Dictionary:
	for entry in current_skill_entries():
		if typeof(entry) == TYPE_DICTIONARY and str(entry.get("id", "")) == skill_id:
			return entry
	return {}
