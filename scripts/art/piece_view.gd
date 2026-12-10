extends Control

## 棋子矢量视图：普通棋子用「令牌」样式画在棋盘/备战席，商店货位可用「宽卡」样式。
## 只处理悬停放大与点击转发；规则、移动校验、网络和数据加载都不在这里。

## 左键按下：只用于按下反馈，不立即选中/显示移动格。
signal press_started(unit_id: String)
## 左键松开：短按选中棋子并显示移动格。
signal unit_pressed(unit_id: String)

const ART := preload("res://scripts/art/piece_art.gd")
const HP_BADGE := preload("res://scripts/art/hp_badge.gd")
const ATK_BADGE := preload("res://scripts/art/atk_badge.gd")

const HOVER_SCALE := 1.07
const PRESS_SCALE := 0.98

enum Mode { TOKEN, BANNER }

var unit_id := ""
var mode := Mode.TOKEN
var piece: Dictionary = {}
var faction_color := Color("#3f493f")
var active := false
var sick := false
var ghost := false
## 三合一级别 1–3；2★/3★ 在顶部中央显示金星。
var star := 1
## 相对当前视角是否为敌方棋子；只影响边框颜色。
var enemy := false
var interactive := true
## 仅悬停放大、不接收点击；宝箱强制选择时保留棋盘棋子的 hover。
var hoverable := false
## 是否绘制左下 ATK / 右下 HP；三合幽灵用干净令牌，不画数值。
var badges_visible := true

var _hovering := false
var _pressing := false
var _tween: Tween
## 可行动边框持续动画的累计时间（秒）；只在 active 时推进。
var _anim_time := 0.0
## 受击闪红强度（0–1）；只做表现，不参与规则。
var hit_flash := 0.0
var _hit_tween: Tween
## 普通棋子当前/最大生命；右下角与英雄共用同一套生命徽记。
var hp := 0
var max_hp := 0
## 普通棋子当前攻击力；左下角金盾箭矢徽记。atk_known=false 时不显示。
var atk := 0
var atk_known := false
var _badge_font_resource: SystemFont


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)


## 可行动时逐帧推进边框动效；不可行动则停表，避免无谓重绘。
func _process(delta: float) -> void:
	if not active:
		return
	_anim_time += delta
	queue_redraw()


func setup(p_piece: Dictionary, p_color: Color, p_unit_id := "", p_mode := Mode.TOKEN) -> void:
	piece = p_piece
	faction_color = p_color
	unit_id = p_unit_id
	mode = p_mode
	_read_badges_from_piece()
	scale = Vector2.ONE
	queue_redraw()


func set_piece(p_piece: Dictionary, p_color: Color) -> void:
	piece = p_piece
	faction_color = p_color
	_read_badges_from_piece()
	queue_redraw()


func set_active(value: bool) -> void:
	if active == value:
		return
	active = value
	interactive = value
	set_process(value)
	_update_mouse_mode()
	if not active and not hoverable and (_hovering or _pressing):
		_hovering = false
		_pressing = false
		_tween_scale(1.0)
	queue_redraw()


## 宝箱强制选择期间：保留 hover 放大，但不接收点击。
func set_hoverable(value: bool) -> void:
	if hoverable == value:
		return
	hoverable = value
	_update_mouse_mode()
	if not value and not active and (_hovering or _pressing):
		_hovering = false
		_pressing = false
		_tween_scale(1.0)
	queue_redraw()


func _update_mouse_mode() -> void:
	var enabled: bool = ((active and interactive) or hoverable) and mode == Mode.TOKEN
	mouse_filter = Control.MOUSE_FILTER_STOP if enabled else Control.MOUSE_FILTER_IGNORE
	mouse_default_cursor_shape = (
		Control.CURSOR_POINTING_HAND if enabled else Control.CURSOR_ARROW
	)


func set_sick(value: bool) -> void:
	if sick == value:
		return
	sick = value
	queue_redraw()


func set_star(value: int) -> void:
	var next := clampi(value, 1, 3)
	if star == next:
		return
	star = next
	queue_redraw()


## 设置视觉上的敌我归属；敌方棋子用红色边框区分。
func set_enemy(value: bool) -> void:
	if enemy == value:
		return
	enemy = value
	queue_redraw()


func set_ghost(value: bool) -> void:
	ghost = value
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	queue_redraw()


func set_badges_visible(value: bool) -> void:
	badges_visible = value
	queue_redraw()


func set_interactive(value: bool) -> void:
	interactive = value
	_update_mouse_mode()
	queue_redraw()


func is_actionable() -> bool:
	return active


