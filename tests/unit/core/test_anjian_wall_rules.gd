extends "res://tests/test_case.gd"

## 保安 2★/3★ 主动技能「安检」与安检墙（2026-12-28，spec_baoan_anjian / decisions/0046）：
## 星解锁 / 施放前置与零副作用 / 4C 切比雪夫与空格 / 1×3·1×2·1×1 与共享血池 /
## 攻击墙校验与伤害 / 墙不触发单位联动 / 摧毁 / 移动阻挡与己方穿越 / 归属生命周期 /
## 三合转绑（多面墙、bench/pending）/ 七十二变 / 重赛清空 / 数据驱动。

const MatchStateScript := preload("res://core/model/match_state.gd")
const BoardStateScript := preload("res://core/model/board_state.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const AnjianWallRulesScript := preload("res://core/rules/anjian_wall_rules.gd")
const AnjianWallRulesDataScript := preload("res://core/rules/anjian_wall_rules_data.gd")
const AbilityUnlockRulesScript := preload("res://core/rules/ability_unlock_rules.gd")
const ActionRulesScript := preload("res://core/rules/action_rules.gd")
const AttackRulesScript := preload("res://core/rules/attack_rules.gd")
const MovementRulesScript := preload("res://core/rules/movement_rules.gd")
const DeploymentRulesScript := preload("res://core/rules/deployment_rules.gd")
const MergeRulesScript := preload("res://core/rules/merge_rules.gd")
const QishierRulesScript := preload("res://core/rules/qishier_rules.gd")
const SellRulesScript := preload("res://core/rules/sell_rules.gd")
const StarRulesScript := preload("res://core/rules/star_rules.gd")
const BattleRNGScript := preload("res://core/rng/battle_rng.gd")
const ConfigScript := preload("res://autoload/config_db.gd")

const STAR_SCALING := {"hp": [1.0, 2.0, 4.0], "atk": [1.0, 2.0, 4.0]}
const ANJIAN_ID := "bao_an_anjian"
const QISHIER_ID := "monkey_enhance_qishier"
const SPAWN_KEYS := ["type", "wall_id", "owner_id", "owner_side", "cells", "hp", "max_hp"]
const DAMAGED_KEYS := [
	"type", "wall_id", "owner_id", "owner_side", "attacker_id", "target_cell",
	"cells", "damage", "hp", "max_hp", "ranged",
]
const DESTROYED_KEYS := ["type", "wall_id", "owner_id", "owner_side", "cells"]


func _hero_def() -> Dictionary:
	return {
		"is_hero": true,
		"rarity": 0,
		"attack_pattern": "any",
		"move_pattern": "any",
		"stats": {"hp": 30, "atk": 10, "mov": 1, "rng": 1},
	}


func _bao_def() -> Dictionary:
	return {
		"id": "bao_an",
		"is_hero": false,
		"rarity": 2,
		"attack_pattern": "any",
		"move_pattern": "orthogonal",
		"abilities": ["basic_attack"],
		"ability_unlocks": [{"ability": ANJIAN_ID, "min_star": 2}],
		"traits": ["counterattack"],
		"stats": {"hp": 12, "atk": 2, "mov": 1, "rng": 2},
		"flags": {"copyable": true, "sellable": true, "benchable": true},
	}


func _ability() -> Dictionary:
	return {
		"id": ANJIAN_ID,
		"schema_version": 3,
		"name_key": "ability.bao_an_anjian.name",
		"description_key": "ability.bao_an_anjian.desc",
		"type": "active",
		"gold_cost": 1,
		"action_cost": "action",
		"target": {
			"selector": "empty_cell", "pattern": "chebyshev", "range": 4, "exclude_self": true,
		},
		"effects": [{
			"type": "wall_placement",
			"wall_cells": 3,
			"hp_per_cell": 30,
			"max_active_per_caster": 1,
			"blocks_enemy_movement": true,
			"ally_pass_through": true,
		}],
	}


func _ability_v2() -> Dictionary:
	var ability := _ability()
	ability["description_key_by_star"] = {"3": "ability.bao_an_anjian.desc_star3"}
	var effect: Dictionary = (ability["effects"] as Array)[0]
	effect["wall_cells_by_star"] = {"2": 3, "3": 5}
	effect["hp_per_cell_by_star"] = {"2": 30, "3": 60}
	return ability


func _qishier_ability() -> Dictionary:
	return {
		"id": QISHIER_ID,
		"type": "enhancement",
		"gold_cost": 3,
		"action_cost": "action",
		"target": {"selector": "any_board_non_hero", "global": true},
		"effects": [{"type": "transform", "duration_turns": 3, "copy": "current_state"}],
	}


func _unit_def(stats: Dictionary, traits: Array = [], move_pattern := "orthogonal") -> Dictionary:
	return {
		"is_hero": false,
		"rarity": 1,
		"attack_pattern": "any",
		"move_pattern": move_pattern,
		"abilities": ["basic_attack"],
		"traits": traits,
		"stats": stats,
	}


func _state():
	var state = MatchStateScript.new()
	var ok: bool = state.setup(
		{
			"first_side": "player",
			"max_rounds": 30,
			"heroes": {"player": "h_p", "enemy": "h_e"},
			"star_scaling": STAR_SCALING,
		},
		{"h_p": _hero_def(), "h_e": _hero_def()},
		{
			"cols": 8,
			"rows": 8,
			"deployment": {"player": {"rows": [6, 7]}, "enemy": {"rows": [0, 1]}},
			"hero_start": {
				"player": {"col": 0, "row": 7}, "enemy": {"col": 7, "row": 0},
			},
		}
	)
	assert_true(ok, "state setup")
	MatchFlowScript.start_match(state)
	state.get_player("player").gold = 100
	state.get_player("enemy").gold = 100
	state.get_player("player").ensure_bench()
	state.get_player("enemy").ensure_bench()
	return state


func _add_unit(state, side: String, unit_id: String, def: Dictionary, cell: Vector2i, star := 1):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, str(def.get("id", "test_piece")), def, side, cell, star)
	if def.has("id"):
		StarRulesScript.apply_to_unit(unit, def, STAR_SCALING)
	unit.entry_seq = state.next_entry_seq()
	state.get_player(side).add_unit(unit)
	assert_true(state.board.place(unit_id, cell), "place unit %s at %s" % [unit_id, str(cell)])
	return unit


func _add_bao(state, unit_id: String, cell: Vector2i, side := "player", star := 2):
	return _add_unit(state, side, unit_id, _bao_def(), cell, star)


func _add_attacker(
	state, unit_id: String, side: String, cell: Vector2i,
	atk := 2, rng := 1, traits: Array = []
):
	return _add_unit(
		state, side, unit_id,
		_unit_def({"hp": 20, "atk": atk, "mov": 3, "rng": rng}, traits),
		cell
	)


func _cast(state, caster_id: String, center: Vector2i, ability: Dictionary = {}) -> Dictionary:
	var ab: Dictionary = ability if not ability.is_empty() else _ability()
	return AnjianWallRulesScript.apply(state, caster_id, ab, center)


func _ready_caster(unit) -> void:
	if unit == null:
		return
	unit.has_acted_this_turn = false
	unit.action_skill_used_this_turn = false
	unit.entered_board_this_turn = false
	unit.summoned_this_turn = false
	unit.attacks_made_this_turn = 0
	unit.moved_this_turn = false


func _reset_attack(unit) -> void:
	if unit == null:
		return
	unit.has_acted_this_turn = false
	unit.attacks_made_this_turn = 0
	unit.entered_board_this_turn = false


func _place_wall(
	state, wall_id: String, owner_id: String, owner_side: String, cells: Array,
	hp := -1, max_hp := -1, blocks_enemy := true, ally_pass := true
) -> bool:
	var actual_hp := hp if hp > 0 else 30 * cells.size()
	var actual_max := max_hp if max_hp > 0 else actual_hp
	return state.board.place_wall(
		wall_id, owner_id, owner_side, cells, actual_hp, actual_max, blocks_enemy, ally_pass
	)


func _sorted_keys(dict: Dictionary) -> Array:
	var keys: Array = []
	for key in dict:
		keys.append(str(key))
	keys.sort()
	return keys


func _assert_event_keys(event: Dictionary, expected: Array, label: String) -> void:
	var sorted_expected: Array = expected.duplicate()
	sorted_expected.sort()
	assert_eq(_sorted_keys(event), sorted_expected, "%s exact fields" % label)


func _treasures() -> Dictionary:
	return {
		"dinghai_shenzhen": {
			"id": "dinghai_shenzhen",
			"type": "treasure",
			"unique": true,
			"effects": [{
				"type": "attack_modifier", "range_bonus": 1, "ignore_taunt": true,
				"damage_type": "true",
			}],
		},
	}


# ---------------------------------------------------------------------------
# 1. 星解锁
# ---------------------------------------------------------------------------

func test_unlock_star_abilities_on_battle_unit() -> void:
	var piece := _bao_def()
	var expectations := [
		[1, ["basic_attack"]],
		[2, ["basic_attack", ANJIAN_ID]],
		[3, ["basic_attack", ANJIAN_ID]],
	]
	for pair in expectations:
		var star: int = pair[0]
		var unit = BattleUnitScript.new()
		unit.setup_from_data("u_%d" % star, "bao_an", piece, "player", Vector2i(0, 0), star)
		assert_eq(unit.abilities, pair[1], "%d★ abilities" % star)
	assert_eq(AbilityUnlockRulesScript.abilities_for_star(piece, 1), ["basic_attack"], "1★ rules")
	assert_eq(
		AbilityUnlockRulesScript.abilities_for_star(piece, 2),
		["basic_attack", ANJIAN_ID], "2★ rules"
	)
	assert_eq(
		AbilityUnlockRulesScript.abilities_for_star(piece, 3),
		["basic_attack", ANJIAN_ID], "3★ rules"
	)
	assert_false(
		AbilityUnlockRulesScript.has_unlock_entry(piece, ANJIAN_ID, 1), "1★ no unlock entry"
	)
	assert_true(
		AbilityUnlockRulesScript.has_unlock_entry(piece, ANJIAN_ID, 2), "2★ unlock entry"
	)
	assert_false(
		AbilityUnlockRulesScript.has_unlock_entry(piece, "basic_attack", 2),
		"base ability is not an unlock entry"
	)


func test_unlock_rules_old_data_and_invalid_entries_ignored() -> void:
	var old_piece := {"abilities": ["basic_attack", "other", "basic_attack"]}
	assert_eq(
		AbilityUnlockRulesScript.abilities_for_star(old_piece, 3),
		["basic_attack", "other"], "old data unchanged (deduped base order)"
	)
	var piece := {
		"abilities": ["basic_attack", "cloud"],
		"ability_unlocks": [
			{"ability": "cloud", "min_star": 1},
			{"ability": "star3_only", "min_star": 3},
			{"ability": "star2_only", "min_star": 2.0},
			{"ability": "", "min_star": 2},
			{"ability": "bad_min_zero", "min_star": 0},
			{"ability": "bad_min_four", "min_star": 4},
			{"ability": "bad_min_frac", "min_star": 1.5},
			{"ability": "bad_min_str", "min_star": "2"},
			{"ability": "bad_missing_min"},
			"not_a_dict",
		],
	}
	assert_eq(
		AbilityUnlockRulesScript.abilities_for_star(piece, 1),
		["basic_attack", "cloud"], "1★ base + unlock min 1 (deduped)"
	)
	assert_eq(
		AbilityUnlockRulesScript.abilities_for_star(piece, 2),
		["basic_attack", "cloud", "star2_only"], "2★ adds min 2 only in order"
	)
	assert_eq(
		AbilityUnlockRulesScript.abilities_for_star(piece, 3),
		["basic_attack", "cloud", "star3_only", "star2_only"], "3★ adds unlocked entries in array order"
	)
	assert_true(AbilityUnlockRulesScript.is_valid_unlock({"ability": "x", "min_star": 2}), "valid entry")
	assert_false(AbilityUnlockRulesScript.is_valid_unlock({"ability": "x", "min_star": 0}), "min 0 invalid")
	assert_false(AbilityUnlockRulesScript.is_valid_unlock({"ability": "", "min_star": 2}), "empty ability invalid")
	assert_false(AbilityUnlockRulesScript.is_valid_unlock({"ability": "x", "min_star": 1.5}), "fraction invalid")
	assert_false(AbilityUnlockRulesScript.is_valid_unlock("x"), "non-dict invalid")
	var unit = BattleUnitScript.new()
	unit.setup_from_data("old", "old_piece", old_piece, "player", Vector2i(0, 0), 2)
	assert_eq(unit.abilities, ["basic_attack", "other"], "BattleUnit old data unchanged")


func test_merge_unlocks_anjian_for_2_and_3_star() -> void:
	var pieces := {"bao_an": _bao_def()}
	var state = _state()
	var player = state.get_player("player")
	for i in 3:
		player.set_bench_piece(i, "bao_an", 1)
	var merged: Dictionary = MergeRulesScript.try_merge(state, "player", "bao_an", 1, pieces)
	assert_true(bool(merged.get("ok", false)), "1★ -> 2★ merge ok")
	var bench_index := int(((merged.get("merges", []) as Array)[0] as Dictionary).get("index", -1))
	var deployed: Dictionary = DeploymentRulesScript.deploy_from_bench(
		state, "player", bench_index, Vector2i(1, 6), pieces
	)
	assert_true(bool(deployed.get("ok", false)), "deploy 2★ ok")
	var two_star = state.find_unit(str(deployed.get("unit_id", "")))
	assert_true(two_star != null, "2★ unit exists")
	if two_star != null:
		assert_eq(two_star.abilities, ["basic_attack", ANJIAN_ID], "2★ has anjian")

	var state3 = _state()
	var player3 = state3.get_player("player")
	for i in 3:
		player3.set_bench_piece(i, "bao_an", 2)
	var merged3: Dictionary = MergeRulesScript.try_merge(state3, "player", "bao_an", 2, pieces)
	assert_true(bool(merged3.get("ok", false)), "2★ -> 3★ merge ok")
	var index3 := int(((merged3.get("merges", []) as Array)[0] as Dictionary).get("index", -1))
	var deployed3: Dictionary = DeploymentRulesScript.deploy_from_bench(
		state3, "player", index3, Vector2i(1, 6), pieces
	)
	assert_true(bool(deployed3.get("ok", false)), "deploy 3★ ok")
	var three_star = state3.find_unit(str(deployed3.get("unit_id", "")))
	assert_true(three_star != null, "3★ unit exists")
	if three_star != null:
		assert_eq(three_star.abilities, ["basic_attack", ANJIAN_ID], "3★ keeps anjian")


# ---------------------------------------------------------------------------
# 2. 施放前置拒绝
# ---------------------------------------------------------------------------

func test_cast_preconditions_turn_phase_pending_and_side() -> void:
	var state = _state()
	var bao = _add_bao(state, "p_bao", Vector2i(3, 6))
	var ability := _ability()
	# Not current side (enemy side when player is active).
	var enemy_bao = _add_bao(state, "e_bao", Vector2i(4, 2), "enemy", 2)
	var res := _cast(state, "e_bao", Vector2i(4, 3), ability)
	assert_eq(str(res.get("error_code", "")), AnjianWallRulesScript.ERR_NOT_YOUR_TURN, "not your turn")
	# Phase / pending / match over.
	state.phase = "TURN_END"
	res = _cast(state, "p_bao", Vector2i(3, 4), ability)
	assert_eq(str(res.get("error_code", "")), AnjianWallRulesScript.ERR_PHASE, "phase reject")
	state.phase = "TURN_ACTIONS"
	state.pending_merge = {"side": "player", "piece_id": "bao_an", "star": 2}
	res = _cast(state, "p_bao", Vector2i(3, 4), ability)
	assert_eq(str(res.get("error_code", "")), AnjianWallRulesScript.ERR_PENDING_MERGE, "pending merge")
	state.pending_merge = {}
	state.pending_chest = {"side": "player", "index": 0}
	res = _cast(state, "p_bao", Vector2i(3, 4), ability)
	assert_eq(str(res.get("error_code", "")), AnjianWallRulesScript.ERR_PENDING_CHEST, "pending chest")
	state.pending_chest = {}
	state.winner = "player"
	res = _cast(state, "p_bao", Vector2i(3, 4), ability)
	assert_eq(str(res.get("error_code", "")), AnjianWallRulesScript.ERR_PHASE, "match over reject")
	state.winner = ""
	assert_eq(state.wall_events.size(), 0, "no events on rejected casts")
	assert_eq(int(state.get_player("player").gold), 100, "no gold spent")
	assert_false(bao.has_acted_this_turn, "no action spent")
	assert_false(enemy_bao.has_acted_this_turn, "enemy untouched")


