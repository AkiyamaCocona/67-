extends "res://tests/test_case.gd"

## 法天象地（2026-12-19 定稿，台账 §0–§11 / decisions/0039）核心单测：
## 释放前置 / ×5 放大器与当前血 N10 折算 / 变回 / 9 格占位 / 平移 / 40 格攻击（含宝器射程加成 → 72 格）/
## 护罩与七十二变互斥 / 三头六臂挂起恢复 / 内卷面板增益 / 出售 / 救命毫毛 / 快照 format 26。

const MatchStateScript = preload("res://core/model/match_state.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const StarRulesScript = preload("res://core/rules/star_rules.gd")
const FatianRulesScript = preload("res://core/rules/fatian_rules.gd")
const FatianRulesDataScript = preload("res://core/rules/fatian_rules_data.gd")
const AttackRulesScript = preload("res://core/rules/attack_rules.gd")
const TargetingRulesScript = preload("res://core/rules/targeting_rules.gd")
const MovementRulesScript = preload("res://core/rules/movement_rules.gd")
const CloudRulesScript = preload("res://core/rules/cloud_rules.gd")
const ActionRulesScript = preload("res://core/rules/action_rules.gd")
const MergeRulesScript = preload("res://core/rules/merge_rules.gd")
const SellRulesScript = preload("res://core/rules/sell_rules.gd")
const ProtectionShieldRulesScript = preload("res://core/rules/protection_shield_rules.gd")
const QishierRulesScript = preload("res://core/rules/qishier_rules.gd")
const PassiveRulesScript = preload("res://core/rules/passive_rules.gd")
const HaomaoRulesScript = preload("res://core/rules/haomao_rules.gd")
const KeywordRulesScript = preload("res://core/rules/keyword_rules.gd")
const SnapshotScript = preload("res://core/net/match_snapshot.gd")
const HuoyanRulesScript := preload("res://core/rules/huoyan_rules.gd")
const CombatResolutionScript := preload("res://core/rules/combat_resolution.gd")
const ShopPoolRulesScript := preload("res://core/rules/shop_pool_rules.gd")
const TreasureRulesScript := preload("res://core/rules/treasure_rules.gd")

const FATIAN_ID := "monkey_enhance_fatiang"
const QISHIER_ID := "monkey_enhance_qishier"
const HUADI_ID := "monkey_enhance_huadi"
const SANTOU_ID := "monkey_enhance_santou"
const HAOMAO_ID := "monkey_enhance_haomao"


func _hero_def() -> Dictionary:
	return {
		"is_hero": true,
		"rarity": 0,
		"attack_pattern": "any",
		"stats": {"hp": 30, "atk": 1, "mov": 1, "rng": 1},
	}


func _monkey_def() -> Dictionary:
	return {
		"id": "monkey_king",
		"is_hero": false,
		"rarity": 3,
		"cost": 3,
		"attack_pattern": "forward_arc",
		"move_pattern": "airwalk",
		"abilities": ["basic_attack", "monkey_somersault_cloud"],
		"traits": ["first_strike"],
		"tags": ["monkey"],
		"stats": {"hp": 3, "atk": 3, "mov": 2, "rng": 1},
		"flags": {"shop_eligible": true, "sellable": true},
	}


func _blade_def() -> Dictionary:
	return {
		"id": "ink_blade",
		"is_hero": false,
		"rarity": 2,
		"cost": 3,
		"attack_pattern": "any",
		"move_pattern": "orthogonal",
		"abilities": ["basic_attack"],
		"stats": {"hp": 10, "atk": 4, "mov": 2, "rng": 2},
		"flags": {"shop_eligible": true, "sellable": true},
	}


func _ability() -> Dictionary:
	return {
		"id": FATIAN_ID,
		"type": "enhancement",
		"gold_cost": 3,
		"action_cost": "action",
		"target": {"selector": "self", "global": false},
		"effects": [{
			"type": "fatian_form",
			"amplifier": 5,
			"rounding": "ceil",
			"min": 1,
			"footprint_radius": 1,
			"attack_radius": 3,
			"move_radius": 1,
			"landing": {"radius": 1, "allow_pickup_ground": true},
			"revert": {"gold_cost": 0, "action_cost": "action"},
			"suspend_action_quotas": true,
		}],
	}


func _huadi_ability() -> Dictionary:
	return {
		"id": HUADI_ID,
		"type": "enhancement",
		"gold_cost": 5,
		"action_cost": "action",
		"target": {"selector": "friendly_board_any", "global": true, "exclude_self": true},
		"effects": [{"type": "protection_shield", "duration_turns": 5, "hero_duration_turns": 2}],
	}


func _qishier_ability() -> Dictionary:
	return {
		"id": QISHIER_ID,
		"type": "enhancement",
		"gold_cost": 3,
		"action_cost": "action",
		"effects": [{"type": "transform", "duration_turns": 3}],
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
			"cols": 8, "rows": 8,
			"deployment": {"player": {"rows": [6, 7]}, "enemy": {"rows": [0, 1]}},
			"hero_start": {"player": {"col": 3, "row": 7}, "enemy": {"col": 4, "row": 0}},
		}
	)
	assert_true(ok, "state setup")
	MatchFlowScript.start_match(state)
	state.get_player("player").gold = 100
	state.get_player("enemy").gold = 100
	return state


func _add_unit(state, side: String, unit_id: String, def: Dictionary, pos: Vector2i, star := 1):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, str(def.get("id", "test")), def, side, pos, star)
	unit.entry_seq = state.next_entry_seq()
	StarRulesScript.apply_to_unit(unit, def, state.star_scaling)
	state.get_player(side).add_unit(unit)
	assert_true(state.board.place(unit_id, pos), "place " + unit_id)
	return unit


func _monkey(state, pos: Vector2i, side := "player", unit_id := "p_monkey", star := 3):
	var monkey = _add_unit(state, side, unit_id, _monkey_def(), pos, star)
	monkey.set_enhancements([FATIAN_ID])
	return monkey


func _treasures() -> Dictionary:
	return {
		"dinghai_shenzhen": {
			"id": "dinghai_shenzhen",
			"unique": true,
			"effects": [{
				"type": "attack_modifier",
				"range_bonus": 1,
				"ignore_taunt": true,
				"damage_type": "true",
			}],
		},
	}


