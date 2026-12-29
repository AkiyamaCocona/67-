extends Control

## 3★ 限定技「雪中迷途」持续标识（纯表现，无外部美术）：
## 被迷途方英雄令牌右上角一枚小「迷」雪印（朱砂圆印 + 金环 + 纸张字）；
## 由 confusion_presentation.sync_status 按公开 TargetConfusionRules.confusion_turns 驱动，
## 只随 hero 所在格的屏幕矩形定位（board.hero_cell / cell_global_rect，180° 自动翻格位），
## 不旋转文字/贴图、不盖 HP/ATK/星级/关键词印章与沙漏、不拦截鼠标、不改规则/状态。

const Stamps := preload("res://scripts/art/keyword_stamps.gd")

const MARK_TEXT := "迷"
const MARK_FILL := Color("#a64230")
const MARK_EDGE := Color("#3a1712")
const MARK_GOLD := Color("#ead39a")
const MARK_PAPER := Color("#f3ecd7")
## 相对英雄格矩形的右上角落点与半径（避开左上星级牌与右下 HP 徽记）。
const MARK_ANCHOR := Vector2(0.80, 0.17)
const MARK_RADIUS_RATIO := 0.135

var _board = null
## side -> 剩余完整回合数（>0 时显示）。
var _turns: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = 8


func setup(board) -> void:
	_board = board
	set_process(false)


func reset() -> void:
	_turns.clear()
	queue_redraw()


func set_turns(side: String, turns: int) -> void:
	if side == "":
		return
	var had := _turns.has(side)
	if turns > 0:
		_turns[side] = int(turns)
	else:
		if not had:
			return
		_turns.erase(side)
	queue_redraw()


func has_mark(side: String) -> bool:
	return _turns.has(side)


func turns_for(side: String) -> int:
	return int(_turns.get(side, 0))


func marked_sides() -> Array:
	return _turns.keys()


## 该方英雄「迷」印中心的全局屏幕坐标（测试/定位用）；无棋盘或未显示返回 Vector2.ZERO。
func mark_global_center(side: String) -> Vector2:
	if side == "" or not _valid_board():
		return Vector2.ZERO
	var cell: Vector2i = _board.hero_cell(side)
	if cell == Vector2i(-1, -1):
		return Vector2.ZERO
	var rect: Rect2 = _board.cell_global_rect(cell)
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return Vector2.ZERO
	return rect.position + Vector2(rect.size.x * MARK_ANCHOR.x, rect.size.y * MARK_ANCHOR.y)


## 同上但换算为本层局部坐标。
func mark_local_center(side: String) -> Vector2:
	var g := mark_global_center(side)
	if g == Vector2.ZERO:
		return Vector2.ZERO
	return get_global_transform().affine_inverse() * g


func _valid_board() -> bool:
	return _board != null and is_instance_valid(_board)


func _process(_delta: float) -> void:
	# 标记静态显示；无需每帧刷新（重排/尺寸变化由 sync_status 重新 queue_redraw）。
	set_process(false)


func _draw() -> void:
	if _turns.is_empty() or not _valid_board():
		return
	var font: Font = Stamps.seal_font()
	for side in _turns:
		var center := mark_local_center(str(side))
		if center == Vector2.ZERO:
			continue
		var cell: Vector2i = _board.hero_cell(str(side))
		var rect: Rect2 = _board.cell_global_rect(cell)
		var s := minf(rect.size.x, rect.size.y)
		if s <= 0.0:
			continue
		_draw_mark(center, s * MARK_RADIUS_RATIO, font)


func _draw_mark(center: Vector2, radius: float, font: Font) -> void:
	if radius < 4.0:
		return
	# 墨影 + 朱砂圆印 + 金环。
	draw_circle(center + Vector2(radius * 0.10, radius * 0.12), radius * 1.06,
		Color(0.05, 0.02, 0.01, 0.30))
	draw_circle(center, radius, Color(MARK_FILL, 0.94))
	draw_arc(center, radius, 0.0, TAU, 28, Color(MARK_EDGE, 0.78),
		maxf(1.0, radius * 0.14), true)
	draw_arc(center, radius * 0.78, 0.0, TAU, 24, Color(MARK_GOLD, 0.82),
		maxf(1.0, radius * 0.10), true)
	# 「迷」字正立居中（不旋转）。
	var font_size := maxi(8, int(round(radius * 1.30)))
	var text_size := font.get_string_size(MARK_TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var baseline := center + Vector2(
		-text_size.x * 0.5,
		(font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
	)
	var outline_size := maxi(1, int(round(radius * 0.12)))
	draw_string_outline(font, baseline, MARK_TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size,
		outline_size, Color(0.10, 0.06, 0.04, 0.88))
	draw_string(font, baseline, MARK_TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size,
		Color(MARK_PAPER, 0.98))
	# 雪点装饰（静态，两枚淡青小点）。
	draw_circle(center + Vector2(-radius * 0.92, -radius * 0.70), radius * 0.16,
		Color("#cfe8ef", 0.82))
	draw_circle(center + Vector2(radius * 0.86, radius * 0.78), radius * 0.12,
		Color("#cfe8ef", 0.72))
