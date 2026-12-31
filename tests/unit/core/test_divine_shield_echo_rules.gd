extends "res://tests/test_case.gd"

## 峰哥 `feng_ge` + 被动「援盾」`feng_ge_yundun` 核心规则测试（2026-12-31 用户确认 F1–F20）。
## 覆盖：数据 / 自带盾 / 友方普通与英雄破盾 / 自己与敌方不触发 / 已有盾不刷新 /
## 护罩与闪避不触发 / 非伤害自伤不触发 / 破盾早退链 / 多峰哥 entry_seq 顺序 /
## 七十二变 / 身外化身分身 / 异常状态不影响 / 事件 8 字段与 seq==size / start_match 清空 /
## ConfigDB 正反例。

const MatchStateScript := preload("res://core/model/match_state.gd")
const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const AttackRulesScript := preload("res://core/rules/attack_rules.gd")
const CombatResolutionScript := preload("res://core/rules/combat_resolution.gd")
const AbilityRulesScript := preload("res://core/rules/ability_rules.gd")
const UnitDamageScript := preload("res://core/rules/unit_damage.gd")
const KeywordRulesScript := preload("res://core/rules/keyword_rules.gd")
const DivineShieldEchoRulesScript := preload("res://core/rules/divine_shield_echo_rules.gd")
const ProtectionShieldRulesScript := preload("res://core/rules/protection_shield_rules.gd")
const CoinFlipRulesScript := preload("res://core/rules/coin_flip_rules.gd")
const QishierRulesScript := preload("res://core/rules/qishier_rules.gd")
const ConfigScript := preload("res://autoload/config_db.gd")

const STAR_SCALING := {"hp": [1.0, 2.0, 4.0], "atk": [1.0, 2.0, 4.0]}
const ECHO_ID := "feng_ge_yundun"
const ECHO_EFFECT := "gain_keyword_on_ally_keyword_lost"
const OUT_ID := "luan_shen_yishi_jiluan"
const IN_ID := "luan_shen_yiluan_jishi"
const QISHIER_ID := "monkey_enhance_qishier"
const HERO_SKILL_ID := "hero_jade_sovereign_skill"


func _hero_def() -> Dictionary:
	return {
		"is_hero": true,
		"rarity": 0,
		"attack_pattern": "any",
		"move_pattern": "any",
		"abilities": ["basic_attack"],
		"stats": {"hp": 30, "atk": 10, "mov": 1, "rng": 1},
	}


func _state():
	var state = MatchStateScript.new()
	assert_true(state.setup(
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
			"hero_start": {"player": {"col": 3, "row": 7}, "enemy": {"col": 4, "row": 0}},
		}
	), "state setup")
	MatchFlowScript.start_match(state)
	state.get_player("player").gold = 100
	MatchFlowScript.begin_turn(state, {}, _abilities())
	return state


func _abilities() -> Dictionary:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	var result: Dictionary = {}
	for id in [ECHO_ID, OUT_ID, IN_ID, QISHIER_ID, HERO_SKILL_ID]:
		result[id] = (db.abilities.get(id, {}) as Dictionary).duplicate(true)
	db.free()
	return result


func _feng_def() -> Dictionary:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads for feng_ge data")
	var piece: Dictionary = (db.pieces.get("feng_ge", {}) as Dictionary).duplicate(true)
	db.free()
	return piece


func _add_feng(state, side: String, id: String, cell: Vector2i, star := 1):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(id, "feng_ge", _feng_def(), side, cell, star)
	unit.entry_seq = state.next_entry_seq()
	state.get_player(side).add_unit(unit)
	assert_true(state.board.place(id, cell), "place feng " + id)
	return unit


func _add_unit(
	state, side: String, id: String, cell: Vector2i,
	hp := 200, atk := 6, rarity := 1, star := 1,
	traits: Array = [], abilities: Array = []
):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(id, "test_piece", {
		"is_hero": false,
		"rarity": rarity,
		"attack_pattern": "any",
		"move_pattern": "any",
		"abilities": abilities if not abilities.is_empty() else ["basic_attack"],
		"traits": traits,
		"stats": {"hp": hp, "atk": atk, "mov": 2, "rng": 1},
	}, side, cell, star)
	unit.entry_seq = state.next_entry_seq()
	state.get_player(side).add_unit(unit)
	assert_true(state.board.place(id, cell), "place " + id)
	return unit


func _echo_events(state) -> Array:
	return state.divine_shield_events


