extends "res://tests/test_case.gd"

## 猴哥 2★ 强化「定身术」（2026-12-18 用户确认，docs/decisions/0036）：
## 3 金 + 行动、每己方回合 1 次、敌方棋盘含英雄、隐身需真视、护罩内不可选；
## 目标下个完整回合禁移动/普攻/技能/免费技能，回合结束恢复；英雄也不能放技能；
## 连续限制按 unit_id + 施法方相邻己方回合；三合/出售/死亡/沙盒清理、变身保留；
## 状态只在 timed_effects.kind="immobilize"，无新 BattleUnit 字段。

const MatchStateScript = preload("res://core/model/match_state.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const StarRulesScript = preload("res://core/rules/star_rules.gd")
const ImmobilizeRulesScript = preload("res://core/rules/immobilize_rules.gd")
const ActionRulesScript = preload("res://core/rules/action_rules.gd")
const AbilityRulesScript = preload("res://core/rules/ability_rules.gd")
const CloudRulesScript = preload("res://core/rules/cloud_rules.gd")
const HuoyanRulesScript = preload("res://core/rules/huoyan_rules.gd")
const StealthRulesScript = preload("res://core/rules/stealth_rules.gd")
const ProtectionShieldRulesScript = preload("res://core/rules/protection_shield_rules.gd")
const DurationRulesScript = preload("res://core/rules/duration_rules.gd")
const MergeRulesScript = preload("res://core/rules/merge_rules.gd")
const SellRulesScript = preload("res://core/rules/sell_rules.gd")
const SandboxRulesScript = preload("res://core/rules/sandbox_rules.gd")
const ShopPoolRulesScript = preload("res://core/rules/shop_pool_rules.gd")

const DINGSHEN_ID := "monkey_enhance_dingshen"
const CLOUD_ID := "monkey_somersault_cloud"
const QISHIER_ID := "monkey_enhance_qishier"
const HUOYAN_ID := "monkey_enhance_huoyan"
const HUADI_ID := "monkey_enhance_huadi"


func _hero_def() -> Dictionary:
	return {
		"is_hero": true,
		"rarity": 0,
		"attack_pattern": "any",
		"move_pattern": "any",
		"stats": {"hp": 30, "atk": 1, "mov": 1, "rng": 1},
	}


func _monkey_def() -> Dictionary:
	return {
		"id": "monkey_king",
		"is_hero": false,
		"rarity": 1,
		"cost": 3,
		"attack_pattern": "forward_arc",
		"move_pattern": "airwalk",
		"tags": ["monkey"],
		"abilities": ["basic_attack", CLOUD_ID],
		"traits": ["first_strike"],
		"stats": {"hp": 10, "atk": 4, "mov": 2, "rng": 1},
		"flags": {"shop_eligible": true, "sellable": true, "benchable": true},
	}


func _blade_def() -> Dictionary:
	return {
		"id": "ink_blade",
		"is_hero": false,
		"rarity": 1,
		"cost": 3,
		"attack_pattern": "any",
		"move_pattern": "orthogonal",
		"abilities": ["basic_attack"],
		"stats": {"hp": 10, "atk": 4, "mov": 2, "rng": 1},
		"flags": {"shop_eligible": true, "sellable": true, "benchable": true},
	}


func _pieces() -> Dictionary:
	return {"monkey_king": _monkey_def(), "ink_blade": _blade_def()}


func _ability() -> Dictionary:
	return {
		"id": DINGSHEN_ID,
		"type": "enhancement",
		"gold_cost": 3,
		"action_cost": "action",
		"target": {"selector": "enemy_board_any", "global": true, "include_hero": true},
		"effects": [{
			"type": "immobilize",
			"duration_turns": 1,
			"blocks": ["move", "attack", "action_skill", "free_skill"],
			"consecutive_turns": 1,
		}],
	}


func _cloud_ability() -> Dictionary:
	return {
		"id": CLOUD_ID,
		"type": "active",
		"gold_cost": 0,
		"action_cost": "none",
		"effects": [{"type": "cloud_move"}],
	}


func _huoyan_ability() -> Dictionary:
	return {
		"id": HUOYAN_ID,
		"type": "enhancement",
		"gold_cost": 1,
		"action_cost": "none",
		"effects": [{"type": "truesight"}, {"type": "mark", "duration_turns": 3}],
	}


func _hero_ability() -> Dictionary:
	return {
		"id": "hero_ink_general_skill",
		"gold_cost": 2,
		"action_cost": "action",
		"target": {"selector": "enemy_non_hero", "range": 3},
		"effects": [{"type": "damage", "flat": 2}],
	}


func _economy() -> Dictionary:
	return {"mode": "fixed_reset", "grant_per_turn": 100, "reset_on_turn_start": true}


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
	MatchFlowScript.start_match(state, _economy())
	state.get_player("player").ensure_bench()
	state.get_player("enemy").ensure_bench()
	return state


func _add_unit(state, side: String, unit_id: String, def: Dictionary, pos: Vector2i, star := 1):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, str(def.get("id", "")), def, side, pos, star)
	unit.entry_seq = state.next_entry_seq()
	if str(def.get("id", "")) != "":
		StarRulesScript.apply_to_unit(unit, def, state.star_scaling)
	state.get_player(side).add_unit(unit)
	assert_true(state.board.place(unit_id, pos), "place unit %s" % unit_id)
	return unit