## 受击表现：令牌周围红闪一下；只改显示，不参与规则。
func play_hit() -> void:
	if is_instance_valid(_hit_tween) and _hit_tween.is_valid():
		_hit_tween.kill()
	hit_flash = 1.0
	queue_redraw()
	_hit_tween = create_tween()
	_hit_tween.tween_method(_set_hit_flash, 1.0, 0.0, 0.32) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _set_hit_flash(value: float) -> void:
	hit_flash = value
	queue_redraw()


## 更新普通棋子生命；只改显示，不改规则。
func set_hp(value: int, max_value: int) -> void:
	var next_max := maxi(0, max_value)
	var next_hp := clampi(value, 0, next_max)
	if next_hp == hp and next_max == max_hp:
		return
	hp = next_hp
	max_hp = next_max
	queue_redraw()


## 更新普通棋子攻击力；只改显示，不改规则。
func set_atk(value: int) -> void:
	var next := maxi(0, value)
	if atk_known and next == atk:
		return
	atk = next
	atk_known = true
	queue_redraw()


## 从棋子数据里取基础生命与攻击力；没有 stats 的棋子不显示徽记。
## 备战席与拖拽影子都走这里，按棋子数据以满血显示生命。
func _read_badges_from_piece() -> void:
	var raw_stats: Variant = piece.get("stats", {})
	var stats: Dictionary = raw_stats if typeof(raw_stats) == TYPE_DICTIONARY else {}
	var base_hp := maxi(0, int(stats.get("hp", 0)))
	hp = base_hp
	max_hp = base_hp
	atk = maxi(0, int(stats.get("atk", 0)))
	atk_known = stats.has("atk")


func _badge_font() -> SystemFont:
	if _badge_font_resource == null:
		_badge_font_resource = HP_BADGE.make_font()
	return _badge_font_resource


## 朝向 direction 的令牌边缘点（视图本地坐标）；令牌接近圆角方形。
func edge_point(direction: Vector2) -> Vector2:
	var center := size * 0.5
	var dir := direction.normalized()
	if dir == Vector2.ZERO:
		return center
	var half := size * 0.44
	var tx := INF
	var ty := INF
	if absf(dir.x) > 0.0001:
		tx = half.x / absf(dir.x)
	if absf(dir.y) > 0.0001:
		ty = half.y / absf(dir.y)
	return center + dir * minf(tx, ty)


func _draw() -> void:
	if piece.is_empty() or size.x < 2.0 or size.y < 2.0:
		return
	var rect := Rect2(Vector2.ZERO, size)
	if mode == Mode.BANNER:
		ART.draw_shop_banner(self, rect, piece, faction_color, 1.0)
	else:
		ART.draw_board_token(self, rect, piece, faction_color, {
			"active": active,
			"sick": sick,
			"ghost": ghost,
			"enemy": enemy,
			"star": star,
			"anim_time": _anim_time,
		})
		if hit_flash > 0.01:
			var s := minf(size.x, size.y)
			var center := size * 0.5
			draw_circle(center, s * 0.48, Color(1.0, 0.18, 0.12, 0.17 * hit_flash))
			draw_arc(
				center,
				s * 0.46,
				0.0,
				TAU,
				40,
				Color(1.0, 0.28, 0.18, 0.78 * hit_flash),
				maxf(2.0, s * 0.035),
				true
			)
	if mode == Mode.TOKEN and badges_visible:
		HP_BADGE.draw(self, size, hp, max_hp, _badge_font())
		if atk_known:
			ATK_BADGE.draw(self, size, atk, _badge_font())


func _on_mouse_entered() -> void:
	if not ((active and interactive) or hoverable):
		return
	_hovering = true
	_refresh_scale(0.12)


func _on_mouse_exited() -> void:
	if not _hovering:
		return
	_hovering = false
	_pressing = false
	_refresh_scale(0.12)


func _gui_input(event: InputEvent) -> void:
	if not active or not interactive or unit_id == "":
		return
	if not (event is InputEventMouseButton) or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if event.pressed:
		_pressing = true
		_refresh_scale(0.06)
		press_started.emit(unit_id)
	elif _pressing:
		_pressing = false
		_refresh_scale(0.12)
		unit_pressed.emit(unit_id)
	else:
		return
	accept_event()


func _refresh_scale(duration: float) -> void:
	var target := HOVER_SCALE if _hovering else 1.0
	if _pressing:
		target = PRESS_SCALE
	_tween_scale(target, duration)


func _tween_scale(value: float, duration := 0.12) -> void:
	if is_instance_valid(_tween) and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "scale", Vector2.ONE * value, duration) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