func test_data_contract_and_pool() -> void:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	var piece: Dictionary = db.get_piece("feng_ge")
	assert_eq(str(piece.get("faction", "")), "juan_wang", "feng_ge faction")
	assert_eq(int(piece.get("rarity", 0)), 3, "feng_ge rarity")
	assert_eq(int(piece.get("cost", 0)), 3, "feng_ge cost")
	var stats: Dictionary = piece.get("stats", {})
	assert_eq(int(stats.get("hp", 0)), 8, "hp")
	assert_eq(int(stats.get("atk", 0)), 16, "atk")
	assert_eq(int(stats.get("mov", 0)), 3, "mov")
	assert_eq(int(stats.get("rng", 0)), 2, "rng")
	assert_false(piece.has("stats_by_star"), "uses global x2/x4 scaling")
	assert_eq(str(piece.get("attack_pattern", "")), "any", "2C attack")
	assert_eq(str(piece.get("move_pattern", "")), "orthogonal", "3M move")
	assert_eq((piece.get("traits", []) as Array), ["divine_shield"], "own divine_shield")
	assert_eq(
		(piece.get("abilities", []) as Array),
		["basic_attack", ECHO_ID],
		"abilities list"
	)
	assert_eq(str(piece.get("visual", {}).get("motif", "")), "peak", "visual motif")
	var ability: Dictionary = db.get_ability(ECHO_ID)
	assert_eq(str(ability.get("type", "")), "passive", "echo passive")
	assert_eq(
		str(ability.get("trigger", "")),
		"on_ally_divine_shield_lost",
		"echo trigger"
	)
	var effects: Array = ability.get("effects", [])
	assert_eq(effects.size(), 1, "one effect")
	var effect: Dictionary = effects[0]
	assert_eq(str(effect.get("type", "")), ECHO_EFFECT, "effect type")
	assert_eq(str(effect.get("keyword", "")), "divine_shield", "keyword")
	assert_eq(int(effect.get("amount", 0)), 1, "amount 1")
	assert_true(bool(effect.get("exclude_self", false)), "exclude_self")
	assert_eq(str(effect.get("side", "")), "ally", "side ally")
	assert_eq(str(effect.get("location", "")), "board", "location board")
	assert_true(bool(effect.get("include_hero", false)), "include_hero")
	var pool: Dictionary = db.shop_pools.get("standard_pool", {})
	var found := false
	for entry in pool.get("entries", []):
		if str((entry as Dictionary).get("piece_id", "")) == "feng_ge":
			found = true
	assert_true(found, "feng_ge in standard_pool")
	assert_eq(int((pool.get("copies_by_rarity", {}) as Dictionary).get("3", 0)), 16, "16 copies")
	db.free()


func test_own_shield_opens_and_self_break_does_not_echo() -> void:
	var state = _state()
	var abilities := _abilities()
	var feng = _add_feng(state, "player", "p_feng", Vector2i(2, 6))
	assert_true(KeywordRulesScript.has_divine_shield(feng), "starts with divine_shield")
	var hit: Dictionary = UnitDamageScript.apply(feng, 5, state, abilities)
	assert_true(bool(hit.get("shield_broken", false)), "own shield breaks")
	assert_eq(int(hit.get("hp_lost", 0)), 0, "hp unchanged")
	assert_eq(hit.get("echo_events", []).size(), 0, "self break excluded")
	assert_eq(_echo_events(state).size(), 0, "no public echo event")
	var follow: Dictionary = UnitDamageScript.apply(feng, 5, state, abilities)
	assert_eq(int(follow.get("hp_lost", 0)), 5, "next hit removes 5 hp")
	assert_eq(_echo_events(state).size(), 0, "no echo on hp loss")


func test_ally_normal_break_grants_divine_shield() -> void:
	var state = _state()
	var abilities := _abilities()
	var feng = _add_feng(state, "player", "p_feng", Vector2i(2, 6))
	assert_true(KeywordRulesScript.break_divine_shield(feng), "clear feng starting shield")
	var ally = _add_unit(state, "player", "p_ally", Vector2i(4, 6), 30, 3)
	KeywordRulesScript.add_keyword(ally, "divine_shield", 1)
	var hit: Dictionary = UnitDamageScript.apply(ally, 7, state, abilities)
	assert_true(bool(hit.get("shield_broken", false)), "ally shield broken")
	assert_eq(int(hit.get("hp_lost", 0)), 0, "ally hp untouched")
	assert_true(KeywordRulesScript.has_divine_shield(feng), "feng gained shield")
	assert_eq(DivineShieldEchoRulesScript.recorded_seq(state), 1, "seq == 1")
	var events := _echo_events(state)
	assert_eq(events.size(), 1, "one public event")
	var event: Dictionary = events[0]
	assert_eq(event.size(), DivineShieldEchoRulesScript.EVENT_FIELDS.size(), "8 fields")
	for field in DivineShieldEchoRulesScript.EVENT_FIELDS:
		assert_true(event.has(field), "event has " + field)
	assert_eq(str(event.get("type", "")), "divine_shield_echo", "event type")
	assert_eq(str(event.get("caster_id", "")), "p_feng", "caster_id")
	assert_eq(str(event.get("caster_side", "")), "player", "caster_side")
	assert_eq(str(event.get("broken_unit_id", "")), "p_ally", "broken_unit_id")
	assert_eq(str(event.get("broken_side", "")), "player", "broken_side")
	assert_eq(event.get("broken_cell", {}), {"col": 4, "row": 6}, "broken_cell")
	assert_eq(event.get("caster_cell", {}), {"col": 2, "row": 6}, "caster_cell")
	assert_eq(str(event.get("ability_id", "")), ECHO_ID, "ability_id")


