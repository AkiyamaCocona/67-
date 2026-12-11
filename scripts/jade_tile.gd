extends Control
class_name JadeTile

signal clicked(index: int)

const TILE_SHADER := preload("res://shaders/jade_tile.gdshader")
const MURAL_SHADER := preload("res://shaders/dunhuang_tile.gdshader")
const LOTUS_SHADER := preload("res://shaders/lotus_tile.gdshader")
const SPLASH_SHADER := preload("res://shaders/splash_tile.gdshader")

const LIGHT_FACE := Color("#e4ead6")
const LIGHT_EDGE := Color("#a9bb9b")
const LIGHT_SIDE := Color("#728a74")
const DARK_FACE := Color("#6d9a80")
const DARK_EDGE := Color("#3b624e")
const DARK_SIDE := Color("#294738")

# Ink-wash tone used by the borderless board: desaturated warm grey so the
# dark squares sit quietly inside the rice-paper backdrop.
const INK_FACE := Color("#8e938c")
const INK_EDGE := Color("#5c625c")
const INK_SIDE := Color("#414640")

# Painted Dunhuang palette.  The board alternates chalk plaster and earth-red
# grounds; motifs switch between malachite lotus and azurite lattice.
const MURAL_LIGHT_GROUND := Color("#e9d9b7")
const MURAL_LIGHT_SHADOW := Color("#c3a479")
const MURAL_LIGHT_SIDE := Color("#8a6a45")
const MURAL_DARK_GROUND := Color("#b04a2e")
const MURAL_DARK_SHADOW := Color("#7e3521")
const MURAL_DARK_SIDE := Color("#6b3020")
const MURAL_BORDER := Color("#4a2c1c")
const MURAL_BORDER_DARK := Color("#3c1c12")
const MURAL_GOLD := Color("#c9a14c")
const MURAL_GOLD_LIGHT := Color("#d9b878")
const MURAL_GREEN := Color("#4f8b70")
const MURAL_BLUE := Color("#2f6e86")
const MURAL_OCHRE := Color("#d3a145")
const MURAL_OCHRE_LIGHT := Color("#e2b860")
const MURAL_CREAM := Color("#f3e8cd")

# Monochrome woodblock palette: two paper grounds, one warm black ink.
const LOTUS_PAPER := Color("#f7f1e4")
const LOTUS_PAPER_SHADOW := Color("#ded0b2")
const LOTUS_PEACH := Color("#f3dcb2")
const LOTUS_PEACH_SHADOW := Color("#d9bd8d")
const LOTUS_INK := Color("#17120e")
const LOTUS_SIDE := Color("#c7b28a")

# Splash-paint palette: aged bone pigment against charcoal slate, with a
# smeared hero-colour accent (blood red on dark squares, cold steel on light).
const SPLASH_LIGHT := Color("#c4b795")
const SPLASH_DARK := Color("#262c31")
const SPLASH_ACCENT_RED := Color("#8a2a20")
const SPLASH_ACCENT_BLUE := Color("#2c5a72")
const SPLASH_INK := Color("#141210")
const SPLASH_GOLD := Color("#c8a45e")
const SPLASH_SIDE := Color("#1c1f21")

const GOLD := Color("#c8a45e")

# Tile themes (driven by the TileTheme enum).  JADE = framed jade board, INK = borderless ink board, MURAL = Dunhuang board,
# LOTUS = monochrome ink-lotus tile sheet, SPLASH = dark-fantasy oil impasto,
# SPLASH_CLEAN = the same impasto with calm, low-noise paint.
enum TileTheme { JADE, INK, MURAL, LOTUS, SPLASH, SPLASH_CLEAN }

@export var index := -1
@export var grid_position := Vector2i.ZERO
@export var dark_tile := false

var tile_theme := TileTheme.JADE
var ink_tone := false

var hovered := false
var selected := false
var pressing := false

var hover_amount := 0.0
var selected_amount := 0.0
var flash_amount := 0.0
var press_scale := 1.0

