class_name ActionWindow
extends RefCounted

## Demo/原型实现（M1-04），不作为正式代码基线；正式实现另行指派。
## 当前回合方的可行动集合。
## 规则见 docs/02 §5：没有队列、没有速度排序，玩家可任意选择顺序。
## 只负责“谁可以行动”；具体移动/攻击/技能合法性仍由对应规则校验。

const ActionRulesScript = preload("res://core/rules/action_rules.gd")


## 返回当前回合方所有可行动单位。
## 保持输入数组顺序，不做任何速度/ID 排序；展示顺序由 UI 决定。
static func get_actionable_units(units: Array, active_side: String) -> Array:
	var result: Array = []
	for unit in units:
		if is_actionable(unit, active_side):
			result.append(unit)
	return result


## 单位是否属于当前回合方且满足 M1-04 的可行动条件。
static func is_actionable(unit, active_side: String) -> bool:
	if unit == null:
		return false
	if unit.side != active_side:
		return false
	return ActionRulesScript.can_act(unit)