func _monkey(state, pos: Vector2i, side := "player", unit_id := "p_monkey", enhancements: Array = [DINGSHEN_ID]):
	var monkey = _add_unit(state, side, unit_id, _monkey_def(), pos)
	monkey.set_enhancements(enhancements)
	return monkey


func _blade(state, pos: Vector2i, side := "player", unit_id := "p_blade"):
	return _add_unit(state, side, unit_id, _blade_def(), pos)


func _full_round(state) -> void:
	var first_side := str(state.active_side)
	var first: Dictionary = MatchFlowScript.end_turn(state, first_side, _economy())
	assert_true(bool(first.get("ok", false)), "end first side turn")
	var second_side := "enemy" if first_side == "player" else "player"
	var second: Dictionary = MatchFlowScript.end_turn(state, second_side, _economy())
	assert_true(bool(second.get("ok", false)), "end second side turn")


# ---------------------------------------------------------------------------
# 数据 / ConfigDB
# ---------------------------------------------------------------------------

func test_data_is_implemented_and_validated() -> void:
	var db = load("res://autoload/config_db.gd").new()
	assert_true(db.load_all(), "ConfigDB loads")
	assert_eq(db.errors.size(), 0, "no validation errors")
	var ability: Dictionary = db.get_ability(DINGSHEN_ID)
	assert_false(bool(ability.get("placeholder", false)), "dingshen is not placeholder")
	assert_eq(int(ability.get("gold_cost", -1)), 3, "3 gold")
	assert_eq(str(ability.get("action_cost", "")), "action", "consumes action")
	assert_true(ImmobilizeRulesScript.is_immobilize_ability(ability), "has immobilize effect")
	assert_true(ImmobilizeRulesScript.is_supported_action_cost(ability), "action supported")
	assert_eq(ImmobilizeRulesScript.target_selector(ability), "enemy_board_any", "selector")
	assert_true(ImmobilizeRulesScript.is_global_target(ability), "global")
	assert_true(ImmobilizeRulesScript.include_hero(ability), "heroes allowed")
	var effect: Dictionary = ImmobilizeRulesScript.immobilize_effect(ability)
	assert_eq(int(effect.get("duration_turns", 0)), 1, "one full turn")
	assert_eq(ImmobilizeRulesScript.turns_for(ability), 1, "turns_for")
	var cloud: Dictionary = db.get_ability(CLOUD_ID)
	var pools: Dictionary = cloud.get("enhancement_pools", {})
	assert_eq(pools.get("2", []), [
		"monkey_enhance_santou", DINGSHEN_ID, HUADI_ID
	], "2-star pool unchanged")

	# 非法数据被 ConfigDB 拒绝（numeric / blocks / action_cost / selector）。
	db.errors.clear()
	var bad: Dictionary = _ability()
	bad["effects"] = [{"type": "immobilize", "duration_turns": 0, "blocks": ["bogus"]}]
	db._validate_immobilize_effects(bad, "ability 'bad'")
	assert_gt(float(db.errors.size()), 0.0, "invalid immobilize data rejected")


# ---------------------------------------------------------------------------
# 施法成本 / 失败路径
# ---------------------------------------------------------------------------

