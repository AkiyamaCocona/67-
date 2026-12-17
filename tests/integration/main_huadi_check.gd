extends SceneTree

## Headless check: 猴哥 2★ 强化「画地为牢」表现层 + 主场景接入（2026-12-17 用户确认）。
## 覆盖：
## - 技能栏识别 protection_shield 强化（5 金、无「未接入」；金币不足禁用）；
## - 点技能行进入选目标：全局友方目标（含英雄、不含自己/敌方/备战席）、聚焦层暖金框 + 提示；
## - 点自己轻提示不扣不耗；施放成功扣 5 金 + 行动；护罩节点挂在目标棋子视图下、普通 5 珠；
## - 介绍框「画地为牢 · 剩 N 回合（无法被选中 · 免疫伤害）」；
## - 己方有罩时技能栏禁用「罩剩N」+ 描述末尾完整状态（敌方罩不影响）；
## - 友方技能指向罩内单位：不亮框、不提交、罩框闪亮 + 目标旁「无法被选中」；
## - 回合刻度珠减 1；走出罩格后旧格收拢淡出、不跟随移动；
## - 反伤打到罩内攻击者：免疫伤害 → 罩面涟漪，不飘 -0、不受击；
## - 三合结束护罩；合成结果即使立刻放回实际罩格也不恢复（新棋子无罩）；
## - 英雄罩 2 颗刻度珠、剩 2 回合；敌方回合结束 2→1（亮珠 2→1）；无移出确认/提示。
## 用法：godot --headless --path . -s tests/integration/main_huadi_check.gd

const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const KeywordRulesScript = preload("res://core/rules/keyword_rules.gd")
const ProtectionShieldRulesScript = preload("res://core/rules/protection_shield_rules.gd")
const TargetingFocusOverlayScript = preload("res://scripts/ui/targeting_focus_overlay.gd")
const CombatVisualsScript = preload("res://scripts/main_combat_visuals.gd")
const PieceInfoBuilder := preload("res://scripts/ui/piece_info_builder.gd")

const SCREEN := Vector2(1600, 1000)
const HUADI_ID := "monkey_enhance_huadi"
const QISHIER_ID := "monkey_enhance_qishier"

const MONKEY_ID := "player_monkey_huadi_check"
const MONKEY_2_ID := "player_monkey2_huadi_check"
const ALLY_ID := "player_ally_huadi_check"
const OTHER_ALLY_ID := "player_other_ally_huadi_check"
const THORNS_ID := "enemy_thorns_huadi_check"

