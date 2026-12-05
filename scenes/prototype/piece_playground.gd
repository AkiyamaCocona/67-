extends Control

## 最小可玩原型：1 星棋子，2D 平面棋子。
## - 上下左右 BFS 移动（mov=3）
## - 攻击周围 8 格（rarity=1 / rng=1 / attack_pattern="any"）
## - 移动/攻击后本回合结束；点「下一回合」重置
## - 阴影 + 粒子只做层次感，不做 3D

const BoardStateScript = preload("res://core/model/board_state.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const MovementRulesScript = preload("res://core/rules/movement_rules.gd")
const TargetingRulesScript = preload("res://core/rules/targeting_rules.gd")
const DamagePipelineScript = preload("res://core/rules/damage_pipeline.gd")
const PieceViewScript = preload("res://scenes/prototype/piece_view.gd")
const BoardCanvasScript = preload("res://scenes/prototype/board_canvas.gd")
const BACKGROUND_SHADER = preload("res://shaders/ink_background.gdshader")

const INK := Color("#242b24")
const INK_SOFT := Color("#4a554a")
const GOLD := Color("#c8a45e")
const PAPER := Color("#f3ecd7")
const BOARD_DARK := Color("#2a2f28")
const CELL_LIGHT := Color("#e4ead6")
const CELL_DARK := Color("#6d9a80")

var _board
var _player_unit
var _enemy_unit
var _player_view
var _enemy_view
var _units_by_id: Dictionary = {}

var _selected := false
var _has_acted := false
var _reachable: Dictionary = {}
var _attackable: Dictionary = {}
var _hover_cell := Vector2i(-1, -1)

var _board_origin := Vector2.ZERO
var _board_size := 640.0
var _cell_size := 80.0
var _board_input: Control
var _board_canvas: Control
var _right_panel: VBoxContainer
var _title: Label
var _hint: Label
var _status_label: Label
var _turn_label: Label
var _next_button: Button
var _reset_button: Button
var _kai_font: SystemFont


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_PASS
	_build_font()
	_build_background()
	_build_board_canvas()
	_build_board_input()
	_build_ui()
	_setup_demo()
	_layout()
	resized.connect(_layout)


func _build_font() -> void:
	_kai_font = SystemFont.new()
	_kai_font.font_names = PackedStringArray(["KaiTi", "STKaiti", "楷体", "Microsoft YaHei UI", "Microsoft YaHei", "SimSun"])
	_kai_font.font_weight = 500
	_kai_font.allow_system_fallback = true


func _build_background() -> void:
	var background := ColorRect.new()
	background.name = "InkBackground"
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var material := ShaderMaterial.new()
	material.shader = BACKGROUND_SHADER
	background.material = material
	add_child(background)


func _build_board_input() -> void:
	_board_input = Control.new()
	_board_input.name = "BoardInput"
	_board_input.mouse_filter = Control.MOUSE_FILTER_STOP
	_board_input.gui_input.connect(_on_board_input)
	add_child(_board_input)


func _build_board_canvas() -> void:
	_board_canvas = BoardCanvasScript.new()
	_board_canvas.name = "BoardCanvas"
	_board_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_board_canvas)


func _build_ui() -> void:
	_right_panel = VBoxContainer.new()
	_right_panel.name = "Panel"
	_right_panel.add_theme_constant_override("separation", 14)
	_right_panel.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_right_panel)

	_title = _make_label("1 星棋子 · 2D 原型", 34, INK)
	_right_panel.add_child(_title)

	_hint = _make_label(
		"点击棋子选中。\n绿色 = 可移动；红色 = 可攻击。\n移动/攻击后本回合结束；点「下一回合」重置。\n棋子上下左右移动，攻击周围 8 格。",
		15,
		INK_SOFT
	)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_right_panel.add_child(_hint)

	_status_label = _make_label("", 16, INK)
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_right_panel.add_child(_status_label)

	_turn_label = _make_label("本回合：可行动", 18, GOLD.darkened(0.18))
	_right_panel.add_child(_turn_label)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 6)
	_right_panel.add_child(spacer)

	_next_button = _make_button("下一回合", _on_next_turn)
	_next_button.disabled = true
	_right_panel.add_child(_next_button)

	_reset_button = _make_button("重置", _on_reset)
	_right_panel.add_child(_reset_button)


