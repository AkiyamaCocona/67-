extends SceneTree

## Headless check: 3★ 保安「安检」1×5 / 每格 60（满 300）+ 连续截断 + 按星文案/预览/渲染/info
## 与主场景接入（2026-12-28；纯表现层，无新命令/快照字段/隐藏信息）。
## 覆盖：
## - 技能栏/介绍框按星文案：2★ 含 1×3 / 每格 30（desc）；3★ 含 1×5 / 每格 60（desc_star3）；1★ 无；
## - 3★ 选点预览：空旷行连续 1×5；1,3,5 空 2,4 占 → 1×1 不分散；中格 1 不跨到 3；第二格被占即停；
## - 3★ 真实提交（GUI 选点）：1×5 墙 cells 5 / hp=max_hp=300；墙视图 5 格、HP 文本 300、分色不变；
## - 3★ 墙悬停 info：300 / 300 + 「每格 60 点生命」+ 三句硬文案 + 共用血池；
## - 移动：己方穿墙不可停（3★ 墙）；敌方被挡/不可停；
## - 受击/摧毁：120 伤 → 180（未满血红字）；再 300 伤 → 存活 180 实扣 → 摧毁级联；视图消失、格恢复；
## - 连续截断真实生成：第二格被占 → 3★ 1×3 / 180（每格仍 60，不跨格分散）。
## 用法：godot --headless --path . -s tests/integration/main_anjian_star3_check.gd

const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const AnjianWallRulesScript := preload("res://core/rules/anjian_wall_rules.gd")
const PieceInfoBuilder := preload("res://scripts/ui/piece_info_builder.gd")
const WallArt := preload("res://scripts/art/wall_art.gd")

const SCREEN := Vector2(1600, 1000)
const ABILITY_ID := "bao_an_anjian"
const BAO3_ID := "p_bao3_star3_check"
const BAO2_ID := "p_bao2_star3_check"
const MOVER_ID := "p_mover_star3_check"
const E_MOVE_ID := "e_move_star3_check"
const E_ATK1_ID := "e_atk1_star3_check"
const E_ATK2_ID := "e_atk2_star3_check"
const BAO3_CELL := Vector2i(1, 5)
const BAO2_CELL := Vector2i(0, 5)
const MOVER_CELL := Vector2i(3, 3)
const MOVED_TO := Vector2i(3, 5)
const E_MOVE_CELL := Vector2i(5, 3)
const E_ATK1_CELL := Vector2i(2, 3)
const E_ATK2_CELL := Vector2i(4, 3)
const CAST_CENTER := Vector2i(3, 4)
const WALL_CELLS := [
	Vector2i(1, 4), Vector2i(2, 4), Vector2i(3, 4), Vector2i(4, 4), Vector2i(5, 4)
]

var _main = null
var _flow = null
var _board = null
var _state = null
var _config = null


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	var host := Control.new()
	host.size = SCREEN
	root.add_child(host)
	_main = load("res://scripts/main.gd").new()
	_main.size = SCREEN
	host.add_child(_main)
	await process_frame
	await process_frame
	if not is_instance_valid(_main._local_turn_flow) or not is_instance_valid(_main._board):
		_fail("main did not build local turn flow / board")
		return
	_flow = _main._local_turn_flow
	_board = _main._board
	_state = _flow.director.state
	_config = _main.get_node_or_null("/root/ConfigDB")
	if _state == null or _config == null:
		_fail("missing state / ConfigDB")
		return
	TranslationServer.set_locale("zh_CN")
	if _main._wall_presentation == null or _main._wall_info_tip == null:
		_fail("main must wire wall presentation and wall info tip")
		return

	var bao3 = _add_unit("player", BAO3_ID, "bao_an", BAO3_CELL, 3)
	var bao2 = _add_unit("player", BAO2_ID, "bao_an", BAO2_CELL, 2)
	_add_unit("player", MOVER_ID, "ink_blade", MOVER_CELL, 1)
	_add_unit("enemy", E_MOVE_ID, "ink_blade", E_MOVE_CELL, 1)
	_add_unit("enemy", E_ATK1_ID, "ink_blade", E_ATK1_CELL, 1)
	_add_unit("enemy", E_ATK2_ID, "ink_blade", E_ATK2_CELL, 1)
	_state.find_unit(E_ATK1_ID).atk = 120
	_state.find_unit(E_ATK2_ID).atk = 300
	_state.get_player("player").gold = 50
	_main._sync_all()
	await process_frame

	if not _check_descriptions_by_star(bao3, bao2):
		return
	if not await _check_ui_select_preview_and_cast_1x5():
		return
	if not await _check_wall_hover_info_300():
		return
	if not await _check_ally_pass_through():
		return
	if not await _check_enemy_blocked_and_destroy():
		return
	if not await _check_real_truncation_1x3_per_cell_60():
		return
	print("main anjian star3 check: OK")
	quit(0)