func test_cast_rejects_bad_caster_and_ability() -> void:
	var state = _state()
	assert_eq(
		str(_cast(state, "missing", Vector2i(3, 4)).get("error_code", "")),
		AnjianWallRulesScript.ERR_NO_CASTER, "missing caster"
	)
	var hero = state.get_hero("player")
	var hero_res := AnjianWallRulesScript.apply(state, str(hero.battle_unit_id), _ability(), Vector2i(1, 4))
	assert_true(
		str(hero_res.get("error_code", "")) in [
			AnjianWallRulesScript.ERR_NO_CASTER, AnjianWallRulesScript.ERR_NO_ABILITY,
		],
		"hero cannot cast"
	)
	var one_star = _add_bao(state, "p_bao_1", Vector2i(3, 6), "player", 1)
	var res := _cast(state, "p_bao_1", Vector2i(3, 4))
	assert_eq(str(res.get("error_code", "")), AnjianWallRulesScript.ERR_NO_ABILITY, "1★ no ability")
	assert_false(one_star.abilities.has(ANJIAN_ID), "1★ lacks anjian")
	var two_star = _add_bao(state, "p_bao_2", Vector2i(4, 6))
	var no_effect_ability := _ability()
	no_effect_ability["effects"] = [{"type": "something_else", "gold_cost": 0}]
	res = _cast(state, "p_bao_2", Vector2i(4, 4), no_effect_ability)
	assert_eq(str(res.get("error_code", "")), AnjianWallRulesScript.ERR_NO_EFFECT, "no wall effect")
	var wrong_id := _ability()
	wrong_id["id"] = "other_ability"
	res = _cast(state, "p_bao_2", Vector2i(4, 4), wrong_id)
	assert_eq(str(res.get("error_code", "")), AnjianWallRulesScript.ERR_NO_ABILITY, "not owned ability")
	var dead = _add_bao(state, "p_bao_dead", Vector2i(5, 6))
	dead.hp = 0
	res = _cast(state, "p_bao_dead", Vector2i(5, 4), _ability())
	assert_eq(str(res.get("error_code", "")), AnjianWallRulesScript.ERR_NO_CASTER, "dead caster")
	assert_false(two_star.has_acted_this_turn, "no side effect")
	assert_eq(state.wall_events.size(), 0, "no events")


func test_cast_rejects_gold_action_sick_immobilize_and_existing_wall() -> void:
	var state = _state()
	var bao = _add_bao(state, "p_bao", Vector2i(3, 6))
	var player = state.get_player("player")
	player.gold = 0
	var res := _cast(state, "p_bao", Vector2i(3, 4))
	assert_eq(str(res.get("error_code", "")), AnjianWallRulesScript.ERR_NOT_ENOUGH_GOLD, "no gold")
	player.gold = 100
	bao.has_acted_this_turn = true
	res = _cast(state, "p_bao", Vector2i(3, 4))
	assert_eq(str(res.get("error_code", "")), AnjianWallRulesScript.ERR_CANNOT_ACT, "already acted")
	bao.has_acted_this_turn = false
	bao.entered_board_this_turn = true
	res = _cast(state, "p_bao", Vector2i(3, 4))
	assert_eq(str(res.get("error_code", "")), AnjianWallRulesScript.ERR_CANNOT_ACT, "summoning sick")
	bao.entered_board_this_turn = false
	bao.add_timed_effect("immobilize", "player", 1, {"blocks": ["move", "attack", "action_skill", "free_skill"]})
	res = _cast(state, "p_bao", Vector2i(3, 4))
	assert_eq(str(res.get("error_code", "")), AnjianWallRulesScript.ERR_CANNOT_ACT, "immobilized")
	bao.remove_timed_effects("immobilize", false)
	# First cast succeeds, second (with action reset) blocked by own wall.
	res = _cast(state, "p_bao", Vector2i(3, 4))
	assert_true(bool(res.get("ok", false)), "first cast ok")
	_ready_caster(bao)
	player.gold = 100
	res = _cast(state, "p_bao", Vector2i(3, 2))
	assert_eq(str(res.get("error_code", "")), AnjianWallRulesScript.ERR_WALL_EXISTS, "own wall exists")
	assert_eq(player.gold, 100, "failed second cast keeps gold")
	assert_false(bao.has_acted_this_turn, "failed second cast keeps action")
	assert_eq(state.wall_events.size(), 1, "only first spawn event")


func test_failed_cast_has_zero_side_effects() -> void:
	var state = _state()
	var bao = _add_bao(state, "p_bao", Vector2i(3, 6))
	var player = state.get_player("player")
	player.gold = 50
	# Occupied center (put a unit on target cell).
	_add_attacker(state, "blocker", "enemy", Vector2i(3, 4))
	var res := _cast(state, "p_bao", Vector2i(3, 4))
	assert_eq(str(res.get("error_code", "")), AnjianWallRulesScript.ERR_OCCUPIED, "occupied center")
	assert_eq(player.gold, 50, "gold unchanged")
	assert_false(bao.has_acted_this_turn, "acted unchanged")
	assert_false(bao.action_skill_used_this_turn, "skill used unchanged")
	assert_eq(state.wall_events.size(), 0, "events empty")
	assert_eq(state.wall_seq, 0, "seq unchanged")
	assert_eq(state.next_wall_serial, 1, "serial unchanged")
	assert_true(state.board.wall_ids().is_empty(), "board has no walls")
	# Invalid cell (too far) also zero side effects.
	res = _cast(state, "p_bao", Vector2i(3, 0))
	assert_eq(str(res.get("error_code", "")), AnjianWallRulesScript.ERR_INVALID_CELL, "too far")
	assert_eq(player.gold, 50, "gold unchanged too far")
	assert_false(bao.has_acted_this_turn, "acted unchanged too far")
	assert_eq(state.next_wall_serial, 1, "serial unchanged too far")


# ---------------------------------------------------------------------------
# 3. 范围与空格
# ---------------------------------------------------------------------------

func test_target_cells_chebyshev_4_and_excludes_self_occupied() -> void:
	var state = _state()
	var bao = _add_bao(state, "p_bao", Vector2i(0, 0))
	var cells: Array[Vector2i] = AnjianWallRulesScript.target_cells(state, bao, _ability())
	# 0..4 x 0..4 = 25 cells, minus self (0,0) = 24; (7,0) enemy hero is out of range.
	assert_eq(cells.size(), 24, "chebyshev radius 4 cell count")
	assert_false(cells.has(Vector2i(0, 0)), "self excluded")
	assert_true(cells.has(Vector2i(4, 4)), "distance 4 included")
	assert_true(cells.has(Vector2i(4, 0)), "edge distance 4 included")
	assert_false(cells.has(Vector2i(5, 0)), "distance 5 excluded")
	assert_false(cells.has(Vector2i(0, 5)), "distance 5 row excluded")
	var blocker = _add_attacker(state, "blocker", "enemy", Vector2i(2, 2))
	cells = AnjianWallRulesScript.target_cells(state, bao, _ability())
	assert_eq(cells.size(), 23, "occupied cell excluded from highlight")
	assert_false(cells.has(blocker.pos), "blocker cell not offered")
	# 4C center also sees outside 4C for neighbor expansion (checked on cast below).
	assert_true(blocker != null, "blocker setup")


func test_cast_cell_range_boundaries_and_self_out_of_board() -> void:
	var state = _state()
	var bao = _add_bao(state, "p_bao", Vector2i(0, 0))
	var ability := _ability()
	var res := _cast(state, "p_bao", Vector2i(5, 0), ability)
	assert_eq(str(res.get("error_code", "")), AnjianWallRulesScript.ERR_INVALID_CELL, "5C rejected")
	res = _cast(state, "p_bao", Vector2i(5, 5), ability)
	assert_eq(str(res.get("error_code", "")), AnjianWallRulesScript.ERR_INVALID_CELL, "5C diagonal rejected")
	res = _cast(state, "p_bao", Vector2i(0, 0), ability)
	assert_eq(str(res.get("error_code", "")), AnjianWallRulesScript.ERR_INVALID_CELL, "self cell rejected")
	res = _cast(state, "p_bao", Vector2i(-1, 0), ability)
	assert_eq(str(res.get("error_code", "")), AnjianWallRulesScript.ERR_INVALID_CELL, "out of board rejected")
	# Center at exactly 4C; neighbors expand to 5C relative to caster but are allowed.
	res = _cast(state, "p_bao", Vector2i(4, 4), ability)
	assert_true(bool(res.get("ok", false)), "exactly 4C allowed")
	assert_eq(
		res.get("cells", []),
		[Vector2i(3, 4), Vector2i(4, 4), Vector2i(5, 4)],
		"neighbor cells may extend beyond caster 4C"
	)


func test_center_occupied_by_unit_ground_or_wall_rejected() -> void:
	var state = _state()
	var bao = _add_bao(state, "p_bao", Vector2i(3, 3))
	var ability := _ability()
	var unit_blocker = _add_attacker(state, "blocker", "player", Vector2i(5, 3))
	var res := _cast(state, "p_bao", Vector2i(5, 3), ability)
	assert_eq(str(res.get("error_code", "")), AnjianWallRulesScript.ERR_OCCUPIED, "unit occupies center")
	unit_blocker.hp = 0
	state.board.remove_at(Vector2i(5, 3))
	state.get_player("player").remove_unit("blocker")
	assert_true(
		state.board.place_ground_treasure("dinghai_shenzhen", Vector2i(5, 4)), "ground treasure placed"
	)
	res = _cast(state, "p_bao", Vector2i(5, 4), ability)
	assert_eq(str(res.get("error_code", "")), AnjianWallRulesScript.ERR_OCCUPIED, "ground treasure center")
	state.board.remove_ground_treasure_at(Vector2i(5, 4))
	assert_true(
		_place_wall(state, "wall_other", "x", "enemy", [Vector2i(5, 5)]), "other wall placed"
	)
	res = _cast(state, "p_bao", Vector2i(5, 5), ability)
	assert_eq(str(res.get("error_code", "")), AnjianWallRulesScript.ERR_OCCUPIED, "wall occupies center")
	assert_eq(state.wall_events.size(), 0, "no events")


func test_wall_cells_1x3_1x2_1x1_and_shared_hp() -> void:
	# 1x3
	var s1 = _state()
	_add_bao(s1, "p_bao", Vector2i(3, 6))
	var r1 := _cast(s1, "p_bao", Vector2i(3, 4))
	assert_eq(r1.get("cells", []), [Vector2i(2, 4), Vector2i(3, 4), Vector2i(4, 4)], "1x3 cells")
	assert_eq(int(r1.get("hp", 0)), 90, "1x3 hp 90")
	assert_eq(int(r1.get("max_hp", 0)), 90, "1x3 max_hp 90")
	# left occupied -> 1x2 (center+right)
	var s2 = _state()
	_add_bao(s2, "p_bao", Vector2i(3, 6))
	_add_attacker(s2, "blocker_l", "player", Vector2i(2, 4))
	var r2 := _cast(s2, "p_bao", Vector2i(3, 4))
	assert_eq(r2.get("cells", []), [Vector2i(3, 4), Vector2i(4, 4)], "left blocked -> 1x2")
	assert_eq(int(r2.get("hp", 0)), 60, "1x2 hp 60")
	# right occupied -> 1x2 (left+center)
	var s3 = _state()
	_add_bao(s3, "p_bao", Vector2i(3, 6))
	_add_attacker(s3, "blocker_r", "player", Vector2i(4, 4))
	var r3 := _cast(s3, "p_bao", Vector2i(3, 4))
	assert_eq(r3.get("cells", []), [Vector2i(2, 4), Vector2i(3, 4)], "right blocked -> 1x2")
	assert_eq(int(r3.get("hp", 0)), 60, "1x2 hp 60")
	# both occupied -> 1x1
	var s4 = _state()
	_add_bao(s4, "p_bao", Vector2i(3, 6))
	_add_attacker(s4, "blocker_l", "player", Vector2i(2, 4))
	_add_attacker(s4, "blocker_r", "player", Vector2i(4, 4))
	var r4 := _cast(s4, "p_bao", Vector2i(3, 4))
	assert_eq(r4.get("cells", []), [Vector2i(3, 4)], "both blocked -> 1x1")
	assert_eq(int(r4.get("hp", 0)), 30, "1x1 hp 30")
	assert_eq(r4.get("cells", []).size(), 1, "1x1 single cell")


func test_wall_cells_edges_out_of_bounds() -> void:
	var s1 = _state()
	_add_bao(s1, "p_bao", Vector2i(0, 6))
	var r1 := _cast(s1, "p_bao", Vector2i(0, 4))
	assert_eq(r1.get("cells", []), [Vector2i(0, 4), Vector2i(1, 4)], "left out of board -> 1x2")
	assert_eq(int(r1.get("hp", 0)), 60, "edge 1x2 hp 60")
	var s2 = _state()
	_add_bao(s2, "p_bao", Vector2i(0, 6))
	_add_attacker(s2, "blocker", "player", Vector2i(1, 4))
	var r2 := _cast(s2, "p_bao", Vector2i(0, 4))
	assert_eq(r2.get("cells", []), [Vector2i(0, 4)], "edge + right occupied -> 1x1")
	assert_eq(int(r2.get("hp", 0)), 30, "edge 1x1 hp 30")
	var s3 = _state()
	_add_bao(s3, "p_bao", Vector2i(7, 6))
	var r3 := _cast(s3, "p_bao", Vector2i(7, 4))
	assert_eq(r3.get("cells", []), [Vector2i(6, 4), Vector2i(7, 4)], "right out of board -> 1x2")


# ---------------------------------------------------------------------------
# 4. 成功结算 / 墙层 API
# ---------------------------------------------------------------------------