func _cast(state, monkey, treasures: Dictionary = {}) -> Dictionary:
	var result: Dictionary = FatianRulesScript.apply(
		state, monkey.battle_unit_id, _ability(), treasures
	)
	assert_true(
		bool(result.get("ok", false)),
		"cast ok: " + str(result.get("error_code", ""))
	)
	return result


func _footprint_cells(center: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			out.append(center + Vector2i(dx, dy))
	return out


# ---------------------------------------------------------------------------
# 释放前置
# ---------------------------------------------------------------------------

func test_cast_checks_gold_action_summoning_and_transform() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 4))

	state.get_player("player").gold = 0
	assert_eq(FatianRulesScript.check(state, monkey, _ability()), "ERR_NOT_ENOUGH_GOLD", "gold gate")
	state.get_player("player").gold = 100

	monkey.has_acted_this_turn = true
	assert_eq(FatianRulesScript.check(state, monkey, _ability()), "ERR_CANNOT_ACT", "acted gate")
	monkey.has_acted_this_turn = false

	monkey.entered_board_this_turn = true
	assert_eq(FatianRulesScript.check(state, monkey, _ability()), "ERR_CANNOT_ACT", "summoning sick")
	monkey.entered_board_this_turn = false

	monkey.add_timed_effect("transform", "player", 3, {})
	assert_eq(FatianRulesScript.check(state, monkey, _ability()), "ERR_ALREADY_TRANSFORMED", "no transform")
	monkey.remove_timed_effects("transform")

	assert_eq(FatianRulesScript.check(state, monkey, _ability()), "", "ready")


func test_cast_requires_all_eight_ring_cells_stepable() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 4))
	var blocker = _add_unit(state, "player", "p_blade", _blade_def(), Vector2i(4, 4))
	assert_eq(
		FatianRulesScript.check(state, monkey, _ability()), "ERR_OCCUPIED",
		"ring occupied by other unit"
	)
	var result: Dictionary = FatianRulesScript.apply(state, monkey.battle_unit_id, _ability())
	assert_false(bool(result.get("ok", false)), "cast rejected")
	assert_eq(monkey.atk, 12, "atk unchanged on failure")
	assert_eq(state.get_player("player").gold, 100, "gold unchanged on failure")

	state.board.remove_at(blocker.pos)
	state.get_player("player").remove_unit(blocker.battle_unit_id)
	assert_eq(FatianRulesScript.check(state, monkey, _ability()), "", "ring clear")


func test_cast_picks_up_ground_treasure_in_ring_before_expanding() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 4))
	assert_true(
		state.board.place_ground_treasure(
			"dinghai_shenzhen", Vector2i(3, 3), ["monkey_enhance_yinshen"]
		),
		"place ground treasure in ring"
	)
	assert_eq(FatianRulesScript.check(state, monkey, _ability()), "", "ground is stepable for monkey")
	_cast(state, monkey)
	assert_false(state.board.has_ground_treasure(Vector2i(3, 3)), "ground cleared")
	assert_true(monkey.has_treasure_id("dinghai_shenzhen"), "treasure equipped")
	assert_true(monkey.has_enhancement("monkey_enhance_yinshen"), "enhancement inherited")
	assert_eq(state.board.unit_at(Vector2i(3, 3)), monkey.battle_unit_id, "ring cell occupied")


# ---------------------------------------------------------------------------
# ×5 放大器 / 当前血 N10 折算 / 变回
# ---------------------------------------------------------------------------

func test_validation_failure_has_no_side_effects_i1() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 4))
	# 内圈放一枚可拾取宝器（前置可踩），护罩先套上；外圈（切比雪夫 2）放阻挡单位，
	# 用 footprint_radius=2 / move_radius=1 的测试技能让「展开校验」失败。
	assert_true(
		state.board.place_ground_treasure(
			"dinghai_shenzhen", Vector2i(3, 3), ["monkey_enhance_yinshen"]
		),
		"ground treasure in inner ring"
	)
	monkey.add_timed_effect("protection_shield", "player", 5, {
		"caster_id": "p_caster", "cell": monkey.pos,
	})
	_add_unit(state, "enemy", "e_blocker", _blade_def(), Vector2i(5, 4))
	var wide := _ability()
	var effects: Array = wide.get("effects", [])
	var effect: Dictionary = effects[0]
	effect["footprint_radius"] = 2
	effects[0] = effect
	wide["effects"] = effects

	assert_eq(FatianRulesScript.check(state, monkey, wide), "", "precondition passes")
	var gold_before: int = state.get_player("player").gold
	var atk_before: int = monkey.atk
	var seq_before: int = state.fatian_seq
	var result: Dictionary = FatianRulesScript.apply(state, monkey.battle_unit_id, wide)
	assert_false(bool(result.get("ok", false)), "wide footprint rejected")
	assert_eq(str(result.get("error_code", "")), "ERR_OCCUPIED", "validation error code")

	# I1：校验失败不得产生任何副作用。
	assert_true(state.board.has_ground_treasure(Vector2i(3, 3)), "treasure NOT picked up")
	assert_true(monkey.has_protection_shield(), "shield NOT broken")
	assert_eq(state.get_player("player").gold, gold_before, "gold unchanged")
	assert_eq(monkey.atk, atk_before, "panel unchanged")
	assert_false(FatianRulesDataScript.is_active(monkey), "no form activated")
	assert_eq(state.board.unit_at(Vector2i(2, 4)), "", "no footprint placed")
	assert_eq(state.fatian_seq, seq_before, "no event recorded")


func test_amplifier_scales_panel_and_current_hp() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 4), "player", "p_monkey", 3)
	assert_eq(monkey.max_hp, 12, "base max_hp")
	assert_eq(monkey.atk, 12, "base atk")
	_cast(state, monkey)
	assert_eq(monkey.max_hp, 60, "5x max_hp")
	assert_eq(monkey.atk, 60, "5x atk")
	assert_eq(monkey.hp, 60, "5x current hp")
	var form: Dictionary = monkey.fatian_form
	assert_eq(int(form.get("base_atk", 0)), 12, "underlying atk unchanged")
	assert_eq(int(form.get("base_max_hp", 0)), 12, "underlying max_hp unchanged")
	assert_eq(int(form.get("base_hp", 0)), 12, "underlying hp recorded")


