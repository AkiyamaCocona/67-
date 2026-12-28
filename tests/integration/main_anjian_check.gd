extends SceneTree

## Headless check: 保安 2★/3★ 主动技能「安检」+ 安检墙 表现层与主场景接入（2026-12-28）。
## 覆盖（纯表现层；无新命令/快照字段，全走公开状态/事件）：
## - 1★ 保安无安检（技能栏/介绍框），2★ 有「安检」+ zh_CN 描述；
## - 2★ 选点/真实施放（LocalTurnFlow.use_ability 带 target_cell）：扣 1 金 + 行动、1×3 墙 hp 90、
##   墙视图/层级 878/挂棋盘 Walls 层、spawn 表现入队并全锁输入（设置例外）、1s 超时后解锁；
## - 180° 只翻格位：视图位置随显示格变化、不旋转/不镜像；
## - 墙悬停介绍栏：标题/当前 hp / max_hp/三句硬性说明；敌方回合也显示；离开收起；
## - 己方（含队友）无法攻击墙；敌方按格判射程（射程外拒、射程内命中帧 HP 更新/红闪/飘字）、
##   攻击墙不改写任何单位事件数组；风怒/单位联动不触发由 core 单测覆盖；
## - 移动：己方 BFS 可穿墙不可停；敌方 BFS 被挡且不可停；
## - 三合 2★→3★：墙 owner_id 转挂新 3★、墙不消失；新 3★ 墙存活时不可再放（下一己方回合「墙未毁」）；
## - 击毁：整墙移除、格恢复可用、视图销毁动画结束后释放；墙毁后 3★ 可再放；
## - 重赛 / reset：清空墙视图与消费游标；旧 format 30 快照无墙无事件不播（单测另覆盖）。
## 用法：godot --headless --path . -s tests/integration/main_anjian_check.gd

const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const MergeRulesScript := preload("res://core/rules/merge_rules.gd")
const AnjianWallRulesScript := preload("res://core/rules/anjian_wall_rules.gd")
const PieceInfoBuilder := preload("res://scripts/ui/piece_info_builder.gd")
const WallArt := preload("res://scripts/art/wall_art.gd")
const WallInfoTip := preload("res://scripts/ui/wall_info_tip.gd")
const UiLayers := preload("res://scripts/ui/ui_layers.gd")

const SCREEN := Vector2(1600, 1000)
const ABILITY_ID := "bao_an_anjian"
const BAO_A_ID := "p_bao_a_anjian_check"
const BAO_1_ID := "p_bao1_anjian_check"
const MOVER_ID := "p_mover_anjian_check"
const BAO_B_ID := "p_bao_b_anjian_check"
const BAO_C_ID := "p_bao_c_anjian_check"
const E_MOVE_ID := "e_move_anjian_check"
const E_ATTACK_ID := "e_attack_anjian_check"
const E_DESTROY_ID := "e_destroy_anjian_check"
const BAO_A_CELL := Vector2i(1, 5)
const BAO_1_CELL := Vector2i(0, 5)
const MOVER_START := Vector2i(4, 3)
const MOVER_END := Vector2i(4, 5)
const BAO_B_CELL := Vector2i(5, 5)
const BAO_C_CELL := Vector2i(6, 5)
const E_MOVE_CELL := Vector2i(3, 3)
const E_ATTACK_CELL := Vector2i(2, 5)
const E_DESTROY_CELL := Vector2i(5, 4)
const DEPLOY_CELL := Vector2i(5, 6)
const CAST_CENTER := Vector2i(3, 4)
const WALL_CELLS := [Vector2i(2, 4), Vector2i(3, 4), Vector2i(4, 4)]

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

	var bao_a = _add_unit("player", BAO_A_ID, "bao_an", BAO_A_CELL, 2)
	var bao_1 = _add_unit("player", BAO_1_ID, "bao_an", BAO_1_CELL, 1)
	var mover = _add_unit("player", MOVER_ID, "ink_blade", MOVER_START, 1)
	_add_unit("player", BAO_B_ID, "bao_an", BAO_B_CELL, 2)
	_add_unit("player", BAO_C_ID, "bao_an", BAO_C_CELL, 2)
	var e_move = _add_unit("enemy", E_MOVE_ID, "ink_blade", E_MOVE_CELL, 1)
	_add_unit("enemy", E_ATTACK_ID, "ink_blade", E_ATTACK_CELL, 1)
	var e_destroy = _add_unit("enemy", E_DESTROY_ID, "ink_blade", E_DESTROY_CELL, 1)
	var e_destroy_unit = _state.find_unit(E_DESTROY_ID)
	e_destroy_unit.atk = 100
	_state.get_player("player").gold = 50
	_main._sync_all()
	await process_frame

	if not await _check_ui_differs_by_star(bao_1, bao_a):
		return
	if not await _check_cast_creates_wall_and_view():
		return
	if not await _check_flip_only_moves_cells():
		return
	if not await _check_wall_hover_tip():
		return
	if not await _check_friendly_attack_rejected():
		return
	if not _check_ally_pass_through():
		return
	var new3 = await _check_merge_rebinds_owner_and_blocks_cast()
	if new3 == null:
		return
	if not await _check_enemy_blocked_move_and_attack():
		return
	if not await _check_new_three_star_unlock_and_destroy(new3):
		return
	if not await _check_rematch_clears_walls(new3):
		return
	print("main anjian check: OK")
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


