extends "res://tests/test_case.gd"

## 胖子被动「减肥」低血移动阈值 hp_threshold_move 核心规则（推荐默认，待用户拍板）：
## - 判定：int(hp) * 100 <= int(max_hp) * hp_percent（含等于、整数比较、不取整不浮点）；
## - effective_mov = max(unit.mov, 满足时 effect.mov)；无 abilities / 无匹配 / 不满足 → unit.mov；
## - MovementRules.reachable_cells / find_path / can_move_to / move_unit 全部透传 abilities；
## - 动态生效：治疗跨回 50% 自动恢复 1；三合升星按新 max_hp；直接改 hp/max_hp 立即重算；
## - 不带 abilities 的旧调用完全不变；法天象地形态走内圈不叠加（可选）。

const MatchStateScript = preload("res://core/model/match_state.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const BoardStateScript = preload("res://core/model/board_state.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const StarRulesScript = preload("res://core/rules/star_rules.gd")
const MovementRulesScript = preload("res://core/rules/movement_rules.gd")
const MoveThresholdRulesScript = preload("res://core/rules/move_threshold_rules.gd")
const ConfigScript := preload("res://autoload/config_db.gd")

const STAR_SCALING := {"hp": [1.0, 2.0, 4.0], "atk": [1.0, 2.0, 4.0]}
const ABILITY_ID := "pang_zi_jianfei"
const MOVE_EFFECT_TYPE := "hp_threshold_move"


func _hero_def() -> Dictionary:
	return {
		"is_hero": true, "rarity": 0,
		"attack_pattern": "any", "move_pattern": "any",
		"stats": {"hp": 30, "atk": 1, "mov": 1, "rng": 1},
	}


func _state():
	var state = MatchStateScript.new()
	var ok: bool = state.setup(
		{
			"first_side": "player", "max_rounds": 30,
			"heroes": {"player": "h_p", "enemy": "h_e"},
			"star_scaling": STAR_SCALING,
		},
		{"h_p": _hero_def(), "h_e": _hero_def()},
		{
			"cols": 8, "rows": 8,
			"deployment": {"player": {"rows": [6, 7]}, "enemy": {"rows": [0, 1]}},
			"hero_start": {"player": {"col": 0, "row": 7}, "enemy": {"col": 7, "row": 0}},
		}
	)
	assert_true(ok, "state setup")
	MatchFlowScript.start_match(state)
	return state


func _load_db():
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	return db


func _add_unit(state, db, unit_id: String, piece_id: String, side: String,
		pos: Vector2i, star := 1):
	var piece: Dictionary = db.get_piece(piece_id)
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, piece_id, piece, side, pos, star)
	StarRulesScript.apply_to_unit(unit, piece, state.star_scaling)
	assert_true(state.board.place(unit_id, pos), "place %s at %s" % [unit_id, str(pos)])
	state.get_player(side).add_unit(unit)
	unit.entry_seq = state.next_entry_seq()
	return unit


func _board_unit(db, pos := Vector2i(3, 3), star := 1):
	var board = BoardStateScript.new()
	board.setup(8, 8)
	var piece: Dictionary = db.get_piece("pang_zi")
	var unit = BattleUnitScript.new()
	unit.setup_from_data("u_pz", "pang_zi", piece, "player", pos, star)
	StarRulesScript.apply_to_unit(unit, piece, STAR_SCALING)
	board.place("u_pz", pos)
	return {"board": board, "unit": unit}


func _effect(hp_percent := 50, mov := 3) -> Dictionary:
	return {"type": MOVE_EFFECT_TYPE, "hp_percent": hp_percent, "mov": mov}


func _ability(effect: Dictionary):
	return {
		"id": ABILITY_ID, "type": "passive", "trigger": "on_turn_start",
		"effects": [effect],
	}


