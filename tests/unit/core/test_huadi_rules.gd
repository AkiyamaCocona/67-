extends "res://tests/test_case.gd"

## 猴哥 2★ 强化「画地为牢」（2026-12-17 用户确认）：
## 2★ 池第 3 项 / 5 金 + 行动 / 全图友方含英雄（不可选自己、备战席、待放置、死亡、敌方、空格）/
## 每方每回合 1 次、每方场上同时最多 1 个 / 罩内不可被普攻或技能选中（敌我、真视不穿透）、
## 嘲讽失效、免疫一切伤害、圣盾/减伤不消耗、可正常行动与加成、离开/三合/死亡/出售/移除结束、
## 普通 5 回合 / 英雄 2 回合（拥有者相对）、施法者死亡/出售/三合/变身不影响护罩。

const MatchStateScript = preload("res://core/model/match_state.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const StarRulesScript = preload("res://core/rules/star_rules.gd")
const ProtectionShieldRulesScript = preload("res://core/rules/protection_shield_rules.gd")
const DurationRulesScript = preload("res://core/rules/duration_rules.gd")
const CloudRulesScript = preload("res://core/rules/cloud_rules.gd")
const AttackRulesScript = preload("res://core/rules/attack_rules.gd")
const AbilityRulesScript = preload("res://core/rules/ability_rules.gd")
const CombatResolutionScript = preload("res://core/rules/combat_resolution.gd")
const UnitDamageScript = preload("res://core/rules/unit_damage.gd")
const DamagePipelineScript = preload("res://core/rules/damage_pipeline.gd")
const MovementRulesScript = preload("res://core/rules/movement_rules.gd")
const KeywordRulesScript = preload("res://core/rules/keyword_rules.gd")
const MergeRulesScript = preload("res://core/rules/merge_rules.gd")
const SellRulesScript = preload("res://core/rules/sell_rules.gd")
const ShopPoolRulesScript = preload("res://core/rules/shop_pool_rules.gd")
const QishierRulesScript = preload("res://core/rules/qishier_rules.gd")
const HuoyanRulesScript = preload("res://core/rules/huoyan_rules.gd")
const TreasureRulesScript = preload("res://core/rules/treasure_rules.gd")
const EnhancementRulesScript = preload("res://core/rules/enhancement_rules.gd")
const SandboxRulesScript = preload("res://core/rules/sandbox_rules.gd")
const BattleRNGScript = preload("res://core/rng/battle_rng.gd")

const HUADI_ID := "monkey_enhance_huadi"
const CLOUD_ID := "monkey_somersault_cloud"
const QISHIER_ID := "monkey_enhance_qishier"
const HUOYAN_ID := "monkey_enhance_huoyan"
const TREASURE_ID := "dinghai_shenzhen"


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
		"stats": {"hp": 3, "atk": 3, "mov": 2, "rng": 1},
		"flags": {"shop_eligible": true, "sellable": true, "benchable": true},
	}


func _fighter_monkey_def() -> Dictionary:
	# 测试用猴哥数值（无 id：不参与商店/星级缩放）。
	return {
		"is_hero": false,
		"rarity": 1,
		"attack_pattern": "forward_arc",
		"move_pattern": "airwalk",
		"tags": ["monkey"],
		"abilities": ["basic_attack", CLOUD_ID],
		"stats": {"hp": 10, "atk": 4, "mov": 2, "rng": 1},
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
		"traits": [],
		"stats": {"hp": 10, "atk": 4, "mov": 2, "rng": 1},
		"flags": {"shop_eligible": true, "sellable": true, "benchable": true},
	}


func _plain_def() -> Dictionary:
	return {
		"is_hero": false,
		"rarity": 1,
		"attack_pattern": "any",
		"move_pattern": "orthogonal",
		"abilities": ["basic_attack"],
		"stats": {"hp": 20, "atk": 5, "mov": 2, "rng": 1},
	}


func _ability() -> Dictionary:
	return {
		"id": HUADI_ID,
		"type": "enhancement",
		"gold_cost": 5,
		"action_cost": "action",
		"target": {"selector": "friendly_board_any", "global": true, "exclude_self": true},
		"effects": [{
			"type": "protection_shield",
			"duration_turns": 5,
			"hero_duration_turns": 2,
			"max_per_side": 1,
			"casts_per_turn": 1,
		}],
	}


func _qishier_ability() -> Dictionary:
	return {
		"id": QISHIER_ID,
		"type": "enhancement",
		"gold_cost": 3,
		"action_cost": "action",
		"target": {"selector": "any_board_non_hero", "global": true},
		"effects": [{"type": "transform", "duration_turns": 3, "copy": "current_state"}],
	}


func _huoyan_ability() -> Dictionary:
	return {
		"id": HUOYAN_ID,
		"type": "enhancement",
		"gold_cost": 1,
		"action_cost": "none",
		"effects": [
			{"type": "truesight"},
			{"type": "mark", "bonus_damage": 2, "duration_turns": 3},
		],
	}


func _cloud_ability() -> Dictionary:
	return {
		"id": CLOUD_ID,
		"type": "active",
		"action_cost": "none",
		"gold_cost": 0,
		"effects": [{"type": "cloud_move", "grant_enhancement": true}],
		"enhancement_pools": {
			"1": ["e1", "e2", "e3"],
			"2": ["e4", "e5", "e6"],
			"3": ["e7", "e8", "e9"],
		},
	}


func _treasures() -> Dictionary:
	return {
		TREASURE_ID: {
			"id": TREASURE_ID,
			"type": "treasure",
			"unique": true,
			"effects": [{
				"type": "attack_modifier",
				"range_bonus": 1,
				"ignore_taunt": true,
				"damage_type": "true",
			}],
			"deathrattle": {"type": "ground_treasure", "max_retained_enhancements": 3},
		},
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
	state.get_player("enemy").gold = 100
	state.get_player("player").ensure_bench()
	state.get_player("enemy").ensure_bench()
	return state


func _add_unit(state, side: String, unit_id: String, def: Dictionary, pos: Vector2i, star := 1):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, str(def.get("id", "test")), def, side, pos, star)
	unit.entry_seq = state.next_entry_seq()
	if def.has("id") and str(def.get("id", "")) != "test":
		StarRulesScript.apply_to_unit(unit, def, state.star_scaling)
	state.get_player(side).add_unit(unit)
	assert_true(state.board.place(unit_id, pos), "place unit %s" % unit_id)
	return unit


func _monkey(state, pos: Vector2i, side := "player", unit_id := "p_monkey", star := 1, enhancements: Array = [HUADI_ID]):
	var monkey = _add_unit(state, side, unit_id, _monkey_def(), pos, star)
	monkey.set_enhancements(enhancements)
	return monkey


func _blade(state, pos: Vector2i, side := "player", unit_id := "p_blade", star := 1):
	return _add_unit(state, side, unit_id, _blade_def(), pos, star)


func _finish_round(state, first_side := "player") -> void:
	var first: Dictionary = MatchFlowScript.end_turn(state, first_side)
	assert_true(bool(first.get("ok", false)), "end first side turn")
	var second_side := "enemy" if first_side == "player" else "player"
	var second: Dictionary = MatchFlowScript.end_turn(state, second_side)
	assert_true(bool(second.get("ok", false)), "end second side turn")


func _pool_data() -> Dictionary:
	return {
		"slots": 5,
		"refresh_cost": 1,
		"draw_mode": "flat_copies",
		"copies_by_rarity": {"1": 20, "2": 18, "3": 16, "4": 14, "5": 12},
		"entries": [{"piece_id": "monkey_king"}, {"piece_id": "ink_blade"}],
	}


func _ensure_pool(state, pieces: Dictionary) -> void:
	ShopPoolRulesScript.ensure_pool(state, _pool_data(), pieces)


# ---------------------------------------------------------------------------
# 数据 / 2★ 池 / 筋斗云获得
# ---------------------------------------------------------------------------

func test_config_huadi_data_and_two_star_pool() -> void:
	var db = load("res://autoload/config_db.gd").new()
	assert_true(db.load_all(), "ConfigDB loads with huadi")
	var ability: Dictionary = db.get_ability(HUADI_ID)
	assert_false(ability.is_empty(), "huadi ability exists")
	assert_eq(str(ability.get("type", "")), "enhancement", "huadi is enhancement")
	assert_false(bool(ability.get("placeholder", false)), "huadi is not placeholder")
	assert_eq(int(ability.get("gold_cost", -1)), 5, "huadi costs 5 gold")
	assert_eq(str(ability.get("action_cost", "")), "action", "huadi costs the action")
	var effect: Dictionary = ProtectionShieldRulesScript.shield_effect(ability)
	assert_false(effect.is_empty(), "huadi has protection_shield effect")
	assert_eq(int(effect.get("duration_turns", 0)), 5, "normal target 5 turns")
	assert_eq(int(effect.get("hero_duration_turns", 0)), 2, "hero target 2 turns")
	assert_eq(int(effect.get("max_per_side", 0)), 1, "one shield per side")
	assert_eq(int(effect.get("casts_per_turn", 0)), 1, "once per side per turn")

	var cloud: Dictionary = db.get_ability(CLOUD_ID)
	var pools: Dictionary = cloud.get("enhancement_pools", {})
	var pool1: Array = pools.get("1", [])
	var pool2: Array = pools.get("2", [])
	var pool3: Array = pools.get("3", [])
	assert_eq(pool1.size(), 3, "1-star pool unchanged")
	assert_eq(pool2.size(), 3, "2-star pool has three enhancements")
	assert_eq(pool2, [
		"monkey_enhance_santou",
		"monkey_enhance_dingshen",
		HUADI_ID,
	], "2-star pool order: santou, dingshen, huadi")
	assert_eq(pool3.size(), 4, "3-star pool has four enhancements")
	assert_false(pool2.has("monkey_enhance_ruyi"), "ruyi stays out of 2-star pool")
	# 三头六臂已实装为被动强化（action_quota 效果），不再是占位。
	assert_false(bool(db.get_ability("monkey_enhance_santou").get("placeholder", false)),
		"santou is implemented (action_quota passive)")
	assert_false(bool(db.get_ability("monkey_enhance_dingshen").get("placeholder", false)),
		"dingshen is implemented (immobilize)")
	assert_true(bool(db.get_ability("monkey_enhance_ruyi").get("placeholder", false)),
		"ruyi remains placeholder")
	assert_false(bool(db.get_ability("monkey_enhance_ruyi").get("effects", []).size() > 0),
		"ruyi has no implemented effects")

	# 默认值兜底：仅声明 protection_shield 效果时普通 5 / 英雄 2 / 每方 1 / 每回合 1。
	var bare := {
		"id": HUADI_ID,
		"type": "enhancement",
		"effects": [{"type": "protection_shield"}],
	}
	assert_eq(ProtectionShieldRulesScript.turns_for(bare, null), 5, "default normal turns 5")
	var hero_unit = BattleUnitScript.new()
	hero_unit.setup_from_data("h", "hero", _hero_def(), "player", Vector2i(0, 0))
	assert_eq(ProtectionShieldRulesScript.turns_for(bare, hero_unit), 2,
		"default hero turns 2")
	assert_eq(ProtectionShieldRulesScript.max_per_side(bare), 1, "default max per side 1")
	assert_eq(ProtectionShieldRulesScript.casts_per_turn(bare), 1, "default casts per turn 1")
	db.free()


func test_cloud_two_star_can_grant_huadi_and_stops_when_full() -> void:
	var db = load("res://autoload/config_db.gd").new()
	assert_true(db.load_all(), "ConfigDB loads")
	var cloud: Dictionary = db.get_ability(CLOUD_ID)
	var pool2: Array = cloud.get("enhancement_pools", {}).get("2", [])

	# 未拥有随机：不同种子抽到的都在 2★ 三项池内。
	for seed_value in [1, 2, 3, 5, 8, 13]:
		var random_state = _state()
		var monkey = _monkey(random_state, Vector2i(3, 0), "player", "p_c2", 2, [])
		var result: Dictionary = CloudRulesScript.apply(
			random_state, monkey.battle_unit_id, Vector2i(3, 7), cloud,
			BattleRNGScript.new(seed_value), {}, db.abilities
		)
		assert_true(bool(result.get("ok", false)), "cloud ok seed %d" % seed_value)
		var granted := str(result.get("enhancement_id", ""))
		assert_true(pool2.has(granted), "2-star grant comes from pool2: %s" % granted)
		assert_true(monkey.has_enhancement(granted), "enhancement recorded")
		assert_eq(monkey.enhancements.size(), 1, "one enhancement gained")

	# 只剩画地为牢未拥有时，必定习得且不重复。
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 0), "player", "p_c2", 2, [
		"monkey_enhance_santou", "monkey_enhance_dingshen",
	])
	var first: Dictionary = CloudRulesScript.apply(
		state, monkey.battle_unit_id, Vector2i(3, 7), cloud,
		BattleRNGScript.new(4), {}, db.abilities
	)
	assert_true(bool(first.get("ok", false)), "2-star cloud ok")
	assert_eq(str(first.get("enhancement_id", "")), HUADI_ID,
		"only missing 2-star enhancement granted")
	assert_eq(monkey.enhancements.size(), 3, "three 2-star enhancements owned")
	assert_true(monkey.has_enhancement(HUADI_ID), "huadi learned")

	# 拿满后仍可移动但不再获得强化（同名不重复）。
	monkey.begin_turn()
	state.board.remove_at(monkey.pos)
	monkey.pos = Vector2i(3, 0)
	assert_true(state.board.place(monkey.battle_unit_id, monkey.pos), "reset position")
	var second: Dictionary = CloudRulesScript.apply(
		state, monkey.battle_unit_id, Vector2i(4, 7), cloud,
		BattleRNGScript.new(4), {}, db.abilities
	)
	assert_true(bool(second.get("ok", false)), "cloud still moves when pool full")
	assert_eq(monkey.pos, Vector2i(4, 7), "moved")
	assert_eq(str(second.get("enhancement_id", "")), "", "no enhancement granted when full")
	assert_eq(monkey.enhancements.size(), 3, "no duplicate added")
	assert_eq(CloudRulesScript.remaining_enhancements(monkey, cloud).size(), 0,
		"no remaining 2-star enhancements")
	db.free()