func test_ally_hero_break_grants_divine_shield() -> void:
	var state = _state()
	var abilities := _abilities()
	var feng = _add_feng(state, "player", "p_feng", Vector2i(2, 6))
	assert_true(KeywordRulesScript.break_divine_shield(feng), "clear feng starting shield")
	var hero = state.get_hero("player")
	KeywordRulesScript.add_keyword(hero, "divine_shield", 1)
	var hit: Dictionary = UnitDamageScript.apply(hero, 4, state, abilities)
	assert_true(bool(hit.get("shield_broken", false)), "hero shield broken")
	assert_true(KeywordRulesScript.has_divine_shield(feng), "feng gains shield from hero break")
	assert_eq(_echo_events(state).size(), 1, "one echo event")


func test_enemy_break_ignored() -> void:
	var state = _state()
	var abilities := _abilities()
	var feng = _add_feng(state, "player", "p_feng", Vector2i(2, 6))
	KeywordRulesScript.add_keyword(feng, "divine_shield", 1)
	var enemy = _add_unit(state, "enemy", "e_ally", Vector2i(2, 1), 30, 3)
	KeywordRulesScript.add_keyword(enemy, "divine_shield", 1)
	UnitDamageScript.apply(enemy, 7, state, abilities)
	assert_eq(_echo_events(state).size(), 0, "enemy break does not trigger player feng")
	assert_true(KeywordRulesScript.has_divine_shield(feng), "feng shield untouched")


func test_existing_shield_no_event_no_refresh() -> void:
	var state = _state()
	var abilities := _abilities()
	var feng = _add_feng(state, "player", "p_feng", Vector2i(2, 6))
	assert_true(KeywordRulesScript.has_divine_shield(feng), "feng has starting shield")
	var ally = _add_unit(state, "player", "p_ally", Vector2i(4, 6), 30, 3)
	KeywordRulesScript.add_keyword(ally, "divine_shield", 1)
	UnitDamageScript.apply(ally, 4, state, abilities)
	assert_eq(_echo_events(state).size(), 0, "no event when caster already shielded")
	assert_true(KeywordRulesScript.has_divine_shield(feng), "still shielded")
	# 原有盾仍只有一层：一次后续伤害即破，且破自身仍不触发援盾。
	var hit: Dictionary = UnitDamageScript.apply(feng, 4, state, abilities)
	assert_true(bool(hit.get("shield_broken", false)), "single shield layer breaks")
	assert_eq(_echo_events(state).size(), 0, "no echo")


func test_protection_shield_and_dodge_do_not_trigger() -> void:
	var state = _state()
	var abilities := _abilities()
	var feng = _add_feng(state, "player", "p_feng", Vector2i(2, 6))
	assert_true(KeywordRulesScript.break_divine_shield(feng), "clear feng starting shield")
	var ally = _add_unit(state, "player", "p_ally", Vector2i(4, 6), 30, 3, 1, 1, ["dodge"])
	KeywordRulesScript.add_keyword(ally, "divine_shield", 1)
	ally.set_keyword("dodge", 100)
	ally.add_timed_effect(
		ProtectionShieldRulesScript.EFFECT_KIND, "player", 5,
		{"immune_to_damage": true, "nullifies_taunt": true}
	)
	var attacker = _add_unit(state, "enemy", "e_atk", Vector2i(4, 5), 30, 3)
	state.active_side = "enemy"
	var immune_hit: Dictionary = UnitDamageScript.apply(ally, 7, state, abilities)
	assert_true(bool(immune_hit.get("immune", false)), "protection shield grants immunity")
	assert_true(KeywordRulesScript.has_divine_shield(ally), "shield not consumed")
	assert_eq(_echo_events(state).size(), 0, "no echo on immunity")
	assert_false(KeywordRulesScript.has_divine_shield(feng), "feng not shielded")
	# 移除护罩与圣盾后闪避 100% 成功，伤害实例完全无效，同样不触发援盾。
	ally.timed_effects.clear()
	KeywordRulesScript.break_divine_shield(ally)
	var res := AttackRulesScript.apply_attack(
		state, "e_atk", "p_ally", {}, abilities, null, Vector2i(-1, -1), null
	)
	assert_true(bool(res.get("dodged", false)), "dodge succeeds: %s" % str(res))
	assert_eq(int(res.get("damage", -1)), 0, "no hp lost on dodge")
	assert_eq(_echo_events(state).size(), 0, "no echo on dodge")
	assert_false(KeywordRulesScript.has_divine_shield(feng), "feng still not shielded")
	assert_true(attacker != null, "attacker exists")


