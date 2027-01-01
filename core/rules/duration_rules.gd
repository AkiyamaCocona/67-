class_name DurationRules
extends RefCounted

## 统一持续效果计时（2026-12-15 用户确认）。
##
## - 所有“持续 N 回合”效果都注册在 BattleUnit.timed_effects；
##   owner_side = 效果拥有者（单位所属方 / 火眼金睛施法者方 / 七十二变猴哥方）。
## - 只在该效果拥有者的对手回合结束时扣 1（owner_side != ending_side），
##   等价于拥有者下一个回合开始前结算；不再每个半回合扣。
## - 由 MatchFlow.end_turn 在回合结束被动之后、死亡检查之前调用一次；
##   单位按入场顺序（entry_seq）排序，同一单位内按效果注册顺序。
## - 挂起（被变身 suspend）的条目照常倒计；到期统一移除并产出事件。
## - 不碰场景树、输入、网络、文件 IO。

const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const ProtectionShieldRulesScript := preload("res://core/rules/protection_shield_rules.gd")
const StatusSealRulesScript := preload("res://core/rules/status_seal_rules.gd")

const MAX_TURNS := 12
## 定身术（ImmobilizeRules.EFFECT_KIND）：叶子计时模块不 preload 规则，直接用 kind 字面量。
const IMMOBILIZE_KIND := "immobilize"
## 雪中迷途（TargetConfusionRules.EFFECT_KIND）：同一口径，直接字面量。
const TARGET_CONFUSION_KIND := "target_confusion"
## 通用冻结（Q13 B）由 FreezeRules.tick_turn_end 在拥有者自己回合结束独立倒计，
## 不走本文件的对手回合倒计；跳过以免双重递减。
const FREEZE_KIND := "freeze"


## 数据效果声明的完整回合数：优先 duration_turns；旧字段 own_turns/enemy_turns 兼容换算。
static func turns_for_effect(effect: Dictionary) -> int:
	if effect.is_empty():
		return 0
	if effect.has("duration_turns"):
		return maxi(0, int(effect.get("duration_turns", 0)))
	var own := maxi(0, int(effect.get("own_turns", 0)))
	var enemy := maxi(0, int(effect.get("enemy_turns", 0)))
	if own <= 0 and enemy <= 0:
		return 0
	return maxi(1, own if own > 0 else enemy)