# ---------------------------------------------------------------------------
# 施放：费用、失败不扣、施法条件、目标选择、免费技能
# ---------------------------------------------------------------------------

func test_cast_costs_five_gold_and_action() -> void:
	var state = _state()
	var caster = _monkey(state, Vector2i(3, 6), "player", "p_caster")
	var ally = _blade(state, Vector2i(4, 5), "player", "p_ally")
	assert_eq(ProtectionShieldRulesScript.check(state, caster, _ability()), "", "castable")
	assert_eq(int(state.get_player("player").gold), 100, "test gold 100")
	var result: Dictionary = ProtectionShieldRulesScript.apply(
		state, caster.battle_unit_id, ally.battle_unit_id, _ability()
	)
	assert_true(bool(result.get("ok", false)), "cast ok")
	assert_eq(int(result.get("remaining_turns", 0)), 5, "result remaining 5")
	assert_eq(int(result.get("max_turns", 0)), 5, "result max 5")
	assert_false(bool(result.get("is_hero_shield", true)), "normal target not hero shield")
	assert_eq(int(state.get_player("player").gold), 95, "5 gold spent even in test mode")
	assert_true(caster.has_acted_this_turn, "action consumed")
	assert_eq(ProtectionShieldRulesScript.side_casts_this_turn(state, "player"), 1,
		"side cast count 1")
	assert_eq(int(state.get_player("player").protection_shield_casts_this_turn), 1,
		"player cast flag stored")
	assert_true(ProtectionShieldRulesScript.is_shielded(ally), "ally shielded")
	assert_true(ally.has_protection_shield(), "unit helper reflects shield")
	# 数据声明的 5 个布尔 flags 写入护罩 payload（由对应行为判断读取）。
	var shield_payload: Dictionary = ally.protection_shield_effect().get("payload", {})
	for flag_key in ProtectionShieldRulesScript.SHIELD_FLAGS:
		assert_true(shield_payload.has(flag_key), "payload carries flag %s" % flag_key)
		assert_true(bool(shield_payload.get(flag_key, false)),
			"data flag %s is true" % flag_key)
	var info: Dictionary = ProtectionShieldRulesScript.active_shield(state, "player")
	assert_eq(str(info.get("caster_id", "")), caster.battle_unit_id, "public caster id")
	assert_eq(str(info.get("side", "")), "player", "public side")
	assert_eq(str(info.get("owner_side", "")), "player", "public owner side")
	assert_eq(str(info.get("target_id", "")), ally.battle_unit_id, "public target id")
	assert_eq(info.get("cell", Vector2i(-1, -1)), Vector2i(4, 5), "public target cell")
	assert_eq(int(info.get("remaining_turns", 0)), 5, "public remaining")
	assert_eq(int(info.get("max_turns", 0)), 5, "public max")
	assert_false(bool(info.get("is_hero_shield", true)), "public hero flag")
	assert_eq(str(info.get("enhancement_id", "")), HUADI_ID, "public enhancement id")
	assert_eq(int(state.shield_seq), 1, "shield event seq")
	assert_eq(str((state.shield_events[0] as Dictionary).get("type", "")), "shield_cast",
		"cast event recorded")


func test_cast_failures_do_not_spend_gold_or_action() -> void:
	var state = _state()
	var caster = _monkey(state, Vector2i(3, 6), "player", "p_caster")
	var ally = _blade(state, Vector2i(4, 5), "player", "p_ally")
	var enemy = _blade(state, Vector2i(3, 4), "enemy", "e_blade")

	# 金币不足。
	state.get_player("player").gold = 4
	var poor: Dictionary = ProtectionShieldRulesScript.apply(
		state, caster.battle_unit_id, ally.battle_unit_id, _ability()
	)
	assert_false(bool(poor.get("ok", false)), "not enough gold rejected")
	assert_eq(str(poor.get("error_code", "")), ProtectionShieldRulesScript.ERR_NOT_ENOUGH_GOLD,
		"gold error")
	assert_eq(int(state.get_player("player").gold), 4, "gold unchanged")
	assert_false(caster.has_acted_this_turn, "action unchanged on gold fail")
	assert_eq(ProtectionShieldRulesScript.side_casts_this_turn(state, "player"), 0,
		"cast count unchanged")
	state.get_player("player").gold = 100

	# 取消选择（空目标）。
	var cancel: Dictionary = ProtectionShieldRulesScript.apply(
		state, caster.battle_unit_id, "", _ability()
	)
	assert_false(bool(cancel.get("ok", false)), "empty target rejected")
	assert_eq(str(cancel.get("error_code", "")), ProtectionShieldRulesScript.ERR_NO_TARGET,
		"no target error")
	# 自己。
	var self_cast: Dictionary = ProtectionShieldRulesScript.apply(
		state, caster.battle_unit_id, caster.battle_unit_id, _ability()
	)
	assert_false(bool(self_cast.get("ok", false)), "self rejected")
	assert_eq(str(self_cast.get("error_code", "")), ProtectionShieldRulesScript.ERR_INVALID_TARGET,
		"self invalid")
	# 敌方。
	var enemy_cast: Dictionary = ProtectionShieldRulesScript.apply(
		state, caster.battle_unit_id, enemy.battle_unit_id, _ability()
	)
	assert_false(bool(enemy_cast.get("ok", false)), "enemy rejected")
	assert_eq(str(enemy_cast.get("error_code", "")), ProtectionShieldRulesScript.ERR_INVALID_TARGET,
		"enemy invalid")
	# 空格 / 未上棋盘（备战席没有 BattleUnit；用未落盘的己方单位模拟）。
	var empty_cast: Dictionary = ProtectionShieldRulesScript.apply(
		state, caster.battle_unit_id, "no_such_unit", _ability()
	)
	assert_false(bool(empty_cast.get("ok", false)), "empty/no unit rejected")
	assert_eq(str(empty_cast.get("error_code", "")), ProtectionShieldRulesScript.ERR_NO_TARGET,
		"no target")
	var orphan = BattleUnitScript.new()
	orphan.setup_from_data("p_orphan", "ink_blade", _blade_def(), "player", Vector2i(5, 5), 1)
	state.get_player("player").add_unit(orphan)
	# 备战席条目：set_bench_piece 后按 piece_id 不可作为目标。
	state.get_player("player").set_bench_piece(4, "ink_blade", 1)
	var bench_cast: Dictionary = ProtectionShieldRulesScript.apply(
		state, caster.battle_unit_id, "ink_blade", _ability()
	)
	assert_false(bool(bench_cast.get("ok", false)), "bench piece id rejected")
	assert_eq(str(bench_cast.get("error_code", "")), ProtectionShieldRulesScript.ERR_NO_TARGET,
		"bench has no unit")
	var orphan_cast: Dictionary = ProtectionShieldRulesScript.apply(
		state, caster.battle_unit_id, "p_orphan", _ability()
	)
	assert_false(bool(orphan_cast.get("ok", false)), "unit not on board rejected")
	assert_eq(str(orphan_cast.get("error_code", "")),
		ProtectionShieldRulesScript.ERR_INVALID_TARGET, "not on board invalid")
	state.get_player("player").remove_unit("p_orphan")
	state.get_player("player").set_bench_piece(4, "")
	# 死亡离场。
	var dead = _blade(state, Vector2i(5, 5), "player", "p_dead")
	dead.hp = 0
	dead.pending_death = true
	var dead_cast: Dictionary = ProtectionShieldRulesScript.apply(
		state, caster.battle_unit_id, dead.battle_unit_id, _ability()
	)
	assert_false(bool(dead_cast.get("ok", false)), "dead target rejected")
	assert_eq(str(dead_cast.get("error_code", "")),
		ProtectionShieldRulesScript.ERR_INVALID_TARGET, "dead target invalid")
	# 待放置三合 / 待选宝箱锁住。
	state.pending_merge = {"side": "player", "piece_id": "ink_blade", "star": 2}
	assert_eq(ProtectionShieldRulesScript.check(state, caster, _ability()),
		ProtectionShieldRulesScript.ERR_PENDING_MERGE, "pending merge blocks cast")
	state.pending_merge = {}
	state.pending_chest = {"side": "player", "index": 0}
	assert_eq(ProtectionShieldRulesScript.check(state, caster, _ability()),
		ProtectionShieldRulesScript.ERR_PENDING_CHEST, "pending chest blocks cast")
	state.pending_chest = {}

	# 以上失败都不扣金、不耗行动、不记次数、不生成护罩。
	assert_eq(int(state.get_player("player").gold), 100, "gold untouched after failures")
	assert_false(caster.has_acted_this_turn, "action untouched after failures")
	assert_eq(ProtectionShieldRulesScript.side_casts_this_turn(state, "player"), 0,
		"side cast count untouched")
	assert_true(ProtectionShieldRulesScript.active_shield(state, "player").is_empty(),
		"no shield created by failures")
	assert_false(ProtectionShieldRulesScript.is_shielded(ally), "ally not shielded")


func test_caster_conditions_summoning_sickness_first_strike_stealth() -> void:
	var state = _state()
	var caster = _monkey(state, Vector2i(3, 6), "player", "p_caster")
	var ally = _blade(state, Vector2i(4, 5), "player", "p_ally")
	var ability := _ability()

	# 已行动。
	caster.mark_acted()
	assert_eq(ProtectionShieldRulesScript.check(state, caster, ability),
		ProtectionShieldRulesScript.ERR_CANNOT_ACT, "already acted cannot cast")
	caster.has_acted_this_turn = false

	# 召唤失调：无先攻词条 → 不能放；带先攻词条 → 可放。
	caster.set_keyword("first_strike", 0)
	KeywordRulesScript.mark_summoned(caster)
	assert_true(caster.entered_board_this_turn, "no first strike => sick")
	assert_eq(ProtectionShieldRulesScript.check(state, caster, ability),
		ProtectionShieldRulesScript.ERR_CANNOT_ACT, "summoning sick cannot cast")
	caster.entered_board_this_turn = false
	caster.set_keyword("first_strike", 1)
	KeywordRulesScript.mark_summoned(caster)
	assert_false(caster.entered_board_this_turn, "first strike ignores sickness")
	assert_eq(ProtectionShieldRulesScript.check(state, caster, ability), "",
		"first strike can cast while summoned this turn")
	caster.summoned_this_turn = false

	# 没有强化。
	caster.set_enhancements([])
	assert_eq(ProtectionShieldRulesScript.check(state, caster, ability),
		ProtectionShieldRulesScript.ERR_NO_EFFECT, "needs enhancement")
	caster.set_enhancements([HUADI_ID])

	# 非当前行动方。
	MatchFlowScript.end_turn(state, "player")
	assert_eq(str(state.active_side), "enemy", "enemy turn")
	var player_monkey = _monkey(state, Vector2i(2, 6), "player", "p_late")
	assert_eq(ProtectionShieldRulesScript.check(state, player_monkey, ability),
		ProtectionShieldRulesScript.ERR_NOT_YOUR_TURN, "not your turn")

	# 隐身可放且不破隐（回到 player 回合）。
	var back: Dictionary = MatchFlowScript.end_turn(state, "enemy")
	assert_true(bool(back.get("ok", false)), "end enemy turn")
	assert_eq(str(state.active_side), "player", "back to player")
	player_monkey.begin_stealth(3)
	var cast: Dictionary = ProtectionShieldRulesScript.apply(
		state, player_monkey.battle_unit_id, ally.battle_unit_id, ability
	)
	assert_true(bool(cast.get("ok", false)), "stealthed caster can cast")
	assert_true(player_monkey.is_stealthed(), "casting does not break stealth")
	assert_eq(player_monkey.stealth_remaining_turns(), 3, "stealth duration untouched")


