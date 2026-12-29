extends TestCase

## 沙盒调整面板视图与布局（纯静态 / 纯视图）：
## 布局（单独右侧 / 贴右翻左 / 与技能栏同列上下堆叠 / 小屏夹紧）、
## 数值显示（满血 / 受损）、步进 / 重置 / 内联输入信号、输入过滤与同步不冲掉编辑中控件、错误文案。

const SandboxStatMenu := preload("res://scripts/sandbox/sandbox_stat_menu.gd")
const Layout := preload("res://scripts/sandbox/sandbox_stat_menu_layout.gd")
const AdjustWiring := preload("res://scripts/main_sandbox_adjust.gd")
const UiLayers := preload("res://scripts/ui/ui_layers.gd")
const StatRules := preload("res://core/rules/sandbox_stat_rules.gd")


func _font() -> SystemFont:
	return SystemFont.new()


func _open_menu(menu, anchor := Rect2(700.0, 420.0, 80.0, 80.0)) -> void:
	menu.setup(_font())
	menu.show_for(anchor, Rect2(), false, "墨刀客", 12, 17, 17, Vector2(1600, 1000), 1.0)


func test_layout_standalone_right_and_flip_left() -> void:
	var anchor := Rect2(700.0, 420.0, 80.0, 80.0)
	var right: Dictionary = Layout.metrics(anchor, Vector2(1600, 1000), 1.0)
	var panel: Rect2 = right["panel"]
	assert_eq(str(right["side"]), "right", "default opens right of anchor")
	assert_true(panel.position.x >= anchor.end.x, "panel clear of anchor")
	assert_false(panel.intersects(anchor), "no overlap with anchor")

	var edge_anchor := Rect2(1480.0, 420.0, 80.0, 80.0)
	var left: Dictionary = Layout.metrics(edge_anchor, Vector2(1600, 1000), 1.0)
	var left_panel: Rect2 = left["panel"]
	assert_eq(str(left["side"]), "left", "flips left near right edge")
	assert_true(left_panel.end.x <= edge_anchor.position.x, "panel left of anchor")
	assert_true(left_panel.position.x >= 0.0 and left_panel.end.y <= 1000.0, "inside screen")


func test_layout_stacks_above_and_below_column() -> void:
	var anchor := Rect2(700.0, 420.0, 80.0, 80.0)
	var column := Rect2(800.0, 400.0, 210.0, 180.0)
	var above: Dictionary = Layout.metrics(
		anchor, Vector2(1600, 1000), 1.0, column, true
	)
	var above_panel: Rect2 = above["panel"]
	assert_eq(str(above["side"]), "above", "prefers above when it fits")
	assert_almost_eq(above_panel.position.x, column.position.x, 0.01, "same left edge")
	assert_true(above_panel.end.y <= column.position.y, "above column")
	assert_false(above_panel.intersects(column), "no overlap with column")

	var top_column := Rect2(800.0, 30.0, 210.0, 220.0)
	var below: Dictionary = Layout.metrics(
		anchor, Vector2(1600, 1000), 1.0, top_column, true
	)
	var below_panel: Rect2 = below["panel"]
	assert_eq(str(below["side"]), "below", "falls below when top is full")
	assert_almost_eq(below_panel.position.x, top_column.position.x, 0.01, "same left edge")
	assert_true(below_panel.position.y >= top_column.end.y, "below column")
	assert_false(below_panel.intersects(top_column), "no overlap with column")


func test_layout_tiny_screen_clamps_inside() -> void:
	var anchor := Rect2(10.0, 90.0, 60.0, 60.0)
	var column := Rect2(78.0, 70.0, 190.0, 220.0)
	var metrics: Dictionary = Layout.metrics(
		anchor, Vector2(360.0, 360.0), 1.0, column, true
	)
	var panel: Rect2 = metrics["panel"]
	assert_true(panel.position.x >= 0.0 and panel.position.y >= 0.0, "clamped top-left")
	assert_true(panel.end.x <= 360.0 and panel.end.y <= 360.0, "clamped bottom-right")


