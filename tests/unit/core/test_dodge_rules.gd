extends "res://tests/test_case.gd"

## 通用关键词「闪避」dodge（2★ 解锁，按 spec 推荐默认）：
## - 只对来源阵营 != 受击者阵营的伤害实例生效；护罩 / 圣盾优先不掷骰、不破盾；
## - 成功：hp_lost 0、不进入减伤 / 金刚 / 毫毛 / 卵神币 / 荆棘 / 吸血 / 反击；仍算一次攻击；
## - 失败照常走原管线；独立 dodge_rng 确定性；公开事件恰好 5 字段、全量累积 seq == size；
## - 荆棘 / 技能 / 反击 / 分身自动攻击 / 误打重定向均可被闪避；同阵营误伤不掷骰。
## 2026-12-29 按 spec 推荐默认（非用户确认项）。

const MatchStateScript = preload("res://core/model/match_state.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const StarRulesScript = preload("res://core/rules/star_rules.gd")
const MergeRulesScript = preload("res://core/rules/merge_rules.gd")
const DeploymentRulesScript = preload("res://core/rules/deployment_rules.gd")
const KeywordRulesScript = preload("res://core/rules/keyword_rules.gd")
const DodgeRulesScript = preload("res://core/rules/dodge_rules.gd")
const CombatResolutionScript = preload("res://core/rules/combat_resolution.gd")
const AttackRulesScript = preload("res://core/rules/attack_rules.gd")
const AbilityRulesScript = preload("res://core/rules/ability_rules.gd")
const QishierRulesScript = preload("res://core/rules/qishier_rules.gd")
const DurationRulesScript = preload("res://core/rules/duration_rules.gd")
const ShenwaiRulesScript = preload("res://core/rules/shenwai_rules.gd")
const ActionRulesScript = preload("res://core/rules/action_rules.gd")
const BattleRNGScript = preload("res://core/rng/battle_rng.gd")
const ConfigScript := preload("res://autoload/config_db.gd")

const STAR_SCALING := {"hp": [1.0, 2.0, 4.0], "atk": [1.0, 2.0, 4.0]}
const DODGE_EVENT_KEYS := ["type", "unit_id", "source_id", "source_kind", "cell"]
const QISHIER_ID := "monkey_enhance_qishier"
const HUADI_ID := "monkey_enhance_huadi"
const DODGE_100 := 100


func _hero_def() -> Dictionary:
	return {
		"is_hero": true, "rarity": 0,
		"attack_pattern": "any", "move_pattern": "any",
		"stats": {"hp": 30, "atk": 1, "mov": 1, "rng": 1},
	}


func _state(seed_value := 0):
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
			"hero_start": {"player": {"col": 3, "row": 7}, "enemy": {"col": 4, "row": 0}},
		}
	)
	assert_true(ok, "state setup")
	MatchFlowScript.start_match(state)
	state.get_player("player").gold = 100
	state.get_player("enemy").gold = 100
	if seed_value != 0:
		state.shop_pool_seed = seed_value
	return state


func _add_unit(
	state, side: String, id: String, cell: Vector2i,
	hp := 40, atk := 10, rarity := 1, traits: Array = [],
	keyword_values: Dictionary = {}, abilities: Array = ["basic_attack"], rng := 1
):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(id, "test_piece", {
		"is_hero": false, "rarity": rarity,
		"attack_pattern": "any", "move_pattern": "orthogonal",
		"abilities": abilities, "traits": traits, "keyword_values": keyword_values,
		"stats": {"hp": hp, "atk": atk, "mov": 3, "rng": rng},
		"flags": {"copyable": true, "sellable": true, "benchable": true},
	}, side, cell)
	for key in keyword_values:
		if not unit.has_trait(str(key)):
			unit.set_keyword(str(key), int(keyword_values[key]))
	unit.entry_seq = state.next_entry_seq()
	state.get_player(side).add_unit(unit)
	assert_true(state.board.place(id, cell), "place " + id)
	return unit


