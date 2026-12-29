extends "res://tests/test_case.gd"

## 肾王被动「补肾」（2026-12-29 用户下单；2026-12-30 改名「补肾」）核心规则：
## - 阈值：1★ ATK>=6 +1 / 2★ ATK>=12 +2 / 3★ ATK>=18 +3（按当前星级与当前 ATK，含加成）；
## - 回合结束触发、永久累加、多次回合结束可重复叠加、多只肾王各自独立叠加；
## - 仅棋盘存活棋子（备战席 / 死亡不触发）；三合按新星级判定；七十二变复制体独立触发；
## - 事件字段齐全、无随机；MatchFlow.start_match 清零。

const MatchStateScript = preload("res://core/model/match_state.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const StarRulesScript = preload("res://core/rules/star_rules.gd")
const GoldCapBonusRulesScript = preload("res://core/rules/gold_cap_bonus_rules.gd")
const EconomyRulesScript = preload("res://core/rules/economy_rules.gd")
const ProtectionShieldRulesScript = preload("res://core/rules/protection_shield_rules.gd")

const ABILITY_ID := "shen_wang_gold_cap"
const STAR_SCALING := {"hp": [1.0, 2.0, 4.0], "atk": [1.0, 2.0, 4.0]}


func _hero_def() -> Dictionary:
	return {
		"is_hero": true, "rarity": 0,
		"attack_pattern": "any", "move_pattern": "any",
		"stats": {"hp": 30, "atk": 1, "mov": 1, "rng": 1},
	}


func _shen_wang_def() -> Dictionary:
	return {
		"id": "shen_wang", "rarity": 2, "cost": 3,
		"attack_pattern": "any", "move_pattern": "orthogonal",
		"abilities": ["basic_attack", ABILITY_ID],
		"stats": {"hp": 6, "atk": 1, "mov": 3, "rng": 2},
		"stats_by_star": {
			"1": {"hp": 6, "atk": 1, "mov": 3, "rng": 2},
			"2": {"hp": 12, "atk": 2, "mov": 3, "rng": 2},
			"3": {"hp": 24, "atk": 4, "mov": 3, "rng": 2},
		},
	}


func _monkey_def() -> Dictionary:
	return {
		"id": "monkey_king", "rarity": 1, "cost": 3,
		"attack_pattern": "forward_arc", "move_pattern": "airwalk",
		"abilities": ["basic_attack"],
		"stats": {"hp": 3, "atk": 3, "mov": 2, "rng": 1},
	}


func _gold_cap_ability() -> Dictionary:
	return {
		"id": ABILITY_ID,
		"type": "passive",
		"trigger": "on_turn_end",
		"effects": [{
			"type": "gold_cap_bonus",
			"min_atk_by_star": {"1": 6, "2": 12, "3": 18},
			"bonus_by_star": {"1": 1, "2": 2, "3": 3},
		}],
	}


func _abilities() -> Dictionary:
	return {
		"basic_attack": {"id": "basic_attack", "type": "basic"},
		ABILITY_ID: _gold_cap_ability(),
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


func _add_shen_wang(
	state, unit_id: String, side: String, pos: Vector2i, star := 1,
	atk_override := -1, bonuses: Dictionary = {}
):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(
		unit_id, "shen_wang", _shen_wang_def(), side, pos, star, bonuses
	)
	StarRulesScript.apply_to_unit(unit, _shen_wang_def(), STAR_SCALING)
	if atk_override >= 0:
		unit.atk = atk_override
	assert_true(state.board.place(unit_id, pos), "place %s" % unit_id)
	state.get_player(side).add_unit(unit)
	unit.entry_seq = state.next_entry_seq()
	return unit


func test_shen_wang_gold_cap_effect_helpers() -> void:
	var ability := _gold_cap_ability()
	assert_true(GoldCapBonusRulesScript.is_gold_cap_bonus_passive(ability), "generic passive")
	var effect: Dictionary = GoldCapBonusRulesScript.effect_for(ability)
	assert_false(effect.is_empty(), "effect_for finds gold_cap_bonus")
	assert_eq(GoldCapBonusRulesScript.min_atk_for(effect, 1), 6, "1★ threshold 6")
	assert_eq(GoldCapBonusRulesScript.min_atk_for(effect, 2), 12, "2★ threshold 12")
	assert_eq(GoldCapBonusRulesScript.min_atk_for(effect, 3), 18, "3★ threshold 18")
	assert_eq(GoldCapBonusRulesScript.min_atk_for(effect, 0), 6, "star clamped to 1")
	assert_eq(GoldCapBonusRulesScript.min_atk_for(effect, 9), 18, "star clamped to 3")
	assert_eq(GoldCapBonusRulesScript.bonus_for(effect, 1), 1, "1★ bonus 1")
	assert_eq(GoldCapBonusRulesScript.bonus_for(effect, 2), 2, "2★ bonus 2")
	assert_eq(GoldCapBonusRulesScript.bonus_for(effect, 3), 3, "3★ bonus 3")
	assert_eq(GoldCapBonusRulesScript.bonus_for({}, 2), 0, "missing map returns 0")
	assert_eq(GoldCapBonusRulesScript.min_atk_for({}, 2), 0, "missing map returns 0")
	# 仅 type=passive 且 effect type 匹配才返回。
	assert_true(
		GoldCapBonusRulesScript.effect_for({"type": "active", "effects": [
			{"type": "gold_cap_bonus", "min_atk_by_star": {"1": 6}, "bonus_by_star": {"1": 1}}
		]}).is_empty(),
		"active ability rejected"
	)
	assert_false(
		GoldCapBonusRulesScript.is_gold_cap_bonus_passive({
			"type": "passive", "effects": [{"type": "attack_misdirect", "chance": 0.5}],
		}),
		"other passive rejected"
	)


func test_shen_wang_gold_cap_thresholds_by_star() -> void:
	# 1★：atk 5 不触发；atk 6 触发 +1。
	var state = _state()
	_add_shen_wang(state, "p_low", "player", Vector2i(1, 6), 1, 5)
	var events: Array = GoldCapBonusRulesScript.resolve_turn_end(state, "player", _abilities())
	assert_eq(events.size(), 0, "1★ atk 5 does not trigger")
	assert_eq(state.get_player("player").gold_cap_bonus, 0, "no bonus at atk 5")
	_add_shen_wang(state, "p_ok", "player", Vector2i(2, 6), 1, 6)
	events = GoldCapBonusRulesScript.resolve_turn_end(state, "player", _abilities())
	assert_eq(events.size(), 1, "1★ atk 6 triggers")
	assert_eq(state.get_player("player").gold_cap_bonus, 1, "1★ bonus +1")
	# 2★：atk 11 不触发；atk 12 触发 +2。
	var state2 = _state()
	_add_shen_wang(state2, "p_low2", "player", Vector2i(1, 6), 2, 11)
	var events2: Array = GoldCapBonusRulesScript.resolve_turn_end(state2, "player", _abilities())
	assert_eq(events2.size(), 0, "2★ atk 11 does not trigger")
	_add_shen_wang(state2, "p_ok2", "player", Vector2i(2, 6), 2, 12)
	events2 = GoldCapBonusRulesScript.resolve_turn_end(state2, "player", _abilities())
	assert_eq(events2.size(), 1, "2★ atk 12 triggers")
	assert_eq(state2.get_player("player").gold_cap_bonus, 2, "2★ bonus +2")
	# 3★：atk 17 不触发；atk 18 触发 +3。
	var state3 = _state()
	_add_shen_wang(state3, "p_low3", "player", Vector2i(1, 6), 3, 17)
	var events3: Array = GoldCapBonusRulesScript.resolve_turn_end(state3, "player", _abilities())
	assert_eq(events3.size(), 0, "3★ atk 17 does not trigger")
	_add_shen_wang(state3, "p_ok3", "player", Vector2i(2, 6), 3, 18)
	events3 = GoldCapBonusRulesScript.resolve_turn_end(state3, "player", _abilities())
	assert_eq(events3.size(), 1, "3★ atk 18 triggers")
	assert_eq(state3.get_player("player").gold_cap_bonus, 3, "3★ bonus +3")


func test_shen_wang_gold_cap_atk_includes_bonuses() -> void:
	# 1★ 基础 atk 1 + 永久加成 5 = 6 → 达标 +1。
	var state = _state()
	var unit = _add_shen_wang(state, "p_bonus", "player", Vector2i(1, 6), 1, -1, {"atk": 5})
	assert_eq(unit.atk, 6, "1★ base 1 + bonus 5 = 6")
	var events: Array = GoldCapBonusRulesScript.resolve_turn_end(state, "player", _abilities())
	assert_eq(events.size(), 1, "bonus atk qualifies")
	assert_eq(int(events[0].get("atk", 0)), 6, "event atk 6")
	assert_eq(int(events[0].get("threshold", 0)), 6, "event threshold 6")
	assert_eq(state.get_player("player").gold_cap_bonus, 1, "bonus applied")
	# 2★ 基础 atk 2 + 10 = 12 → 达标 +2。
	var state2 = _state()
	_add_shen_wang(state2, "p_bonus2", "player", Vector2i(1, 6), 2, -1, {"atk": 10})
	events = GoldCapBonusRulesScript.resolve_turn_end(state2, "player", _abilities())
	assert_eq(events.size(), 1, "2★ bonus atk qualifies")
	assert_eq(state2.get_player("player").gold_cap_bonus, 2, "2★ bonus +2")


func test_shen_wang_gold_cap_repeats_each_turn_and_stacks_multiple() -> void:
	var state = _state()
	_add_shen_wang(state, "p_a", "player", Vector2i(1, 6), 1, 6)
	_add_shen_wang(state, "p_b", "player", Vector2i(2, 6), 1, 6)
	var events: Array = GoldCapBonusRulesScript.resolve_turn_end(state, "player", _abilities())
	assert_eq(events.size(), 2, "two kidneys trigger independently")
	assert_eq(state.get_player("player").gold_cap_bonus, 2, "two 1★ -> +2")
	assert_eq(str(events[0].get("unit_id", "")), "p_a", "entry order first p_a")
	assert_eq(int(events[0].get("gold_cap_bonus", 0)), 1, "first cumulative 1")
	assert_eq(str(events[1].get("unit_id", "")), "p_b", "entry order second p_b")
	assert_eq(int(events[1].get("gold_cap_bonus", 0)), 2, "second cumulative 2")
	# 连续 3 个回合结束各 +1（2 只共 +6）。
	for i in 3:
		events = GoldCapBonusRulesScript.resolve_turn_end(state, "player", _abilities())
		assert_eq(events.size(), 2, "round %d both trigger" % i)
	assert_eq(state.get_player("player").gold_cap_bonus, 8, "2 + 3*2 = 8 cumulative")
	# 单只肾王连续 3 个回合结束 → +3。
	var single = _state()
	_add_shen_wang(single, "p_solo", "player", Vector2i(1, 6), 1, 6)
	for i in 3:
		GoldCapBonusRulesScript.resolve_turn_end(single, "player", _abilities())
	assert_eq(single.get_player("player").gold_cap_bonus, 3, "single 1★ over 3 turns -> +3")


func test_shen_wang_gold_cap_event_fields_and_no_other_side_trigger() -> void:
	var state = _state()
	_add_shen_wang(state, "p_ok", "player", Vector2i(1, 6), 1, 6)
	_add_shen_wang(state, "e_ok", "enemy", Vector2i(6, 1), 1, 6)
	var events: Array = GoldCapBonusRulesScript.resolve_turn_end(state, "player", _abilities())
	assert_eq(events.size(), 1, "only active side triggers")
	var event: Dictionary = events[0]
	for field in [
		"type", "side", "unit_id", "ability_id", "star", "atk",
		"threshold", "bonus", "gold_cap_bonus",
	]:
		assert_true(event.has(field), "event has field %s" % field)
	assert_eq(event.size(), 9, "event exactly 9 fields")
	assert_eq(str(event.get("type", "")), "gold_cap_bonus", "event type")
	assert_eq(str(event.get("side", "")), "player", "event side")
	assert_eq(str(event.get("unit_id", "")), "p_ok", "event unit_id")
	assert_eq(str(event.get("ability_id", "")), ABILITY_ID, "event ability_id")
	assert_eq(int(event.get("star", 0)), 1, "event star")
	assert_eq(int(event.get("atk", 0)), 6, "event atk")
	assert_eq(int(event.get("threshold", 0)), 6, "event threshold")
	assert_eq(int(event.get("bonus", 0)), 1, "event bonus")
	assert_eq(int(event.get("gold_cap_bonus", 0)), 1, "event cumulative bonus")
	assert_eq(state.get_player("enemy").gold_cap_bonus, 0, "enemy untouched")
	# 敌方自己的回合结束才给敌方加。
	var enemy_events: Array = GoldCapBonusRulesScript.resolve_turn_end(
		state, "enemy", _abilities()
	)
	assert_eq(enemy_events.size(), 1, "enemy triggers on its own turn end")
	assert_eq(state.get_player("enemy").gold_cap_bonus, 1, "enemy bonus +1")


func test_shen_wang_gold_cap_bench_and_dead_do_not_trigger() -> void:
	var state = _state()
	var player = state.get_player("player")
	player.ensure_bench()
	player.set_bench_piece(0, "shen_wang", 1)
	# 备战席肾王不算（即使假设其 ATK 达标）；棋盘空 → 无事件。
	var events: Array = GoldCapBonusRulesScript.resolve_turn_end(state, "player", _abilities())
	assert_eq(events.size(), 0, "bench kidney does not trigger")
	assert_eq(player.gold_cap_bonus, 0, "no bonus from bench")
	# 棋盘上死亡（未清理）单位不触发。
	var dead = _add_shen_wang(state, "p_dead", "player", Vector2i(1, 6), 1, 6)
	dead.hp = 0
	dead.alive = false
	events = GoldCapBonusRulesScript.resolve_turn_end(state, "player", _abilities())
	assert_eq(events.size(), 0, "dead kidney does not trigger")
	assert_eq(player.gold_cap_bonus, 0, "no bonus from dead")


func test_shen_wang_gold_cap_after_merge_star_and_transform_copy() -> void:
	# 三合后按新星级判定：2★ atk 12 -> +2。
	var state = _state()
	_add_shen_wang(state, "p_two", "player", Vector2i(1, 6), 2, 12)
	var events: Array = GoldCapBonusRulesScript.resolve_turn_end(state, "player", _abilities())
	assert_eq(events.size(), 1, "2★ merged kidney triggers")
	assert_eq(int(events[0].get("star", 0)), 2, "event star 2")
	assert_eq(int(events[0].get("threshold", 0)), 12, "event threshold 12")
	assert_eq(int(events[0].get("bonus", 0)), 2, "event bonus 2")
	assert_eq(state.get_player("player").gold_cap_bonus, 2, "2★ +2")
	# 七十二变复制体（abilities 来自形态快照）独立触发。
	var copy_state = _state()
	var monkey = BattleUnitScript.new()
	monkey.setup_from_data("p_monkey", "monkey_king", _monkey_def(), "player", Vector2i(1, 6), 1)
	copy_state.get_player("player").add_unit(monkey)
	assert_true(copy_state.board.place("p_monkey", Vector2i(1, 6)), "place monkey")
	monkey.entry_seq = copy_state.next_entry_seq()
	var target = BattleUnitScript.new()
	target.setup_from_data(
		"e_source", "shen_wang", _shen_wang_def(), "enemy", Vector2i(6, 0), 1
	)
	StarRulesScript.apply_to_unit(target, _shen_wang_def(), STAR_SCALING)
	target.atk = 6
	var copied: Dictionary = target.snapshot_form()
	monkey.apply_form_snapshot(copied)
	assert_true(
		monkey.abilities.has(ABILITY_ID), "transformed monkey copies gold_cap ability"
	)
	assert_eq(monkey.atk, 6, "copied atk 6")
	var copy_events: Array = GoldCapBonusRulesScript.resolve_turn_end(
		copy_state, "player", _abilities()
	)
	assert_eq(copy_events.size(), 1, "transform copy triggers independently")
	assert_eq(str(copy_events[0].get("unit_id", "")), "p_monkey", "copy event unit id")
	assert_eq(copy_state.get_player("player").gold_cap_bonus, 1, "player bonus +1")
	# 恢复原形（不再拥有该被动）后不触发。
	var base_snap := {
		"def_id": "monkey_king", "faction": "", "copyable": true,
		"hp": 3, "max_hp": 3, "atk": 3, "mov": 2, "rng": 1, "rarity": 1, "star": 1,
		"abilities": ["basic_attack"],
	}
	monkey.apply_form_snapshot(base_snap)
	var after_restore: Array = GoldCapBonusRulesScript.resolve_turn_end(
		copy_state, "player", _abilities()
	)
	assert_eq(after_restore.size(), 0, "restored monkey without passive does not trigger")


func test_shen_wang_gold_cap_start_match_resets_bonus() -> void:
	var state = _state()
	state.get_player("player").gold_cap_bonus = 7
	state.get_player("enemy").gold_cap_bonus = 3
	MatchFlowScript.start_match(state)
	assert_eq(state.get_player("player").gold_cap_bonus, 0, "player bonus cleared on start_match")
	assert_eq(state.get_player("enemy").gold_cap_bonus, 0, "enemy bonus cleared on start_match")


func test_shen_wang_gold_cap_clamps_at_max() -> void:
	assert_eq(GoldCapBonusRulesScript.GOLD_CAP_BONUS_MAX, 999, "cap constant 999 syncs snapshot")
	var state = _state()
	var player = state.get_player("player")
	player.gold_cap_bonus = 998
	_add_shen_wang(state, "p_cap1", "player", Vector2i(1, 6), 1, 6)
	var events: Array = GoldCapBonusRulesScript.resolve_turn_end(state, "player", _abilities())
	assert_eq(events.size(), 1, "kidney triggers at 998")
	assert_eq(player.gold_cap_bonus, 999, "998 + 1 clamped to 999")
	assert_eq(int(events[0].get("gold_cap_bonus", 0)), 999, "event reports clamped 999")
	# 3★ +3 也不能突破 999。
	player.gold_cap_bonus = 998
	_add_shen_wang(state, "p_cap3", "player", Vector2i(2, 6), 3, 18)
	events = GoldCapBonusRulesScript.resolve_turn_end(state, "player", _abilities())
	assert_eq(events.size(), 2, "both kidneys trigger")
	assert_eq(player.gold_cap_bonus, 999, "998 + 1 + 3 clamped to 999")
	assert_eq(int(events[1].get("gold_cap_bonus", 0)), 999, "second event reports clamped 999")
	# 已在上限时继续触发仍保持 999。
	events = GoldCapBonusRulesScript.resolve_turn_end(state, "player", _abilities())
	assert_eq(events.size(), 2, "still triggers at cap")
	assert_eq(player.gold_cap_bonus, 999, "stays at 999")
	assert_eq(int(events[0].get("gold_cap_bonus", 0)), 999, "first event stays 999")
	assert_eq(int(events[1].get("gold_cap_bonus", 0)), 999, "second event stays 999")


func test_shen_wang_gold_cap_persists_after_kidney_removed() -> void:
	var state = _state()
	var player = state.get_player("player")
	var unit = _add_shen_wang(state, "p_gone", "player", Vector2i(1, 6), 1, 6)
	var events: Array = GoldCapBonusRulesScript.resolve_turn_end(state, "player", _abilities())
	assert_eq(events.size(), 1, "first trigger")
	assert_eq(player.gold_cap_bonus, 1, "bonus 1")
	# 出售 / 死亡 / 三合移除肾王后金币上限加成永久保留，且不再新增。
	player.remove_unit(unit.battle_unit_id)
	state.board.remove_at(unit.pos)
	events = GoldCapBonusRulesScript.resolve_turn_end(state, "player", _abilities())
	assert_eq(events.size(), 0, "removed kidney no longer triggers")
	assert_eq(player.gold_cap_bonus, 1, "bonus persists after removal")
	for i in 3:
		GoldCapBonusRulesScript.resolve_turn_end(state, "player", _abilities())
	assert_eq(player.gold_cap_bonus, 1, "bonus unchanged on later turn ends")


func test_shen_wang_gold_cap_triggers_inside_protection_shield() -> void:
	var state = _state()
	var unit = _add_shen_wang(state, "p_shielded", "player", Vector2i(1, 6), 1, 6)
	unit.add_timed_effect("protection_shield", "player", 5, {
		"caster_id": "p_caster",
		"caster_side": "player",
		"target_id": "p_shielded",
		"cell": unit.pos,
		"max_turns": 5,
	})
	assert_true(ProtectionShieldRulesScript.is_shielded(unit), "shield attached")
	var events: Array = GoldCapBonusRulesScript.resolve_turn_end(state, "player", _abilities())
	assert_eq(events.size(), 1, "shielded kidney still triggers")
	assert_eq(state.get_player("player").gold_cap_bonus, 1, "shielded kidney +1")


func test_shen_wang_gold_cap_triggers_when_summoning_sick_same_turn() -> void:
	var state = _state()
	var unit = _add_shen_wang(state, "p_sick", "player", Vector2i(1, 6), 1, 6)
	unit.entered_board_this_turn = true
	unit.summoned_this_turn = true
	unit.has_acted_this_turn = true
	var economy := {
		"mode": "fixed_reset", "grant_per_turn": 100, "reset_on_turn_start": true,
	}
	var result: Dictionary = MatchFlowScript.end_turn(
		state, "player", economy, {}, _abilities()
	)
	assert_true(bool(result.get("ok", false)), "end_turn ok")
	assert_eq(
		state.get_player("player").gold_cap_bonus, 1,
		"summoning sick kidney triggers at same turn end"
	)
	var saw_gold_event := false
	for event in result.get("events", []):
		if str((event as Dictionary).get("type", "")) == "gold_cap_bonus":
			saw_gold_event = true
	assert_true(saw_gold_event, "gold_cap_bonus event present at turn end")


func test_shen_wang_gold_cap_total_cap_999() -> void:
	# 2026-12-30 用户确认：每回合金币总上限封顶 999（基础 + bonus 之后封顶）。
	assert_eq(EconomyRulesScript.GOLD_CAP_TOTAL_MAX, 999, "total gold cap constant 999")
	var ramp := {
		"mode": "ramp_reset", "first_turn_grant": 3,
		"grant_increment": 1, "grant_cap": 10, "reset_on_turn_start": true,
	}
	assert_eq(EconomyRulesScript.grant_for_turn(ramp, 1, 2), 5, "ramp turn 1: 3 + 2 = 5")
	assert_eq(EconomyRulesScript.grant_for_turn(ramp, 8, 2), 12, "ramp turn 8: 10 + 2 = 12 < 999")
	assert_eq(EconomyRulesScript.grant_for_turn(ramp, 8, 989), 999, "ramp 10 + 989 -> 999")
	assert_eq(EconomyRulesScript.grant_for_turn(ramp, 8, 990), 999, "ramp 10 + 990 -> 999")
	assert_eq(EconomyRulesScript.grant_for_turn(ramp, 8, 999), 999, "ramp 10 + 999 -> 999")
	var fixed := {
		"mode": "fixed_reset", "grant_per_turn": 100, "reset_on_turn_start": true,
	}
	assert_eq(EconomyRulesScript.grant_for_turn(fixed, 1, 0), 100, "fixed 100 + 0 = 100")
	assert_eq(EconomyRulesScript.grant_for_turn(fixed, 1, 1), 101, "fixed 100 + 1 = 101")
	assert_eq(EconomyRulesScript.grant_for_turn(fixed, 1, 898), 998, "fixed 100 + 898 = 998")
	assert_eq(EconomyRulesScript.grant_for_turn(fixed, 1, 899), 999, "fixed 100 + 899 -> 999")
	assert_eq(EconomyRulesScript.grant_for_turn(fixed, 1, 900), 999, "fixed 100 + 900 -> 999")
	assert_eq(EconomyRulesScript.grant_for_turn(fixed, 1, 999), 999, "fixed 100 + 999 -> 999")
	# 未知 / 空 mode 带大 bonus 仍返回 0（不单独发放 bonus）。
	assert_eq(
		EconomyRulesScript.grant_for_turn({"mode": "unknown", "grant_per_turn": 100}, 1, 999),
		0, "unknown mode returns 0 even with large bonus"
	)
	assert_eq(EconomyRulesScript.grant_for_turn({}, 1, 999), 0, "empty mode returns 0")
	# apply_turn_start / gold_cap_for_player 同样封顶 999。
	var state = _state()
	var player = state.get_player("player")
	player.gold_cap_bonus = 999
	player.gold = 0
	assert_eq(
		EconomyRulesScript.apply_turn_start(player, ramp, 8), 999,
		"apply_turn_start caps at 999"
	)
	assert_eq(player.gold, 999, "gold reset to capped 999")
	player.own_turn_index = 8
	assert_eq(
		EconomyRulesScript.gold_cap_for_player(ramp, player), 999,
		"gold_cap_for_player caps at 999"
	)
	player.gold_cap_bonus = 989
	assert_eq(
		EconomyRulesScript.gold_cap_for_player(ramp, player), 999,
		"gold_cap_for_player 10 + 989 = 999"
	)
	player.gold_cap_bonus = 988
	assert_eq(
		EconomyRulesScript.gold_cap_for_player(ramp, player), 998,
		"gold_cap_for_player 10 + 988 = 998"
	)
