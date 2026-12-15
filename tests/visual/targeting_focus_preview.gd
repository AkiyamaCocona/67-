extends Control

## 选目标聚焦层验收场景：加载真实 main.tscn，在玩家英雄周围放 3 枚敌方棋子，
## 然后打开技能栏并点击「墨锋」进入选目标。
##
## 运行（需要渲染）：
##   godot --path . tests/visual/targeting_focus_preview.tscn
## 自动截图：
##   godot --path . tests/visual/targeting_focus_preview.tscn -- --snapshot
## 无头自检：
##   godot --headless --path . tests/visual/targeting_focus_preview.tscn -- --check
##
## 验收点：目标格只有格子外侧红框；棋子本体与 HP/ATK 不被染色或遮挡；
## 中央显示呼吸金字；按住拉箭后提示消失；释放/取消后画面恢复。

const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const UiLayers := preload("res://scripts/ui/ui_layers.gd")

var _main = null
var _target_cells: Array = []


func _ready() -> void:
	var scene: PackedScene = load("res://main.tscn")
	_main = scene.instantiate()
	add_child(_main)
	await get_tree().process_frame
	await get_tree().process_frame
	_build_hint()
	await _enter_targeting()

	var args := OS.get_cmdline_user_args()
	if "--check" in args:
		_run_check()
		return
	if "--snapshot" in args:
		await get_tree().create_timer(0.8).timeout
		var image := get_viewport().get_texture().get_image()
		var path := ProjectSettings.globalize_path("user://targeting_focus_preview.png")
		var error := image.save_png(path)
		print("SNAPSHOT %s error=%s" % [path, str(error)])
		get_tree().quit()


func _build_hint() -> void:
	var hint := Label.new()
	hint.text = "选目标聚焦层验收：目标格只应有格子外侧红框，棋子与 HP/ATK 不应被染色或遮挡；中央提示开始拉箭后消失。"
	hint.position = Vector2(24, 18)
	hint.z_index = UiLayers.TOAST + 50
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if is_instance_valid(_main._kai_font):
		hint.add_theme_font_override("font", _main._kai_font)
	hint.add_theme_font_size_override("font_size", 18)
	hint.add_theme_color_override("font_color", Color(0.96, 0.91, 0.78, 0.98))
	hint.add_theme_color_override("font_shadow_color", Color(0.02, 0.03, 0.02, 0.90))
	hint.add_theme_constant_override("shadow_offset_x", 1)
	hint.add_theme_constant_override("shadow_offset_y", 2)
	add_child(hint)

	var toggle := CheckBox.new()
	toggle.text = "对照：显示旧瓷砖高亮"
	toggle.position = Vector2(24, 48)
	toggle.z_index = UiLayers.TOAST + 60
	if is_instance_valid(_main._kai_font):
		toggle.add_theme_font_override("font", _main._kai_font)
	toggle.add_theme_font_size_override("font_size", 16)
	toggle.toggled.connect(_on_tile_highlight_toggled)
	add_child(toggle)


## 只在验收场景里手动对照旧效果；正式流程不会点亮这层。
func _on_tile_highlight_toggled(pressed: bool) -> void:
	if not is_instance_valid(_main._skill_target_gesture) \
		or not _main._skill_target_gesture.is_active():
		return
	_main._board.set_skill_targets(
		_main._skill_target_gesture._targets.keys(), pressed
	)


func _enter_targeting() -> void:
	var flow = _main._local_turn_flow
	if flow == null:
		return
	var state = flow.director.state
	var board = _main._board
	var config = _main.get_node_or_null("/root/ConfigDB")
	if state == null or config == null:
		return
	var hero_cell: Vector2i = board.hero_cell("player")
	_target_cells.clear()
	var index := 0
	for offset in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1)]:
		var cell: Vector2i = hero_cell + offset
		if cell.x < 0 or cell.y < 0 or cell.x > 7 or cell.y > 7:
			continue
		if state.board.unit_at(cell) != "":
			continue
		var unit_id := "preview_target_%d" % index
		var unit = BattleUnitScript.new()
		unit.setup_from_data(
			unit_id, "ink_blade", config.get_piece("ink_blade"), "enemy", cell
		)
		state.get_player("enemy").add_unit(unit)
		state.board.place(unit_id, cell)
		_target_cells.append(cell)
		index += 1
	_main._sync_all()
	await get_tree().process_frame
	_right_click(_main, board.cell_global_rect(hero_cell).get_center())
	await get_tree().process_frame
	_main._skill_menu.press_skill(0)
	await get_tree().create_timer(0.32).timeout


func _right_click(main, position: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = true
	event.position = position
	event.global_position = position
	main._input(event)


func _run_check() -> void:
	var ok := true
	if not _main._targeting_focus.is_active():
		push_error("focus layer should be active")
		ok = false
	if not _main._skill_target_gesture.is_active():
		push_error("skill targeting should be active")
		ok = false
	if not _main._targeting_focus.is_prompt_visible():
		push_error("target prompt should be visible before aiming")
		ok = false
	for cell in _target_cells:
		if not _main._board._skill_targets.has(cell):
			push_error("missing target data at %s" % str(cell))
			ok = false
			continue
		var tile = _main._board._tiles[_main._board._cell_index(cell)]
		if tile._skill_highlight.visible:
			push_error("tile highlight should yield to the focus frame at %s" % str(cell))
			ok = false
	print("targeting focus preview check: %s" % ("OK" if ok else "FAIL"))
	get_tree().quit(0 if ok else 1)
