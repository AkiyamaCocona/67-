extends Control

## 本地（单机/热座）回合流程接线：MatchDirector + TurnHud + 棋盘高亮 + 通用移动选择。
## main.tscn 只负责实例化它；联机模式不创建它。

const DIRECTOR_SCRIPT := preload("res://scripts/match/match_director.gd")
const HUD_SCRIPT := preload("res://scripts/match/turn_hud.gd")
const MOVE_CONTROLLER_SCRIPT := preload("res://scripts/match/move_controller.gd")
const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const ActionGateRulesScript := preload("res://core/rules/action_gate_rules.gd")

## 右上角为「结束回合」预留的宽度（按钮 150 + 间距 16，未乘 ui）。
const RESERVED_WIDTH := 166.0

## 结束回合后的换手保护（毫秒）：期间忽略再次点击，防止热座双击连跳两方回合。
## 取值参考 Windows 双击判定（默认 500ms）；300ms 覆盖常见误双击，又不拖慢沙盒连续操作。
const END_TURN_HANDOFF_MS := 300

var director = null
var hud = null
var _board: Control = null
var _move_controller = null
var _ending_turn := false
var _end_turn_guard_active := false
var _end_turn_guard_until_ms := 0


## 建立对局与 HUD；失败返回 false。sandbox = true 时启用破解棋子库/自由摆放。
func setup(board: Control, sandbox := false) -> bool:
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
	if not director.setup(0, true, "sandbox" if sandbox else "standard"):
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

	set_process(false)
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
	_ending_turn = false
	_end_turn_guard_active = false
	set_process(false)
	if _move_controller != null:
		_move_controller.bind_state(director.state)
	_clear_selection()
	_on_turn_started(director.state.active_side, director.state.round)
	return true


func _on_end_turn_pressed() -> void:
	if director == null or director.state == null:
		return
	if _ending_turn or _end_turn_guard_active:
		return
	if _gate_error(ActionGateRulesScript.CMD_END_TURN) != "":
		return
	_clear_selection()
	_ending_turn = true
	_set_hud_enabled(false)
	var result: Dictionary = director.end_turn()
	if not bool(result.get("ok", false)):
		_ending_turn = false
		_sync_end_turn_enabled()
		return
	_ending_turn = false
	if not director.state.is_match_over():
		_start_end_turn_guard()


## 换手保护：成功后锁住结束回合 300ms，覆盖热座双击的第二下。
func _start_end_turn_guard() -> void:
	_end_turn_guard_active = true
	_end_turn_guard_until_ms = Time.get_ticks_msec() + END_TURN_HANDOFF_MS
	_set_hud_enabled(false)
	set_process(true)


func _process(_delta: float) -> void:
	if not _end_turn_guard_active:
		set_process(false)
		return
	if Time.get_ticks_msec() < _end_turn_guard_until_ms:
		return
	_end_turn_guard_active = false
	set_process(false)
	_sync_end_turn_enabled()


func _set_hud_enabled(value: bool) -> void:
	if is_instance_valid(hud):
		hud.set_enabled(value)


## 统一守卫矩阵：单机/热座以当前行动方作为 side。
func _gate_error(command: String, arg := -1) -> String:
	if director == null or director.state == null:
		return ActionGateRulesScript.ERR_NO_MATCH
	return ActionGateRulesScript.check(
		director.state, str(director.state.active_side), command, arg
	)


## 结束回合按钮的可用状态：匹配结束、宝箱/三合待处理、换手保护中置灰。
## 三合待放置也由矩阵置灰；落点后 main._sync_all() 会重新刷新，不会卡死。
func _sync_end_turn_enabled() -> void:
	if not is_instance_valid(hud) or director == null or director.state == null:
		return
	hud.set_enabled(
		_gate_error(ActionGateRulesScript.CMD_END_TURN) == ""
		and not _end_turn_guard_active
	)


## 供 main 在状态同步后统一刷新“现在能做什么”（A7 总开关）。
func refresh_action_state() -> void:
	_sync_end_turn_enabled()


## 当前行动方按顺序解锁下一格备战席（单机/热座）。
func unlock_bench_slot(index: int) -> Dictionary:
	var err := _gate_error(ActionGateRulesScript.CMD_UNLOCK_BENCH)
	if err != "":
		return {"ok": false, "error_code": err}
	return director.unlock_bench_slot(index)


## 当前行动方升级商店（单机/热座）；扣费与星级由 MatchDirector → ShopRules 校验。
func upgrade_shop() -> Dictionary:
	var err := _gate_error(ActionGateRulesScript.CMD_UPGRADE)
	if err != "":
		return {"ok": false, "error_code": err}
	return director.upgrade_shop()


## 当前行动方手动刷新商店（1 金，清锁）。
func refresh_shop() -> Dictionary:
	var err := _gate_error(ActionGateRulesScript.CMD_REFRESH)
	if err != "":
		return {"ok": false, "error_code": err}
	return director.refresh_shop()


## 当前行动方切换整店锁定。
func set_shop_lock(locked: bool) -> Dictionary:
	var err := _gate_error(ActionGateRulesScript.CMD_LOCK)
	if err != "":
		return {"ok": false, "error_code": err}
	return director.set_shop_lock(str(director.state.active_side), locked)


## 当前行动方购买棋子并放到棋盘友方区域或备战席。
func buy_piece(slot_index: int, target: Dictionary) -> Dictionary:
	var err := _gate_error(ActionGateRulesScript.CMD_BUY)
	if err != "":
		return {"ok": false, "error_code": err}
	return director.buy_piece(slot_index, target)


