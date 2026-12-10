extends Control

## 本地（单机/热座）回合流程接线：MatchDirector + TurnHud + 棋盘高亮 + 通用移动选择。
## main.tscn 只负责实例化它；联机模式不创建它。

const DIRECTOR_SCRIPT := preload("res://scripts/match/match_director.gd")
const HUD_SCRIPT := preload("res://scripts/match/turn_hud.gd")
const MOVE_CONTROLLER_SCRIPT := preload("res://scripts/match/move_controller.gd")
const MatchFlowScript := preload("res://core/rules/match_flow.gd")

## 右上角为「结束回合」预留的宽度（按钮 150 + 间距 16，未乘 ui）。
const RESERVED_WIDTH := 166.0

var director = null
var hud = null
var _board: Control = null
var _move_controller = null


## 建立对局与 HUD；失败返回 false。
func setup(board: Control) -> bool:
	_board = board
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	if is_instance_valid(_board):
		_board.unit_pressed.connect(_on_unit_pressed)
		_board.move_target_pressed.connect(_on_move_target_pressed)
		_board.selection_cancelled.connect(_on_selection_cancelled)

	director = DIRECTOR_SCRIPT.new()
	director.name = "MatchDirector"
	add_child(director)
	if not director.setup():
		director.queue_free()
		director = null
		return false

	_move_controller = MOVE_CONTROLLER_SCRIPT.new()
	_move_controller.setup(
		_board,
		director.state,
		Callable(self, "_can_move"),
		Callable(self, "_commit_move")
	)

	hud = HUD_SCRIPT.new()
	hud.name = "TurnHud"
	add_child(hud)
	hud.end_turn_pressed.connect(_on_end_turn_pressed)
	director.turn_started.connect(_on_turn_started)
	director.match_ended.connect(_on_match_ended)

	_on_turn_started(director.state.active_side, director.state.round)
	return true


func layout_for(screen_size: Vector2) -> void:
	if is_instance_valid(hud):
		hud.layout_for(screen_size)


## 单机/热座重赛：换新种子并完整重建对局，不切换场景。
func restart() -> bool:
	if director == null:
		return false
	if not director.restart(0):
		return false
	if _move_controller != null:
		_move_controller.bind_state(director.state)
	_clear_selection()
	_on_turn_started(director.state.active_side, director.state.round)
	return true


func _on_end_turn_pressed() -> void:
	if director == null or director.state == null:
		return
	if director.state.is_pending_chest():
		return
	_clear_selection()
	var result: Dictionary = director.end_turn()
	if not result.ok:
		push_warning("[LocalTurnFlow] end_turn rejected: " + str(result.get("error_code", "")))


## 当前行动方按顺序解锁下一格备战席（单机/热座）。
func unlock_bench_slot(index: int) -> Dictionary:
	if director == null:
		return {"ok": false, "error_code": "ERR_NO_MATCH"}
	return director.unlock_bench_slot(index)


## 当前行动方升级商店（单机/热座）；扣费与星级由 MatchDirector → ShopRules 校验。
func upgrade_shop() -> Dictionary:
	if director == null:
		return {"ok": false, "error_code": "ERR_NO_MATCH"}
	return director.upgrade_shop()


## 当前行动方手动刷新商店（1 金，清锁）。
func refresh_shop() -> Dictionary:
	if director == null:
		return {"ok": false, "error_code": "ERR_NO_MATCH"}
	return director.refresh_shop()


## 当前行动方切换整店锁定。
func set_shop_lock(locked: bool) -> Dictionary:
	if director == null or director.state == null:
		return {"ok": false, "error_code": "ERR_NO_MATCH"}
	return director.set_shop_lock(str(director.state.active_side), locked)


## 当前行动方购买棋子并放到棋盘友方区域或备战席。
func buy_piece(slot_index: int, target: Dictionary) -> Dictionary:
	if director == null:
		return {"ok": false, "error_code": "ERR_NO_MATCH"}
	return director.buy_piece(slot_index, target)


