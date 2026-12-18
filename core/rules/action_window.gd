class_name ActionWindow
extends RefCounted

## Demo/原型实现（M1-04），不作为正式代码基线；正式实现另行指派。
## 当前回合方的可行动集合。
## 规则见 docs/02 §5：没有队列、没有速度排序，玩家可任意选择顺序。
## 只负责“谁可以行动（任意剩余行动类别）”；具体移动/攻击/技能合法性仍由对应规则校验：
## - 默认单位：未行动且未召唤失调；
## - 独立额度单位（如三头六臂）：move / attack / action_skill 任一类别仍有剩余额度。
## 分类别可用性请用 can_category() / ActionRules.can_move / can_attack / can_use_action_skill。

const ActionRulesScript = preload("res://core/rules/action_rules.gd")


## 返回当前回合方所有可行动单位。
## 保持输入数组顺序，不做任何速度/ID 排序；展示顺序由 UI 决定。
static func get_actionable_units(units: Array, active_side: String) -> Array:
	var result: Array = []
	for unit in units:
		if is_actionable(unit, active_side):
			result.append(unit)
	return result


## 单位是否属于当前回合方且此刻仍有任意可用行动（不区分行动类别）。
static func is_actionable(unit, active_side: String) -> bool:
	if unit == null:
		return false
	if unit.side != active_side:
		return false
	return ActionRulesScript.can_act(unit)


## 单位属于当前回合方且某一类行动此刻可用（category: ActionRules.ACTION_*）。
## 供 UI / 联机命令提前拦截：move / attack / action_skill。
## attack 与 AttackRules._can_act_now 一致：包含风怒第二击 / 追加上限（can_attack_extra）。
static func can_category(unit, active_side: String, category: String) -> bool:
	if unit == null or unit.side != active_side:
		return false
	match category:
		ActionRulesScript.ACTION_MOVE:
			return ActionRulesScript.can_move(unit)
		ActionRulesScript.ACTION_ATTACK:
			return ActionRulesScript.can_attack(unit) \
				or ActionRulesScript.can_attack_extra(unit)
		ActionRulesScript.ACTION_SKILL:
			return ActionRulesScript.can_use_action_skill(unit)
		_:
			return false
