class_name KeywordRules
extends RefCounted

## 通用词条（traits）的规则入口。词条效果集中在这里，棋子只配置 id。
##
## 先攻 first_strike：棋子上场当回合不受召唤失调影响（部署/三合/沙盒等所有上场方式）。
##
## 2026-12-14 用户确认的五种战斗词条：
## - 圣盾 divine_shield：全额抵挡下一次伤害，然后破碎；一次性，多来源只刷新。
## - 嘲讽 taunt：射程内的敌方普攻必须先选它；隐身时失效；永久直到失去。
## - 风怒 windfury：每回合最多普攻两次。
## - 吸血 lifesteal：普攻造成伤害后回复；打普通棋子回自己，打英雄回己方英雄。
## - 反伤 thorns：受到普攻伤害后对攻击者反伤；数值可叠加，上限 99。

const FIRST_STRIKE := "first_strike"
const DIVINE_SHIELD := "divine_shield"
const TAUNT := "taunt"
const WINDFURY := "windfury"
const LIFESTEAL := "lifesteal"
const THORNS := "thorns"
const TAUNT_IMMUNE := "taunt_immune"

const MAX_THORNS := 99


static func has_trait(unit, trait_id: String) -> bool:
	return unit != null and trait_id != "" and unit.traits.has(trait_id)


static func has_first_strike(unit) -> bool:
	return has_trait(unit, FIRST_STRIKE)


## 新上场单位：记录召唤；先攻单位不受召唤失调影响。
## 不重置 has_acted_this_turn：本回合行动次数不会因重新部署而增加。
static func mark_summoned(unit) -> void:
	if unit == null:
		return
	unit.summoned_this_turn = true
	unit.entered_board_this_turn = not has_first_strike(unit)


static func has_keyword(unit, keyword_id: String) -> bool:
	return has_trait(unit, keyword_id)


## 词条层数/数值；没有为 0。
static func stacks(unit, keyword_id: String) -> int:
	if unit == null:
		return 0
	return unit.keyword_value(keyword_id)


## 按词条规则获得一次：
## - 反伤可叠加，数值相加并封顶 99；
## - 其余不可重复：没有才加入 1 层，已有则不变（圣盾已破时等于刷新）。
static func add_keyword(unit, keyword_id: String, amount := 1) -> Dictionary:
	if unit == null or keyword_id == "":
		return {"added": false, "stacks": 0}
	var current := stacks(unit, keyword_id)
	if keyword_id == THORNS:
		var next := mini(MAX_THORNS, current + maxi(0, amount))
		unit.set_keyword(keyword_id, next)
		return {"added": next > current, "stacks": next}
	if current > 0:
		return {"added": false, "stacks": current}
	unit.set_keyword(keyword_id, 1)
	return {"added": true, "stacks": 1}


## 批量获得（三合/部署/快照）：按词条规则逐项合并。
static func add_keyword_set(unit, values: Dictionary) -> void:
	if unit == null or typeof(values) != TYPE_DICTIONARY:
		return
	for key in values:
		add_keyword(unit, str(key), int(values[key]))


## 棋子数据里的固有词条：traits + 可选 keyword_values（反伤数值等）。
static func innate_keywords(data: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	if typeof(data) != TYPE_DICTIONARY:
		return result
	var raw_values = data.get("keyword_values", {})
	var values: Dictionary = raw_values if typeof(raw_values) == TYPE_DICTIONARY else {}
	for value in data.get("traits", []):
		var keyword_id := str(value)
		if keyword_id != "":
			result[keyword_id] = maxi(1, int(values.get(keyword_id, 1)))
	return result


## 用完整关键词状态覆盖单位（三合/部署恢复）。
## 在应用强化词条之前调用；强化自带的 traits 会在之后重新加回。
static func restore_keyword_state(unit, values: Dictionary) -> void:
	if unit == null or typeof(values) != TYPE_DICTIONARY:
		return
	unit.traits.clear()
	unit.keyword_stacks.clear()
	for key in values:
		var keyword_id := str(key)
		var amount := maxi(0, int(values[key]))
		if keyword_id != "" and amount > 0:
			unit.set_keyword(keyword_id, amount)


static func remove_keyword(unit, keyword_id: String) -> bool:
	if unit == null or keyword_id == "":
		return false
	if not unit.has_trait(keyword_id):
		return false
	unit.set_keyword(keyword_id, 0)
	return true


static func has_divine_shield(unit) -> bool:
	return has_keyword(unit, DIVINE_SHIELD)


## 破盾：移除圣盾并返回是否真的破了。
static func break_divine_shield(unit) -> bool:
	return remove_keyword(unit, DIVINE_SHIELD)


static func has_windfury(unit) -> bool:
	return has_keyword(unit, WINDFURY)


static func has_lifesteal(unit) -> bool:
	return has_keyword(unit, LIFESTEAL)


## 反伤数值（层数）；没有为 0。
static func thorns_value(unit) -> int:
	return mini(MAX_THORNS, stacks(unit, THORNS))


## 嘲讽是否正在生效：拥有且存活、未隐身。
static func taunt_active(unit) -> bool:
	if unit == null or not unit.is_alive():
		return false
	if not has_keyword(unit, TAUNT):
		return false
	return not unit.is_stealthed()


## 免疫嘲讽（保留标签；目前没有棋子拥有）。
static func is_taunt_immune(unit) -> bool:
	return has_trait(unit, TAUNT_IMMUNE)


## 本回合最多能普攻几次：风怒 2 次，否则 1 次。
static func max_attacks(unit) -> int:
	return 2 if has_windfury(unit) else 1


## 本回合还剩几次普攻。
## - 已普攻过：按剩余次数算（风怒第二击）。
## - 已行动但没普攻：只有「移动后仍可普攻」的棋子在移动后保留攻击。
static func attacks_left(unit) -> int:
	if unit == null or not unit.is_alive():
		return 0
	var cap := max_attacks(unit)
	var made := maxi(0, int(unit.attacks_made_this_turn))
	if made > 0:
		return maxi(0, cap - made)
	if unit.has_acted_this_turn:
		if unit.moved_this_turn and unit.move_then_attack:
			return cap
		return 0
	return cap


## 是否还能在「本回合已行动」之后追加一次普攻（风怒第二击 / 移动后攻击）。
static func can_attack_extra(unit) -> bool:
	if unit == null or not unit.is_alive():
		return false
	if not unit.has_acted_this_turn:
		return false
	return attacks_left(unit) > 0