func test_panel_buffs_amplify_and_negative_buffs_reserved() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 4))
	_cast(state, monkey)
	PassiveRulesScript.apply_option(monkey, {"hp": 2, "atk": 2, "weight": 100})
	assert_eq(monkey.max_hp, 70, "positive hp buff x5")
	assert_eq(monkey.atk, 70, "positive atk buff x5")
	assert_eq(monkey.hp, 70, "current hp grows with buff")
	FatianRulesDataScript.add_panel_bonus(monkey, -2, -2)
	assert_eq(monkey.max_hp, 60, "negative panel buff x5")
	assert_eq(monkey.atk, 60, "negative atk buff x5")
	assert_eq(monkey.hp, 60, "negative current hp x5")


func test_hp_writeback_ceil_and_revert_uses_written_back_hp() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 4))
	_cast(state, monkey)
	monkey.take_damage(7)
	assert_eq(monkey.hp, 53, "amplified hp after damage")
	assert_eq(int(monkey.fatian_form.get("base_hp", 0)), 10, "12 - ceil(7/5)=10")
	monkey.heal(6)
	assert_eq(monkey.hp, 59, "amplified hp after heal")
	assert_eq(int(monkey.fatian_form.get("base_hp", 0)), 12, "10 + ceil(6/5)=12")

	monkey.take_damage(20)
	assert_eq(int(monkey.fatian_form.get("base_hp", 0)), 8, "12 - ceil(20/5)=8")
	MatchFlowScript.begin_turn(state)
	var result: Dictionary = FatianRulesScript.revert(state, monkey.battle_unit_id)
	assert_true(bool(result.get("ok", false)), "revert ok")
	assert_eq(monkey.atk, 12, "panel restored")
	assert_eq(monkey.max_hp, 12, "max restored")
	assert_eq(monkey.hp, 8, "revert uses written-back hp, not pre-form 12")


func test_writeback_floor_is_one_and_death_uses_amplified_hp() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 4))
	_cast(state, monkey)
	monkey.take_damage(59)
	assert_eq(int(monkey.fatian_form.get("base_hp", 0)), 1, "floor at 1")
	assert_true(monkey.is_alive(), "still 1 hp on amplified layer")
	monkey.take_damage(1)
	assert_false(monkey.is_alive(), "death judged on amplified layer")
	assert_eq(int(monkey.fatian_form.get("base_hp", 0)), 1, "underlying floor 1")


func test_haomao_reverts_form_then_refills_original_panel_hp() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 4))
	monkey.set_enhancements([FATIAN_ID, HAOMAO_ID])
	var origins: Dictionary = monkey.enhancement_origins
	origins[HAOMAO_ID] = monkey.battle_unit_id
	monkey.enhancement_origins = origins
	_cast(state, monkey)
	monkey.take_damage(100)
	assert_true(bool(monkey.haomao_rescue_pending), "haomao intercepted")
	MatchFlowScript.resolve_deaths(state)
	assert_true(bool(monkey.haomao_spent), "haomao spent")
	assert_false(FatianRulesDataScript.is_active(monkey), "form reverted by haomao")
	assert_eq(int(state.haomao_events[0].get("full_hp", 0)), 12, "full panel M, not 5M")
	assert_false(state.get_player("player").units.has(monkey.battle_unit_id), "moved to bench")
	assert_eq(state.board.unit_at(Vector2i(3, 4)), "", "center released")


# ---------------------------------------------------------------------------
# 9 格占位 / 变回释放 / 出售
# ---------------------------------------------------------------------------

func test_footprint_occupies_nine_cells_and_counts_as_one_piece() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 4))
	assert_eq(state.get_player("player").board_piece_count(), 1, "one before cast")
	_cast(state, monkey)
	assert_eq(state.get_player("player").board_piece_count(), 1, "still one after cast")
	for cell in _footprint_cells(Vector2i(3, 4)):
		assert_eq(state.board.unit_at(cell), monkey.battle_unit_id, "unit_at 9 cells")
		assert_true(state.board.is_occupied(cell), "is_occupied 9 cells")
	var other = _add_unit(state, "enemy", "e_blade", _blade_def(), Vector2i(7, 6))
	assert_eq(state.get_player("player").board_piece_count(), 1, "friendly count unchanged")
	assert_eq(state.get_player("enemy").board_piece_count(), 1, "enemy count")
	assert_false(
		state.board.place_ground_treasure("dinghai_shenzhen", Vector2i(2, 4)),
		"ground treasure cannot enter footprint"
	)
	assert_false(
		state.board.place("p_extra", Vector2i(4, 5)),
		"other unit cannot enter footprint"
	)


func test_revert_releases_ring_and_lands_back_at_center() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 4))
	_cast(state, monkey)
	MatchFlowScript.begin_turn(state)
	FatianRulesScript.revert(state, monkey.battle_unit_id)
	assert_eq(state.board.unit_at(Vector2i(3, 4)), monkey.battle_unit_id, "center kept")
	for cell in _footprint_cells(Vector2i(3, 4)):
		if cell == Vector2i(3, 4):
			continue
		assert_eq(state.board.unit_at(cell), "", "ring released")
	assert_eq(monkey.pos, Vector2i(3, 4), "center unchanged")