var _face: ColorRect
var _move_highlight: Panel
var _place_highlight: Panel
var _swap_highlight: Panel
var _skill_highlight: Panel
var _material: ShaderMaterial
var _state_tween: Tween
var _flash_tween: Tween


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	focus_mode = Control.FOCUS_CLICK

	_face = ColorRect.new()
	_face.name = "JadeFace"
	_face.color = Color.WHITE
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.set_anchors_preset(Control.PRESET_TOP_LEFT)
	add_child(_face)

	_material = ShaderMaterial.new()
	_material.shader = TILE_SHADER
	_face.material = _material

	_move_highlight = Panel.new()
	_move_highlight.name = "MoveHighlight"
	_move_highlight.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_move_highlight.visible = false
	_move_highlight.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var highlight_style := StyleBoxFlat.new()
	highlight_style.bg_color = Color(0.55, 0.85, 0.65, 0.26)
	highlight_style.border_color = Color(0.65, 1.0, 0.78, 0.92)
	highlight_style.border_width_left = 2
	highlight_style.border_width_top = 2
	highlight_style.border_width_right = 2
	highlight_style.border_width_bottom = 2
	highlight_style.corner_radius_top_left = 4
	highlight_style.corner_radius_top_right = 4
	highlight_style.corner_radius_bottom_left = 4
	highlight_style.corner_radius_bottom_right = 4
	_move_highlight.add_theme_stylebox_override("panel", highlight_style)
	add_child(_move_highlight)

	_place_highlight = Panel.new()
	_place_highlight.name = "PlaceHighlight"
	_place_highlight.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place_highlight.visible = false
	_place_highlight.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var place_style := StyleBoxFlat.new()
	place_style.bg_color = Color(0.78, 0.62, 0.30, 0.20)
	place_style.border_color = Color(0.92, 0.78, 0.46, 0.92)
	place_style.border_width_left = 2
	place_style.border_width_top = 2
	place_style.border_width_right = 2
	place_style.border_width_bottom = 2
	place_style.corner_radius_top_left = 4
	place_style.corner_radius_top_right = 4
	place_style.corner_radius_bottom_left = 4
	place_style.corner_radius_bottom_right = 4
	_place_highlight.add_theme_stylebox_override("panel", place_style)
	add_child(_place_highlight)

	_swap_highlight = Panel.new()
	_swap_highlight.name = "SwapHighlight"
	_swap_highlight.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_swap_highlight.visible = false
	_swap_highlight.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var swap_style := StyleBoxFlat.new()
	swap_style.bg_color = Color(0.62, 0.28, 0.22, 0.20)
	swap_style.border_color = Color(0.86, 0.48, 0.34, 0.96)
	swap_style.border_width_left = 2
	swap_style.border_width_top = 2
	swap_style.border_width_right = 2
	swap_style.border_width_bottom = 2
	swap_style.corner_radius_top_left = 4
	swap_style.corner_radius_top_right = 4
	swap_style.corner_radius_bottom_left = 4
	swap_style.corner_radius_bottom_right = 4
	_swap_highlight.add_theme_stylebox_override("panel", swap_style)
	add_child(_swap_highlight)

	_skill_highlight = Panel.new()
	_skill_highlight.name = "SkillHighlight"
	_skill_highlight.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skill_highlight.visible = false
	_skill_highlight.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var skill_style := StyleBoxFlat.new()
	skill_style.bg_color = Color(0.66, 0.16, 0.11, 0.24)
	skill_style.border_color = Color(1.0, 0.36, 0.25, 0.96)
	skill_style.border_width_left = 2
	skill_style.border_width_top = 2
	skill_style.border_width_right = 2
	skill_style.border_width_bottom = 2
	skill_style.corner_radius_top_left = 4
	skill_style.corner_radius_top_right = 4
	skill_style.corner_radius_bottom_left = 4
	skill_style.corner_radius_bottom_right = 4
	_skill_highlight.add_theme_stylebox_override("panel", skill_style)
	add_child(_skill_highlight)

	_apply_palette()
	_sync_face_rect()
	_set_hover(0.0)
	_set_selected(0.0)
	_set_flash(0.0)
	_set_press_scale(1.0)

	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_sync_face_rect()
		queue_redraw()