func _xiaoxue(state, side: String, id: String, cell: Vector2i, star: int, db):
	var piece: Dictionary = db.get_piece("xiaoxue")
	var unit = BattleUnitScript.new()
	unit.setup_from_data(id, "xiaoxue", piece, side, cell, star)
	StarRulesScript.apply_to_unit(unit, piece, STAR_SCALING)
	unit.entry_seq = state.next_entry_seq()
	state.get_player(side).add_unit(unit)
	assert_true(state.board.place(id, cell), "place " + id)
	return unit


func _assert_dodge_event(event: Dictionary) -> void:
	assert_eq(event.size(), 5, "dodge event has exactly 5 fields")
	for key in DODGE_EVENT_KEYS:
		assert_true(event.has(key), "dodge event has %s" % key)
	assert_eq(str(event.get("type", "")), "dodge", "event type dodge")


func test_unlock_merge_and_transform() -> void:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	var state = _state()
	var u1 = _xiaoxue(state, "player", "x1", Vector2i(1, 6), 1, db)
	var u2 = _xiaoxue(state, "player", "x2", Vector2i(2, 6), 2, db)
	var u3 = _xiaoxue(state, "player", "x3", Vector2i(3, 6), 3, db)
	assert_false(u1.has_trait("dodge"), "1★ no dodge")
	assert_eq(KeywordRulesScript.dodge_chance(u1), 0, "1★ chance 0")
	assert_eq(KeywordRulesScript.dodge_chance(u2), 30, "2★ chance 30")
	assert_eq(KeywordRulesScript.dodge_chance(u3), 30, "3★ chance 30")
	# 三合 3×1★ -> 2★：bench keywords 带 dodge 30；部署后单位也有 30。
	var pieces: Dictionary = db.pieces
	var player = state.get_player("player")
	var bench_state = _state()
	var bp = bench_state.get_player("player")
	bp.ensure_bench()
	for i in 3:
		bp.set_bench_piece(i, "xiaoxue", 1)
	var merged: Dictionary = MergeRulesScript.try_merge(bench_state, "player", "xiaoxue", 1, pieces)
	var idx := int(((merged.get("merges", []) as Array)[0] as Dictionary).get("index", -1))
	assert_eq(int(bp.bench_keywords(idx).get("dodge", 0)), 30, "merged 2★ bench has dodge 30")
	var deployed: Dictionary = DeploymentRulesScript.deploy_from_bench(
		bench_state, "player", idx, Vector2i(1, 6), pieces
	)
	var merged_unit = bench_state.find_unit(str(deployed.get("unit_id", "")))
	assert_true(merged_unit != null, "merged unit deployed")
	if merged_unit != null:
		assert_eq(KeywordRulesScript.dodge_chance(merged_unit), 30, "merged unit dodge 30")
	# 七十二变复制 2★ 小雪 → 猴哥获得闪避 30；复制 1★ 无；变回后恢复原身（无闪避）。
	var monkey = _add_unit(state, "player", "monkey", Vector2i(4, 6), 10, 4, 1,
		["first_strike"], {}, ["basic_attack"], 1)
	monkey.set_enhancements([QISHIER_ID])
	var qishier := {
		"id": QISHIER_ID, "type": "enhancement", "gold_cost": 3, "action_cost": "action",
		"target": {"selector": "any_board_non_hero", "global": true},
		"effects": [{"type": "transform", "duration_turns": 3, "copy": "current_state"}],
	}
	var ret: Dictionary = QishierRulesScript.apply(state, "monkey", "x2", qishier)
	assert_true(bool(ret.get("ok", false)), "transform to 2★ xiaoxue ok")
	assert_eq(KeywordRulesScript.dodge_chance(monkey), 30, "transformed monkey has dodge 30")
	var transform_effect: Dictionary = monkey.get_timed_effect("transform")
	assert_false(transform_effect.is_empty(), "transform effect active")
	assert_true(monkey.traits.has("dodge"), "copied traits include dodge")
	for i in 3:
		DurationRulesScript.tick_turn_end(state, "enemy")
	assert_eq(KeywordRulesScript.dodge_chance(monkey), 0, "restored monkey has no dodge")
	# 再变身到 1★ 小雪：无闪避。
	monkey.begin_turn()
	var ret1: Dictionary = QishierRulesScript.apply(state, "monkey", "x1", qishier)
	assert_true(bool(ret1.get("ok", false)), "transform to 1★ xiaoxue ok")
	assert_eq(KeywordRulesScript.dodge_chance(monkey), 0, "1★ form has no dodge")
	assert_eq(player.bench_star(0), 1, "bench untouched")
	db.free()


