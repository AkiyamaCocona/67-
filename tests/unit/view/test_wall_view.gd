extends TestCase

## 安检墙视图层 + 事件切片回放单测（不加载主场景）：
## - 墙层同步：状态条目 → 新建/更新 hp·cells/移除，命中帧跳过同步覆盖；
## - 事件切片：spawn / damaged / destroyed 只消费新增切片，同长度不重播；销毁视图保留到动画结束；
## - 重赛 / 事件清空 / 旧 format 30 无事件不播；reset 静默清空；
## - 180° 只翻显示格位（位置/尺寸变化，视图不旋转不镜像）；
## - 层级：Walls 节点 z = 878（高于地面 870/宝箱立绘 875，低于法天象地 879/棋子 880/900）。

const WallLayer := preload("res://scripts/board/wall_layer.gd")
const WallView := preload("res://scripts/board/wall_view.gd")
const WallArt := preload("res://scripts/art/wall_art.gd")
const WallPresentation := preload("res://scripts/match/wall_presentation.gd")
const WallAttackFx := preload("res://scripts/match/wall_attack_fx.gd")
const AnjianWallDataScript := preload("res://core/rules/anjian_wall_rules_data.gd")
const MatchStateScript := preload("res://core/model/match_state.gd")
const MatchFlowScript := preload("res://core/rules/match_flow.gd")


class FakeBoard extends Control:
	var _wall_layer: Control
	var _wall_views = null
	var flip := false

	func _init() -> void:
		_wall_layer = Control.new()
		_wall_layer.name = "Walls"
		_wall_layer.z_index = WallArt.Z_LAYER
		add_child(_wall_layer)
		_wall_views = WallLayer.new()
		_wall_views.setup(self)

	func _view_cell(core_cell: Vector2i) -> Vector2i:
		if not flip:
			return core_cell
		return Vector2i(7 - core_cell.x, 7 - core_cell.y)

	func cell_local_rect(core_cell: Vector2i) -> Rect2:
		var view_cell := _view_cell(core_cell)
		return Rect2(float(view_cell.x) * 100.0, float(view_cell.y) * 100.0, 100.0, 100.0)

	func wall_manager():
		return _wall_views

	func wall_view(wall_id: String):
		return _wall_views.view(wall_id)

	func wall_view_at(cell: Vector2i):
		return _wall_views.view_at(cell)

	func sync_walls(entries: Array, skip_hp_ids: Dictionary = {}, keep_ids: Dictionary = {}) -> void:
		_wall_views.sync_entries(entries, skip_hp_ids, keep_ids)


class AttackBoard extends Control:
	var center_calls: Array = []
	var rect_calls: Array = []

	func cell_global_center(cell: Vector2i) -> Vector2:
		center_calls.append(cell)
		return Vector2(300.0, 400.0)

	func cell_global_rect(cell: Vector2i) -> Rect2:
		rect_calls.append(cell)
		return Rect2(200.0, 300.0, 100.0, 100.0)

	func unit_view(_id: String):
		return null


class FakeCombat extends RefCounted:
	var entries: Array = []

	func enqueue_presentation(kind: String, play: Callable, estimate: float) -> void:
		entries.append({"kind": kind, "play": play, "estimate": estimate})


class FakeMain extends RefCounted:
	var _board = null
	var _combat_visuals = null
	var _rematch_in_progress := false
	var _online_turn_flow = null


func _hero_def() -> Dictionary:
	return {
		"is_hero": true,
		"rarity": 0,
		"attack_pattern": "any",
		"move_pattern": "any",
		"stats": {"hp": 30, "atk": 1, "mov": 1, "rng": 1},
	}


func _state():
	var state = MatchStateScript.new()
	var ok: bool = state.setup(
		{
			"first_side": "player",
			"max_rounds": 30,
			"heroes": {"player": "h_p", "enemy": "h_e"},
			"star_scaling": {"hp": [1.0, 2.0, 4.0], "atk": [1.0, 2.0, 4.0]},
		},
		{"h_p": _hero_def(), "h_e": _hero_def()},
		{
			"cols": 8,
			"rows": 8,
			"deployment": {
				"player": {"rows": [6, 7]},
				"enemy": {"rows": [0, 1]},
			},
			"hero_start": {
				"player": {"col": 0, "row": 7},
				"enemy": {"col": 7, "row": 0},
			},
		}
	)
	assert_true(ok, "state setup")
	MatchFlowScript.start_match(state)
	state.get_player("player").gold = 100
	return state