func test_target_selection_global_friendly_types() -> void:
	var state = _state()
	var caster = _monkey(state, Vector2i(3, 6), "player", "p_caster")
	var ally = _blade(state, Vector2i(4, 5), "player", "p_ally")
	var hero = state.get_hero("player")
	var enemy = _blade(state, Vector2i(3, 4), "enemy", "e_blade")
	var ability := _ability()

	assert_false(ProtectionShieldRulesScript.can_target(state, caster, caster, ability),
		"self not targetable")
	assert_false(ProtectionShieldRulesScript.can_target(state, caster, enemy, ability),
		"enemy not targetable")
	assert_true(ProtectionShieldRulesScript.can_target(state, caster, ally, ability),
		"friendly board unit is targetable")
	assert_true(ProtectionShieldRulesScript.can_target(state, caster, hero, ability),
		"friendly hero is targetable (global, no range)")
	var targets: Dictionary = ProtectionShieldRulesScript.targets(state, caster, ability)
	assert_eq(str(targets.get(ally.pos, "")), ally.battle_unit_id, "targets includes ally")
	assert_eq(str(targets.get(hero.pos, "")), hero.battle_unit_id, "targets includes hero")
	assert_false(targets.values().has(caster.battle_unit_id), "targets excludes self")
	assert_false(targets.values().has(enemy.battle_unit_id), "targets excludes enemy")

	# 已行动 / 召唤失调 / 隐身 / 七十二变变身中的友方仍可选。
	ally.mark_acted()
	assert_true(ProtectionShieldRulesScript.can_target(state, caster, ally, ability),
		"acted ally targetable")
	var sick = _blade(state, Vector2i(5, 6), "player", "p_sick")
	sick.entered_board_this_turn = true
	assert_true(ProtectionShieldRulesScript.can_target(state, caster, sick, ability),
		"summoning-sick ally targetable")
	var hidden = _blade(state, Vector2i(6, 6), "player", "p_hidden")
	hidden.begin_stealth(3)
	assert_true(ProtectionShieldRulesScript.can_target(state, caster, hidden, ability),
		"stealthed ally targetable")
	var transformed = _blade(state, Vector2i(2, 5), "player", "p_transformed")
	transformed.add_timed_effect(
		"transform", "player", 3, {"base_snapshot": transformed.snapshot_form()}
	)
	assert_true(transformed.is_transformed(), "setup transformed")
	assert_true(ProtectionShieldRulesScript.can_target(state, caster, transformed, ability),
		"transformed ally targetable")
	var targets2: Dictionary = ProtectionShieldRulesScript.targets(state, caster, ability)
	for unit in [ally, sick, hidden, transformed, hero]:
		assert_true(targets2.values().has(unit.battle_unit_id),
			"updated target query includes %s" % unit.battle_unit_id)
	assert_eq(ProtectionShieldRulesScript.check_target(
		state, caster, ability, transformed.battle_unit_id
	), "", "check_target allows transformed ally")


func test_free_skills_still_work_after_huadi_cast() -> void:
	var state = _state()
	var caster = _monkey(state, Vector2i(3, 0), "player", "p_caster")
	var ally = _blade(state, Vector2i(4, 5), "player", "p_ally")
	var enemy = _blade(state, Vector2i(2, 5), "enemy", "e_blade")
	assert_true(bool(ProtectionShieldRulesScript.apply(
		state, caster.battle_unit_id, ally.battle_unit_id, _ability()
	).get("ok", false)), "huadi cast spends action")
	assert_true(caster.has_acted_this_turn, "action consumed")
	# 筋斗云（0 金不占行动）仍可用且可移动。
	assert_true(AbilityRulesScript.can_use_free(state, caster, _cloud_ability()),
		"cloud still available after action spent")
	var cloud_result: Dictionary = CloudRulesScript.apply(
		state, caster.battle_unit_id, Vector2i(3, 7), _cloud_ability(),
		BattleRNGScript.new(2)
	)
	assert_true(bool(cloud_result.get("ok", false)), "cloud works after huadi")
	assert_eq(caster.pos, Vector2i(3, 7), "cloud moved")
	# 火眼金睛（1 金不占行动）仍可用。
	assert_true(AbilityRulesScript.can_use_free(state, caster, _huoyan_ability()),
		"huoyan still available after action spent")


# ---------------------------------------------------------------------------
# 每方每回合 1 次 / 每方同时 1 罩 / 敌方罩不阻止己方
# ---------------------------------------------------------------------------

func test_side_once_per_turn_and_single_active_shield() -> void:
	var state = _state()
	var caster1 = _monkey(state, Vector2i(2, 6), "player", "p_m1")
	var caster2 = _monkey(state, Vector2i(4, 6), "player", "p_m2")
	var ally1 = _blade(state, Vector2i(5, 5), "player", "p_ally1")
	var ally2 = _blade(state, Vector2i(6, 5), "player", "p_ally2")
	assert_true(bool(ProtectionShieldRulesScript.apply(
		state, caster1.battle_unit_id, ally1.battle_unit_id, _ability()
	).get("ok", false)), "first monkey casts")
	# 同方另一只带该强化的猴哥不能再放（即使未行动、金币足够）。
	assert_eq(ProtectionShieldRulesScript.check(state, caster2, _ability()),
		ProtectionShieldRulesScript.ERR_SHIELD_EXISTS, "ally side already has shield")
	var second: Dictionary = ProtectionShieldRulesScript.apply(
		state, caster2.battle_unit_id, ally2.battle_unit_id, _ability()
	)
	assert_false(bool(second.get("ok", false)), "second monkey rejected")
	assert_eq(int(state.get_player("player").gold), 95, "no extra gold spent")
	assert_false(caster2.has_acted_this_turn, "second monkey action untouched")
	assert_false(ProtectionShieldRulesScript.is_shielded(ally2), "second target unshielded")

	# 罩提前结束后同回合仍不能再放（已行动猴哥/另一只猴哥都受每回合 1 次限制）。
	MovementRulesScript.move_unit(state.board, ally1, Vector2i(5, 6), {}, state)
	assert_false(ProtectionShieldRulesScript.is_shielded(ally1), "shield ended on move")
	assert_true(ProtectionShieldRulesScript.active_shield(state, "player").is_empty(),
		"no active player shield")
	assert_eq(ProtectionShieldRulesScript.check(state, caster2, _ability()),
		ProtectionShieldRulesScript.ERR_ALREADY_USED,
		"side once-per-turn persists after early end")
	var third: Dictionary = ProtectionShieldRulesScript.apply(
		state, caster2.battle_unit_id, ally2.battle_unit_id, _ability()
	)
	assert_false(bool(third.get("ok", false)), "cannot recast same turn")
	assert_eq(int(state.get_player("player").gold), 95, "no gold spent on same-turn retry")
	assert_false(caster2.has_acted_this_turn, "no action spent on same-turn retry")

	# 下个己方回合开始重置次数，可再次施放。
	_finish_round(state, "player")
	assert_eq(str(state.active_side), "player", "next own turn")
	assert_eq(ProtectionShieldRulesScript.side_casts_this_turn(state, "player"), 0,
		"cast count reset at own turn start")
	var next: Dictionary = ProtectionShieldRulesScript.apply(
		state, caster2.battle_unit_id, ally2.battle_unit_id, _ability()
	)
	assert_true(bool(next.get("ok", false)), "can cast on next own turn")
	assert_eq(int(state.get_player("player").gold), 90, "another 5 gold spent")
	assert_true(ProtectionShieldRulesScript.is_shielded(ally2), "new shield applied")


func test_enemy_shield_does_not_block_side_cast() -> void:
	var state = _state()
	var enemy_caster = _monkey(state, Vector2i(3, 1), "enemy", "e_caster")
	var enemy_ally = _blade(state, Vector2i(4, 1), "enemy", "e_ally")
	var player_caster = _monkey(state, Vector2i(3, 6), "player", "p_caster")
	var player_ally = _blade(state, Vector2i(4, 5), "player", "p_ally")
	# 让敌方施放护罩（敌方回合）。
	MatchFlowScript.end_turn(state, "player")
	assert_eq(str(state.active_side), "enemy", "enemy turn")
	var enemy_cast: Dictionary = ProtectionShieldRulesScript.apply(
		state, enemy_caster.battle_unit_id, enemy_ally.battle_unit_id, _ability()
	)
	assert_true(bool(enemy_cast.get("ok", false)), "enemy casts shield")
	assert_eq(int(state.get_player("enemy").gold), 95, "enemy spent 5 gold")
	assert_true(ProtectionShieldRulesScript.is_shielded(enemy_ally), "enemy ally shielded")
	# 回到玩家回合：敌方罩不阻止己方施放。
	MatchFlowScript.end_turn(state, "enemy")
	assert_eq(str(state.active_side), "player", "player turn")
	assert_eq(ProtectionShieldRulesScript.check(state, player_caster, _ability()), "",
		"enemy shield does not block player")
	var player_cast: Dictionary = ProtectionShieldRulesScript.apply(
		state, player_caster.battle_unit_id, player_ally.battle_unit_id, _ability()
	)
	assert_true(bool(player_cast.get("ok", false)), "player casts despite enemy shield")
	assert_true(ProtectionShieldRulesScript.is_shielded(enemy_ally), "enemy shield still active")
	assert_true(ProtectionShieldRulesScript.is_shielded(player_ally), "player shield active")
	assert_eq(ProtectionShieldRulesScript.active_shields_of_side(state, "player").size(), 1,
		"one player shield")
	assert_eq(ProtectionShieldRulesScript.active_shields_of_side(state, "enemy").size(), 1,
		"one enemy shield")
	assert_eq(ProtectionShieldRulesScript.all_active_shields(state).size(), 2,
		"two active shields total")
	# 敌方已有罩时，敌方自己另一只猴哥也不能再放（每方 1 个）。
	var enemy_caster2 = _monkey(state, Vector2i(5, 1), "enemy", "e_caster2")
	var enemy_ally2 = _blade(state, Vector2i(6, 1), "enemy", "e_ally2")
	MatchFlowScript.end_turn(state, "player")
	assert_eq(str(state.active_side), "enemy", "enemy turn after player ends")
	assert_eq(ProtectionShieldRulesScript.check(state, enemy_caster2, _ability()),
		ProtectionShieldRulesScript.ERR_SHIELD_EXISTS,
		"enemy side still limited to one active shield")
	var enemy_retry: Dictionary = ProtectionShieldRulesScript.apply(
		state, enemy_caster2.battle_unit_id, enemy_ally2.battle_unit_id, _ability()
	)
	assert_false(bool(enemy_retry.get("ok", false)), "enemy second shield rejected")
	assert_false(ProtectionShieldRulesScript.is_shielded(enemy_ally2),
		"enemy second target unshielded")


# ---------------------------------------------------------------------------
# 保护：不可被选中 / 真视不穿透 / 嘲讽失效
# ---------------------------------------------------------------------------