func test_rng_determinism_and_roll() -> void:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	var state = _state(777)
	var target = _xiaoxue(state, "enemy", "e_x", Vector2i(4, 3), 2, db)
	var source = _add_unit(state, "player", "p_a", Vector2i(4, 4))
	assert_eq(KeywordRulesScript.dodge_chance(target), 30, "target 30% dodge")
	# 注入 RNG：结果与首个 randf 严格一致；同种子可复现。
	var probe := BattleRNGScript.new(12345)
	var expect_hit: bool = probe.randf() * 100.0 < 30.0
	var got: bool = DodgeRulesScript.roll(state, target, source, "attack", BattleRNGScript.new(12345))
	assert_eq(got, expect_hit, "roll follows injected rng stream")
	assert_eq(state.dodge_events.size(), 1 if expect_hit else 0, "event only on success")
	if expect_hit:
		_assert_dodge_event(state.dodge_events[0])
		assert_eq(str(state.dodge_events[0].get("unit_id", "")), "e_x", "unit_id is dodger")
		assert_eq(str(state.dodge_events[0].get("source_id", "")), "p_a", "source_id")
		assert_eq(str(state.dodge_events[0].get("source_kind", "")), "attack", "source_kind")
		assert_eq(state.dodge_events[0].get("cell"), Vector2i(4, 3), "cell")
	# 找到成功与失败两种种子，验证公开结果与缓存派生 RNG。
	var found_success := false
	var found_fail := false
	for seed_try in range(1, 80):
		var s = _state(seed_try)
		var t = _xiaoxue(s, "enemy", "e2", Vector2i(4, 3), 2, db)
		var src = _add_unit(s, "player", "p2", Vector2i(4, 4))
		var probe2 := BattleRNGScript.new(seed_try ^ DodgeRulesScript.DODGE_SEED_SALT)
		var expect2: bool = probe2.randf() * 100.0 < 30.0
		var result2: bool = DodgeRulesScript.roll(s, t, src, "attack")
		assert_eq(result2, expect2, "derived rng deterministic for seed %d" % seed_try)
		var rng_a = DodgeRulesScript.rng_for(s)
		assert_true(rng_a != null, "rng cached in meta")
		assert_true(rng_a == DodgeRulesScript.rng_for(s), "rng_for returns cached instance")
		if result2:
			found_success = true
		else:
			found_fail = true
		if found_success and found_fail:
			break
	assert_true(found_success, "found a success seed")
	assert_true(found_fail, "found a fail seed")
	# reset_rng 后同种子重新派生同一结果。
	var s2 = _state(777)
	var t2 = _xiaoxue(s2, "enemy", "e3", Vector2i(4, 3), 2, db)
	var src2 = _add_unit(s2, "player", "p3", Vector2i(4, 4))
	DodgeRulesScript.rng_for(s2)
	DodgeRulesScript.reset_rng(s2)
	assert_false(s2.has_meta(DodgeRulesScript.RNG_META), "reset_rng clears cache")
	var first_roll: bool = DodgeRulesScript.roll(s2, t2, src2, "attack")
	var s3 = _state(777)
	var t3 = _xiaoxue(s3, "enemy", "e4", Vector2i(4, 3), 2, db)
	var src3 = _add_unit(s3, "player", "p4", Vector2i(4, 4))
	var first_roll_b: bool = DodgeRulesScript.roll(s3, t3, src3, "attack")
	assert_eq(first_roll, first_roll_b, "same seed same result after reset")
	db.free()