func _check_ui_differs_by_star(bao_1, bao_a) -> bool:
	var entries_1: Array = _main._skill_entries.piece_skill_entries(bao_1)
	var entries_2: Array = _main._skill_entries.piece_skill_entries(bao_a)
	if _find_entry(entries_1, ABILITY_ID) != null:
		_fail("1★ bao_an must not have 安检 in the skill bar")
		return false
	var row2 = _find_entry(entries_2, ABILITY_ID)
	if row2 == null:
		_fail("2★ bao_an should expose 安检 in the skill bar")
		return false
	if str(row2.get("kind", "")) != "wall" or int(row2.get("cost", 0)) != 1:
		_fail("安检 row must be kind=wall cost=1: %s" % str(row2))
		return false
	if str(row2.get("name", "")) != "安检":
		_fail("安检 row name should be 安检, got '%s'" % str(row2.get("name", "")))
		return false
	if not bool(row2.get("available", false)):
		_fail("2★ bao_an should be castable at turn start: detail=%s" % str(row2.get("detail", "")))
		return false
	if str(row2.get("desc", "")).contains("未接入"):
		_fail("安检 must never show 未接入")
		return false
	var info_1: Dictionary = PieceInfoBuilder.resolve(
		_config, _state, {"kind": "board", "unit_id": BAO_1_ID}, "player"
	)
	var info_2: Dictionary = PieceInfoBuilder.resolve(
		_config, _state, {"kind": "board", "unit_id": BAO_A_ID}, "player"
	)
	if str(info_1.get("skill_title", "x")) != "":
		_fail("1★ bao_an intro must not show 安检 skill title, got '%s'" % str(info_1.get("skill_title", "")))
		return false
	if str(info_2.get("skill_title", "")) != "安检":
		_fail("2★ bao_an intro skill title should be 安检, got '%s'" % str(info_2.get("skill_title", "")))
		return false
	if not str(info_2.get("skill_desc", "")).contains("4C"):
		_fail("2★ bao_an intro description should carry zh_CN desc")
		return false
	# 右键 1★ 不开技能栏；右键 2★ 开且仅一行「安检」。
	_right_click(_board.cell_global_rect(BAO_1_CELL).get_center())
	await process_frame
	if _main._skill_menu.is_showing():
		_fail("right-clicking 1★ bao_an must not open skill menu")
		return false
	return true