func test_cast_costs_three_gold_and_action() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 6))
	var target = _blade(state, Vector2i(3, 1), "enemy", "e_blade")
	var gold_before := int(state.get_player("player").gold)
	var result: Dictionary = ImmobilizeRulesScript.apply(
		state, monkey.battle_unit_id, target.battle_unit_id, _ability()
	)
	assert_true(bool(result.get("ok", false)), "cast ok")
	assert_eq(int(state.get_player("player").gold), gold_before - 3, "gold deducted")
	assert_true(monkey.has_acted_this_turn, "caster acted")
	assert_true(monkey.action_skill_used_this_turn, "action skill used")
	assert_false(monkey.moved_this_turn, "not a move")
	assert_true(ImmobilizeRulesScript.is_immobilized(target), "target immobilized")
	assert_eq(ImmobilizeRulesScript.immobilized_turns(target), 1, "one turn left")
	assert_eq(int(state.immobilize_seq), 1, "seq incremented")
	assert_eq(state.immobilize_events.size(), 1, "event recorded")
	var event: Dictionary = state.immobilize_events[0]
	assert_eq(str(event.get("type", "")), "immobilize_cast", "cast event")
	assert_eq(str(event.get("caster_id", "")), monkey.battle_unit_id, "caster id")
	assert_eq(str(event.get("caster_side", "")), "player", "caster side")
	assert_eq(str(event.get("target_id", "")), target.battle_unit_id, "target id")
	assert_eq(str(event.get("target_side", "")), "enemy", "target side")
	assert_eq(str(event.get("owner_side", "")), "player", "owner side")
	assert_eq(event.get("target_cell", Vector2i.ZERO), Vector2i(3, 1), "target cell")
	assert_eq(int(event.get("remaining_turns", 0)), 1, "remaining")
	assert_eq(int(event.get("max_turns", 0)), 1, "max")
	assert_eq(str(event.get("enhancement_id", "")), DINGSHEN_ID, "enhancement id")
	assert_false(bool(event.get("is_hero", true)), "target not hero")
	assert_gt(float(event.get("effect_id", -1)), -1.0, "effect id")
	assert_eq(str(state.get_player("player").last_immobilized_unit_id),
		target.battle_unit_id, "consecutive record target")
	assert_eq(int(state.get_player("player").last_immobilized_turn_index), 1, "record turn")


func test_cast_failures_do_not_spend_gold_or_action() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 6))
	var target = _blade(state, Vector2i(3, 1), "enemy", "e_blade")
	var gold_before := int(state.get_player("player").gold)
	var ability := _ability()

	# 未拥有强化。
	monkey.set_enhancements([])
	assert_eq(ImmobilizeRulesScript.apply(
		state, monkey.battle_unit_id, target.battle_unit_id, ability
	).get("error_code", ""), ImmobilizeRulesScript.ERR_NO_EFFECT, "no enhancement")
	monkey.set_enhancements([DINGSHEN_ID])
	# 非法 / 空目标。
	assert_eq(ImmobilizeRulesScript.apply(
		state, monkey.battle_unit_id, "", ability
	).get("error_code", ""), ImmobilizeRulesScript.ERR_NO_TARGET, "empty target")
	assert_eq(ImmobilizeRulesScript.apply(
		state, monkey.battle_unit_id, state.get_hero("player").battle_unit_id, ability
	).get("error_code", ""), ImmobilizeRulesScript.ERR_INVALID_TARGET, "ally target")
	# 召唤失调。
	monkey.entered_board_this_turn = true
	assert_eq(ImmobilizeRulesScript.apply(
		state, monkey.battle_unit_id, target.battle_unit_id, ability
	).get("error_code", ""), ImmobilizeRulesScript.ERR_CANNOT_ACT, "summoning sick")
	monkey.entered_board_this_turn = false
	# 已行动。
	monkey.mark_acted()
	assert_eq(ImmobilizeRulesScript.apply(
		state, monkey.battle_unit_id, target.battle_unit_id, ability
	).get("error_code", ""), ImmobilizeRulesScript.ERR_CANNOT_ACT, "already acted")
	monkey.has_acted_this_turn = false
	# 金币不足。
	state.get_player("player").gold = 2
	assert_eq(ImmobilizeRulesScript.apply(
		state, monkey.battle_unit_id, target.battle_unit_id, ability
	).get("error_code", ""), ImmobilizeRulesScript.ERR_NOT_ENOUGH_GOLD, "no gold")
	state.get_player("player").gold = gold_before
	# 非当前回合方。
	assert_eq(ImmobilizeRulesScript.apply(
		state, state.get_hero("enemy").battle_unit_id, target.battle_unit_id, ability
	).get("error_code", ""), ImmobilizeRulesScript.ERR_NO_CASTER, "hero cannot cast")
	assert_eq(state.get_player("player").gold, gold_before, "gold unchanged on failures")
	assert_false(monkey.action_skill_used_this_turn, "no action spent")
	assert_false(ImmobilizeRulesScript.is_immobilized(target), "no effect applied")
	assert_eq(int(state.immobilize_seq), 0, "no events recorded")


func test_pending_gates_and_phase() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 6))
	var target = _blade(state, Vector2i(3, 1), "enemy", "e_blade")
	state.pending_merge = {"side": "player", "piece_id": "ink_blade", "star": 2}
	assert_eq(ImmobilizeRulesScript.check(state, monkey, _ability()),
		ImmobilizeRulesScript.ERR_PENDING_MERGE, "pending merge")
	state.pending_merge = {}
	state.pending_chest = {"side": "player", "index": 0}
	assert_eq(ImmobilizeRulesScript.check(state, monkey, _ability()),
		ImmobilizeRulesScript.ERR_PENDING_CHEST, "pending chest")
	state.pending_chest = {}
	state.phase = "TURN_END"
	assert_eq(ImmobilizeRulesScript.check(state, monkey, _ability()),
		ImmobilizeRulesScript.ERR_PHASE, "wrong phase")