func test_cast_success_side_effects_and_spawn_event_fields() -> void:
	var state = _state()
	var bao = _add_bao(state, "p_bao", Vector2i(3, 6))
	var player = state.get_player("player")
	player.gold = 100
	var res := _cast(state, "p_bao", Vector2i(3, 4))
	assert_true(bool(res.get("ok", false)), "cast ok")
	assert_eq(str(res.get("error_code", "")), "", "no error")
	assert_eq(str(res.get("wall_id", "")), "wall_1", "wall_id wall_1")
	assert_eq(str(res.get("owner_id", "")), "p_bao", "owner id")
	assert_eq(str(res.get("owner_side", "")), "player", "owner side")
	assert_eq(int(res.get("hp", 0)), 90, "result hp 90")
	assert_eq(int(res.get("max_hp", 0)), 90, "result max_hp 90")
	assert_eq(player.gold, 99, "gold spent 1")
	assert_true(bao.has_acted_this_turn, "acted set")
	assert_true(bao.action_skill_used_this_turn, "action skill used set")
	assert_eq(state.wall_events.size(), 1, "one spawn event")
	assert_eq(state.wall_seq, state.wall_events.size(), "wall_seq == events.size")
	assert_eq(state.next_wall_serial, 2, "serial advanced")
	var event: Dictionary = state.wall_events[0]
	_assert_event_keys(event, SPAWN_KEYS, "spawn")
	assert_eq(str(event.get("type", "")), "spawn", "spawn type")
	assert_eq(str(event.get("wall_id", "")), "wall_1", "spawn wall id")
	assert_eq(str(event.get("owner_id", "")), "p_bao", "spawn owner")
	assert_eq(str(event.get("owner_side", "")), "player", "spawn owner side")
	assert_eq(event.get("cells", []), [Vector2i(2, 4), Vector2i(3, 4), Vector2i(4, 4)], "spawn cells")
	assert_eq(int(event.get("hp", 0)), 90, "spawn hp")
	assert_eq(int(event.get("max_hp", 0)), 90, "spawn max hp")
	assert_eq(res.get("events", []), [event], "result events has spawn")
	assert_eq(res.get("wall_event", {}), event, "result wall_event")
	assert_eq(state.board.wall_ids(), ["wall_1"], "board wall ids")
	assert_true(state.board.is_occupied(Vector2i(3, 4)), "wall cell occupied")
	assert_true(state.board.has_wall(Vector2i(2, 4)), "has wall left")
	assert_eq(state.board.wall_at(Vector2i(4, 4)), "wall_1", "wall_at right")
	assert_eq(state.board.unit_at(Vector2i(3, 4)), "", "unit_at wall cell empty")
	assert_eq(state.board.wall_owner_side(Vector2i(3, 4)), "player", "wall_owner_side")
	assert_true(state.find_unit("wall_1") == null, "wall id is not a unit")
	var info: Dictionary = state.board.wall_info("wall_1")
	assert_eq(int(info.get("hp", 0)), 90, "info hp")
	assert_eq(int(info.get("max_hp", 0)), 90, "info max_hp")
	assert_eq(info.get("cells", []), [Vector2i(2, 4), Vector2i(3, 4), Vector2i(4, 4)], "info cells")
	assert_eq(state.board.walls().size(), 1, "walls() has one")
	assert_eq(state.board.all_walls().size(), 1, "all_walls() has one")


func test_board_wall_layer_apis_and_validation() -> void:
	var board = BoardStateScript.new()
	board.setup(8, 8)
	assert_false(board.place_wall("", "o", "player", [Vector2i(0, 0)], 30, 30), "empty wall_id rejected")
	assert_false(board.place_wall("w", "o", "neutral", [Vector2i(0, 0)], 30, 30), "bad owner_side rejected")
	assert_false(board.place_wall("w", "o", "player", [], 30, 30), "empty cells rejected")
	assert_false(board.place_wall("w", "o", "player", [Vector2i(-1, 0)], 30, 30), "out of board rejected")
	assert_false(board.place_wall("w", "o", "player", [Vector2i(0, 0), Vector2i(0, 0)], 30, 30), "duplicate cells rejected")
	assert_false(board.place_wall("w", "o", "player", [Vector2i(0, 0)], 0, 30), "hp 0 rejected")
	assert_false(board.place_wall("w", "o", "player", [Vector2i(0, 0)], 40, 30), "hp > max rejected")
	assert_false(board.place_wall("w", "o", "player", [Vector2i(0, 0)], 30, 0), "max_hp 0 rejected")
	assert_true(board.place("u1", Vector2i(1, 0)), "unit placed")
	assert_false(board.place_wall("w", "o", "player", [Vector2i(1, 0)], 30, 30), "unit overlap rejected")
	board.remove_at(Vector2i(1, 0))
	assert_true(board.place_ground_treasure("dinghai_shenzhen", Vector2i(1, 0)), "ground placed")
	assert_false(board.place_wall("w", "o", "player", [Vector2i(1, 0)], 30, 30), "ground overlap rejected")
	board.remove_ground_treasure_at(Vector2i(1, 0))
	assert_true(board.place_wall("w1", "o1", "player", [Vector2i(0, 0), Vector2i(1, 0)], 60, 90), "place w1")
	assert_false(board.place_wall("w1", "o1", "player", [Vector2i(2, 0)], 30, 30), "duplicate wall_id rejected")
	assert_false(board.place_wall("w2", "o2", "enemy", [Vector2i(1, 0)], 30, 30), "overlap wall rejected")
	assert_eq(board.wall_at(Vector2i(1, 0)), "w1", "w2 not placed")
	assert_true(board.is_occupied(Vector2i(1, 0)), "wall cell occupied")
	assert_eq(board.wall_ids(), ["w1"], "wall_ids order")
	var info: Dictionary = board.wall_info("w1")
	info["hp"] = 999
	assert_eq(int(board.wall_info("w1").get("hp", 0)), 60, "wall_info deep copy")
	assert_true(board.wall_info("missing").is_empty(), "missing wall_info empty")
	assert_eq(board.walls().size(), 1, "walls() copy")
	assert_eq(board.all_walls().size(), 1, "all_walls() copy")
	assert_true(board.set_wall_hp("w1", 1000), "set hp")
	assert_eq(int(board.wall_info("w1").get("hp", 0)), 90, "hp clamped to max_hp")
	assert_true(board.set_wall_hp("w1", -5), "set hp negative")
	assert_eq(int(board.wall_info("w1").get("hp", 0)), 0, "hp clamped to 0")
	assert_false(board.set_wall_hp("missing", 1), "missing set hp false")
	assert_true(board.rebind_wall_owner("w1", "new_owner"), "rebind owner")
	assert_eq(str(board.wall_info("w1").get("owner_id", "")), "new_owner", "owner rebound")
	assert_true(board.walls_owner_walls("o1").is_empty(), "old owner no walls")
	assert_eq(board.walls_owner_walls("new_owner"), ["w1"], "new owner wall list")
	assert_false(board.rebind_wall_owner("missing", "x"), "missing rebind false")
	var removed: Dictionary = board.remove_wall("w1")
	assert_eq(str(removed.get("wall_id", "")), "w1", "remove_wall returns entry")
	assert_eq(removed.get("cells", []), [Vector2i(0, 0), Vector2i(1, 0)], "removed cells")
	assert_true(board.wall_ids().is_empty(), "walls cleared after remove")
	assert_false(board.is_occupied(Vector2i(0, 0)), "cell freed")
	assert_false(board.is_occupied(Vector2i(1, 0)), "second cell freed")
	assert_true(board.remove_wall("w1").is_empty(), "remove missing empty")


func test_board_wall_snapshot_roundtrip_and_clear() -> void:
	var state = _state()
	_add_bao(state, "p_bao", Vector2i(3, 6))
	_cast(state, "p_bao", Vector2i(3, 4))
	var snapshot: Array = state.board.all_walls()
	state.board.clear_walls()
	assert_true(state.board.wall_ids().is_empty(), "clear_walls empties")
	assert_true(state.board.set_walls_from_snapshot(snapshot), "restore walls")
	assert_eq(state.board.wall_ids(), ["wall_1"], "wall restored")
	assert_eq(
		state.board.wall_info("wall_1").get("cells", []),
		[Vector2i(2, 4), Vector2i(3, 4), Vector2i(4, 4)], "cells restored"
	)
	assert_eq(int(state.board.wall_info("wall_1").get("hp", 0)), 90, "hp restored")
	var bad = [{
		"wall_id": "x", "owner_id": "o", "owner_side": "player",
		"cells": [Vector2i(0, 0)], "hp": 0, "max_hp": 10,
	}]
	assert_false(state.board.set_walls_from_snapshot(bad), "invalid snapshot rejected")
	assert_true(state.board.wall_ids().is_empty(), "failed snapshot clears walls")
	assert_false(state.board.set_walls_from_snapshot([{"cells": "bad"}]), "bad cells rejected")
	state.board.clear()
	assert_true(state.board.wall_ids().is_empty(), "board clear clears walls")


func test_wall_is_not_unit_no_cap_merge_chest_or_entry_seq() -> void:
	var state = _state()
	var bao = _add_bao(state, "p_bao", Vector2i(3, 6))
	var player = state.get_player("player")
	var units_before: int = state.get_units().size()
	var board_count_before: int = player.board_piece_count()
	var cap_before: int = player.board_piece_cap()
	var entry_before: int = state.entry_seq_counter
	var merge_seq_before: int = state.merge_seq
	var merge_events_before: int = state.merge_events.size()
	var res := _cast(state, "p_bao", Vector2i(3, 4))
	assert_true(bool(res.get("ok", false)), "cast ok")
	assert_eq(state.get_units().size(), units_before, "wall not in units")
	assert_eq(player.board_piece_count(), board_count_before, "wall not counted for board cap")
	assert_eq(player.board_piece_cap(), cap_before, "cap unchanged")
	assert_eq(state.entry_seq_counter, entry_before, "wall allocated no entry_seq")
	assert_eq(state.merge_seq, merge_seq_before, "wall cast triggers no merge")
	assert_eq(state.merge_events.size(), merge_events_before, "merge events unchanged")
	assert_true(state.pending_merge.is_empty(), "no pending merge")
	assert_true(state.pending_chest.is_empty(), "no pending chest")
	assert_true(state.find_unit("wall_1") == null, "find_unit wall id null")
	assert_eq(str(state.board.unit_at(Vector2i(3, 4))), "", "unit_at wall cell empty")
	assert_false(bao.entered_board_this_turn, "wall cast does not mark entered_board")


# ---------------------------------------------------------------------------
# 6. 攻击墙校验
# ---------------------------------------------------------------------------

func test_attack_wall_rejects_friendly_and_teammate_wall() -> void:
	var state = _state()
	var ally = _add_attacker(state, "p_ally", "player", Vector2i(3, 3), 2, 1)
	var teammate = _add_bao(state, "p_teammate", Vector2i(1, 6))
	assert_true(_place_wall(state, "wall_own", "p_ally", "player", [Vector2i(3, 4)]), "own wall")
	assert_true(_place_wall(state, "wall_team", "p_teammate", "player", [Vector2i(4, 4)]), "teammate wall")
	var res: Dictionary = AnjianWallRulesScript.attack_wall(
		state, "p_ally", "wall_own", Vector2i(3, 4)
	)
	assert_eq(str(res.get("error_code", "")), AnjianWallRulesScript.ERR_FRIENDLY_WALL, "own wall rejected")
	res = AnjianWallRulesScript.attack_wall(state, "p_ally", "wall_team", Vector2i(4, 4))
	assert_eq(str(res.get("error_code", "")), AnjianWallRulesScript.ERR_FRIENDLY_WALL, "teammate wall rejected")
	assert_eq(int(state.board.wall_info("wall_own").get("hp", 0)), 30, "own wall untouched")
	assert_eq(int(state.board.wall_info("wall_team").get("hp", 0)), 30, "teammate wall untouched")
	assert_false(ally.has_acted_this_turn, "attacker action unchanged")
	assert_true(teammate != null, "teammate exists")


func test_attack_wall_state_attacker_action_rejections() -> void:
	var state = _state()
	var enemy = _add_attacker(state, "e_atk", "enemy", Vector2i(3, 3), 2, 1)
	assert_true(_place_wall(state, "wall_t", "p_owner", "player", [Vector2i(3, 4)]), "wall")
	state.active_side = "enemy"
	var res: Dictionary = AnjianWallRulesScript.attack_wall(state, "missing", "wall_t", Vector2i(3, 4))
	assert_eq(str(res.get("error_code", "")), AnjianWallRulesScript.ERR_NO_CASTER, "missing attacker")
	state.phase = "TURN_END"
	res = AnjianWallRulesScript.attack_wall(state, "e_atk", "wall_t", Vector2i(3, 4))
	assert_eq(str(res.get("error_code", "")), AnjianWallRulesScript.ERR_PHASE, "wrong phase")
	state.phase = "TURN_ACTIONS"
	state.pending_merge = {"side": "enemy"}
	res = AnjianWallRulesScript.attack_wall(state, "e_atk", "wall_t", Vector2i(3, 4))
	assert_eq(str(res.get("error_code", "")), AnjianWallRulesScript.ERR_PENDING_MERGE, "pending merge")
	state.pending_merge = {}
	state.pending_chest = {"side": "enemy"}
	res = AnjianWallRulesScript.attack_wall(state, "e_atk", "wall_t", Vector2i(3, 4))
	assert_eq(str(res.get("error_code", "")), AnjianWallRulesScript.ERR_PENDING_CHEST, "pending chest")
	state.pending_chest = {}
	state.active_side = "player"
	res = AnjianWallRulesScript.attack_wall(state, "e_atk", "wall_t", Vector2i(3, 4))
	assert_eq(str(res.get("error_code", "")), AnjianWallRulesScript.ERR_NOT_YOUR_TURN, "not enemy turn")
	state.active_side = "enemy"
	enemy.entered_board_this_turn = true
	res = AnjianWallRulesScript.attack_wall(state, "e_atk", "wall_t", Vector2i(3, 4))
	assert_eq(str(res.get("error_code", "")), AnjianWallRulesScript.ERR_CANNOT_ATTACK, "summoning sick")
	enemy.entered_board_this_turn = false
	enemy.has_acted_this_turn = true
	res = AnjianWallRulesScript.attack_wall(state, "e_atk", "wall_t", Vector2i(3, 4))
	assert_eq(str(res.get("error_code", "")), AnjianWallRulesScript.ERR_CANNOT_ATTACK, "already acted")
	enemy.has_acted_this_turn = false
	enemy.add_timed_effect("immobilize", "enemy", 1, {"blocks": ["attack"]})
	res = AnjianWallRulesScript.attack_wall(state, "e_atk", "wall_t", Vector2i(3, 4))
	assert_eq(str(res.get("error_code", "")), AnjianWallRulesScript.ERR_CANNOT_ATTACK, "immobilized attack")
	enemy.remove_timed_effects("immobilize", false)
	var wf = _add_attacker(state, "e_wf", "enemy", Vector2i(2, 3), 2, 1, ["windfury"])
	wf.attacks_made_this_turn = 2
	wf.has_acted_this_turn = true
	assert_false(
		ActionRulesScript.can_attack(wf) or ActionRulesScript.can_attack_extra(wf),
		"windfury exhausted"
	)
	res = AnjianWallRulesScript.attack_wall(state, "e_wf", "wall_t", Vector2i(2, 4))
	assert_eq(str(res.get("error_code", "")), AnjianWallRulesScript.ERR_CANNOT_ATTACK, "windfury exhausted")
	state.winner = "player"
	enemy.has_acted_this_turn = false
	res = AnjianWallRulesScript.attack_wall(state, "e_atk", "wall_t", Vector2i(3, 4))
	assert_eq(str(res.get("error_code", "")), AnjianWallRulesScript.ERR_PHASE, "match over")
	assert_eq(state.wall_events.size(), 0, "no wall events on rejected attacks")


func test_attack_wall_missing_wall_invalid_cell_and_out_of_range() -> void:
	var state = _state()
	state.active_side = "enemy"
	var enemy = _add_attacker(state, "e_atk", "enemy", Vector2i(3, 3), 2, 1)
	assert_true(_place_wall(state, "wall_far", "p_owner", "player", [Vector2i(2, 5), Vector2i(3, 5), Vector2i(4, 5)]), "wall row5")
	var res: Dictionary = AnjianWallRulesScript.attack_wall(state, "e_atk", "missing", Vector2i(3, 4))
	assert_eq(str(res.get("error_code", "")), AnjianWallRulesScript.ERR_WALL_NOT_FOUND, "missing wall")
	res = AnjianWallRulesScript.attack_wall(state, "e_atk", "wall_far", Vector2i(0, 0))
	assert_eq(str(res.get("error_code", "")), AnjianWallRulesScript.ERR_INVALID_TARGET, "cell not in wall")
	res = AnjianWallRulesScript.attack_wall(state, "e_atk", "wall_far", Vector2i(3, 5))
	assert_eq(str(res.get("error_code", "")), AnjianWallRulesScript.ERR_OUT_OF_RANGE, "wall out of range")
	assert_false(enemy.has_acted_this_turn, "action unchanged on rejected attack")
	assert_eq(int(state.board.wall_info("wall_far").get("hp", 0)), 90, "wall hp unchanged")
	assert_true(AnjianWallRulesScript.attackable_wall_targets(state, enemy).is_empty(), "no wall targets in range")


