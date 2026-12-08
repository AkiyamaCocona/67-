extends SceneTree

## Headless check: 商店右下 / 备战席右上的金币牌已接入 main.tscn，
## 显示本地玩家当前金币与本回合上限，并且不压到商店或备战席。
## 用法：godot --headless --path . -s tests/integration/main_gold_check.gd

const SCREEN := Vector2(1600, 1000)


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	var host := Control.new()
	host.size = SCREEN
	root.add_child(host)

	var main = load("res://scripts/main.gd").new()
	main.size = SCREEN
	host.add_child(main)
	await process_frame
	await process_frame

	if not is_instance_valid(main._gold_purse):
		_fail("main did not build the gold purse view")
		return
	var purse = main._gold_purse
	if not purse.visible:
		_fail("gold purse should be visible between shop and bench")
		return

	if purse.z_index <= main._bench.z_index:
		_fail("gold purse should render above the bench")
		return
	if purse.z_index <= main._shop.z_index:
		_fail("gold purse should draw above the shop's drop shadow")
		return

	if not _check_between_shop_and_bench(purse, main):
		return
	if not _check_values(purse, main):
		return

	for style_index in [1, 0, 5]:
		main._set_board_style(style_index, false)
		await process_frame
		if not _check_between_shop_and_bench(purse, main):
			_fail("gold purse falls outside the shop/bench gap for style %d" % style_index)
			return

	print("main gold check: OK")
	quit(0)


func _check_values(purse, main) -> bool:
	if purse._value.text != "100" or purse._cap_label.text != "/ 100":
		_fail("expected 100 / 100 from test_economy, got %s %s" % [
			purse._value.text, purse._cap_label.text,
		])
		return false

	# 视图只读：状态改了以后由 main 同步，而不是视图自己算规则。
	main._local_turn_flow.director.state.get_player("player").gold = 37
	main._sync_gold()
	if purse._value.text != "37":
		_fail("gold purse did not follow state gold: %s" % purse._value.text)
		return false

	main._local_turn_flow.director.state.get_player("player").gold = 100
	main._sync_gold()
	return true


func _check_between_shop_and_bench(purse, main) -> bool:
	var rect := Rect2(purse.position, purse.size)
	var shop_rect: Rect2 = main._shop.panel_rect()
	var bench_rect := Rect2(main._bench.position, main._bench.size * main._bench.scale)
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		_fail("gold purse has no size")
		return false
	if rect.intersects(shop_rect):
		_fail("gold purse overlaps the shop: %s" % str(rect))
		return false
	if rect.intersects(bench_rect):
		_fail("gold purse overlaps the bench: %s" % str(rect))
		return false
	if rect.position.x <= main._board.position.x + main._board.size.x:
		_fail("gold purse overlaps the board: %s" % str(rect))
		return false
	if rect.end.x > main.size.x or rect.end.y > main.size.y:
		_fail("gold purse overflows the screen: %s" % str(rect))
		return false
	return true


func _fail(message: String) -> void:
	printerr("main gold check FAIL: " + message)
	quit(1)