func _cells() -> Array:
	return [Vector2i(2, 3), Vector2i(3, 3), Vector2i(4, 3)]


func _place_wall(state, wall_id := "wall_1", side := "player", hp := 90) -> Array:
	var cells := _cells()
	if not state.board.has_wall(cells[1]):
		assert_true(state.board.place_wall(wall_id, "u_owner", side, cells, hp, hp), "place wall")
	return cells


func test_layer_sync_creates_updates_and_removes_walls() -> void:
	var board := FakeBoard.new()
	var manager = board.wall_manager()
	var cells := _cells()
	var info := {
		"wall_id": "wall_1", "owner_id": "u1", "owner_side": "player",
		"cells": cells, "hp": 90, "max_hp": 90,
	}
	manager.sync_entries([info])
	assert_eq(manager.view_count(), 1, "wall view created from state entry")
	var view = manager.view("wall_1")
	assert_true(is_instance_valid(view), "view valid")
	assert_eq(view.cells, cells, "cells synced")
	assert_eq(view.hp, 90, "hp synced")
	assert_eq(view.max_hp, 90, "max_hp synced")
	assert_eq(view.owner_side, "player", "owner side synced")
	# 3 cells row 3 -> union (200,300,300,100), inset 8 -> (208,308,284,84)
	assert_almost_eq(view.position.x, 208.0, 0.01, "block x from cell rects")
	assert_almost_eq(view.position.y, 308.0, 0.01, "block y from cell rects")
	assert_almost_eq(view.size.x, 284.0, 0.01, "1x3 block width")
	assert_almost_eq(view.size.y, 84.0, 0.01, "block height")
	assert_true(manager.view_at(Vector2i(3, 3)) == view, "cell lookup returns wall view")
	assert_true(manager.view_at(Vector2i(0, 0)) == null, "empty cell has no wall view")

	# damaged 事件命中帧前：同步不覆盖 HP（skip_hp_ids）。
	var damaged_info := info.duplicate(true)
	damaged_info["hp"] = 60
	manager.sync_entries([damaged_info], {"wall_1": true})
	assert_eq(view.hp, 90, "skip_hp_ids keeps pre-hit hp until hit frame")
	manager.sync_entries([damaged_info])
	assert_eq(view.hp, 60, "state sync updates hp when no pending hit")
	assert_gt(view.max_hp, view.hp, "hurt state reflected")

	# 墙从状态消失（非销毁动画）→ 直接移除。
	manager.sync_entries([])
	assert_eq(manager.view_count(), 0, "absent wall view removed")
	assert_true(manager.view("wall_1") == null, "view lookup cleared")
	board.free()


