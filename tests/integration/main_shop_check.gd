extends SceneTree

## Headless check: main.tscn 右侧商店 UI 框架已接入。
## 用法：godot --headless --path . -s tests/integration/main_shop_check.gd

func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	var host := Control.new()
	host.size = Vector2(1600, 1000)
	root.add_child(host)

	var main = load("res://scripts/main.gd").new()
	main.size = Vector2(1600, 1000)
	host.add_child(main)
	await process_frame
	await process_frame

	if not is_instance_valid(main._shop):
		_fail("main did not build the shop view")
		return

	var shop = main._shop
	var panel: Panel = shop._panel
	if not is_instance_valid(panel):
		_fail("shop panel is missing")
		return

	var hud = main._local_turn_flow.hud
	var end_turn_bottom: float = hud._button.position.y + hud._button.size.y
	if panel.position.y < end_turn_bottom:
		_fail("shop overlaps the end-turn button: shop_y=%.1f button_bottom=%.1f" % [
			panel.position.y, end_turn_bottom,
		])
		return

	if not (panel.position.x > 1000.0 and panel.position.x + panel.size.x < 1600.0):
		_fail("shop is not between the board and the calligraphy: rect=%s" % str(Rect2(panel.position, panel.size)))
		return

	var board_right: float = main._board.position.x + main._board.size.x
	if panel.position.x <= board_right:
		_fail("shop overlaps the board")
		return

	if main._left_group.position.x <= panel.position.x + panel.size.x:
		_fail("calligraphy should be to the right of the shop")
		return

	if main._left_group.position.x + 80.0 >= 1600.0:
		_fail("calligraphy is pushed off the right edge")
		return

	if shop._slots.size() != 5:
		_fail("expected 5 shop slots, got %d" % shop._slots.size())
		return

	if shop._level != 1:
		_fail("expected shop level 1, got %d" % shop._level)
		return

	if shop._refresh_cost_value != 2:
		_fail("expected refresh cost 2 from standard_pool, got %d" % shop._refresh_cost_value)
		return

	if shop._upgrade_cost_value != 4:
		_fail("expected upgrade cost 4 from test_economy level 1, got %d" % shop._upgrade_cost_value)
		return

	shop._on_lock_pressed()
	if not shop._locked or shop._lock_button.text != "已 锁 定":
		_fail("lock button did not toggle to locked state")
		return

	shop._on_lock_pressed()
	if shop._locked or shop._lock_button.text != "锁 定":
		_fail("lock button did not toggle back")
		return

	shop.set_level(5)
	if shop._level != 5:
		_fail("set_level(5) was not applied")
		return

	shop.set_level(99)
	if shop._level != 5:
		_fail("shop level should clamp to 5 stars, got %d" % shop._level)
		return

	print("main shop check: OK")
	quit(0)


func _fail(message: String) -> void:
	printerr("main shop check FAIL: " + message)
	quit(1)