# ---------------------------------------------------------------------------
# 目标 / 真视 / 护罩
# ---------------------------------------------------------------------------

func test_targets_include_hero_and_busy_targets() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 6))
	var busy = _blade(state, Vector2i(2, 1), "enemy", "e_busy")
	busy.mark_acted()
	busy.entered_board_this_turn = true
	busy.add_timed_effect("transform", "enemy", 3, {})
	busy.add_timed_effect("immobilize", "player", 1, {})
	var targets: Dictionary = ImmobilizeRulesScript.targets(state, monkey, _ability())
	assert_true(targets.has(busy.pos),
		"acted / sick / transformed / already immobilized target selectable")
	assert_true(targets.has(state.get_hero("enemy").pos), "hero selectable")
	assert_false(targets.has(monkey.pos), "self not selectable")
	assert_false(targets.has(state.get_hero("player").pos), "friendly not selectable")


func test_stealth_needs_truesight_and_shield_blocks() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 6))
	var target = _blade(state, Vector2i(3, 1), "enemy", "e_blade")
	target.begin_stealth(3)
	assert_false(ImmobilizeRulesScript.can_target(state, monkey, target, _ability()),
		"stealth blocks without truesight")
	monkey.add_trait("truesight")
	assert_true(ImmobilizeRulesScript.can_target(state, monkey, target, _ability()),
		"truesight ignores stealth")
	target.add_timed_effect("protection_shield", "enemy", 5, {"blocks_targeting": true})
	assert_false(ImmobilizeRulesScript.can_target(state, monkey, target, _ability()),
		"shield blocks even with truesight")


func test_data_fields_drive_target_and_cost() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 6))
	var ability := _ability()
	assert_true(ImmobilizeRulesScript.check(state, monkey, ability) == "", "base check ok")
	var no_hero := ability.duplicate(true)
	no_hero["target"] = {"selector": "enemy_board_any", "global": true, "include_hero": false}
	assert_false(ImmobilizeRulesScript.can_target(
		state, monkey, state.get_hero("enemy"), no_hero
	), "include_hero false excludes hero")
	var free := ability.duplicate(true)
	free["action_cost"] = "none"
	assert_false(ImmobilizeRulesScript.is_supported_action_cost(free), "free not supported")
	assert_eq(ImmobilizeRulesScript.check(state, monkey, free),
		ImmobilizeRulesScript.ERR_NO_EFFECT, "free cost rejected")
	var wrong_selector := ability.duplicate(true)
	wrong_selector["target"] = {"selector": "any_board_non_hero", "global": true}
	assert_eq(ImmobilizeRulesScript.check(state, monkey, wrong_selector),
		ImmobilizeRulesScript.ERR_NO_EFFECT, "unsupported selector rejected")
	assert_true(ImmobilizeRulesScript.blocks_for({}).has("free_skill"),
		"missing blocks defaults to all")


# ---------------------------------------------------------------------------
# 连续限制
# ---------------------------------------------------------------------------

func test_consecutive_target_only_on_adjacent_own_turns() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 6))
	var first = _blade(state, Vector2i(2, 1), "enemy", "e_first")
	var second = _blade(state, Vector2i(3, 1), "enemy", "e_second")
	assert_true(ImmobilizeRulesScript.apply(
		state, monkey.battle_unit_id, first.battle_unit_id, _ability()
	).get("ok", false), "first cast")
	_full_round(state)
	assert_eq(int(state.get_player("player").own_turn_index), 2, "second own turn")
	var gold_before := int(state.get_player("player").gold)
	var denied: Dictionary = ImmobilizeRulesScript.apply(
		state, monkey.battle_unit_id, first.battle_unit_id, _ability()
	)
	assert_eq(denied.get("error_code", ""),
		ImmobilizeRulesScript.ERR_CONSECUTIVE_TARGET, "same target rejected")
	assert_eq(int(state.get_player("player").gold), gold_before, "no gold spent")
	assert_true(ImmobilizeRulesScript.apply(
		state, monkey.battle_unit_id, second.battle_unit_id, _ability()
	).get("ok", false), "other target allowed")
	# 间隔一己方回合后，原目标重新可选。
	_full_round(state)
	assert_eq(int(state.get_player("player").own_turn_index), 3, "third own turn")
	assert_true(ImmobilizeRulesScript.apply(
		state, monkey.battle_unit_id, first.battle_unit_id, _ability()
	).get("ok", false), "gap turn allows same target")