func _make_label(text_value: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text_value
	label.add_theme_font_override("font", _kai_font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _make_button(text_value: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text_value
	button.add_theme_font_override("font", _kai_font)
	button.add_theme_font_size_override("font_size", 18)
	button.custom_minimum_size = Vector2(0, 42)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(callback)

	var normal := _button_box(Color("#f3ecd7"), Color(GOLD.r, GOLD.g, GOLD.b, 0.55), 1)
	var hover := _button_box(Color("#efe3c6"), Color(GOLD.r, GOLD.g, GOLD.b, 0.90), 1)
	var pressed := _button_box(Color("#e7d8b8"), Color(GOLD.r, GOLD.g, GOLD.b, 1.0), 1)
	var disabled := _button_box(Color("#e9e1cc"), Color(INK.r, INK.g, INK.b, 0.16), 1)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("focus", normal)
	button.add_theme_stylebox_override("disabled", disabled)
	button.add_theme_color_override("font_color", INK)
	button.add_theme_color_override("font_hover_color", INK)
	button.add_theme_color_override("font_pressed_color", INK)
	button.add_theme_color_override("font_disabled_color", Color(INK.r, INK.g, INK.b, 0.34))
	return button


func _button_box(bg: Color, border: Color, border_width: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.border_width_left = border_width
	box.border_width_top = border_width
	box.border_width_right = border_width
	box.border_width_bottom = border_width
	box.corner_radius_top_left = 3
	box.corner_radius_top_right = 3
	box.corner_radius_bottom_left = 3
	box.corner_radius_bottom_right = 3
	box.content_margin_left = 12
	box.content_margin_right = 12
	box.content_margin_top = 8
	box.content_margin_bottom = 8
	box.anti_aliasing = true
	return box


func _setup_demo() -> void:
	_board = BoardStateScript.new()
	_board.setup(8, 8)

	var piece_data: Dictionary = {}
	var config_db = get_node_or_null("/root/ConfigDB")
	if config_db != null:
		piece_data = config_db.get_piece("ink_blade")
	if piece_data.is_empty():
		piece_data = {
			"stats": {"hp": 70, "atk": 12, "def": 3, "res": 3, "spd": 6, "mov": 3, "rng": 1},
			"rarity": 1,
			"attack_pattern": "any",
			"move_pattern": "orthogonal",
			"tags": ["melee"],
			"abilities": [],
		}

	_player_unit = BattleUnitScript.new()
	_player_unit.setup_from_data("player_1", "ink_blade", piece_data, "player", Vector2i(3, 5))
	_board.place(_player_unit.battle_unit_id, _player_unit.pos)

	var dummy_data := {
		"stats": {"hp": 30, "atk": 8, "def": 2, "res": 2, "spd": 4, "mov": 2, "rng": 1},
		"rarity": 1,
		"faction": "enemy",
		"attack_pattern": "orthogonal",
		"move_pattern": "orthogonal",
		"tags": ["dummy"],
		"abilities": [],
	}
	_enemy_unit = BattleUnitScript.new()
	_enemy_unit.setup_from_data("enemy_dummy", "dummy", dummy_data, "enemy", Vector2i(4, 5))
	_board.place(_enemy_unit.battle_unit_id, _enemy_unit.pos)

	_units_by_id = {
		_player_unit.battle_unit_id: _player_unit,
		_enemy_unit.battle_unit_id: _enemy_unit,
	}

	_player_view = PieceViewScript.new()
	_player_view.setup(_player_unit, true)
	add_child(_player_view)

	_enemy_view = PieceViewScript.new()
	_enemy_view.setup(_enemy_unit, false)
	add_child(_enemy_view)

	_update_status()


func _layout() -> void:
	var s := size
	if s.x < 2.0 or s.y < 2.0:
		return

	var board_size := clampf(minf(s.x * 0.46, s.y * 0.74), 420.0, 760.0)
	_board_size = board_size
	_cell_size = board_size / 8.0

	var board_y := (s.y - board_size) * 0.5
	var board_x := maxf(40.0, (s.x - board_size) * 0.16)
	_board_origin = Vector2(board_x, board_y)

	_board_input.position = _board_origin
	_board_input.size = Vector2(board_size, board_size)
	_board_canvas.set_layout(_board_origin, board_size, _cell_size)

	var panel_x := board_x + board_size + 46.0
	var panel_w := maxf(260.0, s.x - panel_x - 48.0)
	_right_panel.position = Vector2(panel_x, board_y)
	_right_panel.size = Vector2(panel_w, board_size)

	_update_piece_views(false)
	_refresh_board_highlights()


func _update_piece_views(animate: bool) -> void:
	var target_size := Vector2(_cell_size, _cell_size) * 0.82
	if _player_view != null:
		_place_view(_player_view, _player_unit, target_size, animate)
	if _enemy_view != null and _enemy_unit != null and _enemy_unit.is_alive():
		_place_view(_enemy_view, _enemy_unit, target_size, animate)


func _place_view(view, unit, target_size: Vector2, animate: bool) -> void:
	view.size = target_size
	view.pivot_offset = target_size * 0.5
	view.z_index = 10
	var target_position := _cell_center(unit.pos) - target_size * 0.5
	if animate:
		view.play_move(target_position, 0.22)
	else:
		view.position = target_position


func _cell_center(cell: Vector2i) -> Vector2:
	return _board_origin + (Vector2(cell) + Vector2(0.5, 0.5)) * _cell_size


func _cell_from_local(local_pos: Vector2) -> Vector2i:
	if local_pos.x < 0.0 or local_pos.y < 0.0 or local_pos.x >= _board_size or local_pos.y >= _board_size:
		return Vector2i(-1, -1)
	return Vector2i(int(local_pos.x / _cell_size), int(local_pos.y / _cell_size))


func _is_inside_cell(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.x < 8 and cell.y >= 0 and cell.y < 8


func _on_board_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_hover_cell = _cell_from_local(event.position)
		_update_piece_hover()
		_refresh_board_highlights()
		return

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var cell := _cell_from_local(event.position)
		if not _is_inside_cell(cell):
			_deselect()
			return

		if cell == _player_unit.pos:
			_select_player()
			return

		if not _selected:
			return

		if _attackable.has(cell):
			_attack_enemy()
		elif _reachable.has(cell):
			_move_player(cell)
		else:
			_deselect()


func _update_piece_hover() -> void:
	if _player_view != null:
		_player_view.set_hovered(_is_inside_cell(_hover_cell) and _hover_cell == _player_unit.pos)
	if _enemy_view != null and _enemy_unit != null and _enemy_unit.is_alive():
		_enemy_view.set_hovered(_is_inside_cell(_hover_cell) and _hover_cell == _enemy_unit.pos)


func _refresh_board_highlights() -> void:
	if _board_canvas != null:
		_board_canvas.set_highlights(_reachable, _attackable, _hover_cell)


func _select_player() -> void:
	if _has_acted or not _player_unit.is_alive():
		_update_status()
		return

	_selected = true
	_reachable = MovementRulesScript.reachable_cells(_board, _player_unit)
	_attackable = TargetingRulesScript.enemy_cells_in_range(_board, _player_unit, _units_by_id)
	_player_view.set_selected(true)
	_turn_label.text = "本回合：可移动或攻击"
	_update_status()
	_refresh_board_highlights()


func _deselect() -> void:
	_selected = false
	_reachable.clear()
	_attackable.clear()
	if _player_view != null:
		_player_view.set_selected(false)
	_refresh_board_highlights()


func _move_player(cell: Vector2i) -> void:
	if not _reachable.has(cell):
		return
	if not MovementRulesScript.move_unit(_board, _player_unit, cell):
		return

	_update_piece_views(true)
	_mark_acted()
	_turn_label.text = "本回合：已移动"


func _attack_enemy() -> void:
	if _enemy_unit == null or not _enemy_unit.is_alive():
		return

	var damage := DamagePipelineScript.apply_damage(_player_unit, _enemy_unit, 1.0)
	if damage <= 0:
		return

	_player_view.play_attack()
	_enemy_view.play_hit()
	_spawn_damage_number(_cell_center(_enemy_unit.pos), damage)
	_enemy_view.refresh()

	if not _enemy_unit.is_alive():
		_board.remove_at(_enemy_unit.pos)
		_units_by_id.erase(_enemy_unit.battle_unit_id)
		var dying_view = _enemy_view
		_enemy_view = null
		var tween := create_tween()
		tween.tween_property(dying_view, "modulate:a", 0.0, 0.30)
		tween.tween_callback(dying_view.queue_free)
		_attackable.clear()

	_mark_acted()
	_turn_label.text = "本回合：已攻击"


func _mark_acted() -> void:
	_player_unit.mark_acted()
	_has_acted = true
	_selected = false
	_reachable.clear()
	_attackable.clear()
	_player_view.set_selected(false)
	_next_button.disabled = false
	_update_status()
	_refresh_board_highlights()


func _on_next_turn() -> void:
	_player_unit.begin_turn()
	_has_acted = false
	_deselect()
	_turn_label.text = "本回合：可行动"
	_next_button.disabled = true
	_update_status()
	_refresh_board_highlights()


func _on_reset() -> void:
	get_tree().reload_current_scene()


func _spawn_damage_number(at: Vector2, amount: int) -> void:
	var label := Label.new()
	label.text = "-%d" % amount
	label.add_theme_font_override("font", _kai_font)
	label.add_theme_font_size_override("font_size", 28)
	label.add_theme_color_override("font_color", Color("#d9553f"))
	label.add_theme_color_override("font_outline_color", Color("#2a100c"))
	label.add_theme_constant_override("outline_size", 3)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.size = Vector2(80, 40)
	label.position = at - Vector2(40, 36)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)

	var tween := create_tween()
	tween.tween_property(label, "position", label.position + Vector2(0, -48), 0.55) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(label, "modulate:a", 0.0, 0.55)
	tween.tween_callback(label.queue_free)


func _update_status() -> void:
	if _player_unit == null:
		return
	var text := "墨刀客（1 星）  HP %d/%d · 攻击 %d · 移动 %d · 攻击范围 8 格" % [
		_player_unit.hp,
		_player_unit.max_hp,
		_player_unit.atk,
		_player_unit.mov,
	]
	if _enemy_unit == null or not _enemy_unit.is_alive():
		text += "\n敌人已被击败。"
	else:
		text += "\n敌人 HP %d/%d" % [_enemy_unit.hp, _enemy_unit.max_hp]
	_status_label.text = text
