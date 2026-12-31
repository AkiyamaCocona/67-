extends Control

## 本地（单机/热座）回合流程接线：MatchDirector + TurnHud + 棋盘高亮 + 通用移动选择。
## main.tscn 只负责实例化它；联机模式不创建它。

const DIRECTOR_SCRIPT := preload("res://scripts/match/match_director.gd")
const HUD_SCRIPT := preload("res://scripts/match/turn_hud.gd")
const MOVE_WIRING_SCRIPT := preload("res://scripts/match/local_move_wiring.gd")
const COMMANDS_SCRIPT := preload("res://scripts/match/local_turn_commands.gd")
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
var _move = null
var _commands = null
var _ending_turn := false
var _end_turn_guard_active := false
var _end_turn_guard_until_ms := 0


## 建立对局与 HUD；失败返回 false。sandbox = true 时启用破解棋子库/自由摆放。
func setup(board: Control, sandbox := false) -> bool:
	_board = board
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	director = DIRECTOR_SCRIPT.new()
	director.name = "MatchDirector"
	add_child(director)
	var net = get_node_or_null("/root/NetSession")
	var economy_id := str(net.active_economy_id) if net != null else ""
	if not director.setup(0, true, "sandbox" if sandbox else "standard", economy_id):
		director.queue_free()
		director = null
		return false

	_commands = COMMANDS_SCRIPT.new()
	_commands.setup(director, Callable(self, "_gate_error"))

	_move = MOVE_WIRING_SCRIPT.new()
	_move.setup(_board, director, Callable(self, "_gate_error"))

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
	if _move != null:
		_move.bind_state(director.state)
	_clear_selection()
	_on_turn_started(director.state.active_side, director.state.round)
	return true


func _on_end_turn_pressed() -> void:
	if director == null or director.state == null:
		return
	if _ending_turn or _end_turn_guard_active:
		return
	if is_instance_valid(_board) and _board.is_locked():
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
		and not (is_instance_valid(_board) and _board.is_locked())
	)


## 供 main 在状态同步后统一刷新“现在能做什么”（A7 总开关）。
func refresh_action_state() -> void:
	_sync_end_turn_enabled()


# ---------------------------------------------------------------------------
# 命令转发（实现与说明见 local_turn_commands.gd）
# ---------------------------------------------------------------------------

func unlock_bench_slot(index: int) -> Dictionary:
	return _commands.unlock_bench_slot(index)


func upgrade_shop() -> Dictionary:
	return _commands.upgrade_shop()


func refresh_shop() -> Dictionary:
	return _commands.refresh_shop()


func set_shop_lock(locked: bool) -> Dictionary:
	return _commands.set_shop_lock(locked)


func buy_piece(slot_index: int, target: Dictionary) -> Dictionary:
	return _commands.buy_piece(slot_index, target)


func deploy_from_bench(bench_index: int, cell: Vector2i) -> Dictionary:
	return _commands.deploy_from_bench(bench_index, cell)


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


## 单机沙盒：增减棋盘单位（含英雄 / 分身）的 atk 或 hp 属性。
func sandbox_adjust_stat(unit_id: String, stat: String, delta: int) -> Dictionary:
	if director == null or director.state == null:
		return {"ok": false, "error_code": ActionGateRulesScript.ERR_NO_MATCH}
	var result: Dictionary = director.sandbox_adjust_stat(unit_id, stat, delta)
	if bool(result.get("ok", false)):
		_after_sandbox_change()
	return result


## 单机沙盒：把棋盘单位属性重置回当前星级基准并回满血。
func sandbox_reset_stats(unit_id: String) -> Dictionary:
	if director == null or director.state == null:
		return {"ok": false, "error_code": ActionGateRulesScript.ERR_NO_MATCH}
	var result: Dictionary = director.sandbox_reset_stats(unit_id)
	if bool(result.get("ok", false)):
		_after_sandbox_change()
	return result


## 沙盒改动后刷新可行动高亮；其余同步由 main._sync_all() 统一处理。
func _after_sandbox_change() -> void:
	_clear_selection()
	if is_instance_valid(_board) and director != null:
		_board.set_actionable_units(director.actionable_unit_ids(), director.highlightable_unit_ids())


func move_bench(from_index: int, to_index: int) -> Dictionary:
	return _commands.move_bench(from_index, to_index)


func swap_bench(from_index: int, to_index: int) -> Dictionary:
	return _commands.swap_bench(from_index, to_index)


func sell_unit(unit_id: String) -> Dictionary:
	return _commands.sell_unit(unit_id)


func sell_bench(bench_index: int) -> Dictionary:
	return _commands.sell_bench(bench_index)


func place_merged_piece(cell: Vector2i) -> Dictionary:
	return _commands.place_merged_piece(cell)


func open_chest(index: int) -> Dictionary:
	return _commands.open_chest(index)


func choose_chest_reward(index: int, choice_index: int) -> Dictionary:
	return _commands.choose_chest_reward(index, choice_index)


func attack_unit(
	attacker_id: String, target_id: String, target_cell := Vector2i(-1, -1)
) -> Dictionary:
	return _commands.attack_unit(attacker_id, target_id, target_cell)


func use_ability(
	caster_id: String, ability_id: String, target_id: String,
	target_cell := Vector2i(-1, -1)
) -> Dictionary:
	return _commands.use_ability(caster_id, ability_id, target_id, target_cell)


func attack_wall(
	attacker_id: String, wall_id: String, target_cell := Vector2i(-1, -1)
) -> Dictionary:
	return _commands.attack_wall(attacker_id, wall_id, target_cell)


func use_cloud(caster_id: String, cell: Vector2i) -> Dictionary:
	return _commands.use_cloud(caster_id, cell)


func use_enhancement(
	unit_id: String, enhancement_id: String, target_id := ""
) -> Dictionary:
	return _commands.use_enhancement(unit_id, enhancement_id, target_id)


func _on_turn_started(side: String, round: int) -> void:
	_clear_selection()
	if not is_instance_valid(hud):
		return
	hud.set_turn(side, round)
	hud.show_banner("你 的 回 合")
	if not _ending_turn:
		_sync_end_turn_enabled()
	if is_instance_valid(_board) and director != null:
		_board.set_actionable_units(director.actionable_unit_ids(), director.highlightable_unit_ids())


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


## 供主场景在开始拖拽/切换操作时清掉棋盘上的移动选择。
func clear_selection() -> void:
	_clear_selection()


func _clear_selection() -> void:
	if _move != null:
		_move.clear()