func _check_cast_creates_wall_and_view() -> bool:
	_right_click(_board.cell_global_rect(BAO_A_CELL).get_center())
	await process_frame
	if not _main._skill_menu.is_showing():
		_fail("right-clicking 2★ bao_an should open skill menu")
		return false
	if _main._skill_menu.skill_button_count() != 1:
		_fail("2★ bao_an skill menu should show 1 row, got %d" % _main._skill_menu.skill_button_count())
		return false
	var idx := _skill_index("安检")
	if idx < 0:
		_fail("skill menu row should be 安检")
		return false
	if _main._skill_menu.skill_cost_at(idx) != 1:
		_fail("安检 row should cost 1 gold")
		return false
	_main._close_skill_menu(false)
	await process_frame

	var gold_before: int = int(_state.get_player("player").gold)
	var result: Dictionary = _flow.use_ability(BAO_A_ID, ABILITY_ID, "", CAST_CENTER)
	if not bool(result.get("ok", false)):
		_fail("use_ability(安检) should succeed: %s" % str(result.get("error_code", "")))
		return false
	_main._sync_all()
	if int(_state.get_player("player").gold) != gold_before - 1:
		_fail("安检 should cost 1 gold")
		return false
	var bao_a = _state.find_unit(BAO_A_ID)
	if bao_a == null or not bool(bao_a.has_acted_this_turn):
		_fail("安检 should consume the caster's action")
		return false
	if _state.wall_events.size() != 1 or int(_state.wall_seq) != 1:
		_fail("expected one cumulative spawn event, got size=%d seq=%d" % [
			_state.wall_events.size(), int(_state.wall_seq)
		])
		return false
	var spawn_event: Dictionary = _state.wall_events[0]
	if str(spawn_event.get("type", "")) != "spawn" or int(spawn_event.get("hp", 0)) != 90 \
			or int(spawn_event.get("max_hp", 0)) != 90:
		_fail("spawn event mismatch: %s" % str(spawn_event))
		return false
	var walls: Array = _state.board.all_walls()
	if walls.size() != 1:
		_fail("board should hold exactly one wall, got %d" % walls.size())
		return false
	var wall: Dictionary = walls[0]
	if wall.get("cells", []) != WALL_CELLS or int(wall.get("hp", 0)) != 90 \
			or str(wall.get("owner_side", "")) != "player":
		_fail("wall state mismatch: %s" % str(wall))
		return false
	# 表现队列全锁输入（设置/ESC 例外），生成动画播完后解锁。
	if not _main._combat_visuals.is_busy() or not _board.is_locked():
		_fail("wall spawn should lock input via combat presentation queue")
		return false
	if _main._guards.can_place_now():
		_fail("can_place_now must be false while wall spawn plays")
		return false
	_main._open_settings()
	await process_frame
	if not _main._settings.is_open():
		_fail("settings must stay openable during wall presentation lock")
		return false
	_main._settings.close()
	await process_frame
	if not await _wait_until(func() -> bool: return not _main._combat_visuals.is_busy(), 3.0):
		_fail("wall spawn presentation should finish within timeout")
		return false
	await process_frame
	if _board.is_locked():
		_fail("board should unlock after wall spawn animation")
		return false
	if _main._wall_presentation._consumed != 1:
		_fail("wall presentation should consume exactly the spawn event")
		return false
	# 视图：挂在棋盘 Walls 层、z = 878、几何取自实际 3 格。
	var view = _board.wall_view("wall_1")
	if not is_instance_valid(view):
		_fail("wall view should exist after spawn")
		return false
	if _board.wall_view_count() != 1:
		_fail("expected 1 wall view, got %d" % _board.wall_view_count())
		return false
	if _board._wall_layer == null or _board._wall_layer.get_parent() != _board \
			or str(_board._wall_layer.name) != "Walls":
		_fail("Walls layer must be parented under the board")
		return false
	if _board._wall_layer.z_index != WallArt.Z_LAYER or WallArt.Z_LAYER != 878:
		_fail("wall layer z should be 878 (above 875, below 880/879)")
		return false
	if _board._wall_layer.z_index >= 880 or _board._wall_layer.z_index <= 875:
		_fail("wall layer z must sit between ground treasures and units")
		return false
	if view.cells != WALL_CELLS or view.hp != 90 or view.max_hp != 90:
		_fail("wall view state mismatch: %s hp=%d" % [str(view.cells), view.hp])
		return false
	var expected_block: Rect2 = WallArt.block_rect(_cell_local_rects(WALL_CELLS))
	if view.position.distance_to(expected_block.position) > 0.5 \
			or view.size.distance_to(expected_block.size) > 0.5:
		_fail("wall view geometry should cover actual cells: got %s,%s expected %s" % [
			str(view.position), str(view.size), str(expected_block)
		])
		return false
	if view.mouse_filter != Control.MOUSE_FILTER_IGNORE:
		_fail("wall view must not intercept input")
		return false
	if bool(view.enemy):
		_fail("player wall on player view should render the friendly gold frame")
		return false
	if str(view.phase) != "active":
		_fail("wall view should settle in active phase, got %s" % str(view.phase))
		return false
	return true