const MONKEY_CELL := Vector2i(2, 5)
const MONKEY_2_CELL := Vector2i(1, 5)
const ALLY_CELL := Vector2i(4, 6)
const OTHER_ALLY_CELL := Vector2i(6, 6)
const THORNS_CELL := Vector2i(5, 5)
const ALLY_MOVED_CELL := Vector2i(5, 6)
const MERGE_TRIGGER_CELL := Vector2i(3, 6)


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
	if main.get("_shield_visuals") == null:
		_fail("main did not wire shield visuals controller")
		return

	var player = state.get_player("player")
	var monkey = _add_unit(
		main, config, "player", MONKEY_ID, "monkey_king", MONKEY_CELL, 2,
		[HUADI_ID]
	)
	var monkey2 = _add_unit(
		main, config, "player", MONKEY_2_ID, "monkey_king", MONKEY_2_CELL, 1,
		[QISHIER_ID]
	)
	var ally = _add_unit(
		main, config, "player", ALLY_ID, "ink_blade", ALLY_CELL, 1, []
	)
	var other_ally = _add_unit(
		main, config, "player", OTHER_ALLY_ID, "ink_blade", OTHER_ALLY_CELL, 1, []
	)
	var thorns = _add_unit(
		main, config, "enemy", THORNS_ID, "ink_blade", THORNS_CELL, 1, []
	)
	if monkey == null or monkey2 == null or ally == null or other_ally == null \
		or thorns == null:
		return
	thorns.max_hp = 20
	thorns.hp = 20
	KeywordRulesScript.add_keyword(thorns, "thorns", 2)
	player.gold = 4
	main._sync_all()
	await process_frame

	# --- 1) 金币不足：技能栏显示 5 金 + 「金币不足」，不显示「未接入」 ---
	_right_click(main, board.cell_global_rect(MONKEY_CELL).get_center())
	await process_frame
	if not main._skill_menu.is_showing():
		_fail("right-clicking monkey should open its skill menu")
		return
	var idx := _skill_index(main, "画地为牢")
	if idx < 0:
		_fail("skill menu should contain 画地为牢")
		return
	if main._skill_menu.skill_cost_at(idx) != 5:
		_fail("画地为牢 should cost 5 gold, got %d" % main._skill_menu.skill_cost_at(idx))
		return
	var row = main._skill_menu._rows[idx]
	if str(row.skill_id) != HUADI_ID:
		_fail("row id should be huadi, got %s" % str(row.skill_id))
		return
	if str(row.detail) != "金币不足":
		_fail("poor caster should show 金币不足, got '%s'" % str(row.detail))
		return
	if str(row.detail).contains("未接入"):
		_fail("huadi must never show 未接入")
		return
	var entry_desc: String = str(main._skill_entries.entry_by_id(HUADI_ID).get("desc", ""))
	if entry_desc.contains("未接入") or entry_desc == "":
		_fail("huadi description missing or marked 未接入")
		return
	main._skill_menu.press_skill(idx)
	await create_timer(0.32).timeout
	if main._skill_targeting_active():
		_fail("insufficient gold must not enter targeting")
		return
	if int(player.gold) != 4 or monkey.has_acted_this_turn:
		_fail("insufficient gold must not spend gold/action")
		return
	main._close_skill_menu(false)
	await process_frame

	# --- 2) 金币足够：点击技能行 → 选目标（友方暖金聚焦；不含自己/敌方） ---
	player.gold = 30
	main._sync_all()
	await process_frame
	_right_click(main, board.cell_global_rect(MONKEY_CELL).get_center())
	await process_frame
	idx = _skill_index(main, "画地为牢")
	if idx < 0:
		_fail("skill menu should reopen after gold sync")
		return
	main._skill_menu.press_skill(idx)
	await create_timer(0.32).timeout
	if not main._skill_targeting_active():
		_fail("clicking 画地为牢 row should enter target selection")
		return
	var focus = main._targeting_focus
	if not focus.is_active() or not focus.is_prompt_visible():
		_fail("ally focus overlay should be active with prompt")
		return
	if str(focus._prompt.text) != TargetingFocusOverlayScript.PROMPT_ALLY_TEXT:
		_fail("prompt should read 请选择一个友方目标, got '%s'" % str(focus._prompt.text))
		return
	if focus.highlight_kind() != "ally" or focus._border != TargetingFocusOverlayScript.ALLY_BORDER:
		_fail("shield target selection should use warm-gold ally highlight")
		return
	if not board._skill_targets.has(ALLY_CELL) or not board._skill_targets.has(OTHER_ALLY_CELL):
		_fail("friendly board pieces should be legal shield targets")
		return
	var hero = state.get_hero("player")
	if hero == null or not board._skill_targets.has(hero.pos):
		_fail("friendly hero should be a legal shield target")
		return
	if board._skill_targets.has(MONKEY_CELL):
		_fail("caster itself must not be a legal shield target")
		return
	if board._skill_targets.has(THORNS_CELL):
		_fail("enemy unit must not be a legal shield target")
		return

	# 点自己：轻提示、不扣不耗、不提交。
	var gesture = main._skill_target_gesture
	gesture.press_at(board.cell_global_center(MONKEY_CELL))
	if gesture.release_at(board.cell_global_center(MONKEY_CELL)):
		_fail("clicking self must not cast shield")
		return
	await process_frame
	if _compact(main._toast.text).find("不能选择自己") < 0:
		_fail("clicking self should toast 不能选择自己, got '%s'" % main._toast.text)
		return
	if main._skill_targeting_active():
		_fail("self click should cancel targeting")
		return
	if int(player.gold) != 30 or monkey.has_acted_this_turn:
		_fail("cancel/self click must not spend gold or action")
		return

	# 重新进入选目标并施放到友方普通棋子。
	_right_click(main, board.cell_global_rect(MONKEY_CELL).get_center())
	await process_frame
	idx = _skill_index(main, "画地为牢")
	main._skill_menu.press_skill(idx)
	await create_timer(0.32).timeout
	if not main._skill_targeting_active():
		_fail("re-entering shield targeting failed")
		return
	gesture = main._skill_target_gesture
	gesture.press_at(board.cell_global_center(ALLY_CELL))
	if not gesture.release_at(board.cell_global_center(ALLY_CELL)):
		_fail("releasing on friendly ally should cast 画地为牢")
		return
	await process_frame
	await process_frame

	if int(player.gold) != 25:
		_fail("画地为牢 should deduct 5 gold, got %d" % int(player.gold))
		return
	if not monkey.has_acted_this_turn:
		_fail("画地为牢 should consume the caster action")
		return
	if int(state.shield_seq) != 1:
		_fail("shield cast event should be recorded once, seq=%d" % int(state.shield_seq))
		return
	var shield_info: Dictionary = ProtectionShieldRulesScript.active_shield(state, "player")
	if shield_info.is_empty():
		_fail("player should have an active shield")
		return
	if str(shield_info.get("target_id", "")) != ALLY_ID \
		or shield_info.get("cell", Vector2i(-1, -1)) != ALLY_CELL \
		or int(shield_info.get("remaining_turns", 0)) != 5:
		_fail("shield state mismatch: %s" % str(shield_info))
		return
	if ProtectionShieldRulesScript.is_shielded(thorns):
		_fail("enemy must not be shielded")
		return

	# --- 3) 护罩视图：挂在被保护棋子视图下；普通 5 颗刻度珠；入场约 0.3s ---
	if not main._shield_visuals.has_shield_view(ALLY_ID):
		_fail("shield view should attach to the protected ally")
		return
	var shield = main._shield_visuals.shield_view(ALLY_ID)
	var ally_view = board.unit_view(ALLY_ID)
	if not is_instance_valid(ally_view) or shield.get_parent() != ally_view:
		_fail("shield must be a child of the protected unit view")
		return
	if int(shield.max_beads) != 5 or shield.is_hero_shield:
		_fail("normal shield should carry 5 beads, got %d hero=%s" % [
			int(shield.max_beads), str(shield.is_hero_shield)
		])
		return
	if int(shield.remaining_turns) != 5:
		_fail("shield view remaining should be 5, got %d" % int(shield.remaining_turns))
		return
	if str(shield.phase) != "appear":
		_fail("new shield should play its cast appearance, phase=%s" % str(shield.phase))
		return
	await create_timer(0.4).timeout
	if str(shield.phase) != "active" or shield.is_animating():
		_fail("shield should settle to static active state, phase=%s" % str(shield.phase))
		return
	if not shield.visible:
		_fail("shield view should be visible")
		return
	if not shield.show_behind_parent:
		_fail("shield must render behind the piece so badges/stamps/star/crown stay on top")
		return

	# --- 4) 介绍框一行 ---
	var ally_tile_index: int = ALLY_CELL.y * 8 + ALLY_CELL.x
	board._tiles[ally_tile_index].mouse_entered.emit()
	await process_frame
	if not main._piece_info.is_showing():
		_fail("hovering shielded ally should show piece info")
		return
	var info: Dictionary = main._piece_info.current_info()
	var expected_line := "画地为牢 · 剩 5 回合（无法被选中 · 免疫伤害）"
	if str(info.get("shield_line", "")) != expected_line:
		_fail("piece info shield_line mismatch: '%s'" % str(info.get("shield_line", "")))
		return
	var panel_rect: Rect2 = main._piece_info.panel_rect()
	if panel_rect.position.x < 0.0 or panel_rect.position.y < 0.0 \
		or panel_rect.end.x > SCREEN.x or panel_rect.end.y > SCREEN.y:
		_fail("piece info panel should stay on screen: %s" % str(panel_rect))
		return
	board._tiles[ally_tile_index].mouse_exited.emit()
	await create_timer(0.2).timeout

	# --- 5) 己方有罩：技能栏禁用「罩剩5」+ 描述末尾完整状态；点击不进入选目标 ---
	_right_click(main, board.cell_global_rect(MONKEY_CELL).get_center())
	await process_frame
	if not main._skill_menu.is_showing():
		_fail("skill menu should open even after caster acted")
		return
	idx = _skill_index(main, "画地为牢")
	if idx < 0:
		_fail("shield row should exist while shield is active")
		return
	row = main._skill_menu._rows[idx]
	if str(row.detail) != "罩剩5":
		_fail("own shield row should show 罩剩5, got '%s'" % str(row.detail))
		return
	var entry: Dictionary = main._skill_entries.entry_by_id(HUADI_ID)
	if bool(entry.get("available", true)):
		_fail("shield row should be unavailable while own shield is active")
		return
	var entry_desc_now := str(entry.get("desc", ""))
	if entry_desc_now.find("我方护罩 · 剩 5 回合（目标：") < 0:
		_fail("shield row desc should carry full status, got '%s'" % entry_desc_now)
		return
	row.mouse_entered.emit()
	await process_frame
	if not main._skill_menu._desc_tooltip.is_tip_showing() \
		or main._skill_menu._desc_tooltip.tip_text().find("我方护罩 · 剩 5 回合") < 0:
		_fail("hover tooltip should include full shield status")
		return
	main._skill_menu.press_skill(idx)
	await create_timer(0.32).timeout
	if main._skill_targeting_active():
		_fail("disabled shield row must not enter targeting")
		return
	if int(player.gold) != 25:
		_fail("disabled shield row must not spend gold")
		return
	if _compact(main._toast.text).find("未接入") >= 0:
		_fail("disabled shield row must never toast 未接入")
		return
	main._close_skill_menu(false)
	await process_frame

	# --- 6) 友方技能指向罩内单位：不亮框、不提交、罩闪一下 + 「无法被选中」 ---
	_right_click(main, board.cell_global_rect(MONKEY_2_CELL).get_center())
	await process_frame
	if not main._skill_menu.is_showing():
		_fail("second monkey skill menu should open")
		return
	var qishier_idx := _skill_index(main, "七十二变")
	if qishier_idx < 0:
		_fail("second monkey should show 七十二变 row")
		return
	main._skill_menu.press_skill(qishier_idx)
	await create_timer(0.32).timeout
	if not main._skill_targeting_active():
		_fail("七十二变 should enter target selection")
		return
	if board._skill_targets.has(ALLY_CELL):
		_fail("shielded ally must not be highlighted as a skill target")
		return
	gesture = main._skill_target_gesture
	gesture.press_at(board.cell_global_center(ALLY_CELL))
	if gesture.release_at(board.cell_global_center(ALLY_CELL)):
		_fail("skill must not be cast on a shielded unit")
		return
	await process_frame
	if _compact(main._toast.text).find("无法被选中") < 0:
		_fail("blocked attempt should toast 无法被选中, got '%s'" % main._toast.text)
		return
	if float(shield.flash_left) <= 0.0:
		_fail("blocked attempt should flash the shield frame")
		return
	if int(player.gold) != 25 or monkey2.has_acted_this_turn:
		_fail("blocked skill attempt must not spend gold/action")
		return
	if main._skill_targeting_active():
		_fail("targeting should end after blocked attempt")
		return
	var last_hint_ms: int = main._combat_visuals._last_shield_hint_msec
	if last_hint_ms <= 0:
		_fail("shield hint cooldown timestamp should be recorded")
		return
	# 同一提示 3 秒冷却：立刻再次触发不刷新时间戳。
	main._combat_visuals.on_target_blocked_by_shield(ALLY_ID)
	if main._combat_visuals._last_shield_hint_msec != last_hint_ms:
		_fail("shield blocked hint should respect 3s cooldown")
		return

	# --- 7) 回合结束刻度珠减 1：己方回合结束不扣，敌方回合结束 5→4 ---
	flow.director.end_turn()
	if int(ProtectionShieldRulesScript.active_shield(state, "player").get("remaining_turns", 0)) != 5:
		_fail("own turn end must not tick shield duration")
		return
	if int(shield.remaining_turns) != 5:
		_fail("own turn end must not change beads")
		return
	flow.director.end_turn()
	var after_tick: Dictionary = ProtectionShieldRulesScript.active_shield(state, "player")
	if int(after_tick.get("remaining_turns", 0)) != 4:
		_fail("enemy turn end should tick shield to 4, got %s" % str(after_tick))
		return
	if int(shield.remaining_turns) != 4:
		_fail("beads should follow remaining 4, got %d" % int(shield.remaining_turns))
		return
	if int(shield.bead_pulse_index) != 4:
		_fail("extinguished bead should pulse at index 4, got %d" % int(shield.bead_pulse_index))
		return
	await create_timer(0.35).timeout
	# 技能栏短状态跟随剩余回合。
	_right_click(main, board.cell_global_rect(MONKEY_CELL).get_center())
	await process_frame
	idx = _skill_index(main, "画地为牢")
	if idx < 0 or str(main._skill_menu._rows[idx].detail) != "罩剩4":
		_fail("skill row should follow 罩剩4 after tick")
		return
	main._close_skill_menu(false)
	await process_frame

	# --- 8) 罩内棋子可正常行动：走出罩格 → 旧格收拢淡出、不跟随移动 ---
	if not flow._move._controller.select(ALLY_ID):
		_fail("shielded ally should still be selectable to move")
		return
	if not flow._move._controller.commit(ALLY_MOVED_CELL):
		_fail("shielded ally should be allowed to move out")
		return
	if state.board.unit_at(ALLY_MOVED_CELL) != ALLY_ID:
		_fail("ally should have moved to the new cell")
		return
	if not ProtectionShieldRulesScript.active_shield(state, "player").is_empty():
		_fail("moving out of the shield cell should end the shield")
		return
	if int(state.shield_seq) != 2:
		_fail("move-out should record a shield_ended event, seq=%d" % int(state.shield_seq))
		return
	if str((state.shield_events[0] as Dictionary).get("reason", "")) != "moved":
		_fail("shield end reason should be moved")
		return
	if main._shield_visuals.has_shield_view(ALLY_ID):
		_fail("shield view should detach when leaving the cell")
		return
	var collapse_fx = _find_collapse_node(board)
	if collapse_fx == null:
		_fail("old cell should play shield collapse fade")
		return
	if collapse_fx.get_parent() != board._ground_fx_layer \
		and collapse_fx.get_parent() != board._fx_layer:
		_fail("collapse fx must be independent of the moved view")
		return
	var old_center: Vector2 = board.get_global_transform().affine_inverse() \
		* board.cell_global_rect(ALLY_CELL).get_center()
	var fx_center: Vector2 = collapse_fx.position + collapse_fx.size * 0.5
	if old_center.distance_to(fx_center) > 2.0:
		_fail("collapse fx should sit at the old shield cell, old=%s fx=%s" % [
			str(old_center), str(fx_center)
		])
		return
	await process_frame
	if _find_named(ally_view, "ProtectionShield") != null:
		_fail("shield node must not follow the moved unit")
		return
	if _compact(main._toast.text).find("确认") >= 0:
		_fail("moving out must not show a confirmation prompt")
		return

	# --- 9) 免疫伤害：反伤打到罩内攻击者 → 罩面淡金涟漪；不飘 -0、不受击 ---
	# 上一回合移动已消耗友方行动；过两回合到自己的下一回合（行动/施放次数重置）。
	flow.director.end_turn()
	flow.director.end_turn()
	if str(state.active_side) != "player":
		_fail("should be player's turn before immune check")
		return
	await create_timer(0.35).timeout
	var recast: Dictionary = flow.use_enhancement(MONKEY_ID, HUADI_ID, ALLY_ID)
	if not bool(recast.get("ok", false)):
		_fail("recast on moved ally should succeed: %s" % str(recast.get("error_code", "")))
		return
	main._sync_all()
	await process_frame
	if not main._shield_visuals.has_shield_view(ALLY_ID):
		_fail("recast should attach a fresh shield view")
		return
	shield = main._shield_visuals.shield_view(ALLY_ID)
	ally_view = board.unit_view(ALLY_ID)
	await create_timer(0.32).timeout
	var ally_hp_before: int = int(ally.hp)
	var thorns_hp_before: int = int(thorns.hp)
	if not main._combat_visuals.commit_unit_attack(ALLY_ID, THORNS_ID):
		_fail("shielded ally attacking a thorns enemy should commit")
		return
	if int(thorns.hp) >= thorns_hp_before:
		_fail("thorns enemy should take attack damage")
		return
	if int(ally.hp) != ally_hp_before:
		_fail("shielded attacker must be immune to reflected thorns damage")
		return
	if not (flow.director.get("last_attack_immune_units") as Array).is_empty():
		_fail("attack immune-unit list should be cleared after presentation consumes it")
		return
	var saw_ripple := await _wait_until(
		func() -> bool: return float(shield.ripple_left) > 0.0 \
			or not main._combat_visuals.is_busy(), 2.0
	)
	if not saw_ripple or float(shield.ripple_left) <= 0.0:
		_fail("thorns blocked by shield should play a pale-gold ripple")
		return
	if ally_view.get("hit_flash") != null and float(ally_view.get("hit_flash")) > 0.001:
		_fail("shielded attacker must not play the red hit flash")
		return
	if _find_label_text(board._fx_layer, "-0") != null:
		_fail("immune damage must not spawn a -0 damage number")
		return
	await _wait_until(func() -> bool: return not main._combat_visuals.is_busy(), 2.5)
	await process_frame
	if main._combat_visuals.is_busy():
		_fail("attack presentation should finish before merge check")
		return
	await create_timer(0.1).timeout

	# --- 10) 三合结束护罩；合成结果立刻放回实际罩格也不恢复（新棋子无罩） ---
	await _wait_until(func() -> bool: return not main._combat_visuals.is_busy(), 2.0)
	if not main._shield_visuals.has_shield_view(ALLY_ID):
		_fail("shield should still be up before merge")
		return
	var shield_state_before_merge: Dictionary = ProtectionShieldRulesScript.active_shield(state, "player")
	var shield_cell: Vector2i = shield_state_before_merge.get("cell", Vector2i(-1, -1))
	if shield_cell != ALLY_MOVED_CELL:
		_fail("recast shield should sit on the moved ally cell %s, got %s" % [
			str(ALLY_MOVED_CELL), str(shield_cell)
		])
		return
	player.set_bench_piece(0, "ink_blade", 1)
	main._sync_all()
	await process_frame
	var deploy_result: Dictionary = flow.deploy_from_bench(0, MERGE_TRIGGER_CELL)
	if not bool(deploy_result.get("ok", false)):
		_fail("deploying third ink_blade should succeed: %s" % str(deploy_result.get("error_code", "")))
		return
	main._sync_all()
	await process_frame
	await process_frame
	if state.find_unit(ALLY_ID) != null:
		_fail("shielded copy should be removed by merge")
		return
	if not ProtectionShieldRulesScript.active_shield(state, "player").is_empty():
		_fail("merge should end the shield on the merged copy")
		return
	if main._shield_visuals.has_shield_view(ALLY_ID):
		_fail("shield view for merged copy should be detached")
		return
	var merge_collapse = _find_collapse_node(board)
	if merge_collapse == null:
		_fail("merge should collapse-fade the old shield")
		return
	var merge_old_center: Vector2 = board.get_global_transform().affine_inverse() \
		* board.cell_global_rect(shield_cell).get_center()
	var merge_fx_center: Vector2 = merge_collapse.position + merge_collapse.size * 0.5
	if merge_old_center.distance_to(merge_fx_center) > 2.0:
		_fail("merge collapse fx should sit at the actual shield cell %s, old=%s fx=%s" % [
			str(shield_cell), str(merge_old_center), str(merge_fx_center)
		])
		return
	var last_events: Array = state.shield_events
	if last_events.is_empty() or str((last_events[0] as Dictionary).get("reason", "")) != "merged":
		_fail("shield end reason after merge should be merged, events=%s" % str(last_events))
		return
	if (last_events[0] as Dictionary).get("cell", Vector2i(-1, -1)) != shield_cell:
		_fail("merge shield_ended event should point at the actual shield cell, got %s" % str(last_events))
		return
	# 合成结果（2★ 在备战席）立刻部署回实际罩格：新棋子不得恢复旧罩。
	var merged_unit_id := ""
	for i in player.bench.size():
		if not player.is_bench_empty(i) and player.bench_piece(i) == "ink_blade":
			merged_unit_id = "bench:%d" % i
			break
	if merged_unit_id == "":
		_fail("merged 2★ ink_blade should be placed in bench")
		return
	var merged_bench_index: int = int(merged_unit_id.substr(6))
	var redeploy: Dictionary = flow.deploy_from_bench(merged_bench_index, shield_cell)
	if not bool(redeploy.get("ok", false)):
		_fail("placing merged piece back on the actual shield cell should succeed: %s"
			% str(redeploy.get("error_code", "")))
		return
	main._sync_all()
	await process_frame
	var new_uid: String = state.board.unit_at(shield_cell)
	if new_uid == "" or new_uid == ALLY_ID:
		_fail("merged 2★ piece should occupy the old shield cell %s with a new unit id, got '%s'" % [
			str(shield_cell), new_uid
		])
		return
	if state.board.unit_at(ALLY_CELL) != "":
		_fail("original cast cell should stay empty; merged piece must return to the actual shield cell")
		return
	var new_unit = state.find_unit(new_uid)
	if new_unit == null or int(new_unit.star) != 2:
		_fail("merged piece on old shield cell should be 2★")
		return
	if ProtectionShieldRulesScript.is_shielded(new_unit):
		_fail("merged piece placed back on the old shield cell must not regain the shield")
		return
	if main._shield_visuals.has_shield_view(new_uid):
		_fail("merged piece on old shield cell must have no shield view")
		return
	var new_view = board.unit_view(new_uid)
	if is_instance_valid(new_view) and _find_named(new_view, "ProtectionShield") != null:
		_fail("new piece view must not carry an old shield child")
		return
	if not ProtectionShieldRulesScript.active_shield(state, "player").is_empty():
		_fail("no active shield should exist on the player side after merge")

	# --- 11) 英雄罩：2 颗刻度珠、剩 2 回合；新回合可再次施放；刻度 2→1 ---
	flow.director.end_turn()
	flow.director.end_turn()
	if str(state.active_side) != "player":
		_fail("should be back to player's turn for hero shield")
		return
	var hero_unit = state.get_hero("player")
	player.gold = 30
	main._sync_all()
	var hero_cast: Dictionary = flow.use_enhancement(MONKEY_ID, HUADI_ID, hero_unit.battle_unit_id)
	if not bool(hero_cast.get("ok", false)):
		_fail("hero shield cast should succeed: %s" % str(hero_cast.get("error_code", "")))
		return
	main._sync_all()
	await process_frame
	var hero_shield_info: Dictionary = ProtectionShieldRulesScript.active_shield(state, "player")
	if not bool(hero_shield_info.get("is_hero_shield", false)) \
		or int(hero_shield_info.get("remaining_turns", 0)) != 2 \
		or int(hero_shield_info.get("max_turns", 0)) != 2:
		_fail("hero shield should last 2 turns: %s" % str(hero_shield_info))
		return
	if not main._shield_visuals.has_shield_view(hero_unit.battle_unit_id):
		_fail("hero shield view should attach to the hero")
		return
	var hero_shield = main._shield_visuals.shield_view(hero_unit.battle_unit_id)
	if int(hero_shield.max_beads) != 2 or not hero_shield.is_hero_shield \
		or int(hero_shield.remaining_turns) != 2:
		_fail("hero shield should show 2 beads at 2 turns, got beads=%d hero=%s rem=%d" % [
			int(hero_shield.max_beads), str(hero_shield.is_hero_shield),
			int(hero_shield.remaining_turns)
		])
		return
	if PieceInfoBuilder.shield_line_for(hero_unit).find("剩 2 回合") < 0:
		_fail("hero intro shield line should show 剩 2 回合")
		return
	if is_instance_valid(hero_shield.get_parent()) \
		and hero_shield.get_parent() != board.unit_view(hero_unit.battle_unit_id):
		_fail("hero shield must be attached to the hero view")
		return
	# 英雄罩刻度递减：己方回合结束不扣；敌方回合结束 2→1（2 颗珠亮 1 颗）。
	flow.director.end_turn()
	if str(state.active_side) != "enemy":
		_fail("turn should pass to enemy before hero shield tick")
		return
	var hero_after_own_end: Dictionary = ProtectionShieldRulesScript.active_shield(state, "player")
	if int(hero_after_own_end.get("remaining_turns", 0)) != 2 \
		or int(hero_shield.remaining_turns) != 2:
		_fail("hero shield must not tick on its owner's turn end, got %s" % str(hero_after_own_end))
		return
	flow.director.end_turn()
	if str(state.active_side) != "player":
		_fail("turn should return to player after enemy end")
		return
	var hero_after_tick: Dictionary = ProtectionShieldRulesScript.active_shield(state, "player")
	if int(hero_after_tick.get("remaining_turns", 0)) != 1:
		_fail("hero shield should tick 2->1 on enemy turn end, got %s" % str(hero_after_tick))
		return
	if int(hero_shield.remaining_turns) != 1 or int(hero_shield.max_beads) != 2:
		_fail("hero shield should show 1 lit of 2 beads after tick, rem=%d beads=%d" % [
			int(hero_shield.remaining_turns), int(hero_shield.max_beads)
		])
		return
	if int(hero_shield.bead_pulse_index) != 1:
		_fail("hero shield should extinguish bead index 1 on tick, got %d"
			% int(hero_shield.bead_pulse_index))
		return
	if not bool(hero_after_tick.get("is_hero_shield", false)) \
		or not hero_shield.is_hero_shield:
		_fail("hero shield flags should remain set after tick")
		return
	if PieceInfoBuilder.shield_line_for(hero_unit).find("剩 1 回合") < 0:
		_fail("hero intro shield line should follow 剩 1 回合 after tick")
		return

	print("main huadi check: OK")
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


