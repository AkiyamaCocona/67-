extends Node

## 本地对局导演：读取 data/match，建立 MatchState，驱动 MatchFlow。
## 只服务单机/热座；联机必须由房主执行规则、客机应用快照（v1 尚未接入）。
## 不建 UI、不读输入、不画棋盘。

signal turn_started(side: String, round: int)
signal match_ended(winner: String)
signal unit_moved(unit_id: String, from_cell: Vector2i, to_cell: Vector2i)

const MatchStateScript := preload("res://core/model/match_state.gd")
const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const ActionWindowScript := preload("res://core/rules/action_window.gd")
const MovementRulesScript := preload("res://core/rules/movement_rules.gd")

const MATCH_ID := "standard_match"

var state = null
var economy: Dictionary = {}


## 读取配置并开局；失败返回 false，state 保持 null。
func setup() -> bool:
	var config = get_node_or_null("/root/ConfigDB")
	if config == null:
		return false

	var match_data: Dictionary = config.get_match(MATCH_ID)
	if match_data.is_empty():
		return false
	var board_data: Dictionary = config.get_board(str(match_data.get("board_id", "standard_8x8")))
	economy = config.get_economy(str(match_data.get("economy_id", "test_economy")))

	state = MatchStateScript.new()
	if not state.setup(match_data, config.heroes, board_data):
		state = null
		return false

	MatchFlowScript.start_match(state, economy)
	return true


## 结束当前方回合；结果字典与 MatchFlow 一致。
func end_turn() -> Dictionary:
	if state == null:
		return {"ok": false, "error_code": "ERR_NO_MATCH", "events": []}
	var result: Dictionary = MatchFlowScript.end_turn(state, state.active_side, economy)
	if not result.ok:
		return result

	for event in result.events:
		var event_type := str(event.get("type", ""))
		if event_type == "turn_start":
			turn_started.emit(str(event.get("side", "")), int(event.get("round", 1)))
		elif event_type == "match_end":
			match_ended.emit(str(event.get("winner", "")))
	return result


## 移动一枚当前方可行动的单位；成功后该单位本回合行动结束。
## 只校验、执行并标记，不碰视图/输入。
func move_unit(unit_id: String, target: Vector2i) -> Dictionary:
	if state == null:
		return _move_fail("ERR_NO_MATCH")
	if state.is_match_over() or state.phase != MatchFlowScript.PHASE_TURN_ACTIONS:
		return _move_fail("ERR_PHASE")

	var unit = state.find_unit(unit_id)
	if unit == null:
		return _move_fail("ERR_NO_UNIT")
	if unit.side != state.active_side:
		return _move_fail("ERR_NOT_YOUR_TURN")
	if not ActionWindowScript.is_actionable(unit, state.active_side):
		return _move_fail("ERR_CANNOT_ACT")

	var from_cell: Vector2i = unit.pos
	if not MovementRulesScript.move_unit(state.board, unit, target):
		return _move_fail("ERR_INVALID_MOVE")

	unit.mark_acted()
	unit_moved.emit(unit_id, from_cell, target)
	return {
		"ok": true,
		"error_code": "",
		"unit_id": unit_id,
		"from": from_cell,
		"to": target,
	}


func _move_fail(error_code: String) -> Dictionary:
	return {"ok": false, "error_code": error_code}


## 当前方可行动单位 id（ActionWindow：无队列、无速度排序）。
func actionable_unit_ids() -> Array:
	if state == null:
		return []
	var actionable: Array = ActionWindowScript.get_actionable_units(state.get_units(), state.active_side)
	var ids: Array = []
	for unit in actionable:
		ids.append(unit.battle_unit_id)
	return ids