func _add_unit(side: String, unit_id: String, piece_id: String, cell: Vector2i, star: int):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, piece_id, _config.get_piece(piece_id), side, cell, star)
	unit.entered_board_this_turn = false
	unit.summoned_this_turn = false
	unit.has_acted_this_turn = false
	unit.entry_seq = _state.next_entry_seq()
	if not _state.board.place(unit_id, cell):
		_fail("failed to place %s at %s" % [unit_id, str(cell)])
		return null
	_state.get_player(side).add_unit(unit)
	return unit


func _check_descriptions_by_star(bao3, bao2) -> bool:
	var desc2 := str(TranslationServer.translate("ability.bao_an_anjian.desc"))
	var desc3 := str(TranslationServer.translate("ability.bao_an_anjian.desc_star3"))
	if desc2 == "ability.bao_an_anjian.desc" or desc3 == "ability.bao_an_anjian.desc_star3" \
			or desc2 == desc3:
		_fail("star-specific zh_CN descriptions are missing or identical")
		return false
	var e3 = _find_entry(_main._skill_entries.piece_skill_entries(bao3), ABILITY_ID)
	var e2 = _find_entry(_main._skill_entries.piece_skill_entries(bao2), ABILITY_ID)
	if e3 == null or e2 == null:
		_fail("2★/3★ bao_an should both expose 安检 skill entries")
		return false
	var d3 := str(e3.get("desc", ""))
	var d2 := str(e2.get("desc", ""))
	if d3 != desc3 or not d3.contains("1×5") or not d3.contains("60") or d3.contains("未接入"):
		_fail("3★ skill desc should be desc_star3 with 1x5/60: '%s'" % d3)
		return false
	if d2 != desc2 or not d2.contains("1×3") or not d2.contains("30"):
		_fail("2★ skill desc should keep 1x3/30 text: '%s'" % d2)
		return false
	var info3: Dictionary = PieceInfoBuilder.resolve(
		_config, _state, {"kind": "board", "unit_id": BAO3_ID}, "player"
	)
	var info2: Dictionary = PieceInfoBuilder.resolve(
		_config, _state, {"kind": "board", "unit_id": BAO2_ID}, "player"
	)
	if str(info3.get("skill_title", "")) != "安检" \
			or str(info3.get("skill_desc", "")) != desc3:
		_fail("3★ intro skill section should use desc_star3")
		return false
	if str(info2.get("skill_title", "")) != "安检" \
			or str(info2.get("skill_desc", "")) != desc2:
		_fail("2★ intro skill section should keep base desc")
		return false
	if not str(info3.get("skill_desc", "")).contains("1×5") \
			or not str(info2.get("skill_desc", "")).contains("1×3"):
		_fail("intro descriptions should keep star-specific wall shape text")
		return false
	return true


