extends Control

## 技能选目标聚焦层（纯本机表现，不读写规则）：
## - 全屏压暗，让可选目标与瞄准箭头成为视觉焦点；
## - 在暗层之上重绘本次可选目标的高亮边框（技能红 / 腾云绿）；
## - 屏幕中央一行呼吸的金色提示；正式开始选择目标后提示隐藏；
## - 选择完成 / 取消后恢复画面。
## 联机不新增命令或快照字段：客机按同一份公开目标在本地显示。

const UiLayers := preload("res://scripts/ui/ui_layers.gd")

const PROMPT_TEXT := "请选择一个目标"
const DIM := Color(0.012, 0.016, 0.012, 0.62)
const GOLD := Color("#e3c47c")
const GOLD_OUTLINE := Color(0.12, 0.08, 0.02, 0.96)
const GOLD_SHADOW := Color(0.02, 0.02, 0.01, 0.88)
const SKILL_FILL := Color(0.66, 0.16, 0.11, 0.22)
const SKILL_BORDER := Color(1.0, 0.40, 0.26, 1.0)
const MOVE_FILL := Color(0.55, 0.85, 0.65, 0.20)
const MOVE_BORDER := Color(0.68, 1.0, 0.80, 1.0)
## 提示字呼吸一个来回的时长（秒）。
const BREATH_PERIOD := 2.2

var _prompt: Label
var _active := false
var _prompt_visible := false
var _board = null
var _cells: Array = []
var _fill := SKILL_FILL
var _border := SKILL_BORDER
## 瞄准箭头是聚焦层的兄弟节点：激活期间临时提到暗层之上，结束时还原。
var _arrow = null
var _time := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = UiLayers.TARGETING_FOCUS
	visible = false
	set_process(false)
	resized.connect(_layout_prompt)


## font 由 main 的楷体字库传入；只建提示字，不读对局状态。
func setup(font: Font) -> void:
	_prompt = Label.new()
	_prompt.name = "TargetPrompt"
	_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_prompt.text = PROMPT_TEXT
	if font != null:
		_prompt.add_theme_font_override("font", font)
	_prompt.add_theme_color_override("font_color", GOLD)
	_prompt.add_theme_color_override("font_outline_color", GOLD_OUTLINE)
	_prompt.add_theme_color_override("font_shadow_color", GOLD_SHADOW)
	_prompt.add_theme_constant_override("shadow_offset_x", 2)
	_prompt.add_theme_constant_override("shadow_offset_y", 3)
	_prompt.visible = false
	add_child(_prompt)
	_layout_prompt()


func is_active() -> bool:
	return _active


func is_prompt_visible() -> bool:
	return _prompt_visible


## 进入聚焦：kind = "skill"（红框）或 "move"（绿框，筋斗云落点）。
## arrow 可传瞄准箭头节点，激活期间会被提到暗层之上。
func begin(prompt_text: String, board, cells: Array, kind := "skill", arrow = null) -> void:
	if _active:
		end()
	_active = true
	_board = board
	_cells = cells.duplicate()
	_set_kind(kind)
	_arrow = arrow if is_instance_valid(arrow) else null
	if _arrow != null:
		_arrow.z_index = UiLayers.TARGETING_ARROW
	visible = true
	_show_prompt(prompt_text)
	queue_redraw()


## 玩家正式开始选择目标（按下瞄准 / 悬停合法落点）：提示词消失，暗层保留。
func begin_selection() -> void:
	if _active:
		_hide_prompt()


## 选择完成或取消：恢复画面与箭头层级。
func end() -> void:
	if not _active:
		return
	_active = false
	_hide_prompt()
	_board = null
	_cells.clear()
	if is_instance_valid(_arrow):
		_arrow.z_index = UiLayers.ATTACK_ARROW
	_arrow = null
	visible = false
	queue_redraw()


func _process(delta: float) -> void:
	if not _prompt_visible or not is_instance_valid(_prompt):
		set_process(false)
		return
	_time += delta
	var wave := 0.5 + 0.5 * sin(TAU * _time / BREATH_PERIOD)
	_prompt.modulate.a = lerpf(0.45, 1.0, wave)


func _layout_prompt() -> void:
	if not is_instance_valid(_prompt):
		return
	var scale := clampf(size.y / 1000.0, 0.65, 2.6) if size.y > 1.0 else 1.0
	_prompt.add_theme_font_size_override("font_size", maxi(20, int(round(38.0 * scale))))
	_prompt.add_theme_constant_override("outline_size", maxi(2, int(round(6.0 * scale))))


func _show_prompt(prompt_text: String) -> void:
	if not is_instance_valid(_prompt):
		return
	_prompt.text = prompt_text if prompt_text != "" else PROMPT_TEXT
	_prompt.modulate.a = 1.0
	_prompt.visible = true
	_prompt_visible = true
	_time = 0.0
	set_process(true)


func _hide_prompt() -> void:
	_prompt_visible = false
	set_process(false)
	if is_instance_valid(_prompt):
		_prompt.visible = false
		_prompt.modulate.a = 1.0


func _set_kind(kind: String) -> void:
	var moving := kind == "move"
	_fill = MOVE_FILL if moving else SKILL_FILL
	_border = MOVE_BORDER if moving else SKILL_BORDER


func _draw() -> void:
	if not _active:
		return
	draw_rect(Rect2(Vector2.ZERO, size), DIM)
	if not is_instance_valid(_board):
		return
	var inverse := get_global_transform().affine_inverse()
	for cell in _cells:
		var rect: Rect2 = _board.cell_global_rect(cell)
		if rect.size.x <= 0.0 or rect.size.y <= 0.0:
			continue
		var top_left: Vector2 = inverse * rect.position
		var bottom_right: Vector2 = inverse * rect.end
		rect = Rect2(top_left, bottom_right - top_left).grow(-2.0)
		if rect.size.x <= 0.0 or rect.size.y <= 0.0:
			continue
		draw_rect(rect, _fill)
		draw_rect(rect.grow(1.5), Color(_border, 0.30), false, 6.0)
		draw_rect(rect, _border, false, 3.0)
		_draw_corner_marks(rect)


## 四角短准星，沿用攻击瞄准的「锁定」语言。
func _draw_corner_marks(rect: Rect2) -> void:
	var arm := minf(rect.size.x, rect.size.y) * 0.24
	var width := 4.0
	var top_left := rect.position
	var bottom_right := rect.end
	var top_right := Vector2(bottom_right.x, top_left.y)
	var bottom_left := Vector2(top_left.x, bottom_right.y)
	draw_line(top_left, top_left + Vector2(arm, 0.0), _border, width)
	draw_line(top_left, top_left + Vector2(0.0, arm), _border, width)
	draw_line(top_right, top_right - Vector2(arm, 0.0), _border, width)
	draw_line(top_right, top_right + Vector2(0.0, arm), _border, width)
	draw_line(bottom_left, bottom_left + Vector2(arm, 0.0), _border, width)
	draw_line(bottom_left, bottom_left - Vector2(0.0, arm), _border, width)
	draw_line(bottom_right, bottom_right - Vector2(arm, 0.0), _border, width)
	draw_line(bottom_right, bottom_right - Vector2(0.0, arm), _border, width)