func test_non_damage_self_harm_and_add_keyword_do_not_trigger() -> void:
	var state = _state()
	var abilities := _abilities()
	var feng = _add_feng(state, "player", "p_feng", Vector2i(2, 6))
	assert_true(KeywordRulesScript.break_divine_shield(feng), "clear feng starting shield")
	var ally = _add_unit(state, "player", "p_ally", Vector2i(4, 6), 30, 3)
	KeywordRulesScript.add_keyword(ally, "divine_shield", 1)
	# 胖子「减肥」式生命值消耗：直接扣 hp，不经过 UnitDamage.apply / break_divine_shield。
	ally.hp -= 3
	KeywordRulesScript.add_keyword(ally, "divine_shield", 1)
	assert_eq(_echo_events(state).size(), 0, "no echo from non-damage hp loss or shield refresh")
	assert_false(KeywordRulesScript.has_divine_shield(feng), "feng not shielded")


func test_break_early_exit_skips_every_downstream_pipeline() -> void:
	var state = _state()
	var abilities := _abilities()
	var feng = _add_feng(state, "player", "p_feng", Vector2i(2, 6))
	assert_true(KeywordRulesScript.break_divine_shield(feng), "clear feng starting shield")
	var ally = _add_unit(
		state, "player", "p_guard", Vector2i(4, 6), 30, 4,
		3, 1, ["thorns", "damage_cut", "counterattack", "dodge"]
	)
	ally.set_keyword("thorns", 5)
	ally.set_keyword("damage_cut", 4)
	ally.set_keyword("dodge", 100)
	KeywordRulesScript.add_keyword(ally, "divine_shield", 1)
	var attacker = _add_unit(
		state, "enemy", "e_luan", Vector2i(4, 5), 40, 6,
		3, 1, ["lifesteal"], ["basic_attack", OUT_ID, IN_ID]
	)
	state.active_side = "enemy"
	var hp_before = attacker.hp
	var res: Dictionary = AttackRulesScript.apply_attack(
		state, "e_luan", "p_guard", {}, abilities, CoinFlipRulesScript.rng_for(state),
		Vector2i(-1, -1), null
	)
	assert_true(bool(res.get("blocked", false)), "shield blocks the hit")
	assert_false(bool(res.get("dodged", false)), "no dodge roll")
	assert_eq(attacker.hp, hp_before, "no thorns damage / lifesteal heal")
	assert_eq(state.coinflip_events.size(), 0, "no coin flip on shield break")
	assert_eq(state.counterattack_events.size(), 0, "no counterattack on shield break")
	assert_eq(state.thorns_seq, 0, "no thorns event on shield break")
	assert_eq(state.dodge_events.size(), 0, "no dodge event on shield break")
	assert_eq(int(res.get("damage", -1)), 0, "no hp lost")
	assert_true(KeywordRulesScript.has_divine_shield(feng), "feng still gains shield")
	assert_eq(_echo_events(state).size(), 1, "echo recorded")