func _check_flip_only_moves_cells() -> bool:
	var view = _board.wall_view("wall_1")
	_board.set_board_flip(true)
	var expected_block: Rect2 = WallArt.block_rect(_cell_local_rects(WALL_CELLS))
	if view.position.distance_to(expected_block.position) > 0.5 \
			or view.size.distance_to(expected_block.size) > 0.5:
		_fail("flipped wall view should follow mirrored display cells")
		return false
	if view.rotation != 0.0 or view.scale != Vector2.ONE:
		_fail("wall view/text must never rotate or mirror on 180° flip")
		return false
	if view.cells != WALL_CELLS:
		_fail("wall logical cells must stay in core coordinates when flipped")
		return false
	if bool(view.enemy):
		_fail("180° flip must not swap the friendly wall frame color")
		return false
	_board.set_board_flip(false)
	await process_frame
	return true


func _check_wall_hover_tip() -> bool:
	var tile = _board._tiles[WALL_CELLS[0].y * 8 + WALL_CELLS[0].x]
	tile.mouse_entered.emit()
	await process_frame
	if not _main._wall_info_tip.is_showing():
		_fail("hovering a wall cell should show the wall info tip")
		return false
	var info: Dictionary = _main._wall_info_tip.current_info()
	if str(info.get("title", "")) != "安检墙":
		_fail("wall tip title should be 安检墙, got '%s'" % str(info.get("title", "")))
		return false
	if str(info.get("hp_text", "")) != "90 / 90":
		_fail("wall tip hp should be 90 / 90, got '%s'" % str(info.get("hp_text", "")))
		return false
	if str(info.get("owner", "")) != "己方":
		_fail("player wall tip should show 己方, got '%s'" % str(info.get("owner", "")))
		return false
	var desc := str(info.get("desc", ""))
	for phrase in ["只能被敌方普通攻击伤害", "技能不能选墙", "己方无法攻击"]:
		if not desc.contains(phrase):
			_fail("wall tip desc missing mandatory phrase '%s': '%s'" % [phrase, desc])
			return false
	if _main._wall_info_tip.z_index != UiLayers.HOVER_HINT:
		_fail("wall tip should use HOVER_HINT layer")
		return false
	if _main._wall_info_tip.mouse_filter != Control.MOUSE_FILTER_IGNORE:
		_fail("wall tip must never intercept input")
		return false
	tile.mouse_exited.emit()
	await create_timer(0.14).timeout
	if _main._wall_info_tip.is_showing():
		_fail("wall tip should hide after leaving (~80ms delay)")
		return false
	return true


func _check_friendly_attack_rejected() -> bool:
	var before: int = int(_state.board.wall_info("wall_1").get("hp", 0))
	var result: Dictionary = _flow.attack_wall(BAO_1_ID, "wall_1", Vector2i(2, 4))
	if bool(result.get("ok", false)) or str(result.get("error_code", "")) != "ERR_FRIENDLY_WALL":
		_fail("friendly wall attack must be rejected with ERR_FRIENDLY_WALL: %s" % str(result))
		return false
	if int(_state.board.wall_info("wall_1").get("hp", 0)) != before:
		_fail("friendly wall attack must not change wall hp")
		return false
	if bool(_state.find_unit(BAO_1_ID).has_acted_this_turn):
		_fail("friendly wall attack rejection must not consume action")
		return false
	return true


func _check_ally_pass_through() -> bool:
	var result: Dictionary = _flow.director.move_unit(MOVER_ID, MOVER_END)
	if not bool(result.get("ok", false)):
		_fail("ally should pass through own wall to a free cell: %s" % str(result.get("error_code", "")))
		return false
	var mover = _state.find_unit(MOVER_ID)
	if mover == null or mover.pos != MOVER_END:
		_fail("ally mover should land at %s, got %s" % [str(MOVER_END), str(mover.pos)])
		return false
	_main._sync_all()
	return true