func _check_ui_select_preview_and_cast_1x5() -> bool:
	_right_click(_board.cell_global_rect(BAO3_CELL).get_center())
	await process_frame
	if not _main._skill_menu.is_showing():
		_fail("right-clicking 3★ bao_an should open the skill menu")
		return false
	var idx := -1
	for i in _main._skill_menu._rows.size():
		if str(_main._skill_menu._rows[i].skill_name) == "安检":
			idx = i
			break
	if idx < 0:
		_fail("3★ skill menu should contain 安检 row")
		return false
	if _main._skill_menu.skill_cost_at(idx) != 1:
		_fail("3★ 安检 row should still cost 1 gold")
		return false
	var opened = _main._skill_entries.entry_by_id(ABILITY_ID)
	if not str(opened.get("desc", "")).contains("1×5"):
		_fail("opened 3★ skill entry should carry desc_star3 (1x5)")
		return false
	_main._skill_menu.press_skill(idx)
	await create_timer(0.32).timeout
	await process_frame
	if not _main._skill_targeting_active() or not _main._wall_target_gesture.is_active():
		_fail("picking 3★ 安检 row should enter wall selection")
		return false
	var gesture = _main._wall_target_gesture
	if gesture.caster_star() != 3:
		_fail("wall selection should read caster star 3, got %d" % gesture.caster_star())
		return false
	if str(_main._targeting_focus._prompt.text) != "请选择一个空格":
		_fail("3★ selection prompt should still read 请选择一个空格")
		return false

	# 空旷行：3★ 连续 1×5 预览。
	gesture._update_hover(CAST_CENTER)
	if gesture.preview_cells() != WALL_CELLS:
		_fail("3★ empty row preview should be 1x5, got %s" % str(gesture.preview_cells()))
		return false
	# 1,3,5 空 / 2,4 占：只预览中格 1×1（不分散）。
	_state.board.place("blk_scatter_l", Vector2i(2, 4))
	_state.board.place("blk_scatter_r", Vector2i(4, 4))
	gesture._update_hover(CAST_CENTER)
	if gesture.preview_cells() != [Vector2i(3, 4)]:
		_fail("3★ blocked neighbors should preview 1x1 (no scatter), got %s" % str(gesture.preview_cells()))
		return false
	_state.board.remove_at(Vector2i(2, 4))
	_state.board.remove_at(Vector2i(4, 4))
	# 第二格被占即停：左/右各取 1 格（1×3），不跨格。
	_state.board.place("blk_far_l", Vector2i(1, 4))
	_state.board.place("blk_far_r", Vector2i(5, 4))
	gesture._update_hover(CAST_CENTER)
	var truncated: Array = gesture.preview_cells()
	if truncated != [Vector2i(2, 4), Vector2i(3, 4), Vector2i(4, 4)]:
		_fail("3★ second-cell blocker should preview 1x3, got %s" % str(truncated))
		return false
	if truncated.has(Vector2i(0, 4)) or truncated.has(Vector2i(6, 4)):
		_fail("3★ preview must never cross an occupied cell")
		return false
	_state.board.remove_at(Vector2i(1, 4))
	_state.board.remove_at(Vector2i(5, 4))
	gesture._update_hover(CAST_CENTER)
	if gesture.preview_cells() != WALL_CELLS:
		_fail("preview should recover to 1x5 after blockers removed")
		return false

	# 选点提交 → 扣 1 金 + 行动 + 1×5 墙（300）。
	var gold_before: int = int(_state.get_player("player").gold)
	if not gesture.select_at(_board.cell_global_center(CAST_CENTER)):
		_fail("3★ click on legal center should submit wall placement")
		return false
	if not _main._combat_visuals.is_busy() or not _board.is_locked():
		_fail("3★ wall spawn presentation should lock input")
		return false
	if not await _wait_until(func() -> bool: return not _main._combat_visuals.is_busy(), 3.0):
		_fail("3★ wall spawn presentation should finish within timeout")
		return false
	await process_frame
	if int(_state.get_player("player").gold) != gold_before - 1:
		_fail("3★ 安检 should cost 1 gold")
		return false
	if not bool(_state.find_unit(BAO3_ID).has_acted_this_turn):
		_fail("3★ 安检 should consume caster action")
		return false
	var walls: Array = _state.board.all_walls()
	if walls.size() != 1:
		_fail("expected one 3★ wall, got %d" % walls.size())
		return false
	var wall: Dictionary = walls[0]
	if wall.get("cells", []) != WALL_CELLS:
		_fail("3★ wall cells should be continuous 1x5, got %s" % str(wall.get("cells", [])))
		return false
	if int(wall.get("hp", 0)) != 300 or int(wall.get("max_hp", 0)) != 300:
		_fail("3★ 1x5 wall hp/max_hp should be 300, got %d/%d" % [
			int(wall.get("hp", 0)), int(wall.get("max_hp", 0))
		])
		return false
	if _state.wall_events.size() != 1:
		_fail("3★ wall spawn event missing")
		return false
	var spawn: Dictionary = _state.wall_events[0]
	if str(spawn.get("type", "")) != "spawn" or int(spawn.get("hp", 0)) != 300 \
			or int(spawn.get("max_hp", 0)) != 300:
		_fail("3★ spawn event should carry hp/max_hp 300: %s" % str(spawn))
		return false
	var view = _board.wall_view("wall_1")
	if not is_instance_valid(view):
		_fail("3★ wall view missing")
		return false
	if view.cells != WALL_CELLS or view.hp != 300 or view.max_hp != 300:
		_fail("3★ wall view state mismatch: cells=%d hp=%d/%d" % [
			view.cells.size(), view.hp, view.max_hp
		])
		return false
	if int(view.current_params()["cell_count"]) != 5 or bool(view.get("enemy")):
		_fail("3★ wall view should be 5 cells and friendly-colored under player view")
		return false
	var expected_block: Rect2 = WallArt.block_rect(_cell_local_rects(WALL_CELLS))
	if view.position.distance_to(expected_block.position) > 0.5 \
			or view.size.distance_to(expected_block.size) > 0.5:
		_fail("3★ wall view geometry should cover 5 cells: %s vs %s" % [
			str(view.size), str(expected_block.size)
		])
		return false
	var hp_layout: Dictionary = WallArt.hp_text_layout(
		_main._kai_font, 300, 300, Rect2(Vector2.ZERO, view.size)
	)
	if str(hp_layout["text"]) != "300" or hp_layout["color"] != WallArt.HP_FULL:
		_fail("3★ wall HP text layout should show full white 300: %s" % str(hp_layout))
		return false
	return true


