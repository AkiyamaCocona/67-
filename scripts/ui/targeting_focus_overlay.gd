extends Control

## 技能选目标聚焦层（纯本机表现，不读写规则）：
## - 全屏压暗，让可选目标与瞄准箭头成为视觉焦点；
## - 在暗层之上重绘本次可选目标的高亮边框（技能红 / 腾云绿）；
## - 屏幕中央一行呼吸的金色提示；正式开始选择目标后提示隐藏；
## - 选择完成 / 取消后恢复画面。
## 联机不新增命令或快照字段：客机按同一份公开目标在本地显示。

const UiLayers := preload("res://scripts/ui/ui_layers.gd")

const PROMPT_TEXT := "请选择一个目标"
const PROMPT_ALLY_TEXT := "请选择一个友方目标"
const PROMPT_IMMOBILIZE_TEXT := "请选择一个敌方目标"
## 轻压暗：只收拢注意力，不盖住棋子与棋盘细节。
const DIM := Color(0.012, 0.016, 0.012, 0.35)
const GOLD := Color("#e3c47c")
const GOLD_OUTLINE := Color(0.12, 0.08, 0.02, 0.96)
const GOLD_SHADOW := Color(0.02, 0.02, 0.01, 0.88)
const SKILL_BORDER := Color(1.0, 0.40, 0.26, 1.0)
const MOVE_BORDER := Color(0.68, 1.0, 0.80, 1.0)
## 画地为牢等友方目标：暖金/月白金框 + 四角短云纹/菱形端点（区别于技能红 / 腾云绿）。
const ALLY_BORDER := Color("#f2dfa0")
## 定身术敌方目标：赭金框 + 四角短枷纹（与友方暖金/技能红/腾云绿区分）。
const IMMOBILIZE_BORDER := Color("#c8a13a")
## 安检选点（空格落点）：淡金偏翠绿外框 + 四角短准星（与技能红 / 腾云绿区分）。
const WALL_BORDER := Color("#cfe0a2")
## 目标框画在格子外侧，避开棋子本体与 HP/ATK 徽记。
const FRAME_GROW := 3.0
## 提示字呼吸一个来回的时长（秒）。
const BREATH_PERIOD := 2.2

var _prompt: Label
var _active := false
var _prompt_visible := false
var _board = null
var _cells: Array = []
## 格 → 单位 id；悬停合法目标时用来把对应棋子抬到暗层之上。
var _cell_units: Dictionary = {}
## 当前指针下的格子；(-1,-1) 表示不在任何目标上。
var _hover_cell := Vector2i(-1, -1)
var _raised_view = null
var _raised_relative := true
var _raised_z := 0
var _border := SKILL_BORDER
var _kind := "skill"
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
	_prompt.z_index = 3
	add_child(_prompt)
	_layout_prompt()


func is_active() -> bool:
	return _active


func is_prompt_visible() -> bool:
	return _prompt_visible


## 进入聚焦：kind = "skill"（红框）或 "move"（绿框，筋斗云落点）。
## arrow 可传瞄准箭头节点，激活期间会被提到暗层之上。
## cell_units：格 → 单位 id，悬停合法目标时把该棋子临时抬到暗层之上。
func begin(
	prompt_text: String,
	board,
	cells: Array,
	kind := "skill",
	arrow = null,
	cell_units: Dictionary = {}
) -> void:
	if _active:
		end()
	_active = true
	_board = board
	_cells = cells.duplicate()
	_cell_units = cell_units.duplicate()
	_set_kind(kind)
	_arrow = arrow if is_instance_valid(arrow) else null
	if _arrow != null:
		_arrow.z_index = UiLayers.TARGETING_ARROW
	visible = true
	_show_prompt(prompt_text)
	queue_redraw()


## 指针移到某个格子：合法目标棋子临时抬到暗层之上（静态全亮，不呼吸），
## 并视为正式开始选择，收起中央提示；离开后棋子还原。
func set_hover_cell(cell: Vector2i) -> void:
	if not _active or cell == _hover_cell:
		return
	_hover_cell = cell
	if _cells.has(cell):
		_hide_prompt()
		_raise_unit(str(_cell_units.get(cell, "")))
	else:
		_clear_raised()
	queue_redraw()


## 玩家正式开始选择目标（按下瞄准 / 悬停合法落点）：提示词消失，暗层保留。
func begin_selection() -> void:
	if _active:
		_hide_prompt()


## 选择完成或取消：恢复画面、棋子层级与箭头层级。
func end() -> void:
	if not _active:
		return
	_active = false
	_hide_prompt()
	_clear_raised()
	_hover_cell = Vector2i(-1, -1)
	_board = null
	_cells.clear()
	_cell_units.clear()
	if is_instance_valid(_arrow):
		_arrow.z_index = UiLayers.ATTACK_ARROW
	_arrow = null
	visible = false
	queue_redraw()


## 把目标棋子抬到暗层之上；只改显示层级，不碰规则状态。
func _raise_unit(unit_id: String) -> void:
	_clear_raised()
	if unit_id == "" or not is_instance_valid(_board):
		return
	var view = _board.unit_view(unit_id)
	if not is_instance_valid(view):
		return
	_raised_view = view
	_raised_relative = bool(view.z_as_relative)
	_raised_z = int(view.z_index)
	view.z_as_relative = false
	view.z_index = UiLayers.TARGETING_HOVER_PIECE


