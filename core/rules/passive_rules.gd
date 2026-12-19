class_name PassiveRules
extends RefCounted

## 被动技能（2026-12-12 开始实现）。
##
## 规则（docs/prompts/新棋子设计卡-硕根.md §5，用户已确认）：
## - 触发时机：拥有者自己的回合结束（TURN_END）；只对棋盘上存活的己方棋子，备战席不触发。
## - 条件：本回合未行动（没有移动/普攻/主动技能）。
##   召唤失调、被冻结/眩晕等控制导致没行动，都算“未行动”，照样触发。
## - 硕根「内卷」按星级获得永久 +ATK/+HP：
##   1★ +1/+1（10% 改为 +10/+10）、2★ +2/+2、3★ +4/+4。
##   生命值部分是最大生命与当前生命同时 +N，不是治疗。
## - 2★ 随机加成、3★ 装备尚未设计：本期不掷骰、不提示。
## - 随机走注入的 BattleRNG（房主权威）；没有 RNG 时取权重表第一项，保证确定性。
##
## 纯逻辑：不碰场景树、输入、网络、文件 IO。

const KeywordDrawRulesScript := preload("res://core/rules/keyword_draw_rules.gd")
const FatianRulesDataScript := preload("res://core/rules/fatian_rules_data.gd")

const TRIGGER_TURN_END := "on_turn_end"
const COND_DID_NOT_ACT := "did_not_act_this_turn"


## 某单位拥有的被动技能（按 abilities 顺序）。
static func passives_for(unit, abilities: Dictionary) -> Array:
	var result: Array = []
	if unit == null:
		return result
	for ability_id in unit.abilities:
		var ability = abilities.get(str(ability_id), {})
		if typeof(ability) == TYPE_DICTIONARY \
			and str(ability.get("type", "")) == "passive":
			result.append(ability)
	return result


## 回合结束结算：返回事件数组
## [{type:"passive_triggered", unit_id, ability_id, hp, atk, roll}]。
static func resolve_turn_end(state, side: String, abilities: Dictionary, rng = null) -> Array:
	var events: Array = []
	if state == null or abilities.is_empty():
		return events
	var player = state.get_player(side)
	if player == null:
		return events
	# 2026-12-15：按炉石式入场顺序（entry_seq）遍历当前方棋盘单位。
	for unit in state.units_by_entry(side):
		if unit == null or not unit.is_alive():
			continue
		for ability in passives_for(unit, abilities):
			if str(ability.get("trigger", TRIGGER_TURN_END)) != TRIGGER_TURN_END:
				continue
			if not condition_met(unit, ability):
				continue
			var applied: Dictionary = _apply_star_effect(unit, ability, rng)
			if applied.is_empty():
				continue
			events.append({
				"type": "passive_triggered",
				"unit_id": unit.battle_unit_id,
				"ability_id": str(ability.get("id", "")),
				"hp": int(applied.get("hp", 0)),
				"atk": int(applied.get("atk", 0)),
				"roll": int(applied.get("roll", 0)),
				"keyword": str(applied.get("keyword", "")),
				"keyword_stacks": int(applied.get("keyword_stacks", 0)),
				"keyword_roll": int(applied.get("keyword_roll", 0)),
				"keyword_chance_roll": int(applied.get("keyword_chance_roll", 0)),
			})
	return events


## 当前只支持 did_not_act_this_turn；没有 condition 视为总是满足。
static func condition_met(unit, ability: Dictionary) -> bool:
	var condition := str(ability.get("condition", ""))
	if condition == "":
		return true
	if condition == COND_DID_NOT_ACT:
		return not bool(unit.has_acted_this_turn)
	return false


## 按 star_effects 的加权选项抽一项并应用；没有配置返回 {}。
static func _apply_star_effect(unit, ability: Dictionary, rng) -> Dictionary:
	var table = ability.get("star_effects", {})
	if typeof(table) != TYPE_DICTIONARY:
		return {}
	var star := clampi(int(unit.star), 1, 3)
	var options = table.get(str(star), [])
	if not (options is Array) or (options as Array).is_empty():
		return {}
	var option: Dictionary = pick_option(options, rng)
	if option.is_empty():
		return {}
	var applied := apply_option(unit, option)
	# 2★ 起的关键词随机加成（硕根目前只在 2★ 行配置）。只有这次被动实际
	# 触发（condition_met 已通过）才掷；没有可抽词条时不消耗随机数。
	var keyword := KeywordDrawRulesScript.draw_from_option(unit, option, rng)
	if not keyword.is_empty():
		applied["keyword"] = str(keyword.get("keyword", ""))
		applied["keyword_stacks"] = int(keyword.get("stacks", 0))
		applied["keyword_roll"] = int(keyword.get("roll", 0))
		applied["keyword_chance_roll"] = int(keyword.get("chance_roll", 0))
	return applied


## 加权抽取；只有 1 项或无 RNG 时不消耗随机数（2★/3★ 本期完全不掷）。
static func pick_option(options: Array, rng) -> Dictionary:
	var valid: Array = []
	for option in options:
		if typeof(option) == TYPE_DICTIONARY:
			valid.append(option)
	if valid.is_empty():
		return {}
	if valid.size() == 1:
		return (valid[0] as Dictionary).duplicate(true)
	if rng == null:
		return (valid[0] as Dictionary).duplicate(true)
	var total := 0
	for option in valid:
		total += maxi(0, int(option.get("weight", 100)))
	if total <= 0:
		return {}
	var roll := int(rng.randi_range(1, total))
	var cursor := 0
	for option in valid:
		cursor += maxi(0, int(option.get("weight", 100)))
		if roll <= cursor:
			var picked: Dictionary = option.duplicate(true)
			picked["roll"] = roll
			return picked
	return (valid[valid.size() - 1] as Dictionary).duplicate(true)


## +N/+N：写入 bonuses，同时改最大生命与当前生命（不是治疗）和攻击。
static func apply_option(unit, option: Dictionary) -> Dictionary:
	var hp_add := maxi(0, int(option.get("hp", 0)))
	var atk_add := maxi(0, int(option.get("atk", 0)))
	if hp_add <= 0 and atk_add <= 0:
		return {}
	if hp_add > 0:
		unit.bonuses["hp"] = int(unit.bonuses.get("hp", 0)) + hp_add
	if atk_add > 0:
		unit.bonuses["atk"] = int(unit.bonuses.get("atk", 0)) + atk_add
	# 法天象地期间内卷等面板增益写进底层后自动 ×5（定稿 §4）；
	# 非形态单位沿用原逻辑（最大生命与当前生命同时 +N，不是治疗）。
	if FatianRulesDataScript.is_active(unit):
		FatianRulesDataScript.add_panel_bonus(unit, hp_add, atk_add)
	else:
		if hp_add > 0:
			unit.max_hp += hp_add
			unit.hp += hp_add
		if atk_add > 0:
			unit.atk += atk_add
	return {"hp": hp_add, "atk": atk_add, "roll": int(option.get("roll", 0))}