func _check_wall_hover_info_300() -> bool:
	var tile = _board._tiles[WALL_CELLS[0].y * 8 + WALL_CELLS[0].x]
	tile.mouse_entered.emit()
	await process_frame
	if not _main._wall_info_tip.is_showing():
		_fail("hovering 3★ wall should show wall info tip")
		return false
	var info: Dictionary = _main._wall_info_tip.current_info()
	if str(info.get("title", "")) != "安检墙" or str(info.get("hp_text", "")) != "300 / 300":
		_fail("3★ wall info should read 安检墙 / 300 / 300, got %s / %s" % [
			str(info.get("title", "")), str(info.get("hp_text", ""))
		])
		return false
	if int(info.get("per_cell", 0)) != 60 \
			or not str(info.get("per_cell_text", "")).contains("每格 60 点生命"):
		_fail("3★ wall info should show dynamic per-cell 60, got %s '%s'" % [
			str(info.get("per_cell", "")), str(info.get("per_cell_text", ""))
		])
		return false
	var desc := str(info.get("desc", ""))
	for phrase in ["只能被敌方普通攻击伤害", "技能不能选墙", "己方无法攻击", "整面墙共用一个血池"]:
		if not desc.contains(phrase):
			_fail("3★ wall info desc missing '%s': '%s'" % [phrase, desc])
			return false
	if str(info.get("owner", "")) != "己方":
		_fail("3★ player wall owner label should be 己方")
		return false
	var layout: Dictionary = _main._wall_info_tip.current_layout()
	if str(layout.get("per_cell_text", "")) != "每格 60 点生命":
		_fail("3★ wall info layout should place the per-cell line")
		return false
	tile.mouse_exited.emit()
	await create_timer(0.14).timeout
	if _main._wall_info_tip.is_showing():
		_fail("3★ wall info tip should hide after leaving")
		return false
	return true


func _check_ally_pass_through() -> bool:
	var result: Dictionary = _flow.director.move_unit(MOVER_ID, MOVED_TO)
	if not bool(result.get("ok", false)):
		_fail("ally should pass through 3★ wall to a free cell: %s" % str(result.get("error_code", "")))
		return false
	var mover = _state.find_unit(MOVER_ID)
	if mover == null or mover.pos != MOVED_TO:
		_fail("ally mover should land at %s" % str(MOVED_TO))
		return false
	_main._sync_all()
	await process_frame
	return true


