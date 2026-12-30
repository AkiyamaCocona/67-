class_name MoveThresholdRules
extends RefCounted

## 低血移动阈值（数据驱动，不按棋子 / 技能 id 判断；推荐默认，待用户拍板）：
## - 胖子「减肥」hp_threshold_move：type="passive" + effects 内 type 匹配。
## - 判定：整数比较 `int(unit.hp) * 100 <= int(unit.max_hp) * int(effect.hp_percent)`
##   （hp ≤ 50% 含等于；取当前 hp / 当前 max_hp；不取整不浮点）。
## - 有效移动：effective_mov = max(unit.mov, 满足阈值时的 effect.mov)；
##   无 abilities / 无匹配 / 不满足 → 原 unit.mov（旧调用完全不变）。
## - 动态生效：三合升星 / 治疗 / 机关调整 hp/max_hp 后自动按当前值重算。
## - 法天象地形态移动走自身内圈规则，不叠加本覆盖（默认边缘）。
## - 纯逻辑叶子：不碰场景树 / 输入 / 网络 / 文件 IO / 随机，不 preload 其它规则。

const EFFECT_HP_THRESHOLD_MOVE := "hp_threshold_move"


static func effect_for(ability: Dictionary) -> Dictionary:
	if typeof(ability) != TYPE_DICTIONARY:
		return {}
	if str(ability.get("type", "")) != "passive":
		return {}
	var raw = ability.get("effects", [])
	if typeof(raw) != TYPE_ARRAY:
		return {}
	for item in raw:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		if str((item as Dictionary).get("type", "")) == EFFECT_HP_THRESHOLD_MOVE:
			return item
	return {}


## 当前 hp 是否不超过上限的 hp_percent%（整数比较，含等于）。
## 防卫：unit 为空 / effect 为空 / percent<=0 / hp<=0（已死）/ max_hp<=0 一律不触发，
## 避免 hp<=0（尤其负值）或 max_hp<=0 时公式误判 true。
static func threshold_met(unit, effect: Dictionary) -> bool:
	if unit == null or effect.is_empty():
		return false
	if int(unit.hp) <= 0 or int(unit.max_hp) <= 0:
		return false
	var percent := int(effect.get("hp_percent", 0))
	if percent <= 0:
		return false
	return int(unit.hp) * 100 <= int(unit.max_hp) * percent


## 满足阈值时的移动覆盖值；无匹配 / 不满足返回 0。
static func override_mov(unit, abilities: Dictionary) -> int:
	if unit == null or abilities.is_empty():
		return 0
	for ability_id in unit.abilities:
		var raw = abilities.get(str(ability_id), null)
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var effect := effect_for(raw)
		if effect.is_empty():
			continue
		if threshold_met(unit, effect):
			return maxi(int(effect.get("mov", 0)), 0)
	return 0


## 当前有效移动值：基础 mov 与阈值覆盖取较大值（无 abilities 时等于 unit.mov）。
static func effective_mov(unit, abilities: Dictionary = {}) -> int:
	if unit == null:
		return 0
	return maxi(int(unit.mov), override_mov(unit, abilities))