func test_once_per_side_not_per_caster_and_current_form() -> void:
	var state = _state()
	var monkey_a = _monkey(state, Vector2i(2, 7), "player", "p_monkey_a")
	var monkey_b = _monkey(state, Vector2i(3, 7), "player", "p_monkey_b")
	var first = _blade(state, Vector2i(2, 1), "enemy", "e_first")
	var second = _blade(state, Vector2i(3, 1), "enemy", "e_second")
	assert_true(ImmobilizeRulesScript.apply(
		state, monkey_a.battle_unit_id, first.battle_unit_id, _ability()
	).get("ok", false), "first monkey casts")
	var denied: Dictionary = ImmobilizeRulesScript.apply(
		state, monkey_b.battle_unit_id, second.battle_unit_id, _ability()
	)
	assert_eq(denied.get("error_code", ""), ImmobilizeRulesScript.ERR_ALREADY_USED,
		"once per side, not per monkey")
	assert_false(ImmobilizeRulesScript.is_immobilized(second), "second target untouched")
	# 七十二变判定当前形态：失去定身术的形态不能再放（复制体带该强化则可放）。
	var snap: Dictionary = monkey_b.snapshot_form()
	snap["enhancements"] = []
	monkey_b.apply_form_snapshot(snap)
	assert_eq(ImmobilizeRulesScript.check(state, monkey_b, _ability()),
		ImmobilizeRulesScript.ERR_NO_EFFECT, "current form without enhancement cannot cast")


func test_consecutive_record_resets_and_transform_keeps_it() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 6))
	var target = _blade(state, Vector2i(3, 1), "enemy", "e_blade")
	assert_true(ImmobilizeRulesScript.apply(
		state, monkey.battle_unit_id, target.battle_unit_id, _ability()
	).get("ok", false), "cast")
	# 七十二变变身 / 变回不改 unit_id，连续记录保留、定身不被挂起。
	target.add_timed_effect("transform", "enemy", 3, {})
	assert_true(ImmobilizeRulesScript.is_immobilized(target), "immobilize not suspended")
	assert_eq(str(state.get_player("player").last_immobilized_unit_id),
		target.battle_unit_id, "record survives transform")
	# 出售目标清理记录（新单位 id 不受限）。
	state.active_side = "enemy"
	var sold: Dictionary = SellRulesScript.sell_unit(
		state, "enemy", target.battle_unit_id, _pieces(), 1
	)
	assert_true(bool(sold.get("ok", false)), "sell target on enemy turn")
	assert_eq(str(state.get_player("player").last_immobilized_unit_id), "", "record cleared on sell")


# ---------------------------------------------------------------------------
# 持续 / 行动封锁
# ---------------------------------------------------------------------------

func test_expires_on_target_turn_end() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 6))
	var target = _blade(state, Vector2i(3, 1), "enemy", "e_blade")
	assert_true(ImmobilizeRulesScript.apply(
		state, monkey.battle_unit_id, target.battle_unit_id, _ability()
	).get("ok", false), "cast")
	# 施法方回合结束不扣（owner_side == ending_side）。
	var ended: Dictionary = MatchFlowScript.end_turn(state, "player", _economy())
	assert_true(bool(ended.get("ok", false)), "end player turn")
	assert_true(ImmobilizeRulesScript.is_immobilized(target), "still immobilized on enemy turn")
	assert_eq(ImmobilizeRulesScript.immobilized_turns(target), 1, "still one turn")
	# 目标方回合结束扣 1 → 到期。
	var enemy_end: Dictionary = MatchFlowScript.end_turn(state, "enemy", _economy())
	assert_true(bool(enemy_end.get("ok", false)), "end enemy turn")
	assert_false(ImmobilizeRulesScript.is_immobilized(target), "expired")
	assert_eq(int(state.immobilize_seq), 2, "expiry recorded")
	var event: Dictionary = state.immobilize_events[0]
	assert_eq(str(event.get("type", "")), "immobilize_expired", "expired event")
	assert_eq(str(event.get("unit_id", "")), target.battle_unit_id, "unit id")
	assert_eq(str(event.get("side", "")), "enemy", "target side")
	assert_eq(str(event.get("owner_side", "")), "player", "owner side")
	assert_eq(str(event.get("reason", "")), "expired", "reason")
	assert_true(int(event.get("effect_id", -1)) >= 0, "effect id")