func test_only_enemy_sourced_damage_can_be_dodged() -> void:
	var state = _state()
	var target = _add_unit(state, "enemy", "e_t", Vector2i(4, 3), 40, 5, 1,
		[], {"dodge": DODGE_100})
	var same_side = _add_unit(state, "enemy", "e_ally", Vector2i(4, 4))
	var enemy = _add_unit(state, "player", "p_a", Vector2i(4, 2))
	assert_false(
		DodgeRulesScript.roll(state, target, same_side, "attack", BattleRNGScript.new(1)),
		"same-side source cannot be dodged"
	)
	assert_false(
		DodgeRulesScript.roll(state, target, null, "attack", BattleRNGScript.new(1)),
		"null source cannot be dodged"
	)
	assert_eq(state.dodge_events.size(), 0, "no events on ineligible rolls")
	assert_true(
		DodgeRulesScript.roll(state, target, enemy, "attack", BattleRNGScript.new(1)),
		"enemy source with 100% dodge always succeeds"
	)
	assert_eq(state.dodge_events.size(), 1, "one dodge event")
	assert_false(
		DodgeRulesScript.roll(state, same_side, enemy, "attack", BattleRNGScript.new(1)),
		"unit without dodge cannot dodge"
	)
	# 无效 source_kind 回落 attack。
	DodgeRulesScript.roll(state, target, enemy, "bogus", BattleRNGScript.new(1))
	assert_eq(str(state.dodge_events[1].get("source_kind", "")), "attack", "invalid kind falls back")


func test_shield_and_divine_shield_take_priority() -> void:
	var state = _state()
	var attacker = _add_unit(state, "player", "p_a", Vector2i(4, 4), 40, 10)
	# 圣盾先挡：不掷闪避、盾破、hp 不变、无 dodge 事件。
	var shielded = _add_unit(state, "enemy", "e_ds", Vector2i(4, 3), 40, 5, 1,
		["divine_shield"], {"dodge": DODGE_100})
	var res_ds: Dictionary = CombatResolutionScript.resolve_basic_attack(
		state, attacker, shielded, 10
	)
	assert_true(bool(res_ds.get("blocked", false)), "divine shield blocked")
	assert_true(bool(res_ds.get("shield_broken", false)), "divine shield broken")
	assert_false(bool(res_ds.get("dodged", false)), "no dodge roll when shield present")
	assert_eq(state.dodge_events.size(), 0, "no dodge event on shield")
	assert_eq(shielded.hp, 40, "hp unchanged")
	assert_false(shielded.has_trait("divine_shield"), "shield consumed")
	# 画地为牢护罩：免伤 + 不掷闪避、不破盾、不消耗闪避。
	var guarded = _add_unit(state, "enemy", "e_guard", Vector2i(5, 3), 40, 5, 1,
		["divine_shield"], {"dodge": DODGE_100})
	guarded.add_timed_effect("protection_shield", "enemy", 2, {"immune_to_damage": true})
	var res_guard: Dictionary = CombatResolutionScript.resolve_basic_attack(
		state, attacker, guarded, 10
	)
	assert_true(bool(res_guard.get("immune", false)), "protection shield immune")
	assert_false(bool(res_guard.get("dodged", false)), "no dodge roll in protection shield")
	assert_false(bool(res_guard.get("shield_broken", false)), "divine shield untouched under shield")
	assert_eq(state.dodge_events.size(), 0, "no dodge event under protection shield")
	assert_eq(guarded.hp, 40, "guarded hp unchanged")
	# 无护罩 / 圣盾时生效。
	var bare = _add_unit(state, "enemy", "e_bare", Vector2i(6, 3), 40, 5, 1,
		[], {"dodge": DODGE_100})
	var res_bare: Dictionary = CombatResolutionScript.resolve_basic_attack(
		state, attacker, bare, 10
	)
	assert_true(bool(res_bare.get("dodged", false)), "bare target dodges")
	assert_eq(int(res_bare.get("damage", -1)), 0, "dodged damage 0")
	assert_eq(state.dodge_events.size(), 1, "one dodge event recorded")


