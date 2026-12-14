class_name KeywordDrawRules
extends RefCounted

## 从关键词池里随机抽取（2026-12-14 用户确认）。
##
## 规则：
## - 每次抽取前按棋子当前状态即时计算「有效份数」：
##   已拥有且达到 max_stacks 的条目份数为 0，其余按 shares。
## - 不存权重、不重抽：全部为 0 时直接不抽，因此不会死循环。
## - 关键词失去后自动回到候选（破盾的圣盾算失去；隐身中的嘲讽仍算拥有）。
## - 反伤可叠加（上限 99），其余不可重复。
## - 同一技能一次抽多个时，每抽一个都重新计算。
## - 随机只用注入的 RNG（房主 effect_rng）；无 RNG 时不抽。

const KeywordRulesScript := preload("res://core/rules/keyword_rules.gd")


## 按技能的 2★ 选项抽：
## option = {keyword_chance: 20, keyword_pool: [{keyword, shares, max_stacks}, ...]}。
## 返回 {keyword, stacks, chance_roll, roll}；没抽到返回 {} 或 {keyword:""}。
static func draw_from_option(unit, option: Dictionary, rng) -> Dictionary:
	if unit == null or option.is_empty():
		return {}
	var pool = option.get("keyword_pool", [])
	if not (pool is Array) or (pool as Array).is_empty():
		return {}
	var chance := clampi(int(option.get("keyword_chance", 100)), 0, 100)
	if chance <= 0 or rng == null:
		return {}

	var entries := eligible_entries(unit, pool)
	if entries.is_empty():
		return {}

	var chance_roll := int(rng.randi_range(1, 100))
	if chance_roll > chance:
		return {"keyword": "", "chance_roll": chance_roll}

	var total := 0
	for entry in entries:
		total += _shares(entry)
	if total <= 0:
		return {"keyword": "", "chance_roll": chance_roll}

	var roll := int(rng.randi_range(1, total))
	var cursor := 0
	for entry in entries:
		cursor += _shares(entry)
		if roll > cursor:
			continue
		var keyword_id := str(entry.get("keyword", ""))
		var added: Dictionary = KeywordRulesScript.add_keyword(unit, keyword_id, 1)
		return {
			"keyword": keyword_id,
			"stacks": int(added.get("stacks", 0)),
			"chance_roll": chance_roll,
			"roll": roll,
		}
	return {"keyword": "", "chance_roll": chance_roll}


## 当前有效候选：未达到 max_stacks 的条目，保持词池顺序。
static func eligible_entries(unit, pool: Array) -> Array:
	var result: Array = []
	if unit == null:
		return result
	var seen: Dictionary = {}
	for entry in pool:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var keyword_id := str(entry.get("keyword", ""))
		if keyword_id == "" or seen.has(keyword_id):
			continue
		var max_stacks := maxi(1, int(entry.get("max_stacks", 1)))
		if KeywordRulesScript.stacks(unit, keyword_id) >= max_stacks:
			continue
		seen[keyword_id] = true
		result.append(entry)
	return result


## 当前有效份数；0 或负数视为不参与。
static func effective_shares(unit, entry: Dictionary) -> int:
	if typeof(entry) != TYPE_DICTIONARY:
		return 0
	var keyword_id := str(entry.get("keyword", ""))
	if keyword_id == "":
		return 0
	var max_stacks := maxi(1, int(entry.get("max_stacks", 1)))
	if KeywordRulesScript.stacks(unit, keyword_id) >= max_stacks:
		return 0
	return _shares(entry)


static func _shares(entry: Dictionary) -> int:
	return maxi(0, int(entry.get("shares", 1)))
