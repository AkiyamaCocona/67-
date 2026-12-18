extends SceneTree

## Headless check: 猴哥 3★ 强化「救命毫毛」主场景表现层（2026-12-18）。
## 覆盖：
## - 技能行三态：有效 / 无效果（复制体）/ 已失效（灰掉不可点）；无主动按钮、无「未接入」；
## - 介绍框三态文案；令牌自始至终不画「已失效/无效果」角标；
## - 公开 haomao_events 到达 → 救回动画入队、输入锁、命中帧无伤害数字/红闪/HP=0；
## - 落席无召唤失调沙漏；重赛 reset 静默清空。
## 用法：godot --headless --path . -s tests/integration/main_haomao_check.gd

const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const HaomaoRulesScript = preload("res://core/rules/haomao_rules.gd")
const HaomaoDataScript = preload("res://core/rules/haomao_rules_data.gd")
const UnitAttackFxScript = preload("res://scripts/board/unit_attack_fx.gd")
const JadeSkillFxScript = preload("res://scripts/board/jade_skill_fx.gd")

const SCREEN := Vector2(1600, 1000)
const HAOMAO_ID := "monkey_enhance_haomao"
const MONKEY_ID := "player_monkey_haomao_check"
const MONKEY_CELL := Vector2i(2, 5)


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

	if not is_instance_valid(main._local_turn_flow) or not is_instance_valid(main._board):
		_fail("main did not build local turn flow / board")
		return
	var board = main._board
	var state = main._local_turn_flow.director.state
	var config = main.get_node_or_null("/root/ConfigDB")
	if state == null or config == null:
		_fail("missing state / ConfigDB")
		return
	if str(state.active_side) != "player":
		_fail("player should start the turn")
		return

	var monkey = _add_unit(main, config, MONKEY_CELL)
	if monkey == null:
		return
	HaomaoDataScript.record_origin(monkey, HAOMAO_ID)
	main._sync_all()
	await process_frame

	# --- 1) 技能行三态 ---
	_right_click(main, board.cell_global_rect(MONKEY_CELL).get_center())
	await process_frame
	if not main._skill_menu.is_showing():
		_fail("right-clicking monkey should open its skill menu")
		return
	var idx := _skill_index(main, "救命毫毛")
	if idx < 0:
		_fail("skill menu should contain 救命毫毛")
		return
	var row = main._skill_menu._rows[idx]
	if str(row.detail) != "有效" or bool(row.dimmed):
		_fail("valid haomao row should read 有效 and not be dimmed")
		return
	if not bool(row.passive) or int(main._skill_menu.skill_cost_at(idx)) != 0:
		_fail("haomao must be a free passive row (no active button / gold cost)")
		return
	if str(row.detail).contains("未接入"):
		_fail("haomao must never show 未接入")
		return

	# 无效果：复制体 / 非原持有者（origin 指向别人）。
	monkey.enhancement_origins = {HAOMAO_ID: "some_other_unit"}
	await _reopen_menu(main, board)
	idx = _skill_index(main, "救命毫毛")
	if idx < 0 or str(main._skill_menu._rows[idx].detail) != "无效果":
		_fail("copied haomao row should read 无效果")
		return
	# 介绍框对应文案。
	var info := await _hover_info(main, board, MONKEY_CELL)
	if str(info.get("haomao_line", "")) != "该技能非原持有者持有，无效果":
		_fail("piece info invalid line mismatch: '%s'" % str(info.get("haomao_line", "")))
		return

	# 已失效：触发过一次，灰掉不可点。
	monkey.enhancement_origins = {HAOMAO_ID: MONKEY_ID}
	monkey.haomao_spent = true
	await _reopen_menu(main, board)
	idx = _skill_index(main, "救命毫毛")
	if idx < 0:
		_fail("haomao row missing in spent state")
		return
	row = main._skill_menu._rows[idx]
	if str(row.detail) != "已失效" or not bool(row.dimmed):
		_fail("spent haomao row should read 已失效 and be dimmed")
		return
	if bool(main._skill_menu._skills[idx].get("available", true)):
		_fail("spent haomao row must not be selectable")
		return
	info = await _hover_info(main, board, MONKEY_CELL)
	if str(info.get("haomao_line", "")) != "已失效：本局不再触发":
		_fail("piece info spent line mismatch: '%s'" % str(info.get("haomao_line", "")))
		return

	# --- 2) 令牌无角标：单位视图/介绍框预览都不含救命毫毛专属节点/方法 ---
	var view = board.unit_view(MONKEY_ID)
	if not is_instance_valid(view):
		_fail("monkey board view missing")
		return
	if view.has_method("set_haomao_state") or _has_named_child(view, "Haomao"):
		_fail("board token must never draw a haomao badge")
		return
	var bench_view = main._bench.piece_view_at(0)
	if is_instance_valid(bench_view) and (
		bench_view.has_method("set_haomao_state") or _has_named_child(bench_view, "Haomao")
	):
		_fail("bench token must never draw a haomao badge")
		return

	# --- 3) 公开救回事件 → 动画入队 / 输入锁 / 命中帧抑制 ---
	monkey.haomao_spent = false
	monkey.enhancement_origins = {HAOMAO_ID: MONKEY_ID}
	monkey.hp = 1
	HaomaoDataScript.intercept(monkey)
	var rescued: Array = HaomaoRulesScript.resolve_rescues(state)
	if rescued.size() != 1 or state.haomao_events.is_empty():
		_fail("resolve_rescues should produce one public haomao event")
		return
	var event: Dictionary = state.haomao_events[0]
	var bench_index := int(event.get("bench_index", -1))
	var full_hp := maxi(1, int(event.get("full_hp", 1)))
	if bench_index < 0:
		_fail("rescue event has no bench index")
		return
	var damage_before := _count_nodes(main, "DamageNumber")
	main._sync_all()
	await process_frame
	if not main._combat_visuals.is_busy():
		_fail("rescue event should enter the presentation queue")
		return
	if not board.is_locked():
		_fail("rescue presentation should lock the board")
		return
	if not board.is_haomao_suppressed(MONKEY_ID):
		_fail("rescued unit should suppress hit feedback at the hit frame")
		return
	if not _has_named_child_in_layer(board, "HaomaoRescueFX"):
		_fail("rescue FX should be attached to the board effects layer")
		return

	# 命中帧直接调用：不出伤害数字、不写 HP=0（数值锁期间保持满血）。
	var hp_view_before := int(board.unit_view(MONKEY_ID).get("hp"))
	UnitAttackFxScript._impact(
		board, MONKEY_ID, board.unit_global_center(MONKEY_ID), 9, 72.0, 0, false, 0, false, []
	)
	await process_frame
	if _count_nodes(main, "DamageNumber") != damage_before:
		_fail("rescued lethal hit must not spawn a damage number")
		return
	if int(board.unit_view(MONKEY_ID).get("hp")) != hp_view_before:
		_fail("rescued lethal hit must not flash HP to 0")
		return

	# 玉鸣 jade_chime 命中帧同样必须抑制（review 补漏）：无伤害数字、无红闪、静默满血。
	var jade_fx = JadeSkillFxScript.new()
	main.add_child(jade_fx)
	jade_fx.play(
		board, board.cell_global_center(MONKEY_CELL), board.cell_global_center(MONKEY_CELL),
		72.0, MONKEY_ID, 9, false, 0, 0, full_hp
	)
	var monkey_view = board.unit_view(MONKEY_ID)
	monkey_view.set_hp(1, int(monkey_view.get("max_hp")))
	jade_fx._on_impact()
	await process_frame
	if _count_nodes(main, "DamageNumber") != damage_before:
		_fail("jade chime rescued hit must not spawn a damage number")
		return
	if float(monkey_view.get("_hit_time")) >= 0.0:
		_fail("jade chime rescued hit must not flash red")
		return
	if int(monkey_view.get("hp")) != full_hp:
		_fail("jade chime rescued hit should silently write full HP")
		return
	jade_fx.set_process(false)
	jade_fx.queue_free()
	await process_frame

	# --- 4) 落席：无召唤失调沙漏 ---
	await _wait_until(func() -> bool: return not main._combat_visuals.is_busy(), 3.0)
	await process_frame
	if board.is_locked():
		_fail("input lock should clear after rescue presentation")
		return
	var bench_piece = main._bench.bench_piece(bench_index)
	if bench_piece == "":
		_fail("rescued monkey should sit in the target bench slot")
		return
	var bench_piece_view = main._bench.piece_view_at(bench_index)
	if is_instance_valid(bench_piece_view) and bool(bench_piece_view.get("sick")):
		_fail("rescued bench piece must not show summoning sickness hourglass")
		return

	# --- 5) reset 静默清空 ---
	main._combat_visuals.reset()
	await process_frame
	if board.is_haomao_suppressed(MONKEY_ID):
		_fail("reset should clear haomao hit suppression")
		return
	if _has_named_child_in_layer(board, "HaomaoRescueFX"):
		_fail("reset should cancel any running rescue FX")
		return

	print("main haomao check: OK")
	quit(0)


