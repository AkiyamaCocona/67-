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
## - 荆棘 thorns：受到普攻伤害后对攻击者造成荆棘伤害；数值可叠加，上限 99。
##
## 2026-12-17 新增通用关键词：
## - 减伤 damage_cut：即将受到普通攻击伤害时使伤害减 N，最低到 1（圣盾先挡时不触发）。
##   只对普通棋子自身生效；技能、荆棘、百分比伤害暂不减。
##   数值按棋子星级由棋子数据 keyword_values_by_star 给出（目涅 1/2/3 星 = 2/4/6）；
##   不纳入内卷关键词随机池（保持已确认的五词条等概率不变）。
##
## 2026-12-28 新增通用关键词（用户下单；decisions/0045）：
## - 反击 counterattack：无参数、不可叠层（add_keyword 非 thorns 分支天然上限 1 层）。
##   实际掉血后若有敌方来源则反击一次（不消耗行动；不纳入内卷随机池）。
##   触发/结算顺序由 CombatResolution / AbilityRules 编排，这里只提供判定入口。
##
## 2026-12-29 新增通用关键词（按 spec 推荐默认）：
## - 闪避 dodge：数值 = 概率百分数（默认 30），不可叠层；可由棋子数据 keyword_unlocks 按星解锁。
##   判定与公开事件见 DodgeRules；这里只提供判定入口与固有词条解析。

const ProtectionShieldRulesScript := preload("res://core/rules/protection_shield_rules.gd")
const ActionRulesScript := preload("res://core/rules/action_rules.gd")
const KeywordUnlockRulesScript := preload("res://core/rules/keyword_unlock_rules.gd")

const FIRST_STRIKE := "first_strike"
const DIVINE_SHIELD := "divine_shield"
const TAUNT := "taunt"
const WINDFURY := "windfury"
const LIFESTEAL := "lifesteal"
const THORNS := "thorns"
const DAMAGE_CUT := "damage_cut"
const COUNTERATTACK := "counterattack"
const DODGE := "dodge"
const DODGE_DEFAULT_CHANCE := 30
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


## 兼容旧调用名（keyword_value = stacks）。
static func keyword_value(unit, keyword_id: String) -> int:
	return stacks(unit, keyword_id)


## 按词条规则获得一次：
## - 荆棘可叠加，数值相加并封顶 99；
## - 闪避取较大值（概率百分数，不把 30 压成 1；仍不可叠层）；
## - 其余不可重复：没有才加入 1 层，已有则不变（圣盾已破时等于刷新）。
static func add_keyword(unit, keyword_id: String, amount := 1) -> Dictionary:
	if unit == null or keyword_id == "":
		return {"added": false, "stacks": 0}
	var current := stacks(unit, keyword_id)
	if keyword_id == THORNS:
		var next := mini(MAX_THORNS, current + maxi(0, amount))
		unit.set_keyword(keyword_id, next)
		return {"added": next > current, "stacks": next}
	if keyword_id == DODGE:
		var dodge_next := maxi(current, maxi(0, amount))
		if dodge_next <= 0:
			return {"added": false, "stacks": current}
		unit.set_keyword(keyword_id, dodge_next)
		return {"added": dodge_next > current, "stacks": dodge_next}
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


## 棋子数据里 `keyword_values_by_star[star]` 的覆盖值（键 "1"/"2"/"3"，兼容 int 键）。
## 用于按星级给固有词条数值（如减伤 2/4/6）；缺失返回空字典。
static func star_keyword_values(data: Dictionary, star := 1) -> Dictionary:
	var result: Dictionary = {}
	if typeof(data) != TYPE_DICTIONARY:
		return result
	var raw_table = data.get("keyword_values_by_star", {})
	if typeof(raw_table) != TYPE_DICTIONARY:
		return result
	var table: Dictionary = raw_table
	var star_index := clampi(int(star), 1, 3)
	var entry: Variant = null
	if table.has(str(star_index)):
		entry = table[str(star_index)]
	elif table.has(star_index):
		entry = table[star_index]
	if typeof(entry) != TYPE_DICTIONARY:
		return result
	for key in entry:
		var keyword_id := str(key)
		if keyword_id != "":
			result[keyword_id] = maxi(1, int(entry[key]))
	return result


## 棋子数据里某关键词的固有值：keyword_values_by_star[star] → keyword_values → fallback。
static func innate_keyword_amount(data: Dictionary, star: int, keyword_id: String, fallback := 1) -> int:
	var raw_values = data.get("keyword_values", {})
	var values: Dictionary = raw_values if typeof(raw_values) == TYPE_DICTIONARY else {}
	var star_values := star_keyword_values(data, star)
	var amount := maxi(1, int(values.get(keyword_id, fallback)))
	if star_values.has(keyword_id):
		amount = maxi(1, int(star_values[keyword_id]))
	return amount