func test_sell_from_footprint_cell_releases_all_nine_and_returns_by_star() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 4))
	_cast(state, monkey)
	var pieces := {"monkey_king": _monkey_def()}
	# 返池口径：3★ 猴哥按原身份返 9 份（池 0→9、shop_owned 9→0）。
	ShopPoolRulesScript.ensure_pool(state, {
		"slots": 5, "refresh_cost": 1, "draw_mode": "flat_copies",
		"copies_by_rarity": {"1": 20, "2": 18, "3": 16, "4": 14, "5": 12},
		"entries": [{"piece_id": "monkey_king"}],
	}, pieces)
	state.shop_pool.remaining["monkey_king"] = 0
	state.get_player("player").shop_owned["monkey_king"] = 9
	var gold_before: int = state.get_player("player").gold
	var result: Dictionary = SellRulesScript.sell_unit(
		state, "player", monkey.battle_unit_id, pieces, 1
	)
	assert_true(bool(result.get("ok", false)), "sell ok")
	assert_eq(int(result.get("returned", 0)), 9, "3-star returns 9 copies")
	assert_eq(int(state.shop_pool.remaining.get("monkey_king", 0)), 9, "pool refilled by 9")
	assert_eq(int(state.get_player("player").shop_owned.get("monkey_king", 0)), 0, "owned copies consumed")
	assert_eq(result.get("star", 0), 3, "returned at original star")
	assert_eq(state.get_player("player").gold, gold_before + 1, "1 gold")
	for cell in _footprint_cells(Vector2i(3, 4)):
		assert_eq(state.board.unit_at(cell), "", "all nine released")
	assert_false(state.get_player("player").units.has(monkey.battle_unit_id), "unit removed")


func test_merge_skips_fatian_units() -> void:
	var state = _state()
	var m1 = _monkey(state, Vector2i(3, 4), "player", "p_m1")
	var m2 = _monkey(state, Vector2i(5, 5), "player", "p_m2")
	var m3 = _monkey(state, Vector2i(6, 6), "player", "p_m3")
	# 三枚中一枚处于法天象地 → 不参与三合
	_cast(state, m1)
	var pieces := {"monkey_king": _monkey_def()}
	var result: Dictionary = MergeRulesScript.try_merge(state, "player", "monkey_king", 3, pieces)
	assert_eq((result.get("merges", []) as Array).size(), 0, "fatian unit skipped in merge")


# ---------------------------------------------------------------------------
# 移动（方案乙内圈 / 平移 1 格 / 全空判定）
# ---------------------------------------------------------------------------

func test_move_green_cells_are_inner_ring_with_full_occupancy() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 4))
	_cast(state, monkey)
	var cells: Array[Vector2i] = FatianRulesScript.move_cells(state, monkey)
	assert_eq(cells.size(), 8, "all 8 inner-ring candidates")
	assert_true(cells.has(Vector2i(4, 4)), "right candidate")
	# 外部单位挡住 (4,4) 的新 3×3（含 (5,4)）
	_add_unit(state, "enemy", "e_blade", _blade_def(), Vector2i(5, 4))
	cells = FatianRulesScript.move_cells(state, monkey)
	assert_false(cells.has(Vector2i(4, 4)), "blocked by new 3x3 occupant")
	assert_true(cells.has(Vector2i(2, 4)), "left candidate still valid")


func test_edge_move_candidate_out_of_board_not_selectable() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(1, 1))
	_cast(state, monkey)
	var cells: Array[Vector2i] = FatianRulesScript.move_cells(state, monkey)
	assert_false(cells.has(Vector2i(0, 1)), "new 3x3 would be off board")
	assert_true(cells.has(Vector2i(2, 1)), "inward candidate ok")


func test_move_translates_nine_cells_and_costs_action() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 4))
	_cast(state, monkey)
	MatchFlowScript.begin_turn(state)
	var result: Dictionary = FatianRulesScript.move(state, monkey.battle_unit_id, Vector2i(4, 4))
	assert_true(bool(result.get("ok", false)), "move ok")
	assert_eq(monkey.pos, Vector2i(4, 4), "center moved 1 step")
	assert_eq(state.board.unit_at(Vector2i(2, 3)), "", "old-only cell freed")
	assert_eq(state.board.unit_at(Vector2i(5, 4)), monkey.battle_unit_id, "new cell occupied")
	for cell in _footprint_cells(Vector2i(3, 4)):
		# 轴向平移 1 格：新旧重叠 = 6 格（x=3/4 的 3 行），x=2 的 3 格释放。
		if cell.x >= 3:
			assert_eq(state.board.unit_at(cell), monkey.battle_unit_id, "overlap preserved")
		else:
			assert_eq(state.board.unit_at(cell), "", "old-only cell freed")
	assert_true(monkey.has_acted_this_turn, "action consumed")
	assert_false(ActionRulesScript.can_attack(monkey), "cannot attack after move")


func test_diagonal_move_overlap_is_four_cells() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 4))
	_cast(state, monkey)
	MatchFlowScript.begin_turn(state)
	assert_true(
		bool((FatianRulesScript.move(state, monkey.battle_unit_id, Vector2i(4, 5))).get("ok", false)),
		"diagonal move ok"
	)
	# 对角平移 (3,4)→(4,5)：新 3×3 = 列 3..5 / 行 4..6，与旧重叠 4 格（列 3..4 / 行 4..5）。
	for cell in _footprint_cells(Vector2i(3, 4)):
		var in_new: bool = cell.x >= 3 and cell.y >= 4
		if in_new:
			assert_eq(state.board.unit_at(cell), monkey.battle_unit_id, "diagonal overlap preserved")
		else:
			assert_eq(state.board.unit_at(cell), "", "diagonal old-only freed")
	assert_eq(state.board.unit_at(Vector2i(5, 6)), monkey.battle_unit_id, "diagonal new corner")
	assert_eq(state.board.unit_at(Vector2i(2, 3)), "", "old corner freed")


# ---------------------------------------------------------------------------
# 攻击（40 格 / 嘲讽 / 英雄）
# ---------------------------------------------------------------------------

func test_attack_range_is_forty_cells_excluding_own_footprint() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 4))
	_cast(state, monkey)
	var cells: Array[Vector2i] = TargetingRulesScript.attack_cells(monkey)
	assert_eq(cells.size(), 40, "7x7 minus 3x3 = 40")
	for cell in _footprint_cells(Vector2i(3, 4)):
		assert_false(cells.has(cell), "own 3x3 not a target")
	assert_true(cells.has(Vector2i(6, 4)), "chebyshev 3 included")
	assert_false(cells.has(Vector2i(7, 4)), "chebyshev 4 excluded")
	assert_true(TargetingRulesScript.is_in_attack_range_to_cell(monkey, Vector2i(3, 1)), "hero at 3 range")


