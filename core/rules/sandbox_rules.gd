class_name SandboxRules
extends RefCounted

## 单机沙盒规则（纯逻辑）：从破解棋子库生成任意棋子、清空。
##
## 已确认（docs/11 §2.1、待确认机制 N11/N13）：
## - 只在 match_mode = "sandbox" 时接受；联机模式一律拒绝。
## - 不受阵营、商店池、金币、部署区、棋盘上限限制；可放任意一方、任意空格。
## - 可自选星级（三合星级 1–3），属性按 StarRules 成长。
## - 「立即行动」关闭时新棋子带召唤失调（先攻词条除外）；开启时当回合可行动。
## - 不触发三合/宝箱：沙盒要的是精确星级。
##
## 不碰场景树、输入、网络、文件 IO。

const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const StarRulesScript := preload("res://core/rules/star_rules.gd")
const MergeRulesScript := preload("res://core/rules/merge_rules.gd")
const ChestRulesScript := preload("res://core/rules/chest_rules.gd")
const KeywordRulesScript := preload("res://core/rules/keyword_rules.gd")
const StealthRulesScript := preload("res://core/rules/stealth_rules.gd")
const ProtectionShieldRulesScript := preload("res://core/rules/protection_shield_rules.gd")
const ImmobilizeRulesScript := preload("res://core/rules/immobilize_rules.gd")
const FreezeRulesScript := preload("res://core/rules/freeze_rules.gd")

const ERR_NO_MATCH := "ERR_NO_MATCH"
const ERR_NOT_SANDBOX := "ERR_NOT_SANDBOX"
const ERR_PHASE := "ERR_PHASE"
const ERR_PENDING_MERGE := MergeRulesScript.ERR_PENDING_MERGE
const ERR_PENDING_CHEST := ChestRulesScript.ERR_PENDING_CHEST
const ERR_INVALID_SIDE := "ERR_INVALID_SIDE"
const ERR_INVALID_CELL := "ERR_INVALID_CELL"
const ERR_OCCUPIED := "ERR_OCCUPIED"
const ERR_UNKNOWN_PIECE := "ERR_UNKNOWN_PIECE"
const ERR_HERO_NOT_EDITABLE := "ERR_HERO_NOT_EDITABLE"


## 生成一枚棋子到指定一方的空格。immediate_action = true 时跳过召唤失调。
static func spawn_piece(
	state,
	side: String,
	cell: Vector2i,
	piece_id: String,
	star: int,
	pieces: Dictionary,
	immediate_action := false,
	abilities: Dictionary = {}
) -> Dictionary:
	var gate := _check(state)
	if not gate.ok:
		return gate
	var player = state.get_player(side)
	if player == null:
		return _fail(ERR_INVALID_SIDE)
	if not state.board.is_inside(cell):
		return _fail(ERR_INVALID_CELL)
	if state.board.is_occupied(cell):
		return _fail(ERR_OCCUPIED)

	var piece: Dictionary = pieces.get(piece_id, {})
	if piece.is_empty():
		return _fail(ERR_UNKNOWN_PIECE)
	if bool(piece.get("is_hero", false)):
		return _fail(ERR_HERO_NOT_EDITABLE)

	var clamped_star: int = clampi(int(star), 1, StarRulesScript.MAX_STAR)
	var unit_id := _next_unit_id(player, piece_id)
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, piece_id, piece, side, cell, clamped_star)
	unit.entry_seq = state.next_entry_seq()
	StarRulesScript.apply_to_unit(unit, piece, state.star_scaling)
	StealthRulesScript.apply_on_deploy(unit, abilities)
	if not immediate_action:
		KeywordRulesScript.mark_summoned(unit)
	if not state.board.place(unit_id, cell):
		return _fail(ERR_OCCUPIED)
	player.add_unit(unit)
	return {
		"ok": true,
		"error_code": "",
		"unit_id": unit_id,
		"side": side,
		"cell": cell,
		"star": clamped_star,
	}


## 清空双方棋盘上的普通棋子与备战席；保留英雄。
## 返回 {ok, error_code, removed}；removed 为移除的普通棋子数。
static func clear_units(state) -> Dictionary:
	var gate := _check(state)
	if not gate.ok:
		return gate
	var removed := 0
	for side in ["player", "enemy"]:
		var player = state.get_player(side)
		if player == null:
			continue
		for unit in player.board_units():
			if unit == null or bool(unit.is_hero):
				continue
			ProtectionShieldRulesScript.end_shield_on_unit(state, unit, "removed")
			ImmobilizeRulesScript.end_on_unit(state, unit, "removed")
			FreezeRulesScript.clear_on_unit(state, unit, "removed")
			state.board.remove_at(unit.pos)
			player.remove_unit(str(unit.battle_unit_id))
			state.clear_marks_targeting(str(unit.battle_unit_id))
			removed += 1
		player.clear_bench()
	return {"ok": true, "error_code": "", "removed": removed}


## 沙盒命令公共 gate（供沙盒规则各模块复用；错误码与返回结构同 _check）。
static func check_state(state) -> Dictionary:
	return _check(state)


static func _check(state) -> Dictionary:
	if state == null:
		return _fail(ERR_NO_MATCH)
	if not state.is_sandbox():
		return _fail(ERR_NOT_SANDBOX)
	if state.is_match_over() or state.phase != MatchFlowScript.PHASE_TURN_ACTIONS:
		return _fail(ERR_PHASE)
	if state.is_pending_merge():
		return _fail(ERR_PENDING_MERGE)
	if state.is_pending_chest():
		return _fail(ERR_PENDING_CHEST)
	return {"ok": true, "error_code": ""}


static func _next_unit_id(player, piece_id: String) -> String:
	player.unit_serial = int(player.unit_serial) + 1
	return "%s_sbx_%s_%d" % [player.side, piece_id, int(player.unit_serial)]


static func _fail(error_code: String) -> Dictionary:
	return {
		"ok": false,
		"error_code": error_code,
		"unit_id": "",
		"side": "",
		"cell": Vector2i(-1, -1),
		"star": 0,
		"removed": 0,
	}