func test_dodge_success_skips_all_downstream_effects() -> void:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	var state = _state()
	# 目标小雪 2★ 闪避 100 + 荆棘 5 + 减伤 2 + 反击 + 金刚 + 救命毫毛。
	var target = _xiaoxue(state, "enemy", "e_x", Vector2i(4, 3), 2, db)
	target.set_keyword("dodge", DODGE_100)
	KeywordRulesScript.add_keyword(target, "thorns", 5)
	KeywordRulesScript.add_keyword(target, "damage_cut", 2)
	KeywordRulesScript.add_keyword(target, "counterattack", 1)
	target.add_enhancement("monkey_enhance_jingang")
	target.add_enhancement("monkey_enhance_haomao")
	target.enhancement_origins["monkey_enhance_haomao"] = "e_x"
	target.def_id = "monkey_king"
	# 攻击者带吸血 + 卵神被动（真触发条件：敌方普通棋子 rarity/star 比较）。
	var attacker = _add_unit(state, "player", "p_a", Vector2i(4, 4), 200, 10, 3,
		["lifesteal"], {})
	attacker.abilities.clear()
	attacker.abilities.append("basic_attack")
	attacker.abilities.append("luan_shen_yishi_jiluan")
	var abilities: Dictionary = db.abilities
	var hp_before_target: int = target.hp
	var hp_before_attacker: int = attacker.hp
	var res: Dictionary = CombatResolutionScript.resolve_basic_attack(
		state, attacker, target, 999, false, abilities, null, true, {}
	)
	assert_true(bool(res.get("dodged", false)), "dodge triggered")
	assert_eq(int(res.get("damage", -1)), 0, "hp_lost 0")
	assert_eq(int(res.get("reported_damage", -1)), 0, "reported 0")
	assert_eq(int(res.get("damage_cut", -1)), 0, "damage_cut skipped")
	assert_eq(int(res.get("reflected", -1)), 0, "no thorns reflect")
	assert_eq(int(res.get("healed", -1)), 0, "no lifesteal heal")
	assert_true((res.get("coin_flip_events", []) as Array).is_empty(), "no coin flip")
	assert_true((res.get("events", []) as Array).is_empty(), "no thorns event")
	assert_true((res.get("counterattack_events", []) as Array).is_empty(), "no counterattack")
	assert_eq(state.coinflip_events.size(), 0, "no coin flip recorded")
	assert_eq(state.counterattack_events.size(), 0, "no counterattack recorded")
	assert_eq(target.hp, hp_before_target, "target hp unchanged (no jingang/haomao needed)")
	assert_eq(attacker.hp, hp_before_attacker, "attacker hp unchanged")
	assert_false(bool(target.haomao_rescue_pending), "haomao not triggered")
	assert_false(bool(target.pending_death), "not pending death")
	db.free()