# ---------------------------------------------------------------------------
# 法天象地攻击范围吃宝器射程加成（2026-12-20 用户拍板 5a/5b/5c/5d）
# ---------------------------------------------------------------------------

func test_attack_radius_without_treasure_is_forty_cells() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 4))
	var treasures := _treasures()
	_cast(state, monkey, treasures)
	assert_eq(int((monkey.fatian_form as Dictionary).get("attack_radius", 0)), 3, "base radius 3")
	assert_eq(int((monkey.fatian_form as Dictionary).get("base_attack_radius", 0)), 3, "base recorded")
	var cells: Array[Vector2i] = TargetingRulesScript.attack_cells(monkey, treasures)
	assert_eq(cells.size(), (2 * 3 + 1) * (2 * 3 + 1) - 3 * 3, "(2R+1)^2 - 3x3 = 40")


func test_attack_radius_with_dinghai_uses_formula_not_handwritten_number() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 4))
	var treasures := _treasures()
	monkey.equip_treasure("dinghai_shenzhen")
	_cast(state, monkey, treasures)
	var form: Dictionary = monkey.fatian_form
	assert_eq(int(form.get("attack_radius", 0)), 4, "effective radius = 3 + range_bonus 1")
	assert_eq(int(form.get("base_attack_radius", 0)), 3, "base radius retained for recompute")
	var cells: Array[Vector2i] = TargetingRulesScript.attack_cells(monkey, treasures)
	var r := int(form.get("attack_radius", 0))
	assert_eq(cells.size(), (2 * r + 1) * (2 * r + 1) - 3 * 3, "(2R+1)^2 - 3x3 = 72")
	assert_eq(cells.size(), 72, "chebyshev 4 ring: 81 - 9 = 72, not the 78 typo")
	assert_true(cells.has(Vector2i(7, 4)), "chebyshev 4 included")
	assert_false(cells.has(Vector2i(8, 4)), "chebyshev 5 excluded")
	for cell in _footprint_cells(Vector2i(3, 4)):
		assert_false(cells.has(cell), "own 3x3 not a target")
	assert_true(
		TargetingRulesScript.is_in_attack_range_to_cell(monkey, Vector2i(7, 4), treasures),
		"in-range check uses effective radius"
	)
	assert_false(
		TargetingRulesScript.is_in_attack_range_to_cell(monkey, Vector2i(8, 4), treasures),
		"out-of-range at chebyshev 5"
	)


func test_attack_radius_recomputes_from_base_when_treasure_equipped_later() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 4))
	var treasures := _treasures()
	_cast(state, monkey, treasures)  # 展开时无宝器
	monkey.equip_treasure("dinghai_shenzhen")
	var cells: Array[Vector2i] = TargetingRulesScript.attack_cells(monkey, treasures)
	assert_eq(cells.size(), 72, "host recomputes base 3 + current treasure bonus 1")


func test_treasure_ignore_taunt_applies_in_fatian_form() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 4))
	var treasures := _treasures()
	monkey.equip_treasure("dinghai_shenzhen")
	_cast(state, monkey, treasures)
	var taunter = _add_unit(state, "enemy", "e_taunt", _blade_def(), Vector2i(3, 2))
	taunter.set_keyword("taunt", 1)
	var other = _add_unit(state, "enemy", "e_other", _blade_def(), Vector2i(3, 1))
	MatchFlowScript.begin_turn(state)
	assert_true(TreasureRulesScript.attack_ignores_taunt(monkey, treasures), "ignore taunt flag set")
	assert_true(AttackRulesScript.taunt_targets(state, monkey, treasures).is_empty(), "no taunt block")
	var targets: Dictionary = AttackRulesScript.attack_targets(state, monkey, treasures)
	assert_true(targets.values().has("e_taunt"), "taunter still a legal target")
	assert_true(targets.values().has("e_other"), "non-taunter also targetable with dinghai")
	# 对照：无宝器时嘲讽照常拦截（定稿 §9）。
	var plain = _state()
	var plain_monkey = _monkey(plain, Vector2i(3, 4))
	_cast(plain, plain_monkey)
	var plain_taunter = _add_unit(plain, "enemy", "e_taunt", _blade_def(), Vector2i(3, 2))
	plain_taunter.set_keyword("taunt", 1)
	_add_unit(plain, "enemy", "e_other", _blade_def(), Vector2i(3, 1))
	MatchFlowScript.begin_turn(plain)
	assert_eq(AttackRulesScript.attack_targets(plain, plain_monkey).size(), 1, "taunt blocks without treasure")


func test_treasure_true_damage_applies_in_fatian_form() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 4))
	var treasures := _treasures()
	monkey.equip_treasure("dinghai_shenzhen")
	_cast(state, monkey, treasures)
	assert_true(TreasureRulesScript.attack_has_true_damage(monkey, treasures), "true damage flag in form")
	var target = _add_unit(state, "enemy", "e_true", _blade_def(), Vector2i(4, 2))
	target.set_keyword("damage_cut", 4)
	MatchFlowScript.begin_turn(state)
	var result: Dictionary = AttackRulesScript.apply_attack(
		state, monkey.battle_unit_id, target.battle_unit_id, treasures
	)
	assert_true(bool(result.get("ok", false)), "attack ok: " + str(result.get("error_code", "")))
	assert_true(bool(result.get("true_damage", false)), "true_damage reported")
	# 真伤跳过 damage_cut：面板 atk 60 全额结算，不被减到 56。
	assert_eq(int(result.get("damage", 0)), 60, "true damage ignores damage_cut")


func test_treasure_not_suspended_in_fatian_form() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 4))
	var treasures := _treasures()
	monkey.equip_treasure("dinghai_shenzhen")
	_cast(state, monkey, treasures)
	assert_eq(monkey.active_treasure_id(), "dinghai_shenzhen", "treasure active during form")
	assert_eq(int((monkey.fatian_form as Dictionary).get("attack_radius", 0)), 4, "bonus applied")
	MatchFlowScript.begin_turn(state)
	assert_true(bool((FatianRulesScript.revert(state, monkey.battle_unit_id)).get("ok", false)), "revert ok")
	assert_eq(monkey.active_treasure_id(), "dinghai_shenzhen", "treasure still active after revert")