func test_attack_wall_sentinel_targets_middle_cell() -> void:
	var state = _state()
	state.active_side = "enemy"
	_add_attacker(state, "e_atk", "enemy", Vector2i(3, 3), 2, 1)
	assert_true(_place_wall(state, "wall_t", "p_owner", "player", [Vector2i(2, 4), Vector2i(3, 4), Vector2i(4, 4)]), "wall")
	var res: Dictionary = AnjianWallRulesScript.attack_wall(
		state, "e_atk", "wall_t", Vector2i(-1, -1)
	)
	assert_true(bool(res.get("ok", false)), "sentinel accepted")
	assert_eq(res.get("target_cell", Vector2i.ZERO), Vector2i(3, 4), "sentinel resolves middle cell")
	var event: Dictionary = (res.get("events", []) as Array)[0]
	assert_eq(event.get("target_cell", Vector2i.ZERO), Vector2i(3, 4), "event target_cell middle")
	assert_eq(int(res.get("hp", 0)), 88, "damage applied")


func test_attack_wall_ignores_taunt() -> void:
	var state = _state()
	state.active_side = "enemy"
	var enemy = _add_attacker(state, "e_atk", "enemy", Vector2i(3, 4), 2, 1)
	_add_attacker(state, "p_taunt", "player", Vector2i(2, 4), 5, 1, ["taunt"])
	assert_true(_place_wall(state, "wall_t", "p_owner", "player", [Vector2i(3, 5)]), "wall")
	assert_false(AttackRulesScript.attack_targets(state, enemy).is_empty(), "taunt unit is target")
	var wall_targets: Dictionary = AnjianWallRulesScript.attackable_wall_targets(state, enemy)
	assert_eq(str(wall_targets.get(Vector2i(3, 5), "")), "wall_t", "wall target listed despite taunt")
	var res: Dictionary = AnjianWallRulesScript.attack_wall(state, "e_atk", "wall_t", Vector2i(3, 5))
	assert_true(bool(res.get("ok", false)), "wall attack not blocked by taunt")
	assert_eq(int(res.get("hp", 0)), 28, "wall took damage")
	assert_eq(str(res.get("error_code", "")), "", "no taunt error")


func test_windfury_second_wall_hit_and_exhaustion() -> void:
	var state = _state()
	state.active_side = "enemy"
	var wf = _add_attacker(state, "e_wf", "enemy", Vector2i(3, 3), 2, 1, ["windfury"])
	assert_true(_place_wall(state, "wall_t", "p_owner", "player", [Vector2i(3, 4)]), "wall")
	var first: Dictionary = AnjianWallRulesScript.attack_wall(state, "e_wf", "wall_t", Vector2i(3, 4))
	assert_true(bool(first.get("ok", false)), "first hit ok")
	assert_eq(int(first.get("hp", 0)), 28, "wall 30 -> 28")
	assert_true(wf.has_acted_this_turn, "acted after first")
	assert_eq(wf.attacks_made_this_turn, 1, "one attack made")
	var second: Dictionary = AnjianWallRulesScript.attack_wall(state, "e_wf", "wall_t", Vector2i(3, 4))
	assert_true(bool(second.get("ok", false)), "windfury second hit ok")
	assert_eq(int(second.get("hp", 0)), 26, "wall 28 -> 26")
	assert_eq(wf.attacks_made_this_turn, 2, "two attacks made")
	var third: Dictionary = AnjianWallRulesScript.attack_wall(state, "e_wf", "wall_t", Vector2i(3, 4))
	assert_eq(str(third.get("error_code", "")), AnjianWallRulesScript.ERR_CANNOT_ATTACK, "third rejected")


# ---------------------------------------------------------------------------
# 7. 伤害 / 共享血池
# ---------------------------------------------------------------------------

func test_attack_wall_shared_hp_across_cells() -> void:
	var state = _state()
	state.active_side = "enemy"
	var enemy = _add_attacker(state, "e_atk", "enemy", Vector2i(3, 3), 2, 1)
	assert_true(
		_place_wall(state, "wall_t", "p_owner", "player", [Vector2i(2, 4), Vector2i(3, 4), Vector2i(4, 4)]),
		"wall 1x3"
	)
	var expected_hp := 88
	for cell in [Vector2i(2, 4), Vector2i(3, 4), Vector2i(4, 4)]:
		_reset_attack(enemy)
		var res: Dictionary = AnjianWallRulesScript.attack_wall(state, "e_atk", "wall_t", cell)
		assert_true(bool(res.get("ok", false)), "hit cell %s ok" % str(cell))
		assert_eq(int(res.get("hp", 0)), expected_hp, "shared hp after hitting %s" % str(cell))
		assert_eq(int(res.get("max_hp", 0)), 90, "max hp unchanged")
		assert_eq(res.get("cells", []).size(), 3, "wall still 3 cells")
		var event: Dictionary = (res.get("events", []) as Array)[0]
		assert_eq(event.get("target_cell", Vector2i.ZERO), cell, "event target_cell faithful")
		expected_hp -= 2


func test_wall_damage_formula_and_cap() -> void:
	var state = _state()
	var wall_client = {
		"is_hero": false, "rarity": 1, "attack_pattern": "any", "move_pattern": "orthogonal",
		"abilities": ["basic_attack"], "stats": {"hp": 20, "atk": 2, "mov": 3, "rng": 1},
	}
	var a = _add_unit(state, "enemy", "e_a", wall_client, Vector2i(3, 3))
	assert_eq(AnjianWallRulesDataScript.wall_damage_for(state, a), 2, "atk 2 -> damage 2")
	a.damage_bonus = 0.5
	assert_eq(AnjianWallRulesDataScript.wall_damage_for(state, a), 3, "floor(2*1.5)=3")
	a.atk = 0
	a.damage_bonus = 0.0
	assert_eq(AnjianWallRulesDataScript.wall_damage_for(state, a), 1, "minimum 1 damage")
	state.active_side = "enemy"
	a.atk = 100
	assert_true(_place_wall(state, "wall_small", "p_owner", "player", [Vector2i(3, 4)], 60, 60), "small wall")
	var res: Dictionary = AnjianWallRulesScript.attack_wall(state, "e_a", "wall_small", Vector2i(3, 4))
	assert_true(bool(res.get("ok", false)), "overkill attack ok")
	assert_eq(int(res.get("damage", 0)), 60, "damage capped to remaining hp")
	assert_eq(int(res.get("hp", 0)), 0, "hp floors at 0")
	assert_true(bool(res.get("destroyed", false)), "destroyed true")


func test_hero_attacks_wall_uses_shop_level_damage() -> void:
	var state = _state()
	state.active_side = "enemy"
	state.get_player("enemy").shop_level = 4
	var hero = state.get_hero("enemy")
	assert_true(hero != null, "enemy hero exists")
	assert_true(
		_place_wall(state, "wall_t", "p_owner", "player", [Vector2i(6, 1), Vector2i(7, 1)], 60, 60),
		"wall near hero"
	)
	var res: Dictionary = AnjianWallRulesScript.attack_wall(
		state, str(hero.battle_unit_id), "wall_t", Vector2i(7, 1)
	)
	assert_true(bool(res.get("ok", false)), "hero attacks wall ok")
	assert_eq(int(res.get("damage", 0)), 4, "hero damage = shop level 4")
	assert_eq(int(res.get("hp", 0)), 56, "wall hp 60 -> 56")


func test_attack_wall_ranged_flag_and_result_event_shape() -> void:
	var state = _state()
	state.active_side = "enemy"
	_add_attacker(state, "e_melee", "enemy", Vector2i(3, 3), 2, 1)
	_add_attacker(state, "e_ranged", "enemy", Vector2i(4, 3), 2, 2)
	assert_true(_place_wall(state, "wall_t", "p_owner", "player", [Vector2i(3, 4), Vector2i(4, 4)], 60, 60), "wall")
	_reset_attack(state.find_unit("e_melee"))
	var melee_res: Dictionary = AnjianWallRulesScript.attack_wall(
		state, "e_melee", "wall_t", Vector2i(3, 4)
	)
	var melee_event: Dictionary = (melee_res.get("events", []) as Array)[0]
	_assert_event_keys(melee_event, DAMAGED_KEYS, "damaged melee")
	assert_eq(melee_event.get("ranged", true), false, "melee ranged false")
	assert_eq(str(melee_event.get("type", "")), "damaged", "damaged type")
	assert_eq(str(melee_event.get("wall_id", "")), "wall_t", "damaged wall id")
	assert_eq(str(melee_event.get("owner_id", "")), "p_owner", "damaged owner id")
	assert_eq(str(melee_event.get("owner_side", "")), "player", "damaged owner side")
	assert_eq(str(melee_event.get("attacker_id", "")), "e_melee", "damaged attacker id")
	assert_eq(melee_event.get("cells", []), [Vector2i(3, 4), Vector2i(4, 4)], "damaged cells")
	assert_eq(int(melee_event.get("hp", -1)), 58, "damaged hp")
	assert_eq(int(melee_event.get("max_hp", -1)), 60, "damaged max_hp")
	for key in ["ok", "error_code", "wall_id", "damage", "hp", "max_hp", "destroyed", "cells", "target_cell", "events", "wall_event"]:
		assert_true(melee_res.has(key), "result has %s" % key)
	_reset_attack(state.find_unit("e_ranged"))
	var ranged_res: Dictionary = AnjianWallRulesScript.attack_wall(
		state, "e_ranged", "wall_t", Vector2i(4, 4)
	)
	var ranged_event: Dictionary = (ranged_res.get("events", []) as Array)[0]
	assert_eq(ranged_event.get("ranged", false), true, "rng>1 ranged true")


func test_attack_wall_marks_action_breaks_stealth_and_attacks_made() -> void:
	var state = _state()
	state.active_side = "enemy"
	var enemy = _add_attacker(state, "e_atk", "enemy", Vector2i(3, 3), 2, 1)
	enemy.begin_stealth(3)
	assert_true(enemy.is_stealthed(), "stealthed before")
	assert_true(_place_wall(state, "wall_t", "p_owner", "player", [Vector2i(3, 4)]), "wall")
	var res: Dictionary = AnjianWallRulesScript.attack_wall(state, "e_atk", "wall_t", Vector2i(3, 4))
	assert_true(bool(res.get("ok", false)), "attack ok")
	assert_false(enemy.is_stealthed(), "stealth broken by wall attack")
	assert_true(enemy.has_acted_this_turn, "acted set")
	assert_eq(enemy.attacks_made_this_turn, 1, "attacks_made incremented")


# ---------------------------------------------------------------------------
# 8. 真伤 / 火眼 / 单位联动
# ---------------------------------------------------------------------------

func test_attack_wall_no_unit_links_or_other_event_arrays() -> void:
	var state = _state()
	state.active_side = "enemy"
	var enemy = _add_attacker(
		state, "e_atk", "enemy", Vector2i(3, 3), 5, 1,
		["windfury", "lifesteal", "thorns", "counterattack", "taunt"]
	)
	assert_true(_place_wall(state, "wall_t", "p_owner", "player", [Vector2i(3, 4)]), "wall")
	state.counterattack_events = []
	state.counterattack_seq = 0
	state.thorns_events = []
	state.thorns_seq = 0
	state.coinflip_events = []
	state.coinflip_seq = 0
	state.ability_events = []
	state.ability_seq = 0
	state.set_meta("attack_events", [{"sentinel": true}])
	state.set_meta("attack_seq", 7)
	var res: Dictionary = AnjianWallRulesScript.attack_wall(state, "e_atk", "wall_t", Vector2i(3, 4))
	assert_true(bool(res.get("ok", false)), "attack wall ok")
	assert_eq(int(res.get("damage", 0)), 5, "raw damage 5")
	assert_eq(state.counterattack_events.size(), 0, "no counterattack events")
	assert_eq(state.thorns_events.size(), 0, "no thorns events")
	assert_eq(state.coinflip_events.size(), 0, "no coinflip events")
	assert_eq(state.ability_events.size(), 0, "no ability events")
	assert_eq(state.get_meta("attack_seq", 0), 7, "attack events not written")
	assert_eq((state.get_meta("attack_events", []) as Array).size(), 1, "attack events untouched")
	assert_eq(state.wall_events.size(), 1, "only wall events written")
	assert_eq(state.wall_seq, 1, "wall_seq synced")
	assert_eq(enemy.hp, 20, "attacker gained/lost no hp (no lifesteal)")
	assert_false(state.is_match_over(), "match not over")
	assert_eq(str(state.winner), "", "no winner")
	assert_eq(str(state.phase), "TURN_ACTIONS", "phase unchanged")
	# Wall still exists / hp reduced only from own hp pool.
	assert_eq(int(state.board.wall_info("wall_t").get("hp", 0)), 25, "wall hp 30 -> 25")
	assert_eq(int(enemy.hp), 20, "attacker hp unchanged")


func test_dinghai_true_damage_attacker_hits_wall_same_damage_no_extra_events() -> void:
	var state = _state()
	state.active_side = "enemy"
	var enemy = _add_attacker(state, "e_atk", "enemy", Vector2i(3, 3), 2, 1)
	enemy.equip_treasure("dinghai_shenzhen")
	var treasures := _treasures()
	assert_true(_place_wall(state, "wall_t", "p_owner", "player", [Vector2i(3, 4)]), "wall")
	var res: Dictionary = AnjianWallRulesScript.attack_wall(
		state, "e_atk", "wall_t", Vector2i(3, 4), treasures
	)
	assert_true(bool(res.get("ok", false)), "dinghai wall attack ok")
	assert_eq(int(res.get("damage", 0)), 2, "true damage same numeric value")
	var events: Array = res.get("events", [])
	assert_eq(events.size(), 1, "only damaged event")
	var event: Dictionary = events[0]
	assert_eq(str(event.get("type", "")), "damaged", "event type damaged")
	assert_eq(event.get("ranged", false), true, "dinghai range bonus rng 1+1 -> ranged")
	assert_false(event.has("true_damage"), "no true_damage field on wall events")
	assert_eq(state.counterattack_events.size(), 0, "no counterattack")
	assert_eq(state.thorns_events.size(), 0, "no thorns")
	assert_eq(int(state.board.wall_info("wall_t").get("hp", 0)), 28, "wall hp 30 -> 28")


func test_huoyan_mark_not_consumed_or_bonus_on_wall() -> void:
	var state = _state()
	state.active_side = "enemy"
	var enemy = _add_attacker(state, "e_atk", "enemy", Vector2i(3, 3), 2, 1)
	enemy.begin_mark("victim_unit", 3)
	assert_true(enemy.has_mark(), "mark present")
	assert_true(_place_wall(state, "wall_t", "p_owner", "player", [Vector2i(3, 4)]), "wall")
	var res: Dictionary = AnjianWallRulesScript.attack_wall(state, "e_atk", "wall_t", Vector2i(3, 4))
	assert_true(bool(res.get("ok", false)), "wall attack ok")
	assert_eq(int(res.get("damage", 0)), 2, "huoyan +2 not applied to wall")
	assert_true(enemy.has_mark(), "mark not consumed")
	assert_eq(enemy.mark_target_id(), "victim_unit", "mark target unchanged")
	assert_eq(enemy.mark_remaining_turns(), 3, "mark turns unchanged")


# ---------------------------------------------------------------------------
# 9. 摧毁
# ---------------------------------------------------------------------------