func test_dodge_failure_runs_normal_pipeline() -> void:
	var state = _state()
	# 找种子使 1% 闪避首次掷骰失败。
	var chosen_seed := 0
	for seed_try in range(1, 200):
		var probe := BattleRNGScript.new(seed_try ^ DodgeRulesScript.DODGE_SEED_SALT)
		if probe.randf() * 100.0 >= 1.0:
			chosen_seed = seed_try
			break
	assert_true(chosen_seed != 0, "found failing seed")
	state.shop_pool_seed = chosen_seed
	var target = _add_unit(state, "enemy", "e_t", Vector2i(4, 3), 40, 5, 1,
		["thorns", "counterattack"], {"dodge": 1, "thorns": 5, "damage_cut": 2})
	var attacker = _add_unit(state, "player", "p_a", Vector2i(4, 4), 40, 10, 1,
		["lifesteal"], {})
	var res: Dictionary = CombatResolutionScript.resolve_basic_attack(
		state, attacker, target, 10
	)
	assert_false(bool(res.get("dodged", false)), "roll failed -> no dodge")
	assert_eq(int(res.get("damage_cut", 0)), 2, "damage_cut applied")
	assert_eq(int(res.get("damage", -1)), 8, "10 - 2 cut = 8 hp lost")
	assert_eq(int(res.get("reflected", -1)), 5, "thorns reflects 5")
	assert_eq(int(res.get("healed", -1)), 5, "lifesteal heals actual hp_lost 8 capped by missing hp after thorns")
	assert_eq((res.get("counterattack_events", []) as Array).size(), 1, "counterattack fires")
	assert_eq(attacker.hp, 35, "40 - 5 thorns + 5 lifesteal - 5 counterattack = 35")
	assert_eq(state.dodge_events.size(), 0, "no dodge event on failure")


func test_dodged_attack_still_counts_as_attack() -> void:
	var state = _state()
	var target = _add_unit(state, "enemy", "e_t", Vector2i(4, 3), 40, 5, 1,
		[], {"dodge": DODGE_100})
	var attacker = _add_unit(state, "player", "p_a", Vector2i(4, 4), 40, 10, 1,
		["windfury"], {})
	attacker.begin_stealth(2)
	attacker.begin_mark("e_t", 3)
	assert_true(attacker.is_stealthed(), "attacker stealthed before attack")
	assert_true(attacker.has_mark(), "attacker has mark before attack")
	var result: Dictionary = AttackRulesScript.apply_attack(state, "p_a", "e_t")
	assert_true(bool(result.get("ok", false)), "attack ok")
	assert_true(bool(result.get("dodged", false)), "attack dodged")
	assert_eq(int(result.get("damage", -1)), 0, "damage 0")
	assert_eq(target.hp, 40, "target hp unchanged")
	assert_eq(attacker.attacks_made_this_turn, 1, "attacks_made still increments")
	assert_true(attacker.has_acted_this_turn, "action consumed")
	assert_false(attacker.is_stealthed(), "dodged attack still breaks attacker stealth")
	assert_false(attacker.has_mark(), "dodged attack still consumes huoyan mark")
	assert_true(ActionRulesScript.can_attack_extra(attacker), "windfury second attack still allowed")
	var attack_events: Array = state.get_meta("attack_events", [])
	assert_eq(attack_events.size(), 1, "attack_events recorded once")
	assert_eq(str((attack_events[0] as Dictionary).get("target_id", "")), "e_t", "attack target")
	var unit_event: Dictionary = (result.get("events", []) as Array)[0]
	assert_eq(str(unit_event.get("type", "")), "unit_attack", "unit_attack event")
	assert_true(bool(unit_event.get("dodged", false)), "unit_attack carries dodged")
	assert_eq(state.dodge_events.size(), 1, "one dodge event")