func test_show_values_and_layer() -> void:
	var menu = SandboxStatMenu.new()
	_open_menu(menu)
	assert_true(menu.is_showing(), "menu showing")
	assert_true(menu.visible, "root visible")
	assert_eq(menu.z_index, UiLayers.SKILL_MENU, "uses skill menu layer")
	assert_true(menu.title_text().find("沙 盒 调 整") >= 0, "title prefix")
	assert_true(menu.title_text().find("墨刀客") >= 0, "title shows piece name")
	assert_eq(menu.value_text(StatRules.STAT_ATK), "12", "atk value")
	assert_eq(menu.value_text(StatRules.STAT_HP), "17", "full hp shows current only")
	assert_eq(menu.value_button(StatRules.STAT_ATK).text, "12", "atk button text")
	assert_eq(menu.value_button(StatRules.STAT_HP).text, "17", "hp button text")
	assert_true(menu.contains_global_point(menu.panel_global_rect().get_center()),
		"contains panel centre")
	assert_false(menu.contains_global_point(Vector2(4.0, 4.0)), "outside point")

	menu.sync_values(13, 10, 20)
	assert_eq(menu.value_text(StatRules.STAT_ATK), "13", "atk synced")
	assert_eq(menu.value_text(StatRules.STAT_HP), "10/20", "damaged hp shows hp/max")

	menu.hide_menu(false)
	assert_false(menu.is_showing(), "hidden after close")
	assert_false(menu.visible, "root hidden")
	menu.free()


func test_step_and_reset_signals() -> void:
	var menu = SandboxStatMenu.new()
	_open_menu(menu)
	var steps: Array = []
	var resets := [0]
	menu.adjust_requested.connect(func(stat: String, delta: int) -> void:
		steps.append([stat, delta]))
	menu.reset_requested.connect(func() -> void: resets[0] += 1)

	menu.step_button(StatRules.STAT_ATK, 1).pressed.emit()
	menu.step_button(StatRules.STAT_ATK, 5).pressed.emit()
	menu.step_button(StatRules.STAT_HP, -1).pressed.emit()
	menu.step_button(StatRules.STAT_HP, -5).pressed.emit()
	assert_eq(steps, [["atk", 1], ["atk", 5], ["hp", -1], ["hp", -5]], "step deltas")
	menu.press_step(StatRules.STAT_ATK, -5)
	assert_eq(steps.back(), ["atk", -5], "press_step helper")

	menu.reset_button().pressed.emit()
	assert_eq(resets[0], 1, "reset emitted on button press")
	menu.press_reset()
	assert_eq(resets[0], 2, "press_reset helper")

	menu.hide_menu(false)
	menu.free()


func test_inline_edit_commit_digits_and_prefill() -> void:
	var menu = SandboxStatMenu.new()
	_open_menu(menu)
	var chosen: Array = []
	menu.value_chosen.connect(func(stat: String, target: int) -> void:
		chosen.append([stat, target]))

	# 点击当前值进入编辑：攻击填当前 atk，生命填当前 max_hp。
	menu.value_button(StatRules.STAT_ATK).pressed.emit()
	assert_true(menu.is_editing(), "clicking value starts editing")
	assert_eq(menu.editing_stat(), StatRules.STAT_ATK, "editing atk")
	assert_true(menu.line_edit().visible, "line edit visible")
	assert_false(menu.value_button(StatRules.STAT_ATK).visible, "value button hidden while editing")
	assert_eq(menu.line_edit().text, "12", "atk prefill")

	# 合法数字：回车提交 target。
	menu.line_edit().text = "77"
	menu.line_edit().text_submitted.emit("77")
	assert_false(menu.is_editing(), "editing ends on submit")
	assert_eq(chosen, [["atk", 77]], "target emitted")
	assert_true(menu.value_button(StatRules.STAT_ATK).visible, "value button back")

	# 生命输入目标是 max_hp（受损也填 max）。
	menu.sync_values(13, 10, 20)
	menu.begin_edit(StatRules.STAT_HP)
	assert_eq(menu.line_edit().text, "20", "hp edit targets max_hp")
	# 只收数字、最多 4 位。
	menu.line_edit()._on_text_changed("12a3x45")
	assert_eq(menu.line_edit().text, "1234", "digits only, max 4")
	assert_eq(menu.line_edit().sanitize_digits("12a3x45"), "1234", "sanitize helper")
	menu.line_edit().text_submitted.emit("1234")
	assert_eq(chosen.back(), ["hp", 1234], "sanitized digits submitted")
	menu.hide_menu(false)
	menu.free()


