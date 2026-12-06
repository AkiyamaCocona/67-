extends SceneTree

## Headless check for the TURN_ACTIONS prototype.
## 用法：godot --headless --path . -s tests/integration/turn_flow_playground_check.gd

func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	var scene = load("res://scenes/prototype/TurnFlowPlayground.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame

	if scene.state == null:
		_fail("state is null")
		return
	if scene.state.round != 1 or scene.state.active_side != "player":
		_fail("expected round 1 player, got round %d %s" % [scene.state.round, scene.state.active_side])
		return

	var blade = scene.state.find_unit("p_blade")
	if blade == null:
		_fail("p_blade not found")
		return

	scene._select(blade)
	if not scene.reachable.has(Vector2i(2, 5)):
		_fail("expected (2,5) reachable")
		return
	scene._move(Vector2i(2, 5))
	if not blade.has_acted_this_turn:
		_fail("blade should have acted after move")
		return

	scene._on_end_turn()
	if scene.state.active_side != "enemy":
		_fail("expected enemy turn after player end")
		return
	if scene.state.round != 1:
		_fail("round should still be 1")
		return

	scene._on_end_turn()
	if scene.state.active_side != "player" or scene.state.round != 2:
		_fail("expected round 2 player, got round %d %s" % [scene.state.round, scene.state.active_side])
		return

	scene._on_kill_enemy_hero()
	if scene.state.winner != "player":
		_fail("expected player win after debug hero kill, got '%s'" % scene.state.winner)
		return

	scene._on_reset()
	scene._on_fast_forward()
	if scene.state.winner != "draw" or scene.state.round != scene.state.max_rounds:
		_fail("expected draw at max_rounds=%d, got winner='%s' round=%d" % [
			scene.state.max_rounds, scene.state.winner, scene.state.round])
		return

	print("turn flow playground check: OK")
	quit(0)


func _fail(message: String) -> void:
	printerr("turn flow playground check FAIL: " + message)
	quit(1)
