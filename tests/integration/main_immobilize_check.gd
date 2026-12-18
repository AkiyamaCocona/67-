extends SceneTree

## Headless check: 猴哥 2★ 强化「定身术」表现层 + 主场景接入（2026-12-18）。
## 覆盖：
## - 技能栏识别 dingshen 主动强化（3 金、无「未接入」）；
## - 点技能行进入选目标：全图敌方目标（含英雄），赭金聚焦 +「请选择一个敌方目标」；
## - 施放成功扣 3 金 + 行动，核心 cast 事件入表现队列并锁输入；目标黄框状态置位；
## - 介绍框「定身术 · 下回合无法行动」；失败/取消不扣金不耗行动；
## - 到期按公开状态触发一次墨屑淡出（immobilize_end 入队），恢复原边框色；
## - reset 静默清空，不重复播解除。
## 用法：godot --headless --path . -s tests/integration/main_immobilize_check.gd

const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const ImmobilizeRulesScript = preload("res://core/rules/immobilize_rules.gd")
const TargetingFocusOverlayScript = preload("res://scripts/ui/targeting_focus_overlay.gd")
const CombatVisualsScript = preload("res://scripts/main_combat_visuals.gd")
const PieceInfoBuilder = preload("res://scripts/ui/piece_info_builder.gd")