func test_wall_destroy_removes_all_cells_and_emits_damaged_then_destroyed() -> void:
	var state = _state()
	state.active_side = "enemy"
	_add_attacker(state, "e_big", "enemy", Vector2i(3, 3), 100, 1)
	assert_true(
		_place_wall(state, "wall_t", "p_owner", "player", [Vector2i(2, 4), Vector2i(3, 4), Vector2i(4, 4)]),
		"wall 1x3"
	)
	var res: Dictionary = AnjianWallRulesScript.attack_wall(state, "e_big", "wall_t", Vector2i(3, 4))
	assert_true(bool(res.get("ok", false)), "destroying attack ok")
	assert_true(bool(res.get("destroyed", false)), "destroyed flag")
	assert_eq(int(res.get("damage", 0)), 90, "damage = remaining hp")
	assert_eq(int(res.get("hp", -1)), 0, "hp 0")
	var events: Array = res.get("events", [])
	assert_eq(events.size(), 2, "damaged + destroyed in same batch")
	var damaged: Dictionary = events[0]
	var destroyed: Dictionary = events[1]
	_assert_event_keys(damaged, DAMAGED_KEYS, "damaged")
	_assert_event_keys(destroyed, DESTROYED_KEYS, "destroyed")
	assert_eq(str(destroyed.get("type", "")), "destroyed", "destroyed type")
	assert_eq(str(destroyed.get("wall_id", "")), "wall_t", "destroyed wall id")
	assert_eq(str(destroyed.get("owner_id", "")), "p_owner", "destroyed owner id")
	assert_eq(str(destroyed.get("owner_side", "")), "player", "destroyed owner side")
	assert_eq(
		destroyed.get("cells", []),
		[Vector2i(2, 4), Vector2i(3, 4), Vector2i(4, 4)], "destroyed cells all"
	)
	assert_eq(state.wall_events.size(), 2, "two accumulated events")
	assert_eq(state.wall_seq, state.wall_events.size(), "wall_seq == size")
	assert_true(state.board.wall_ids().is_empty(), "wall removed from board")
	for cell in [Vector2i(2, 4), Vector2i(3, 4), Vector2i(4, 4)]:
		assert_false(state.board.is_occupied(cell), "cell freed %s" % str(cell))
		assert_eq(state.board.unit_at(cell), "", "unit_at empty %s" % str(cell))
		assert_true(state.board.place("p_new", cell), "cell placeable after destroy %s" % str(cell))
		state.board.remove_at(cell)


func test_overkill_damage_capped_and_destroyed_event() -> void:
	var state = _state()
	state.active_side = "enemy"
	_add_attacker(state, "e_big", "enemy", Vector2i(3, 3), 999, 1)
	assert_true(_place_wall(state, "wall_2", "p_owner", "player", [Vector2i(3, 4), Vector2i(4, 4)], 45, 60), "damaged wall")
	var res: Dictionary = AnjianWallRulesScript.attack_wall(state, "e_big", "wall_2", Vector2i(3, 4))
	assert_true(bool(res.get("destroyed", false)), "destroyed")
	assert_eq(int(res.get("damage", 0)), 45, "damage capped at current hp 45")
	assert_eq(int(res.get("hp", -1)), 0, "hp 0")
	var damaged: Dictionary = (res.get("events", []) as Array)[0]
	assert_eq(int(damaged.get("damage", 0)), 45, "event damage capped")
	assert_eq(int(damaged.get("hp", -1)), 0, "event hp 0")
	assert_eq(int(damaged.get("max_hp", 0)), 60, "event max_hp original")
	assert_false(state.board.has_wall(Vector2i(4, 4)), "all cells freed")


func test_destroyed_wall_allows_caster_cast_again() -> void:
	var state = _state()
	var bao = _add_bao(state, "p_bao", Vector2i(3, 6))
	var cast1 := _cast(state, "p_bao", Vector2i(3, 4))
	assert_true(bool(cast1.get("ok", false)), "first cast ok")
	state.active_side = "enemy"
	_add_attacker(state, "e_big", "enemy", Vector2i(3, 3), 100, 1)
	assert_true(
		bool(AnjianWallRulesScript.attack_wall(state, "e_big", "wall_1", Vector2i(3, 4)).get("ok", false)),
		"destroy wall_1"
	)
	state.active_side = "player"
	_ready_caster(bao)
	state.get_player("player").gold = 100
	var cast2 := _cast(state, "p_bao", Vector2i(3, 2))
	assert_true(bool(cast2.get("ok", false)), "second cast after destroy ok")
	assert_eq(str(cast2.get("wall_id", "")), "wall_2", "serial advances after destroy")
	assert_eq(int(cast2.get("hp", 0)), 90, "fresh wall full hp")
	assert_eq(state.wall_seq, state.wall_events.size(), "events size 4")
	assert_eq(state.wall_events.size(), 4, "spawn + damaged + destroyed + spawn")


func test_wall_destroy_does_not_trigger_match_end_or_side_effects() -> void:
	var state = _state()
	state.active_side = "enemy"
	var enemy = _add_attacker(state, "e_big", "enemy", Vector2i(3, 3), 100, 1)
	assert_true(_place_wall(state, "wall_t", "p_owner", "player", [Vector2i(3, 4)]), "wall")
	var enemy_hero = state.get_hero("enemy")
	var player_hero = state.get_hero("player")
	var hero_hp_before: int = enemy_hero.hp
	var player_hero_hp_before: int = player_hero.hp
	var res: Dictionary = AnjianWallRulesScript.attack_wall(state, "e_big", "wall_t", Vector2i(3, 4))
	assert_true(bool(res.get("ok", false)), "destroy ok")
	assert_eq(str(state.winner), "", "destroy does not end match")
	assert_false(state.is_match_over(), "not match over")
	assert_eq(str(state.phase), "TURN_ACTIONS", "phase unchanged")
	assert_eq(enemy_hero.hp, hero_hp_before, "enemy hero hp unchanged")
	assert_eq(player_hero.hp, player_hero_hp_before, "player hero hp unchanged")
	assert_eq(state.counterattack_events.size(), 0, "no counterattack events")
	assert_eq(state.thorns_events.size(), 0, "no thorns events")
	assert_eq(state.coinflip_events.size(), 0, "no coinflip events")
	assert_true(bool(enemy.has_acted_this_turn), "attacker still marked acted")
	assert_true(bool(ActionRulesScript.can_attack(enemy) == false), "attacker spent attack")
	assert_eq(state.wall_events.size(), 2, "only wall events written")


# ---------------------------------------------------------------------------
# 10. 移动
# ---------------------------------------------------------------------------

func test_enemy_movement_blocked_by_wall_no_pass_no_stop() -> void:
	var state = _state()
	var enemy = _add_unit(
		state, "enemy", "e_mover",
		_unit_def({"hp": 10, "atk": 1, "mov": 2, "rng": 1}), Vector2i(3, 2)
	)
	assert_true(
		_place_wall(state, "wall_t", "p_owner", "player", [Vector2i(2, 3), Vector2i(3, 3), Vector2i(4, 3)]),
		"1x3 barrier row3"
	)
	var reachable: Dictionary = MovementRulesScript.reachable_cells(state.board, enemy)
	assert_false(reachable.has(Vector2i(3, 3)), "wall cell not reachable")
	assert_false(reachable.has(Vector2i(2, 3)), "wall cell left not reachable")
	assert_false(reachable.has(Vector2i(4, 3)), "wall cell right not reachable")
	assert_false(reachable.has(Vector2i(3, 4)), "enemy cannot cross barrier in 2 moves")
	assert_false(MovementRulesScript.can_move_to(state.board, enemy, Vector2i(3, 3)), "cannot stop on wall")
	assert_true(
		MovementRulesScript.find_path(state.board, enemy, Vector2i(3, 4)).is_empty(),
		"no path through enemy wall"
	)
	assert_true(
		MovementRulesScript.find_path(state.board, enemy, Vector2i(3, 3)).is_empty(),
		"no path ending on wall"
	)


func test_ally_movement_passes_through_wall_but_cannot_stop() -> void:
	var state = _state()
	var ally = _add_unit(
		state, "player", "p_mover",
		_unit_def({"hp": 10, "atk": 1, "mov": 2, "rng": 1}), Vector2i(3, 2)
	)
	assert_true(
		_place_wall(state, "wall_t", "p_owner", "player", [Vector2i(2, 3), Vector2i(3, 3), Vector2i(4, 3)]),
		"1x3 ally wall row3"
	)
	var reachable: Dictionary = MovementRulesScript.reachable_cells(state.board, ally)
	assert_true(reachable.has(Vector2i(3, 4)), "ally passes through wall (2 steps)")
	assert_false(reachable.has(Vector2i(3, 3)), "wall cell never reachable as stop")
	assert_false(reachable.has(Vector2i(3, 5)), "3 steps exceeds mov 2")
	assert_false(MovementRulesScript.can_move_to(state.board, ally, Vector2i(3, 3)), "ally cannot stop on wall")
	var path: Array[Vector2i] = MovementRulesScript.find_path(state.board, ally, Vector2i(3, 4))
	assert_eq(path, [Vector2i(3, 3), Vector2i(3, 4)], "ally path contains wall cell then landing")
	assert_true(MovementRulesScript.find_path(state.board, ally, Vector2i(3, 3)).is_empty(), "no path ending wall")


func test_airwalk_and_placement_rules_reject_wall_cells() -> void:
	var state = _state()
	var monkey = _add_unit(
		state, "player", "p_monkey",
		_unit_def({"hp": 10, "atk": 1, "mov": 2, "rng": 1}, [], "airwalk"), Vector2i(2, 5)
	)
	assert_true(
		_place_wall(state, "wall_t", "p_owner", "player", [Vector2i(1, 3), Vector2i(2, 3), Vector2i(3, 3)]),
		"wall row3"
	)
	var air_reachable: Dictionary = MovementRulesScript.reachable_cells(state.board, monkey)
	assert_false(air_reachable.has(Vector2i(2, 3)), "airwalk cannot land on wall")
	assert_true(air_reachable.has(Vector2i(2, 4)), "airwalk can land before wall")
	assert_false(state.board.can_occupy_cells("new_unit", [Vector2i(2, 3)], true), "can_occupy rejects wall")
	assert_false(state.board.place("new_unit", Vector2i(2, 3)), "board.place rejects wall cell")
	assert_false(
		state.board.place_ground_treasure("dinghai_shenzhen", Vector2i(2, 3)),
		"ground treasure cannot be placed on wall"
	)
	assert_true(_place_wall(state, "wall_friendly", "p_owner", "player", [Vector2i(6, 6)]), "friendly cell wall")
	assert_false(
		DeploymentRulesScript.can_place_on_board(state, "player", Vector2i(6, 6)),
		"cannot deploy onto wall cell"
	)


func test_wall_movement_flags_true_only_and_config_rejects_false() -> void:
	# 快照 walls[] 不携带移动 flags：数据当前仅支持 true；false 由 ConfigDB 拒绝（缺省 true）。
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	db.errors.clear()
	var ab_ally_false := _ability()
	(ab_ally_false["effects"][0] as Dictionary)["ally_pass_through"] = false
	db._validate_wall_placement_effects(ab_ally_false, "bad_ally_false")
	assert_gt(float(db.errors.size()), 0.0, "ally_pass_through=false rejected by ConfigDB")
	db.errors.clear()
	var ab_enemy_false := _ability()
	(ab_enemy_false["effects"][0] as Dictionary)["blocks_enemy_movement"] = false
	db._validate_wall_placement_effects(ab_enemy_false, "bad_enemy_false")
	assert_gt(float(db.errors.size()), 0.0, "blocks_enemy_movement=false rejected by ConfigDB")
	db.errors.clear()
	var ab_default := _ability()
	(ab_default["effects"][0] as Dictionary).erase("blocks_enemy_movement")
	(ab_default["effects"][0] as Dictionary).erase("ally_pass_through")
	db._validate_wall_placement_effects(ab_default, "good_default_true")
	assert_eq(db.errors.size(), 0, "omitted flags default true accepted")
	db.free()
	# 缺省 true/true：己方可穿过但不可停；敌方被阻挡。
	var s1 = _state()
	var ally = _add_unit(
		s1, "player", "p_mover",
		_unit_def({"hp": 10, "atk": 1, "mov": 2, "rng": 1}), Vector2i(3, 2)
	)
	assert_true(
		_place_wall(s1, "wall_t", "p_owner", "player", [Vector2i(3, 3)]),
		"default true wall"
	)
	var ally_reach: Dictionary = MovementRulesScript.reachable_cells(s1.board, ally)
	assert_true(ally_reach.has(Vector2i(3, 4)), "ally passes default wall")
	assert_false(ally_reach.has(Vector2i(3, 3)), "ally cannot stop on default wall")
	var s2 = _state()
	var enemy = _add_unit(
		s2, "enemy", "e_mover",
		_unit_def({"hp": 10, "atk": 1, "mov": 2, "rng": 1}), Vector2i(3, 2)
	)
	assert_true(
		_place_wall(s2, "wall_t", "p_owner", "player", [Vector2i(3, 3)]),
		"default true wall for enemy"
	)
	var enemy_reach: Dictionary = MovementRulesScript.reachable_cells(s2.board, enemy)
	assert_false(enemy_reach.has(Vector2i(3, 4)), "enemy blocked by default wall")
	assert_false(enemy_reach.has(Vector2i(3, 3)), "enemy cannot stop on wall")


# ---------------------------------------------------------------------------
# 11. 归属 / 生命周期
# ---------------------------------------------------------------------------

func test_multiple_casters_each_one_wall_and_wall_exists() -> void:
	var state = _state()
	var a = _add_bao(state, "p_bao_a", Vector2i(1, 6))
	var b = _add_bao(state, "p_bao_b", Vector2i(5, 6))
	var first := _cast(state, "p_bao_a", Vector2i(1, 4))
	assert_true(bool(first.get("ok", false)), "caster a first wall ok")
	var second := _cast(state, "p_bao_b", Vector2i(5, 4))
	assert_true(bool(second.get("ok", false)), "caster b wall ok while a has wall")
	assert_eq(state.board.wall_ids(), ["wall_1", "wall_2"], "two walls")
	_ready_caster(a)
	state.get_player("player").gold = 100
	var again := _cast(state, "p_bao_a", Vector2i(1, 2))
	assert_eq(str(again.get("error_code", "")), AnjianWallRulesScript.ERR_WALL_EXISTS, "caster a blocked by own wall")
	state.board.remove_wall("wall_1")
	var third := _cast(state, "p_bao_a", Vector2i(1, 2))
	assert_true(bool(third.get("ok", false)), "caster a casts again after own wall destroyed")
	assert_eq(str(third.get("wall_id", "")), "wall_3", "new wall id")
	assert_eq(state.board.wall_ids(), ["wall_2", "wall_3"], "b wall remains")
	assert_true(b != null, "caster b exists")


func test_wall_persists_after_caster_death_and_sale() -> void:
	# Death (resolve_deaths) keeps wall.
	var s1 = _state()
	var bao = _add_bao(s1, "p_bao", Vector2i(3, 6))
	assert_true(bool(_cast(s1, "p_bao", Vector2i(3, 4)).get("ok", false)), "cast before death")
	bao.hp = 0
	bao.pending_death = true
	var removed: Array = MatchFlowScript.resolve_deaths(s1, {}, {}, BattleRNGScript.new(1))
	assert_true(removed.has("p_bao"), "caster died and removed")
	assert_true(s1.find_unit("p_bao") == null, "caster gone from state")
	assert_eq(s1.board.wall_ids(), ["wall_1"], "wall survives caster death")
	assert_true(s1.board.is_occupied(Vector2i(3, 4)), "wall still occupies cells")
	# Sale keeps wall.
	var s2 = _state()
	_add_bao(s2, "p_bao", Vector2i(3, 6))
	assert_true(bool(_cast(s2, "p_bao", Vector2i(3, 4)).get("ok", false)), "cast before sale")
	var sold: Dictionary = SellRulesScript.sell_unit(
		s2, "player", "p_bao", {"bao_an": _bao_def()}, 1
	)
	assert_true(bool(sold.get("ok", false)), "sale ok")
	assert_true(s2.find_unit("p_bao") == null, "seller removed unit")
	assert_eq(s2.board.wall_ids(), ["wall_1"], "wall survives sale")
	assert_eq(str(s2.board.wall_info("wall_1").get("owner_id", "")), "p_bao", "wall owner id remains")