func _check_merge_rebinds_owner_and_blocks_cast():
	var result: Dictionary = MergeRulesScript.try_merge(
		_state, "player", "bao_an", 2, _config.pieces
	)
	if not bool(result.get("ok", false)) or (result.get("merges", []) as Array).is_empty():
		_fail("2★ bao_an merge should succeed: %s" % str(result))
		return null
	var merge: Dictionary = result["merges"][0]
	if int(merge.get("to_star", 0)) != 3:
		_fail("merge should produce a 3★ bao_an")
		return null
	var walls: Array = _state.board.all_walls()
	if walls.size() != 1:
		_fail("merge must not destroy the wall")
		return null
	var wall: Dictionary = walls[0]
	var new_owner := str(wall.get("owner_id", ""))
	if new_owner == "" or new_owner == BAO_A_ID or new_owner == BAO_B_ID or new_owner == BAO_C_ID:
		_fail("wall owner_id should rebind to the new merged unit, got '%s'" % new_owner)
		return null
	if wall.get("cells", []) != WALL_CELLS or int(wall.get("hp", 0)) != 90:
		_fail("merge must keep wall cells/hp unchanged")
		return null
	_main._sync_all()
	await process_frame
	if str(merge.get("kind", "")) != "bench":
		_fail("merge result should land on bench when space is free, got %s" % str(merge.get("kind", "")))
		return null
	var bench_index := int(merge.get("index", -1))
	var deploy_cell := DEPLOY_CELL
	var deploy: Dictionary = _flow.deploy_from_bench(bench_index, deploy_cell)
	if not bool(deploy.get("ok", false)):
		_fail("deploy merged 3★ should succeed: %s" % str(deploy.get("error_code", "")))
		return null
	var deployed_id := str(deploy.get("unit_id", ""))
	if deployed_id != new_owner:
		_fail("deployed 3★ unit_id (%s) should equal rebound wall owner_id (%s)" % [
			deployed_id, new_owner
		])
		return null
	_main._sync_all()
	await process_frame
	var new3 = _state.find_unit(deployed_id)
	if new3 == null or int(new3.star) != 3:
		_fail("merged 3★ unit missing on board")
		return null
	return new3


func _check_enemy_blocked_move_and_attack() -> bool:
	var end_result: Dictionary = _flow.director.end_turn()
	if not bool(end_result.get("ok", false)):
		_fail("end_turn to enemy failed: %s" % str(end_result))
		return false
	await process_frame
	if str(_state.active_side) != "enemy":
		_fail("active side should switch to enemy")
		return false
	_main._sync_all()
	await process_frame
	var move_result: Dictionary = _flow.director.move_unit(E_MOVE_ID, Vector2i(3, 5))
	if bool(move_result.get("ok", false)):
		_fail("enemy unit must not pass through or reach behind the wall")
		return false
	if _state.find_unit(E_MOVE_ID).pos != E_MOVE_CELL:
		_fail("blocked enemy unit must stay in place")
		return false
	var onto_wall: Dictionary = _flow.director.move_unit(E_MOVE_ID, Vector2i(3, 4))
	if bool(onto_wall.get("ok", false)):
		_fail("no unit (enemy) may stop on a wall cell")
		return false
	# 敌方回合悬停墙格仍显示介绍栏。
	var tile = _board._tiles[WALL_CELLS[1].y * 8 + WALL_CELLS[1].x]
	tile.mouse_entered.emit()
	await process_frame
	if not _main._wall_info_tip.is_showing():
		_fail("wall tip should also show during the enemy turn / non-active side")
		return false
	tile.mouse_exited.emit()
	await create_timer(0.14).timeout

	# 射程外（点另一格）→ ERR_OUT_OF_RANGE，不扣血不耗行动。
	var out_of_range: Dictionary = _flow.attack_wall(E_ATTACK_ID, "wall_1", Vector2i(4, 4))
	if bool(out_of_range.get("ok", false)) \
			or str(out_of_range.get("error_code", "")) != "ERR_OUT_OF_RANGE":
		_fail("wall cell out of attacker range must be rejected: %s" % str(out_of_range))
		return false
	if int(_state.board.wall_info("wall_1").get("hp", 0)) != 90:
		_fail("out-of-range wall attack must not change hp")
		return false
	if _state.wall_events.size() != 1:
		_fail("rejected wall attack must not append wall events")
		return false

	# 射程内逐格：点左格 (2,4) 命中，伤害 = 攻击者 atk（12）→ hp 78。
	var hit: Dictionary = _flow.attack_wall(E_ATTACK_ID, "wall_1", Vector2i(2, 4))
	if not bool(hit.get("ok", false)):
		_fail("enemy attack on wall cell in range should succeed: %s" % str(hit.get("error_code", "")))
		return false
	if int(hit.get("damage", 0)) != 12 or int(hit.get("hp", 0)) != 78 or bool(hit.get("destroyed", true)):
		_fail("wall damage result mismatch: %s" % str(hit))
		return false
	if _state.wall_events.size() != 2 or int(_state.wall_seq) != 2:
		_fail("wall_events should append one damaged event, size=%d seq=%d" % [
			_state.wall_events.size(), int(_state.wall_seq)
		])
		return false
	var damaged_event: Dictionary = _state.wall_events[1]
	if str(damaged_event.get("type", "")) != "damaged" \
			or str(damaged_event.get("attacker_id", "")) != E_ATTACK_ID \
			or damaged_event.get("target_cell", Vector2i(-1, -1)) != Vector2i(2, 4) \
			or int(damaged_event.get("damage", 0)) != 12 or int(damaged_event.get("hp", 0)) != 78 \
			or int(damaged_event.get("max_hp", 0)) != 90 or bool(damaged_event.get("ranged", true)):
		_fail("damaged event fields mismatch: %s" % str(damaged_event))
		return false
	_main._sync_all()
	# 全锁 + 命中帧前视图 HP 仍显示旧值（等命中帧更新）。
	if not _main._combat_visuals.is_busy() or not _board.is_locked():
		_fail("wall damage presentation should lock input")
		return false
	var view = _board.wall_view("wall_1")
	if not is_instance_valid(view) or view.hp != 90:
		_fail("wall view hp must wait for the hit frame before updating")
		return false
	if not await _wait_until(func() -> bool: return not _main._combat_visuals.is_busy(), 3.0):
		_fail("wall damage presentation should finish within timeout")
		return false
	await process_frame
	if view.hp != 78:
		_fail("wall view hp should update to 78 at the hit frame, got %d" % view.hp)
		return false
	var attacker = _state.find_unit(E_ATTACK_ID)
	if attacker == null or not bool(attacker.has_acted_this_turn) or int(attacker.attacks_made_this_turn) != 1:
		_fail("wall attack should mark attacker as attacked (acted=true, attacks_made=1)")
		return false
	for field in ["thorns_events", "counterattack_events", "coinflip_events", "ability_events"]:
		var raw = _state.get(field)
		if typeof(raw) == TYPE_ARRAY and not (raw as Array).is_empty():
			_fail("wall attack must not write %s" % field)
			return false
	if _main._wall_presentation._consumed != 2:
		_fail("wall presentation should consume the damaged slice once")
		return false
	return true