const SCREEN := Vector2(1600, 1000)
const DINGSHEN_ID := "monkey_enhance_dingshen"
const MONKEY_ID := "player_monkey_dingshen_check"
const TARGET_ID := "enemy_target_dingshen_check"
const MONKEY_CELL := Vector2i(2, 5)
const TARGET_CELL := Vector2i(4, 2)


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
	var flow = main._local_turn_flow
	var board = main._board
	var state = flow.director.state
	var config = main.get_node_or_null("/root/ConfigDB")
	if state == null or config == null:
		_fail("missing state / ConfigDB")
		return
	if str(state.active_side) != "player":
		_fail("player should start the turn")
		return

	var player = state.get_player("player")
	var monkey = _add_unit(main, config, "player", MONKEY_ID, "monkey_king", MONKEY_CELL, 2, [DINGSHEN_ID])
	var target = _add_unit(main, config, "enemy", TARGET_ID, "ink_blade", TARGET_CELL, 1, [])
	if monkey == null or target == null:
		return
	target.max_hp = 20
	target.hp = 20
	player.gold = 30
	main._sync_all()
	await process_frame

	# --- 1) 技能栏：3 金、无「未接入」---
	_right_click(main, board.cell_global_rect(MONKEY_CELL).get_center())
	await process_frame
	if not main._skill_menu.is_showing():
		_fail("right-clicking monkey should open its skill menu")
		return
	var idx := _skill_index(main, "定身术")
	if idx < 0:
		_fail("skill menu should contain 定身术")
		return
	if main._skill_menu.skill_cost_at(idx) != 3:
		_fail("定身术 should cost 3 gold, got %d" % main._skill_menu.skill_cost_at(idx))
		return
	if str(main._skill_menu._rows[idx].detail).contains("未接入"):
		_fail("定身术 must never show 未接入")
		return

	# --- 2) 选目标：赭金聚焦 + 敌方目标（含英雄，不含自己）---
	main._skill_menu.press_skill(idx)
	await create_timer(0.32).timeout
	if not main._skill_targeting_active():
		_fail("clicking 定身术 should enter target selection")
		return
	var focus = main._targeting_focus
	if not focus.is_active() or not focus.is_prompt_visible():
		_fail("immobilize focus overlay should be active with prompt")
		return
	if focus.highlight_kind() != "immobilize" \
		or focus._border != TargetingFocusOverlayScript.IMMOBILIZE_BORDER:
		_fail("immobilize targeting should use ochre gold focus frame")
		return
	if str(focus._prompt.text) != "请选择一个敌方目标":
		_fail("prompt should read 请选择一个敌方目标, got '%s'" % str(focus._prompt.text))
		return
	if not board._skill_targets.has(TARGET_CELL):
		_fail("enemy board unit should be an immobilize target")
		return
	if board._skill_targets.has(MONKEY_CELL):
		_fail("caster itself must not be an immobilize target")
		return
	var enemy_hero = state.get_hero("enemy")
	if enemy_hero == null or not board._skill_targets.has(enemy_hero.pos):
		_fail("enemy hero should be a legal immobilize target")
		return

	# --- 3) 施放成功：扣 3 金 + 行动；cast 事件入队锁输入；黄框置位 ---
	var gesture = main._skill_target_gesture
	gesture.press_at(board.cell_global_center(TARGET_CELL))
	if not gesture.release_at(board.cell_global_center(TARGET_CELL)):
		_fail("releasing on enemy should cast 定身术")
		return
	await process_frame
	await process_frame
	if int(player.gold) != 27:
		_fail("定身术 should deduct 3 gold, got %d" % int(player.gold))
		return
	if not monkey.has_acted_this_turn:
		_fail("定身术 should consume the caster action")
		return
	if int(state.immobilize_seq) != 1:
		_fail("cast event should be recorded once, seq=%d" % int(state.immobilize_seq))
		return
	if ImmobilizeRulesScript.immobilized_turns(target) != 1:
		_fail("target should be immobilized for 1 full turn")
		return
	var target_view = board.unit_view(TARGET_ID)
	if not is_instance_valid(target_view) or not bool(target_view.get("immobilized")):
		_fail("public immobilized_turns>0 should set the yellow frame")
		return
	if not main._combat_visuals.is_busy():
		_fail("cast should enter the presentation queue")
		return
	if not board.is_locked():
		_fail("presentation queue should lock the board")
		return
	await _wait_until(func() -> bool: return not main._combat_visuals.is_busy(), 3.0)
	if main._combat_visuals.is_busy() or board.is_locked():
		_fail("input lock should clear after the cast presentation")
		return

	# --- 4) 介绍框一行 ---
	var target_index: int = TARGET_CELL.y * 8 + TARGET_CELL.x
	board._tiles[target_index].mouse_entered.emit()
	await process_frame
	if not main._piece_info.is_showing():
		_fail("hovering immobilized target should show piece info")
		return
	var info: Dictionary = main._piece_info.current_info()
	if str(info.get("immobilize_line", "")) != "定身术 · 下回合无法行动":
		_fail("piece info immobilize_line mismatch: '%s'" % str(info.get("immobilize_line", "")))
		return
	board._tiles[target_index].mouse_exited.emit()
	await create_timer(0.15).timeout

	# --- 5) 到期：公开状态变 0 → 一次 0.25s 墨屑淡出（immobilize_end 入队）---
	var ended: Array = ImmobilizeRulesScript.end_on_unit(state, target, "expired")
	if ended.is_empty():
		_fail("end_on_unit should return a public immobilize_cleared event")
		return
	main._sync_all()
	await process_frame
	await process_frame
	if not bool(target_view.get("immobilized")) == false:
		_fail("expired target should clear immobilized state")
		return
	if float(target_view.get("immobilize_fade")) <= 0.0:
		_fail("expiry should start the 0.25s frame fade")
		return
	await _wait_until(func() -> bool: return not main._combat_visuals.is_busy(), 3.0)
	await process_frame
	if float(target_view.get("immobilize_fade")) > 0.01:
		_fail("frame should return to original border color after expiry")
		return

	# --- 6) reset 静默清空：不重复播解除、不残留黄框 ---
	main._combat_visuals.reset()
	await process_frame
	if main._combat_visuals.is_busy():
		_fail("reset should clear queue")
		return
	if bool(target_view.get("immobilized")):
		_fail("reset should clear immobilized flag")
		return

	print("main immobilize check: OK")
	quit(0)


func _add_unit(
	main, config, side: String, unit_id: String, piece_id: String, cell: Vector2i,
	star := 1, enhancements: Array = []
):
	var state = main._current_match_state()
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, piece_id, config.get_piece(piece_id), side, cell, star)
	unit.entered_board_this_turn = false
	unit.summoned_this_turn = false
	unit.has_acted_this_turn = false
	unit.entry_seq = state.next_entry_seq()
	if not enhancements.is_empty():
		unit.set_enhancements(enhancements)
	if not state.board.place(unit_id, cell):
		_fail("failed to place %s at %s" % [unit_id, str(cell)])
		return null
	state.get_player(side).add_unit(unit)
	main._sync_all()
	return unit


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


func _wait_until(predicate: Callable, timeout := 2.0) -> bool:
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < int(timeout * 1000.0):
		if bool(predicate.call()):
			return true
		await process_frame
	return bool(predicate.call())


func _fail(message: String) -> void:
	push_error("main immobilize check FAIL: " + message)
	print("main immobilize check FAIL: " + message)
	quit(1)