func test_event_slices_are_idempotent_and_only_new_slice_plays() -> void:
	var state = _state()
	var board := FakeBoard.new()
	var combat := FakeCombat.new()
	var fake := FakeMain.new()
	fake._board = board
	fake._combat_visuals = combat
	var presentation = WallPresentation.new()
	presentation.setup(fake)

	presentation.sync(state)
	assert_eq(presentation._consumed, 0, "empty state consumes nothing")
	assert_eq(combat.entries.size(), 0, "no events -> nothing queued")

	var cells := _place_wall(state)
	var spawn := AnjianWallDataScript.make_spawn_event("wall_1", "u_owner", "player", cells, 90, 90)
	state.wall_events.append(spawn)
	state.wall_seq = state.wall_events.size()
	presentation.sync(state)
	assert_eq(presentation._consumed, 1, "consumed spawn event once")
	assert_eq(combat.entries.size(), 1, "spawn enqueued once")
	assert_eq(str(combat.entries[0]["kind"]), "wall_spawn", "spawn uses wall_spawn presentation")
	var view = board.wall_view("wall_1")
	assert_true(is_instance_valid(view), "spawn event ensures wall view")
	assert_eq(view.hp, 90, "spawn view hp")
	assert_eq(str(view.phase), "hidden", "spawn view waits for its queued appear animation")
	assert_false(view.visible, "spawn view hidden before queue starts")

	# 同长度再次同步：不重播、不重复建视图。
	presentation.sync(state)
	assert_eq(presentation._consumed, 1, "same seq does not consume again")
	assert_eq(combat.entries.size(), 1, "same seq does not enqueue again")
	assert_eq(board.wall_manager().view_count(), 1, "no duplicate view")

	# 追加 damaged 事件：只播新增切片（索引 1）。
	state.board.set_wall_hp("wall_1", 88)
	state.wall_events.append(AnjianWallDataScript.make_damaged_event(
		"wall_1", "u_owner", "player", "attacker_1", Vector2i(3, 3),
		cells, 2, 88, 90, true
	))
	state.wall_seq = state.wall_events.size()
	presentation.sync(state)
	assert_eq(presentation._consumed, 2, "damaged consumed as new slice")
	assert_eq(combat.entries.size(), 2, "only the new damaged event queued")
	assert_eq(str(combat.entries[1]["kind"]), "wall_damaged", "damaged kind")
	assert_eq(view.hp, 90, "hp waits for hit frame when damaged event is pending")
	assert_true(presentation._destroying.is_empty(), "not destroying yet")

	# 同批 damaged(致命) + destroyed：视图保留到销毁动画结束。
	state.board.set_wall_hp("wall_1", 0)
	state.board.remove_wall("wall_1")
	state.wall_events.append(AnjianWallDataScript.make_damaged_event(
		"wall_1", "u_owner", "player", "attacker_1", Vector2i(4, 3),
		cells, 88, 0, 90, false
	))
	state.wall_events.append(AnjianWallDataScript.make_destroyed_event(
		"wall_1", "u_owner", "player", cells
	))
	state.wall_seq = state.wall_events.size()
	presentation.sync(state)
	assert_eq(presentation._consumed, 4, "damaged + destroyed both consumed")
	assert_eq(combat.entries.size(), 4, "two more presentations queued in order")
	assert_eq(str(combat.entries[2]["kind"]), "wall_damaged", "fatal damaged first")
	assert_eq(str(combat.entries[3]["kind"]), "wall_destroyed", "destroyed after damaged")
	assert_true(board.wall_manager().view_count() == 1, "destroyed view kept until animation finishes")
	assert_true(presentation._destroying.has("wall_1"), "destroying wall tracked")
	var destroy_play: Callable = combat.entries[3]["play"]
	var duration: float = float(destroy_play.call())
	assert_almost_eq(duration, WallView.DESTROY_TIME, 0.001, "destroy play returns animation time")
	assert_eq(str(view.phase), "destroy", "view enters destroy phase when queue reaches it")
	view.advance(WallView.DESTROY_TIME + 0.01)
	assert_eq(str(view.phase), "done", "destroy finishes")
	assert_eq(board.wall_manager().view_count(), 0, "destroyed view released after animation")
	assert_false(presentation._destroying.has("wall_1"), "destroying tracking cleared")
	board.free()


func test_rematch_reset_and_old_snapshot_without_events() -> void:
	var state = _state()
	var board := FakeBoard.new()
	var combat := FakeCombat.new()
	var fake := FakeMain.new()
	fake._board = board
	fake._combat_visuals = combat
	var presentation = WallPresentation.new()
	presentation.setup(fake)

	# 旧 format 30 快照：无墙、无 wall_events → 不建视图、不播事件、消费为 0。
	presentation.sync(state)
	assert_eq(presentation._consumed, 0, "old snapshot without wall events plays nothing")
	assert_eq(combat.entries.size(), 0, "no presentations for old snapshot")
	assert_eq(board.wall_manager().view_count(), 0, "no wall views for old snapshot")

	# 有墙 + spawn 事件。
	var cells := _place_wall(state)
	state.wall_events.append(
		AnjianWallDataScript.make_spawn_event("wall_1", "u_owner", "player", cells, 90, 90)
	)
	state.wall_seq = 1
	presentation.sync(state)
	assert_eq(board.wall_manager().view_count(), 1, "wall view built")
	assert_eq(combat.entries.size(), 1, "spawn queued")

	# 事件数组变短（重赛/新局/快照清空）：清空墙视图与游标，不重播。
	state.wall_events = []
	state.wall_seq = 0
	state.board.clear_walls()
	presentation.sync(state)
	assert_eq(presentation._consumed, 0, "shrunk events reset consumed cursor")
	assert_eq(board.wall_manager().view_count(), 0, "wall views cleared on event reset")

	# 新的一局（新 MatchState）：绑定状态变化 → 重置后按新状态消费。
	var spawn_entries_before := combat.entries.size()
	var state2 = _state()
	var cells2 := _place_wall(state2)
	state2.wall_events.append(
		AnjianWallDataScript.make_spawn_event("wall_1", "u_owner", "player", cells2, 90, 90)
	)
	state2.wall_seq = 1
	presentation.sync(state2)
	assert_eq(presentation._consumed, 1, "new match state consumed from zero")
	assert_eq(combat.entries.size(), spawn_entries_before + 1, "new spawn queued once")
	assert_eq(board.wall_manager().view_count(), 1, "new match wall view built")
	var state3 = _state()
	presentation.sync(state3)
	assert_eq(presentation._consumed, 0, "fresh empty match resets presentation")
	assert_eq(board.wall_manager().view_count(), 0, "fresh empty match clears wall views")

	# reset()：静默清空，不播任何事件。
	_place_wall(state3)
	state3.wall_events.append(
		AnjianWallDataScript.make_spawn_event("wall_1", "u_owner", "player", cells2, 90, 90)
	)
	presentation.sync(state3)
	assert_eq(board.wall_manager().view_count(), 1, "wall view before reset")
	var entries_before_reset := combat.entries.size()
	presentation.reset()
	assert_eq(presentation._consumed, 0, "reset clears cursor")
	assert_eq(board.wall_manager().view_count(), 0, "reset clears wall views")
	assert_eq(combat.entries.size(), entries_before_reset, "reset plays no presentations")
	board.free()