func test_skill_damage_can_be_dodged_with_shield_priority() -> void:
	var state = _state()
	var hero = state.get_hero("player")
	var hero_id := str(hero.battle_unit_id)
	var target = _add_unit(state, "enemy", "e_t", Vector2i(4, 6), 40, 3, 1,
		[], {"dodge": DODGE_100})
	var ink := {
		"id": "hero_ink_general_skill", "type": "active", "gold_cost": 2,
		"target": {"selector": "enemy_non_hero", "pattern": "chebyshev", "range": 1},
		"effects": [{"type": "damage_max_hp_percent", "percent": 0.5, "rounding": "ceil"}],
	}
	var res: Dictionary = AbilityRulesScript.apply_ability(state, hero_id, "e_t", ink)
	assert_true(bool(res.get("ok", false)), "skill cast ok")
	assert_eq(int(res.get("damage", -1)), 0, "skill damage 0 on dodge")
	assert_eq(target.hp, 40, "target hp unchanged")
	assert_eq(state.get_player("player").gold, 98, "gold still spent")
	assert_true(hero.has_acted_this_turn, "action still consumed")
	assert_true((res.get("counterattack_events", []) as Array).is_empty(), "no counterattack")
	assert_eq(state.dodge_events.size(), 1, "one dodge event")
	var dodge_event: Dictionary = state.dodge_events[0]
	_assert_dodge_event(dodge_event)
	assert_eq(str(dodge_event.get("source_kind", "")), "skill", "source_kind skill")
	assert_eq(str(dodge_event.get("source_id", "")), hero_id, "source is caster hero")
	assert_eq(str(dodge_event.get("unit_id", "")), "e_t", "unit_id is target")
	# 圣盾优先：不掷闪避、破盾。
	hero.begin_turn()
	KeywordRulesScript.add_keyword(target, "divine_shield", 1)
	var res_shield: Dictionary = AbilityRulesScript.apply_ability(state, hero_id, "e_t", ink)
	assert_true(bool(res_shield.get("ok", false)), "skill cast ok with shield")
	assert_false(target.has_trait("divine_shield"), "divine shield broken by skill")
	assert_eq(state.dodge_events.size(), 1, "no new dodge event when shield absorbs")
	assert_eq(target.hp, 40, "shield absorbed all damage")


func test_thorns_damage_can_be_dodged() -> void:
	var state = _state()
	var defender = _add_unit(state, "enemy", "e_thorns", Vector2i(4, 3), 40, 2, 1,
		["thorns"], {"thorns": 5})
	var attacker = _add_unit(state, "player", "p_a", Vector2i(4, 4), 40, 10, 1,
		[], {"dodge": DODGE_100, "counterattack": 1})
	var res: Dictionary = AttackRulesScript.apply_attack(state, "p_a", "e_thorns")
	assert_true(bool(res.get("ok", false)), "attack ok")
	assert_eq(defender.hp, 30, "defender took 10")
	assert_eq(attacker.hp, 40, "attacker dodged thorns")
	assert_eq(int(res.get("reflected", -1)), 0, "thorns reflected 0")
	assert_eq(state.thorns_events.size(), 1, "public thorns batch still recorded")
	var thorns_event: Dictionary = state.thorns_events[0]
	assert_eq(thorns_event.size(), 8, "public thorns event keeps 8 fields")
	assert_eq(int(thorns_event.get("hp_lost", -1)), 0, "thorns hp_lost 0")
	assert_eq(int(thorns_event.get("damage", -1)), 0, "thorns damage 0")
	assert_true(state.counterattack_events.is_empty(), "no counterattack from dodged thorns")
	var dodge_event: Dictionary = state.dodge_events[0]
	assert_eq(str(dodge_event.get("source_kind", "")), "thorns", "source_kind thorns")
	assert_eq(str(dodge_event.get("unit_id", "")), "p_a", "dodger is attacker")
	assert_eq(str(dodge_event.get("source_id", "")), "e_thorns", "source is thorns owner")


func test_counterattack_damage_can_be_dodged() -> void:
	var state = _state()
	var victim = _add_unit(state, "enemy", "e_bao", Vector2i(4, 3), 40, 2, 2,
		["counterattack"], {})
	var attacker = _add_unit(state, "player", "p_x", Vector2i(4, 4), 40, 10, 1,
		[], {"dodge": DODGE_100})
	var res: Dictionary = AttackRulesScript.apply_attack(state, "p_x", "e_bao")
	assert_true(bool(res.get("ok", false)), "attack ok")
	assert_eq(victim.hp, 30, "victim took 10")
	assert_eq(attacker.hp, 40, "attacker dodged the counterattack")
	assert_eq(state.counterattack_events.size(), 1, "counterattack event still written")
	var ca: Dictionary = state.counterattack_events[0]
	assert_eq(ca.size(), 12, "counterattack keeps 12 fields")
	assert_eq(int(ca.get("damage", -1)), 0, "counterattack damage 0")
	assert_eq(int(ca.get("hp_lost", -1)), 0, "counterattack hp_lost 0")
	assert_false(bool(ca.get("blocked", true)), "counterattack blocked false")
	var dodge_event: Dictionary = state.dodge_events[0]
	assert_eq(str(dodge_event.get("source_kind", "")), "counterattack", "kind counterattack")
	assert_eq(str(dodge_event.get("unit_id", "")), "p_x", "dodger is original attacker")
	assert_eq(str(dodge_event.get("source_id", "")), "e_bao", "source is counterattacker")