func _check_new_three_star_unlock_and_destroy(new3) -> bool:
	# 回到己方回合：新 3★ 因墙未毁不能施放（ERR_WALL_EXISTS / 行「墙未毁」）。
	var end_enemy: Dictionary = _flow.director.end_turn()
	if not bool(end_enemy.get("ok", false)):
		_fail("end_turn from enemy failed")
		return false
	await process_frame
	if str(_state.active_side) != "player":
		_fail("active side should return to player")
		return false
	_main._sync_all()
	await process_frame
	if bool(new3.entered_board_this_turn) or bool(new3.has_acted_this_turn):
		_fail("new 3★ should be ready at the start of its own turn")
		return false
	var ability: Dictionary = _config.get_ability(ABILITY_ID)
	var code: String = AnjianWallRulesScript.can_cast_any(_state, new3, ability)
	if code != "ERR_WALL_EXISTS":
		_fail("3★ with live wall should be blocked by ERR_WALL_EXISTS, got '%s'" % code)
		return false
	var entry = _find_entry(_main._skill_entries.piece_skill_entries(new3), ABILITY_ID)
	if entry == null or bool(entry.get("available", true)) or str(entry.get("detail", "")) != "墙未毁":
		_fail("3★ skill row should be disabled with 墙未毁: %s" % str(entry))
		return false
	var gold_before: int = int(_state.get_player("player").gold)
	var blocked: Dictionary = _flow.use_ability(new3.battle_unit_id, ABILITY_ID, "", CAST_CENTER)
	if bool(blocked.get("ok", false)) or int(_state.get_player("player").gold) != gold_before:
		_fail("3★ cast while wall alive must fail without spending gold")
		return false

	# 下一敌方回合：另一名敌方单位（atk=100）击毁整墙。
	var end_player: Dictionary = _flow.director.end_turn()
	if not bool(end_player.get("ok", false)):
		_fail("end_turn from player failed")
		return false
	await process_frame
	_main._sync_all()
	await process_frame
	var killer = _state.find_unit(E_DESTROY_ID)
	if killer == null:
		_fail("destroyer unit missing")
		return false
	var destroy: Dictionary = _flow.attack_wall(E_DESTROY_ID, "wall_1", Vector2i(4, 4))
	if not bool(destroy.get("ok", false)) or not bool(destroy.get("destroyed", false)):
		_fail("killing blow on wall should destroy it: %s" % str(destroy))
		return false
	if int(destroy.get("damage", 0)) != 78 or int(destroy.get("hp", 0)) != 0:
		_fail("overkill damage should be clamped to remaining hp: %s" % str(destroy))
		return false
	if _state.wall_events.size() != 4 or int(_state.wall_seq) != 4:
		_fail("destroy should append damaged + destroyed events, size=%d seq=%d" % [
			_state.wall_events.size(), int(_state.wall_seq)
		])
		return false
	if str(_state.wall_events[2].get("type", "")) != "damaged" \
			or str(_state.wall_events[3].get("type", "")) != "destroyed":
		_fail("event order should be damaged then destroyed")
		return false
	if not _state.board.all_walls().is_empty():
		_fail("destroyed wall should leave board walls empty")
		return false
	_main._sync_all()
	if not _main._combat_visuals.is_busy() or not _board.is_locked():
		_fail("wall destroy presentation should lock input")
		return false
	var view = _board.wall_view("wall_1")
	if not is_instance_valid(view):
		_fail("destroyed wall view should stay until its destroy animation finishes")
		return false
	if not await _wait_until(func() -> bool: return not _main._combat_visuals.is_busy(), 4.0):
		_fail("wall destroy presentation should finish within timeout")
		return false
	await process_frame
	if is_instance_valid(_board.wall_view("wall_1")) or _board.wall_view_count() != 0:
		_fail("destroyed wall view should be released after animation")
		return false
	for cell in WALL_CELLS:
		if _state.board.is_occupied(cell):
			_fail("wall cell %s should be free after destruction" % str(cell))
			return false
	if _main._wall_presentation._consumed != 4:
		_fail("wall presentation should consume 4 cumulative events")
		return false
	if _board.is_locked():
		_fail("board should unlock after wall destroy animation")
		return false

	# 再回己方回合：墙已毁 → 3★ 可再次施放。
	var back: Dictionary = _flow.director.end_turn()
	if not bool(back.get("ok", false)):
		_fail("end_turn back to player failed")
		return false
	await process_frame
	_main._sync_all()
	await process_frame
	var entry_after = _find_entry(_main._skill_entries.piece_skill_entries(new3), ABILITY_ID)
	if entry_after == null or not bool(entry_after.get("available", false)):
		_fail("3★ should be castable again after the wall is destroyed: %s" % str(entry_after))
		return false
	return true