func test_all_actions_and_free_skills_blocked() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 7))
	# 敌方棋手位于其"敌方区域"（玩家 row 6/7），满足筋斗云激活区域。
	var target = _monkey(state, Vector2i(3, 6), "enemy", "e_monkey", [HUOYAN_ID])
	target.set_enhancements([HUOYAN_ID])
	target.add_trait("truesight")
	assert_true(ImmobilizeRulesScript.apply(
		state, monkey.battle_unit_id, target.battle_unit_id, _ability()
	).get("ok", false), "cast")
	# 交到目标方回合：行动窗口内所有类别与免费技能都被拦。
	MatchFlowScript.end_turn(state, "player", _economy())
	assert_eq(str(state.active_side), "enemy", "enemy turn")
	assert_false(ActionRulesScript.can_move(target), "no move")
	assert_false(ActionRulesScript.can_attack(target), "no basic attack")
	assert_false(ActionRulesScript.can_use_action_skill(target), "no action skill")
	assert_false(ActionRulesScript.can_attack_extra(target), "no extra attack")
	assert_false(ActionRulesScript.can_act(target), "no action at all")
	assert_false(AbilityRulesScript.can_use_free(state, target, _cloud_ability()), "no cloud")
	assert_eq(CloudRulesScript.check(state, target, _cloud_ability()),
		CloudRulesScript.ERR_CANNOT_ACT, "cloud check blocked")
	assert_false(HuoyanRulesScript.can_use(state, target, _huoyan_ability()), "no huoyan active")
	# 火眼金睛被动真视不受影响。
	assert_true(target.has_trait("truesight"), "passive truesight untouched")
	var hidden = _blade(state, Vector2i(2, 6), "player", "p_hidden")
	hidden.begin_stealth(3)
	assert_false(StealthRulesScript.blocks_targeting("enemy", hidden, target),
		"truesight still pierces stealth")


func test_hero_immobilized_cannot_cast_skill() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 6))
	var hero = state.get_hero("enemy")
	assert_true(ImmobilizeRulesScript.apply(
		state, monkey.battle_unit_id, hero.battle_unit_id, _ability()
	).get("ok", false), "hero immobilized")
	var victim = _blade(state, Vector2i(5, 2), "player", "p_victim")
	MatchFlowScript.end_turn(state, "player", _economy())
	assert_false(AbilityRulesScript.can_target(state, hero, victim, _hero_ability()),
		"immobilized hero cannot target")
	var result: Dictionary = AbilityRulesScript.apply_ability(
		state, hero.battle_unit_id, victim.battle_unit_id, _hero_ability()
	)
	assert_false(bool(result.get("ok", false)), "hero skill rejected")
	assert_eq(str(result.get("error_code", "")), AbilityRulesScript.ERR_CANNOT_ACT,
		"ERR_CANNOT_ACT")


# ---------------------------------------------------------------------------
# 清理路径 / 快照恢复 / 施法者隐身
# ---------------------------------------------------------------------------

func test_merge_sell_death_and_sandbox_clear() -> void:
	# 三合：旧目标清理，结果不继承。
	var state = _state()
	var enemy = state.get_player("enemy")
	var a = _blade(state, Vector2i(2, 1), "enemy", "e_a")
	var b = _blade(state, Vector2i(3, 1), "enemy", "e_b")
	var c = _blade(state, Vector2i(4, 1), "enemy", "e_c")
	var monkey = _monkey(state, Vector2i(3, 6))
	assert_true(ImmobilizeRulesScript.apply(
		state, monkey.battle_unit_id, a.battle_unit_id, _ability()
	).get("ok", false), "cast before merge")
	ShopPoolRulesScript.ensure_pool(state, {
		"slots": 5, "refresh_cost": 1, "draw_mode": "flat_copies",
		"copies_by_rarity": {"1": 20, "2": 18, "3": 16, "4": 14, "5": 12},
		"entries": [{"piece_id": "ink_blade"}, {"piece_id": "monkey_king"}],
	}, _pieces())
	var merged: Dictionary = MergeRulesScript.try_merge(
		state, "enemy", "ink_blade", 1, _pieces()
	)
	assert_true(bool(merged.get("ok", false)), "merge ok")
	assert_eq(int(enemy.get_unit(a.battle_unit_id) != null), 0, "old source removed")
	assert_eq(str(state.get_player("player").last_immobilized_unit_id), "", "record cleared")
	var merge_event_found := false
	for event in state.immobilize_events:
		if str((event as Dictionary).get("reason", "")) == "merged":
			merge_event_found = true
	assert_true(merge_event_found, "merged event recorded")

	# 死亡：resolve_deaths 清理定身。
	var state2 = _state()
	var monkey2 = _monkey(state2, Vector2i(3, 6))
	var victim = _blade(state2, Vector2i(3, 1), "enemy", "e_victim")
	assert_true(ImmobilizeRulesScript.apply(
		state2, monkey2.battle_unit_id, victim.battle_unit_id, _ability()
	).get("ok", false), "cast before death")
	victim.hp = 0
	victim.pending_death = true
	MatchFlowScript.resolve_deaths(state2)
	assert_false(ImmobilizeRulesScript.is_immobilized(victim), "death clears effect")
	assert_eq(str(state2.get_player("player").last_immobilized_unit_id), "", "record cleared")

	# 沙盒清空：removed。
	var state3 = _state()
	state3.match_mode = "sandbox"
	var monkey3 = _monkey(state3, Vector2i(3, 6))
	var target3 = _blade(state3, Vector2i(3, 1), "enemy", "e_target")
	assert_true(ImmobilizeRulesScript.apply(
		state3, monkey3.battle_unit_id, target3.battle_unit_id, _ability()
	).get("ok", false), "cast before sandbox clear")
	var cleared: Dictionary = SandboxRulesScript.clear_units(state3)
	assert_true(bool(cleared.get("ok", false)), "sandbox clear ok")
	assert_false(ImmobilizeRulesScript.is_immobilized(target3), "removed clears effect")


