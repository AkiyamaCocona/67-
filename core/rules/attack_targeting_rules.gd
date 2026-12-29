class_name AttackTargetingRules
extends RefCounted

## 普攻目标 / 射程 / 嘲讽 / 隐身 / 护罩筛选（2026-12-29 从 AttackRules 等价抽取，
## 保持 AttackRules 公开 API 不变并控制核心文件行数）。纯逻辑：不碰场景树、输入、网络。

const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const ActionRulesScript := preload("res://core/rules/action_rules.gd")
const TargetingRulesScript := preload("res://core/rules/targeting_rules.gd")
const TreasureRulesScript := preload("res://core/rules/treasure_rules.gd")
const StealthRulesScript := preload("res://core/rules/stealth_rules.gd")
const KeywordRulesScript := preload("res://core/rules/keyword_rules.gd")
const ProtectionShieldRulesScript := preload("res://core/rules/protection_shield_rules.gd")


## 当前可攻击目标：cell -> unit_id。
## 英雄可打敌方英雄/普通棋子；普通棋子只能打敌方普通棋子。
static func attack_targets(state, attacker, treasures := {}) -> Dictionary:
	return _apply_taunt(
		state, attacker, _legal_attack_targets(state, attacker, treasures), treasures
	)


## 攻击者射程覆盖的棋盘格（纯几何：不按目标、嘲讽、隐身过滤）。
static func attack_range_cells(state, attacker, treasures := {}) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if state == null or state.board == null or attacker == null:
		return result
	for cell in TargetingRulesScript.attack_cells(attacker, treasures):
		if state.board.is_inside(cell):
			result.append(cell)
	return result


## 不考虑嘲讽时的合法攻击目标：cell -> unit_id。
static func _legal_attack_targets(state, attacker, treasures := {}) -> Dictionary:
	var result: Dictionary = {}
	if state == null or state.board == null or attacker == null:
		return result
	if not _can_act_now(state, attacker):
		return result

	for cell in TargetingRulesScript.attack_cells(attacker, treasures):
		if not state.board.is_inside(cell):
			continue
		var target_id: String = state.board.unit_at(cell)
		if target_id == "":
			continue
		var target = state.find_unit(target_id)
		if not _is_enemy_alive(attacker, target):
			continue
		# 画地为牢等保护罩：罩内单位不能被任何普攻/技能选中（真视/无视嘲讽不穿透）。
		if ProtectionShieldRulesScript.blocks_targeting(target):
			continue
		# 隐身法：不能被敌方直接指向；火眼金睛 truesight 例外。
		if StealthRulesScript.blocks_targeting(attacker.side, target, attacker):
			continue
		# 逐格判射程：多格法天象地目标的每个 footprint 格单独判定，1×1 单位 cell == target.pos。
		if not TargetingRulesScript.can_attack_unit(attacker, target, treasures, cell):
			continue
		result[cell] = target_id
	return result


## 射程内生效中的嘲讽者：cell -> unit_id。
## UI 在玩家试图绕过嘲讽时用它闪烁提示；taunt_immune 的攻击者不受限制。
static func taunt_targets(state, attacker, treasures := {}) -> Dictionary:
	if KeywordRulesScript.is_taunt_immune(attacker) \
		or TreasureRulesScript.attack_ignores_taunt(attacker, treasures):
		return {}
	return _taunt_cells_of(state, _legal_attack_targets(state, attacker, treasures))


## 目标本来合法，只因射程内存在生效嘲讽而不可选（UI 提示用）。
static func blocked_by_taunt(state, attacker, target, treasures := {}) -> bool:
	if state == null or attacker == null or target == null:
		return false
	if KeywordRulesScript.is_taunt_immune(attacker) \
		or TreasureRulesScript.attack_ignores_taunt(attacker, treasures):
		return false
	if KeywordRulesScript.taunt_active(target):
		return false
	var legal := _legal_attack_targets(state, attacker, treasures)
	if not legal.values().has(str(target.battle_unit_id)):
		return false
	return not _taunt_cells_of(state, legal).is_empty()


## 从合法目标里筛出生效中的嘲讽者。
static func _taunt_cells_of(state, targets: Dictionary) -> Dictionary:
	var taunt_cells: Dictionary = {}
	for cell in targets:
		var target = state.find_unit(str(targets[cell]))
		if KeywordRulesScript.taunt_active(target):
			taunt_cells[cell] = targets[cell]
	return taunt_cells


## 攻击是否合法。UI 的准星和房主的命令校验共用这一套。
## target_cell = Vector2i(-1,-1) 哨兵时回退旧的「单位是否有任一合法格」行为；
## 指定格时只认该 footprint 格（嘲讽/护罩/隐身已在 attack_targets 里过滤）。
static func can_attack(
	state, attacker, target, treasures := {}, target_cell := Vector2i(-1, -1)
) -> bool:
	if target == null:
		return false
	var allowed := attack_targets(state, attacker, treasures)
	if target_cell != Vector2i(-1, -1):
		return str(allowed.get(target_cell, "")) == str(target.battle_unit_id)
	return allowed.values().has(str(target.battle_unit_id))


## 嘲讽：射程内存在可攻击的嘲讽者时，普攻只能选嘲讽者。
## taunt_immune 或宝器 ignore_taunt 的攻击者不受限制；隐身中的嘲讽者不算生效。
static func _apply_taunt(state, attacker, targets: Dictionary, treasures := {}) -> Dictionary:
	if targets.is_empty() or KeywordRulesScript.is_taunt_immune(attacker) \
		or TreasureRulesScript.attack_ignores_taunt(attacker, treasures):
		return targets
	var taunt_cells := _taunt_cells_of(state, targets)
	if taunt_cells.is_empty():
		return targets
	var filtered: Dictionary = {}
	for cell in targets:
		if taunt_cells.has(cell):
			filtered[cell] = targets[cell]
	return filtered


static func _can_act_now(state, unit) -> bool:
	if state == null or unit == null:
		return false
	if state.is_match_over() or state.phase != MatchFlowScript.PHASE_TURN_ACTIONS:
		return false
	if unit.side != state.active_side:
		return false
	# 类别化校验：默认“每回合一种行动”；独立额度（三头六臂）下普攻有自己的额度，
	# 且仍受风怒上限约束；风怒第二击 / 「移动后仍可普攻」由 can_attack_extra 覆盖。
	if ActionRulesScript.can_attack(unit):
		return true
	return ActionRulesScript.can_attack_extra(unit)


static func _is_enemy_alive(attacker, target) -> bool:
	if attacker == null or target == null:
		return false
	if attacker.side == target.side:
		return false
	return attacker.is_alive() and target.is_alive()
