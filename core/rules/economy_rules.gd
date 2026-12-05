class_name EconomyRules
extends RefCounted

## 经济规则：测试模式固定重置；正式模式 3→10 重置。
## 无利息、无连胜/连败。


static func grant_for_turn(economy: Dictionary, own_turn_index: int) -> int:
	var mode := str(economy.get("mode", ""))
	if mode == "fixed_reset":
		return int(economy.get("grant_per_turn", 0))
	if mode == "ramp_reset":
		var first := int(economy.get("first_turn_grant", 0))
		var increment := int(economy.get("grant_increment", 0))
		var cap := int(economy.get("grant_cap", first))
		var turn_index := maxi(1, own_turn_index)
		return mini(first + (turn_index - 1) * increment, cap)
	return 0


static func apply_turn_start(player, economy: Dictionary, own_turn_index: int) -> int:
	var grant := grant_for_turn(economy, own_turn_index)
	if bool(economy.get("reset_on_turn_start", true)):
		player.gold = grant
	else:
		player.gold += grant
	player.xp += int(economy.get("xp_per_turn", 0))
	return grant


static func max_turns_per_side(economy: Dictionary) -> int:
	return int(economy.get("max_turns_per_side", 30))


static func timeout_result(economy: Dictionary) -> String:
	return str(economy.get("timeout_result", "draw"))