func test_inline_edit_invalid_empty_cancel_and_clamp() -> void:
	var menu = SandboxStatMenu.new()
	_open_menu(menu)
	menu.sync_values(13, 10, 20)
	var chosen: Array = []
	menu.value_chosen.connect(func(stat: String, target: int) -> void:
		chosen.append([stat, target]))

	# 非法 / 空输入恢复原值，不发信号。
	menu.begin_edit(StatRules.STAT_ATK)
	menu.line_edit().text = "abc"
	menu.line_edit().text_submitted.emit("abc")
	assert_eq(chosen.size(), 0, "invalid input emits nothing")
	assert_false(menu.is_editing(), "editing ends on invalid")
	assert_eq(menu.value_text(StatRules.STAT_ATK), "13", "value restored")

	menu.begin_edit(StatRules.STAT_ATK)
	menu.line_edit().text = ""
	menu.line_edit().text_submitted.emit("")
	assert_eq(chosen.size(), 0, "empty input emits nothing")
	assert_eq(menu.value_text(StatRules.STAT_ATK), "13", "empty restores original")

	# ESC 取消：重新填原值，不发信号。
	menu.begin_edit(StatRules.STAT_ATK)
	menu.line_edit().text = "99"
	menu.cancel_edit()
	assert_false(menu.is_editing(), "cancel exits editing")
	assert_eq(chosen.size(), 0, "cancel emits nothing")
	assert_eq(menu.value_text(StatRules.STAT_ATK), "13", "cancel restores value")

	# 越界输入交核心 clamp：面板只发原始 target（4 位以内，核心再 clamp）。
	menu.begin_edit(StatRules.STAT_HP)
	menu.line_edit().text = "0"
	menu.line_edit().text_submitted.emit("0")
	assert_eq(chosen.back(), ["hp", 0], "zero target passes to core clamp")

	menu.hide_menu(false)
	menu.free()


func test_inline_edit_esc_cancel_and_focus_commit() -> void:
	var menu = SandboxStatMenu.new()
	_open_menu(menu)
	var chosen: Array = []
	menu.value_chosen.connect(func(stat: String, target: int) -> void:
		chosen.append([stat, target]))

	# ESC：取消并恢复原值，不发信号。
	menu.begin_edit(StatRules.STAT_ATK)
	menu.line_edit().text = "77"
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	menu.line_edit()._on_gui_input(esc)
	assert_false(menu.is_editing(), "ESC cancels inline edit")
	assert_eq(chosen.size(), 0, "ESC does not submit")
	assert_eq(menu.value_text(StatRules.STAT_ATK), "12", "ESC restores original value")

	# 失焦：提交当前数字。
	menu.begin_edit(StatRules.STAT_ATK)
	menu.line_edit().text = "33"
	menu.line_edit().focus_exited.emit()
	assert_false(menu.is_editing(), "focus loss ends editing")
	assert_eq(chosen, [["atk", 33]], "focus loss submits target")

	menu.hide_menu(false)
	menu.free()


func test_sync_does_not_clobber_editing_and_hide_cancels_silently() -> void:
	var menu = SandboxStatMenu.new()
	_open_menu(menu)
	var chosen: Array = []
	menu.value_chosen.connect(func(stat: String, target: int) -> void:
		chosen.append([stat, target]))

	menu.begin_edit(StatRules.STAT_ATK)
	menu.line_edit().text = "55"
	menu.sync_values(14, 10, 20)
	assert_true(menu.is_editing(), "still editing after sync")
	assert_eq(menu.editing_stat(), StatRules.STAT_ATK, "editing stat kept")
	assert_eq(menu.line_edit().text, "55", "edit text not clobbered by sync")
	menu.cancel_edit()
	assert_eq(menu.value_text(StatRules.STAT_ATK), "14", "cancel shows synced value")

	menu.begin_edit(StatRules.STAT_HP)
	menu.line_edit().text = "88"
	menu.hide_menu(false)
	assert_false(menu.is_editing(), "hide clears editing")
	assert_eq(chosen.size(), 0, "hide does not submit")
	menu.free()


func test_error_text_mapping() -> void:
	var wiring = AdjustWiring.new()
	assert_eq(wiring.error_text(StatRules.ERR_NOT_SANDBOX), "只 在 沙 盒 模 式 可 用")
	assert_eq(wiring.error_text(StatRules.ERR_PHASE), "现 在 不 是 行 动 窗 口")
	assert_eq(wiring.error_text(StatRules.ERR_PENDING_MERGE), "请 先 放 置 合 成 棋 子")
	assert_eq(wiring.error_text(StatRules.ERR_PENDING_CHEST), "请 先 选 择 宝 箱 奖 励")
	assert_eq(wiring.error_text(StatRules.ERR_INVALID_TARGET), "只 能 调 整 棋 盘 上 的 棋 子")
	assert_eq(wiring.error_text(StatRules.ERR_STAT_LOCKED), "变 身 / 法 相 中 不 可 调 整")
	assert_eq(wiring.error_text(StatRules.ERR_INVALID_STAT), "无 法 调 整 该 属 性")
	assert_eq(wiring.error_text("ERR_WHATEVER"), "此 时 不 能 调 整")