func test_multiple_feng_ge_follow_entry_seq_and_order_sensitivity() -> void:
	var state = _state()
	var abilities := _abilities()
	# 先入场 p_feng_a，再入场 p_feng_b；清掉各自开局自带盾以便观察援盾。
	var feng_a = _add_feng(state, "player", "p_feng_a", Vector2i(1, 6))
	var feng_b = _add_feng(state, "player", "p_feng_b", Vector2i(2, 6))
	KeywordRulesScript.break_divine_shield(feng_a)
	KeywordRulesScript.break_divine_shield(feng_b)
	var ally = _add_unit(state, "player", "p_ally", Vector2i(4, 6), 30, 3)
	KeywordRulesScript.add_keyword(ally, "divine_shield", 1)
	UnitDamageScript.apply(ally, 3, state, abilities)
	var events := _echo_events(state)
	assert_eq(events.size(), 2, "both feng gain shield")
	assert_eq(str(events[0].get("caster_id", "")), "p_feng_a", "entry_seq order first")
	assert_eq(str(events[1].get("caster_id", "")), "p_feng_b", "entry_seq order second")
	# 破 B 的盾：A 已有盾，B 自己被排除 → 无新事件。
	UnitDamageScript.apply(feng_b, 3, state, abilities)
	assert_eq(_echo_events(state).size(), 2, "no event while A still shielded")
	# 再破 A 的盾：B 无盾 → 获盾，事件 caster=B / broken=A。
	UnitDamageScript.apply(feng_a, 3, state, abilities)
	assert_true(KeywordRulesScript.has_divine_shield(feng_b), "B gains from A's break")
	var events2 := _echo_events(state)
	assert_eq(events2.size(), 3, "third event recorded")
	assert_eq(str(events2[2].get("caster_id", "")), "p_feng_b", "B is caster")
	assert_eq(str(events2[2].get("broken_unit_id", "")), "p_feng_a", "A is broken")
	# 反向顺序（先破 A 再破 B）的公开事件次序不同，证明同批逐个触发且顺序敏感。
	var reversed_state = _state()
	var reversed_a = _add_feng(reversed_state, "player", "p_feng_a", Vector2i(1, 6))
	var reversed_b = _add_feng(reversed_state, "player", "p_feng_b", Vector2i(2, 6))
	KeywordRulesScript.break_divine_shield(reversed_a)
	KeywordRulesScript.break_divine_shield(reversed_b)
	var rev_ally = _add_unit(reversed_state, "player", "p_ally", Vector2i(4, 6), 30, 3)
	KeywordRulesScript.add_keyword(rev_ally, "divine_shield", 1)
	UnitDamageScript.apply(rev_ally, 3, reversed_state, abilities)
	UnitDamageScript.apply(reversed_a, 3, reversed_state, abilities)
	UnitDamageScript.apply(reversed_b, 3, reversed_state, abilities)
	var rev_events := _echo_events(reversed_state)
	assert_eq(rev_events.size(), 3, "three events in reversed break order")
	assert_eq(str(rev_events[2].get("caster_id", "")), "p_feng_a", "reversed caster A")
	assert_eq(str(rev_events[2].get("broken_unit_id", "")), "p_feng_b", "reversed broken B")


func test_qishier_copy_triggers_and_transformed_feng_ge_does_not() -> void:
	var state = _state()
	var abilities := _abilities()
	var monkey = _add_unit(
		state, "player", "p_monkey", Vector2i(1, 6), 30, 5,
		1, 1, ["first_strike"], ["basic_attack", QISHIER_ID]
	)
	monkey.enhancements.append(QISHIER_ID)
	var feng = _add_feng(state, "player", "p_feng", Vector2i(2, 6))
	var ally = _add_unit(state, "player", "p_ally", Vector2i(4, 6), 30, 3)
	KeywordRulesScript.add_keyword(ally, "divine_shield", 1)
	var cast := QishierRulesScript.apply(state, "p_monkey", "p_feng", abilities[QISHIER_ID])
	assert_true(bool(cast.get("ok", false)), "monkey transforms into feng_ge")
	KeywordRulesScript.break_divine_shield(state.find_unit("p_monkey"))
	UnitDamageScript.apply(ally, 3, state, abilities)
	assert_eq(_echo_events(state).size(), 1, "copy triggers echo")
	assert_eq(str(_echo_events(state)[0].get("caster_id", "")), "p_monkey", "caster is copy")
	# 第二个场景：峰哥自己变身成普通棋子，失去援盾被动。
	var state2 = _state()
	var feng2 = _add_feng(state2, "player", "p_feng", Vector2i(2, 6))
	feng2.enhancements.append(QISHIER_ID)
	var plain = _add_unit(state2, "enemy", "e_plain", Vector2i(2, 1), 30, 3)
	var ally2 = _add_unit(state2, "player", "p_ally", Vector2i(4, 6), 30, 3)
	KeywordRulesScript.add_keyword(ally2, "divine_shield", 1)
	var cast2 := QishierRulesScript.apply(
		state2, "p_feng", "e_plain", abilities[QISHIER_ID]
	)
	assert_true(bool(cast2.get("ok", false)), "feng transforms into plain piece")
	UnitDamageScript.apply(ally2, 3, state2, abilities)
	assert_eq(_echo_events(state2).size(), 0, "transformed feng loses echo passive")
	assert_true(feng2 != null and plain != null, "units exist")