func test_qishier_transformed_bao_casts_and_revert_keeps_wall() -> void:
	var state = _state()
	var bao = _add_bao(state, "p_bao", Vector2i(3, 6), "player", 2)
	var monkey_def := _unit_def({"hp": 10, "atk": 2, "mov": 2, "rng": 1})
	var monkey = _add_unit(state, "player", "p_monkey", monkey_def, Vector2i(1, 6))
	monkey.set_enhancements([QISHIER_ID])
	var transformed: Dictionary = QishierRulesScript.apply(
		state, "p_monkey", "p_bao", _qishier_ability()
	)
	assert_true(bool(transformed.get("ok", false)), "qishier apply ok")
	assert_true(monkey.abilities.has(ANJIAN_ID), "copied form includes anjian")
	_ready_caster(monkey)
	state.get_player("player").gold = 100
	var cast1 := _cast(state, "p_monkey", Vector2i(1, 4))
	assert_true(bool(cast1.get("ok", false)), "transformed caster casts wall")
	assert_eq(str(cast1.get("owner_id", "")), "p_monkey", "wall owner is monkey unit id")
	var effect: Dictionary = monkey.get_timed_effect("transform")
	assert_false(effect.is_empty(), "transform effect exists")
	monkey.restore_from_transform(effect)
	monkey.remove_timed_effects("transform", false)
	assert_false(monkey.abilities.has(ANJIAN_ID), "reverted monkey lacks anjian")
	_ready_caster(monkey)
	state.get_player("player").gold = 100
	var after_revert := _cast(state, "p_monkey", Vector2i(1, 2))
	assert_eq(str(after_revert.get("error_code", "")), AnjianWallRulesScript.ERR_NO_ABILITY, "cannot cast after revert")
	assert_eq(state.board.wall_ids(), ["wall_1"], "wall persists after revert")
	var transformed2: Dictionary = QishierRulesScript.apply(
		state, "p_monkey", "p_bao", _qishier_ability()
	)
	assert_true(bool(transformed2.get("ok", false)), "second transform ok")
	_ready_caster(monkey)
	state.get_player("player").gold = 100
	var blocked := _cast(state, "p_monkey", Vector2i(1, 2))
	assert_eq(str(blocked.get("error_code", "")), AnjianWallRulesScript.ERR_WALL_EXISTS, "old wall blocks recast")
	assert_true(bao != null, "target bao still present")


func test_merge_rebinds_multiple_walls_to_new_three_star() -> void:
	var state = _state()
	var pieces := {"bao_an": _bao_def()}
	var a = _add_bao(state, "p_bao_a", Vector2i(1, 6), "player", 2)
	var b = _add_bao(state, "p_bao_b", Vector2i(2, 6), "player", 2)
	var c = _add_bao(state, "p_bao_c", Vector2i(3, 6), "player", 2)
	var player = state.get_player("player")
	player.gold = 100
	assert_true(bool(_cast(state, "p_bao_a", Vector2i(1, 4)).get("ok", false)), "a wall")
	player.gold = 100
	assert_true(bool(_cast(state, "p_bao_b", Vector2i(2, 2)).get("ok", false)), "b wall")
	player.gold = 100
	assert_true(bool(_cast(state, "p_bao_c", Vector2i(4, 4)).get("ok", false)), "c wall")
	assert_eq(state.board.wall_ids(), ["wall_1", "wall_2", "wall_3"], "three walls")
	var merged: Dictionary = MergeRulesScript.try_merge(state, "player", "bao_an", 2, pieces)
	assert_true(bool(merged.get("ok", false)), "merge 2★ x3 ok")
	var placement: Dictionary = (merged.get("merges", []) as Array)[0]
	assert_eq(str(placement.get("kind", "")), "bench", "merged to bench")
	var bench_index := int(placement.get("index", -1))
	var reserved_id: String = player.bench_unit_id(bench_index)
	assert_ne(reserved_id, "", "reserved unit id stored for wall rebind")
	for wall_id in state.board.wall_ids():
		assert_eq(str(state.board.wall_info(wall_id).get("owner_id", "")), reserved_id, "wall rebound to reserved id")
	assert_eq(state.board.wall_ids().size(), 3, "no wall dispelled")
	var deployed: Dictionary = DeploymentRulesScript.deploy_from_bench(
		state, "player", bench_index, Vector2i(1, 6), pieces
	)
	assert_true(bool(deployed.get("ok", false)), "deploy 3★ ok")
	var unit = state.find_unit(str(deployed.get("unit_id", "")))
	assert_true(unit != null, "3★ unit exists")
	if unit != null:
		assert_eq(str(unit.battle_unit_id), reserved_id, "deployed unit reuses reserved id")
		assert_eq(unit.star, 3, "3★")
		assert_true(unit.abilities.has(ANJIAN_ID), "3★ has anjian")
		_ready_caster(unit)
		player.gold = 100
		var blocked: Dictionary = _cast(state, reserved_id, Vector2i(0, 5))
		assert_eq(str(blocked.get("error_code", "")), AnjianWallRulesScript.ERR_WALL_EXISTS, "blocks while all walls live")
		state.board.remove_wall("wall_1")
		blocked = _cast(state, reserved_id, Vector2i(0, 5))
		assert_eq(str(blocked.get("error_code", "")), AnjianWallRulesScript.ERR_WALL_EXISTS, "still blocks with remaining walls")
		state.board.remove_wall("wall_2")
		state.board.remove_wall("wall_3")
		var allowed: Dictionary = _cast(state, reserved_id, Vector2i(0, 5))
		assert_true(bool(allowed.get("ok", false)), "cast allowed after all walls destroyed")
		assert_eq(str(allowed.get("owner_id", "")), reserved_id, "new wall owner is 3★ id")
	assert_true(a != null and b != null and c != null, "source units referenced")


func test_pending_merge_rebinds_walls_and_place_uses_reserved_id() -> void:
	var state = _state()
	var pieces := {"bao_an": _bao_def()}
	var player = state.get_player("player")
	for i in 8:
		player.set_bench_piece(i, "jade_spirit", 1)
	_add_bao(state, "p_bao_a", Vector2i(1, 6), "player", 2)
	_add_bao(state, "p_bao_b", Vector2i(2, 6), "player", 2)
	_add_bao(state, "p_bao_c", Vector2i(3, 6), "player", 2)
	player.gold = 100
	assert_true(bool(_cast(state, "p_bao_a", Vector2i(1, 4)).get("ok", false)), "a wall")
	player.gold = 100
	assert_true(bool(_cast(state, "p_bao_b", Vector2i(2, 2)).get("ok", false)), "b wall")
	player.gold = 100
	assert_true(bool(_cast(state, "p_bao_c", Vector2i(4, 4)).get("ok", false)), "c wall")
	var merged: Dictionary = MergeRulesScript.try_merge(state, "player", "bao_an", 2, pieces)
	assert_true(bool(merged.get("ok", false)), "merge ok")
	assert_true(state.is_pending_merge(), "bench full -> pending placement")
	var reserved_id := str(state.pending_merge.get("unit_id", ""))
	assert_ne(reserved_id, "", "pending records reserved unit id")
	for wall_id in state.board.wall_ids():
		assert_eq(str(state.board.wall_info(wall_id).get("owner_id", "")), reserved_id, "wall rebound at pending")
	var placed: Dictionary = MergeRulesScript.place_pending(
		state, "player", Vector2i(0, 6), pieces
	)
	assert_true(bool(placed.get("ok", false)), "place pending ok")
	assert_eq(str(placed.get("unit_id", "")), reserved_id, "placed unit uses reserved id")
	var unit = state.find_unit(reserved_id)
	assert_true(unit != null, "placed 3★ exists")
	if unit != null:
		assert_true(unit.abilities.has(ANJIAN_ID), "3★ has anjian")
		_ready_caster(unit)
		player.gold = 100
		var blocked := _cast(state, reserved_id, Vector2i(0, 5))
		assert_eq(str(blocked.get("error_code", "")), AnjianWallRulesScript.ERR_WALL_EXISTS, "blocked before walls destroyed")


func test_start_match_and_board_reset_clear_walls_and_serial() -> void:
	var state = _state()
	var bao = _add_bao(state, "p_bao", Vector2i(3, 6))
	assert_true(bool(_cast(state, "p_bao", Vector2i(3, 4)).get("ok", false)), "cast ok")
	state.active_side = "enemy"
	_add_attacker(state, "e_atk", "enemy", Vector2i(3, 3), 2, 1)
	assert_true(
		bool(AnjianWallRulesScript.attack_wall(state, "e_atk", "wall_1", Vector2i(3, 4)).get("ok", false)),
		"partial damage"
	)
	assert_eq(state.next_wall_serial, 2, "serial was 2")
	state.active_side = "player"
	MatchFlowScript.start_match(state)
	assert_true(state.board.wall_ids().is_empty(), "start_match clears walls")
	assert_eq(state.wall_events.size(), 0, "start_match clears wall_events")
	assert_eq(state.wall_seq, 0, "start_match clears wall_seq")
	assert_eq(state.next_wall_serial, 1, "start_match resets serial")
	state.get_player("player").gold = 100
	_ready_caster(bao)
	var recast := _cast(state, "p_bao", Vector2i(3, 4))
	assert_true(bool(recast.get("ok", false)), "recast after restart ok")
	assert_eq(str(recast.get("wall_id", "")), "wall_1", "wall id restarts at wall_1")
	assert_eq(state.wall_seq, 1, "events restart from 1")
	state.board.setup(8, 8)
	assert_true(state.board.wall_ids().is_empty(), "board.setup clears walls")


func test_match_over_rejects_cast_and_attack() -> void:
	var state = _state()
	var bao = _add_bao(state, "p_bao", Vector2i(3, 6))
	assert_true(_place_wall(state, "wall_t", "p_owner", "player", [Vector2i(3, 4)]), "wall")
	var enemy = _add_attacker(state, "e_atk", "enemy", Vector2i(3, 3), 2, 1)
	state.active_side = "enemy"
	state.winner = "player"
	var cast_res: Dictionary = _cast(state, "p_bao", Vector2i(3, 2))
	assert_eq(str(cast_res.get("error_code", "")), AnjianWallRulesScript.ERR_PHASE, "cast rejected after match over")
	var atk_res: Dictionary = AnjianWallRulesScript.attack_wall(state, "e_atk", "wall_t", Vector2i(3, 4))
	assert_eq(str(atk_res.get("error_code", "")), AnjianWallRulesScript.ERR_PHASE, "attack rejected after match over")
	state.winner = ""
	state.phase = "MATCH_END"
	cast_res = _cast(state, "p_bao", Vector2i(3, 2))
	assert_eq(str(cast_res.get("error_code", "")), AnjianWallRulesScript.ERR_PHASE, "cast rejected in MATCH_END")
	atk_res = AnjianWallRulesScript.attack_wall(state, "e_atk", "wall_t", Vector2i(3, 4))
	assert_eq(str(atk_res.get("error_code", "")), AnjianWallRulesScript.ERR_PHASE, "attack rejected in MATCH_END")
	assert_eq(state.wall_events.size(), 0, "no wall events")
	assert_true(bool(bao != null and enemy != null), "units referenced")


# ---------------------------------------------------------------------------
# 12. 数据驱动 / 边界
# ---------------------------------------------------------------------------

func test_data_driven_ability_copies_range_wall_cells_hp_cost_and_max() -> void:
	# range=2
	var s1 = _state()
	_add_bao(s1, "p_bao", Vector2i(3, 3))
	var ab_range := _ability()
	(ab_range["target"] as Dictionary)["range"] = 2
	assert_eq(
		str(_cast(s1, "p_bao", Vector2i(6, 3), ab_range).get("error_code", "")),
		AnjianWallRulesScript.ERR_INVALID_CELL, "range 2 rejects distance 3"
	)
	var r_range := _cast(s1, "p_bao", Vector2i(5, 3), ab_range)
	assert_true(bool(r_range.get("ok", false)), "range 2 allows distance 2")
	assert_eq(r_range.get("cells", []).size(), 3, "range 2 wall 1x3")

	# wall_cells=1, hp_per_cell=10
	var s2 = _state()
	_add_bao(s2, "p_bao", Vector2i(3, 3))
	var ab_one := _ability()
	(ab_one["effects"][0] as Dictionary)["wall_cells"] = 1
	(ab_one["effects"][0] as Dictionary)["hp_per_cell"] = 10
	var r_one := _cast(s2, "p_bao", Vector2i(3, 4), ab_one)
	assert_true(bool(r_one.get("ok", false)), "wall_cells=1 cast ok")
	assert_eq(r_one.get("cells", []), [Vector2i(3, 4)], "wall_cells=1 single cell")
	assert_eq(int(r_one.get("hp", 0)), 10, "hp_per_cell=10 applied")
	assert_eq(int(r_one.get("max_hp", 0)), 10, "max_hp=10 applied")
	assert_eq(s2.board.wall_info("wall_1").get("cells", []), [Vector2i(3, 4)], "board honors wall_cells=1")

	# 数据字段 wall_cells 允许奇数 1..5（1/3/5）；2/4/6/7 由 ConfigDB 拒绝。
	var db_cells = ConfigScript.new()
	assert_true(db_cells.load_all(), "ConfigDB loads for wall_cells validation")
	db_cells.errors.clear()
	var ab_five := _ability()
	(ab_five["effects"][0] as Dictionary)["wall_cells"] = 5
	db_cells._validate_wall_placement_effects(ab_five, "good_five")
	assert_eq(db_cells.errors.size(), 0, "wall_cells=5 accepted by ConfigDB")
	db_cells.errors.clear()
	var ab_two_cells := _ability()
	(ab_two_cells["effects"][0] as Dictionary)["wall_cells"] = 2
	db_cells._validate_wall_placement_effects(ab_two_cells, "bad_two")
	assert_gt(float(db_cells.errors.size()), 0.0, "wall_cells=2 rejected by ConfigDB")
	db_cells.errors.clear()
	db_cells._validate_wall_placement_effects(_ability(), "good_three")
	assert_eq(db_cells.errors.size(), 0, "wall_cells=3 accepted by ConfigDB")
	db_cells.free()

	# gold_cost=2
	var s4 = _state()
	_add_bao(s4, "p_bao", Vector2i(3, 6))
	s4.get_player("player").gold = 2
	var ab_gold := _ability()
	ab_gold["gold_cost"] = 2
	var r_gold := _cast(s4, "p_bao", Vector2i(3, 4), ab_gold)
	assert_true(bool(r_gold.get("ok", false)), "gold_cost=2 cast ok")
	assert_eq(int(s4.get_player("player").gold), 0, "cost 2 deducted")
	var s4b = _state()
	var bao4b = _add_bao(s4b, "p_bao", Vector2i(3, 6))
	s4b.get_player("player").gold = 1
	var r_short := _cast(s4b, "p_bao", Vector2i(3, 4), ab_gold)
	assert_eq(str(r_short.get("error_code", "")), AnjianWallRulesScript.ERR_NOT_ENOUGH_GOLD, "gold_cost 2 with 1 gold rejected")
	assert_eq(s4b.get_player("player").gold, 1, "short cast keeps gold")
	assert_false(bao4b.has_acted_this_turn, "short cast keeps action")

	# max_active_per_caster=2
	var s5 = _state()
	var bao5 = _add_bao(s5, "p_bao", Vector2i(3, 6))
	var ab_two := _ability()
	(ab_two["effects"][0] as Dictionary)["max_active_per_caster"] = 2
	var r_first := _cast(s5, "p_bao", Vector2i(3, 4), ab_two)
	assert_true(bool(r_first.get("ok", false)), "first of two walls ok")
	_ready_caster(bao5)
	s5.get_player("player").gold = 100
	var r_second := _cast(s5, "p_bao", Vector2i(1, 4), ab_two)
	assert_true(bool(r_second.get("ok", false)), "second wall allowed with max 2")
	_ready_caster(bao5)
	s5.get_player("player").gold = 100
	var r_third := _cast(s5, "p_bao", Vector2i(5, 4), ab_two)
	assert_eq(str(r_third.get("error_code", "")), AnjianWallRulesScript.ERR_WALL_EXISTS, "third blocked at max 2")
	assert_eq(s5.board.wall_ids().size(), 2, "exactly two walls")

	# action_cost must be "action"; flags=false 数据字段暂不支持（ConfigDB 拒绝，缺省 true）。
	var s6 = _state()
	_add_bao(s6, "p_bao", Vector2i(3, 3))
	var ab_none := _ability()
	ab_none["action_cost"] = "none"
	assert_eq(
		str(_cast(s6, "p_bao", Vector2i(3, 4), ab_none).get("error_code", "")),
		AnjianWallRulesScript.ERR_NO_EFFECT, "action_cost none rejected"
	)
	var ab_flags := _ability()
	(ab_flags["effects"][0] as Dictionary)["ally_pass_through"] = false
	var db_flags = ConfigScript.new()
	assert_true(db_flags.load_all(), "ConfigDB loads for flags validation")
	db_flags.errors.clear()
	db_flags._validate_wall_placement_effects(ab_flags, "bad_flags")
	assert_gt(float(db_flags.errors.size()), 0.0, "ally_pass_through=false rejected by ConfigDB")
	db_flags.free()


