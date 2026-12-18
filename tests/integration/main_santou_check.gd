extends SceneTree

## Headless check: 猴哥 2★ 强化「三头六臂」表现层 + 主场景接入（2026-12-18 规则已确认）。
## 覆盖：
## - 技能栏：三头六臂显示为不可点击的被动行（无价签、「被动」、悬停可看描述、无「未接入」）；
##   点击/长按不释放、不进选目标、菜单不关闭、不扣金不耗行动、无「未接入」提示；
## - 同一自己回合：凌空移动 → 绿框仍在 → 普攻（箭片/射程后可命中）→ 绿框仍在 →
##   施放 1 个耗行动技能（隐身法）→ 三类额度用完 → 绿框熄灭、不能再移动/普攻/放技能；
## - 技能栏在移动/普攻后仍可放耗行动技能；用过后另一耗行动技能显示「技能已用」并提示；
##   免费技能（筋斗云）行不受额度影响；
## - 无三头六臂猴哥同流程：移动后不能再普攻/放技能、绿框熄灭、技能栏显示「已行动」（回归）；
## - 下个己方回合三类额度重置、绿框恢复；
## - 七十二变变身为无三头六臂棋子：被动行消失、绿框熄灭、技能栏只剩「变身中」锁定行。
## 用法：godot --headless --path . -s tests/integration/main_santou_check.gd

const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const ActionRulesScript := preload("res://core/rules/action_rules.gd")
const AttackRulesScript := preload("res://core/rules/attack_rules.gd")
const StealthRulesScript := preload("res://core/rules/stealth_rules.gd")
const EnhancementRulesScript := preload("res://core/rules/enhancement_rules.gd")

const SCREEN := Vector2(1600, 1000)
const SANTS_ID := "monkey_enhance_santou"
const YINSHEN_ID := "monkey_enhance_yinshen"
const HUADI_ID := "monkey_enhance_huadi"
const QISHIER_ID := "monkey_enhance_qishier"
const CLOUD_ID := "monkey_somersault_cloud"

const MONKEY_ID := "player_monkey_santou_check"
const PLAIN_ID := "player_monkey_plain_check"
const MONKEY3_ID := "player_monkey_qishier_check"
const ENEMY_ID := "enemy_blade_santou_check"
const ALLY_ID := "player_ally_santou_check"

