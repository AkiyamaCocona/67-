extends TestCase

## 商店「锁定」按钮金色小锁图标：图标在文字右侧、整体居中、金色系配色、锁梁开合、小屏适配。

const LockIcon := preload("res://scripts/art/shop_lock_icon.gd")
const ShopViewScript := preload("res://scripts/shop/shop_view.gd")
const ShopViewLayoutScript := preload("res://scripts/shop/shop_view_layout.gd")
const LobbyThemeScript := preload("res://scenes/lobby/lobby_theme.gd")


func _make_view(screen_size: Vector2, left_x: float):
	var view = ShopViewScript.new()
	view._font = LobbyThemeScript.make_font()
	view._build()
	var layout = ShopViewLayoutScript.new()
	layout.setup(view)
	layout.layout_for(screen_size, left_x)
	return view


func test_lock_button_icon_sits_right_of_text_and_inside_button_at_1600() -> void:
	var view = _make_view(Vector2(1600, 1000), 1040.0)
	var button = view._lock_button
	assert_true(button.has_method("lock_metrics"), "lock button exposes icon metrics")
	assert_eq(button.text, "锁 定", "unlocked text stays intact")
	assert_false(button.is_icon_locked(), "starts unlocked")
	var button_rect := Rect2(Vector2.ZERO, button.size)
	var metrics: Dictionary = button.lock_metrics()
	var text_rect: Rect2 = metrics["text_rect"]
	var icon_rect: Rect2 = metrics["icon_rect"]
	assert_true(bool(metrics["fits"]), "text + icon fits inside lock button")
	assert_gt(float(metrics["text_width"]), 0.0, "lock text has measurable width")
	assert_almost_eq(icon_rect.size.x, icon_rect.size.y, 0.001, "lock icon is square")
	assert_gt(
		icon_rect.position.x,
		text_rect.end.x,
		"lock icon sits to the right of the lock text"
	)
	assert_almost_eq(
		icon_rect.position.x - text_rect.end.x,
		float(metrics["gap"]),
		0.01,
		"gap matches icon helper"
	)
	assert_ge(icon_rect.position.x, 0.0, "lock icon stays inside button left")
	assert_le(icon_rect.end.x, button.size.x + 0.01, "lock icon stays inside button right")
	assert_ge(icon_rect.position.y, 0.0, "lock icon stays inside button top")
	assert_le(icon_rect.end.y, button.size.y + 0.01, "lock icon stays inside button bottom")
	assert_true(button_rect.encloses(icon_rect), "lock icon inside lock button rect")
	assert_ge(text_rect.position.x, 0.0, "lock text stays inside button left")
	assert_le(text_rect.end.x, button.size.x + 0.01, "lock text stays inside button right")
	assert_almost_eq(
		icon_rect.position.y + icon_rect.size.y * 0.5,
		button.size.y * 0.5,
		0.01,
		"lock icon is vertically centered"
	)
	# 文字 + 图标作为整体在按钮内居中（不是只把文字居中）。
	assert_almost_eq(
		float(metrics["center_offset"]),
		0.0,
		0.01,
		"text + icon group is centered inside the lock button"
	)
	var icon_view_rect := Rect2(button.position + icon_rect.position, icon_rect.size)
	var refresh_rect := Rect2(view._refresh_button.position, view._refresh_button.size)
	var lock_rect := Rect2(button.position, button.size)
	assert_false(icon_view_rect.intersects(refresh_rect), "lock icon never covers refresh button")
	assert_false(lock_rect.intersects(refresh_rect), "lock button stays clear of refresh button")
	view.free()


func test_colors_are_gold_family_and_locked_closes_shackle() -> void:
	var states := [
		[false, false, false],
		[false, false, true],
		[true, false, false],
		[true, false, true],
	]
	for state in states:
		var locked: bool = state[0]
		var disabled: bool = state[1]
		var hovered: bool = state[2]
		var color: Color = LockIcon.icon_color(locked, disabled, hovered)
		assert_gt(color.r, color.g, "gold icon keeps warm red channel above green")
		assert_gt(color.g, color.b, "gold icon keeps green channel above blue")
		assert_gt(color.r - color.b, 0.18, "gold icon stays saturated warm gold")
		assert_eq(color.a, 1.0, "enabled gold icon is opaque")
	var disabled_color: Color = LockIcon.icon_color(false, true, false)
	assert_lt(disabled_color.a, 0.6, "disabled icon stays visible but muted")
	assert_gt(disabled_color.a, 0.2, "disabled icon is not invisible")
	assert_ne(
		LockIcon.icon_color(true, false, false),
		LockIcon.icon_color(false, false, false),
		"locked icon color shifts within gold family"
	)
	assert_true(LockIcon.shackle_open(false), "unlocked state draws an open shackle")
	assert_false(LockIcon.shackle_open(true), "locked state draws a closed shackle")
	assert_eq(LockIcon.text_color(true, false, false), LobbyThemeScript.SEAL_RED, "locked text red")
	assert_eq(LockIcon.text_color(false, false, false), LobbyThemeScript.INK, "unlocked text ink")
	assert_eq(
		LockIcon.text_color(false, false, true),
		LobbyThemeScript.GOLD.darkened(0.15),
		"unlocked hover text gold"
	)
	assert_lt(LockIcon.text_color(false, true, false).a, 0.4, "disabled text stays muted")