## 在某方回合结束时结算持续效果（该方是拥有者的对手时扣 1）。
## 返回事件数组；到期事件带 kind / unit_id / owner_side 等公开信息。
static func tick_turn_end(state, ending_side: String) -> Array:
	var events: Array = []
	if state == null:
		return events
	for unit in state.units_by_entry():
		if unit == null:
			continue
		var expired: Array = []
		for effect in unit.timed_effects:
			if typeof(effect) != TYPE_DICTIONARY:
				continue
			var kind := str(effect.get("kind", ""))
			if kind == FREEZE_KIND:
				continue
			var owner_side := str(effect.get("owner_side", unit.side))
			# 先清理失效标记（目标死亡 / 离场 / 变成友方），不等待倒计。
			if kind == "mark" and not _mark_target_valid(state, unit, effect):
				expired.append({"effect": effect, "reason": "invalid_target"})
				continue
			# 保护罩：目标死亡 / 离开原格 / 移除时立即结束（含英雄罩）。
			if kind == ProtectionShieldRulesScript.EFFECT_KIND:
				var invalid_reason := ProtectionShieldRulesScript.shield_invalid_reason(
					state, unit, effect
				)
				if invalid_reason != "":
					expired.append({"effect": effect, "reason": invalid_reason})
					continue
			# 定身：目标死亡 / 离场时立即清理（不等倒计），产出 immobilize_cleared。
			if kind == IMMOBILIZE_KIND:
				var invalid_reason := _immobilize_invalid_reason(state, unit)
				if invalid_reason != "":
					expired.append({"effect": effect, "reason": invalid_reason})
					continue
			if owner_side == ending_side:
				continue
			effect["remaining_turns"] = int(effect.get("remaining_turns", 0)) - 1
			if int(effect.get("remaining_turns", 0)) <= 0:
				expired.append({"effect": effect, "reason": "expired"})
		for item in expired:
			var effect: Dictionary = item["effect"]
			var kind := str(effect.get("kind", ""))
			var effect_id := int(effect.get("id", -1))
			var reason := str(item.get("reason", "expired"))
			if kind == "transform":
				var before_id := str(unit.battle_unit_id)
				var cell: Vector2i = unit.pos
				unit.restore_from_transform(effect)
				unit.remove_timed_effect_by_id(effect_id)
				events.append({
					"type": "transform_ended",
					"unit_id": before_id,
					"side": str(unit.side),
					"cell": cell,
					"restored_def_id": str(unit.def_id),
					"restored_star": int(unit.star),
					"restored_atk": int(unit.atk),
					"restored_keywords": unit.keyword_stacks.duplicate(true),
					"hp": int(unit.hp),
					"max_hp": int(unit.max_hp),
					"died": bool(unit.hp <= 0),
					"reason": reason,
				})
				continue
			unit.remove_timed_effect_by_id(effect_id)
			if kind == ProtectionShieldRulesScript.EFFECT_KIND:
				events.append(ProtectionShieldRulesScript.end_event(unit, effect, reason))
			elif kind == "stealth":
				events.append({
					"type": "stealth_expired",
					"unit_id": str(unit.battle_unit_id),
					"owner_side": str(effect.get("owner_side", unit.side)),
					"reason": reason,
				})
			elif kind == "mark":
				events.append({
					"type": "mark_expired",
					"unit_id": str(unit.battle_unit_id),
					"owner_side": str(effect.get("owner_side", unit.side)),
					"reason": reason,
				})
			elif kind == IMMOBILIZE_KIND:
				# 定身到期 / 失效：注销状态印章「定」（序号不回退）。
				StatusSealRulesScript.unregister(unit, StatusSealRulesScript.KEY_DING)
				# 到期 / 失效统一公开事件；reason: expired / target_died / removed。
				events.append({
					"type": "immobilize_expired" if reason == "expired" \
						else "immobilize_cleared",
					"unit_id": str(unit.battle_unit_id),
					"side": str(unit.side),
					"owner_side": str(effect.get("owner_side", unit.side)),
					"reason": reason,
					"effect_id": int(effect.get("id", -1)),
				})
			elif kind == TARGET_CONFUSION_KIND:
				# 雪中迷途：挂在敌方英雄上（owner_side=施法方），敌方下一个完整回合结束到期。
				events.append({
					"type": "confusion_expired",
					"target_side": str(unit.side),
					"owner_side": str(effect.get("owner_side", unit.side)),
					"reason": reason,
				})
			else:
				events.append({
					"type": "effect_expired",
					"kind": kind,
					"unit_id": str(unit.battle_unit_id),
					"owner_side": str(effect.get("owner_side", unit.side)),
					"reason": reason,
				})
	return events


## 定身目标是否仍在场且存活；否则到期前立即清理（target_died / removed）。
static func _immobilize_invalid_reason(state, unit) -> String:
	if unit == null or not unit.is_alive():
		return "target_died"
	if state == null or state.board == null:
		return ""
	if state.board.unit_at(unit.pos) != str(unit.battle_unit_id):
		return "removed"
	return ""


static func _mark_target_valid(state, caster, effect: Dictionary) -> bool:
	var target_id := str(effect.get("payload", {}).get("target_id", ""))
	if target_id == "":
		return false
	var target = state.find_unit(target_id)
	if target == null or not target.is_alive():
		return false
	if caster != null and str(target.side) == str(caster.side):
		return false
	if state.board == null or state.board.unit_at(target.pos) != target.battle_unit_id:
		return false
	return true