func _compact(text: String) -> String:
	return str(text).replace(" ", "")


func _find_named(layer, prefix: String):
	if not is_instance_valid(layer):
		return null
	for child in layer.get_children():
		if str(child.name).begins_with(prefix):
			return child
	return null


func _find_collapse_node(board):
	var node = _find_named(board._ground_fx_layer, "ProtectionShieldCollapse")
	if node != null:
		return node
	return _find_named(board._fx_layer, "ProtectionShieldCollapse")


func _find_label_text(layer, text: String):
	if not is_instance_valid(layer):
		return null
	for child in layer.get_children():
		if child is Label and str(child.text) == text:
			return child
		if child is Node:
			var nested = _find_label_text_nested(child, text)
			if nested != null:
				return nested
	return null


func _find_label_text_nested(node, text: String):
	for child in node.get_children():
		if child is Label and str(child.text) == text:
			return child
		if child.get_child_count() > 0:
			var nested = _find_label_text_nested(child, text)
			if nested != null:
				return nested
	return null


func _wait_until(predicate: Callable, timeout := 2.0) -> bool:
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < int(timeout * 1000.0):
		if bool(predicate.call()):
			return true
		await process_frame
	return bool(predicate.call())


func _fail(message: String) -> void:
	push_error("main huadi check FAIL: " + message)
	print("main huadi check FAIL: " + message)
	quit(1)