func _add_unit(main, config, cell: Vector2i):
	var state = main._current_match_state()
	var unit = BattleUnitScript.new()
	unit.setup_from_data(
		MONKEY_ID, "monkey_king", config.get_piece("monkey_king"), "player", cell, 3
	)
	unit.entry_seq = state.next_entry_seq()
	unit.set_enhancements([HAOMAO_ID])
	if not state.board.place(MONKEY_ID, cell):
		_fail("failed to place monkey at %s" % str(cell))
		return null
	state.get_player("player").add_unit(unit)
	main._sync_all()
	return unit


func _reopen_menu(main, board) -> void:
	main._close_skill_menu(false)
	main._sync_all()
	await process_frame
	_right_click(main, board.cell_global_rect(MONKEY_CELL).get_center())
	await process_frame


func _hover_info(main, board, cell: Vector2i) -> Dictionary:
	main._close_skill_menu(false)
	await process_frame
	var index: int = cell.y * 8 + cell.x
	board._tiles[index].mouse_entered.emit()
	await process_frame
	if not main._piece_info.is_showing():
		_fail("hovering monkey should show piece info")
		return {}
	var result: Dictionary = main._piece_info.current_info().duplicate(true)
	board._tiles[index].mouse_exited.emit()
	return result


func _skill_index(main, skill_name: String) -> int:
	for i in main._skill_menu.skill_button_count():
		if main._skill_menu.skill_name_at(i) == skill_name:
			return i
	return -1


func _right_click(main, position: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = true
	event.position = position
	event.global_position = position
	main._input(event)


func _has_named_child(node, fragment: String) -> bool:
	if not is_instance_valid(node):
		return false
	for child in node.get_children():
		if child.name.contains(fragment):
			return true
	return false


func _has_named_child_in_layer(board, fragment: String) -> bool:
	for layer in [board.get_node_or_null("TileEffects"), board.get_node_or_null("GroundEffects")]:
		if is_instance_valid(layer) and _has_named_child(layer, fragment):
			return true
	return false


func _count_nodes(node, node_name: String) -> int:
	if not is_instance_valid(node):
		return 0
	var count := 0
	if node.name == node_name:
		count += 1
	for child in node.get_children():
		count += _count_nodes(child, node_name)
	return count


func _wait_until(predicate: Callable, timeout := 2.0) -> bool:
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < int(timeout * 1000.0):
		if bool(predicate.call()):
			return true
		await process_frame
	return bool(predicate.call())


func _fail(message: String) -> void:
	push_error("main haomao check FAIL: " + message)
	print("main haomao check FAIL: " + message)
	quit(1)