func test_180_flip_only_moves_cells_never_rotates() -> void:
	var board := FakeBoard.new()
	var manager = board.wall_manager()
	var cells: Array = [Vector2i(1, 2), Vector2i(2, 2)]
	manager.sync_entries([{
		"wall_id": "wall_1", "owner_id": "u1", "owner_side": "enemy",
		"cells": cells, "hp": 60, "max_hp": 60,
	}])
	var view = manager.view("wall_1")
	assert_almost_eq(view.position.x, 108.0, 0.01, "unflipped block x")
	assert_almost_eq(view.position.y, 208.0, 0.01, "unflipped block y")
	assert_eq(view.rotation, 0.0, "unflipped view not rotated")
	# 180° 翻转：核心格 (1,2),(2,2) → 显示格 (6,5),(5,5) → x 500..700, y 500..600。
	board.flip = true
	manager.layout_views()
	assert_almost_eq(view.position.x, 508.0, 0.01, "flipped block x follows display cells")
	assert_almost_eq(view.position.y, 508.0, 0.01, "flipped block y follows display cells")
	assert_almost_eq(view.size.x, 184.0, 0.01, "flipped block keeps width")
	assert_almost_eq(view.size.y, 84.0, 0.01, "flipped block keeps height")
	assert_eq(view.rotation, 0.0, "view and hp text never rotate on flip")
	assert_eq(view.scale, Vector2.ONE, "view never mirrors on flip")
	assert_eq(view.cells, cells, "logical cells stay in core coordinates")
	assert_true(manager.view_at(Vector2i(1, 2)) == view, "cell lookup stays logical")
	board.free()


