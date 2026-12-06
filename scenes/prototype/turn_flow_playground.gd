extends Control

## Demo/原型（M1-12），不作为正式代码基线；正式实现另行指派。
## M1-12 行动窗口原型（热座，一人控两边）。
## 目标：验证 TURN_ACTIONS 内任意顺序移动/攻击、结束回合换方、双方完成后 round+1、固定先手。
## 不是正式 UI；没有商店/部署/完整战斗。
## 运行：godot --path . scenes/prototype/TurnFlowPlayground.tscn

const MatchStateScript = preload("res://core/model/match_state.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const ActionWindowScript = preload("res://core/rules/action_window.gd")
const MovementRulesScript = preload("res://core/rules/movement_rules.gd")
const TargetingRulesScript = preload("res://core/rules/targeting_rules.gd")
const DamagePipelineScript = preload("res://core/rules/damage_pipeline.gd")

const BOARD := 8

const PAPER := Color("#f3ecd7")
const INK := Color("#242b24")
const INK_SOFT := Color("#4a554a")
const GOLD := Color("#c8a45e")
const JADE := Color("#6d9a80")
const SEAL := Color("#a64230")
const EMPTY_A := Color("#e4ead6")
const EMPTY_B := Color("#d8dfc8")
const REACH := Color("#cfe3b8")
const ATTACK := Color("#e8b3a6")

var state
var economy: Dictionary = {}
var units_by_id: Dictionary = {}
var selected_unit = null
var reachable: Dictionary = {}
var attackable: Dictionary = {}
var message := ""

var _font: SystemFont
var _cells: Array[Button] = []
var _board_grid: GridContainer
var _right_panel: VBoxContainer
var _round_label: Label
var _turn_label: Label
var _gold_label: Label
var _info_label: Label
var _message_label: Label
var _end_button: Button
var _kill_hero_button: Button
var _fast_forward_button: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_font()
	_build_ui()
	_setup_match()
	resized.connect(_layout)
	_layout()


func _build_font() -> void:
	_font = SystemFont.new()
	_font.font_names = PackedStringArray(["KaiTi", "STKaiti", "楷体", "Microsoft YaHei UI", "Microsoft YaHei", "SimSun"])
	_font.font_weight = 500
	_font.allow_system_fallback = true


func _build_ui() -> void:
	var background := ColorRect.new()
	background.color = PAPER
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)

	var title := _label("行动窗口 · 热座原型", 30, INK)
	title.position = Vector2(40, 24)
	add_child(title)

	var subtitle := _label("一人控两边：点击任意己方可行动棋子；绿色移动，红色攻击；结束回合换方。", 15, INK_SOFT)
	subtitle.position = Vector2(40, 66)
	add_child(subtitle)

	_board_grid = GridContainer.new()
	_board_grid.columns = BOARD
	_board_grid.add_theme_constant_override("h_separation", 2)
	_board_grid.add_theme_constant_override("v_separation", 2)
	add_child(_board_grid)

	for y in BOARD:
		for x in BOARD:
			var button := Button.new()
			button.custom_minimum_size = Vector2(64, 64)
			button.add_theme_font_override("font", _font)
			button.add_theme_font_size_override("font_size", 22)
			button.focus_mode = Control.FOCUS_NONE
			button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			button.pressed.connect(_on_cell_pressed.bind(Vector2i(x, y)))
			_board_grid.add_child(button)
			_cells.append(button)

	_right_panel = VBoxContainer.new()
	_right_panel.add_theme_constant_override("separation", 10)
	add_child(_right_panel)

	_round_label = _label("", 20, INK)
	_right_panel.add_child(_round_label)

	_turn_label = _label("", 22, GOLD.darkened(0.2))
	_right_panel.add_child(_turn_label)

	_gold_label = _label("", 15, INK_SOFT)
	_right_panel.add_child(_gold_label)

	_info_label = _label("", 15, INK)
	_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_right_panel.add_child(_info_label)

	_message_label = _label("", 15, SEAL)
	_message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_right_panel.add_child(_message_label)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 8)
	_right_panel.add_child(spacer)

	_end_button = _button("结束回合", _on_end_turn)
	_right_panel.add_child(_end_button)

	_kill_hero_button = _button("测试：击杀当前敌方英雄", _on_kill_enemy_hero)
	_right_panel.add_child(_kill_hero_button)

	_fast_forward_button = _button("测试：跑到 30 轮平局", _on_fast_forward)
	_right_panel.add_child(_fast_forward_button)

	var reset_button := _button("重置对局", _on_reset)
	_right_panel.add_child(reset_button)


func _layout() -> void:
	var board_px := clampf(size.y - 190.0, 480.0, 700.0)
	var cell := board_px / float(BOARD)
	for button in _cells:
		button.custom_minimum_size = Vector2(cell, cell)
		button.add_theme_font_size_override("font_size", maxi(14, int(cell * 0.34)))

	var board_x := 40.0
	var board_y := 100.0
	_board_grid.position = Vector2(board_x, board_y)
	_board_grid.size = Vector2(board_px, board_px)

	var panel_x := board_x + board_px + 56.0
	_right_panel.position = Vector2(panel_x, board_y)
	_right_panel.size = Vector2(maxf(280.0, size.x - panel_x - 48.0), board_px)