func test_caster_stealth_not_broken_by_cast() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 6))
	var target = _blade(state, Vector2i(3, 1), "enemy", "e_blade")
	monkey.begin_stealth(3)
	assert_true(ImmobilizeRulesScript.apply(
		state, monkey.battle_unit_id, target.battle_unit_id, _ability()
	).get("ok", false), "cast while stealthed")
	assert_true(monkey.is_stealthed(), "cast does not break stealth")


func test_restore_roundtrip() -> void:
	var state = _state()
	var target = _blade(state, Vector2i(3, 1), "enemy", "e_blade")
	var info := {
		"target_id": target.battle_unit_id,
		"unit_id": target.battle_unit_id,
		"side": "enemy",
		"owner_side": "player",
		"remaining_turns": 1,
		"max_turns": 1,
		"effect_id": 7,
		"caster_id": "p_monkey",
		"enhancement_id": DINGSHEN_ID,
		"is_hero": false,
	}
	assert_true(ImmobilizeRulesScript.restore(state, info), "restore ok")
	assert_true(ImmobilizeRulesScript.is_immobilized(target), "restored immobilized")
	assert_eq(ImmobilizeRulesScript.immobilized_turns(target), 1, "restored turns")
	assert_false(ImmobilizeRulesScript.restore(state, info), "duplicate restore rejected")
	assert_false(ImmobilizeRulesScript.restore(state, {}), "empty info rejected")


func test_target_removal_same_turn_does_not_allow_second_cast() -> void:
	# reviewer 阻断 1 回归：目标同回合消失只清 last_id，turn_index 保留，
	# 「每己方回合至多 1 次」仍拦第二次施放。
	var state = _state()
	var monkey_a = _monkey(state, Vector2i(2, 7), "player", "p_monkey_a")
	var monkey_b = _monkey(state, Vector2i(3, 7), "player", "p_monkey_b")
	var first = _blade(state, Vector2i(2, 1), "enemy", "e_first")
	var second = _blade(state, Vector2i(3, 1), "enemy", "e_second")
	var ability := _ability()
	assert_true(ImmobilizeRulesScript.apply(
		state, monkey_a.battle_unit_id, first.battle_unit_id, ability
	).get("ok", false), "first cast")
	var player = state.get_player("player")
	var gold_after_first := int(player.gold)
	var index_after_first := int(player.last_immobilized_turn_index)
	var seq_after_first := int(state.immobilize_seq)

	# 同回合击杀目标（走 resolve_deaths 的 target_died 清理路径）。
	first.hp = 0
	first.pending_death = true
	MatchFlowScript.resolve_deaths(state)
	assert_eq(str(player.last_immobilized_unit_id), "", "target id cleared on death")
	assert_eq(int(player.last_immobilized_turn_index), index_after_first,
		"turn index retained so same-turn cast stays blocked")

	# 另一猴哥对另一目标施放：仍应被拒，且不再扣金 / 不记事件。
	var denied: Dictionary = ImmobilizeRulesScript.apply(
		state, monkey_b.battle_unit_id, second.battle_unit_id, ability
	)
	assert_eq(denied.get("error_code", ""), ImmobilizeRulesScript.ERR_ALREADY_USED,
		"no second cast in the same own turn")
	assert_eq(int(player.gold), gold_after_first, "no extra gold spent")
	# 死亡清理会产生 1 条 immobilize_cleared（seq +1），但不应有第二次 cast。
	assert_eq(int(state.immobilize_seq), seq_after_first + 1, "only death-clear event")
	assert_eq(str((state.immobilize_events[0] as Dictionary).get("type", "")),
		"immobilize_cleared", "no second cast event")
	assert_false(ImmobilizeRulesScript.is_immobilized(second), "second target untouched")
	assert_false(monkey_b.has_acted_this_turn, "second caster did not act")


