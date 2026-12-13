class_name KeywordRules
extends RefCounted

## 通用词条（traits）的规则入口。词条效果集中在这里，棋子只配置 id。
## 先攻 first_strike：棋子上场当回合不受召唤失调影响（部署/三合/沙盒等所有上场方式）。

const FIRST_STRIKE := "first_strike"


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
