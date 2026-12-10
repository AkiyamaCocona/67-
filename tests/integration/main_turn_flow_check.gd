extends SceneTree

## Headless check: main.tscn 已接入本地回合流程。
## 用法：godot --headless --path . -s tests/integration/main_turn_flow_check.gd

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

	if not is_instance_valid(main._local_turn_flow):
		_fail("main did not build local turn flow")
		return

	var flow = main._local_turn_flow
	var state = flow.director.state
	if state == null:
		_fail("director state is null")
		return

	if state.round != 1 or state.active_side != "player":
		_fail("expected round 1 player, got round %d %s" % [state.round, state.active_side])
		return
	if state.max_rounds != 30:
		_fail("expected max_rounds=30 from standard_match.json, got %d" % state.max_rounds)
		return
	if flow.hud._banner.text != "你 的 回 合":
		_fail("expected turn banner on first turn, got '%s'" % flow.hud._banner.text)
		return
	if not main._board._hero_views["player"].active:
		_fail("player hero should be highlighted on player turn")
		return
	if main._board._hero_views["enemy"].active:
		_fail("enemy hero should not be highlighted on player turn")
		return

	flow._on_end_turn_pressed()
	if state.active_side != "enemy" or state.round != 1:
		_fail("expected enemy turn round 1, got round %d %s" % [state.round, state.active_side])
		return
	if not main._board._hero_views["enemy"].active:
		_fail("enemy hero should be highlighted on enemy turn")
		return

	# A1 回归：热座双击不能连跳两方回合；换手保护期间按钮应置灰。
	flow._on_end_turn_pressed()
	if state.active_side != "enemy" or state.round != 1:
		_fail(
			"double click must not skip the next side, got round %d %s"
			% [state.round, state.active_side]
		)
		return
	if not flow.hud._button.disabled:
		_fail("end-turn button should be disabled during handoff")
		return
	await create_timer(0.35).timeout
	if state.active_side != "enemy" or state.round != 1:
		_fail("handoff must not change the turn by itself")
		return

	flow._on_end_turn_pressed()
	if state.active_side != "player" or state.round != 2:
		_fail("expected round 2 player, got round %d %s" % [state.round, state.active_side])
		return

	# 快进到 30 回合：直接走 director，避免每回合等 300ms 换手保护。
	var guard := 0
	while state.winner == "" and guard < 80:
		flow.director.end_turn()
		guard += 1

	if state.winner != "draw":
		_fail("expected draw at max_rounds, got winner='%s'" % state.winner)
		return
	if state.round != state.max_rounds:
		_fail("expected round %d, got %d" % [state.max_rounds, state.round])
		return
	if not flow.hud._button.disabled:
		_fail("end-turn button should be disabled after match end")
		return

	print("main turn flow check: OK")
	quit(0)


func _fail(message: String) -> void:
	printerr("main turn flow check FAIL: " + message)
	quit(1)
