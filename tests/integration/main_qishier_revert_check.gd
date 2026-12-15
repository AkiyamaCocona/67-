extends SceneTree

## Headless check: 七十二变到期时，无论变回后存活还是死亡，
## 都先保留变身形态并播放「变回原猴哥 → 显示变回后 HP（含负数）→ 死亡动画」。
## 存活：动画结束后停在原猴哥形态。
## 死亡：先显示原猴哥与负 HP，再播阵亡动画，最后才移除视图。
## 用法：godot --headless --path . -s tests/integration/main_qishier_revert_check.gd

const BattleUnitScript = preload("res://core/model/battle_unit.gd")

const MONKEY_ID := "player_monkey_king_revert_check"
const ENEMY_ID := "enemy_blade_revert_check"
const MONKEY_CELL := Vector2i(3, 5)
const ENEMY_CELL := Vector2i(3, 4)
const QISHIER_ID := "monkey_enhance_qishier"


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	if not await _scenario(true, 5, -2):
		return
	if not await _scenario(false, 2, 1):
		return
	print("main qishier revert check: OK")
	quit(0)


func _scenario(died: bool, damage: int, expected_hp: int) -> bool:
	var host := Control.new()
	host.size = Vector2(1600, 1000)
	root.add_child(host)

	var main = load("res://scripts/main.gd").new()
	main.size = Vector2(1600, 1000)
	host.add_child(main)
	await process_frame
	await process_frame

	var flow = main._local_turn_flow
	var board = main._board
	var state = flow.director.state
	var config = main.get_node_or_null("/root/ConfigDB")
	var player = state.get_player("player")
	if state == null or config == null or player == null:
		_fail("missing match state / config / player")
		return false

	var monkey = BattleUnitScript.new()
	monkey.setup_from_data(
		MONKEY_ID, "monkey_king", config.get_piece("monkey_king"),
		"player", MONKEY_CELL, 1
	)
	monkey.entry_seq = state.next_entry_seq()
	monkey.entered_board_this_turn = false
	monkey.summoned_this_turn = false
	monkey.set_enhancements([QISHIER_ID])
	state.board.place(MONKEY_ID, MONKEY_CELL)
	player.add_unit(monkey)

	var enemy = BattleUnitScript.new()
	enemy.setup_from_data(
		ENEMY_ID, "ink_blade", config.get_piece("ink_blade"),
		"enemy", ENEMY_CELL, 1
	)
	enemy.entry_seq = state.next_entry_seq()
	enemy.hp = 8
	state.board.place(ENEMY_ID, ENEMY_CELL)
	state.get_player("enemy").add_unit(enemy)
	player.gold = 10
	main._sync_all()
	await process_frame

	var cast: Dictionary = flow.director.use_enhancement(
		MONKEY_ID, QISHIER_ID, ENEMY_ID
	)
	if not bool(cast.get("ok", false)) or not monkey.is_transformed():
		_fail("monkey should transform first")
		return false
	monkey.take_damage(damage)
	main._sync_all()
	await process_frame
	var view = board._unit_views.get(MONKEY_ID)
	if view == null or str(view.piece.get("id", "")) != "ink_blade":
		_fail("view should start as transformed ink_blade")
		return false

	# 6 次 end_turn：最后是敌方回合结束，变身 3 个完整回合到期。
	for i in 6:
		var turn_result: Dictionary = flow.director.end_turn()
		if not bool(turn_result.get("ok", false)):
			_fail("end_turn %d failed" % (i + 1))
			return false

	if state.find_unit(MONKEY_ID) != (null if died else monkey):
		_fail("authoritative state mismatch after revert (died=%s)" % str(died))
		return false
	if not board.has_transform_revert(MONKEY_ID):
		_fail("transform revert animation should be pending immediately after end_turn")
		return false
	if not main._combat_visuals.is_busy() or not board.is_locked():
		_fail("transform revert animation should lock input while playing")
		return false
	view = board._unit_views.get(MONKEY_ID)
	if view == null or str(view.piece.get("id", "")) != "ink_blade":
		_fail("transformed view must stay until the revert flip swaps it")
		return false

	# 翻转中点后：令牌已换成原猴哥，并显示变回后的原始 HP（可为负）。
	await create_timer(0.28).timeout
	view = board._unit_views.get(MONKEY_ID)
	if view == null or str(view.piece.get("id", "")) != "monkey_king":
		_fail("view should flip back to monkey_king after morph midpoint")
		return false
	if bool(view.transform):
		_fail("revert animation should clear transform seal")
		return false
	if int(view.hp) != expected_hp:
		_fail("revert view hp should be %d, got %d" % [expected_hp, int(view.hp)])
		return false

	if died:
		# 先停顿展示 HP，再开始阵亡动画；两者都在视图仍保留时发生。
		if view.dying:
			_fail("death animation should start after the restored HP hold")
			return false
		await create_timer(0.65).timeout
		view = board._unit_views.get(MONKEY_ID)
		if view == null or not bool(view.dying):
			_fail("monkey should be playing its death animation after HP hold")
			return false
		if not board.has_transform_revert(MONKEY_ID):
			_fail("view must stay locked until death animation finishes")
			return false
		await create_timer(0.70).timeout
		if board._unit_views.get(MONKEY_ID) != null:
			_fail("dead monkey view should be removed after death animation")
			return false
	else:
		await create_timer(0.45).timeout
		view = board._unit_views.get(MONKEY_ID)
		if view == null or str(view.piece.get("id", "")) != "monkey_king":
			_fail("alive monkey should remain visible as monkey_king")
			return false
		if int(view.hp) != expected_hp or bool(view.transform):
			_fail("alive monkey should keep restored hp and no transform seal")
			return false

	if board.has_transform_revert(MONKEY_ID):
		_fail("pending revert marker should be cleared after animation")
		return false
	if main._combat_visuals.is_busy() or board.is_locked():
		_fail("input lock should release after revert animation")
		return false

	host.queue_free()
	await process_frame
	await process_frame
	return true


func _fail(message: String) -> void:
	push_error("main qishier revert check FAIL: " + message)
	print("main qishier revert check FAIL: " + message)
	quit(1)