func _check_rematch_clears_walls(new3) -> bool:
	var result: Dictionary = _flow.use_ability(
		new3.battle_unit_id, ABILITY_ID, "", CAST_CENTER
	)
	if not bool(result.get("ok", false)):
		_fail("3★ second cast after wall destroyed should succeed: %s" % str(result.get("error_code", "")))
		return false
	if str(result.get("wall_id", "")) != "wall_2":
		_fail("second wall should get next serial id wall_2, got '%s'" % str(result.get("wall_id", "")))
		return false
	_main._sync_all()
	if not await _wait_until(func() -> bool: return not _main._combat_visuals.is_busy(), 3.0):
		_fail("second wall spawn presentation should finish")
		return false
	await process_frame
	if _board.wall_view_count() != 1:
		_fail("second wall view should exist")
		return false
	_main._combat_visuals.reset()
	if _board.wall_view_count() != 0 or _main._wall_presentation._consumed != 0:
		_fail("combat visuals reset should clear wall views and consumed cursor")
		return false
	if not _flow.restart():
		_fail("local turn flow restart should succeed")
		return false
	_main._sync_all()
	await process_frame
	var new_state = _flow.director.state
	if new_state == null or not new_state.wall_events.is_empty() or int(new_state.wall_seq) != 0:
		_fail("restarted match should start with empty wall events")
		return false
	if not new_state.board.all_walls().is_empty() or _board.wall_view_count() != 0:
		_fail("restarted match should have no walls / wall views")
		return false
	if _main._wall_info_tip.is_showing():
		_fail("wall info tip should not persist after rematch reset")
		return false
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


func _skill_index(skill_name: String) -> int:
	for i in _main._skill_menu._rows.size():
		if str(_main._skill_menu._rows[i].skill_name) == skill_name:
			return i
	return -1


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
	push_error("main anjian check FAIL: " + message)
	print("main anjian check FAIL: " + message)
	quit(1)