## 当前行动方把备战席棋子部署到友方区域。
func deploy_from_bench(bench_index: int, cell: Vector2i) -> Dictionary:
	var err := _gate_error(ActionGateRulesScript.CMD_DEPLOY)
	if err != "":
		return {"ok": false, "error_code": err}
	return director.deploy_from_bench(bench_index, cell)


## 单机沙盒：生成任意一方、任意星级的棋子（仓库拖拽）。
func sandbox_spawn(
	side: String,
	cell: Vector2i,
	piece_id: String,
	star: int,
	immediate_action := false
) -> Dictionary:
	if director == null or director.state == null:
		return {"ok": false, "error_code": ActionGateRulesScript.ERR_NO_MATCH}
	var result: Dictionary = director.sandbox_spawn(
		side, cell, piece_id, star, immediate_action
	)
	if bool(result.get("ok", false)):
		_after_sandbox_change()
	return result


## 单机沙盒：清空普通棋子与备战席。
func sandbox_clear() -> Dictionary:
	if director == null or director.state == null:
		return {"ok": false, "error_code": ActionGateRulesScript.ERR_NO_MATCH}
	var result: Dictionary = director.sandbox_clear()
	if bool(result.get("ok", false)):
		_after_sandbox_change()
	return result


## 沙盒改动后刷新可行动高亮；其余同步由 main._sync_all() 统一处理。
func _after_sandbox_change() -> void:
	_clear_selection()
	if is_instance_valid(_board) and director != null:
		_board.set_actionable_units(director.actionable_unit_ids())


## 当前行动方把备战席上的棋子/宝箱拖到另一个空格。
func move_bench(from_index: int, to_index: int) -> Dictionary:
	var err := _gate_error(ActionGateRulesScript.CMD_MOVE_BENCH)
	if err != "":
		return {"ok": false, "error_code": err}
	return director.move_bench(from_index, to_index)


## 当前行动方交换备战席上的两个占用物。
func swap_bench(from_index: int, to_index: int) -> Dictionary:
	var err := _gate_error(ActionGateRulesScript.CMD_SWAP_BENCH)
	if err != "":
		return {"ok": false, "error_code": err}
	return director.swap_bench(from_index, to_index)


## 当前行动方出售棋盘上的己方普通棋子。
func sell_unit(unit_id: String) -> Dictionary:
	var err := _gate_error(ActionGateRulesScript.CMD_SELL_UNIT)
	if err != "":
		return {"ok": false, "error_code": err}
	return director.sell_unit(unit_id)


## 当前行动方出售备战席上的己方普通棋子。
func sell_bench(bench_index: int) -> Dictionary:
	var err := _gate_error(ActionGateRulesScript.CMD_SELL_BENCH)
	if err != "":
		return {"ok": false, "error_code": err}
	return director.sell_bench(bench_index)


## 当前行动方为三合一待放置棋子选落点。
func place_merged_piece(cell: Vector2i) -> Dictionary:
	var err := _gate_error(ActionGateRulesScript.CMD_PLACE_MERGED)
	if err != "":
		return {"ok": false, "error_code": err}
	return director.place_merged_piece(str(director.state.active_side), cell)


## 当前行动方打开宝箱。
func open_chest(index: int) -> Dictionary:
	var err := _gate_error(ActionGateRulesScript.CMD_OPEN_CHEST, index)
	if err != "":
		return {"ok": false, "error_code": err}
	return director.open_chest(index)


## 当前行动方从宝箱候选里选一张。
func choose_chest_reward(index: int, choice_index: int) -> Dictionary:
	var err := _gate_error(ActionGateRulesScript.CMD_CHOOSE_CHEST, index)
	if err != "" or choice_index < 0:
		return {"ok": false, "error_code": err if err != "" else ActionGateRulesScript.ERR_PENDING_CHEST}
	return director.choose_chest_reward(index, choice_index)


## 当前行动方任意单位攻击合法目标；本地/热座直接由导演执行。
func attack_unit(attacker_id: String, target_id: String) -> Dictionary:
	var err := _gate_error(ActionGateRulesScript.CMD_ATTACK)
	if err != "":
		return {"ok": false, "error_code": err, "events": []}
	return director.attack_unit(attacker_id, target_id)


## 当前行动方英雄释放主动技能；本地/热座直接由导演执行。
func use_ability(caster_id: String, ability_id: String, target_id: String) -> Dictionary:
	var err := _gate_error(ActionGateRulesScript.CMD_USE_ABILITY)
	if err != "":
		return {"ok": false, "error_code": err, "events": []}
	return director.use_ability(caster_id, ability_id, target_id)


## 猴哥筋斗云：本地/热座直接由导演执行。
func use_cloud(caster_id: String, cell: Vector2i) -> Dictionary:
	var err := _gate_error(ActionGateRulesScript.CMD_USE_CLOUD)
	if err != "":
		return {"ok": false, "error_code": err, "events": []}
	return director.use_cloud(caster_id, cell)


func _on_turn_started(side: String, round: int) -> void:
	_clear_selection()
	if not is_instance_valid(hud):
		return
	hud.set_turn(side, round)
	hud.show_banner("你 的 回 合")
	if not _ending_turn:
		_sync_end_turn_enabled()
	if is_instance_valid(_board) and director != null:
		_board.set_actionable_units(director.actionable_unit_ids())


func _on_match_ended(winner: String) -> void:
	_ending_turn = false
	_end_turn_guard_active = false
	set_process(false)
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
	return _gate_error(ActionGateRulesScript.CMD_MOVE) == ""


func _commit_move(unit_id: String, cell: Vector2i) -> bool:
	if _gate_error(ActionGateRulesScript.CMD_MOVE) != "":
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