func test_shenwai_clone_does_not_trigger() -> void:
	var state = _state()
	var abilities := _abilities()
	var clone = _add_unit(state, "player", "p_clone", Vector2i(1, 6), 10, 5)
	var feng = _add_feng(state, "player", "p_feng", Vector2i(2, 6))
	KeywordRulesScript.break_divine_shield(feng)
	var ally = _add_unit(state, "player", "p_ally", Vector2i(4, 6), 30, 3)
	KeywordRulesScript.add_keyword(ally, "divine_shield", 1)
	UnitDamageScript.apply(ally, 3, state, abilities)
	var events := _echo_events(state)
	assert_eq(events.size(), 1, "only feng triggers")
	assert_eq(str(events[0].get("caster_id", "")), "p_feng", "clone has no abilities")
	assert_false(KeywordRulesScript.has_divine_shield(clone), "clone not shielded")


func test_statuses_and_action_flags_do_not_block_passive() -> void:
	var state = _state()
	var abilities := _abilities()
	var feng = _add_feng(state, "player", "p_feng", Vector2i(2, 6))
	KeywordRulesScript.break_divine_shield(feng)
	KeywordRulesScript.mark_summoned(feng)
	feng.add_timed_effect("stealth", "player", 3)
	feng.add_timed_effect("immobilize", "player", 1)
	feng.add_timed_effect(
		ProtectionShieldRulesScript.EFFECT_KIND, "player", 5,
		{"immune_to_damage": true, "nullifies_taunt": true}
	)
	feng.has_acted_this_turn = true
	feng.moved_this_turn = true
	feng.mark_action_skill_used()
	var ally = _add_unit(state, "player", "p_ally", Vector2i(4, 6), 30, 3)
	KeywordRulesScript.add_keyword(ally, "divine_shield", 1)
	UnitDamageScript.apply(ally, 3, state, abilities)
	assert_eq(_echo_events(state).size(), 1, "passive ignores statuses / action flags")
	assert_true(KeywordRulesScript.has_divine_shield(feng), "feng shielded")


func test_skill_break_also_triggers_echo() -> void:
	var state = _state()
	var abilities := _abilities()
	var feng = _add_feng(state, "player", "p_feng", Vector2i(2, 6))
	KeywordRulesScript.break_divine_shield(feng)
	var ally = _add_unit(state, "player", "p_ally", Vector2i(4, 6), 30, 3, 1, 1, ["dodge"])
	ally.set_keyword("dodge", 0)
	KeywordRulesScript.add_keyword(ally, "divine_shield", 1)
	# 玉鸣英雄技能命中友方（迷途重定向或测试直调 _apply_skill_damage 均可）；
	# 这里直接经 AbilityRules._apply_skill_damage 验证技能管线透传 state / abilities。
	var hit = AbilityRulesScript._apply_skill_damage(state, ally, state.get_hero("player"), 3, abilities)
	assert_true(bool(hit.get("shield_broken", false)), "skill breaks shield")
	assert_true(KeywordRulesScript.has_divine_shield(feng), "feng gains shield from skill break")
	assert_eq(_echo_events(state).size(), 1, "one echo event")
	assert_eq(DivineShieldEchoRulesScript.recorded_seq(state), 1, "seq == size")


func test_event_cap_and_start_match_clear() -> void:
	var state = _state()
	var batch: Array = []
	for i in range(DivineShieldEchoRulesScript.EVENTS_MAX + 12):
		batch.append({
			"type": "divine_shield_echo", "caster_id": "p_feng", "caster_side": "player",
			"broken_unit_id": "p_ally", "broken_side": "player",
			"broken_cell": {"col": 4, "row": 6}, "caster_cell": {"col": 2, "row": 6},
			"ability_id": ECHO_ID,
		})
	DivineShieldEchoRulesScript.record_events(state, batch)
	assert_eq(
		_echo_events(state).size(),
		DivineShieldEchoRulesScript.EVENTS_MAX,
		"capped at 4096"
	)
	assert_eq(
		DivineShieldEchoRulesScript.recorded_seq(state),
		_echo_events(state).size(),
		"seq == size after cap"
	)
	MatchFlowScript.start_match(state)
	assert_eq(_echo_events(state).size(), 0, "start_match clears events")
	assert_eq(DivineShieldEchoRulesScript.recorded_seq(state), 0, "start_match clears seq")
	assert_eq(state.get_meta("divine_shield_events", []), [], "meta cleared")
	assert_eq(int(state.get_meta("divine_shield_seq", -1)), 0, "meta seq cleared")