func test_effective_mov_without_abilities_and_unrelated() -> void:
	var db = _load_db()
	var ctx = _board_unit(db)
	var unit = ctx["unit"]
	assert_eq(int(unit.mov), 1, "base mov 1")
	assert_eq(MoveThresholdRulesScript.effective_mov(unit), 1, "no abilities -> unit.mov")
	assert_eq(MoveThresholdRulesScript.effective_mov(unit, {}), 1, "empty abilities -> unit.mov")
	assert_eq(
		MoveThresholdRulesScript.effective_mov(unit, {"basic_attack": {"id": "basic_attack", "type": "basic"}}),
		1, "unrelated abilities -> unit.mov"
	)
	unit.hp = 1
	assert_eq(
		MoveThresholdRulesScript.effective_mov(unit, {"basic_attack": {"id": "basic_attack", "type": "basic"}}),
		1, "low hp but no matching passive -> unit.mov"
	)
	assert_eq(MoveThresholdRulesScript.effective_mov(null, db.abilities), 0, "null unit -> 0")
	var effect := MoveThresholdRulesScript.effect_for(db.get_ability(ABILITY_ID))
	assert_false(effect.is_empty(), "effect_for finds hp_threshold_move")
	assert_true(
		MoveThresholdRulesScript.effect_for({"type": "active", "effects": [_effect()]}).is_empty(),
		"active ability rejected"
	)
	db.free()


func test_threshold_met_integer_boundaries() -> void:
	var db = _load_db()
	var ctx = _board_unit(db)
	var unit = ctx["unit"]
	var effect := _effect(50, 3)
	unit.max_hp = 6
	unit.hp = 6
	assert_false(MoveThresholdRulesScript.threshold_met(unit, effect), "6/6 > 50%")
	unit.hp = 4
	assert_false(MoveThresholdRulesScript.threshold_met(unit, effect), "4/6 = 66% > 50%")
	unit.hp = 3
	assert_true(MoveThresholdRulesScript.threshold_met(unit, effect), "3/6 exactly 50% (inclusive)")
	unit.hp = 2
	assert_true(MoveThresholdRulesScript.threshold_met(unit, effect), "2/6 below 50%")
	unit.max_hp = 7
	unit.hp = 4
	assert_false(MoveThresholdRulesScript.threshold_met(unit, effect), "4/7 = 57.1% > 50%")
	unit.hp = 3
	assert_true(MoveThresholdRulesScript.threshold_met(unit, effect), "3/7 = 42.9% <= 50%")
	# 整数比较、不浮点：hp=1 / max_hp=2 = 50% 含等于；1/3 ≈ 33% 满足。
	unit.max_hp = 2
	unit.hp = 1
	assert_true(MoveThresholdRulesScript.threshold_met(unit, effect), "1/2 <= 50%")
	unit.max_hp = 3
	assert_true(MoveThresholdRulesScript.threshold_met(unit, effect), "1/3 <= 50%")
	# 自定义百分比 100：hp==max_hp 满足。
	var full_effect := _effect(100, 5)
	unit.max_hp = 6
	unit.hp = 6
	assert_true(MoveThresholdRulesScript.threshold_met(unit, full_effect), "100% includes full hp")
	assert_eq(MoveThresholdRulesScript.override_mov(unit, {"a": _ability(full_effect)}), 0,
		"unit without ability id 'a' not matched")
	assert_false(MoveThresholdRulesScript.threshold_met(unit, {}), "empty effect false")
	assert_false(MoveThresholdRulesScript.threshold_met(null, effect), "null unit false")
	# 防卫：max_hp<=0 / 已死单位（hp<=0）不触发；effective_mov 仍返回基础 mov。
	var dead_ctx = _board_unit(db, Vector2i(3, 3), 1)
	var dead_unit = dead_ctx["unit"]
	dead_unit.max_hp = 0
	dead_unit.hp = 0
	assert_false(MoveThresholdRulesScript.threshold_met(dead_unit, effect),
		"max_hp 0 does not satisfy threshold")
	assert_eq(MoveThresholdRulesScript.effective_mov(dead_unit, db.abilities), 1,
		"max_hp 0 keeps base mov")
	dead_unit.max_hp = 6
	dead_unit.hp = 0
	assert_false(MoveThresholdRulesScript.threshold_met(dead_unit, effect),
		"dead unit (hp 0) does not satisfy threshold")
	assert_eq(MoveThresholdRulesScript.effective_mov(dead_unit, db.abilities), 1,
		"dead unit (hp 0) keeps base mov")
	dead_unit.hp = -2
	assert_false(MoveThresholdRulesScript.threshold_met(dead_unit, effect),
		"dead unit (hp < 0) does not satisfy threshold")
	assert_eq(MoveThresholdRulesScript.effective_mov(dead_unit, db.abilities), 1,
		"dead unit (hp < 0) keeps base mov")
	db.free()


