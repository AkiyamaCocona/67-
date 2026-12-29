class_name EconomyRules
extends RefCounted

## 经济规则：测试模式固定重置；正式模式 3→10 重置。
## 无利息、无连胜/连败。
## 2026-12-29：金币上限被动加成（肾王）首次接入；2026-12-30 用户确认改为总上限封顶 999（见下），
## 不再是在基础上限之上无封顶叠加（旧口径已被替代）。
## 2026-12-30 用户确认：每回合金币**总上限封顶 999 金**（`GOLD_CAP_TOTAL_MAX`）：
## 正式模式 3→10 基础 + bonus 封顶 999；测试模式 100 + bonus 也封顶 999。
## （`GoldCapBonusRules.GOLD_CAP_BONUS_MAX = 999` 仅钳制 bonus 累计存储值，实际总上限在本文件封顶。）
## bonus 叠加细节仍为推荐默认、待用户拍板，见 `docs/待确认机制.md §27`。

## 每回合金币总上限（基础 + 永久上限加成之后的总量封顶；用户 2026-12-30 确认）。
const GOLD_CAP_TOTAL_MAX := 999


## 本回合发放 / 金币上限：基础值（正式 ramp 仍先按原逻辑封顶）+ 非负 bonus（默认 0 兼容旧调用），
## 再整体封顶 GOLD_CAP_TOTAL_MAX（999）。
## 未知 / 空 mode 保持旧行为返回 0（不单独发放 bonus）。
static func grant_for_turn(economy: Dictionary, own_turn_index: int, bonus: int = 0) -> int:
	var mode := str(economy.get("mode", ""))
	if mode == "fixed_reset":
		var fixed_total := int(economy.get("grant_per_turn", 0)) + maxi(0, bonus)
		return mini(fixed_total, GOLD_CAP_TOTAL_MAX)
	if mode == "ramp_reset":
		var first := int(economy.get("first_turn_grant", 0))
		var increment := int(economy.get("grant_increment", 0))
		var cap := int(economy.get("grant_cap", first))
		var turn_index := maxi(1, own_turn_index)
		var ramp_total := mini(first + (turn_index - 1) * increment, cap) + maxi(0, bonus)
		return mini(ramp_total, GOLD_CAP_TOTAL_MAX)
	# 未知 / 空 mode：不识别，返回 0（不把 bonus 单独发出去）。
	return 0


static func apply_turn_start(player, economy: Dictionary, own_turn_index: int) -> int:
	var bonus := int(player.gold_cap_bonus) if player != null else 0
	var grant := grant_for_turn(economy, own_turn_index, bonus)
	if bool(economy.get("reset_on_turn_start", true)):
		player.gold = grant
	else:
		player.gold += grant
	return grant


## 某玩家当前每回合金币上限（基础 + 永久上限加成，总封顶 999）；player 为空返回 0。
static func gold_cap_for_player(economy: Dictionary, player) -> int:
	if player == null:
		return 0
	return grant_for_turn(economy, int(player.own_turn_index), int(player.gold_cap_bonus))


static func max_turns_per_side(economy: Dictionary) -> int:
	return int(economy.get("max_turns_per_side", 30))


static func timeout_result(economy: Dictionary) -> String:
	return str(economy.get("timeout_result", "draw"))