func test_locked_state_text_updates_and_stays_centered() -> void:
	var view = _make_view(Vector2(1600, 1000), 1040.0)
	var button = view._lock_button
	var unlocked_metrics: Dictionary = button.lock_metrics()
	view.set_locked(true)
	assert_eq(button.text, "已 锁 定", "locked text updates")
	assert_true(button.is_icon_locked(), "icon follows locked state")
	var locked_metrics: Dictionary = button.lock_metrics()
	assert_true(bool(locked_metrics["fits"]), "locked text + icon still fits")
	var text_rect: Rect2 = locked_metrics["text_rect"]
	var icon_rect: Rect2 = locked_metrics["icon_rect"]
	assert_gt(icon_rect.position.x, text_rect.end.x, "icon stays right of locked text")
	assert_ge(icon_rect.position.x, 0.0, "locked icon inside button left")
	assert_le(icon_rect.end.x, button.size.x + 0.01, "locked icon inside button right")
	assert_almost_eq(
		float(locked_metrics["center_offset"]),
		0.0,
		0.01,
		"locked text + icon group stays centered"
	)
	assert_gt(
		float(locked_metrics["total_width"]),
		float(unlocked_metrics["total_width"]),
		"locked text is wider and re-centers the group"
	)
	view.set_locked(false)
	assert_eq(button.text, "锁 定", "unlock restores text")
	assert_false(button.is_icon_locked(), "icon unlocks again")
	view.free()


func test_1366x768_lock_button_text_and_icon_fit() -> void:
	var view = _make_view(Vector2(1366, 768), 809.13)
	var button = view._lock_button
	var refresh_rect := Rect2(view._refresh_button.position, view._refresh_button.size)
	assert_almost_eq(float(view._ui), 0.768, 0.001, "small-screen ui")
	var states := ["锁 定", "已 锁 定", "不 可 锁 定"]
	for text_value in states:
		if text_value == "已 锁 定":
			view.set_locked(true)
		elif text_value == "不 可 锁 定":
			view.set_locked(false)
			view.set_lock_enabled(false)
		else:
			view.set_lock_enabled(true)
			view.set_locked(false)
		assert_eq(button.text, text_value, "state text applies before fit check")
		var metrics: Dictionary = button.lock_metrics()
		var group_rect: Rect2 = metrics["group_rect"]
		var text_rect: Rect2 = metrics["text_rect"]
		var icon_rect: Rect2 = metrics["icon_rect"]
		assert_true(bool(metrics["fits"]), "%s fits at 1366x768" % text_value)
		assert_ge(group_rect.position.x, 0.0, "%s group stays inside left" % text_value)
		assert_le(group_rect.end.x, button.size.x + 0.01, "%s group stays inside right" % text_value)
		assert_ge(float(metrics["icon_side"]), 10.0 - 0.01, "small-screen icon keeps minimum size")
		assert_gt(icon_rect.position.x, text_rect.end.x, "%s icon right of text" % text_value)
		assert_ge(icon_rect.position.x, 0.0, "%s icon inside button left" % text_value)
		assert_le(icon_rect.end.x, button.size.x + 0.01, "%s icon inside button right" % text_value)
		assert_almost_eq(
			float(metrics["center_offset"]),
			0.0,
			0.01,
			"%s text + icon group centered at 1366x768" % text_value
		)
		var icon_view_rect := Rect2(button.position + icon_rect.position, icon_rect.size)
		assert_false(
			icon_view_rect.intersects(refresh_rect),
			"%s icon never overlaps refresh button at 1366x768" % text_value
		)
	view.free()


func test_group_metrics_keeps_icon_square_and_group_centered() -> void:
	var button_rect := Rect2(120.0, 8.0, 160.0, 30.0)
	var metrics: Dictionary = LockIcon.group_metrics(button_rect, 42.0)
	assert_true(bool(metrics["fits"]), "generic metrics fit")
	var group_rect: Rect2 = metrics["group_rect"]
	var icon_rect: Rect2 = metrics["icon_rect"]
	var text_rect: Rect2 = metrics["text_rect"]
	assert_almost_eq(
		group_rect.get_center().x,
		button_rect.get_center().x,
		0.01,
		"group horizontally centered in arbitrary rect"
	)
	assert_almost_eq(group_rect.position.x, text_rect.position.x, 0.01, "group starts at text")
	assert_almost_eq(
		group_rect.end.x,
		icon_rect.end.x,
		0.01,
		"group ends at icon right edge"
	)
	assert_gt(text_rect.size.x, 0.0, "text width preserved")
	assert_gt(icon_rect.position.x, text_rect.end.x, "icon right of text")
	assert_almost_eq(icon_rect.size.x, icon_rect.size.y, 0.001, "icon square")
	assert_gt(icon_rect.size.x, 0.0, "icon has positive size")