func _check_enemy_blocked_and_destroy() -> bool:
	var end_result: Dictionary = _flow.director.end_turn()
	if not bool(end_result.get("ok", false)) or str(_state.active_side) != "enemy":
		_fail("end_turn should switch to enemy")
		return false
	await process_frame
	_main._sync_all()
	await process_frame
	var move_result: Dictionary = _flow.director.move_unit(E_MOVE_ID, Vector2i(5, 5))
	if bool(move_result.get("ok", false)):
		_fail("enemy unit must not pass through the 3★ wall")
		return false
	if _state.find_unit(E_MOVE_ID).pos != E_MOVE_CELL:
		_fail("blocked enemy mover must stay at %s" % str(E_MOVE_CELL))
		return false
	if bool(_flow.director.move_unit(E_MOVE_ID, Vector2i(5, 4)).get("ok", false)):
		_fail("no enemy unit may stop on a wall cell")
		return false

	# 3★ 墙受击：120 伤 → 300→180（未满血红字）；再 300 伤 → 实际扣 180 → 摧毁。
	var hit1: Dictionary = _flow.attack_wall(E_ATK1_ID, "wall_1", Vector2i(2, 4))
	if not bool(hit1.get("ok", false)) or int(hit1.get("damage", 0)) != 120 \
			or int(hit1.get("hp", 0)) != 180 or bool(hit1.get("destroyed", true)):
		_fail("first hit on 3★ wall mismatch: %s" % str(hit1))
		return false
	_main._sync_all()
	if not _main._combat_visuals.is_busy() or not _board.is_locked():
		_fail("3★ wall damage should lock input")
		return false
	var view = _board.wall_view("wall_1")
	if not is_instance_valid(view) or view.hp != 300:
		_fail("3★ wall view hp should wait for the hit frame")
		return false
	if not await _wait_until(func() -> bool: return not _main._combat_visuals.is_busy(), 3.0):
		_fail("3★ wall damage presentation should finish")
		return false
	await process_frame
	if view.hp != 180 or int(view.current_params()["hp"]) != 180:
		_fail("3★ wall view hp should become 180 after hit, got %d" % view.hp)
		return false
	if WallArt.hp_color(view.hp, view.max_hp) != WallArt.HP_HURT:
		_fail("damaged 3★ wall hp text should use hurt red")
		return false
	if _state.wall_events.size() != 2:
		_fail("3★ damaged event should append (size=%d)" % _state.wall_events.size())
		return false

	var hit2: Dictionary = _flow.attack_wall(E_ATK2_ID, "wall_1", Vector2i(4, 4))
	if not bool(hit2.get("ok", false)) or not bool(hit2.get("destroyed", false)):
		_fail("second hit should destroy the 3★ wall: %s" % str(hit2))
		return false
	if int(hit2.get("damage", 0)) != 180 or int(hit2.get("hp", 0)) != 0:
		_fail("3★ wall destroy should clamp damage to remaining 180: %s" % str(hit2))
		return false
	if _state.wall_events.size() != 4 or int(_state.wall_seq) != 4:
		_fail("3★ wall destroy should append damaged + destroyed (size=%d seq=%d)" % [
			_state.wall_events.size(), int(_state.wall_seq)
		])
		return false
	var destroyed_event: Dictionary = _state.wall_events[3]
	if str(destroyed_event.get("type", "")) != "destroyed" \
			or (destroyed_event.get("cells", []) as Array).size() != 5:
		_fail("3★ destroyed event should carry all 5 cells")
		return false
	if not _state.board.all_walls().is_empty():
		_fail("destroyed 3★ wall should leave board walls empty")
		return false
	_main._sync_all()
	if not _main._combat_visuals.is_busy() or not _board.is_locked():
		_fail("3★ wall destroy presentation should lock input")
		return false
	if not await _wait_until(func() -> bool: return not _main._combat_visuals.is_busy(), 4.0):
		_fail("3★ wall destroy presentation should finish")
		return false
	await process_frame
	if is_instance_valid(_board.wall_view("wall_1")) or _board.wall_view_count() != 0:
		_fail("3★ wall view should be released after destroy animation")
		return false
	for cell in WALL_CELLS:
		if _state.board.is_occupied(cell):
			_fail("3★ wall cell %s should be free after destruction" % str(cell))
			return false
	if _main._wall_presentation._consumed != 4:
		_fail("3★ wall presentation should consume 4 events, got %d" % _main._wall_presentation._consumed)
		return false
	if _board.is_locked():
		_fail("board should unlock after 3★ wall destroy animation")
		return false
	return true