## 当前行动方把备战席棋子部署到友方区域。
func deploy_from_bench(bench_index: int, cell: Vector2i) -> Dictionary:
	if director == null:
		return {"ok": false, "error_code": "ERR_NO_MATCH"}
	return director.deploy_from_bench(bench_index, cell)


## 当前行动方出售棋盘上的己方普通棋子。
func sell_unit(unit_id: String) -> Dictionary:
	if director == null:
		return {"ok": false, "error_code": "ERR_NO_MATCH"}
	return director.sell_unit(unit_id)


## 当前行动方出售备战席上的己方普通棋子。
func sell_bench(bench_index: int) -> Dictionary:
	if director == null:
		return {"ok": false, "error_code": "ERR_NO_MATCH"}
	return director.sell_bench(bench_index)


## 当前行动方为三合一待放置棋子选落点。
func place_merged_piece(cell: Vector2i) -> Dictionary:
	if director == null or director.state == null:
		return {"ok": false, "error_code": "ERR_NO_MATCH"}
	return director.place_merged_piece(str(director.state.active_side), cell)


## 当前行动方打开宝箱。
func open_chest(index: int) -> Dictionary:
	if director == null:
		return {"ok": false, "error_code": "ERR_NO_MATCH"}
	return director.open_chest(index)


## 当前行动方从宝箱候选里选一张。
func choose_chest_reward(index: int, choice_index: int) -> Dictionary:
	if director == null:
		return {"ok": false, "error_code": "ERR_NO_MATCH"}
	return director.choose_chest_reward(index, choice_index)


## 当前行动方任意单位攻击合法目标；本地/热座直接由导演执行。
func attack_unit(attacker_id: String, target_id: String) -> Dictionary:
	if director == null:
		return {"ok": false, "error_code": "ERR_NO_MATCH", "events": []}
	return director.attack_unit(attacker_id, target_id)


func _on_turn_started(side: String, round: int) -> void:
	_clear_selection()
	if not is_instance_valid(hud):
		return
	hud.set_turn(side, round)
	hud.show_banner("你 的 回 合")
	if is_instance_valid(_board) and director != null:
		_board.set_actionable_units(director.actionable_unit_ids())


func _on_match_ended(winner: String) -> void:
	_clear_selection()
	if is_instance_valid(_board):
		_board.set_actionable_units([])
	if not is_instance_valid(hud):
		return
	hud.show_result(winner)


# ---------------------------------------------------------------------------
# Generic movement (local / hot-seat)
# ---------------------------------------------------------------------------

func _on_unit_pressed(unit_id: String) -> void:
	if _move_controller != null:
		_move_controller.select(unit_id)


func _on_move_target_pressed(cell: Vector2i) -> void:
	if _move_controller != null:
		_move_controller.commit(cell)


func _on_selection_cancelled() -> void:
	_clear_selection()


func _can_move() -> bool:
	if director == null or director.state == null:
		return false
	return not director.state.is_match_over() \
		and not director.state.is_pending_merge() \
		and not director.state.is_pending_chest() \
		and director.state.phase == MatchFlowScript.PHASE_TURN_ACTIONS


func _commit_move(unit_id: String, cell: Vector2i) -> bool:
	if director == null:
		return false
	var result: Dictionary = director.move_unit(unit_id, cell)
	if not result.ok:
		return false
	if is_instance_valid(_board):
		_board.move_unit(unit_id, cell)
		_board.set_actionable_units(director.actionable_unit_ids())
	return true


func _clear_selection() -> void:
	if _move_controller != null:
		_move_controller.clear()
	else:
		if is_instance_valid(_board):
			_board.clear_move_targets()


## 供主场景在开始拖拽/切换操作时清掉棋盘上的移动选择。
func clear_selection() -> void:
	_clear_selection()