const MONKEY_CELL := Vector2i(3, 5)
const MONKEY_MOVED_CELL := Vector2i(3, 4)
const PLAIN_CELL := Vector2i(1, 5)
const PLAIN_MOVED_CELL := Vector2i(1, 4)
const MONKEY3_CELL := Vector2i(5, 5)
const ENEMY_CELL := Vector2i(3, 3)
const ALLY_CELL := Vector2i(4, 5)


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
	var director = flow.director
	if state == null or config == null:
		_fail("missing state / ConfigDB")
		return
	if str(state.active_side) != "player":
		_fail("player should start the turn")
		return
	var player = state.get_player("player")

	var monkey = _add_unit(
		main, config, "player", MONKEY_ID, "monkey_king", MONKEY_CELL, 1,
		[SANTS_ID, YINSHEN_ID, HUADI_ID]
	)
	var plain = _add_unit(
		main, config, "player", PLAIN_ID, "monkey_king", PLAIN_CELL, 1, [YINSHEN_ID]
	)
	var monkey3 = _add_unit(
		main, config, "player", MONKEY3_ID, "monkey_king", MONKEY3_CELL, 1,
		[SANTS_ID, QISHIER_ID]
	)
	var enemy = _add_unit(
		main, config, "enemy", ENEMY_ID, "ink_blade", ENEMY_CELL, 1, []
	)
	var ally = _add_unit(
		main, config, "player", ALLY_ID, "ink_blade", ALLY_CELL, 1, []
	)
	if monkey == null or plain == null or monkey3 == null or enemy == null or ally == null:
		return
	if not EnhancementRulesScript.is_action_quota_ability(config.get_ability(SANTS_ID)):
		_fail("santou ability should declare action_quota")
		return
	player.gold = 30
	main._sync_all()
	await process_frame

	# --- 1) 初始：绿框/可行动；技能栏被动行不可点、无「未接入」 ---
	var view = board.unit_view(MONKEY_ID)
	if view == null:
		_fail("monkey view missing")
		return
	if not bool(view.active) or not bool(view.highlighted):
		_fail("santou monkey should start active + highlighted")
		return
	if not director.actionable_unit_ids().has(MONKEY_ID):
		_fail("santou monkey should start actionable")
		return
	var menu_errors := _check_initial_menu(main, monkey)
	if menu_errors != "":
		_fail(menu_errors)
		return
	await create_timer(0.32).timeout
	if not main._skill_menu.is_showing():
		_fail("clicking passive row must not close the skill menu")
		return
	if main._skill_targeting_active() or main._cloud_targeting_active():
		_fail("passive row must never enter targeting")
		return
	if _compact(main._toast.text).find("未接入") >= 0:
		_fail("passive row must never toast 未接入, got '%s'" % main._toast.text)
		return
	if int(player.gold) != 30 or monkey.has_acted_this_turn:
		_fail("passive row must not spend gold/action")
		return
	main._close_skill_menu(false)
	await process_frame

	# --- 2) 凌空移动：绿框仍在、不再可移动、仍可普攻/放技能 ---
	if not flow._move._controller.select(MONKEY_ID):
		_fail("santou monkey should be selectable to move at turn start")
		return
	if not flow._move._controller.commit(MONKEY_MOVED_CELL):
		_fail("santou monkey airwalk move should succeed")
		return
	if monkey.pos != MONKEY_MOVED_CELL:
		_fail("monkey should move to %s, got %s" % [
			str(MONKEY_MOVED_CELL), str(monkey.pos)
		])
		return
	main._sync_all()
	await process_frame
	if not ActionRulesScript.can_attack(monkey) or not ActionRulesScript.can_use_action_skill(monkey):
		_fail("attack and action-skill quotas should remain after move")
		return
	if ActionRulesScript.can_move(monkey):
		_fail("move quota should be spent")
		return
	if flow._move._controller.select(MONKEY_ID):
		_fail("santou monkey must not select to move twice")
		return
	var second_move: Dictionary = flow.director.move_unit(MONKEY_ID, MONKEY_CELL)
	if bool(second_move.get("ok", false)) \
		or str(second_move.get("error_code", "")) != "ERR_CANNOT_ACT":
		_fail("director should reject second move with ERR_CANNOT_ACT, got %s"
			% str(second_move))
		return
	if not bool(view.active) or not bool(view.highlighted):
		_fail("santou monkey should keep green border after move (attack/skill remain)")
		return

	# --- 3) 普攻（攻击手势）：移动后仍可进入瞄准并命中；绿框仍在 ---
	var enemy_hp_before: int = int(enemy.hp)
	board.unit_press_started.emit(MONKEY_ID)
	main._attack_gesture._begin_aim()
	if not main._attack_gesture.is_aiming():
		_fail("santou monkey should enter attack aim after move")
		return
	if not main._attack_gesture.finish_aim_at(board.cell_global_center(ENEMY_CELL)):
		_fail("attack on enemy after move should commit")
		return
	await _wait_until(func() -> bool: return not main._combat_visuals.is_busy(), 2.5)
	await process_frame
	main._sync_all()
	await process_frame
	if int(enemy.hp) >= enemy_hp_before:
		_fail("enemy should take damage from santou monkey attack")
		return
	if not ActionRulesScript.can_use_action_skill(monkey):
		_fail("action-skill quota should remain after move + attack")
		return
	if not bool(view.active) or not bool(view.highlighted):
		_fail("santou monkey should keep green border after attack (skill remains)")
		return

	# --- 4) 技能栏：移动+普攻后耗行动技能仍可放；施放隐身法后用掉唯一技能额度 ---
	_right_click(main, board.cell_global_rect(MONKEY_MOVED_CELL).get_center())
	await process_frame
	if not main._skill_menu.is_showing():
		_fail("skill menu should open after move + attack")
		return
	var stealth_idx := _row_index_by_id(main, YINSHEN_ID)
	var shield_idx := _row_index_by_id(main, HUADI_ID)
	var passive_idx := _row_index_by_id(main, SANTS_ID)
	if stealth_idx < 0 or shield_idx < 0 or passive_idx < 0:
		_fail("skill menu should contain passive/stealth/shield rows")
		return
	if not bool(main._skill_menu._rows[passive_idx].passive):
		_fail("santou row should be passive")
		return
	if bool(main._skill_menu._rows[stealth_idx].passive):
		_fail("stealth row should not be marked passive")
		return
	if str(main._skill_menu._rows[stealth_idx].detail) != "":
		_fail("stealth row should be available after move + attack, got '%s'"
			% str(main._skill_menu._rows[stealth_idx].detail))
		return
	if str(main._skill_menu._rows[shield_idx].detail) != "":
		_fail("shield row should be available after move + attack, got '%s'"
			% str(main._skill_menu._rows[shield_idx].detail))
		return
	var gold_before_skill := int(player.gold)
	main._skill_menu.press_skill(stealth_idx)
	await create_timer(0.32).timeout
	await process_frame
	if not monkey.is_stealthed():
		_fail("clicking stealth row should cast 隐身法 after move + attack")
		return
	if int(player.gold) != gold_before_skill - 1:
		_fail("隐身法 should cost 1 gold, got %d" % int(player.gold))
		return
	if not monkey.action_skill_used_this_turn:
		_fail("action skill quota flag should be set")
		return
	if ActionRulesScript.can_act(monkey):
		_fail("all three santou quotas should be spent now")
		return
	main._sync_all()
	await process_frame
	if bool(view.active) or bool(view.highlighted):
		_fail("green border should turn off after all three categories are used")
		return

	# 三类用完：不能再移动/普攻/放第二个耗行动技能（失败不扣费）。
	if flow._move._controller.select(MONKEY_ID):
		_fail("exhausted monkey must not select to move")
		return
	if AttackRulesScript.can_start_attack(state, MONKEY_ID):
		_fail("exhausted monkey must not start attack")
		return
	var gold_after_all := int(player.gold)
	var second_skill: Dictionary = flow.use_enhancement(MONKEY_ID, HUADI_ID, ALLY_ID)
	if bool(second_skill.get("ok", false)):
		_fail("second action skill should be rejected")
		return
	if int(player.gold) != gold_after_all:
		_fail("rejected second action skill must not spend gold")
		return

	# --- 5) 技能栏：隐 N / 技能已用 / 免费筋斗云行照旧；点「技能已用」行提示配额 ---
	_right_click(main, board.cell_global_rect(MONKEY_MOVED_CELL).get_center())
	await process_frame
	if not main._skill_menu.is_showing():
		_fail("skill menu should open even when all quotas are spent")
		return
	stealth_idx = _row_index_by_id(main, YINSHEN_ID)
	shield_idx = _row_index_by_id(main, HUADI_ID)
	passive_idx = _row_index_by_id(main, SANTS_ID)
	var cloud_idx := _row_index_by_id(main, CLOUD_ID)
	if stealth_idx < 0 or shield_idx < 0 or passive_idx < 0 or cloud_idx < 0:
		_fail("spent-quota skill menu rows missing")
		return
	if str(main._skill_menu._rows[stealth_idx].detail).find("隐") < 0:
		_fail("stealth row should show 隐 N 回合, got '%s'"
			% str(main._skill_menu._rows[stealth_idx].detail))
		return
	if str(main._skill_menu._rows[shield_idx].detail) != "技能已用":
		_fail("shield row should show 技能已用, got '%s'"
			% str(main._skill_menu._rows[shield_idx].detail))
		return
	if _compact(main._skill_menu._rows[passive_idx].detail).find("未接入") >= 0:
		_fail("passive row must never show 未接入")
		return
	# 筋斗云在己方半场是「未激活」而不是额度禁用；detail 不应是「已行动/技能已用」。
	var cloud_detail := str(main._skill_menu._rows[cloud_idx].detail)
	if cloud_detail != "未激活":
		_fail("cloud row should be unaffected by quotas (未激活), got '%s'" % cloud_detail)
		return
	var toast_before := _compact(main._toast.text)
	main._skill_menu.press_skill(shield_idx)
	await create_timer(0.32).timeout
	if main._skill_targeting_active():
		_fail("spent action-skill row must not enter targeting")
		return
	if int(player.gold) != gold_after_all:
		_fail("spent action-skill row must not spend gold")
		return
	if _compact(main._toast.text) == toast_before \
		or _compact(main._toast.text).find("主动技能") < 0:
		_fail("spent action-skill row should toast quota reason, got '%s'" % main._toast.text)
		return
	if _compact(main._toast.text).find("未接入") >= 0:
		_fail("spent action-skill row must never toast 未接入")
		return

	# --- 6) 无三头六臂猴哥回归：移动后不能再攻击/放技能、绿框熄灭、技能栏「已行动」 ---
	if not flow._move._controller.select(PLAIN_ID):
		_fail("plain monkey should be selectable at start")
		return
	if not flow._move._controller.commit(PLAIN_MOVED_CELL):
		_fail("plain monkey move should succeed")
		return
	main._sync_all()
	await process_frame
	var plain_view = board.unit_view(PLAIN_ID)
	if plain_view == null:
		_fail("plain monkey view missing")
		return
	if ActionRulesScript.can_act(plain):
		_fail("plain monkey should not act again after moving")
		return
	if bool(plain_view.active) or bool(plain_view.highlighted):
		_fail("plain monkey should lose green border after moving")
		return
	if AttackRulesScript.can_start_attack(state, PLAIN_ID):
		_fail("plain monkey must not start attack after moving")
		return
	var plain_skill: Dictionary = flow.use_enhancement(PLAIN_ID, YINSHEN_ID)
	if bool(plain_skill.get("ok", false)):
		_fail("plain monkey stealth should be rejected after moving")
		return
	if str(plain_skill.get("error_code", "")) != StealthRulesScript.ERR_CANNOT_ACT:
		_fail("plain monkey stealth should return ERR_CANNOT_ACT, got '%s'"
			% str(plain_skill.get("error_code", "")))
		return
	_right_click(main, board.cell_global_rect(PLAIN_MOVED_CELL).get_center())
	await process_frame
	if not main._skill_menu.is_showing():
		_fail("plain monkey skill menu should open after moving")
		return
	if _row_index_by_id(main, SANTS_ID) >= 0:
		_fail("plain monkey must not show santou passive row")
		return
	var plain_stealth_idx := _row_index_by_id(main, YINSHEN_ID)
	if plain_stealth_idx < 0:
		_fail("plain monkey should show stealth row")
		return
	if str(main._skill_menu._rows[plain_stealth_idx].detail) != "已行动":
		_fail("plain monkey stealth row should show 已行动, got '%s'"
			% str(main._skill_menu._rows[plain_stealth_idx].detail))
		return
	main._close_skill_menu(false)
	await process_frame

	# --- 7) 下个己方回合：三类额度重置、绿框恢复、技能栏可再放耗行动技能 ---
	flow.director.end_turn()
	flow.director.end_turn()
	if str(state.active_side) != "player":
		_fail("should be back to player's turn")
		return
	main._sync_all()
	await process_frame
	if not ActionRulesScript.can_move(monkey) or not ActionRulesScript.can_attack(monkey) \
		or not ActionRulesScript.can_use_action_skill(monkey):
		_fail("all three santou quotas should reset on own turn start")
		return
	view = board.unit_view(MONKEY_ID)
	if not bool(view.active) or not bool(view.highlighted):
		_fail("santou monkey should regain green border on next own turn")
		return
	_right_click(main, board.cell_global_rect(MONKEY_MOVED_CELL).get_center())
	await process_frame
	shield_idx = _row_index_by_id(main, HUADI_ID)
	if shield_idx < 0 or str(main._skill_menu._rows[shield_idx].detail) != "":
		_fail("shield row should be available again next turn, got '%s'"
			% (str(main._skill_menu._rows[shield_idx].detail) if shield_idx >= 0 else "missing"))
		return
	main._close_skill_menu(false)
	await process_frame

	# --- 8) 七十二变复制无三头六臂形态：被动行消失、绿框熄灭、只剩锁定行 ---
	player.gold = 30
	main._sync_all()
	var transform: Dictionary = flow.director.use_enhancement(
		MONKEY3_ID, QISHIER_ID, ENEMY_ID
	)
	if not bool(transform.get("ok", false)):
		_fail("qishier into non-santou form should succeed: %s"
			% str(transform.get("error_code", "")))
		return
	await process_frame
	await process_frame
	if not monkey3.is_transformed() or str(monkey3.def_id) != "ink_blade":
		_fail("monkey3 should transform into ink_blade")
		return
	if ActionRulesScript.can_act(monkey3):
		_fail("transformed form without santou should lose remaining quotas")
		return
	var view3 = board.unit_view(MONKEY3_ID)
	if view3 == null:
		_fail("monkey3 view missing")
		return
	if bool(view3.active) or bool(view3.highlighted):
		_fail("transformed form without santou should lose green border")
		return
	_right_click(main, board.cell_global_rect(MONKEY3_CELL).get_center())
	await process_frame
	if not main._skill_menu.is_showing():
		_fail("transformed piece skill menu should open")
		return
	if _row_index_by_id(main, SANTS_ID) >= 0:
		_fail("transformed form without santou must not show passive row")
		return
	if main._skill_menu.skill_button_count() != 1:
		_fail("transformed piece should show only locked 七十二变 row, got %d"
			% main._skill_menu.skill_button_count())
		return
	if str(main._skill_menu._rows[0].detail) != "变身中 · 剩 3 回合":
		_fail("locked row detail mismatch: '%s'" % str(main._skill_menu._rows[0].detail))
		return
	main._close_skill_menu(false)

	print("main santou check: OK")
	quit(0)