func test_real_config_data_ability_casts_with_star_unlock() -> void:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	var piece: Dictionary = db.get_piece("bao_an")
	var ability: Dictionary = db.get_ability(ANJIAN_ID)
	assert_true(AnjianWallRulesScript.is_anjian_ability(ability), "real ability is anjian")
	assert_true(AnjianWallRulesDataScript.is_supported_cast_ability(ability), "real ability supported")
	var state = _state()
	var unit = BattleUnitScript.new()
	unit.setup_from_data("p_bao_real", "bao_an", piece, "player", Vector2i(3, 6), 2)
	StarRulesScript.apply_to_unit(unit, piece, STAR_SCALING)
	unit.entry_seq = state.next_entry_seq()
	state.get_player("player").add_unit(unit)
	assert_true(state.board.place("p_bao_real", Vector2i(3, 6)), "real unit placed")
	assert_eq(unit.abilities, ["basic_attack", ANJIAN_ID], "2★ real abilities")
	var res: Dictionary = AnjianWallRulesScript.apply(state, "p_bao_real", ability, Vector2i(3, 4))
	assert_true(bool(res.get("ok", false)), "real data cast ok")
	assert_eq(int(res.get("hp", 0)), 90, "real data 1x3 90 hp")
	assert_eq(state.wall_seq, state.wall_events.size(), "wall_seq synced")
	assert_eq(state.get_player("player").gold, 99, "real data cost 1")
	db.free()


# ---------------------------------------------------------------------------
# 13. 3★ 安检墙升级（1×5 / 每格 60 / 连续截断 / by_star 数据驱动）
# ---------------------------------------------------------------------------

func test_star3_wall_1x5_300_and_spawn_event() -> void:
	var state = _state()
	var bao = _add_bao(state, "p_bao_3", Vector2i(4, 6), "player", 3)
	var res := _cast(state, "p_bao_3", Vector2i(4, 3), _ability_v2())
	assert_true(bool(res.get("ok", false)), "3★ cast 1x5 ok")
	assert_eq(
		res.get("cells", []),
		[Vector2i(2, 3), Vector2i(3, 3), Vector2i(4, 3), Vector2i(5, 3), Vector2i(6, 3)],
		"3★ 1x5 cells sorted"
	)
	assert_eq(int(res.get("hp", 0)), 300, "3★ hp 300")
	assert_eq(int(res.get("max_hp", 0)), 300, "3★ max_hp 300")
	assert_eq(state.wall_events.size(), 1, "spawn event recorded")
	assert_eq(state.wall_seq, state.wall_events.size(), "seq synced")
	var event: Dictionary = state.wall_events[0]
	_assert_event_keys(event, SPAWN_KEYS, "star3 spawn")
	assert_eq(event.get("cells", []), res.get("cells", []), "event cells 5")
	assert_eq(int(event.get("hp", 0)), 300, "event hp 300")
	assert_eq(int(event.get("max_hp", 0)), 300, "event max_hp 300")
	assert_eq(state.get_player("player").gold, 99, "3★ cost 1 gold")
	assert_true(bao.has_acted_this_turn, "3★ acted")
	assert_eq(state.board.wall_info("wall_1").get("cells", []).size(), 5, "board stores 5 cells")
	assert_eq(int(state.board.wall_info("wall_1").get("max_hp", 0)), 300, "board stores max 300")


func test_star3_continuous_truncation_1_3_5_empty_2_4_occupied() -> void:
	var state = _state()
	var bao = _add_bao(state, "p_bao_3", Vector2i(4, 6), "player", 3)
	for col in [2, 4, 7]:
		_add_attacker(state, "blocker_%d" % col, "enemy", Vector2i(col, 3))
	var ab := _ability_v2()
	var cases: Array = [
		[3, [Vector2i(3, 3)], 60],
		[1, [Vector2i(0, 3), Vector2i(1, 3)], 120],
		[5, [Vector2i(5, 3), Vector2i(6, 3)], 120],
	]
	for entry in cases:
		var center := Vector2i(int(entry[0]), 3)
		var res := _cast(state, "p_bao_3", center, ab)
		assert_true(bool(res.get("ok", false)), "cast center %s ok" % str(center))
		assert_eq(res.get("cells", []), entry[1], "continuous cells center %s" % str(center))
		assert_eq(int(res.get("hp", 0)), int(entry[2]), "continuous hp center %s" % str(center))
		state.board.clear_walls()
		_ready_caster(bao)
		state.get_player("player").gold = 100


func test_star3_truncation_lengths_and_board_boundaries() -> void:
	var ab := _ability_v2()
	# 1x4: left 1 empty + left 2 blocked; right 2 empty -> 240.
	var s4 = _state()
	_add_bao(s4, "p_bao_3", Vector2i(4, 6), "player", 3)
	_add_attacker(s4, "blocker_l2", "enemy", Vector2i(2, 3))
	var r4 := _cast(s4, "p_bao_3", Vector2i(4, 3), ab)
	assert_eq(
		r4.get("cells", []),
		[Vector2i(3, 3), Vector2i(4, 3), Vector2i(5, 3), Vector2i(6, 3)], "1x4 cells"
	)
	assert_eq(int(r4.get("hp", 0)), 240, "1x4 hp 240")
	# 1x3: right adjacent blocked -> left 2 + center = 180.
	var s3 = _state()
	_add_bao(s3, "p_bao_3", Vector2i(4, 6), "player", 3)
	_add_attacker(s3, "blocker_r1", "enemy", Vector2i(5, 3))
	var r3 := _cast(s3, "p_bao_3", Vector2i(4, 3), ab)
	assert_eq(
		r3.get("cells", []),
		[Vector2i(2, 3), Vector2i(3, 3), Vector2i(4, 3)], "1x3 cells"
	)
	assert_eq(int(r3.get("hp", 0)), 180, "1x3 hp 180")
	# 1x2: left adjacent blocked, right 1 free then right 2 blocked -> 120.
	var s2 = _state()
	_add_bao(s2, "p_bao_3", Vector2i(4, 6), "player", 3)
	_add_attacker(s2, "blocker_l1", "enemy", Vector2i(3, 3))
	_add_attacker(s2, "blocker_r2", "enemy", Vector2i(6, 3))
	var r2 := _cast(s2, "p_bao_3", Vector2i(4, 3), ab)
	assert_eq(r2.get("cells", []), [Vector2i(4, 3), Vector2i(5, 3)], "1x2 cells")
	assert_eq(int(r2.get("hp", 0)), 120, "1x2 hp 120")
	# 1x1: both adjacent cells blocked -> 60.
	var s1 = _state()
	_add_bao(s1, "p_bao_3", Vector2i(4, 6), "player", 3)
	_add_attacker(s1, "blocker_l1", "enemy", Vector2i(3, 3))
	_add_attacker(s1, "blocker_r1", "enemy", Vector2i(5, 3))
	var r1 := _cast(s1, "p_bao_3", Vector2i(4, 3), ab)
	assert_eq(r1.get("cells", []), [Vector2i(4, 3)], "1x1 cells")
	assert_eq(int(r1.get("hp", 0)), 60, "1x1 hp 60")
	# Boundary cases: center 0 -> right 2 (1x3=180); center 7 -> left 2 (1x3=180).
	var sb0 = _state()
	_add_bao(sb0, "p_bao_3", Vector2i(4, 6), "player", 3)
	var rb0 := _cast(sb0, "p_bao_3", Vector2i(0, 3), ab)
	assert_eq(rb0.get("cells", []), [Vector2i(0, 3), Vector2i(1, 3), Vector2i(2, 3)], "center 0 cells")
	assert_eq(int(rb0.get("hp", 0)), 180, "center 0 hp 180")
	var sb7 = _state()
	_add_bao(sb7, "p_bao_3", Vector2i(4, 6), "player", 3)
	var rb7 := _cast(sb7, "p_bao_3", Vector2i(7, 3), ab)
	assert_eq(rb7.get("cells", []), [Vector2i(5, 3), Vector2i(6, 3), Vector2i(7, 3)], "center 7 cells")
	assert_eq(int(rb7.get("hp", 0)), 180, "center 7 hp 180")
	# Boundary center 1 -> left1 + right2 = 4 cells=240; center 6 -> left2 + right1=4 cells=240.
	var sb1 = _state()
	_add_bao(sb1, "p_bao_3", Vector2i(4, 6), "player", 3)
	var rb1 := _cast(sb1, "p_bao_3", Vector2i(1, 3), ab)
	assert_eq(
		rb1.get("cells", []),
		[Vector2i(0, 3), Vector2i(1, 3), Vector2i(2, 3), Vector2i(3, 3)], "center 1 cells"
	)
	assert_eq(int(rb1.get("hp", 0)), 240, "center 1 hp 240")
	var sb6 = _state()
	_add_bao(sb6, "p_bao_3", Vector2i(4, 6), "player", 3)
	var rb6 := _cast(sb6, "p_bao_3", Vector2i(6, 3), ab)
	assert_eq(
		rb6.get("cells", []),
		[Vector2i(4, 3), Vector2i(5, 3), Vector2i(6, 3), Vector2i(7, 3)], "center 6 cells"
	)
	assert_eq(int(rb6.get("hp", 0)), 240, "center 6 hp 240")


func test_star3_wall_shared_pool_damage_and_destroyed() -> void:
	var state = _state()
	_add_bao(state, "p_bao_3", Vector2i(4, 6), "player", 3)
	assert_true(bool(_cast(state, "p_bao_3", Vector2i(4, 3), _ability_v2()).get("ok", false)), "cast 1x5")
	state.active_side = "enemy"
	var enemy = _add_attacker(state, "e_big", "enemy", Vector2i(4, 4), 100, 3)
	var r1 := AnjianWallRulesScript.attack_wall(state, "e_big", "wall_1", Vector2i(2, 3))
	assert_true(bool(r1.get("ok", false)), "hit far-left wall cell")
	assert_eq(int(r1.get("hp", 0)), 200, "300 -> 200 shared pool")
	assert_eq(int(r1.get("max_hp", 0)), 300, "max_hp 300")
	_reset_attack(enemy)
	var r2 := AnjianWallRulesScript.attack_wall(state, "e_big", "wall_1", Vector2i(6, 3))
	assert_eq(int(r2.get("hp", 0)), 100, "200 -> 100 shared pool")
	_reset_attack(enemy)
	var r3 := AnjianWallRulesScript.attack_wall(state, "e_big", "wall_1", Vector2i(4, 3))
	assert_true(bool(r3.get("destroyed", false)), "destroyed at 0")
	assert_eq(int(r3.get("hp", 0)), 0, "hp 0")
	assert_eq((r3.get("events", []) as Array).size(), 2, "damaged + destroyed")
	for cell in [
		Vector2i(2, 3), Vector2i(3, 3), Vector2i(4, 3), Vector2i(5, 3), Vector2i(6, 3),
	]:
		assert_false(state.board.is_occupied(cell), "5-cell wall cell freed %s" % str(cell))
	assert_eq(state.wall_seq, state.wall_events.size(), "seq synced")
	assert_eq(state.wall_events.size(), 5, "spawn + 2 damaged + damaged + destroyed")


func test_star3_wall_blocks_enemy_and_allows_ally_pass() -> void:
	var s_ally = _state()
	_add_bao(s_ally, "p_bao_3", Vector2i(4, 6), "player", 3)
	assert_true(
		bool(_cast(s_ally, "p_bao_3", Vector2i(4, 4), _ability_v2()).get("ok", false)),
		"3★ wall row4 cols2..6"
	)
	for col in range(2, 7):
		assert_true(s_ally.board.is_occupied(Vector2i(col, 4)), "wall occupied col %d" % col)
	var ally = _add_unit(
		s_ally, "player", "p_mover",
		_unit_def({"hp": 10, "atk": 1, "mov": 2, "rng": 1}), Vector2i(4, 3)
	)
	var ally_reach: Dictionary = MovementRulesScript.reachable_cells(s_ally.board, ally)
	assert_true(ally_reach.has(Vector2i(4, 5)), "ally passes through 3★ wall")
	assert_false(ally_reach.has(Vector2i(4, 4)), "ally cannot stop on 3★ wall cell")
	var s_enemy = _state()
	_add_bao(s_enemy, "p_bao_3", Vector2i(4, 6), "player", 3)
	assert_true(
		bool(_cast(s_enemy, "p_bao_3", Vector2i(4, 4), _ability_v2()).get("ok", false)),
		"3★ wall for enemy test"
	)
	var enemy = _add_unit(
		s_enemy, "enemy", "e_mover",
		_unit_def({"hp": 10, "atk": 1, "mov": 2, "rng": 1}), Vector2i(4, 3)
	)
	var enemy_reach: Dictionary = MovementRulesScript.reachable_cells(s_enemy.board, enemy)
	assert_false(enemy_reach.has(Vector2i(4, 5)), "enemy blocked by 3★ wall")
	assert_false(enemy_reach.has(Vector2i(4, 4)), "enemy cannot stop on 3★ wall cell")


func test_star2_vs_star3_same_scene_shapes_90_vs_300() -> void:
	var s2 = _state()
	_add_bao(s2, "p_bao_2", Vector2i(4, 6), "player", 2)
	var r2 := _cast(s2, "p_bao_2", Vector2i(4, 3), _ability_v2())
	assert_eq(r2.get("cells", []), [Vector2i(3, 3), Vector2i(4, 3), Vector2i(5, 3)], "2★ 1x3 cells")
	assert_eq(int(r2.get("hp", 0)), 90, "2★ 90 hp")
	var s3 = _state()
	_add_bao(s3, "p_bao_3", Vector2i(4, 6), "player", 3)
	var r3 := _cast(s3, "p_bao_3", Vector2i(4, 3), _ability_v2())
	assert_eq(
		r3.get("cells", []),
		[Vector2i(2, 3), Vector2i(3, 3), Vector2i(4, 3), Vector2i(5, 3), Vector2i(6, 3)],
		"3★ 1x5 cells"
	)
	assert_eq(int(r3.get("hp", 0)), 300, "3★ 300 hp")


