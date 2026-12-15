extends RefCounted

## 普通棋子令牌的悬停/按下交互：缩放缓动与鼠标事件转发。
## 由 piece_view.gd 持有；视图保留同名公开方法做转发，信号仍从视图发出。

const HOVER_SCALE := 1.07
const PRESS_SCALE := 0.98

var _v = null
var _hovering := false
var _pressing := false
var _tween: Tween


## view 是 piece_view.gd 实例；交互状态与 tween 由此组件持有。
func setup(view) -> void:
	_v = view


func set_active(value: bool) -> void:
	if _v.active == value:
		return
	_v.active = value
	_v.interactive = value
	_v.set_process(
		value or _v.highlighted or _v._hit_time >= 0.0 or _v._buff_time >= 0.0
	)
	_v._update_mouse_mode()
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
	_v._update_mouse_mode()
	if not value and not _v.active and (_hovering or _pressing):
		if _hovering:
			_v.hover_ended.emit()
		_hovering = false
		_pressing = false
		_tween_scale(1.0)
	_v.queue_redraw()


func set_interactive(value: bool) -> void:
	_v.interactive = value
	_v._update_mouse_mode()
	_v.queue_redraw()


## 阵亡/重置：清掉悬停与按下状态并停掉缩放动画。
func reset() -> void:
	_hovering = false
	_pressing = false
	if is_instance_valid(_tween) and _tween.is_valid():
		_tween.kill()


func on_mouse_entered() -> void:
	if not ((_v.active and _v.interactive) or _v.hoverable):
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
	if not _v.active or not _v.interactive or _v.unit_id == "":
		return
	if not (event is InputEventMouseButton) or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if event.pressed:
		_pressing = true
		_refresh_scale(0.06)
		_v.press_started.emit(_v.unit_id)
	elif _pressing:
		_pressing = false
		_refresh_scale(0.12)
		_v.unit_pressed.emit(_v.unit_id)
	else:
		return
	_v.accept_event()


func _refresh_scale(duration: float) -> void:
	var target := HOVER_SCALE if _hovering else 1.0
	if _pressing:
		target = PRESS_SCALE
	_tween_scale(target, duration)


func _tween_scale(value: float, duration := 0.12) -> void:
	if is_instance_valid(_tween) and _tween.is_valid():
		_tween.kill()
	_tween = _v.create_tween()
	_tween.tween_property(_v, "scale", Vector2.ONE * value, duration) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
