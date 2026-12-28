extends TestCase

## 安检选点预览按星与连续截断单测（不加载主场景）：
## - 3★ 悬停合法中格预览最多 1×5；左右逐格延伸、遇占用/出界即停、不跨格分散；
## - 2★ 预览最多 1×3（空 3 / 单侧被占 2 / 双侧被占 1）；
## - 施法者星级从公开状态读取，预览只读核心 wall_cells_at，不重算规则。

const WallTargetGesture := preload("res://scripts/match/wall_target_gesture.gd")
const AnjianWallRulesScript := preload("res://core/rules/anjian_wall_rules.gd")
const MatchStateScript := preload("res://core/model/match_state.gd")
const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")

const ABILITY_ID := "bao_an_anjian"


class FakeGestureBoard extends Control:
	var skill_targets: Array = []
	var cleared := 0

	func set_skill_targets(cells: Array, _show_tile := true) -> void:
		skill_targets = Array(cells)

	func clear_skill_targets() -> void:
		skill_targets = []
		cleared += 1

	func cell_at_global(_pos: Vector2) -> Vector2i:
		return Vector2i(-1, -1)

	func cell_global_rect(_cell: Vector2i) -> Rect2:
		return Rect2()


func _config():
	var config = load("res://autoload/config_db.gd").new()
	assert_true(config.load_all(), "ConfigDB loads")
	return config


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
			"deployment": {"player": {"rows": [6, 7]}, "enemy": {"rows": [0, 1]}},
			"hero_start": {"player": {"col": 0, "row": 7}, "enemy": {"col": 7, "row": 0}},
		}
	)
	assert_true(ok, "state setup")
	MatchFlowScript.start_match(state)
	state.get_player("player").gold = 50
	state.get_player("player").ensure_bench()
	state.get_player("enemy").ensure_bench()
	return state


func _add_caster(state, config, unit_id: String, cell: Vector2i, star: int):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, "bao_an", config.get_piece("bao_an"), "player", cell, star)
	unit.entered_board_this_turn = false
	unit.summoned_this_turn = false
	unit.has_acted_this_turn = false
	unit.entry_seq = state.next_entry_seq()
	assert_true(state.board.place(unit_id, cell), "place caster %s" % unit_id)
	state.get_player("player").add_unit(unit)
	return unit


func _begin_gesture(state, config, unit_id: String) -> Array:
	var board := FakeGestureBoard.new()
	var gesture = WallTargetGesture.new()
	gesture.setup(
		board,
		func() -> Variant: return state,
		func() -> bool: return true,
		null
	)
	var caster = state.find_unit(unit_id)
	var ability: Dictionary = config.get_ability(ABILITY_ID)
	var cells: Array = AnjianWallRulesScript.target_cells(state, caster, ability)
	assert_true(gesture.begin(unit_id, ability, cells), "gesture begins for %s" % unit_id)
	return [gesture, board]


func test_star3_preview_five_cells_and_continuous_truncation() -> void:
	var config = _config()
	var state = _state()
	_add_caster(state, config, "u_bao3", Vector2i(3, 5), 3)
	var pair: Array = _begin_gesture(state, config, "u_bao3")
	var gesture = pair[0]
	var board = pair[1]
	assert_eq(gesture.caster_star(), 3, "gesture records caster star 3")

	# 空旷行 → 1×5（中格 3 ± 2）。
	gesture._update_hover(Vector2i(3, 3))
	assert_eq(gesture.preview_cells(),
		[Vector2i(1, 3), Vector2i(2, 3), Vector2i(3, 3), Vector2i(4, 3), Vector2i(5, 3)],
		"3★ empty row previews continuous 1x5")

	# 1,3,5 空 / 2,4 占：中格 3 → 1×1（绝不跨格取 1、5）。
	assert_true(state.board.place("blk_l", Vector2i(2, 2)), "block col 2")
	assert_true(state.board.place("blk_r", Vector2i(4, 2)), "block col 4")
	gesture._update_hover(Vector2i(3, 2))
	assert_eq(gesture.preview_cells(), [Vector2i(3, 2)],
		"3★ center 3 with 2/4 occupied previews 1x1 (no scatter)")

	# 中格 1：左取 0、右首格 2 被占即停（不跨到 3）。
	gesture._update_hover(Vector2i(1, 2))
	assert_eq(gesture.preview_cells(), [Vector2i(0, 2), Vector2i(1, 2)],
		"3★ center 1 stops at occupied col 2 (never jumps to 3)")
	var left_preview: Array = gesture.preview_cells()
	assert_false(left_preview.has(Vector2i(3, 2)), "no cross-gap cell after blocker")

	# 中格 5：左首格 4 被占即停；右连续取 6、7。
	gesture._update_hover(Vector2i(5, 2))
	assert_eq(gesture.preview_cells(),
		[Vector2i(5, 2), Vector2i(6, 2), Vector2i(7, 2)],
		"3★ center 5 stops at occupied col 4 and extends right continuously")

	# 边界：中格 0（3★）右侧最多 2 格 → 1×3。
	gesture._update_hover(Vector2i(0, 6))
	assert_eq(gesture.preview_cells(),
		[Vector2i(0, 6), Vector2i(1, 6), Vector2i(2, 6)],
		"3★ center on left edge extends right max 2 cells")

	# 第二格被占：左 1 格可走、第二格被占即停（不跨过占用格拿更远格）。
	assert_true(state.board.place("blk_far", Vector2i(1, 4)), "block second cell left")
	gesture._update_hover(Vector2i(3, 4))
	assert_eq(gesture.preview_cells(),
		[Vector2i(2, 4), Vector2i(3, 4), Vector2i(4, 4), Vector2i(5, 4)],
		"3★ stops before the second occupied cell (1x4)")
	var four: Array = gesture.preview_cells()
	assert_false(four.has(Vector2i(0, 4)), "does not cross occupied cell to reach col 0")

	gesture.free()
	board.free()
	config.free()


func test_star2_preview_max_three_cells() -> void:
	var config = _config()
	var state = _state()
	_add_caster(state, config, "u_bao2", Vector2i(3, 5), 2)
	var pair: Array = _begin_gesture(state, config, "u_bao2")
	var gesture = pair[0]
	var board = pair[1]
	assert_eq(gesture.caster_star(), 2, "gesture records caster star 2")
	gesture._update_hover(Vector2i(3, 3))
	assert_eq(gesture.preview_cells(),
		[Vector2i(2, 3), Vector2i(3, 3), Vector2i(4, 3)],
		"2★ empty row previews max 1x3 (not 1x5)")
	assert_true(state.board.place("blk_l2", Vector2i(2, 3)), "block left")
	gesture._update_hover(Vector2i(3, 3))
	assert_eq(gesture.preview_cells(), [Vector2i(3, 3), Vector2i(4, 3)],
		"2★ left neighbor occupied previews 1x2")
	assert_true(state.board.place("blk_r2", Vector2i(4, 3)), "block right")
	gesture._update_hover(Vector2i(3, 3))
	assert_eq(gesture.preview_cells(), [Vector2i(3, 3)],
		"2★ both neighbors occupied previews 1x1")
	gesture.free()
	board.free()
	config.free()