func test_effective_mov_curve_by_hp_and_star() -> void:
	var db = _load_db()
	var ctx = _board_unit(db, Vector2i(3, 3), 1)
	var unit = ctx["unit"]
	var abilities: Dictionary = db.abilities
	unit.hp = 6
	assert_eq(MoveThresholdRulesScript.effective_mov(unit, abilities), 1, "6/6 -> 1")
	unit.hp = 4
	assert_eq(MoveThresholdRulesScript.effective_mov(unit, abilities), 1, "4/6 (66%) -> 1")
	unit.hp = 3
	assert_eq(MoveThresholdRulesScript.effective_mov(unit, abilities), 3, "3/6 (50%) -> 3")
	unit.hp = 2
	assert_eq(MoveThresholdRulesScript.effective_mov(unit, abilities), 3, "2/6 -> 3")
	# 2★ max_hp 12：hp 7 -> 1；hp 6 -> 3。
	var ctx2 = _board_unit(db, Vector2i(3, 3), 2)
	var unit2 = ctx2["unit"]
	assert_eq(unit2.max_hp, 12, "2★ max_hp 12")
	unit2.hp = 7
	assert_eq(MoveThresholdRulesScript.effective_mov(unit2, abilities), 1, "7/12 > 50% -> 1")
	unit2.hp = 6
	assert_eq(MoveThresholdRulesScript.effective_mov(unit2, abilities), 3, "6/12 == 50% -> 3")
	# max mov 取大：基础 mov 3 时阈值不降低。
	unit.mov = 4
	unit.hp = 6
	assert_eq(MoveThresholdRulesScript.effective_mov(unit, abilities), 4, "base mov 4 stays 4")
	db.free()


func test_reachable_cells_and_find_path_and_can_move_to_with_abilities() -> void:
	var db = _load_db()
	var ctx = _board_unit(db, Vector2i(3, 3), 1)
	var board = ctx["board"]
	var unit = ctx["unit"]
	var abilities: Dictionary = db.abilities
	# 高血：仅 1 步（正交 4 格）。
	unit.hp = 6
	var high: Dictionary = MovementRulesScript.reachable_cells(board, unit, abilities)
	assert_eq(high.size(), 4, "high hp: 1-step orthogonal = 4 cells")
	assert_true(high.has(Vector2i(3, 2)), "adjacent reachable")
	assert_false(high.has(Vector2i(3, 1)), "2 steps not reachable at 1 mov")
	# 低血：3 步正交 BFS（8×8 中心）。
	unit.hp = 3
	var low: Dictionary = MovementRulesScript.reachable_cells(board, unit, abilities)
	assert_true(low.has(Vector2i(3, 0)), "3 steps forward reaches (3,0)")
	assert_true(low.has(Vector2i(0, 3)), "3 steps left reaches (0,3)")
	assert_true(low.has(Vector2i(3, 6)), "3 steps down reaches (3,6)")
	assert_true(low.has(Vector2i(6, 3)), "3 steps right reaches (6,3)")
	assert_false(low.has(Vector2i(4, 0)), "manhattan 4 unreachable")
	assert_false(low.has(Vector2i(0, 0)), "manhattan 6 unreachable")
	assert_false(low.has(Vector2i(3, 3)), "own cell excluded")
	assert_eq(low.size(), 24, "orthogonal 3-step diamond without walls: 4+8+12 = 24")
	# 不带 abilities 的旧调用不变。
	var legacy: Dictionary = MovementRulesScript.reachable_cells(board, unit)
	assert_eq(legacy.size(), 4, "legacy call without abilities stays base mov 1")
	# find_path / can_move_to 同样走 abilities。
	var path: Array[Vector2i] = MovementRulesScript.find_path(board, unit, Vector2i(3, 0), abilities)
	assert_eq(path.size(), 3, "path to 3 steps has 3 nodes")
	assert_eq(path[2], Vector2i(3, 0), "path ends at target")
	var short_path: Array[Vector2i] = MovementRulesScript.find_path(
		board, unit, Vector2i(3, 0)
	)
	assert_true(short_path.is_empty(), "legacy find_path without abilities empty")
	assert_true(MovementRulesScript.can_move_to(board, unit, Vector2i(3, 0), abilities),
		"can_move_to with abilities true")
	assert_false(MovementRulesScript.can_move_to(board, unit, Vector2i(3, 0)),
		"can_move_to legacy false")
	# 阻挡：正前方 1 格被占时不能穿过（(5,3) 曼哈顿 2 只能直走）。
	board.place("blocker", Vector2i(4, 3))
	var blocked: Dictionary = MovementRulesScript.reachable_cells(board, unit, abilities)
	assert_false(blocked.has(Vector2i(4, 3)), "occupied cell not reachable")
	assert_false(blocked.has(Vector2i(5, 3)), "cannot pass through blocker in 2 remaining steps")
	assert_true(blocked.has(Vector2i(4, 2)), "detour cell still reachable")
	var blocked_path: Array[Vector2i] = MovementRulesScript.find_path(
		board, unit, Vector2i(5, 3), abilities
	)
	assert_true(blocked_path.is_empty(), "find_path respects blocker")
	db.free()