func test_configdb_validation_positive_and_negative() -> void:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	var good: Dictionary = db.get_ability(ECHO_ID)
	db._validate_divine_shield_echo_effects(good, "good_real")
	assert_eq(db.errors.size(), 0, "real feng_ge_yundun passes")
	var base_effect: Dictionary = (good.get("effects", []) as Array)[0]
	db.free()
	var ok = ConfigScript.new()
	ok._validate_divine_shield_echo_effects({
		"type": "passive", "trigger": "on_ally_divine_shield_lost",
		"effects": [base_effect],
	}, "minimal_ok")
	assert_eq(ok.errors.size(), 0, "minimal valid case passes")
	ok.free()
	for case in [
		{"type": "active", "trigger": "on_ally_divine_shield_lost", "effects": [base_effect]},
		{"type": "passive", "trigger": "on_turn_end", "effects": [base_effect]},
		{"type": "passive", "effects": [base_effect]},
		{"type": "passive", "trigger": "on_ally_divine_shield_lost", "effects": []},
		{"type": "passive", "trigger": "on_ally_divine_shield_lost",
			"effects": [base_effect, base_effect]},
	]:
		var bad = ConfigScript.new()
		bad._validate_divine_shield_echo_effects(case, "bad_shape")
		assert_gt(float(bad.errors.size()), 0.0, "invalid ability shape rejected: %s" % str(case))
		bad.free()
	var mutations: Array[Dictionary] = [
		{"keyword": "taunt"},
		{"keyword": 7},
		{"amount": 0},
		{"amount": 100},
		{"amount": 1.5},
		{"amount": "1"},
		{"exclude_self": "true"},
		{"include_hero": 0},
		{"side": "enemy"},
		{"location": "bench"},
	]
	for mutation in mutations:
		var effect: Dictionary = base_effect.duplicate(true)
		for key in mutation:
			effect[key] = mutation[key]
		var bad = ConfigScript.new()
		bad._validate_divine_shield_echo_effects({
			"type": "passive", "trigger": "on_ally_divine_shield_lost",
			"effects": [effect],
		}, "bad_effect")
		assert_gt(float(bad.errors.size()), 0.0, "invalid effect rejected: %s" % str(mutation))
		bad.free()


func test_meta_only_stub_state_fallback() -> void:
	var stub = RefCounted.new()
	var event := DivineShieldEchoRulesScript.build_event(
		{"battle_unit_id": "p_feng", "side": "player", "pos": Vector2i(2, 6)},
		{"battle_unit_id": "p_ally", "side": "player", "pos": Vector2i(4, 6)},
		ECHO_ID
	)
	DivineShieldEchoRulesScript.record_events(stub, [event])
	assert_eq(DivineShieldEchoRulesScript.recorded_events(stub).size(), 1, "meta fallback read")
	assert_eq(DivineShieldEchoRulesScript.recorded_seq(stub), 1, "meta fallback seq")
	DivineShieldEchoRulesScript.clear_events(stub)
	assert_eq(DivineShieldEchoRulesScript.recorded_events(stub).size(), 0, "meta cleared")
	assert_eq(DivineShieldEchoRulesScript.recorded_seq(stub), 0, "meta seq cleared")
	assert_eq(event.size(), DivineShieldEchoRulesScript.EVENT_FIELDS.size(), "event has 8 fields")


## 跨入口补测：不同破盾来源统一走 UnitDamage.apply(state, abilities)，不新增旁路逻辑。
func test_windfury_two_hits_trigger_echo_in_order() -> void:
	var state = _state()
	var abilities := _abilities()
	var feng_a = _add_feng(state, "player", "p_feng_a", Vector2i(2, 6))
	var feng_b = _add_feng(state, "player", "p_feng_b", Vector2i(4, 6))
	KeywordRulesScript.break_divine_shield(feng_a)
	KeywordRulesScript.break_divine_shield(feng_b)
	var ally = _add_unit(state, "player", "p_ally", Vector2i(3, 6), 30, 3)
	KeywordRulesScript.add_keyword(ally, "divine_shield", 1)
	var attacker = _add_unit(
		state, "enemy", "e_wind", Vector2i(3, 5), 40, 4,
		1, 1, ["windfury"]
	)
	state.active_side = "enemy"
	var first: Dictionary = AttackRulesScript.apply_attack(
		state, "e_wind", "p_ally", {}, abilities, null, Vector2i(-1, -1), null
	)
	assert_true(bool(first.get("ok", false)), "windfury first attack ok")
	assert_eq(_echo_events(state).size(), 2, "both feng gain shield on first break")
	# 第二击破 p_feng_a 的援盾：A 自己排除，B 因 A 失盾获盾（先清 B 上一击得来的盾）。
	KeywordRulesScript.break_divine_shield(feng_b)
	var second: Dictionary = AttackRulesScript.apply_attack(
		state, "e_wind", "p_feng_a", {}, abilities, null, Vector2i(-1, -1), null
	)
	assert_true(bool(second.get("ok", false)), "windfury second attack ok")
	assert_eq(attacker.attacks_made_this_turn, 2, "two attacks made")
	assert_eq(_echo_events(state).size(), 3, "third echo from second hit")
	var last: Dictionary = _echo_events(state)[2]
	assert_eq(str(last.get("caster_id", "")), "p_feng_b", "B gains from A's shield break")
	assert_eq(str(last.get("broken_unit_id", "")), "p_feng_a", "A is broken unit")
	assert_eq(DivineShieldEchoRulesScript.recorded_seq(state), 3, "seq == events size")