func _check_initial_menu(main, monkey) -> String:
	TranslationServer.set_locale("zh_CN")
	_right_click(main, main._board.cell_global_rect(MONKEY_CELL).get_center())
	if monkey == null:
		return "monkey missing"
	if not main._skill_menu.is_showing():
		return "right-clicking santou monkey should open skill menu"
	var passive_idx := _row_index_by_id(main, SANTS_ID)
	var stealth_idx := _row_index_by_id(main, YINSHEN_ID)
	var shield_idx := _row_index_by_id(main, HUADI_ID)
	if passive_idx < 0 or stealth_idx < 0 or shield_idx < 0:
		return "skill menu should contain passive/stealth/shield rows"
	var passive_row = main._skill_menu._rows[passive_idx]
	if not bool(passive_row.passive):
		return "santou row should be passive"
	if bool(passive_row._cost_view.visible):
		return "passive row must hide the gold price tag"
	if str(passive_row.detail) != "被动":
		return "passive row detail should be 被动, got '%s'" % str(passive_row.detail)
	if str(passive_row.detail).contains("未接入"):
		return "passive row must never show 未接入"
	var entry: Dictionary = main._skill_entries.entry_by_id(SANTS_ID)
	var desc := str(entry.get("desc", ""))
	if desc == "" or desc.contains("未接入"):
		return "santou passive description missing or marked 未接入: '%s'" % desc
	var stealth_row = main._skill_menu._rows[stealth_idx]
	var shield_row = main._skill_menu._rows[shield_idx]
	if str(stealth_row.detail) != "" or str(shield_row.detail) != "":
		return "action skill rows should start available, got '%s' / '%s'" % [
			str(stealth_row.detail), str(shield_row.detail)
		]
	# 悬停被动行：描述框显示被动说明。
	passive_row.mouse_entered.emit()
	if not main._skill_menu._desc_tooltip.is_tip_showing():
		return "hovering passive row should show description tooltip"
	var tip: String = str(main._skill_menu._desc_tooltip.tip_text())
	if tip.contains("未接入") or tip == "":
		return "passive tooltip should be description, got '%s'" % tip
	main._skill_menu.press_skill(passive_idx)
	return ""


func _row_index_by_id(main, skill_id: String) -> int:
	for i in main._skill_menu.skill_button_count():
		if i < main._skill_menu._rows.size() \
			and str(main._skill_menu._rows[i].skill_id) == skill_id:
			return i
	return -1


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
		EnhancementRulesScript.apply_traits(unit, unit.enhancements, config.abilities)
	if not state.board.place(unit_id, cell):
		_fail("failed to place %s at %s" % [unit_id, str(cell)])
		return null
	state.get_player(side).add_unit(unit)
	main._sync_all()
	return unit


func _right_click(main, position: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = true
	event.position = position
	event.global_position = position
	main._input(event)


func _compact(text: String) -> String:
	return str(text).replace(" ", "")


func _wait_until(predicate: Callable, timeout := 2.0) -> bool:
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < int(timeout * 1000.0):
		if bool(predicate.call()):
			return true
		await process_frame
	return bool(predicate.call())


func _fail(message: String) -> void:
	push_error("main santou check FAIL: " + message)
	print("main santou check FAIL: " + message)
	quit(1)
