extends SceneTree

## Headless check: 备战席右侧 4 格上锁、锁图标、点击解锁、棋盘普通棋子上限。
## 用法：godot --headless --path . -s tests/integration/main_bench_lock_check.gd

const SCREEN := Vector2(1600, 1000)
const BattleUnitScript = preload("res://core/model/battle_unit.gd")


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
	await process_frame

	if not is_instance_valid(main._bench):
		_fail("main did not build bench")
		return
	var state = main._local_turn_flow.director.state
	var player = state.get_player("player")

	# 初始：右侧 4 格上锁，棋盘普通棋子上限 7。
	if player.bench_unlocked_count != 0:
		_fail("bench should start fully locked")
		return
	if player.board_piece_cap() != 7:
		_fail("initial board cap should be 7")
		return
	for slot in [6, 7, 2, 3]:
		if not main._bench.bench_is_locked(slot):
			_fail("bench slot %d should be locked" % slot)
			return
		if not main._bench._lock_views[slot].visible:
			_fail("bench slot %d should show a lock icon" % slot)
			return
	if main._bench._lock_views[6].cost != 2:
		_fail("slot 6 lock should show cost 2")
		return
	if main._bench._lock_views[2].cost != 4:
		_fail("slot 2 lock should show cost 4")
		return
	if main._bench._lock_views[7].cost != 8:
		_fail("slot 7 lock should show cost 8")
		return

	# 拖商店棋子时，锁格不亮金边。
	main._drag_source = "shop"
	main._drag_wiring.refresh_drag_guides()
	await process_frame
	if main._bench._tiles[6]._place_highlight.visible:
		_fail("locked bench slot must not highlight for drop")
		return
	main._drop_wiring.clear_drag_guides()
	main._drop_wiring.reset_drag_state()

	# 金币不足：不解锁。
	player.gold = 1
	main._drag_wiring.on_bench_locked_pressed(6)
	await process_frame
	if player.bench_unlocked_count != 0:
		_fail("unlock without enough gold must fail")
		return

	# 2 金解锁 6 号格，棋盘上限 +1。
	player.gold = 100
	main._drag_wiring.on_bench_locked_pressed(6)
	await process_frame
	if player.bench_unlocked_count != 1:
		_fail("clicking slot 6 should unlock it")
		return
	if player.board_piece_cap() != 8:
		_fail("unlock should raise board cap to 8")
		return
	if int(player.gold) != 98:
		_fail("unlock should spend 2 gold, gold=%d" % int(player.gold))
		return
	if main._bench.bench_is_locked(6) or main._bench._lock_views[6].visible:
		_fail("unlocked slot should hide its lock icon")
		return
	if not main._bench.bench_is_locked(2):
		_fail("slot 2 should stay locked until it is next")
		return

	# 不能跳序解锁 7 号格（当前应先解锁 2）。
	main._drag_wiring.on_bench_locked_pressed(7)
	await process_frame
	if player.bench_unlocked_count != 1:
		_fail("out-of-order unlock must be rejected")
		return

	# 再花 4 金解锁 2 号格：可用备战席变成 3 列 × 2 行。
	main._drag_wiring.on_bench_locked_pressed(2)
	await process_frame
	if player.bench_unlocked_count != 2:
		_fail("clicking slot 2 should unlock it")
		return
	if player.board_piece_cap() != 9:
		_fail("two unlocks should raise board cap to 9")
		return
	if int(player.gold) != 94:
		_fail("two unlocks should spend 6 gold, gold=%d" % int(player.gold))
		return
	for slot in [0, 1, 2, 4, 5, 6]:
		if main._bench.bench_is_locked(slot):
			_fail("slot %d should be usable for the 3x2 bench" % slot)
			return
	for slot in [3, 7]:
		if not main._bench.bench_is_locked(slot):
			_fail("slot %d should stay locked after two unlocks" % slot)
			return

	# 两次解锁后上限 9：放满 9 枚普通棋子，拖到棋盘应提示上限已满且不落子。
	for i in 9:
		var unit_id := "cap_probe_%d" % i
		var unit = BattleUnitScript.new()
		var cell := Vector2i(i, 6) if i < 8 else Vector2i(0, 7)
		unit.setup_from_data(
			unit_id, "ink_blade", main._local_turn_flow.director.pieces["ink_blade"],
			"player", cell
		)
		player.add_unit(unit)
		if not state.board.place(unit_id, cell):
			_fail("could not seed board unit %d" % i)
			return
	if player.board_piece_count() != 9:
		_fail("board should have 9 normal pieces")
		return
	if player.board_piece_count() < player.board_piece_cap():
		_fail("board should be at cap after two unlocks")
		return

	main._drag_source = "shop"
	main._drag_slot = 0
	var cell := Vector2i(7, 7)
	var target: Dictionary = main._drop_wiring.drop_target_at(main._board.cell_global_rect(cell).get_center())
	if bool(target.get("valid", true)):
		_fail("board target should be invalid at cap")
		return
	if str(target.get("hint", "")) != "棋 盘 上 限 已 满":
		_fail("board target should hint the cap, got '%s'" % str(target.get("hint", "")))
		return
	main._drop_wiring.on_drag_dropped(main._board.cell_global_rect(cell).get_center())
	await process_frame
	if state.board.unit_at(cell) != "":
		_fail("drop must not place a unit at cap")
		return
	if main._toast.text != "棋 盘 上 限 已 满":
		_fail("drop at cap should toast the cap hint, got '%s'" % main._toast.text)
		return

	print("main bench lock check: OK")
	quit(0)


func _fail(message: String) -> void:
	printerr("FAIL: " + message)
	quit(1)