func test_move_unit_uses_threshold_and_heal_restores_normal_mov() -> void:
	var db = _load_db()
	var abilities: Dictionary = db.abilities
	var ctx = _board_unit(db, Vector2i(3, 3), 1)
	var board = ctx["board"]
	var unit = ctx["unit"]
	unit.hp = 6
	assert_false(
		MovementRulesScript.move_unit(board, unit, Vector2i(3, 1), abilities),
		"high hp cannot move 2 steps"
	)
	assert_eq(unit.pos, Vector2i(3, 3), "failed move keeps position")
	unit.hp = 2
	assert_true(
		MovementRulesScript.move_unit(board, unit, Vector2i(3, 0), abilities),
		"low hp can move 3 steps"
	)
	assert_eq(unit.pos, Vector2i(3, 0), "unit moved 3 steps")
	assert_eq(board.unit_at(Vector2i(3, 0)), "u_pz", "board updated")
	assert_eq(board.unit_at(Vector2i(3, 3)), "", "old cell cleared")
	# 治疗后跨回 50% 自动恢复 1。
	var ctx2 = _board_unit(db, Vector2i(3, 3), 1)
	var unit2 = ctx2["unit"]
	unit2.hp = 3
	assert_eq(MoveThresholdRulesScript.effective_mov(unit2, abilities), 3, "3/6 -> 3")
	unit2.heal(1)
	assert_eq(unit2.hp, 4, "healed to 4")
	assert_eq(MoveThresholdRulesScript.effective_mov(unit2, abilities), 1, "4/6 -> back to 1")
	var ctx3 = _board_unit(db, Vector2i(3, 3), 1)
	var unit3 = ctx3["unit"]
	unit3.hp = 3
	unit3.heal(2)
	assert_eq(unit3.hp, 5, "healed to 5")
	assert_eq(MoveThresholdRulesScript.effective_mov(unit3, abilities), 1, "5/6 -> 1")
	db.free()


func test_dynamic_after_max_hp_changes() -> void:
	var db = _load_db()
	var abilities: Dictionary = db.abilities
	var ctx = _board_unit(db, Vector2i(3, 3), 1)
	var unit = ctx["unit"]
	unit.hp = 3
	assert_eq(MoveThresholdRulesScript.effective_mov(unit, abilities), 3, "3/6 -> 3")
	# 模拟三合 / 加成 / 沙盒调整 max_hp：7 时 hp 4 -> 1，hp 3 -> 3。
	unit.max_hp = 7
	unit.hp = 4
	assert_eq(MoveThresholdRulesScript.effective_mov(unit, abilities), 1, "4/7 -> 1")
	unit.hp = 3
	assert_eq(MoveThresholdRulesScript.effective_mov(unit, abilities), 3, "3/7 -> 3")
	# 犀玉「玉润」式 max_hp + hp 同步 +N 后仍按比例立即生效。
	unit.max_hp = 12
	unit.hp = 6
	assert_eq(MoveThresholdRulesScript.effective_mov(unit, abilities), 3, "6/12 -> 3")
	unit.hp = 7
	assert_eq(MoveThresholdRulesScript.effective_mov(unit, abilities), 1, "7/12 -> 1")
	# 真实 2★ 单位：StarRules 应用后 hp/max_hp 12，hp 6 -> 3。
	var ctx2 = _board_unit(db, Vector2i(3, 3), 2)
	var unit2 = ctx2["unit"]
	unit2.hp = 6
	assert_eq(MoveThresholdRulesScript.effective_mov(unit2, abilities), 3, "2★ 6/12 -> 3")
	db.free()
