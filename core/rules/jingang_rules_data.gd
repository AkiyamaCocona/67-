extends RefCounted

## 猴哥 3★ 强化「金刚不坏之躯」纯数据叶子（2026-12-19）。
## 只做数据读取与数值换算：是否拥有、减半取整、绑定的状态印章键。
## 不碰场景树 / 输入 / 网络 / 随机 / 文件 IO；不按棋子 def_id 判断机制。
##
## 规则（用户已确认）：
## - 获得走筋斗云 3★ 随机池，去占位即可；同名不重复、三合去重、出售随猴哥原身份返池。
## - 按当前形态判定：has_enhancement 即生效（七十二变复制体也可用；变身期间原身挂起、
##   变回恢复）；不做 unit_id / origin 绑定（与救命毫毛不同）。
## - 减半对所有来源生效：普攻（含真伤）、英雄星级普攻、技能伤害、反伤。
## - 管线：圣盾 / 保护罩先挡 → damage_cut 减 N → 这里 max(1, ceil(amount/2)) → take_damage。

const ENHANCEMENT_ID := "monkey_enhance_jingang"
const EFFECT_TYPE := "incoming_damage_halve"
const DEFAULT_ROUNDING := "ceil"
const DEFAULT_MIN := 1


## 当前形态是否拥有金刚不坏（不做 origin 绑定，变身中按当前形态判定）。
static func has_jingang(unit) -> bool:
	return unit != null and unit.has_method("has_enhancement") \
		and unit.has_enhancement(ENHANCEMENT_ID)


## 强化数据里是否声明了减半效果（数据驱动，不按强化 id 判定机制）。
static func is_halve_ability(ability: Dictionary) -> bool:
	return not halve_effect(ability).is_empty()


## is_halve_ability 的表现层别名（供技能栏 / 介绍框按数据识别，不按 id 判断）。
static func is_jingang_ability(ability: Dictionary) -> bool:
	return is_halve_ability(ability)


## 取效果字典；没有返回空字典。
static func halve_effect(ability: Dictionary) -> Dictionary:
	if typeof(ability) != TYPE_DICTIONARY or ability.is_empty():
		return {}
	var effects = ability.get("effects", [])
	if not (effects is Array):
		return {}
	for effect in effects:
		if typeof(effect) == TYPE_DICTIONARY \
			and str(effect.get("type", "")) == EFFECT_TYPE:
			return effect
	return {}


static func rounding_for(effect: Dictionary) -> String:
	var value := str(effect.get("rounding", DEFAULT_ROUNDING))
	return value if value != "" else DEFAULT_ROUNDING


static func min_for(effect: Dictionary) -> int:
	return maxi(DEFAULT_MIN, int(effect.get("min", DEFAULT_MIN)))


## 减半数值：ceil(amount / 2)，最低 1。只支持 rounding = "ceil"（ConfigDB 校验）。
## 原值 <= 0 保持 0；调用方（UnitDamage.apply）已在圣盾 / 保护罩之后调用。
static func halve(amount: int, effect: Dictionary = {}) -> int:
	var raw := maxi(0, int(amount))
	if raw <= 0:
		return 0
	var result := raw
	if rounding_for(effect) == "ceil":
		result = ceili(float(raw) / 2.0)
	else:
		result = int(floor(float(raw) / 2.0))
	return maxi(min_for(effect), result)