func test_shenwai_auto_attack_can_be_dodged() -> void:
	var state = _state()
	var target = _add_unit(state, "player", "p_x", Vector2i(4, 4), 40, 3, 1,
		[], {"dodge": DODGE_100})
	var clone = _add_unit(state, "enemy", "e_clone", Vector2i(4, 3), 5, 4, 1,
		[], {}, [])
	clone.shenwai_caster_id = "e_monkey"
	var batch: Array = []
	var event: Dictionary = ShenwaiRulesScript._resolve_attack(
		state, clone, target, Vector2i(4, 4), batch, {}
	)
	assert_false(event.is_empty(), "clone attack event returned")
	assert_eq(target.hp, 40, "target dodged clone auto attack")
	assert_true(batch.is_empty(), "no thorns batch")
	assert_eq(state.dodge_events.size(), 1, "one dodge event")
	var dodge_event: Dictionary = state.dodge_events[0]
	assert_eq(str(dodge_event.get("source_id", "")), "e_clone", "source is clone id")
	assert_eq(str(dodge_event.get("source_kind", "")), "attack", "clone dodge kind attack")


func test_same_side_damage_never_rolls_dodge() -> void:
	var state = _state()
	var target = _add_unit(state, "player", "p_t", Vector2i(4, 3), 40, 5, 1,
		[], {"dodge": DODGE_100})
	var source = _add_unit(state, "player", "p_s", Vector2i(4, 4), 40, 10)
	var res: Dictionary = CombatResolutionScript.resolve_basic_attack(state, source, target, 6)
	assert_false(bool(res.get("dodged", false)), "same side cannot dodge")
	assert_eq(int(res.get("damage", -1)), 6, "full damage applied")
	assert_eq(state.dodge_events.size(), 0, "no dodge event")


func test_event_seq_and_start_match_clears_state() -> void:
	var state = _state()
	var target = _add_unit(state, "enemy", "e_t", Vector2i(4, 3), 40, 5, 1,
		[], {"dodge": DODGE_100})
	var attacker = _add_unit(state, "player", "p_a", Vector2i(4, 4), 40, 10)
	assert_true(DodgeRulesScript.roll(state, target, attacker, "attack", BattleRNGScript.new(3)))
	assert_true(DodgeRulesScript.roll(state, target, attacker, "skill", BattleRNGScript.new(4)))
	assert_eq(state.dodge_events.size(), 2, "two accumulated events")
	assert_eq(int(state.dodge_seq), 2, "seq == size")
	for event in state.dodge_events:
		_assert_dodge_event(event)
	assert_eq(str((state.dodge_events[1] as Dictionary).get("source_kind", "")), "skill", "second kind")
	DodgeRulesScript.rng_for(state)
	assert_true(state.has_meta(DodgeRulesScript.RNG_META), "rng cached before reset")
	MatchFlowScript.start_match(state)
	assert_eq(state.dodge_events.size(), 0, "start_match clears events")
	assert_eq(int(state.dodge_seq), 0, "start_match resets seq")
	assert_false(state.has_meta(DodgeRulesScript.RNG_META), "start_match resets dodge rng")
	assert_eq(state.get_meta(DodgeRulesScript.EVENTS_META, ["x"]), [], "meta events cleared too")