func _sync_face_rect() -> void:
	if not is_instance_valid(_face):
		return
	_face.size = size
	_face.pivot_offset = size * 0.5
	_face.position = Vector2.ZERO


func _apply_palette() -> void:
	if not is_instance_valid(_material):
		return
	if tile_theme == TileTheme.MURAL:
		_apply_mural_palette()
		return
	if tile_theme == TileTheme.LOTUS:
		_apply_lotus_palette()
		return
	if tile_theme == TileTheme.SPLASH or tile_theme == TileTheme.SPLASH_CLEAN:
		_apply_splash_palette()
		return
	var face_color := LIGHT_FACE
	var edge_color := LIGHT_EDGE
	if dark_tile:
		if ink_tone:
			face_color = INK_FACE
			edge_color = INK_EDGE
		else:
			face_color = DARK_FACE
			edge_color = DARK_EDGE
	_material.set_shader_parameter("jade_color", face_color)
	_material.set_shader_parameter("jade_edge", edge_color)
	_material.set_shader_parameter("gold_color", GOLD)
	_material.set_shader_parameter("tile_seed", float(index) * 0.173 + float(grid_position.x) * 0.071)
	_material.set_shader_parameter("wash_enabled", 1.0 if ink_tone else 0.0)
	_material.set_shader_parameter("wash_gain", 1.0 if dark_tile else 0.42)
	_material.set_shader_parameter("wash_flip", 1.0 if dark_tile else 0.0)


func _apply_mural_palette() -> void:
	var ground := MURAL_LIGHT_GROUND
	var shadow := MURAL_LIGHT_SHADOW
	var border := MURAL_BORDER
	var line := MURAL_GOLD
	var motif_a := MURAL_GREEN
	var motif_b := MURAL_BLUE
	var accent := MURAL_OCHRE
	var mode := 0.0
	if dark_tile:
		ground = MURAL_DARK_GROUND
		shadow = MURAL_DARK_SHADOW
		border = MURAL_BORDER_DARK
		line = MURAL_GOLD_LIGHT
		motif_a = MURAL_BLUE
		motif_b = MURAL_GREEN
		accent = MURAL_OCHRE_LIGHT
		mode = 1.0
	_material.set_shader_parameter("ground_color", ground)
	_material.set_shader_parameter("ground_shadow", shadow)
	_material.set_shader_parameter("border_color", border)
	_material.set_shader_parameter("line_color", line)
	_material.set_shader_parameter("motif_a", motif_a)
	_material.set_shader_parameter("motif_b", motif_b)
	_material.set_shader_parameter("accent_color", accent)
	_material.set_shader_parameter("cream_color", MURAL_CREAM)
	_material.set_shader_parameter("motif_mode", mode)
	_material.set_shader_parameter("tile_seed", float(index) * 0.173 + float(grid_position.x) * 0.071)


func _apply_lotus_palette() -> void:
	# Top-left -> bottom-right cycle: 1 2 3 4 / 4 1 2 3 / ...
	var pattern := posmod(grid_position.x - grid_position.y, 4)
	var bold := pattern == 1 or pattern == 3
	var paper := LOTUS_PEACH if bold else LOTUS_PAPER
	var shadow := LOTUS_PEACH_SHADOW if bold else LOTUS_PAPER_SHADOW
	_material.set_shader_parameter("paper_color", paper)
	_material.set_shader_parameter("paper_shadow", shadow)
	_material.set_shader_parameter("ink_color", LOTUS_INK)
	_material.set_shader_parameter("motif_index", float(pattern))
	_material.set_shader_parameter("tile_seed", float(index) * 0.173 + float(grid_position.x) * 0.071)


func _apply_splash_palette() -> void:
	var accent := SPLASH_ACCENT_RED if dark_tile else SPLASH_ACCENT_BLUE
	_material.set_shader_parameter("paint_light", SPLASH_LIGHT)
	_material.set_shader_parameter("paint_dark", SPLASH_DARK)
	_material.set_shader_parameter("accent_color", accent)
	_material.set_shader_parameter("ink_color", SPLASH_INK)
	_material.set_shader_parameter("gold_color", SPLASH_GOLD)
	_material.set_shader_parameter("is_dark", 1.0 if dark_tile else 0.0)
	_material.set_shader_parameter("clean_amount", 1.0 if tile_theme == TileTheme.SPLASH_CLEAN else 0.0)
	_material.set_shader_parameter("tile_seed", float(index) * 0.173 + float(grid_position.x) * 0.071)