func test_shielded_unit_cannot_be_targeted_by_attack_or_skills() -> void:
	var state = _state()
	var caster = _monkey(state, Vector2i(3, 6), "player", "p_caster")
	var shielded = _blade(state, Vector2i(4, 5), "player", "p_shielded")
	shielded.set_keyword("taunt", 1)
	var other_ally = _blade(state, Vector2i(5, 4), "player", "p_other")
	var enemy_attacker = _blade(state, Vector2i(4, 4), "enemy", "e_attacker")
	var enemy_hero = state.get_hero("enemy")
	var enemy_monkey = _monkey(state, Vector2i(5, 3), "enemy", "e_monkey", 1, [
		HUOYAN_ID, QISHIER_ID,
	])
	enemy_monkey.add_trait(EnhancementRulesScript.TRUESIGHT)
	assert_true(bool(ProtectionShieldRulesScript.apply(
		state, caster.battle_unit_id, shielded.battle_unit_id, _ability()
	).get("ok", false)), "shield applied")
	assert_true(ProtectionShieldRulesScript.is_shielded(shielded), "shielded")

	# 罩内嘲讽失效。
	assert_false(KeywordRulesScript.taunt_active(shielded), "taunt inactive inside shield")

	# 敌方回合：验证敌方普攻/技能/强化不能选罩内单位。
	MatchFlowScript.end_turn(state, "player")
	assert_eq(str(state.active_side), "enemy", "enemy turn")
	# 普攻：目标查询不包含罩内单位，另一个非嘲讽友方仍可选且不被嘲讽拦住。
	assert_false(AttackRulesScript.can_attack(state, enemy_attacker, shielded),
		"attack cannot target shielded unit")
	var legal: Dictionary = AttackRulesScript.attack_targets(state, enemy_attacker)
	assert_false(legal.values().has(shielded.battle_unit_id), "attack_targets excludes shield")
	assert_true(legal.values().has(other_ally.battle_unit_id),
		"other non-taunt target still selectable (taunt disabled)")
	assert_true(AttackRulesScript.taunt_targets(state, enemy_attacker).is_empty(),
		"shielded taunt not listed in taunt_targets")
	assert_false(AttackRulesScript.blocked_by_taunt(state, enemy_attacker, other_ally),
		"shielded taunt does not block other targets")
	var attack_result: Dictionary = AttackRulesScript.apply_attack(
		state, enemy_attacker.battle_unit_id, shielded.battle_unit_id
	)
	assert_false(bool(attack_result.get("ok", false)), "attack execution rejected")
	assert_eq(str(attack_result.get("error_code", "")), AttackRulesScript.ERR_INVALID_TARGET,
		"invalid target error")
	assert_eq(shielded.hp, 10, "no damage from rejected attack")
	assert_true(ProtectionShieldRulesScript.is_shielded(shielded), "shield remains")

	# 真视 / 无视嘲讽不能穿罩。
	enemy_attacker.add_trait(EnhancementRulesScript.TRUESIGHT)
	assert_false(AttackRulesScript.can_attack(state, enemy_attacker, shielded),
		"truesight cannot bypass shield")
	var ignore_taunt_treasures := _treasures()
	assert_false(
		AttackRulesScript.attack_targets(state, enemy_attacker, ignore_taunt_treasures)
			.values().has(shielded.battle_unit_id),
		"ignore taunt cannot bypass shield"
	)

	# 敌方英雄技能不能被指向罩内单位（含真视）。
	var hero_ability := {
		"id": "enemy_hero_skill",
		"type": "active",
		"gold_cost": 0,
		"action_cost": "action",
		"target": {"selector": "enemy_non_hero", "range": 10, "pattern": "chebyshev"},
		"effects": [{"type": "damage", "flat": 3}],
	}
	assert_false(AbilityRulesScript.can_target(state, enemy_hero, shielded, hero_ability),
		"enemy skill cannot target shield")
	assert_false(AbilityRulesScript.targets(state, enemy_hero, hero_ability)
		.values().has(shielded.battle_unit_id), "skill target query excludes shield")
	enemy_hero.add_trait(EnhancementRulesScript.TRUESIGHT)
	assert_false(AbilityRulesScript.can_target(state, enemy_hero, shielded, hero_ability),
		"truesight skill cannot bypass shield")
	var ability_result: Dictionary = AbilityRulesScript.apply_ability(
		state, enemy_hero.battle_unit_id, shielded.battle_unit_id, hero_ability
	)
	assert_false(bool(ability_result.get("ok", false)), "skill execution rejected")
	assert_eq(shielded.hp, 10, "no skill damage")
	assert_true(ProtectionShieldRulesScript.is_shielded(shielded), "shield remains")

	# 火眼金睛（含真视）不能标记罩内单位，不扣金。
	var enemy_gold_before: int = int(state.get_player("enemy").gold)
	assert_false(HuoyanRulesScript.can_target(state, enemy_monkey, shielded, _huoyan_ability()),
		"huoyan cannot target shield")
	assert_false(HuoyanRulesScript.targets(state, enemy_monkey, _huoyan_ability())
		.values().has(shielded.battle_unit_id), "huoyan targets exclude shield")
	var huoyan_result: Dictionary = HuoyanRulesScript.apply(
		state, enemy_monkey.battle_unit_id, shielded.battle_unit_id, _huoyan_ability()
	)
	assert_false(bool(huoyan_result.get("ok", false)), "huoyan execution rejected")
	assert_eq(int(state.get_player("enemy").gold), enemy_gold_before, "no gold spent")
	# 七十二变也不能选罩内单位。
	assert_false(QishierRulesScript.can_target(state, enemy_monkey, shielded, _qishier_ability()),
		"qishier cannot target shield")
	assert_false(QishierRulesScript.targets(state, enemy_monkey, _qishier_ability())
		.values().has(shielded.battle_unit_id), "qishier targets exclude shield")
	var qishier_result: Dictionary = QishierRulesScript.apply(
		state, enemy_monkey.battle_unit_id, shielded.battle_unit_id, _qishier_ability()
	)
	assert_false(bool(qishier_result.get("ok", false)), "qishier execution rejected")
	assert_true(ProtectionShieldRulesScript.is_shielded(shielded), "shield not broken/dispelled")


func test_protection_blocks_friendly_skill_targeting() -> void:
	var state = _state()
	var caster = _monkey(state, Vector2i(3, 6), "player", "p_caster")
	var shielded = _blade(state, Vector2i(4, 5), "player", "p_shielded")
	var qishier_monkey = _monkey(state, Vector2i(2, 6), "player", "p_qishier", 1, [QISHIER_ID])
	assert_true(bool(ProtectionShieldRulesScript.apply(
		state, caster.battle_unit_id, shielded.battle_unit_id, _ability()
	).get("ok", false)), "shield applied")
	assert_true(ProtectionShieldRulesScript.blocks_targeting(shielded),
		"blocks_targeting true")
	# 七十二变可选友方，但罩内友方同样不能被选中（即使技能本身合法）。
	assert_false(
		QishierRulesScript.can_target(state, qishier_monkey, shielded, _qishier_ability()),
		"friendly skill cannot target shielded ally"
	)
	assert_false(QishierRulesScript.targets(state, qishier_monkey, _qishier_ability())
		.values().has(shielded.battle_unit_id), "friendly qishier targets exclude shield")
	# 画地为牢自身也不能选已被罩住的友方（所有技能都不能选）。
	assert_false(ProtectionShieldRulesScript.can_target(state, caster, shielded, _ability()),
		"huadi cannot target shielded unit")


# ---------------------------------------------------------------------------
# 免疫一切伤害 / 圣盾与减伤不消耗 / 非伤害状态照常计时
# ---------------------------------------------------------------------------

func test_shield_immune_to_all_damage_and_keeps_existing_states() -> void:
	var state = _state()
	var caster = _monkey(state, Vector2i(2, 6), "player", "p_caster")
	var target = _blade(state, Vector2i(4, 5), "player", "p_target")
	var enemy = _blade(state, Vector2i(3, 4), "enemy", "e_enemy")
	var source = _add_unit(state, "enemy", "e_source", _plain_def(), Vector2i(5, 4))
	target.set_keyword("divine_shield", 1)
	target.set_keyword("damage_cut", 2)
	target.begin_stealth(3)
	target.begin_mark(enemy.battle_unit_id, 3)
	target.damage_taken_multiplier = 1.5  # 易伤加成保持原样
	assert_true(bool(ProtectionShieldRulesScript.apply(
		state, caster.battle_unit_id, target.battle_unit_id, _ability()
	).get("ok", false)), "shield applied")
	assert_eq(target.hp, 10, "hp intact before damage")

	# 1) 直接伤害实例（所有来源最终入口）：免疫、不消耗圣盾、不消耗减伤。
	var hit: Dictionary = UnitDamageScript.apply(target, 99)
	assert_true(bool(hit.get("blocked", false)), "blocked")
	assert_true(bool(hit.get("immune", false)), "immune flag")
	assert_false(bool(hit.get("shield_broken", true)), "divine shield not broken")
	assert_eq(int(hit.get("hp_lost", -1)), 0, "no hp lost")
	assert_eq(target.hp, 10, "hp unchanged")
	assert_true(KeywordRulesScript.has_divine_shield(target), "divine shield still there")
	assert_eq(target.keyword_value("damage_cut"), 2, "damage_cut still there")

	# 2) 直接 take_damage 兜底。
	assert_eq(target.take_damage(99), 0, "take_damage returns 0")
	assert_eq(target.hp, 10, "hp unchanged after take_damage")

	# 3) DamagePipeline.apply_damage（普通/真实、易伤/减伤）。
	DamagePipelineScript.apply_damage(source, target, 1.0, 0, "physical")
	DamagePipelineScript.apply_damage(source, target, 1.0, 0, "true")
	assert_eq(target.hp, 10, "damage pipeline blocked")

	# 4) CombatResolution 普攻批次（普通 / 真伤 / 百分比均不扣血不消耗减伤）。
	var resolution: Dictionary = CombatResolutionScript.resolve_basic_attack(
		state, source, target, 50, false
	)
	assert_eq(int(resolution.get("damage", -1)), 0, "resolution hp_lost 0")
	assert_eq(int(resolution.get("reported_damage", -1)), 0, "reported 0")
	assert_eq(int(resolution.get("damage_cut", -1)), 0, "damage_cut not applied/consumed")
	assert_true(bool(resolution.get("immune", false)), "resolution immune")
	assert_eq(target.hp, 10, "hp unchanged after resolution")
	var true_resolution: Dictionary = CombatResolutionScript.resolve_basic_attack(
		state, source, target, 50, true
	)
	assert_eq(int(true_resolution.get("damage", -1)), 0, "true damage blocked too")
	assert_eq(target.hp, 10, "hp unchanged after true damage")
	var percent_amount: int = int(ceil(float(target.max_hp) * 0.5))
	var percent_hit: Dictionary = UnitDamageScript.apply(target, percent_amount)
	assert_eq(int(percent_hit.get("hp_lost", -1)), 0, "percent damage blocked")
	assert_eq(target.hp, 10, "hp unchanged after percent")
	assert_true(KeywordRulesScript.has_divine_shield(target), "divine shield never consumed")
	assert_eq(target.keyword_value("damage_cut"), 2, "damage_cut never consumed")

	# 非伤害状态不被清除/暂停，且照常计时（罩 5 回合 > 隐身/标记 3 回合）。
	assert_true(target.is_stealthed(), "stealth kept")
	assert_eq(target.mark_target_id(), enemy.battle_unit_id, "mark kept")
	assert_eq(target.damage_taken_multiplier, 1.5, "vulnerability kept")
	_finish_round(state, "player")
	assert_eq(target.protection_shield_effect().get("remaining_turns", 0), 4,
		"shield ticked to 4")
	assert_eq(target.stealth_remaining_turns(), 2, "stealth ticked to 2")
	assert_eq(target.mark_remaining_turns(), 2, "mark ticked to 2")
	_finish_round(state, "player")
	assert_eq(target.protection_shield_effect().get("remaining_turns", 0), 3,
		"shield ticked to 3")
	assert_eq(target.stealth_remaining_turns(), 1, "stealth ticked to 1")
	assert_eq(target.mark_remaining_turns(), 1, "mark ticked to 1")
	_finish_round(state, "player")
	assert_eq(target.protection_shield_effect().get("remaining_turns", 0), 2,
		"shield ticked to 2")
	assert_false(target.is_stealthed(), "stealth expired normally while shield active")
	assert_false(target.has_mark(), "mark expired normally while shield active")
	assert_eq(target.damage_taken_multiplier, 1.5, "vulnerability still untouched")
	assert_true(ProtectionShieldRulesScript.is_shielded(target), "shield still active")
	assert_eq(target.hp, 10, "hp still intact")