func test_thorns_and_counterattack_break_shield_through_echo() -> void:
	var state = _state()
	var abilities := _abilities()
	var enemy_feng = _add_feng(state, "enemy", "e_feng", Vector2i(2, 1))
	KeywordRulesScript.break_divine_shield(enemy_feng)
	var attacker = _add_unit(state, "enemy", "e_atk", Vector2i(4, 5), 40, 4)
	KeywordRulesScript.add_keyword(attacker, "divine_shield", 1)
	var defender = _add_unit(
		state, "player", "p_guard", Vector2i(4, 6), 40, 3,
		1, 1, ["thorns", "counterattack"]
	)
	defender.set_keyword("thorns", 4)
	state.active_side = "enemy"
	# 主伤害打掉 p_guard 血 → 荆棘反弹破 e_atk 圣盾（_apply_thorns_reflect 分支）→ e_feng 获盾。
	var res: Dictionary = AttackRulesScript.apply_attack(
		state, "e_atk", "p_guard", {}, abilities, null, Vector2i(-1, -1), null
	)
	assert_true(bool(res.get("ok", false)), "attack ok")
	assert_eq(_echo_events(state).size(), 1, "enemy feng gains shield from thorns break")
	var echo: Dictionary = _echo_events(state)[0]
	assert_eq(str(echo.get("caster_id", "")), "e_feng", "echo caster is enemy feng")
	assert_eq(str(echo.get("broken_unit_id", "")), "e_atk", "attacker shield broken by thorns")
	assert_eq(str(echo.get("caster_side", "")), "enemy", "caster_side enemy")
	var local_echoes: Array = []
	for raw in res.get("events", []):
		if typeof(raw) == TYPE_DICTIONARY \
			and str((raw as Dictionary).get("type", "")) == "divine_shield_echo":
			local_echoes.append(raw)
	assert_eq(local_echoes.size(), 1, "thorns branch mirrors echo into local events")
	assert_eq(DivineShieldEchoRulesScript.recorded_seq(state), 1, "no duplicate authoritative event")
	assert_true(KeywordRulesScript.has_divine_shield(enemy_feng), "enemy feng shielded")
	# 反击分支（嵌套 allow_counterattack=false）也透传 state/abilities：
	# e_atk 此刻已无盾，p_guard 拥有 counterattack，反击命中 e_atk 应正常掉血且不重复写援盾事件。
	var hp_before = attacker.hp
	var counter: Dictionary = CombatResolutionScript.try_counterattack(
		state, defender, attacker, "attack", abilities
	)
	assert_false(counter.is_empty(), "defender counterattacks attacker")
	assert_lt(float(attacker.hp), float(hp_before), "counterattack removes hp")
	assert_eq(_echo_events(state).size(), 1, "no extra echo without shield break")


func test_dinghai_true_damage_break_still_triggers_echo() -> void:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	var treasures: Dictionary = {
		"dinghai_shenzhen": (db.treasures.get("dinghai_shenzhen", {}) as Dictionary).duplicate(true)
	}
	db.free()
	var state = _state()
	var abilities := _abilities()
	var feng = _add_feng(state, "player", "p_feng", Vector2i(2, 6))
	KeywordRulesScript.break_divine_shield(feng)
	var ally = _add_unit(state, "player", "p_ally", Vector2i(4, 6), 30, 3)
	KeywordRulesScript.add_keyword(ally, "divine_shield", 1)
	var attacker = _add_unit(
		state, "enemy", "e_dinghai", Vector2i(4, 5), 40, 6,
		3, 1, [], ["basic_attack", OUT_ID, IN_ID]
	)
	attacker.equip_treasure("dinghai_shenzhen")
	state.active_side = "enemy"
	var res: Dictionary = AttackRulesScript.apply_attack(
		state, "e_dinghai", "p_ally", treasures, abilities,
		CoinFlipRulesScript.rng_for(state), Vector2i(-1, -1), null
	)
	assert_true(bool(res.get("true_damage", false)), "dinghai basic attack is true damage")
	assert_true(bool(res.get("blocked", false)), "true damage does not bypass divine shield")
	assert_true(KeywordRulesScript.has_divine_shield(feng), "feng gains shield")
	assert_eq(_echo_events(state).size(), 1, "one echo event")
	assert_eq(state.coinflip_events.size(), 0, "shield break skips coin flip")
	assert_eq(DivineShieldEchoRulesScript.recorded_seq(state), 1, "seq == 1")
