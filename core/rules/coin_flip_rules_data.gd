class_name CoinFlipRulesData
extends RefCounted

## 卵神两被动的纯数据叶子（2026-12-22 用户定稿）：
##   以石击卵？= on_basic_attack + target_rarity_or_star_gte_self + 输出向硬币；
##   以卵击石？= on_basic_attacked + source_rarity_and_star_lte_self + 受击向硬币。
## 只做「是否生效 / 倍率 / 取整 / 条件」的纯函数，不掷骰、不碰场景树、不写状态。
## 任何按 piece.id 的分支都禁止；全部由效果 type / direction / condition 数据驱动。

const EFFECT_TYPE := "coin_flip_damage_modifier"
const TRIGGER_OUT := "on_basic_attack"
const TRIGGER_IN := "on_basic_attacked"
const CONDITION_TARGET_GTE := "target_rarity_or_star_gte_self"
const CONDITION_SOURCE_LTE := "source_rarity_and_star_lte_self"
const DIRECTION_OUT := "out"
const DIRECTION_IN := "in"
const ROUNDING_CEIL := "ceil"
const RESULT_HEADS := "heads"
const RESULT_TAILS := "tails"


## 从一条被动能力里取指定方向的效果；类型 / 方向不匹配返回空字典。
static func effect_for(ability: Dictionary, direction: String) -> Dictionary:
	var raw = ability.get("effects", [])
	if not (raw is Array):
		return {}
	for item in (raw as Array):
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var effect: Dictionary = item
		if str(effect.get("type", "")) != EFFECT_TYPE:
			continue
		if str(effect.get("direction", "")) != direction:
			continue
		return effect
	return {}


## 硬币某一面的倍率分子 / 分母；缺字段回退 1/1（不改变伤害）。
static func multiplier_for(effect: Dictionary, result: String) -> Dictionary:
	var raw = effect.get(result, {})
	if typeof(raw) != TYPE_DICTIONARY:
		return {"num": 1, "den": 1}
	var branch: Dictionary = raw
	var num := maxi(0, int(branch.get("num", 1)))
	var den := maxi(1, int(branch.get("den", 1)))
	return {"num": num, "den": den}


## raw * num / den，按数据 rounding 取整。只支持 ceil（定稿）；其余按向下取整。
## 整数运算避免浮点误差；原始伤害 <= 0 或倍率非法时返回 0。
static func apply_multiplier(raw: int, num: int, den: int, rounding: String) -> int:
	if raw <= 0 or num <= 0 or den <= 0:
		return 0
	var numerator: int = raw * num
	if rounding == ROUNDING_CEIL:
		return (numerator + den - 1) / den
	return numerator / den


## 条件判定：other 必须是「敌方普通棋子」（英雄、友方、空都拒绝）。
## 比较的是攻击瞬间的当前 rarity / star，含等于（>= / <=）。
static func condition_met(condition: String, self_unit, other_unit) -> bool:
	if self_unit == null or other_unit == null:
		return false
	if bool(other_unit.is_hero):
		return false
	if str(other_unit.side) == str(self_unit.side):
		return false
	var other_rarity := int(other_unit.rarity)
	var other_star := int(other_unit.star)
	var self_rarity := int(self_unit.rarity)
	var self_star := int(self_unit.star)
	if condition == CONDITION_TARGET_GTE:
		return other_rarity >= self_rarity or other_star >= self_star
	if condition == CONDITION_SOURCE_LTE:
		return other_rarity <= self_rarity and other_star <= self_star
	return false


## 本次生效的取整方式（缺省 ceil）。
static func rounding_of(effect: Dictionary) -> String:
	return str(effect.get("rounding", ROUNDING_CEIL))