func test_shielded_attacker_keeps_attack_bonuses_and_thorns_immune() -> void:
	# 罩内棋子可正常普攻；风怒、火眼金睛 +2、吸血照常；反伤对罩内为 0。
	var state = _state()
	var caster = _monkey(state, Vector2i(5, 6), "player", "p_caster")
	var fighter = _add_unit(state, "player", "p_fighter", _fighter_monkey_def(), Vector2i(3, 5))
	var enemy = _add_unit(state, "enemy", "e_target", _plain_def(), Vector2i(3, 4))
	enemy.max_hp = 20
	enemy.hp = 20
	fighter.set_keyword("windfury", 1)
	fighter.set_keyword("lifesteal", 1)
	fighter.hp = 5
	fighter.begin_mark(enemy.battle_unit_id, 3)
	assert_true(bool(ProtectionShieldRulesScript.apply(
		state, caster.battle_unit_id, fighter.battle_unit_id, _ability()
	).get("ok", false)), "shield on fighter")
	assert_true(ProtectionShieldRulesScript.is_shielded(fighter), "fighter shielded")

	# 第一击：ATK 4 + 火眼金睛 2 = 6，吸血 6 回满（5→10）；罩仍在。
	var first: Dictionary = AttackRulesScript.apply_attack(
		state, fighter.battle_unit_id, enemy.battle_unit_id
	)
	assert_true(bool(first.get("ok", false)), "first attack allowed inside shield")
	assert_eq(int(first.get("damage", 0)), 6, "huoyan +2 still applies")
	assert_eq(enemy.hp, 14, "enemy took 6")
	assert_eq(fighter.hp, 10, "lifesteal heals shielded attacker")
	assert_eq(fighter.mark_target_id(), "", "mark consumed by attack")
	assert_true(ProtectionShieldRulesScript.is_shielded(fighter), "shield stays after attacking")
	# 第二击（风怒）：ATK 4，无标记加成；罩仍在。
	var second: Dictionary = AttackRulesScript.apply_attack(
		state, fighter.battle_unit_id, enemy.battle_unit_id
	)
	assert_true(bool(second.get("ok", false)), "windfury second attack allowed")
	assert_eq(int(second.get("damage", 0)), 4, "second hit base damage")
	assert_eq(enemy.hp, 10, "enemy took 4 more")
	assert_true(ProtectionShieldRulesScript.is_shielded(fighter), "shield stays after 2 attacks")

	# 反伤对罩内攻击者为 0：换成带反伤的敌人，罩内攻击者不受反伤。
	var state2 = _state()
	var caster2 = _monkey(state2, Vector2i(5, 6), "player", "p_caster2")
	var fighter2 = _add_unit(state2, "player", "p_fighter2", _fighter_monkey_def(), Vector2i(3, 5))
	var thorn_enemy = _add_unit(state2, "enemy", "e_thorns", _plain_def(), Vector2i(3, 4))
	thorn_enemy.max_hp = 50
	thorn_enemy.hp = 50
	thorn_enemy.set_keyword("thorns", 5)
	fighter2.hp = 10
	assert_true(bool(ProtectionShieldRulesScript.apply(
		state2, caster2.battle_unit_id, fighter2.battle_unit_id, _ability()
	).get("ok", false)), "shield on fighter2")
	var thorn_attack: Dictionary = AttackRulesScript.apply_attack(
		state2, fighter2.battle_unit_id, thorn_enemy.battle_unit_id
	)
	assert_true(bool(thorn_attack.get("ok", false)), "attack thorns enemy ok")
	assert_eq(thorn_enemy.hp, 46, "thorn enemy took 4")
	assert_eq(int(thorn_attack.get("reflected", -1)), 0, "thorns reflected 0 into shield")
	assert_eq(fighter2.hp, 10, "shielded attacker took no thorns damage")
	assert_true(ProtectionShieldRulesScript.is_shielded(fighter2), "shield remains")

	# 定海神针真实伤害照常生效（跳过减伤；罩内攻击者不受影响）。
	var state3 = _state()
	var caster3 = _monkey(state3, Vector2i(5, 6), "player", "p_caster3")
	var monkey3 = _add_unit(state3, "player", "p_fighter3", _fighter_monkey_def(), Vector2i(3, 5))
	monkey3.equip_treasure(TREASURE_ID)
	var cut_enemy = _add_unit(state3, "enemy", "e_cut", _plain_def(), Vector2i(3, 4))
	cut_enemy.max_hp = 20
	cut_enemy.hp = 20
	cut_enemy.set_keyword("damage_cut", 2)
	assert_true(bool(ProtectionShieldRulesScript.apply(
		state3, caster3.battle_unit_id, monkey3.battle_unit_id, _ability()
	).get("ok", false)), "shield on treasure holder")
	var true_hit: Dictionary = AttackRulesScript.apply_attack(
		state3, monkey3.battle_unit_id, cut_enemy.battle_unit_id, _treasures()
	)
	assert_true(bool(true_hit.get("ok", false)), "true damage attack ok")
	assert_true(bool(true_hit.get("true_damage", false)), "treasure true damage active")
	assert_eq(int(true_hit.get("damage", 0)), 4, "true damage ignores damage_cut")
	assert_eq(cut_enemy.hp, 16, "cut enemy took full 4")
	assert_true(ProtectionShieldRulesScript.is_shielded(monkey3), "holder shield remains")

	# 罩内英雄仍可放技能（不限目标自身是否被罩）。
	var state4 = _state()
	var caster4 = _monkey(state4, Vector2i(5, 6), "player", "p_caster4")
	var hero = state4.get_hero("player")
	var enemy4 = _blade(state4, Vector2i(4, 4), "enemy", "e_skill_target")
	var skill := {
		"id": "hero_skill_test",
		"type": "active",
		"gold_cost": 0,
		"action_cost": "action",
		"target": {"selector": "enemy_non_hero", "range": 10, "pattern": "chebyshev"},
		"effects": [{"type": "damage", "flat": 3}],
	}
	assert_true(bool(ProtectionShieldRulesScript.apply(
		state4, caster4.battle_unit_id, hero.battle_unit_id, _ability()
	).get("ok", false)), "shield on hero")
	var skill_result: Dictionary = AbilityRulesScript.apply_ability(
		state4, hero.battle_unit_id, enemy4.battle_unit_id, skill
	)
	assert_true(bool(skill_result.get("ok", false)), "shielded hero can use skill")
	assert_eq(enemy4.hp, 7, "skill dealt 3")
	assert_true(ProtectionShieldRulesScript.is_shielded(hero), "hero shield remains after cast")


# ---------------------------------------------------------------------------
# 持续计时 / 离开格子 / 三合 / 出售 / 死亡 / 移除 / 施法者死亡等
# ---------------------------------------------------------------------------

func test_duration_normal_five_turns_and_hero_two_turns() -> void:
	# 普通棋子：施放当回合算第 1 回合，5 己方 + 5 敌方，第 5 次对方回合结束到期。
	var state = _state()
	var caster = _monkey(state, Vector2i(3, 6), "player", "p_caster")
	var target = _blade(state, Vector2i(4, 5), "player", "p_target")
	assert_true(bool(ProtectionShieldRulesScript.apply(
		state, caster.battle_unit_id, target.battle_unit_id, _ability()
	).get("ok", false)), "normal shield cast")
	for round_index in [1, 2, 3, 4]:
		var end_player: Dictionary = MatchFlowScript.end_turn(state, "player")
		assert_true(bool(end_player.get("ok", false)), "end player turn %d" % round_index)
		assert_eq(int(target.protection_shield_effect().get("remaining_turns", 0)), 6 - round_index,
			"own turn end does not tick (round %d)" % round_index)
		var end_enemy: Dictionary = MatchFlowScript.end_turn(state, "enemy")
		assert_true(bool(end_enemy.get("ok", false)), "end enemy turn %d" % round_index)
		assert_eq(int(target.protection_shield_effect().get("remaining_turns", 0)), 5 - round_index,
			"enemy turn end ticks (round %d)" % round_index)
	assert_true(ProtectionShieldRulesScript.is_shielded(target), "still active at 1 remaining")
	# 第 5 次对方回合结束到期。
	assert_true(bool(MatchFlowScript.end_turn(state, "player").get("ok", false)), "end player 5")
	var final_turn: Dictionary = MatchFlowScript.end_turn(state, "enemy")
	assert_true(bool(final_turn.get("ok", false)), "end enemy 5")
	assert_false(ProtectionShieldRulesScript.is_shielded(target), "normal shield expired at 5")
	assert_true(ProtectionShieldRulesScript.active_shield(state, "player").is_empty(),
		"no active shield after expiry")
	assert_true(state.get_player("player").protection_shield_casts_this_turn == 0,
		"next own turn reset casts")
	var ended_event := {}
	for event in final_turn.get("events", []):
		if str(event.get("type", "")) == "shield_ended":
			ended_event = event
	assert_false(ended_event.is_empty(), "expiry event in turn end events")
	assert_eq(str(ended_event.get("reason", "")), "expired", "expiry reason")
	assert_false(bool(ended_event.get("is_hero_shield", true)), "normal expiry not hero")

	# 英雄：至多 2 回合（2 己方 + 2 敌方，第 2 次对方回合结束到期）。
	var hero_state = _state()
	var hero_caster = _monkey(hero_state, Vector2i(3, 6), "player", "p_caster")
	var hero = hero_state.get_hero("player")
	var hero_cast: Dictionary = ProtectionShieldRulesScript.apply(
		hero_state, hero_caster.battle_unit_id, hero.battle_unit_id, _ability()
	)
	assert_true(bool(hero_cast.get("ok", false)), "hero shield cast")
	assert_eq(int(hero_cast.get("remaining_turns", 0)), 2, "hero shield 2 turns")
	assert_eq(int(hero_cast.get("max_turns", 0)), 2, "hero shield max 2")
	assert_true(bool(hero_cast.get("is_hero_shield", false)), "hero shield flag")
	var hero_info: Dictionary = ProtectionShieldRulesScript.active_shield(hero_state, "player")
	assert_true(bool(hero_info.get("is_hero_shield", false)), "public hero shield flag")
	assert_eq(int(hero_info.get("max_turns", 0)), 2, "public hero max turns")
	assert_eq(str(hero_info.get("target_id", "")), hero.battle_unit_id, "hero target id")
	assert_true(ProtectionShieldRulesScript.is_shielded(hero), "hero shielded")
	MatchFlowScript.end_turn(hero_state, "player")
	assert_eq(int(hero.protection_shield_effect().get("remaining_turns", 0)), 2,
		"own end does not tick hero shield")
	MatchFlowScript.end_turn(hero_state, "enemy")
	assert_eq(int(hero.protection_shield_effect().get("remaining_turns", 0)), 1,
		"hero shield remaining 1 after first enemy end")
	MatchFlowScript.end_turn(hero_state, "player")
	var hero_final: Dictionary = MatchFlowScript.end_turn(hero_state, "enemy")
	assert_false(ProtectionShieldRulesScript.is_shielded(hero),
		"hero shield expired after 2 enemy ends")
	assert_true(ProtectionShieldRulesScript.active_shield(hero_state, "player").is_empty(),
		"no active hero shield")
	var hero_ended := {}
	for event in hero_final.get("events", []):
		if str(event.get("type", "")) == "shield_ended":
			hero_ended = event
	assert_true(bool(hero_ended.get("is_hero_shield", false)), "hero expiry event flag")


func test_shield_ends_on_move_airwalk_and_cloud() -> void:
	# 普通移动 + 其他单位不能进入罩格。
	var state = _state()
	var caster = _monkey(state, Vector2i(3, 6), "player", "p_caster")
	var target = _blade(state, Vector2i(4, 5), "player", "p_target")
	var watcher = _blade(state, Vector2i(5, 5), "player", "p_watcher")
	assert_true(bool(ProtectionShieldRulesScript.apply(
		state, caster.battle_unit_id, target.battle_unit_id, _ability()
	).get("ok", false)), "shield applied")
	assert_false(MovementRulesScript.reachable_cells(state.board, watcher).has(Vector2i(4, 5)),
		"other unit cannot enter shielded cell")
	assert_true(bool(MovementRulesScript.move_unit(
		state.board, target, Vector2i(4, 6), {}, state
	)), "shielded unit may move")
	assert_eq(target.pos, Vector2i(4, 6), "target moved")
	assert_false(ProtectionShieldRulesScript.is_shielded(target),
		"shield ended after move completes")
	assert_true(ProtectionShieldRulesScript.active_shield(state, "player").is_empty(),
		"no active shield after move")
	assert_eq(str((state.shield_events[0] as Dictionary).get("type", "")), "shield_ended",
		"ended event recorded")
	assert_eq(str((state.shield_events[0] as Dictionary).get("reason", "")), "moved",
		"reason moved")

	# 不传 state 的旧签名移动也照常结束护罩（脚本层已接的移动入口）。
	var state_noflag = _state()
	var caster_n = _monkey(state_noflag, Vector2i(3, 6), "player", "p_caster")
	var target_n = _blade(state_noflag, Vector2i(4, 5), "player", "p_target")
	assert_true(bool(ProtectionShieldRulesScript.apply(
		state_noflag, caster_n.battle_unit_id, target_n.battle_unit_id, _ability()
	).get("ok", false)), "shield applied noflag")
	assert_true(MovementRulesScript.move_unit(
		state_noflag.board, target_n, Vector2i(4, 6)
	), "move without state arg")
	assert_false(ProtectionShieldRulesScript.is_shielded(target_n),
		"shield ended even without state arg")

	# 凌空移动（猴哥 airwalk）也算离开。
	var air_state = _state()
	var air_caster = _monkey(air_state, Vector2i(5, 6), "player", "p_caster")
	var air_target = _monkey(air_state, Vector2i(3, 5), "player", "p_air")
	assert_true(bool(ProtectionShieldRulesScript.apply(
		air_state, air_caster.battle_unit_id, air_target.battle_unit_id, _ability()
	).get("ok", false)), "shield on airwalker")
	assert_true(MovementRulesScript.move_unit(
		air_state.board, air_target, Vector2i(3, 3), {}, air_state
	), "airwalk move ok")
	assert_eq(air_target.pos, Vector2i(3, 3), "airwalk moved")
	assert_false(ProtectionShieldRulesScript.is_shielded(air_target),
		"shield ended after airwalk")

	# 筋斗云也算离开，移动完成后结束。
	var cloud_state = _state()
	var cloud_caster = _monkey(cloud_state, Vector2i(5, 6), "player", "p_caster")
	var cloud_monkey = _monkey(cloud_state, Vector2i(3, 0), "player", "p_air", 1, [HUADI_ID])
	assert_true(bool(ProtectionShieldRulesScript.apply(
		cloud_state, cloud_caster.battle_unit_id, cloud_monkey.battle_unit_id, _ability()
	).get("ok", false)), "shield on cloud monkey")
	assert_true(ProtectionShieldRulesScript.is_shielded(cloud_monkey), "shielded before cloud")
	var cloud_result: Dictionary = CloudRulesScript.apply(
		cloud_state, cloud_monkey.battle_unit_id, Vector2i(3, 7), _cloud_ability(),
		BattleRNGScript.new(3)
	)
	assert_true(bool(cloud_result.get("ok", false)), "cloud move succeeds inside shield")
	assert_eq(cloud_monkey.pos, Vector2i(3, 7), "cloud moved")
	assert_true(cloud_monkey.cloud_used_this_turn, "cloud used")
	assert_false(ProtectionShieldRulesScript.is_shielded(cloud_monkey),
		"shield ended after cloud move completes")
	assert_true(ProtectionShieldRulesScript.active_shield(cloud_state, "player").is_empty(),
		"no active shield after cloud")