func test_taunt_blocks_attacks_and_hero_uses_rarity_damage() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 4))
	_cast(state, monkey)
	var taunter = _add_unit(state, "enemy", "e_taunt", _blade_def(), Vector2i(3, 2))
	taunter.set_keyword("taunt", 1)
	# 英雄从 (4,0) 移到距中心 3 格的 (3,1)，确保在 40 格范围内。
	var enemy_hero = state.get_hero("enemy")
	state.board.move(enemy_hero.pos, Vector2i(3, 1))
	enemy_hero.pos = Vector2i(3, 1)
	MatchFlowScript.begin_turn(state)
	var targets: Dictionary = AttackRulesScript.attack_targets(state, monkey)
	assert_eq(targets.size(), 1, "only taunter targetable")
	assert_true(targets.values().has("e_taunt"), "taunter selected")
	var hero_target = state.get_hero("enemy")
	assert_eq(
		AttackRulesScript.damage_for(state, monkey, hero_target),
		int(monkey.rarity),
		"hero damage by rarity, not 5x atk"
	)
	assert_true(
		AttackRulesScript.blocked_by_taunt(state, monkey, hero_target),
		"hero attack blocked by taunt"
	)
	taunter.set_keyword("taunt", 0)
	targets = AttackRulesScript.attack_targets(state, monkey)
	assert_true(targets.values().has(hero_target.battle_unit_id), "hero targetable without taunt")


# ---------------------------------------------------------------------------
# 互斥 / 三头六臂 / 内卷 / 救命毫毛
# ---------------------------------------------------------------------------

func test_shield_breaks_on_cast_and_cannot_be_recast_on_fatian_unit() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 4))
	var caster = _add_unit(state, "player", "p_caster", _blade_def(), Vector2i(7, 6))
	caster.set_enhancements([HUADI_ID])
	monkey.add_timed_effect("protection_shield", "player", 5, {
		"caster_id": "p_caster", "cell": monkey.pos,
	})
	assert_true(monkey.has_protection_shield(), "shield before cast")
	_cast(state, monkey)
	assert_false(monkey.has_protection_shield(), "shield broken by cast")
	assert_eq(state.shield_events[0].get("reason", ""), "fatian_form", "independent reason")
	MatchFlowScript.begin_turn(state)
	assert_false(
		ProtectionShieldRulesScript.can_target(state, caster, monkey, _huadi_ability()),
		"cannot shield fatian unit"
	)


func test_qishier_exclusions_and_form_cancel_on_transform() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 4))
	var other = _add_unit(state, "player", "p_other", _monkey_def(), Vector2i(6, 6))
	other.set_enhancements([QISHIER_ID])
	_cast(state, monkey)
	MatchFlowScript.begin_turn(state)
	assert_false(
		QishierRulesScript.can_target(state, other, monkey, _qishier_ability()),
		"fatian unit is not a valid transform target"
	)
	# 法天象地单位自己释放七十二变 → 放大层撤销
	monkey.set_enhancements([FATIAN_ID, QISHIER_ID])
	monkey.add_timed_effect("transform", "player", 3, {})
	monkey.remove_timed_effects("transform")
	var result: Dictionary = QishierRulesScript.apply(
		state, monkey.battle_unit_id, "p_other", _qishier_ability()
	)
	assert_true(bool(result.get("ok", false)), "qishier cast ok")
	assert_false(FatianRulesDataScript.is_active(monkey), "form cancelled")
	assert_true(monkey.is_transformed(), "transform active")
	assert_eq(state.board.unit_at(Vector2i(2, 4)), "", "ring released")


func test_cloud_unavailable_during_form() -> void:
	var state = _state()
	# 敌方英雄挪出内圈，保证释放前置成立。
	var enemy_hero = state.get_hero("enemy")
	state.board.move(enemy_hero.pos, Vector2i(7, 0))
	enemy_hero.pos = Vector2i(7, 0)
	var monkey = _monkey(state, Vector2i(3, 1))
	var cloud := {
		"id": "monkey_somersault_cloud",
		"type": "active",
		"gold_cost": 0,
		"effects": [{"type": "cloud_move"}],
	}
	assert_eq(CloudRulesScript.check(state, monkey, cloud), "", "cloud usable before form")
	_cast(state, monkey)
	assert_eq(
		CloudRulesScript.check(state, monkey, cloud), "ERR_CANNOT_ACT",
		"cloud blocked during form"
	)
	MatchFlowScript.begin_turn(state)
	FatianRulesScript.revert(state, monkey.battle_unit_id)
	assert_eq(CloudRulesScript.check(state, monkey, cloud), "", "cloud restored after revert")


func test_cannot_cast_fatian_while_transformed() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 4))
	monkey.add_timed_effect("transform", "player", 3, {})
	assert_eq(
		FatianRulesScript.check(state, monkey, _ability()), "ERR_ALREADY_TRANSFORMED",
		"no fatian in transform"
	)


func test_santou_suspended_and_restored_without_rollback_of_used_categories() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 4))
	monkey.enable_action_categories(["move", "attack", "action_skill"])
	monkey.mark_attack()
	monkey.set_enhancements([FATIAN_ID, SANTOU_ID])
	_cast(state, monkey)
	assert_false(ActionRulesScript.uses_separate_quotas(monkey), "santou suspended in form")
	FatianRulesDataScript.revert(monkey)
	assert_true(ActionRulesScript.uses_separate_quotas(monkey), "santou restored")
	assert_eq(int(monkey.attacks_made_this_turn), 1, "used attack category not rolled back")


# ---------------------------------------------------------------------------
# 快照 format（当前 34，ACCEPTED [33,34]；本组用例名保留历史 format26 命名）
# ---------------------------------------------------------------------------