func set_wash_rect(origin: Vector2, extent: float) -> void:
	if not is_instance_valid(_material) or tile_theme == TileTheme.MURAL:
		return
	_material.set_shader_parameter("board_origin", origin)
	_material.set_shader_parameter("board_extent", extent)


func set_tile_theme(value: int) -> void:
	if tile_theme == value:
		return
	tile_theme = value as TileTheme
	ink_tone = tile_theme == TileTheme.INK
	if is_instance_valid(_material):
		if tile_theme == TileTheme.MURAL:
			_material.shader = MURAL_SHADER
		elif tile_theme == TileTheme.LOTUS:
			_material.shader = LOTUS_SHADER
		elif tile_theme == TileTheme.SPLASH:
			_material.shader = SPLASH_SHADER
		elif tile_theme == TileTheme.SPLASH_CLEAN:
			_material.shader = SPLASH_SHADER
		else:
			_material.shader = TILE_SHADER
	_apply_palette()
	queue_redraw()


func set_ink_tone(value: bool) -> void:
	set_tile_theme(TileTheme.INK if value else TileTheme.JADE)


func set_selected(value: bool) -> void:
	selected = value
	_refresh_state(0.20)


func set_move_highlight(value: bool) -> void:
	if is_instance_valid(_move_highlight):
		_move_highlight.visible = value


## 拖拽放置目标（金色描边），与移动可达格（绿色）区分。
func set_place_highlight(value: bool) -> void:
	if is_instance_valid(_place_highlight):
		_place_highlight.visible = value


## 拖拽交换目标（朱砂描边），与放置空格（金色）区分。
func set_swap_highlight(value: bool) -> void:
	if is_instance_valid(_swap_highlight):
		_swap_highlight.visible = value


## 技能可选目标（红色准星框），与移动绿框、放置金框区分。
func set_skill_highlight(value: bool) -> void:
	if is_instance_valid(_skill_highlight):
		_skill_highlight.visible = value


func get_side_color() -> Color:
	if tile_theme == TileTheme.MURAL:
		return MURAL_DARK_SIDE if dark_tile else MURAL_LIGHT_SIDE
	if tile_theme == TileTheme.LOTUS:
		return LOTUS_SIDE
	if tile_theme == TileTheme.SPLASH or tile_theme == TileTheme.SPLASH_CLEAN:
		return SPLASH_SIDE
	if ink_tone:
		return INK_SIDE if dark_tile else LIGHT_SIDE
	return DARK_SIDE if dark_tile else LIGHT_SIDE


func _on_mouse_entered() -> void:
	hovered = true
	_refresh_state(0.16)


func _on_mouse_exited() -> void:
	hovered = false
	if pressing:
		pressing = false
	_refresh_state(0.18)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			pressing = true
			grab_focus()
			_refresh_state(0.06)
			accept_event()
		elif pressing:
			pressing = false
			clicked.emit(index)
			_pulse()
			_refresh_state(0.24)
			accept_event()


