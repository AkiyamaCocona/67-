extends Control

## 拖拽层：商店/备战席按住左键后，跟着鼠标画一枚棋子影子；
## 松手时把落点交给 main 判定，不自己执行规则。
##
## 只在拖拽期间消费输入；平时完全透明且不拦截点击。

signal moved(position: Vector2)
signal dropped(position: Vector2)
signal cancelled

const PIECE_VIEW_SCRIPT := preload("res://scripts/art/piece_view.gd")
const CHEST_VIEW_SCRIPT := preload("res://scripts/art/chest_view.gd")
const GOLD := Color("#c8a45e")
const SEAL := Color("#a64230")
const INK := Color("#242b24")
const UiLayers := preload("res://scripts/ui/ui_layers.gd")

var dragging := false
var _piece: Dictionary = {}
var _color := Color("#3f493f")
var _token_size := 72.0
var _valid := false
var _ghost: Control
var _chest_ghost: Control
var _hint: Label
var _pos := Vector2.ZERO


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = UiLayers.DRAG_SHADOW


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and dragging:
		cancel()


func _build_nodes() -> void:
	if is_instance_valid(_ghost):
		return
	_ghost = PIECE_VIEW_SCRIPT.new()
	_ghost.name = "DragGhost"
	_ghost.setup({}, _color, "", PIECE_VIEW_SCRIPT.Mode.TOKEN)
	_ghost.set_ghost(true)
	_ghost.set_interactive(false)
	add_child(_ghost)

	_chest_ghost = CHEST_VIEW_SCRIPT.new()
	_chest_ghost.name = "DragChestGhost"
	_chest_ghost.visible = false
	_chest_ghost.modulate.a = 0.92
	add_child(_chest_ghost)

	_hint = Label.new()
	_hint.name = "DragHint"
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["KaiTi", "STKaiti", "楷体", "Microsoft YaHei UI", "Microsoft YaHei"])
	font.font_weight = 500
	font.allow_system_fallback = true
	_hint.add_theme_font_override("font", font)
	_hint.add_theme_font_size_override("font_size", 14)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_theme_color_override("font_color", Color(0.94, 0.89, 0.76, 0.96))
	_hint.add_theme_color_override("font_shadow_color", Color(0.02, 0.03, 0.02, 0.85))
	_hint.add_theme_constant_override("shadow_offset_x", 1)
	_hint.add_theme_constant_override("shadow_offset_y", 1)
	add_child(_hint)


func begin(
	piece: Dictionary,
	faction_color: Color,
	token_size: float,
	star := 1,
	hp := -1,
	atk := -1,
	base_hp := -1,
	base_atk := -1,
	keywords: Dictionary = {},
	jingang := false
) -> void:
	_build_nodes()
	_piece = piece
	_color = faction_color
	_token_size = maxf(28.0, token_size)
	_ghost.setup(piece, faction_color, "", PIECE_VIEW_SCRIPT.Mode.TOKEN)
	_ghost.set_star(star)
	_ghost.set_keywords(keywords)
	_ghost.set_jingang(jingang)
	_ghost.set_status_seal_order({})
	if base_hp >= 0 or base_atk >= 0:
		_ghost.set_stat_baseline(base_hp, base_atk)
	if hp >= 0:
		_ghost.set_hp(hp, hp)
	if atk >= 0:
		_ghost.set_atk(atk)
	_ghost.set_ghost(true)
	_ghost.visible = true
	if is_instance_valid(_chest_ghost):
		_chest_ghost.visible = false
	_ghost.size = Vector2(_token_size, _token_size)
	_hint.visible = false
	dragging = true
	_valid = false
	_follow(get_global_mouse_position())
	queue_redraw()


## 拖拽宝箱影子：外形用备战席同款水墨宝箱，不参与规则。
func begin_chest(rarity: int, token_size: float) -> void:
	_build_nodes()
	_piece = {}
	_token_size = maxf(28.0, token_size)
	_ghost.visible = false
	_chest_ghost.visible = true
	_chest_ghost.set_rarity(rarity)
	_chest_ghost.modulate.a = 0.92
	_hint.visible = false
	dragging = true
	_valid = false
	_follow(get_global_mouse_position())
	queue_redraw()


func set_valid(value: bool, hint_text := "") -> void:
	_valid = value
	if not is_instance_valid(_hint):
		return
	_hint.text = hint_text
	_hint.visible = dragging and hint_text != ""
	_layout_nodes()
	queue_redraw()


func cancel() -> void:
	if not dragging:
		return
	dragging = false
	_hide()
	cancelled.emit()


func _hide() -> void:
	if is_instance_valid(_ghost):
		_ghost.visible = false
	if is_instance_valid(_chest_ghost):
		_chest_ghost.visible = false
	if is_instance_valid(_hint):
		_hint.visible = false
	modulate.a = 1.0
	queue_redraw()


func _follow(pos: Vector2) -> void:
	_pos = pos
	if not dragging:
		return
	_layout_nodes()
	queue_redraw()


func _layout_nodes() -> void:
	if not is_instance_valid(_ghost):
		return
	_ghost.size = Vector2(_token_size, _token_size)
	_ghost.pivot_offset = Vector2(_token_size, _token_size) * 0.5
	_ghost.position = _pos - Vector2(_token_size, _token_size) * 0.5
	if is_instance_valid(_chest_ghost):
		_chest_ghost.size = Vector2(_token_size, _token_size)
		_chest_ghost.pivot_offset = Vector2(_token_size, _token_size) * 0.5
		_chest_ghost.position = _pos - Vector2(_token_size, _token_size) * 0.5
	if not is_instance_valid(_hint):
		return
	_hint.size = Vector2(maxf(180.0, _token_size * 3.2), 22.0)
	_hint.position = _pos + Vector2(-_hint.size.x * 0.5, _token_size * 0.58)
	_hint.add_theme_color_override(
		"font_color",
		Color(0.94, 0.89, 0.76, 0.96) if _valid else Color(0.94, 0.72, 0.62, 0.96)
	)


func _input(event: InputEvent) -> void:
	if not dragging:
		return

	if event is InputEventMouseMotion:
		_follow((event as InputEventMouseMotion).position)
		moved.emit(_pos)
		get_viewport().set_input_as_handled()
		return

	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_LEFT and not button.pressed:
			var drop_pos := button.position
			dragging = false
			_hide()
			dropped.emit(drop_pos)
			get_viewport().set_input_as_handled()
		elif button.button_index == MOUSE_BUTTON_RIGHT and button.pressed:
			cancel()
			get_viewport().set_input_as_handled()
		return

	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and key.keycode == KEY_ESCAPE:
			cancel()
			get_viewport().set_input_as_handled()


func _draw() -> void:
	if not dragging or not is_instance_valid(_ghost):
		return
	var center := _pos + Vector2(0.0, _token_size * 0.10)
	var radius := _token_size * 0.56
	var color := GOLD if _valid else SEAL
	# 地面投影
	draw_set_transform(center + Vector2(0.0, radius * 0.86), 0.0, Vector2(1.0, 0.30))
	draw_circle(Vector2.ZERO, radius * 0.92, Color(0.02, 0.03, 0.02, 0.26))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# 落点环
	draw_arc(center, radius, 0.0, TAU, 48, Color(color.r, color.g, color.b, 0.30), 6.0, true)
	draw_arc(center, radius, 0.0, TAU, 48, color, 1.6, true)