func test_transform_keeps_shield_and_merge_ends_shield() -> void:
	# 七十二变不换格：变身期间罩仍持续、不视为离开；3 回合后变回罩仍在。
	var state = _state()
	var caster = _monkey(state, Vector2i(3, 6), "player", "p_caster")
	var target = _monkey(state, Vector2i(3, 5), "player", "p_target", 1, [
		HUADI_ID, QISHIER_ID,
	])
	var enemy_blade = _blade(state, Vector2i(3, 4), "enemy", "e_blade")
	assert_true(bool(ProtectionShieldRulesScript.apply(
		state, caster.battle_unit_id, target.battle_unit_id, _ability()
	).get("ok", false)), "shield on monkey")
	var transform_result: Dictionary = QishierRulesScript.apply(
		state, target.battle_unit_id, enemy_blade.battle_unit_id, _qishier_ability()
	)
	assert_true(bool(transform_result.get("ok", false)), "shielded target transforms")
	assert_true(target.is_transformed(), "transformed")
	assert_eq(target.pos, Vector2i(3, 5), "transform does not move")
	assert_true(ProtectionShieldRulesScript.is_shielded(target),
		"shield persists through transform")
	assert_false(target.has_enhancement(HUADI_ID),
		"original enhancement suspended while transformed")
	assert_eq(ProtectionShieldRulesScript.check(state, target, _ability()),
		ProtectionShieldRulesScript.ERR_NO_EFFECT,
		"transformed unit without copied huadi cannot cast")
	assert_true(ProtectionShieldRulesScript.active_shield(state, "player").get("target_id", "")
		== target.battle_unit_id, "active shield still on target")
	_finish_round(state, "player")
	assert_true(target.is_transformed(), "transform still active after round 1")
	assert_true(ProtectionShieldRulesScript.is_shielded(target), "shield still active round 1")
	assert_eq(int(target.protection_shield_effect().get("remaining_turns", 0)), 4,
		"shield ticked to 4 while transformed")
	_finish_round(state, "player")
	_finish_round(state, "player")
	assert_false(target.is_transformed(), "transform ended after 3 turns")
	assert_eq(target.pos, Vector2i(3, 5), "restored at same cell")
	assert_false(ProtectionShieldRulesScript.active_shield(state, "player").is_empty(),
		"shield still active after transform ends")
	assert_true(ProtectionShieldRulesScript.is_shielded(target), "shield persisted through revert")
	assert_true(target.has_enhancement(HUADI_ID), "original enhancement restored after revert")
	assert_eq(int(target.protection_shield_effect().get("remaining_turns", 0)), 2,
		"shield remaining 2 after 3 rounds")

	# 罩内棋子三合：立即结束，即使合成结果立刻放回原位置也不恢复。
	var merge_state = _state()
	var m1 = _monkey(merge_state, Vector2i(1, 6), "player", "p_m1")
	var m2 = _monkey(merge_state, Vector2i(3, 6), "player", "p_m2")
	var m3 = _monkey(merge_state, Vector2i(5, 6), "player", "p_m3")
	var pieces := {"monkey_king": _monkey_def(), "ink_blade": _blade_def()}
	var player = merge_state.get_player("player")
	player.ensure_bench()
	for i in 8:
		player.set_bench_piece(i, "filler_%d" % i, 1)
	assert_true(bool(ProtectionShieldRulesScript.apply(
		merge_state, m1.battle_unit_id, m2.battle_unit_id, _ability()
	).get("ok", false)), "shield on merge target m2")
	assert_true(ProtectionShieldRulesScript.is_shielded(m2), "m2 shielded")
	var merge_result: Dictionary = MergeRulesScript.try_merge(
		merge_state, "player", "monkey_king", 1, pieces
	)
	assert_true(bool(merge_result.get("ok", false)), "merge ok")
	assert_true(bool(merge_result.get("pending", false)), "bench full -> pending placement")
	assert_true(ProtectionShieldRulesScript.active_shield(merge_state, "player").is_empty(),
		"merge ends shield immediately even before placement")
	assert_eq(str((merge_state.shield_events[0] as Dictionary).get("reason", "")), "merged",
		"shield ended reason merged")
	# 立刻放回原位置 (3,6)：新棋子不带罩，罩不恢复。
	var placed: Dictionary = MergeRulesScript.place_pending(
		merge_state, "player", Vector2i(3, 6), pieces, {HUADI_ID: _ability()}
	)
	assert_true(bool(placed.get("ok", false)), "merged piece placed at original cell")
	var merged = merge_state.find_unit(str(placed.get("unit_id", "")))
	assert_true(merged != null, "merged unit exists")
	assert_eq(merged.pos, Vector2i(3, 6), "merged back at original cell")
	assert_eq(int(merged.star), 2, "merged to 2-star")
	assert_false(ProtectionShieldRulesScript.is_shielded(merged),
		"shield not restored even when merged unit placed at original cell")
	assert_true(ProtectionShieldRulesScript.active_shield(merge_state, "player").is_empty(),
		"no active shield after placement")


func test_shield_ends_on_sell_death_removal_but_caster_loss_keeps_it() -> void:
	# 目标被出售：罩结束。
	var sell_state = _state()
	var pieces := {"monkey_king": _monkey_def(), "ink_blade": _blade_def()}
	_ensure_pool(sell_state, pieces)
	var sell_player = sell_state.get_player("player")
	sell_player.shop_owned["ink_blade"] = 1
	sell_state.shop_pool.remaining["ink_blade"] = \
		int(sell_state.shop_pool.initial.get("ink_blade", 20)) - 1
	var sell_caster = _monkey(sell_state, Vector2i(3, 6), "player", "p_caster")
	var sell_target = _blade(sell_state, Vector2i(4, 5), "player", "p_ally")
	assert_true(bool(ProtectionShieldRulesScript.apply(
		sell_state, sell_caster.battle_unit_id, sell_target.battle_unit_id, _ability()
	).get("ok", false)), "shield on sale target")
	var gold_before = int(sell_player.gold)
	var sell_result: Dictionary = SellRulesScript.sell_unit(
		sell_state, "player", sell_target.battle_unit_id, pieces, 1
	)
	assert_true(bool(sell_result.get("ok", false)), "selling shielded unit ok")
	assert_true(ProtectionShieldRulesScript.active_shield(sell_state, "player").is_empty(),
		"selling target ends shield")
	assert_eq(str((sell_state.shield_events[0] as Dictionary).get("reason", "")), "sold",
		"shield ended reason sold")
	assert_eq(int(sell_player.gold), gold_before + 1, "sell gave 1 gold")
	assert_eq(int(sell_result.get("returned", 0)), 1, "returned copy to pool")

	# 卖带画地为牢的猴哥（按原身份返池、强化随单位消失）。
	var pw_state = _state()
	_ensure_pool(pw_state, pieces)
	var pw_player = pw_state.get_player("player")
	pw_player.shop_owned["monkey_king"] = 1
	pw_state.shop_pool.remaining["monkey_king"] = \
		int(pw_state.shop_pool.initial.get("monkey_king", 20)) - 1
	var monkey_seller = _monkey(pw_state, Vector2i(3, 5), "player", "p_seller")
	var pw_result: Dictionary = SellRulesScript.sell_unit(
		pw_state, "player", monkey_seller.battle_unit_id, pieces, 1
	)
	assert_true(bool(pw_result.get("ok", false)), "selling monkey with huadi ok")
	assert_eq(str(pw_result.get("piece_id", "")), "monkey_king", "original identity")
	assert_eq(int(pw_result.get("star", 0)), 1, "original star")
	assert_eq(int(pw_result.get("returned", 0)), 1, "returns monkey copy")
	assert_eq(pw_state.find_unit(monkey_seller.battle_unit_id), null, "enhancement gone with unit")

	# 目标因非伤害原因死亡：罩结束（普通棋子 / 英雄）。
	var death_state = _state()
	var death_caster = _monkey(death_state, Vector2i(3, 6), "player", "p_caster")
	var death_target = _blade(death_state, Vector2i(4, 5), "player", "p_target")
	assert_true(bool(ProtectionShieldRulesScript.apply(
		death_state, death_caster.battle_unit_id, death_target.battle_unit_id, _ability()
	).get("ok", false)), "shield on death target")
	death_target.hp = 0
	death_target.pending_death = true
	MatchFlowScript.resolve_deaths(death_state, {}, {}, null)
	assert_eq(death_state.find_unit(death_target.battle_unit_id), null, "dead target removed")
	assert_true(ProtectionShieldRulesScript.active_shield(death_state, "player").is_empty(),
		"target death ends shield")
	assert_eq(str((death_state.shield_events[0] as Dictionary).get("reason", "")),
		"target_died", "shield ended reason target_died")

	var hero_death_state = _state()
	var hero_death_caster = _monkey(hero_death_state, Vector2i(3, 6), "player", "p_caster")
	var hero = hero_death_state.get_hero("player")
	assert_true(bool(ProtectionShieldRulesScript.apply(
		hero_death_state, hero_death_caster.battle_unit_id, hero.battle_unit_id, _ability()
	).get("ok", false)), "shield on hero")
	hero.hp = 0
	MatchFlowScript.resolve_deaths(hero_death_state, {}, {}, null)
	assert_true(ProtectionShieldRulesScript.active_shield(hero_death_state, "player").is_empty(),
		"hero death ends shield")
	assert_false(ProtectionShieldRulesScript.is_shielded(hero), "hero no longer shielded")

	# 目标被移除（沙盒清空）：罩结束。
	var sandbox_state = _state()
	sandbox_state.match_mode = "sandbox"
	var sb_caster = _monkey(sandbox_state, Vector2i(3, 6), "player", "p_caster")
	var sb_target = _blade(sandbox_state, Vector2i(4, 5), "player", "p_target")
	assert_true(bool(ProtectionShieldRulesScript.apply(
		sandbox_state, sb_caster.battle_unit_id, sb_target.battle_unit_id, _ability()
	).get("ok", false)), "shield in sandbox test")
	var cleared: Dictionary = SandboxRulesScript.clear_units(sandbox_state)
	assert_true(bool(cleared.get("ok", false)), "sandbox clear ok")
	assert_true(ProtectionShieldRulesScript.active_shield(sandbox_state, "player").is_empty(),
		"removed target ends shield")
	assert_eq(str((sandbox_state.shield_events[0] as Dictionary).get("reason", "")), "removed",
		"shield ended reason removed")

	# 施法者被出售：罩仍持续，并继续阻止同方施放。
	var caster_sell_state = _state()
	_ensure_pool(caster_sell_state, pieces)
	var cs_player = caster_sell_state.get_player("player")
	cs_player.shop_owned["monkey_king"] = 1
	caster_sell_state.shop_pool.remaining["monkey_king"] = \
		int(caster_sell_state.shop_pool.initial.get("monkey_king", 20)) - 1
	var cs_caster = _monkey(caster_sell_state, Vector2i(2, 6), "player", "p_caster")
	var cs_other = _monkey(caster_sell_state, Vector2i(4, 6), "player", "p_other")
	var cs_target = _blade(caster_sell_state, Vector2i(4, 5), "player", "p_ally")
	assert_true(bool(ProtectionShieldRulesScript.apply(
		caster_sell_state, cs_caster.battle_unit_id, cs_target.battle_unit_id, _ability()
	).get("ok", false)), "shield cast by caster")
	var cs_result: Dictionary = SellRulesScript.sell_unit(
		caster_sell_state, "player", cs_caster.battle_unit_id, pieces, 1
	)
	assert_true(bool(cs_result.get("ok", false)), "casters sold")
	assert_true(ProtectionShieldRulesScript.is_shielded(cs_target),
		"shield persists after caster sold")
	var still_info: Dictionary = ProtectionShieldRulesScript.active_shield(caster_sell_state, "player")
	assert_eq(str(still_info.get("caster_id", "")), cs_caster.battle_unit_id,
		"shield still records original caster")
	assert_false(ProtectionShieldRulesScript.can_cast(caster_sell_state, cs_other, _ability()),
		"another monkey still blocked while shield persists")
	assert_true(ProtectionShieldRulesScript.blocks_targeting(cs_target),
		"target still protected after caster sold")