func _check_real_truncation_1x3_per_cell_60() -> bool:
	var end_enemy: Dictionary = _flow.director.end_turn()
	if not bool(end_enemy.get("ok", false)) or str(_state.active_side) != "player":
		_fail("end_turn should return to player")
		return false
	await process_frame
	# 第二格被占（1,4 与 5,4）：真实施放应生成连续 1×3 = 180（每格仍 60），不跨格分散。
	_add_unit("enemy", "e_trunc_left_star3", "ink_blade", Vector2i(1, 4), 1)
	_add_unit("enemy", "e_trunc_right_star3", "ink_blade", Vector2i(5, 4), 1)
	_state.get_player("player").gold = 50
	_main._sync_all()
	await process_frame
	var result: Dictionary = _flow.use_ability(BAO3_ID, ABILITY_ID, "", CAST_CENTER)
	if not bool(result.get("ok", false)):
		_fail("3★ truncated cast should succeed: %s" % str(result.get("error_code", "")))
		return false
	var new_id := str(result.get("wall_id", ""))
	var walls: Array = _state.board.all_walls()
	if walls.size() != 1:
		_fail("expected one truncated 3★ wall, got %d" % walls.size())
		return false
	var wall: Dictionary = walls[0]
	var expected_cells := [Vector2i(2, 4), Vector2i(3, 4), Vector2i(4, 4)]
	if wall.get("cells", []) != expected_cells:
		_fail("truncated 3★ wall should be continuous 1x3 [2..4], got %s" % str(wall.get("cells", [])))
		return false
	if int(wall.get("hp", 0)) != 180 or int(wall.get("max_hp", 0)) != 180:
		_fail("truncated 3★ 1x3 wall should be 180 (60 per cell), got %d/%d" % [
			int(wall.get("hp", 0)), int(wall.get("max_hp", 0))
		])
		return false
	if str(new_id) != "wall_2":
		_fail("second 3★ wall should be wall_2, got '%s'" % new_id)
		return false
	_main._sync_all()
	if not await _wait_until(func() -> bool: return not _main._combat_visuals.is_busy(), 3.0):
		_fail("second 3★ wall spawn presentation should finish")
		return false
	await process_frame
	var view = _board.wall_view(new_id)
	if not is_instance_valid(view) or view.cells.size() != 3 or view.hp != 180 \
			or view.max_hp != 180:
		_fail("truncated 3★ wall view should be 3 cells / 180")
		return false
	# 悬停 info 按墙自身数据仍显示每格 60。
	var tile = _board._tiles[Vector2i(2, 4).y * 8 + Vector2i(2, 4).x]
	tile.mouse_entered.emit()
	await process_frame
	if not _main._wall_info_tip.is_showing():
		_fail("hovering truncated 3★ wall should show info tip")
		return false
	var info: Dictionary = _main._wall_info_tip.current_info()
	if str(info.get("hp_text", "")) != "180 / 180" \
			or not str(info.get("per_cell_text", "")).contains("每格 60 点生命"):
		_fail("truncated 3★ wall info should read 180 / 180 + 每格 60, got %s / %s" % [
			str(info.get("hp_text", "")), str(info.get("per_cell_text", ""))
		])
		return false
	tile.mouse_exited.emit()
	await create_timer(0.14).timeout
	return true


func _cell_local_rects(cells: Array) -> Array:
	var rects: Array = []
	for cell in cells:
		rects.append(_board.cell_local_rect(cell))
	return rects


func _find_entry(entries: Array, entry_id: String):
	for entry in entries:
		if typeof(entry) == TYPE_DICTIONARY and str(entry.get("id", "")) == entry_id:
			return entry
	return null


func _right_click(position: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = true
	event.position = position
	event.global_position = position
	_main._input(event)


func _wait_until(predicate: Callable, timeout := 2.0) -> bool:
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < int(timeout * 1000.0):
		if bool(predicate.call()):
			return true
		await process_frame
	return bool(predicate.call())


func _fail(message: String) -> void:
	push_error("main anjian star3 check FAIL: " + message)
	print("main anjian star3 check FAIL: " + message)
	quit(1)
