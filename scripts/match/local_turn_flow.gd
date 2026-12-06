extends Control

## 本地（单机/热座）回合流程接线：MatchDirector + TurnHud + 棋盘高亮。
## main.tscn 只负责实例化它；联机模式不创建它（房主权威/快照待 N3/N4）。

const DIRECTOR_SCRIPT := preload("res://scripts/match/match_director.gd")
const HUD_SCRIPT := preload("res://scripts/match/turn_hud.gd")

## 右上角为「结束回合」预留的宽度（按钮 150 + 间距 16，未乘 ui）。
const RESERVED_WIDTH := 166.0

var director = null
var hud = null
var _board: Control = null


## 建立对局与 HUD；失败返回 false。
func setup(board: Control) -> bool:
	_board = board
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	director = DIRECTOR_SCRIPT.new()
	director.name = "MatchDirector"
	add_child(director)
	if not director.setup():
		director.queue_free()
		director = null
		return false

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


func _on_end_turn_pressed() -> void:
	if director == null:
		return
	var result: Dictionary = director.end_turn()
	if not result.ok:
		push_warning("[LocalTurnFlow] end_turn rejected: " + str(result.get("error_code", "")))


func _on_turn_started(side: String, round: int) -> void:
	if not is_instance_valid(hud):
		return
	hud.set_turn(side, round)
	hud.show_banner("你 的 回 合")
	if is_instance_valid(_board) and director != null:
		_board.set_actionable_heroes(director.actionable_unit_ids())


func _on_match_ended(winner: String) -> void:
	if is_instance_valid(_board):
		_board.set_actionable_heroes([])
	if not is_instance_valid(hud):
		return
	hud.show_result(winner)