func test_five_cell_wall_sync_events_flip_and_frame_keep() -> void:
	var board := FakeBoard.new()
	var manager = board.wall_manager()
	var cells: Array[Vector2i] = [
		Vector2i(1, 2), Vector2i(2, 2), Vector2i(3, 2), Vector2i(4, 2), Vector2i(5, 2)
	]
	manager.sync_entries([{
		"wall_id": "wall_5", "owner_id": "u1", "owner_side": "player",
		"cells": cells, "hp": 300, "max_hp": 300,
	}])
	var view = manager.view("wall_5")
	assert_true(is_instance_valid(view), "5-cell wall view created")
	assert_eq(view.cells, cells, "5 cells synced")
	assert_eq(view.hp, 300, "300 hp synced")
	assert_eq(view.max_hp, 300, "300 max hp synced")
	assert_almost_eq(view.size.x, 484.0, 0.01, "1x5 block spans 5 cells minus insets")
	assert_almost_eq(view.size.y, 84.0, 0.01, "1x5 block keeps single-cell height")
	assert_almost_eq(view.position.x, 108.0, 0.01, "1x5 block x from first cell")
	assert_almost_eq(view.position.y, 208.0, 0.01, "1x5 block y from row")
	for cell in cells:
		assert_true(manager.view_at(cell) == view, "every wall cell maps to the same wall view")
	assert_false(view.enemy, "player wall is friendly under player view_side")
	# 180° 翻转：5 格仍只换位置；边框敌我色与文字方向不变（保留分色）。
	board.flip = true
	manager.layout_views()
	assert_false(view.enemy, "flip must not swap wall frame side color")
	assert_eq(view.rotation, 0.0, "flipped 5-cell wall never rotates")
	assert_eq(view.scale, Vector2.ONE, "flipped 5-cell wall never mirrors")
	assert_almost_eq(view.size.x, 484.0, 0.01, "flipped block keeps 1x5 width")
	board.flip = false
	manager.clear()

	# 5 格墙事件切片回放：spawn 300 → damaged 240。
	var state = _state()
	var combat := FakeCombat.new()
	var fake := FakeMain.new()
	fake._board = board
	fake._combat_visuals = combat
	var presentation = WallPresentation.new()
	presentation.setup(fake)
	assert_true(state.board.place_wall("wall_5", "u1", "player", cells, 300, 300),
		"place 5-cell wall")
	state.wall_events.append(AnjianWallDataScript.make_spawn_event(
		"wall_5", "u1", "player", cells, 300, 300
	))
	state.wall_seq = state.wall_events.size()
	presentation.sync(state)
	assert_eq(presentation._consumed, 1, "5-cell spawn consumed once")
	assert_eq(str(combat.entries[0]["kind"]), "wall_spawn", "5-cell spawn enqueued")
	view = board.wall_view("wall_5")
	assert_true(is_instance_valid(view), "5-cell view from spawn event")
	assert_eq(view.cells.size(), 5, "spawned view has 5 cells")
	assert_eq(view.hp, 300, "spawned view hp 300")
	state.board.set_wall_hp("wall_5", 240)
	state.wall_events.append(AnjianWallDataScript.make_damaged_event(
		"wall_5", "u1", "player", "attacker", Vector2i(3, 2),
		cells, 60, 240, 300, false
	))
	state.wall_seq = state.wall_events.size()
	presentation.sync(state)
	assert_eq(presentation._consumed, 2, "5-cell damaged consumed once")
	assert_eq(str(combat.entries[1]["kind"]), "wall_damaged", "5-cell damaged enqueued")
	assert_eq(view.hp, 300, "damaged view hp waits for hit frame")
	board.free()


func test_destroyed_event_without_view_uses_no_hardcoded_hp_per_cell() -> void:
	var board := FakeBoard.new()
	var combat := FakeCombat.new()
	var fake := FakeMain.new()
	fake._board = board
	fake._combat_visuals = combat
	var presentation = WallPresentation.new()
	presentation.setup(fake)
	presentation._play_event({
		"type": "destroyed",
		"wall_id": "wall_ghost",
		"owner_side": "player",
		"cells": _cells(),
	}, {})
	var view = board.wall_view("wall_ghost")
	assert_true(is_instance_valid(view), "destroyed event fallback creates a view when history lacks it")
	assert_eq(view.hp, 0, "fallback view hp is 0")
	assert_eq(view.max_hp, 1, "fallback must not assume 30 hp per cell")
	assert_true(presentation._destroying.has("wall_ghost"), "fallback view still plays destroy animation")
	board.free()


func test_wall_attack_fx_uses_sentinel_cell_not_zero_global() -> void:
	var board := AttackBoard.new()
	var view = WallView.new()
	view.configure("wall_x", [Vector2i(1, 1), Vector2i(2, 1)], 90, 90, "player",
		Rect2(100.0, 100.0, 184.0, 84.0), SystemFont.new())
	board.add_child(view)
	# 哨兵 (-1,-1)：不得调用 cell_global_center / cell_global_rect，直接取墙视图中心。
	var sentinel_global: Vector2 = WallAttackFx.resolve_target_global(board, view, Vector2i(-1, -1))
	assert_true(board.center_calls.is_empty(), "sentinel must not call cell_global_center")
	assert_eq(WallAttackFx.resolve_cell_rect(board, Vector2i(-1, -1)), Rect2(),
		"sentinel cell rect is empty")
	assert_true(board.rect_calls.is_empty(), "sentinel must not call cell_global_rect")
	assert_almost_eq(sentinel_global.x, 192.0, 0.01, "sentinel falls back to wall block center x")
	assert_almost_eq(sentinel_global.y, 142.0, 0.01, "sentinel falls back to wall block center y")
	# 正常 target_cell：按玩家点中的格保真定位。
	var normal_global: Vector2 = WallAttackFx.resolve_target_global(board, view, Vector2i(2, 1))
	assert_eq(normal_global, Vector2(300.0, 400.0), "normal path uses cell_global_center")
	assert_eq(board.center_calls, [Vector2i(2, 1)], "normal path asks center for target cell")
	assert_eq(WallAttackFx.resolve_cell_rect(board, Vector2i(2, 1)), Rect2(200.0, 300.0, 100.0, 100.0),
		"normal path uses target cell rect")
	assert_eq(board.rect_calls, [Vector2i(2, 1)], "normal path asks rect for target cell")
	board.free()