func test_star_mapping_fallback_and_description_key_for_star() -> void:
	var base := _ability()
	var base_effect: Dictionary = (base["effects"] as Array)[0]
	assert_eq(AnjianWallRulesDataScript.wall_cells_count(base_effect, 1), 3, "base cells star1")
	assert_eq(AnjianWallRulesDataScript.wall_cells_count(base_effect, 3), 3, "base cells fallback star3")
	assert_eq(AnjianWallRulesDataScript.hp_per_cell(base_effect, 3), 30, "base hp fallback star3")
	base_effect["wall_cells"] = 5
	base_effect["hp_per_cell"] = 60
	assert_eq(AnjianWallRulesDataScript.wall_cells_count(base_effect, 3), 5, "base 5 cells works")
	assert_eq(AnjianWallRulesDataScript.hp_per_cell(base_effect, 3), 60, "base 60 hp works")
	var custom := _ability()
	var ce: Dictionary = (custom["effects"] as Array)[0]
	ce["wall_cells_by_star"] = {"1": 1, "2": 3, "3": 5}
	ce["hp_per_cell_by_star"] = {1: 10, 2: 30, 3: 60}
	assert_eq(AnjianWallRulesDataScript.wall_cells_count(ce, 1), 1, "map cells star1")
	assert_eq(AnjianWallRulesDataScript.wall_cells_count(ce, 2), 3, "map cells star2")
	assert_eq(AnjianWallRulesDataScript.wall_cells_count(ce, 3), 5, "map cells star3")
	assert_eq(AnjianWallRulesDataScript.hp_per_cell(ce, 1), 10, "map hp star1 (int key)")
	assert_eq(AnjianWallRulesDataScript.hp_per_cell(ce, 2), 30, "map hp star2")
	assert_eq(AnjianWallRulesDataScript.hp_per_cell(ce, 3), 60, "map hp star3")
	assert_eq(AnjianWallRulesDataScript.candidate_cells(Vector2i(4, 3), ce, 1).size(), 1, "candidate star1")
	assert_eq(AnjianWallRulesDataScript.candidate_cells(Vector2i(4, 3), ce, 2).size(), 3, "candidate star2")
	assert_eq(AnjianWallRulesDataScript.candidate_cells(Vector2i(4, 3), ce, 3).size(), 5, "candidate star3")
	assert_eq(AnjianWallRulesDataScript.wall_hp_for(5, ce, 3), 300, "wall_hp_for 5x60")
	assert_eq(AnjianWallRulesDataScript.wall_hp_for(1, ce, 1), 10, "wall_hp_for 1x10")
	custom["description_key_by_star"] = {"3": "ability.bao_an_anjian.desc_star3"}
	assert_eq(
		AnjianWallRulesDataScript.description_key_for_star(custom, 1),
		"ability.bao_an_anjian.desc", "desc fallback star1"
	)
	assert_eq(
		AnjianWallRulesDataScript.description_key_for_star(custom, 2),
		"ability.bao_an_anjian.desc", "desc fallback star2"
	)
	assert_eq(
		AnjianWallRulesDataScript.description_key_for_star(custom, 3),
		"ability.bao_an_anjian.desc_star3", "desc override star3"
	)


func test_star3_qishier_copy_casts_1x5_300() -> void:
	var state = _state()
	var bao3 = _add_bao(state, "p_bao3", Vector2i(3, 6), "player", 3)
	var monkey = _add_unit(
		state, "player", "p_monkey",
		_unit_def({"hp": 10, "atk": 2, "mov": 2, "rng": 1}), Vector2i(4, 6)
	)
	monkey.set_enhancements([QISHIER_ID])
	var copied := QishierRulesScript.apply(state, "p_monkey", "p_bao3", _qishier_ability())
	assert_true(bool(copied.get("ok", false)), "qishier copy star3 ok")
	assert_eq(monkey.star, 3, "copied form star 3")
	_ready_caster(monkey)
	state.get_player("player").gold = 100
	var res := _cast(state, "p_monkey", Vector2i(4, 3), _ability_v2())
	assert_true(bool(res.get("ok", false)), "copied 3★ casts 1x5")
	assert_eq(res.get("cells", []).size(), 5, "copied 3★ 5 cells")
	assert_eq(int(res.get("hp", 0)), 300, "copied 3★ 300 hp")
	assert_eq(str(res.get("owner_id", "")), "p_monkey", "owner monkey id")
	assert_true(bao3 != null, "target referenced")


func test_merge_star2_to_star3_keeps_old_wall_90_and_new_casts_300() -> void:
	var state = _state()
	var pieces := {"bao_an": _bao_def()}
	var player = state.get_player("player")
	_add_bao(state, "p_bao_a", Vector2i(1, 6), "player", 2)
	_add_bao(state, "p_bao_b", Vector2i(2, 6), "player", 2)
	_add_bao(state, "p_bao_c", Vector2i(3, 6), "player", 2)
	player.gold = 100
	assert_true(bool(_cast(state, "p_bao_a", Vector2i(1, 4), _ability_v2()).get("ok", false)), "a wall")
	player.gold = 100
	assert_true(bool(_cast(state, "p_bao_b", Vector2i(2, 2), _ability_v2()).get("ok", false)), "b wall")
	player.gold = 100
	assert_true(bool(_cast(state, "p_bao_c", Vector2i(4, 4), _ability_v2()).get("ok", false)), "c wall")
	for wall_id in state.board.wall_ids():
		assert_eq(int(state.board.wall_info(wall_id).get("max_hp", 0)), 90, "2★ walls start at 90")
	var merged: Dictionary = MergeRulesScript.try_merge(state, "player", "bao_an", 2, pieces)
	assert_true(bool(merged.get("ok", false)), "merge 2★ x3 ok")
	var bench_index := int(((merged.get("merges", []) as Array)[0] as Dictionary).get("index", -1))
	for wall_id in state.board.wall_ids():
		assert_eq(int(state.board.wall_info(wall_id).get("max_hp", 0)), 90, "old wall max_hp stays 90 after merge")
		assert_eq(state.board.wall_info(wall_id).get("cells", []).size(), 3, "old wall cells stay 3")
	var deployed: Dictionary = DeploymentRulesScript.deploy_from_bench(
		state, "player", bench_index, Vector2i(1, 6), pieces
	)
	assert_true(bool(deployed.get("ok", false)), "deploy 3★ ok")
	var unit = state.find_unit(str(deployed.get("unit_id", "")))
	assert_true(unit != null, "3★ exists")
	if unit != null:
		assert_eq(unit.star, 3, "new unit star3")
		_ready_caster(unit)
		player.gold = 100
		var blocked := _cast(state, str(unit.battle_unit_id), Vector2i(4, 3), _ability_v2())
		assert_eq(str(blocked.get("error_code", "")), AnjianWallRulesScript.ERR_WALL_EXISTS, "old walls block new 3★")
		for wall_id in state.board.wall_ids():
			state.board.remove_wall(wall_id)
		_ready_caster(unit)
		player.gold = 100
		var allowed := _cast(state, str(unit.battle_unit_id), Vector2i(4, 3), _ability_v2())
		assert_true(bool(allowed.get("ok", false)), "new 3★ casts after old walls gone")
		assert_eq(allowed.get("cells", []).size(), 5, "new 3★ 1x5")
		assert_eq(int(allowed.get("hp", 0)), 300, "new 3★ 300 hp")


func test_star3_target_cells_unchanged_by_star() -> void:
	var s2 = _state()
	var bao2 = _add_bao(s2, "p2", Vector2i(0, 0), "player", 2)
	var cells2: Array[Vector2i] = AnjianWallRulesScript.target_cells(s2, bao2, _ability_v2())
	var s3 = _state()
	var bao3 = _add_bao(s3, "p3", Vector2i(0, 0), "player", 3)
	var cells3: Array[Vector2i] = AnjianWallRulesScript.target_cells(s3, bao3, _ability_v2())
	assert_eq(cells3.size(), 24, "3★ target cells count 24")
	assert_eq(cells3, cells2, "target cells independent of star")


func test_real_config_star3_mapping_and_description_keys() -> void:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	var piece: Dictionary = db.get_piece("bao_an")
	var ability: Dictionary = db.get_ability(ANJIAN_ID)
	var effect: Dictionary = AnjianWallRulesDataScript.wall_effect(ability)
	assert_eq(AnjianWallRulesDataScript.wall_cells_count(effect, 2), 3, "real 2★ cells 3")
	assert_eq(AnjianWallRulesDataScript.wall_cells_count(effect, 3), 5, "real 3★ cells 5")
	assert_eq(AnjianWallRulesDataScript.hp_per_cell(effect, 2), 30, "real 2★ hp 30")
	assert_eq(AnjianWallRulesDataScript.hp_per_cell(effect, 3), 60, "real 3★ hp 60")
	assert_eq(
		AnjianWallRulesDataScript.description_key_for_star(ability, 2),
		"ability.bao_an_anjian.desc", "real desc 1/2"
	)
	assert_eq(
		AnjianWallRulesDataScript.description_key_for_star(ability, 3),
		"ability.bao_an_anjian.desc_star3", "real desc 3"
	)
	var state = _state()
	var unit = BattleUnitScript.new()
	unit.setup_from_data("p_bao_real3", "bao_an", piece, "player", Vector2i(4, 6), 3)
	StarRulesScript.apply_to_unit(unit, piece, STAR_SCALING)
	unit.entry_seq = state.next_entry_seq()
	state.get_player("player").add_unit(unit)
	assert_true(state.board.place("p_bao_real3", Vector2i(4, 6)), "real 3★ placed")
	assert_eq(unit.star, 3, "real 3★ star")
	var res: Dictionary = AnjianWallRulesScript.apply(
		state, "p_bao_real3", ability, Vector2i(4, 3)
	)
	assert_true(bool(res.get("ok", false)), "real 3★ cast ok")
	assert_eq(res.get("cells", []).size(), 5, "real 3★ 5 cells")
	assert_eq(int(res.get("max_hp", 0)), 300, "real 3★ 300 hp")
	db.free()


## 三合待放置预留 id：pending_reserved_ids（head + 队列）/ reserve_unique_unit_id
## 避让既有单位与待放置预留 id；无墙 / 空 old_ids 旧路径不占 serial。
func test_pending_reserved_ids_and_reserve_unique_unit_id_avoid_conflicts() -> void:
	var state = _state()
	var player = state.get_player("player")
	player.unit_serial = 5
	state.pending_merge = {
		"side": "player", "piece_id": "x", "star": 2, "unit_id": "player_bao_an_6",
	}
	state.pending_merge_queue = [
		{"side": "player", "piece_id": "x", "star": 2, "unit_id": "player_bao_an_7"},
		{"side": "player", "piece_id": "x", "star": 2, "unit_id": "player_bao_an_8"},
		{"side": "player", "piece_id": "x", "star": 2},
	]
	var reserved: Dictionary = AnjianWallRulesDataScript.pending_reserved_ids(state)
	assert_eq(reserved.size(), 3, "head + two queued ids reserved")
	assert_true(reserved.has("player_bao_an_6"), "head unit_id reserved")
	assert_true(reserved.has("player_bao_an_7"), "queue[0] unit_id reserved")
	assert_true(reserved.has("player_bao_an_8"), "queue[1] unit_id reserved")
	assert_false(reserved.has("player_bao_an_5"), "unrelated id not reserved")
	# ① / ② 队列多项全部避让：serial 5->6/7/8 均被预留 -> 9。
	var new_id: String = AnjianWallRulesDataScript.reserve_unique_unit_id(
		player, "bao_an", reserved
	)
	assert_eq(new_id, "player_bao_an_9", "skips reserved head + queue ids")
	assert_eq(int(player.unit_serial), 9, "serial advanced past reserved ids")
	# 既有单位 id 也避让（serial 9->10 已被棋盘单位占用 -> 11）。
	_add_bao(state, "player_bao_an_10", Vector2i(4, 5), "player", 1)
	var next_id: String = AnjianWallRulesDataScript.reserve_unique_unit_id(
		player, "bao_an", reserved
	)
	assert_eq(next_id, "player_bao_an_11", "skips existing unit id")
	assert_eq(int(player.unit_serial), 11, "serial advanced past existing unit")
	# 空 pending / 无 unit_id 条目被忽略。
	state.pending_merge = {}
	state.pending_merge_queue = []
	assert_true(
		AnjianWallRulesDataScript.pending_reserved_ids(state).is_empty(),
		"empty pending -> no reserved ids"
	)
	state.pending_merge = {"side": "player", "piece_id": "x", "star": 2}
	assert_true(
		AnjianWallRulesDataScript.pending_reserved_ids(state).is_empty(),
		"pending without unit_id ignored"
	)
	# 真实三合预留：有墙才生成新 id，且避让 head + 队列预留 id。
	var state2 = _state()
	var player2 = state2.get_player("player")
	_add_bao(state2, "p_bao_a", Vector2i(1, 6), "player", 2)
	_add_bao(state2, "p_bao_b", Vector2i(2, 6), "player", 2)
	_add_bao(state2, "p_bao_c", Vector2i(3, 6), "player", 2)
	assert_true(bool(_cast(state2, "p_bao_a", Vector2i(1, 4)).get("ok", false)), "a wall")
	assert_true(bool(_cast(state2, "p_bao_b", Vector2i(2, 2)).get("ok", false)), "b wall")
	assert_true(bool(_cast(state2, "p_bao_c", Vector2i(4, 4)).get("ok", false)), "c wall")
	player2.unit_serial = 10
	state2.pending_merge = {
		"side": "player", "piece_id": "x", "star": 2, "unit_id": "player_bao_an_11",
	}
	state2.pending_merge_queue = [
		{"side": "player", "piece_id": "x", "star": 2, "unit_id": "player_bao_an_12"},
		{"side": "player", "piece_id": "x", "star": 2, "unit_id": "player_bao_an_13"},
	]
	var merged_id: String = AnjianWallRulesScript.reserve_merge_unit_id(
		state2, player2, ["p_bao_a", "p_bao_b", "p_bao_c"], "bao_an"
	)
	assert_eq(merged_id, "player_bao_an_14", "merge reserved id skips head + queue ids")
	assert_true(merged_id != "player_bao_an_11" and merged_id != "player_bao_an_12" \
		and merged_id != "player_bao_an_13", "no clash with pending reserved ids")
	for wall_id in state2.board.wall_ids():
		assert_eq(
			str(state2.board.wall_info(wall_id).get("owner_id", "")), merged_id,
			"wall rebound to non-clashing id"
		)
	# ③ 无墙 / 空 old_ids：返回 ""、不消耗 serial（旧路径行为不变）。
	var state3 = _state()
	var player3 = state3.get_player("player")
	var serial_before := int(player3.unit_serial)
	assert_eq(
		AnjianWallRulesScript.reserve_merge_unit_id(state3, player3, [], "bao_an"),
		"", "empty old_ids -> no reserved id"
	)
	assert_eq(int(player3.unit_serial), serial_before, "empty old_ids does not consume serial")
	assert_eq(
		AnjianWallRulesScript.reserve_merge_unit_id(state3, player3, ["ghost"], "bao_an"),
		"", "no wall -> no reserved id"
	)
	assert_eq(int(player3.unit_serial), serial_before, "no wall does not consume serial")
	var plain_id: String = AnjianWallRulesDataScript.reserve_unique_unit_id(player3, "bao_an", {})
	assert_eq(plain_id, "player_bao_an_1", "no conflict uses next serial id")
	assert_eq(int(player3.unit_serial), 1, "serial consumed once")