func test_blocks_payload_drives_each_action_category() -> void:
	# reviewer 建议 3：四类封锁均由 payload.blocks 判定；缺省仍全封锁。
	var state = _state()
	MatchFlowScript.end_turn(state, "player", _economy())
	assert_eq(str(state.active_side), "enemy", "enemy turn")

	var free_only = _blade(state, Vector2i(2, 1), "enemy", "e_free_only")
	free_only.add_timed_effect("immobilize", "player", 1, {"blocks": ["free_skill"]})
	assert_true(ImmobilizeRulesScript.is_immobilized(free_only), "status present")
	assert_true(ActionRulesScript.can_move(free_only), "move allowed when not blocked")
	assert_true(ActionRulesScript.can_attack(free_only), "attack allowed when not blocked")
	assert_true(ActionRulesScript.can_use_action_skill(free_only), "skill allowed when not blocked")
	assert_true(ActionRulesScript.can_act(free_only), "can act when only free skill blocked")
	assert_false(AbilityRulesScript.can_use_free(state, free_only, _cloud_ability()),
		"free skill still blocked by data")

	var move_only = _blade(state, Vector2i(3, 1), "enemy", "e_move_only")
	move_only.add_timed_effect("immobilize", "player", 1, {"blocks": ["move"]})
	assert_false(ActionRulesScript.can_move(move_only), "move blocked by data")
	assert_true(ActionRulesScript.can_attack(move_only), "attack allowed")
	assert_true(ActionRulesScript.can_use_action_skill(move_only), "skill allowed")
	# 风怒第二击：attack 未被 data 封锁时额外攻击仍可用（已行动 + 已打 1 次）。
	move_only.add_trait("windfury")
	move_only.mark_attack()
	assert_true(ActionRulesScript.can_attack_extra(move_only), "extra attack allowed")

	var no_blocks = _blade(state, Vector2i(4, 1), "enemy", "e_no_blocks")
	no_blocks.add_timed_effect("immobilize", "player", 1, {})
	assert_false(ActionRulesScript.can_move(no_blocks), "missing blocks defaults to all")
	assert_false(ActionRulesScript.can_attack(no_blocks), "attack default blocked")
	assert_false(ActionRulesScript.can_use_action_skill(no_blocks), "skill default blocked")


func test_consecutive_turns_field_drives_window() -> void:
	# reviewer 建议 4：consecutive_turns 驱动连续跨度；数据值 1 时行为不变。
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 6))
	var target = _blade(state, Vector2i(3, 1), "enemy", "e_target")
	var span_two := _ability()
	(span_two["effects"][0] as Dictionary)["consecutive_turns"] = 2
	var player = state.get_player("player")
	player.last_immobilized_unit_id = target.battle_unit_id
	player.last_immobilized_turn_index = 5

	player.own_turn_index = 6
	assert_eq(ImmobilizeRulesScript.check_target(
		state, monkey, span_two, target.battle_unit_id
	), ImmobilizeRulesScript.ERR_CONSECUTIVE_TARGET, "gap 1 blocked with span 2")
	player.own_turn_index = 7
	assert_eq(ImmobilizeRulesScript.check_target(
		state, monkey, span_two, target.battle_unit_id
	), ImmobilizeRulesScript.ERR_CONSECUTIVE_TARGET, "gap 2 blocked with span 2")
	player.own_turn_index = 8
	assert_eq(ImmobilizeRulesScript.check_target(
		state, monkey, span_two, target.battle_unit_id
	), "", "gap 3 allowed with span 2")

	player.own_turn_index = 7
	assert_eq(ImmobilizeRulesScript.check_target(
		state, monkey, _ability(), target.battle_unit_id
	), "", "default span 1 allows gap 2")


func test_failure_shape_and_constants() -> void:
	var failed: Dictionary = ImmobilizeRulesScript.fail(ImmobilizeRulesScript.ERR_NO_TARGET)
	assert_false(bool(failed.get("ok", true)), "fail ok false")
	assert_eq(str(failed.get("error_code", "")), ImmobilizeRulesScript.ERR_NO_TARGET, "code")
	assert_eq(failed.get("events", []), [], "no events")
	assert_eq(ImmobilizeRulesScript.EFFECT_KIND, "immobilize", "effect kind")
	assert_eq(ImmobilizeRulesScript.DEFAULT_TURNS, 1, "default turns")
	assert_eq(ImmobilizeRulesScript.MAX_TURNS, 12, "max turns")
	assert_eq(ImmobilizeRulesScript.ERR_CONSECUTIVE_TARGET, "ERR_CONSECUTIVE_TARGET", "code name")
