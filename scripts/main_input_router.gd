extends RefCounted

## 原始输入路由：宝箱常驻挡板的左右键拦截、技能栏外点规则、快捷键。
## 由 main.gd 的 _input / _unhandled_input 转发；只读状态、调其它模块。

var _m = null
## 左键按住旗标（main._input 先于 GUI 消费看到所有左键事件；失焦清零防卡死）。
var _left_button_down := false


## main 是 main.gd 实例。
func setup(main) -> void:
	_m = main


## 旗标优先（覆盖测试注入与 GUI 消费前）；兼查引擎按键态兜底窗口外松开漏收 release。
func is_left_button_down() -> bool:
	return _left_button_down or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)


## 失焦时清零，避免漏收 release 导致介绍框长期禁弹；同时收起三处介绍栏。
func on_focus_out() -> void:
	_left_button_down = false
	_m._hide_all_hover_hints()


## 拖拽/铲子松手时由落点控制器补清零：子层 _input 会 set_input_as_handled() 吞掉 release，
## main._input 收不到该事件；只清旗标、不主动重弹介绍栏（须重新悬停才弹）。
func on_drag_released() -> void:
	_left_button_down = false


## 宝箱关闭候选后：放行 hover，但拦截所有左右键点击（「打开」按钮除外）。
## 没有宝箱挡板时，鼠标交给技能栏规则：
## 左键外部 = 关闭技能栏但原操作继续；右键外部 = 关闭并吃掉右键。
func on_input(event: InputEvent) -> void:
	# 唯一弹框条件 = 纯鼠标悬停观察：左键一按下立即禁弹并收起三处介绍栏。
	# 早于设置/宝箱挡板的早退，保证按住旗标在所有界面下都随 pressed 正确翻转。
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_LEFT:
			_left_button_down = button.pressed
			if button.pressed:
				_m._hide_all_hover_hints()
	elif event is InputEventMouseMotion:
		# 窗口外松开且未失焦时，回到窗口后的首次无左键位移兜底清零残留旗标。
		var motion := event as InputEventMouseMotion
		if _left_button_down and (motion.button_mask & MOUSE_BUTTON_MASK_LEFT) == 0:
			_left_button_down = false
	if _m._settings.is_open():
		return
	if is_instance_valid(_m._chest_reward) and _m._chest_reward.is_showing() \
		and _m._chest_reward.mode() == "reopen":
		if not (event is InputEventMouseButton):
			return
		var button := event as InputEventMouseButton
		if not button.pressed:
			return
		if button.button_index != MOUSE_BUTTON_LEFT \
			and button.button_index != MOUSE_BUTTON_RIGHT:
			return
		if _m._chest_reward.reopen_button_global_rect().has_point(button.position):
			return
		# 左键设置齿轮：允许直接打开设置面板（与 ESC 相同），其他位置仍拦截。
		if button.button_index == MOUSE_BUTTON_LEFT \
			and is_instance_valid(_m._gear_button) \
			and _m._gear_button.is_visible_in_tree() \
			and _m._gear_button.get_global_rect().has_point(button.position):
			return
		_m._show_chest_required_hint()
		_m.get_viewport().set_input_as_handled()
		return
	if _m._skill_targeting_active() or _m._cloud_targeting_active():
		return
	_m._handle_skill_input(event)


func on_unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			# 技能瞄准优先：ESC 先取消选目标；筋斗云选格同理。
			if _m._cloud_targeting_active():
				_m._cancel_cloud_targeting()
				_m.get_viewport().set_input_as_handled()
				return
			if _m._skill_targeting_active():
				_m._cancel_skill_targeting()
				_m.get_viewport().set_input_as_handled()
				return
			# 方案 C：技能栏开着时，ESC 只关技能栏；再按一次才开设置。
			if _m._dismiss_skill_menu():
				_m.get_viewport().set_input_as_handled()
				return
			if is_instance_valid(_m._warehouse) and _m._warehouse.is_open():
				_m._sandbox_wiring.close()
				_m.get_viewport().set_input_as_handled()
				return
			_m._toggle_settings()
			_m.get_viewport().set_input_as_handled()
			return
		if _m._settings.is_open():
			return
		if event.keycode == KEY_F10:
			_m._dismiss_skill_menu(false)
			_m._return_to_lobby()
			_m.get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_F11:
			_m._dismiss_skill_menu()
			var mode := DisplayServer.window_get_mode()
			if mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			else:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
			_m.get_viewport().set_input_as_handled()
		elif event.keycode == KEY_B:
			_m._dismiss_skill_menu()
			_m._set_board_style(_m._style_index + 1)
			_m.get_viewport().set_input_as_handled()
		elif event.keycode == KEY_G and _m._sandbox_mode:
			_m._dismiss_skill_menu()
			_m._sandbox_wiring.toggle()
			_m.get_viewport().set_input_as_handled()