func test_snapshot_format26_fatian_roundtrip_and_backward_compat() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 4))
	_cast(state, monkey)
	var snap: Dictionary = SnapshotScript.capture(state)
	assert_eq(int(snap.get("format", 0)), 34, "format 34")
	assert_true(SnapshotScript.is_valid(snap), "snapshot valid")
	var fatian_info: Dictionary = {}
	# units 顺序按 players 字典：英雄先，monkey 在后；用 id 精确查。
	for entry in snap.get("units", []):
		if str(entry.get("id", "")) == monkey.battle_unit_id:
			fatian_info = entry.get("fatian", {})
	assert_true(bool(fatian_info.get("active", false)), "fatian captured active")
	assert_eq(int(fatian_info.get("mult", 0)), 5, "mult captured")
	assert_eq((snap.get("board_cells", []) as Array).size(), 11, "9 fatian cells + 2 heroes")
	assert_eq(int(snap.get("fatian_seq", 0)), 1, "cast event seq")

	var mirror = _state()
	assert_true(SnapshotScript.apply(snap, mirror), "apply format 34")
	var copied = mirror.find_unit(monkey.battle_unit_id)
	assert_true(copied.fatian_active, "mirror fatian active")
	assert_eq(copied.atk, 60, "mirror amplified panel")
	assert_eq(mirror.board.unit_at(Vector2i(3, 4)), monkey.battle_unit_id, "mirror center")
	assert_eq(mirror.board.unit_at(Vector2i(2, 4)), monkey.battle_unit_id, "mirror ring")

	# format 33 旧快照缺新字段仍可通过校验并 apply（32 及更早被 [33,34] 拒收）。
	var old := snap.duplicate(true)
	old["format"] = 33
	old.erase("attack_seq")
	old.erase("attack_events")
	old.erase("counterattack_seq")
	old.erase("counterattack_events")
	old.erase("walls")
	old.erase("wall_seq")
	old.erase("wall_events")
	old.erase("misdirect_seq")
	old.erase("misdirect_events")
	old.erase("confusion_seq")
	old.erase("confusion_events")
	old.erase("dodge_seq")
	old.erase("dodge_events")
	assert_true(SnapshotScript.is_valid(old), "legacy format 33 snapshot still valid")
	assert_true(SnapshotScript.apply(old, mirror), "legacy format 33 snapshot still applies")


func test_snapshot_format26_carries_effective_attack_radius_without_double_count() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 4))
	var treasures := _treasures()
	monkey.equip_treasure("dinghai_shenzhen")
	_cast(state, monkey, treasures)
	var snap: Dictionary = SnapshotScript.capture(state)
	assert_eq(int(snap.get("format", 0)), 34, "format 34")
	var info: Dictionary = {}
	for entry in snap.get("units", []):
		if str(entry.get("id", "")) == monkey.battle_unit_id:
			info = entry.get("fatian", {})
	assert_eq(int(info.get("attack_radius", 0)), 4, "snapshot carries effective radius 4")
	assert_false(info.has("base_attack_radius"), "base radius not public")
	assert_true(SnapshotScript.is_valid(snap), "format 34 snapshot valid")

	var mirror = _state()
	assert_true(SnapshotScript.apply(snap, mirror), "apply format 34")
	var copied = mirror.find_unit(monkey.battle_unit_id)
	assert_eq(int((copied.fatian_form as Dictionary).get("attack_radius", 0)), 4, "mirror effective radius")
	# 客机 form 无 base_attack_radius，按快照有效值算高亮/命中，不重复叠加宝器加成。
	assert_eq(TargetingRulesScript.attack_cells(copied, treasures).size(), 72, "client uses effective value only")
	assert_true(
		TargetingRulesScript.is_in_attack_range_to_cell(copied, Vector2i(7, 4), treasures),
		"client range check uses effective value"
	)

	# format 33 旧快照缺新事件字段照常通过（32 及更早被 [33,34] 拒收）。
	var old := snap.duplicate(true)
	old["format"] = 33
	old.erase("attack_seq")
	old.erase("attack_events")
	old.erase("counterattack_seq")
	old.erase("counterattack_events")
	old.erase("walls")
	old.erase("wall_seq")
	old.erase("wall_events")
	old.erase("misdirect_seq")
	old.erase("misdirect_events")
	old.erase("confusion_seq")
	old.erase("confusion_events")
	old.erase("dodge_seq")
	old.erase("dodge_events")
	assert_true(SnapshotScript.is_valid(old), "legacy format 33 snapshot still valid")
	assert_true(SnapshotScript.apply(old, mirror), "legacy format 33 snapshot still applies")


func test_snapshot_rejects_invalid_fatian_state_and_board_cells() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 4))
	_cast(state, monkey)
	var snap: Dictionary = SnapshotScript.capture(state)
	var bad := snap.duplicate(true)
	for entry in bad.get("units", []):
		if str(entry.get("id", "")) == monkey.battle_unit_id:
			entry["fatian"]["active"] = "yes"
	assert_false(SnapshotScript.is_valid(bad), "fatian.active must be bool")
	var bad_cells := snap.duplicate(true)
	bad_cells["board_cells"][0]["unit_id"] = "no_such_unit"
	assert_false(SnapshotScript.is_valid(bad_cells), "board cell unit_id must exist")

# ---------------------------------------------------------------------------
# tester 补测（2026-12-19）：变回负例 / 不乘数值族 / 不可拾取拒绝 / 死亡清格
# ---------------------------------------------------------------------------

func test_revert_rejects_summoning_sick_and_immobilized() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 4))
	_cast(state, monkey)
	# 释放已耗行动；隔离出门控条件，避免负例因「已行动」误过。
	monkey.has_acted_this_turn = false
	monkey.action_skill_used_this_turn = false
	assert_eq(int(state.board.footprint_of(monkey.battle_unit_id).size()), 9, "9 cells before")

	# 召唤失调不能变回（定稿 §6）
	monkey.entered_board_this_turn = true
	assert_eq(FatianRulesScript.check_revert(state, monkey), "ERR_CANNOT_ACT", "summoning sick cannot revert")
	var sick: Dictionary = FatianRulesScript.revert(state, monkey.battle_unit_id)
	assert_false(bool(sick.get("ok", false)), "sick revert rejected")
	monkey.entered_board_this_turn = false

	# 定身不能变回（按整枚单位判定，不看 blocks 内容）
	monkey.add_timed_effect("immobilize", "enemy", 1, {})
	assert_eq(FatianRulesScript.check_revert(state, monkey), "ERR_CANNOT_ACT", "immobilized cannot revert")
	var stuck: Dictionary = FatianRulesScript.revert(state, monkey.battle_unit_id)
	assert_false(bool(stuck.get("ok", false)), "immobilized revert rejected")

	# 两次拒绝都是纯拒绝：形态 / 9 格 / 面板 / 金币 / 事件不变
	assert_true(FatianRulesScript.is_active(monkey), "form still active")
	assert_eq(int(state.board.footprint_of(monkey.battle_unit_id).size()), 9, "9 cells still held")
	assert_eq(monkey.atk, 60, "atk unchanged")
	assert_eq(monkey.max_hp, 60, "max_hp unchanged")
	assert_eq(state.get_player("player").gold, 97, "gold unchanged")
	assert_eq(int(state.fatian_seq), 1, "no extra event")

	# 正例对照：清掉限制后允许变回
	monkey.remove_timed_effects("immobilize")
	monkey.has_acted_this_turn = false
	assert_eq(FatianRulesScript.check_revert(state, monkey), "", "revert allowed once free")