func _clear_raised() -> void:
	if is_instance_valid(_raised_view):
		_raised_view.z_as_relative = _raised_relative
		_raised_view.z_index = _raised_z
	_raised_view = null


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
	_kind = kind
	if kind == "move":
		_border = MOVE_BORDER
	elif kind == "ally":
		_border = ALLY_BORDER
	elif kind == "immobilize":
		_border = IMMOBILIZE_BORDER
	elif kind == "wall":
		_border = WALL_BORDER
	else:
		_border = SKILL_BORDER


func highlight_kind() -> String:
	return _kind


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
		# 外扩到格子外沿：不覆盖棋子本体，也不挡生命/攻击徽记。
		rect = Rect2(top_left, bottom_right - top_left).grow(FRAME_GROW)
		if rect.size.x <= 0.0 or rect.size.y <= 0.0:
			continue
		var hovered: bool = cell == _hover_cell
		var glow_alpha := 0.34 if hovered else 0.18
		var glow_width := 6.0 if hovered else 5.0
		var line_width := 4.0 if hovered else 2.5
		draw_rect(rect.grow(4.0), Color(_border, glow_alpha), false, glow_width)
		draw_rect(rect, _border, false, line_width)
		if _kind == "ally":
			_draw_ally_marks(rect, hovered, line_width)
		elif _kind == "immobilize":
			_draw_shackle_marks(rect, hovered, line_width)
		else:
			_draw_corner_marks(rect, 5.0 if hovered else 4.0)


## 友方可选目标：暖金/月白金四角短云纹 + 菱形端点（与技能红框/腾云绿框区分）。
func _draw_ally_marks(rect: Rect2, hovered: bool, line_width: float) -> void:
	var width := line_width
	var q := minf(rect.size.x, rect.size.y) * 0.105
	var d := 4.4 if hovered else 3.5
	var corners := [
		[rect.position, Vector2(1.0, 1.0)],
		[Vector2(rect.end.x, rect.position.y), Vector2(-1.0, 1.0)],
		[Vector2(rect.position.x, rect.end.y), Vector2(1.0, -1.0)],
		[rect.end, Vector2(-1.0, -1.0)],
	]
	for item in corners:
		var p: Vector2 = item[0]
		var inward: Vector2 = item[1]
		# 短云纹：贴角小卷 + 淡墨描边。
		var center := p + Vector2(inward.x * q * 0.62, inward.y * q * 0.62)
		draw_arc(
			center, q * 0.56, PI * 0.55, PI * 0.55 + PI * 1.30, 12,
			Color(GOLD_OUTLINE.r, GOLD_OUTLINE.g, GOLD_OUTLINE.b, 0.60 * (1.0 if hovered else 0.72)),
			width + 1.4, true
		)
		draw_arc(
			center, q * 0.56, PI * 0.55, PI * 0.55 + PI * 1.30, 12,
			Color(_border, 0.95 if hovered else 0.78),
			width * 0.72, true
		)
		# 菱形端点。
		var diamond := PackedVector2Array([
			p + Vector2(0.0, -d), p + Vector2(d, 0.0),
			p + Vector2(0.0, d), p + Vector2(-d, 0.0),
		])
		draw_colored_polygon(diamond, _border)
		var outline := PackedVector2Array(diamond)
		outline.append(diamond[0])
		draw_polyline(outline, GOLD_OUTLINE, maxf(1.0, width * 0.5), true)


## 四角短准星，沿用攻击瞄准的「锁定」语言；线段落在格子外侧。
func _draw_corner_marks(rect: Rect2, width := 4.0) -> void:
	var arm := minf(rect.size.x, rect.size.y) * 0.22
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


## 定身术目标：四角短枷纹（两横一竖的小枷形），落在格子外侧，不遮棋子徽记。
func _draw_shackle_marks(rect: Rect2, hovered: bool, line_width: float) -> void:
	var arm := minf(rect.size.x, rect.size.y) * 0.20
	var width := maxf(1.5, line_width * 0.85)
	var alpha := 0.95 if hovered else 0.78
	var tint := Color(IMMOBILIZE_BORDER.r, IMMOBILIZE_BORDER.g, IMMOBILIZE_BORDER.b, alpha)
	var corners := [
		[rect.position, Vector2(1.0, 1.0)],
		[Vector2(rect.end.x, rect.position.y), Vector2(-1.0, 1.0)],
		[Vector2(rect.position.x, rect.end.y), Vector2(1.0, -1.0)],
		[rect.end, Vector2(-1.0, -1.0)],
	]
	for item in corners:
		var p: Vector2 = item[0]
		var inward: Vector2 = item[1]
		var a := p + inward * Vector2(arm, 0.0)
		var b := p + inward * Vector2(0.0, arm)
		draw_line(a, a + inward * Vector2(0.0, arm * 0.55), tint, width, true)
		draw_line(b, b + inward * Vector2(arm * 0.55, 0.0), tint, width, true)
		draw_line(
			a, b, Color(GOLD_OUTLINE.r, GOLD_OUTLINE.g, GOLD_OUTLINE.b, alpha * 0.75),
			maxf(1.0, width * 0.55), true
		)