func test_caster_death_merge_transform_keep_shield_and_cannot_dispel() -> void:
	# 施法者死亡：罩仍持续。
	var death_state = _state()
	var caster = _monkey(death_state, Vector2i(2, 6), "player", "p_caster")
	var other = _monkey(death_state, Vector2i(4, 6), "player", "p_other")
	var target = _blade(death_state, Vector2i(4, 5), "player", "p_ally")
	assert_true(bool(ProtectionShieldRulesScript.apply(
		death_state, caster.battle_unit_id, target.battle_unit_id, _ability()
	).get("ok", false)), "shield cast")
	caster.hp = 0
	caster.pending_death = true
	MatchFlowScript.resolve_deaths(death_state, {}, {}, null)
	assert_eq(death_state.find_unit(caster.battle_unit_id), null, "caster dead removed")
	assert_true(ProtectionShieldRulesScript.is_shielded(target),
		"shield persists after caster death")
	assert_eq(ProtectionShieldRulesScript.check(death_state, other, _ability()),
		ProtectionShieldRulesScript.ERR_SHIELD_EXISTS,
		"caster death does not clear side shield")

	# 施法者被三合吃掉：罩仍持续。
	var merge_state = _state()
	var m1 = _monkey(merge_state, Vector2i(1, 6), "player", "p_m1")
	var m2 = _monkey(merge_state, Vector2i(3, 6), "player", "p_m2", 1, [])
	var m3 = _monkey(merge_state, Vector2i(5, 6), "player", "p_m3", 1, [])
	var target2 = _blade(merge_state, Vector2i(4, 5), "player", "p_ally2")
	assert_true(bool(ProtectionShieldRulesScript.apply(
		merge_state, m1.battle_unit_id, target2.battle_unit_id, _ability()
	).get("ok", false)), "caster m1 shields ally")
	var merge_result: Dictionary = MergeRulesScript.try_merge(
		merge_state, "player", "monkey_king", 1,
		{"monkey_king": _monkey_def(), "ink_blade": _blade_def()}
	)
	assert_true(bool(merge_result.get("ok", false)), "caster merge ok")
	assert_eq(merge_state.find_unit(m1.battle_unit_id), null, "caster removed by merge")
	assert_true(ProtectionShieldRulesScript.is_shielded(target2),
		"shield persists after caster merged away")

	# 施法者七十二变变身/挂起：罩仍持续并阻止同方再放。
	var tf_state = _state()
	var tf_caster = _monkey(tf_state, Vector2i(2, 6), "player", "p_caster", 1, [
		HUADI_ID, QISHIER_ID,
	])
	var tf_other = _monkey(tf_state, Vector2i(4, 6), "player", "p_other")
	var tf_target = _blade(tf_state, Vector2i(4, 5), "player", "p_ally")
	assert_true(bool(ProtectionShieldRulesScript.apply(
		tf_state, tf_caster.battle_unit_id, tf_target.battle_unit_id, _ability()
	).get("ok", false)), "shield cast before transform")
	# 模拟七十二变变身挂起（原身快照保存原强化，当前形态覆盖为目标）。
	var base_snapshot: Dictionary = tf_caster.snapshot_form()
	var dummy_blade = _blade(tf_state, Vector2i(5, 4), "player", "p_dummy")
	tf_caster.add_timed_effect("transform", "player", 2, {"base_snapshot": base_snapshot})
	tf_caster.apply_form_snapshot(dummy_blade.snapshot_form())
	assert_true(tf_caster.is_transformed(), "caster transformed")
	assert_false(tf_caster.has_enhancement(HUADI_ID), "caster enhancement suspended")
	assert_true(ProtectionShieldRulesScript.is_shielded(tf_target),
		"shield persists while caster transformed")
	assert_false(ProtectionShieldRulesScript.can_cast(tf_state, tf_other, _ability()),
		"caster transformed still blocks same-side recast")

	# 不可打破/驱散：连续伤害尝试后罩仍在，只能走结束条件。
	assert_false(ProtectionShieldRulesScript.is_shielded(tf_caster), "caster itself not shielded")
	assert_true(ProtectionShieldRulesScript.is_shielded(tf_target), "target shield remains")
	# 罩不可被打破/驱散/主动取消：查询仍能看到活跃护罩，只由结束条件结束。
	assert_false(ProtectionShieldRulesScript.active_shield(tf_state, "player").is_empty(),
		"active shield still readable")


# ---------------------------------------------------------------------------
# 通用强化规则：三合去重 / 亡语保留与拾取 / 变身挂起恢复 / 序列化接口
# ---------------------------------------------------------------------------

func test_merge_keeps_shared_enhancement_and_dedups() -> void:
	var state = _state()
	var m1 = _monkey(state, Vector2i(1, 5), "player", "p_m1", 1, [HUADI_ID, "monkey_enhance_santou"])
	var m2 = _monkey(state, Vector2i(3, 5), "player", "p_m2", 1, [HUADI_ID])
	var m3 = _monkey(state, Vector2i(5, 5), "player", "p_m3", 1, ["monkey_enhance_dingshen"])
	var result: Dictionary = MergeRulesScript.try_merge(
		state, "player", "monkey_king", 1, {"monkey_king": _monkey_def()}
	)
	assert_true(bool(result.get("ok", false)), "merge ok")
	var merges: Array = result.get("merges", [])
	assert_eq(merges.size(), 1, "one merge")
	var placement: Dictionary = merges[0]
	var enhancements: Array = placement.get("enhancements", [])
	assert_eq(enhancements.size(), 3, "enhancements merged without duplicates")
	assert_eq(enhancements.count(HUADI_ID), 1, "huadi kept once")
	assert_true(enhancements.has("monkey_enhance_santou"), "santou kept")
	assert_true(enhancements.has("monkey_enhance_dingshen"), "dingshen kept")
	if str(placement.get("kind", "")) == "bench":
		var bench_enhancements: Array = state.get_player("player").bench_enhancements(
			int(placement.get("index", -1))
		)
		assert_eq(bench_enhancements.count(HUADI_ID), 1, "bench carries huadi once")


func test_deathrattle_retains_huadi_and_one_star_pickup_can_cast() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 3), "player", "p_drop", 1, [HUADI_ID])
	monkey.equip_treasure(TREASURE_ID)
	monkey.take_damage(999)
	var abilities := {HUADI_ID: _ability()}
	MatchFlowScript.resolve_deaths(
		state, abilities, _treasures(), BattleRNGScript.new(7)
	)
	assert_eq(state.get_player("player").get_unit("p_drop"), null, "dead monkey removed")
	var ground: Dictionary = state.board.ground_treasure_at(Vector2i(3, 3))
	assert_eq(str(ground.get("treasure_id", "")), TREASURE_ID, "ground treasure dropped")
	assert_true((ground.get("enhancements", []) as Array).has(HUADI_ID),
		"deathrattle retains huadi (enhancement type)")

	# 1★ 猴哥拾取地面宝器继承强化后同样可施放画地为牢。
	var picker = _monkey(state, Vector2i(3, 4), "player", "p_picker", 1, [])
	assert_true(MovementRulesScript.move_unit(
		state.board, picker, Vector2i(3, 3), abilities, state
	), "monkey picks up ground treasure")
	assert_eq(picker.pos, Vector2i(3, 3), "pickup moved")
	assert_eq(picker.treasure_id, TREASURE_ID, "treasure equipped")
	assert_true(picker.has_enhancement(HUADI_ID), "huadi inherited from ground treasure")
	var hero = state.get_hero("player")
	var cast_result: Dictionary = ProtectionShieldRulesScript.apply(
		state, picker.battle_unit_id, hero.battle_unit_id, _ability()
	)
	assert_true(bool(cast_result.get("ok", false)), "1-star picker can cast inherited huadi")
	assert_true(ProtectionShieldRulesScript.is_shielded(hero), "hero shielded")
	assert_eq(int(cast_result.get("remaining_turns", 0)), 2, "hero shield 2 turns")


func test_transform_suspends_huadi_and_restores_after_revert() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 5), "player", "p_monkey", 1, [
		HUADI_ID, QISHIER_ID,
	])
	var enemy_blade = _blade(state, Vector2i(3, 4), "enemy", "e_blade")
	var ally = _blade(state, Vector2i(4, 5), "player", "p_ally")
	assert_true(bool(QishierRulesScript.apply(
		state, monkey.battle_unit_id, enemy_blade.battle_unit_id, _qishier_ability()
	).get("ok", false)), "monkey transforms")
	assert_false(monkey.has_enhancement(HUADI_ID), "huadi suspended while transformed")
	assert_eq(ProtectionShieldRulesScript.check(state, monkey, _ability()),
		ProtectionShieldRulesScript.ERR_NO_EFFECT, "cannot cast huadi while suspended")
	# 3 回合后变回：强化恢复，可再次施放。
	_finish_round(state, "player")
	_finish_round(state, "player")
	_finish_round(state, "player")
	assert_false(monkey.is_transformed(), "reverted")
	assert_true(monkey.has_enhancement(HUADI_ID), "huadi restored after revert")
	assert_eq(ProtectionShieldRulesScript.check(state, monkey, _ability()), "",
		"can cast huadi after revert")
	var cast_result: Dictionary = ProtectionShieldRulesScript.apply(
		state, monkey.battle_unit_id, ally.battle_unit_id, _ability()
	)
	assert_true(bool(cast_result.get("ok", false)), "restored huadi casts")
	assert_true(ProtectionShieldRulesScript.is_shielded(ally), "ally shielded")


func test_public_serialization_and_restore_helpers() -> void:
	var state = _state()
	var caster = _monkey(state, Vector2i(3, 6), "player", "p_caster")
	var ally = _blade(state, Vector2i(4, 5), "player", "p_ally")
	var cast_result: Dictionary = ProtectionShieldRulesScript.apply(
		state, caster.battle_unit_id, ally.battle_unit_id, _ability()
	)
	assert_true(bool(cast_result.get("ok", false)), "cast ok")
	var info: Dictionary = ProtectionShieldRulesScript.active_shield(state, "player")
	assert_false(info.is_empty(), "active shield info")
	assert_eq(ProtectionShieldRulesScript.all_active_shields(state).size(), 1,
		"all_active_shields lists one")
	var on_target: Dictionary = ProtectionShieldRulesScript.active_shield_on(state, ally)
	assert_eq(str(on_target.get("target_id", "")), ally.battle_unit_id,
		"active_shield_on target")
	var spell_effects: Array = ally.timed_effects
	assert_eq(spell_effects.size(), 1, "shield stored as unit timed effect")
	assert_eq(str((spell_effects[0] as Dictionary).get("kind", "")),
		ProtectionShieldRulesScript.EFFECT_KIND, "timed effect kind")

	# 序列化字段可直接供联机/UI 使用。
	for key in [
		"caster_id", "side", "owner_side", "target_id", "target_side", "cell",
		"remaining_turns", "max_turns", "is_hero_shield", "enhancement_id", "effect_id",
	]:
		assert_true(info.has(key), "public shield field present: %s" % key)
	assert_eq(ProtectionShieldRulesScript.side_casts_this_turn(state, "player"), 1,
		"public side cast count")

	# 结束后再按公开信息恢复（供快照恢复使用）。
	ProtectionShieldRulesScript.end_shield_on_unit(state, ally, "test_clear")
	assert_false(ProtectionShieldRulesScript.is_shielded(ally), "cleared")
	assert_true(bool(ProtectionShieldRulesScript.restore_shield(state, info)),
		"restore_shield succeeds")
	assert_true(ProtectionShieldRulesScript.is_shielded(ally), "restored shield")
	var restored: Dictionary = ProtectionShieldRulesScript.active_shield(state, "player")
	assert_eq(int(restored.get("remaining_turns", 0)), int(info.get("remaining_turns", -1)),
		"remaining turns restored")
	assert_eq(int(restored.get("max_turns", 0)), int(info.get("max_turns", -1)),
		"max turns restored")
	assert_eq(str(restored.get("caster_id", "")), caster.battle_unit_id,
		"caster id restored")
	assert_false(bool(ProtectionShieldRulesScript.restore_shield(state, info)),
		"restore_shield rejects duplicate active shield")


# ---------------------------------------------------------------------------
# 数据字段读取 + 七十二变复制体可释放（用户 2026-12-18 确认）
# ---------------------------------------------------------------------------

