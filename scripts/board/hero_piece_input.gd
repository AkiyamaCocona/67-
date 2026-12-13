extends RefCounted

## 英雄棋子的悬停/按下交互：缩放缓动、鼠标模式与左右键转发。
## 由 hero_piece_view.gd 持有；视图保留同名公开方法做转发，信号仍从视图发出。

const HOVER_SCALE := 1.06
const PRESS_SCALE := 0.97

var _v = null
var _hovering := false
var _pressing := false
var _hover_tween: Tween


## view 是 hero_piece_view.gd 实例；交互状态与 tween 由此组件持有。
func setup(view) -> void:
	_v = view


## 当前回合可行动高亮；仅可行动的棋子接收鼠标事件，其他棋子让点击穿透到下面的格子。
func set_active(value: bool) -> void:
	if _v.active == value:
		return
	_v.active = value
	set_interactive(_v.active or _v.hoverable)
	_v.set_process(
		_v.active or _v.highlighted or _v._hit_time >= 0.0 or _v._buff_time >= 0.0
	)
	if not _v.active and not _v.hoverable and (_hovering or _pressing):
		if _hovering:
			_v.hover_ended.emit()
		_hovering = false
		_pressing = false
		_tween_scale(1.0)
	_v.queue_redraw()


## 免费技能仍可用：只点亮绿框/呼吸光，不接收左键（左键仍只对 active 生效）。
func set_highlighted(value: bool) -> void:
	if _v.highlighted == value:
		return
	_v.highlighted = value
	_v.set_process(
		_v.active or _v.highlighted or _v._hit_time >= 0.0 or _v._buff_time >= 0.0
	)
	_v.queue_redraw()


## 宝箱强制选择期间：保留 hover 放大，但不接收点击。
func set_hoverable(value: bool) -> void:
	if _v.hoverable == value:
		return
	_v.hoverable = value
	set_interactive(_v.active or _v.hoverable)
	if not value and not _v.active and (_hovering or _pressing):
		if _hovering:
			_v.hover_ended.emit()
		_hovering = false
		_pressing = false
		_tween_scale(1.0)
	_v.queue_redraw()


func set_interactive(value: bool) -> void:
	_v.mouse_filter = Control.MOUSE_FILTER_STOP if value else Control.MOUSE_FILTER_IGNORE
	_v.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if value else Control.CURSOR_ARROW


func on_mouse_entered() -> void:
	if not _v.active and not _v.hoverable:
		return
	_hovering = true
	_v.hover_started.emit()
	_refresh_scale(0.12)


func on_mouse_exited() -> void:
	if not _hovering:
		return
	_hovering = false
	_pressing = false
	_v.hover_ended.emit()
	_refresh_scale(0.12)


func on_gui_input(event: InputEvent) -> void:
	if not _v.active:
		return
	if not (event is InputEventMouseButton) or event.button_index != MOUSE_BUTTON_LEFT:
		return

	if event.pressed:
		_pressing = true
		_refresh_scale(0.07)
		_v.hero_press_started.emit(_v.side)
	elif _pressing:
		_pressing = false
		_refresh_scale(0.12)
		_v.hero_pressed.emit(_v.side)
	else:
		return
	_v.accept_event()


## 攻击手势接管长按后，取消按下的缩放下沉。
func cancel_press() -> void:
	if not _pressing:
		return
	_pressing = false
	_refresh_scale(0.10)


## 阵亡/重置：清掉悬停与按下状态并停掉缩放动画。
func reset() -> void:
	_hovering = false
	_pressing = false
	if is_instance_valid(_hover_tween) and _hover_tween.is_valid():
		_hover_tween.kill()


func _refresh_scale(duration: float) -> void:
	var target := HOVER_SCALE if _hovering else 1.0
	if _pressing:
		target = PRESS_SCALE
	_tween_scale(target, duration)


func _tween_scale(value: float, duration := 0.12) -> void:
	if is_instance_valid(_hover_tween) and _hover_tween.is_valid():
		_hover_tween.kill()
	_hover_tween = _v.create_tween()
	_hover_tween.tween_property(_v, "scale", Vector2.ONE * value, duration) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