## 棋子数据里的固有词条：traits + keyword_unlocks 解锁的关键词 + 可选 keyword_values。
## 传入 star 时优先用 keyword_values_by_star 的星级覆盖值；base traits 优先、不重复。
static func innate_keywords(data: Dictionary, star := 1) -> Dictionary:
	var result: Dictionary = {}
	if typeof(data) != TYPE_DICTIONARY:
		return result
	for value in data.get("traits", []):
		var keyword_id := str(value)
		if keyword_id != "":
			result[keyword_id] = innate_keyword_amount(data, star, keyword_id, 1)
	for keyword_id in KeywordUnlockRulesScript.unlocked_keyword_ids(data, star):
		if keyword_id != "" and not result.has(keyword_id):
			result[keyword_id] = innate_keyword_amount(data, star, keyword_id, 1)
	return result


## 三合/备战席字典版：已有词条按星级覆盖值改写；keyword_unlocks 解锁且缺失的关键词按星级补入。
static func apply_star_keyword_values(values: Dictionary, data: Dictionary, star: int) -> Dictionary:
	var result: Dictionary = values.duplicate(true) if typeof(values) == TYPE_DICTIONARY else {}
	var star_values := star_keyword_values(data, star)
	for keyword_id in star_values:
		if result.has(keyword_id) and int(result[keyword_id]) > 0:
			result[keyword_id] = maxi(1, int(star_values[keyword_id]))
	for keyword_id in KeywordUnlockRulesScript.unlocked_keyword_ids(data, star):
		if not result.has(keyword_id) or int(result[keyword_id]) <= 0:
			result[keyword_id] = innate_keyword_amount(data, star, keyword_id, 1)
	return result


## 单位版：部署/三合生成单位时，把该棋子该星级的固有词条值同步到已有词条上；
## 只为 keyword_unlocks 解锁且当前缺失的关键词补写（不复活已消耗的 base traits）。
static func apply_innate_star_values(unit, data: Dictionary) -> void:
	if unit == null:
		return
	var star := int(unit.star)
	var star_values := star_keyword_values(data, star)
	for keyword_id in star_values:
		if unit.has_trait(keyword_id):
			unit.set_keyword(keyword_id, maxi(1, int(star_values[keyword_id])))
	for keyword_id in KeywordUnlockRulesScript.unlocked_keyword_ids(data, star):
		if not unit.has_trait(keyword_id):
			unit.set_keyword(keyword_id, innate_keyword_amount(data, star, keyword_id, 1))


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


## 通用关键词「反击」：拥有即触发（无参数，按 has_keyword 口径）。
static func has_counterattack(unit) -> bool:
	return has_keyword(unit, COUNTERATTACK)


## 通用关键词「闪避」：拥有即可能闪避（数值 = 概率百分数）。
static func has_dodge(unit) -> bool:
	return has_keyword(unit, DODGE)


## 闪避概率（百分数，0..100）；没有关键词为 0。
static func dodge_chance(unit) -> int:
	if unit == null or not has_keyword(unit, DODGE):
		return 0
	return clampi(keyword_value(unit, DODGE), 0, 100)


## 荆棘数值（层数）；没有为 0。
static func thorns_value(unit) -> int:
	return mini(MAX_THORNS, stacks(unit, THORNS))


static func has_damage_cut(unit) -> bool:
	return has_keyword(unit, DAMAGE_CUT)


## 减伤数值；只对普通棋子自身生效（英雄没有该减伤，返回 0）。
## 目涅 1/2/3 星分别为 2/4/6，由棋子数据 keyword_values_by_star 给出。
static func damage_cut_value(unit) -> int:
	if unit == null or bool(unit.is_hero):
		return 0
	if not has_keyword(unit, DAMAGE_CUT):
		return 0
	return maxi(0, stacks(unit, DAMAGE_CUT))


## 普通攻击的减伤入口：把即将造成的普攻伤害减 N，最低到 1；原始伤害 <= 0 保持 0。
## 仅用于普攻；技能伤害、荆棘、百分比伤害不走这里。圣盾判断在调用方先行处理。
static func reduce_basic_attack_damage(target, amount: int) -> int:
	var raw := maxi(0, int(amount))
	if raw <= 0:
		return 0
	var cut := damage_cut_value(target)
	if cut <= 0:
		return raw
	return maxi(1, raw - cut)


## 嘲讽是否正在生效：拥有且存活、未隐身、且未被保护罩压制
## （画地为牢罩内嘲讽失效；读取 payload.nullifies_taunt，缺省 true）。
static func taunt_active(unit) -> bool:
	if unit == null or not unit.is_alive():
		return false
	if not has_keyword(unit, TAUNT):
		return false
	if ProtectionShieldRulesScript.nullifies_taunt(unit):
		return false
	return not unit.is_stealthed()


## 免疫嘲讽（保留标签；目前没有棋子拥有）。
static func is_taunt_immune(unit) -> bool:
	return has_trait(unit, TAUNT_IMMUNE)


## 本回合最多能普攻几次：风怒 2 次，否则 1 次（统一走 ActionRules）。
static func max_attacks(unit) -> int:
	return ActionRulesScript.max_attacks(unit)


## 本回合还剩几次普攻（含三头六臂等独立额度与风怒第二击）。
static func attacks_left(unit) -> int:
	return ActionRulesScript.attacks_left(unit)


## 是否还能在「本回合已行动」之后追加一次普攻（风怒第二击 / 移动后攻击 / 独立额度）。
static func can_attack_extra(unit) -> bool:
	return ActionRulesScript.can_attack_extra(unit)
