extends Control
class_name JadeTile

signal clicked(index: int)
## 左键按下（松开才发 clicked）：供法天象地九宫非中心格转发长按攻击计时。
signal press_started(index: int)

const TILE_SHADER := preload("res://shaders/jade_tile.gdshader")
const MURAL_SHADER := preload("res://shaders/dunhuang_tile.gdshader")
const LOTUS_SHADER := preload("res://shaders/lotus_tile.gdshader")
const SPLASH_SHADER := preload("res://shaders/splash_tile.gdshader")

const JadeTilePalette := preload("res://scripts/jade_tile_palette.gd")
const JadeTileHighlights := preload("res://scripts/jade_tile_highlights.gd")
const JadeTileArt := preload("res://scripts/jade_tile_art.gd")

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
var _attack_range_highlight: Panel
var _move_highlight: Panel
var _place_highlight: Panel
var _swap_highlight: Panel
var _skill_highlight: Panel
var _taunt_highlight: Panel
var _material: ShaderMaterial
var _state_tween: Tween
var _flash_tween: Tween
var _taunt_tween: Tween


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

	# 攻击范围：淡红罩色 + 1px 细红框；先加，保证其他高亮框画在它上面。
	_attack_range_highlight = JadeTileHighlights.make(
		self, "AttackRangeHighlight",
		Color(0.95, 0.34, 0.28, 0.20), Color(1.0, 0.38, 0.30, 0.88), 1
	)
	_move_highlight = JadeTileHighlights.make(
		self, "MoveHighlight",
		Color(0.55, 0.85, 0.65, 0.26), Color(0.65, 1.0, 0.78, 0.92)
	)
	_place_highlight = JadeTileHighlights.make(
		self, "PlaceHighlight",
		Color(0.78, 0.62, 0.30, 0.20), Color(0.92, 0.78, 0.46, 0.92)
	)
	_swap_highlight = JadeTileHighlights.make(
		self, "SwapHighlight",
		Color(0.62, 0.28, 0.22, 0.20), Color(0.86, 0.48, 0.34, 0.96)
	)
	_skill_highlight = JadeTileHighlights.make(
		self, "SkillHighlight",
		Color(0.66, 0.16, 0.11, 0.24), Color(1.0, 0.36, 0.25, 0.96)
	)
	_taunt_highlight = JadeTileHighlights.make(
		self, "TauntHighlight",
		Color(0.72, 0.20, 0.12, 0.28), Color(1.0, 0.44, 0.28, 0.98)
	)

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
	match tile_theme:
		TileTheme.MURAL:
			JadeTilePalette.apply_mural(_material, dark_tile, index, grid_position)
		TileTheme.LOTUS:
			JadeTilePalette.apply_lotus(_material, grid_position, index)
		TileTheme.SPLASH:
			JadeTilePalette.apply_splash(_material, dark_tile, false, index, grid_position)
		TileTheme.SPLASH_CLEAN:
			JadeTilePalette.apply_splash(_material, dark_tile, true, index, grid_position)
		_:
			JadeTilePalette.apply_jade(_material, dark_tile, ink_tone, index, grid_position)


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


## 攻击瞄准范围：格子底层的淡红滤镜（瓷砖 z 低于棋子，不会盖住棋子）。
func set_attack_range_highlight(value: bool) -> void:
	if is_instance_valid(_attack_range_highlight):
		_attack_range_highlight.visible = value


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


## 嘲讽拦截提示：红色描边脉冲两次后淡出；独立于技能高亮，互不清除。
func flash_taunt() -> void:
	if not is_instance_valid(_taunt_highlight):
		return
	if _taunt_tween != null and _taunt_tween.is_valid():
		_taunt_tween.kill()
	_taunt_highlight.visible = true
	_taunt_highlight.modulate.a = 0.0
	_taunt_tween = create_tween()
	_taunt_tween.tween_property(_taunt_highlight, "modulate:a", 1.0, 0.10)
	_taunt_tween.tween_property(_taunt_highlight, "modulate:a", 0.35, 0.16)
	_taunt_tween.tween_property(_taunt_highlight, "modulate:a", 1.0, 0.16)
	_taunt_tween.tween_property(_taunt_highlight, "modulate:a", 0.0, 0.22)
	_taunt_tween.tween_callback(func() -> void: _taunt_highlight.visible = false)


func get_side_color() -> Color:
	match tile_theme:
		TileTheme.MURAL:
			return JadeTilePalette.MURAL_DARK_SIDE if dark_tile \
				else JadeTilePalette.MURAL_LIGHT_SIDE
		TileTheme.LOTUS:
			return JadeTilePalette.LOTUS_SIDE
		TileTheme.SPLASH, TileTheme.SPLASH_CLEAN:
			return JadeTilePalette.SPLASH_SIDE
	if ink_tone:
		return JadeTilePalette.INK_SIDE if dark_tile else JadeTilePalette.LIGHT_SIDE
	return JadeTilePalette.DARK_SIDE if dark_tile else JadeTilePalette.LIGHT_SIDE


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
			press_started.emit(index)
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


func _draw() -> void:
	JadeTileArt.draw(self, size, press_scale, hover_amount, selected_amount, get_side_color())