func test_huoyan_bonus_and_damage_cut_not_amplified() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 4))
	_cast(state, monkey)
	assert_eq(monkey.atk, 60, "panel atk 12 x 5")

	# 火眼 +2 是伤害期加成，不随面板 ×5：60 → 62（不是 70）。
	var target = _add_unit(state, "enemy", "e_huoyan_fatian", _blade_def(), Vector2i(3, 1))
	monkey.begin_mark(target.battle_unit_id, 3)
	assert_eq(HuoyanRulesScript.bonus_for(monkey, target), 2, "huoyan bonus +2")
	assert_eq(AttackRulesScript.damage_for(state, monkey, target), 62, "60 + 2, not 60 + 10")

	# 减伤 N 不随面板 ×5：60 → 58（不是 50）。
	target.set_keyword("damage_cut", 2)
	var res: Dictionary = CombatResolutionScript.resolve_basic_attack(state, monkey, target, 60)
	assert_eq(int(res.get("damage_cut", 0)), 2, "damage_cut 2 not scaled to 10")
	assert_eq(int(res.get("reported_damage", 0)), 58, "60 - 2, not 60 - 10")


func test_thorns_and_heal_not_amplified() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 4))
	_cast(state, monkey)
	monkey.take_damage(20)  # 放大层 hp 40，底层 12 - ceil(20/5) = 8
	assert_eq(monkey.hp, 40, "amplified hp after damage")
	assert_eq(int(monkey.fatian_form.get("base_hp", 0)), 8, "base hp written back")

	# 治疗 T 不乘：heal(5) 放大层只回 5（不是 25），底层回写 ceil(5/5)=1。
	var healed: int = monkey.heal(5)
	assert_eq(healed, 5, "heal not scaled to 25")
	assert_eq(monkey.hp, 45, "amplified hp +5 only")
	assert_eq(int(monkey.fatian_form.get("base_hp", 0)), 9, "base +ceil(5/5)=1")

	# 荆棘 N 不乘：目标荆棘 3 → 攻击者只掉 3（不是 15）。
	var thorns_target = _add_unit(state, "enemy", "e_thorns_fatian", _blade_def(), Vector2i(3, 1))
	thorns_target.set_keyword("thorns", 3)
	var res: Dictionary = CombatResolutionScript.resolve_basic_attack(state, monkey, thorns_target, 60)
	assert_eq(int(res.get("reflected_value", 0)), 3, "thorns 3 not scaled to 15")
	assert_eq(monkey.hp, 42, "lost 3 only, not 15")


func test_lifesteal_not_amplified() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 4))
	_cast(state, monkey)
	monkey.take_damage(20)  # hp 40，留出回血空间
	monkey.set_keyword("lifesteal", 1)
	var target = _add_unit(state, "enemy", "e_life_fatian", _blade_def(), Vector2i(3, 1))
	var res: Dictionary = CombatResolutionScript.resolve_basic_attack(state, monkey, target, 60)
	# 目标 hp 10 → hp_lost 10；吸血按实际掉血回 10（不是 50）。
	assert_eq(int(res.get("healed", 0)), 10, "lifesteal heals hp_lost 10, not 50")
	assert_eq(monkey.hp, 50, "40 + 10, not 40 + 50")


func test_cast_rejects_unpickable_ground_in_ring() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 4))
	assert_true(
		state.board.place_ground_treasure("dinghai_shenzhen", Vector2i(3, 3), []),
		"ground treasure in ring"
	)
	var ability: Dictionary = _ability()
	var effects: Array = (ability.get("effects", []) as Array).duplicate(true)
	effects[0]["landing"]["allow_pickup_ground"] = false
	ability["effects"] = effects
	assert_false(
		FatianRulesScript.is_stepable(state, monkey, Vector2i(3, 3), effects[0]),
		"unpickable ground is not stepable"
	)
	assert_eq(
		FatianRulesScript.precondition_fail_cell(state, monkey, effects[0]),
		Vector2i(3, 3), "fail cell reported"
	)
	assert_eq(FatianRulesScript.check(state, monkey, ability), "ERR_OCCUPIED", "cast rejected")
	var result: Dictionary = FatianRulesScript.apply(state, monkey.battle_unit_id, ability)
	assert_false(bool(result.get("ok", false)), "apply rejected")
	assert_eq(monkey.atk, 12, "atk unchanged")
	assert_eq(state.get_player("player").gold, 100, "gold unchanged")
	assert_true(state.board.has_ground_treasure(Vector2i(3, 3)), "ground treasure kept")


func test_death_releases_nine_cell_footprint() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 4))
	_cast(state, monkey)
	monkey.take_damage(60)
	assert_false(monkey.is_alive(), "dead on amplified layer")
	assert_true(monkey.pending_death, "pending death flagged")
	var removed: Array = MatchFlowScript.resolve_deaths(state)
	assert_true(removed.has(monkey.battle_unit_id), "unit removed by death check")
	assert_false(state.get_player("player").units.has(monkey.battle_unit_id), "unit gone from player")
	for cell in _footprint_cells(Vector2i(3, 4)):
		assert_eq(state.board.unit_at(cell), "", "cell released: " + str(cell))