func _label(text_value: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text_value
	label.add_theme_font_override("font", _font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _button(text_value: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text_value
	button.add_theme_font_override("font", _font)
	button.add_theme_font_size_override("font_size", 17)
	button.custom_minimum_size = Vector2(0, 42)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(callback)
	button.add_theme_stylebox_override("normal", _style(PAPER, GOLD, 1))
	button.add_theme_stylebox_override("hover", _style(Color("#efe3c6"), GOLD, 1))
	button.add_theme_stylebox_override("pressed", _style(Color("#e7d8b8"), GOLD, 1))
	button.add_theme_stylebox_override("focus", _style(PAPER, GOLD, 1))
	button.add_theme_stylebox_override("disabled", _style(Color("#e9e1cc"), Color(INK.r, INK.g, INK.b, 0.2), 1))
	button.add_theme_color_override("font_color", INK)
	button.add_theme_color_override("font_hover_color", INK)
	button.add_theme_color_override("font_pressed_color", INK)
	button.add_theme_color_override("font_disabled_color", Color(INK.r, INK.g, INK.b, 0.35))
	return button


func _style(bg: Color, border: Color, border_width: int) -> StyleBoxFlat:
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
	box.anti_aliasing = true
	return box


func _setup_match() -> void:
	selected_unit = null
	reachable.clear()
	attackable.clear()
	message = ""

	var config = get_node_or_null("/root/ConfigDB")
	if config == null:
		message = "ConfigDB not found"
		return

	var match_data: Dictionary = config.get_match("standard_match")
	var board_data: Dictionary = config.get_board(str(match_data.get("board_id", "standard_8x8")))
	economy = config.get_economy(str(match_data.get("economy_id", "test_economy")))

	state = MatchStateScript.new()
	if not state.setup(match_data, config.heroes, board_data):
		message = "MatchState.setup failed"
		return

	_add_unit(config, "player", "p_blade", "ink_blade", Vector2i(2, 6))
	_add_unit(config, "player", "p_spirit", "jade_spirit", Vector2i(4, 6))
	_add_unit(config, "enemy", "e_blade", "ink_blade", Vector2i(5, 1))
	_add_unit(config, "enemy", "e_spirit", "jade_spirit", Vector2i(3, 1))

	MatchFlowScript.start_match(state, economy)
	_refresh()


func _add_unit(config, side: String, unit_id: String, piece_id: String, pos: Vector2i) -> void:
	var data: Dictionary = config.get_piece(piece_id)
	if data.is_empty():
		push_error("missing piece: " + piece_id)
		return

	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, piece_id, data, side, pos)
	state.get_player(side).add_unit(unit)
	if not state.board.place(unit_id, pos):
		push_error("cannot place %s at %s" % [unit_id, pos])


func _refresh() -> void:
	_rebuild_units_index()
	_refresh_board()
	_refresh_panel()


func _rebuild_units_index() -> void:
	units_by_id.clear()
	for unit in state.get_units():
		units_by_id[unit.battle_unit_id] = unit


func _refresh_board() -> void:
	for y in BOARD:
		for x in BOARD:
			var pos := Vector2i(x, y)
			var button := _cells[y * BOARD + x]
			var unit_id: String = state.board.unit_at(pos)
			var unit = units_by_id.get(unit_id, null)

			var bg := EMPTY_A if (x + y) % 2 == 0 else EMPTY_B
			var border := Color(INK.r, INK.g, INK.b, 0.10)
			var border_width := 1
			var text_color := INK

			if unit != null:
				bg = JADE if unit.side == "player" else SEAL
				text_color = PAPER
				border = Color(PAPER.r, PAPER.g, PAPER.b, 0.35)

			if selected_unit != null and pos == selected_unit.pos:
				border = GOLD
				border_width = 4
			elif reachable.has(pos):
				bg = REACH
				text_color = INK
			elif attackable.has(pos):
				bg = ATTACK
				text_color = INK

			button.text = _unit_label(unit)
			button.add_theme_color_override("font_color", text_color)
			button.add_theme_color_override("font_hover_color", text_color)
			button.add_theme_color_override("font_pressed_color", text_color)
			button.add_theme_stylebox_override("normal", _style(bg, border, border_width))
			button.add_theme_stylebox_override("hover", _style(bg.lightened(0.06), border, border_width))
			button.add_theme_stylebox_override("pressed", _style(bg.darkened(0.06), border, border_width))
			button.add_theme_stylebox_override("focus", _style(bg, border, border_width))


func _refresh_panel() -> void:
	if state == null:
		return

	var active_name := _side_name(state.active_side)
	_round_label.text = "第 %d 轮 · 当前：%s" % [state.round, active_name]
	_gold_label.text = "玩家金币 %d · 敌人金币 %d" % [
		state.get_player("player").gold,
		state.get_player("enemy").gold,
	]

	if state.is_match_over():
		_turn_label.text = "对局结束：%s" % _winner_text(state.winner)
		_end_button.disabled = true
		_kill_hero_button.disabled = true
		_fast_forward_button.disabled = true
		_info_label.text = "对局已结束，点「重置对局」再来。"
		_message_label.text = ""
		return

	_end_button.disabled = false
	_kill_hero_button.disabled = false
	_fast_forward_button.disabled = false
	_end_button.text = "结束%s回合" % active_name
	_turn_label.text = "行动窗口：任意顺序操作"

	if selected_unit != null and is_instance_valid(selected_unit):
		_info_label.text = "%s  HP %d/%d · 攻 %d · 移 %d · 射 %d\n可移动 %d 格，可攻击 %d 个目标" % [
			_unit_name(selected_unit),
			selected_unit.hp,
			selected_unit.max_hp,
			selected_unit.atk,
			selected_unit.mov,
			selected_unit.rng,
			reachable.size(),
			attackable.size(),
		]
	else:
		_info_label.text = "点击当前方任意可行动棋子。\n每枚棋子每回合只能行动一次；行动后可继续操作别的棋子。"

	_message_label.text = message


func _on_cell_pressed(pos: Vector2i) -> void:
	if state == null or state.is_match_over():
		return

	var unit_id: String = state.board.unit_at(pos)
	var unit = units_by_id.get(unit_id, null)

	if unit != null:
		if selected_unit != null and attackable.has(pos):
			_attack(unit)
			return

		if unit.side == state.active_side and ActionWindowScript.is_actionable(unit, state.active_side):
			_select(unit)
			return

		if unit.side != state.active_side:
			message = "先选择己方棋子，再点击红色可攻击目标。"
		else:
			message = "%s 本回合不能再行动（已行动 / 召唤失调 / 非当前方）。" % _unit_name(unit)
		_deselect()
		_refresh()
		return

	if selected_unit != null and reachable.has(pos):
		_move(pos)
		return

	_deselect()
	message = ""
	_refresh()


func _select(unit) -> void:
	selected_unit = unit
	reachable = MovementRulesScript.reachable_cells(state.board, unit)
	attackable = TargetingRulesScript.enemy_cells_in_range(state.board, unit, units_by_id)
	message = ""
	_refresh()


func _deselect() -> void:
	selected_unit = null
	reachable.clear()
	attackable.clear()


func _move(pos: Vector2i) -> void:
	if selected_unit == null:
		return
	if not MovementRulesScript.move_unit(state.board, selected_unit, pos):
		message = "移动失败。"
		_refresh()
		return

	selected_unit.mark_acted()
	message = "%s 已移动。" % _unit_name(selected_unit)
	_deselect()
	_refresh()


func _attack(target) -> void:
	if selected_unit == null or target == null:
		return

	var amount: int = DamagePipelineScript.apply_damage(selected_unit, target, 1.0)
	if target.is_hero and amount <= 0:
		message = "英雄伤害 H1a 未实现；用「测试：击杀当前敌方英雄」验证英雄死亡。"
	else:
		message = "%s 攻击 %s，造成 %d 点伤害。" % [
			_unit_name(selected_unit),
			_unit_name(target),
			amount,
		]

	selected_unit.mark_acted()
	MatchFlowScript.resolve_deaths(state)
	MatchFlowScript.check_match_end(state)
	_deselect()
	_refresh()


func _on_end_turn() -> void:
	if state == null or state.is_match_over():
		return

	var result: Dictionary = MatchFlowScript.end_turn(state, state.active_side, economy)
	_deselect()
	message = ""
	if not result.ok:
		message = "结束回合失败：%s" % result.error_code
	_refresh()


func _on_kill_enemy_hero() -> void:
	if state == null or state.is_match_over():
		return

	var enemy_side := MatchFlowScript.other_side(state.active_side)
	var hero = state.get_hero(enemy_side)
	if hero == null:
		return
	hero.take_damage(999)
	MatchFlowScript.check_match_end(state)
	message = "测试：击杀了%s英雄。" % _side_name(enemy_side)
	_deselect()
	_refresh()


func _on_fast_forward() -> void:
	if state == null or state.is_match_over():
		return

	for i in 100:
		if state.winner != "":
			break
		var result: Dictionary = MatchFlowScript.end_turn(state, state.active_side, economy)
		if not result.ok:
			message = "快速推进失败：%s" % result.error_code
			break

	_deselect()
	message = "测试：推进到第 %d 轮。" % state.round
	_refresh()


func _on_reset() -> void:
	_setup_match()


func _unit_label(unit) -> String:
	if unit == null:
		return ""
	if unit.is_hero:
		return "英"
	if unit.def_id == "ink_blade":
		return "刀"
	if unit.def_id == "jade_spirit":
		return "灵"
	return unit.def_id.substr(0, 1)


func _unit_name(unit) -> String:
	if unit == null:
		return "?"
	if unit.is_hero:
		return "英雄"
	return str(unit.def_id)


func _side_name(side: String) -> String:
	return "玩家" if side == "player" else "敌人"


func _winner_text(winner: String) -> String:
	if winner == "draw":
		return "平局"
	return "%s胜" % _side_name(winner)