func _refresh_state(duration := 0.18) -> void:
	var target_hover := 0.0
	var target_selected := 1.0 if selected else 0.0
	var target_scale := 1.0

	# The tile never leaves its slot: hover just swells it in place, and the
	# cast shadow below communicates how far it has "risen" off the board.
	if pressing:
		target_scale = 0.958
		target_hover = 0.55
	elif hovered:
		target_hover = 1.0
		target_scale = 1.05
	elif selected:
		target_hover = 0.36
		target_scale = 1.012

	z_index = index + (20 if hovered or selected else 0)

	if is_instance_valid(_state_tween) and _state_tween.is_valid():
		_state_tween.kill()

	_state_tween = create_tween().set_parallel(true)
	_state_tween.tween_method(_set_hover, hover_amount, target_hover, duration) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_state_tween.tween_method(_set_selected, selected_amount, target_selected, duration) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_state_tween.tween_method(_set_press_scale, press_scale, target_scale, duration) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _pulse() -> void:
	if is_instance_valid(_flash_tween) and _flash_tween.is_valid():
		_flash_tween.kill()
	_set_flash(1.0)
	_flash_tween = create_tween()
	_flash_tween.tween_method(_set_flash, 1.0, 0.0, 0.46) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _set_hover(value: float) -> void:
	hover_amount = value
	if is_instance_valid(_material):
		_material.set_shader_parameter("hover_amount", hover_amount)
	queue_redraw()


func _set_selected(value: float) -> void:
	selected_amount = value
	if is_instance_valid(_material):
		_material.set_shader_parameter("selected_amount", selected_amount)
	queue_redraw()


func _set_flash(value: float) -> void:
	flash_amount = value
	if is_instance_valid(_material):
		_material.set_shader_parameter("press_flash", flash_amount)


func _set_press_scale(value: float) -> void:
	press_scale = value
	if is_instance_valid(_face):
		_face.scale = Vector2.ONE * press_scale
	# The halo, side lip and cast shadow are drawn here, so they must follow
	# the scaled face every frame of the tween.
	queue_redraw()


func _make_box(color: Color, radius: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.corner_radius_top_left = radius
	box.corner_radius_top_right = radius
	box.corner_radius_bottom_left = radius
	box.corner_radius_bottom_right = radius
	box.anti_aliasing = true
	box.anti_aliasing_size = 1.0
	return box


func _draw() -> void:
	if size.x < 4.0:
		return

	var w := size.x
	# Match the ColorRect's centred scaling so every drawn layer tracks the face.
	var face_rect := Rect2((size - size * press_scale) * 0.5, size * press_scale)
	var radius := maxi(4, int(w * 0.075))

	var elevation := clampf(hover_amount + selected_amount * 0.42, 0.0, 1.0)

	# Warm halo that follows the enlarged face.
	var glow := maxf(hover_amount, selected_amount * 0.58)
	if glow > 0.01:
		var halo := Color(1.0, 0.795, 0.430, 0.060 * glow)
		draw_style_box(_make_box(halo, radius + 4), face_rect.grow(7.0 + hover_amount * 2.5))
		var inner_halo := Color(1.0, 0.865, 0.540, 0.115 * glow)
		draw_style_box(_make_box(inner_halo, radius + 2), face_rect.grow(2.2))

	# Cast shadow.  The face stays in its slot, so the shadow carries the sense
	# of height: it slides away from the light at a 45° down-right angle,
	# spreads wider and softens as the tile rises.
	var cast := 2.0 + elevation * 8.0
	var core_alpha := 0.285 * (1.0 - elevation * 0.30)
	for i in range(5):
		var grow := float(i) * (1.9 + elevation * 1.5)
		var alpha := (core_alpha / (1.0 + float(i) * 1.15)) * (0.85 + elevation * 0.28)
		var shadow_rect := Rect2(face_rect.position + Vector2(cast, cast), face_rect.size - Vector2(2.0, 2.0)).grow(grow)
		draw_style_box(_make_box(Color(0.006, 0.012, 0.009, alpha), radius + i), shadow_rect)

	# Extruded jade side, kept proportional to the scaled face.
	var side_rect := Rect2(face_rect.position + Vector2(1.5, 2.0), face_rect.size - Vector2(3.0, 3.0))
	var side := get_side_color()
	draw_style_box(_make_box(side, radius), side_rect)
	draw_style_box(_make_box(side.darkened(0.22), radius), Rect2(face_rect.position + Vector2(2.0, 3.4), face_rect.size - Vector2(4.0, 4.4)))

	# A slim warm line under the face separates the polished top from the side.
	draw_style_box(_make_box(Color(0.71, 0.57, 0.31, 0.18), radius), Rect2(face_rect.position + Vector2(1.0, 0.5), face_rect.size - Vector2(2.0, 2.0)))