func test_view_enemy_flag_drives_frame_side() -> void:
	var view = WallView.new()
	view.configure("wall_1", [Vector2i(1, 2)], 30, 30, "player",
		Rect2(8.0, 8.0, 84.0, 84.0), SystemFont.new())
	assert_false(view.enemy, "friendly wall defaults to gold frame")
	assert_false(bool(view.current_params().get("enemy", true)), "params carry enemy=false")
	view.set_enemy(true)
	assert_true(view.enemy, "set_enemy switches view to enemy red frame")
	assert_true(bool(view.current_params().get("enemy", false)), "params carry enemy=true")
	view.set_enemy(false)
	assert_false(view.enemy, "set_enemy switches back to friendly gold frame")
	view.configure("wall_2", [Vector2i(1, 2)], 30, 30, "enemy",
		Rect2(8.0, 8.0, 84.0, 84.0), SystemFont.new(), true)
	assert_true(view.enemy, "configure can carry enemy flag")
	assert_true(bool(view.current_params()["enemy"]), "configured params carry enemy=true")
	view.free()


func test_wall_layer_frames_follow_local_side_and_ignore_flip() -> void:
	var board := FakeBoard.new()
	var manager = board.wall_manager()
	manager.sync_entries([
		{
			"wall_id": "w_p", "owner_id": "u1", "owner_side": "player",
			"cells": [Vector2i(2, 3), Vector2i(3, 3), Vector2i(4, 3)], "hp": 90, "max_hp": 90,
		},
		{
			"wall_id": "w_e", "owner_id": "u2", "owner_side": "enemy",
			"cells": [Vector2i(2, 4), Vector2i(3, 4), Vector2i(4, 4)], "hp": 60, "max_hp": 60,
		},
	])
	var p_view = manager.view("w_p")
	var e_view = manager.view("w_e")
	assert_false(p_view.enemy, "local/hotseat player view: player wall = friendly gold")
	assert_true(e_view.enemy, "local/hotseat player view: enemy wall = red")
	assert_eq(WallLayer.wall_enemy("player", "player"), false, "same side is friendly")
	assert_eq(WallLayer.wall_enemy("enemy", "player"), true, "other side is enemy")
	assert_eq(WallLayer.wall_enemy("enemy", "enemy"), false, "same side friendly on enemy view")
	assert_eq(WallLayer.wall_enemy("", "player"), false, "empty owner falls back to friendly")
	# 180° 翻转只改显示格位，边框敌我不交换。
	board.flip = true
	manager.layout_views()
	assert_false(p_view.enemy, "180° flip keeps player wall gold on player view")
	assert_true(e_view.enemy, "180° flip keeps enemy wall red on player view")
	board.flip = false
	manager.layout_views()
	# 联机客机视角（local_side=enemy）：自己的黄、对面的红。
	manager.set_view_side("enemy")
	assert_true(p_view.enemy, "enemy-view client sees player wall as red")
	assert_false(e_view.enemy, "enemy-view client sees own enemy wall as gold")
	manager.set_view_side("player")
	assert_false(p_view.enemy, "back to player view restores gold")
	assert_true(e_view.enemy, "back to player view restores red")
	board.free()


func test_wall_layer_sits_between_ground_and_units() -> void:
	var board := FakeBoard.new()
	assert_eq(board._wall_layer.name, "Walls", "board layer node is named Walls")
	assert_eq(board._wall_layer.z_index, 878, "Walls layer z = 878")
	assert_gt(board._wall_layer.z_index, 875, "walls above ground treasure art (875)")
	assert_lt(board._wall_layer.z_index, 880, "walls below piece unit views (880)")
	var manager = board.wall_manager()
	manager.sync_entries([{
		"wall_id": "wall_1", "owner_id": "u1", "owner_side": "player",
		"cells": [Vector2i(1, 1)], "hp": 30, "max_hp": 30,
	}])
	var view = manager.view("wall_1")
	assert_eq(view.get_parent(), board._wall_layer, "wall view parented under Walls layer")
	assert_true(view.z_as_relative, "wall view uses relative z under layer")
	assert_eq(view.z_index, 0, "relative z 0 keeps effective z = 878 (never covers units)")
	assert_eq(view.mouse_filter, Control.MOUSE_FILTER_IGNORE, "wall views never intercept input")
	board.free()