func test_data_fields_drive_action_target_and_flags() -> void:
	# action_cost：仅支持 "action"；其它值拒绝（旧/缺省按 action 兼容）。
	var state = _state()
	var caster = _monkey(state, Vector2i(3, 6), "player", "p_caster")
	var ally = _blade(state, Vector2i(4, 5), "player", "p_ally")
	var none_cost := _ability()
	none_cost["action_cost"] = "none"
	assert_false(ProtectionShieldRulesScript.is_supported_action_cost(none_cost),
		"non-action action_cost unsupported")
	assert_eq(ProtectionShieldRulesScript.check(state, caster, none_cost),
		ProtectionShieldRulesScript.ERR_NO_EFFECT, "unsupported action_cost rejected")
	var none_result: Dictionary = ProtectionShieldRulesScript.apply(
		state, caster.battle_unit_id, ally.battle_unit_id, none_cost
	)
	assert_false(bool(none_result.get("ok", false)), "unsupported action_cost cannot cast")
	assert_eq(int(state.get_player("player").gold), 100, "no gold spent on unsupported cost")
	assert_false(caster.has_acted_this_turn, "no action spent on unsupported cost")
	var missing_cost := _ability()
	missing_cost.erase("action_cost")
	assert_true(ProtectionShieldRulesScript.is_supported_action_cost(missing_cost),
		"missing action_cost defaults to action for old data")
	assert_eq(ProtectionShieldRulesScript.check(state, caster, missing_cost), "",
		"legacy ability without action_cost stays castable")

	# target.selector / global：不支持的配置不产生合法目标。
	var bad_selector := _ability()
	(bad_selector["target"] as Dictionary)["selector"] = "enemy_any"
	assert_false(ProtectionShieldRulesScript.can_target(state, caster, ally, bad_selector),
		"unsupported selector yields no target")
	assert_true(ProtectionShieldRulesScript.targets(state, caster, bad_selector).is_empty(),
		"unsupported selector targets empty")
	var local_only := _ability()
	(local_only["target"] as Dictionary)["global"] = false
	assert_false(ProtectionShieldRulesScript.can_target(state, caster, ally, local_only),
		"non-global target unsupported")
	assert_true(ProtectionShieldRulesScript.targets(state, caster, local_only).is_empty(),
		"non-global targets empty")

	# target.exclude_self：数据为 false 时允许选自己。
	var allow_self := _ability()
	(allow_self["target"] as Dictionary)["exclude_self"] = false
	assert_eq(ProtectionShieldRulesScript.check(state, caster, allow_self), "",
		"allow-self config castable")
	assert_true(ProtectionShieldRulesScript.can_target(state, caster, caster, allow_self),
		"exclude_self=false allows self target")

	# 5 个布尔 flags 在行为判断处读取（false 时不生效；缺省 true）。
	var flag_state = _state()
	var flag_caster = _monkey(flag_state, Vector2i(3, 6), "player", "p_caster")
	var flag_target = _blade(flag_state, Vector2i(4, 5), "player", "p_ally")
	flag_target.set_keyword("taunt", 1)
	var flags_off := _ability()
	var effect_data: Dictionary = (flags_off["effects"] as Array)[0]
	for flag_key in ProtectionShieldRulesScript.SHIELD_FLAGS:
		effect_data[flag_key] = false
	assert_true(bool(ProtectionShieldRulesScript.apply(
		flag_state, flag_caster.battle_unit_id, flag_target.battle_unit_id, flags_off
	).get("ok", false)), "shield with flags off cast")
	var payload: Dictionary = flag_target.protection_shield_effect().get("payload", {})
	for flag_key in ProtectionShieldRulesScript.SHIELD_FLAGS:
		assert_false(bool(payload.get(flag_key, true)),
			"payload reads false flag %s" % flag_key)
	# blocks_targeting=false：罩内目标可被敌方普攻选中。
	assert_false(ProtectionShieldRulesScript.blocks_targeting(flag_target),
		"blocks_targeting reads false flag")
	assert_eq(flag_target.hp, 10, "target hp before attack")
	# immune_to_damage=false：不再免疫伤害（仍保留护罩条目不消耗圣盾）。
	assert_false(ProtectionShieldRulesScript.blocks_damage(flag_target),
		"blocks_damage reads false flag")
	var hit: Dictionary = UnitDamageScript.apply(flag_target, 3)
	assert_false(bool(hit.get("immune", true)), "immune flag false -> not immune")
	assert_eq(flag_target.hp, 7, "damage applied when immune_to_damage=false")
	# nullifies_taunt=false：罩内嘲讽仍然生效。
	assert_true(KeywordRulesScript.taunt_active(flag_target),
		"nullifies_taunt=false keeps taunt active")
	# ends_on_leave_cell=false：移动后护罩不结束，并跟随单位所在格。
	var before_cells: Dictionary = ProtectionShieldRulesScript.active_shield_on(
		flag_state, flag_target
	)
	assert_eq(before_cells.get("cell", Vector2i(-1, -1)), Vector2i(4, 5),
		"shield cell before move")
	assert_true(MovementRulesScript.move_unit(
		flag_state.board, flag_target, Vector2i(4, 6), {}, flag_state
	), "move with ends_on_leave_cell=false")
	assert_true(ProtectionShieldRulesScript.is_shielded(flag_target),
		"ends_on_leave_cell=false keeps shield after move")
	assert_eq(ProtectionShieldRulesScript.active_shield_on(flag_state, flag_target)
		.get("cell", Vector2i(-1, -1)), Vector2i(4, 6),
		"shield follows unit cell when ends_on_leave_cell=false")
	# ends_on_merge=false：三合入口读取该 flag，不主动结束。
	assert_true(ProtectionShieldRulesScript.end_on_merge(flag_state, flag_target).is_empty(),
		"ends_on_merge=false does not end shield on merge hook")
	assert_true(ProtectionShieldRulesScript.is_shielded(flag_target),
		"shield still present after no-op merge hook")

	# 默认/旧数据/恢复缺字段时 flags 缺省 true，行为与当前数据一致。
	var legacy_state = _state()
	var legacy_caster = _monkey(legacy_state, Vector2i(3, 6), "player", "p_caster")
	var legacy_target = _blade(legacy_state, Vector2i(4, 5), "player", "p_ally")
	legacy_target.add_timed_effect("protection_shield", "player", 5, {})
	assert_true(ProtectionShieldRulesScript.blocks_targeting(legacy_target),
		"legacy payload without flags defaults blocks_targeting true")
	assert_true(ProtectionShieldRulesScript.blocks_damage(legacy_target),
		"legacy payload without flags defaults immune_to_damage true")
	assert_eq(UnitDamageScript.apply(legacy_target, 4).get("hp_lost", -1), 0,
		"legacy shield blocks damage by default")
	legacy_target.set_keyword("taunt", 1)
	assert_false(KeywordRulesScript.taunt_active(legacy_target),
		"legacy shield nullifies taunt by default")
	ProtectionShieldRulesScript.end_shield_on_unit(legacy_state, legacy_target, "test_clear")
	var legacy_info: Dictionary = {
		"caster_id": legacy_caster.battle_unit_id,
		"side": "player",
		"owner_side": "player",
		"target_id": legacy_target.battle_unit_id,
		"target_side": "player",
		"cell": legacy_target.pos,
		"remaining_turns": 5,
		"max_turns": 5,
		"is_hero_shield": false,
		"enhancement_id": HUADI_ID,
	}
	assert_true(bool(ProtectionShieldRulesScript.restore_shield(legacy_state, legacy_info)),
		"restore without flag fields works")
	var restored_payload: Dictionary = legacy_target.protection_shield_effect().get("payload", {})
	for flag_key in ProtectionShieldRulesScript.SHIELD_FLAGS:
		assert_true(bool(restored_payload.get(flag_key, false)),
			"restored shield defaults %s to true" % flag_key)
	assert_true(ProtectionShieldRulesScript.blocks_targeting(legacy_target),
		"restored shield blocks targeting by default")
	assert_true(ProtectionShieldRulesScript.blocks_damage(legacy_target),
		"restored shield blocks damage by default")


func test_transformed_copied_huadi_can_cast() -> void:
	# 用户 2026-12-18 确认：七十二变复制成带画地为牢的猴哥时，复制体可以释放画地为牢。
	var state = _state()
	var caster = _monkey(state, Vector2i(2, 6), "player", "p_a", 1, [QISHIER_ID])
	var target_monkey = _monkey(state, Vector2i(4, 6), "player", "p_b", 1, [HUADI_ID])
	var enemy = _blade(state, Vector2i(5, 5), "enemy", "e_enemy")
	var hero = state.get_hero("player")
	var ability := _ability()
	var transform_result: Dictionary = QishierRulesScript.apply(
		state, caster.battle_unit_id, target_monkey.battle_unit_id, _qishier_ability()
	)
	assert_true(bool(transform_result.get("ok", false)), "monkey transforms into huadi monkey")
	assert_true(caster.is_transformed(), "caster is transformed")
	assert_eq(caster.def_id, "monkey_king", "copied form is monkey")
	assert_true(caster.has_enhancement(HUADI_ID), "copy has huadi enhancement")
	assert_false(caster.has_enhancement(QISHIER_ID), "original qishier suspended during transform")
	assert_eq(int(state.get_player("player").gold), 97, "qishier cost 3 paid")

	# 下一己方回合（七十二变剩余 2 回合）：复制体未行动，可释放画地为牢。
	_finish_round(state, "player")
	assert_eq(str(state.active_side), "player", "next player turn")
	assert_true(caster.is_transformed(), "still transformed")
	assert_eq(caster.transform_remaining_turns(), 2, "transform remaining 2")
	assert_eq(ProtectionShieldRulesScript.check(state, caster, ability), "",
		"transformed copy can prepare huadi")
	assert_false(ProtectionShieldRulesScript.can_target(state, caster, caster, ability),
		"copy cannot target itself")
	assert_false(ProtectionShieldRulesScript.can_target(state, caster, enemy, ability),
		"copy cannot target enemy")
	assert_true(ProtectionShieldRulesScript.can_target(state, caster, target_monkey, ability),
		"copy can target friendly unit")
	var copy_targets: Dictionary = ProtectionShieldRulesScript.targets(state, caster, ability)
	assert_true(copy_targets.values().has(target_monkey.battle_unit_id),
		"copy targets include friendly")
	assert_false(copy_targets.values().has(caster.battle_unit_id),
		"copy targets exclude self")
	assert_false(copy_targets.values().has(enemy.battle_unit_id),
		"copy targets exclude enemy")

	var cast_result: Dictionary = ProtectionShieldRulesScript.apply(
		state, caster.battle_unit_id, target_monkey.battle_unit_id, ability
	)
	assert_true(bool(cast_result.get("ok", false)), "transformed copy casts huadi")
	assert_eq(int(state.get_player("player").gold), 92, "5 gold spent by copy cast")
	assert_true(caster.has_acted_this_turn, "copy spend this turn action")
	assert_true(ProtectionShieldRulesScript.is_shielded(target_monkey), "friendly target shielded")
	assert_eq(int(cast_result.get("remaining_turns", 0)), 5, "normal target 5 turns")
	assert_eq(str(ProtectionShieldRulesScript.active_shield(state, "player")
		.get("caster_id", "")), caster.battle_unit_id, "active shield records copy caster id")
	assert_eq(ProtectionShieldRulesScript.side_casts_this_turn(state, "player"), 1,
		"side cast count 1 by copy")

	# 己方已有罩/本回合已施放：另一只带画地为牢的原猴哥同样受限，不扣金不耗行动。
	assert_eq(ProtectionShieldRulesScript.check(state, target_monkey, ability),
		ProtectionShieldRulesScript.ERR_SHIELD_EXISTS, "same side active shield blocks")
	var blocked_result: Dictionary = ProtectionShieldRulesScript.apply(
		state, target_monkey.battle_unit_id, hero.battle_unit_id, ability
	)
	assert_false(bool(blocked_result.get("ok", false)), "second same-side cast rejected")
	assert_eq(int(state.get_player("player").gold), 92, "rejected cast spends no gold")
	assert_false(target_monkey.has_acted_this_turn, "rejected cast spends no action")
	assert_false(ProtectionShieldRulesScript.is_shielded(hero), "hero not shielded by reject")

	# 目标走出罩格 -> 罩结束；同回合仍受每方 1 次限制（即使原猴哥未行动）。
	assert_true(MovementRulesScript.move_unit(
		state.board, target_monkey, Vector2i(4, 4), {}, state
	), "shielded monkey moves out of cell")
	assert_false(ProtectionShieldRulesScript.is_shielded(target_monkey),
		"shield ends when target leaves cell")
	assert_true(ProtectionShieldRulesScript.active_shield(state, "player").is_empty(),
		"no active shield after target left")
	assert_eq(ProtectionShieldRulesScript.check(state, target_monkey, ability),
		ProtectionShieldRulesScript.ERR_ALREADY_USED,
		"same side once-per-turn still blocks after shield ended early")
	var early_result: Dictionary = ProtectionShieldRulesScript.apply(
		state, target_monkey.battle_unit_id, hero.battle_unit_id, ability
	)
	assert_false(bool(early_result.get("ok", false)), "same-turn recast rejected")
	assert_eq(int(state.get_player("player").gold), 92, "no gold spent on same-turn recast")
	assert_false(target_monkey.has_acted_this_turn, "no action spent on same-turn recast")

	# 变身到期变回：原身强化（七十二变）恢复，复制的画地为牢消失；不换格。
	_finish_round(state, "player")
	assert_true(caster.is_transformed(), "still transformed at 1 remaining")
	_finish_round(state, "player")
	assert_false(caster.is_transformed(), "transformed copy reverted after 3 turns")
	assert_eq(caster.pos, Vector2i(2, 6), "revert does not move the unit")
	assert_true(caster.has_enhancement(QISHIER_ID), "original qishier restored after revert")
	assert_false(caster.has_enhancement(HUADI_ID), "copied huadi gone after revert")
	assert_eq(ProtectionShieldRulesScript.side_casts_this_turn(state, "player"), 0,
		"next own turn resets side cast count")
	assert_eq(ProtectionShieldRulesScript.check(state, caster, ability),
		ProtectionShieldRulesScript.ERR_NO_EFFECT,
		"reverted original monkey no longer has copied huadi")
	assert_eq(int(state.get_player("player").gold), 92, "gold stays after revert")
