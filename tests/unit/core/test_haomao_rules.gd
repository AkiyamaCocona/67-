extends "res://tests/test_case.gd"

## 猴哥 3★ 强化「救命毫毛」（2026-12-18 decisions/0037）：
## 被动一次性免死；有效 = 是猴哥 + 是该技能原持有者 + 未用过；致命伤害拦截、回满血、
## 移到备战席空格；圣盾优先、反伤致死也救、无空格真死含亡语、变身中救回原身、一次性。

const MatchStateScript = preload("res://core/model/match_state.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const HaomaoRulesScript = preload("res://core/rules/haomao_rules.gd")
const HaomaoDataScript = preload("res://core/rules/haomao_rules_data.gd")
const CloudRulesScript = preload("res://core/rules/cloud_rules.gd")
const QishierRulesScript = preload("res://core/rules/qishier_rules.gd")
const AttackRulesScript = preload("res://core/rules/attack_rules.gd")
const AbilityRulesScript = preload("res://core/rules/ability_rules.gd")
const UnitDamageScript = preload("res://core/rules/unit_damage.gd")
const KeywordRulesScript = preload("res://core/rules/keyword_rules.gd")
const DeploymentRulesScript = preload("res://core/rules/deployment_rules.gd")
const ProtectionShieldRulesScript = preload("res://core/rules/protection_shield_rules.gd")
const ImmobilizeRulesScript = preload("res://core/rules/immobilize_rules.gd")
const BattleRNGScript = preload("res://core/rng/battle_rng.gd")
const StatusSealRulesScript = preload("res://core/rules/status_seal_rules.gd")

const HAOMAO := "monkey_enhance_haomao"
const QISHIER := "monkey_enhance_qishier"
const CLOUD := "monkey_somersault_cloud"
const TREASURE := "dinghai_shenzhen"


func _hero_def() -> Dictionary:
	return {
		"is_hero": true,
		"rarity": 0,
		"stats": {"hp": 30, "atk": 1, "mov": 1, "rng": 1},
	}


func _monkey_def() -> Dictionary:
	return {
		"id": "monkey_king",
		"is_hero": false,
		"rarity": 1,
		"attack_pattern": "any",
		"move_pattern": "any",
		"abilities": ["basic_attack", CLOUD],
		"stats": {"hp": 10, "atk": 3, "mov": 2, "rng": 1},
		"flags": {"shop_eligible": true, "sellable": true, "benchable": true},
	}


func _blade_def() -> Dictionary:
	return {
		"id": "ink_blade",
		"is_hero": false,
		"rarity": 1,
		"attack_pattern": "any",
		"move_pattern": "any",
		"abilities": ["basic_attack"],
		"stats": {"hp": 20, "atk": 4, "mov": 2, "rng": 1},
		"flags": {"shop_eligible": true, "sellable": true, "benchable": true},
	}


func _pieces() -> Dictionary:
	return {"monkey_king": _monkey_def(), "ink_blade": _blade_def()}


func _abilities() -> Dictionary:
	return {
		HAOMAO: {
			"id": HAOMAO,
			"type": "enhancement",
			"gold_cost": 0,
			"action_cost": "none",
			"effects": [{"type": "bind_origin", "one_shot": true}],
		},
		QISHIER: {
			"id": QISHIER,
			"type": "enhancement",
			"gold_cost": 3,
			"action_cost": "action",
			"effects": [{"type": "transform", "duration_turns": 3}],
		},
		CLOUD: {
			"id": CLOUD,
			"type": "active",
			"gold_cost": 0,
			"action_cost": "none",
			"effects": [{"type": "cloud_move", "grant_enhancement": true}],
			"enhancement_pools": {"3": [HAOMAO]},
		},
	}


func _treasures() -> Dictionary:
	return {
		TREASURE: {
			"id": TREASURE,
			"type": "treasure",
			"unique": true,
			"effects": [{"type": "attack_modifier", "damage_type": "true"}],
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
			"deployment": {"player": {"rows": [6, 7]}, "enemy": {"rows": [0, 1]}},
			"hero_start": {
				"player": {"col": 0, "row": 7},
				"enemy": {"col": 7, "row": 0},
			},
		}
	)
	assert_true(ok, "state setup")
	MatchFlowScript.start_match(state)
	for side in ["player", "enemy"]:
		state.get_player(side).gold = 100
		state.get_player(side).ensure_bench()
	return state


func _add_unit(state, side: String, unit_id: String, def: Dictionary, pos: Vector2i, star := 1):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, str(def.get("id", "test")), def, side, pos, star)
	unit.entry_seq = state.next_entry_seq()
	state.get_player(side).add_unit(unit)
	assert_true(state.board.place(unit_id, pos), "place %s" % unit_id)
	return unit


func _grant(unit, origin := "", spent := false) -> void:
	var id := str(unit.battle_unit_id)
	unit.set_enhancements([HAOMAO])
	unit.enhancement_origins = {HAOMAO: origin if origin != "" else id}
	unit.haomao_spent = bool(spent)


# ---------------------------------------------------------------------------
# 三态 / 绑定
# ---------------------------------------------------------------------------

func test_three_states() -> void:
	var state = _state()
	var valid = _add_unit(state, "player", "p_valid", _monkey_def(), Vector2i(3, 6))
	_grant(valid)
	assert_eq(HaomaoRulesScript.state_of(valid), "valid", "original monkey is valid")

	var copied = _add_unit(state, "player", "p_copy", _monkey_def(), Vector2i(4, 6))
	_grant(copied, "p_valid")
	assert_eq(HaomaoRulesScript.state_of(copied), "invalid", "non-origin copy is invalid")

	var spent = _add_unit(state, "player", "p_spent", _monkey_def(), Vector2i(5, 6))
	_grant(spent, "", true)
	assert_eq(HaomaoRulesScript.state_of(spent), "spent", "used skill is spent")

	var plain = _add_unit(state, "player", "p_plain", _blade_def(), Vector2i(6, 6))
	assert_eq(HaomaoRulesScript.state_of(plain), "none", "no skill is none")


func test_non_monkey_holder_is_invalid() -> void:
	var state = _state()
	var blade = _add_unit(state, "player", "p_blade", _blade_def(), Vector2i(3, 6))
	_grant(blade)
	assert_eq(HaomaoRulesScript.state_of(blade), "invalid", "non-monkey cannot hold validly")
	blade.take_damage(999)
	MatchFlowScript.resolve_deaths(state)
	assert_true(state.find_unit("p_blade") == null, "invalid holder dies normally")


func test_cloud_grant_records_origin_data_driven() -> void:
	assert_true(HaomaoDataScript.binds_origin(_abilities()[HAOMAO]), "bind_origin effect read")
	assert_false(HaomaoDataScript.binds_origin({}), "no effect means no binding")
	var state = _state()
	var monkey = _add_unit(state, "player", "p_monkey", _monkey_def(), Vector2i(3, 0))
	monkey.star = 3
	# player 猴哥需在敌方区域（0–1 行）才能释放筋斗云；落点回己方两行（6–7）。
	var result = CloudRulesScript.apply(
		state, "p_monkey", Vector2i(3, 7), _abilities()[CLOUD], null, {}, _abilities()
	)
	assert_true(bool(result.get("ok", false)), "cloud applied")
	assert_eq(str(result.get("enhancement_id", "")), HAOMAO, "haomao granted")
	assert_eq(str(monkey.enhancement_origins.get(HAOMAO, "")), "p_monkey", "origin recorded")


# ---------------------------------------------------------------------------
# 致命拦截 / 救回
# ---------------------------------------------------------------------------

func test_valid_lethal_rescues_to_bench_full_hp() -> void:
	var state = _state()
	var monkey = _add_unit(state, "player", "p_m", _monkey_def(), Vector2i(3, 6))
	_grant(monkey)
	monkey.hp = 4
	var hit := UnitDamageScript.apply(monkey, 999)
	assert_eq(int(hit.get("hp_lost", 0)), 0, "hp_lost is zero (lifesteal uses 0)")
	assert_eq(monkey.hp, 10, "hp refilled to max immediately")
	assert_false(monkey.pending_death, "no pending death")
	assert_eq(state.haomao_seq, 0, "event recorded only on rescue resolution")

	var removed: Array = MatchFlowScript.resolve_deaths(state)
	assert_true(removed.is_empty(), "no unit died")
	assert_true(state.find_unit("p_m") == null, "monkey left the board")
	assert_eq(state.board.unit_at(Vector2i(3, 6)), "", "old cell cleared")
	var player = state.get_player("player")
	assert_eq(player.bench_piece(4), "monkey_king", "rescued to first merge slot")
	assert_eq(player.bench_unit_id(4), "p_m", "unit_id preserved")
	assert_eq(player.bench_entry_seq(4), monkey.entry_seq, "entry_seq preserved")
	assert_eq(str(player.bench_enhancement_origins(4).get(HAOMAO, "")), "p_m", "origin preserved")
	assert_true(player.bench_haomao_spent(4), "spent on bench")
	assert_eq(int(state.haomao_seq), 1, "rescue event seq")
	assert_eq((state.haomao_events[0] as Dictionary).get("unit_id", ""), "p_m", "event unit")
	assert_eq(int((state.haomao_events[0] as Dictionary).get("full_hp", 0)), 10, "event full hp")
	assert_eq(int((state.haomao_events[0] as Dictionary).get("bench_index", -1)), 4, "event slot")


func test_bench_slot_order_and_locked_slots() -> void:
	var state = _state()
	var player = state.get_player("player")
	player.set_bench_piece(4, "ink_blade", 1)
	player.set_bench_piece(5, "ink_blade", 1)
	var monkey = _add_unit(state, "player", "p_m", _monkey_def(), Vector2i(3, 6))
	_grant(monkey)
	monkey.take_damage(999)
	MatchFlowScript.resolve_deaths(state)
	assert_eq(player.bench_piece(6), "monkey_king", "skips occupied 4/5, lands on 6")


func test_bench_slot_order_skips_locked_slots() -> void:
	var state = _state()
	var player = state.get_player("player")
	# 配置锁格顺序 [4]：4 号未解锁时救命毫毛跳过它，落到下一个可用格 5。
	player.configure_board_cap(7, [4], [2])
	assert_true(player.is_bench_locked(4), "slot 4 locked")
	var monkey = _add_unit(state, "player", "p_m", _monkey_def(), Vector2i(3, 6))
	_grant(monkey)
	monkey.take_damage(999)
	MatchFlowScript.resolve_deaths(state)
	assert_eq(player.bench_piece(4), "", "locked slot stays empty")
	assert_eq(player.bench_piece(5), "monkey_king", "rescued into first unlocked slot")


func test_copied_haomao_via_transform_is_invalid_and_does_not_save() -> void:
	var state = _state()
	var caster = _add_unit(state, "player", "p_a", _monkey_def(), Vector2i(3, 6))
	caster.set_enhancements([QISHIER])
	var source = _add_unit(state, "enemy", "e_b", _monkey_def(), Vector2i(3, 5))
	_grant(source)  # origin = e_b，对 e_b 有效
	assert_true(bool(QishierRulesScript.apply(
		state, "p_a", "e_b", _abilities()[QISHIER]
	).get("ok", false)), "transform into haomao monkey")
	assert_true(caster.has_enhancement(HAOMAO), "copy carries haomao id")
	assert_eq(str(caster.enhancement_origins.get(HAOMAO, "")), "e_b", "copy origin points to B")
	assert_eq(HaomaoRulesScript.state_of(caster), "invalid", "copy is invalid from acquisition")
	caster.take_damage(999)
	MatchFlowScript.resolve_deaths(state)
	assert_true(state.find_unit("p_a") == null, "invalid copy really dies")
	assert_eq(state.get_player("player").bench_piece(4), "", "no rescue for invalid copy")


func test_divine_shield_blocks_before_haomao() -> void:
	var state = _state()
	var monkey = _add_unit(state, "player", "p_m", _monkey_def(), Vector2i(3, 6))
	_grant(monkey)
	monkey.set_keyword("divine_shield", 1)
	var hit := UnitDamageScript.apply(monkey, 999)
	assert_true(bool(hit.get("blocked", false)), "divine shield blocks")
	assert_false(bool(hit.get("haomao_saved", false)), "haomao not triggered")
	assert_eq(monkey.hp, 10, "hp untouched")
	assert_false(monkey.haomao_spent, "haomao not spent")
	assert_false(HaomaoRulesScript.has_pending_rescue(state), "no rescue pending")


func test_thorns_lethal_on_attacker_is_rescued() -> void:
	var state = _state()
	var monkey = _add_unit(state, "player", "p_m", _monkey_def(), Vector2i(3, 6))
	_grant(monkey)
	monkey.hp = 3
	var defender = _add_unit(state, "enemy", "e_blade", _blade_def(), Vector2i(3, 5))
	defender.set_keyword("thorns", 9)
	var result = AttackRulesScript.apply_attack(state, "p_m", "e_blade")
	assert_true(bool(result.get("ok", false)), "attack executed")
	assert_true(state.find_unit("p_m") == null, "attacker left board after thorns save")
	assert_eq(state.get_player("player").bench_piece(4), "monkey_king", "attacker rescued")
	assert_eq(int(state.haomao_seq), 1, "one rescue event")


func test_lifesteal_on_saved_target_is_zero() -> void:
	var state = _state()
	var attacker = _add_unit(state, "player", "p_a", _blade_def(), Vector2i(3, 6))
	attacker.set_keyword("lifesteal", 1)
	attacker.hp = 5
	var target = _add_unit(state, "enemy", "e_m", _monkey_def(), Vector2i(3, 5))
	_grant(target)
	target.hp = 2
	var result = AttackRulesScript.apply_attack(state, "p_a", "e_m")
	assert_true(bool(result.get("ok", false)), "attack executed")
	assert_eq(int(result.get("hp_lost", 0)), 0, "no hp lost on saved target")
	assert_eq(int(result.get("healed", 0)), 0, "lifesteal heals zero")
	assert_eq(attacker.hp, 5, "attacker hp unchanged")
	assert_eq(state.get_player("enemy").bench_piece(4), "monkey_king", "target rescued")


# ---------------------------------------------------------------------------
# 无空格真死 / 亡语 / 保留清空
# ---------------------------------------------------------------------------

func test_no_bench_space_dies_with_deathrattle() -> void:
	var state = _state()
	var player = state.get_player("player")
	for i in [4, 5, 6, 7, 0, 1, 2, 3]:
		player.set_bench_piece(i, "ink_blade", 1)
	var monkey = _add_unit(state, "player", "p_m", _monkey_def(), Vector2i(3, 6))
	_grant(monkey)
	monkey.equip_treasure(TREASURE)
	monkey.take_damage(999)
	var removed: Array = MatchFlowScript.resolve_deaths(state, {}, _treasures(), BattleRNGScript.new(1))
	assert_true(removed.has("p_m"), "unit really died")
	assert_true(state.board.has_ground_treasure(Vector2i(3, 6)), "deathrattle dropped ground treasure")
	assert_eq(int(state.haomao_seq), 0, "no rescue event")


func test_permanent_fields_kept_temporary_cleared() -> void:
	var state = _state()
	var monkey = _add_unit(state, "player", "p_m", _monkey_def(), Vector2i(3, 6))
	_grant(monkey)
	monkey.max_hp = 14
	monkey.hp = 14
	monkey.bonuses = {"hp": 4, "atk": 2}
	monkey.set_keyword("thorns", 3)
	monkey.set_keyword("divine_shield", 1)
	monkey.equip_treasure(TREASURE)
	monkey.begin_stealth(3)
	monkey.begin_mark("e_x", 3)
	monkey.add_timed_effect("immobilize", "enemy", 1)
	# immune_to_damage=false：让伤害照常打到致命，护罩仅用于验证救回时被清空。
	monkey.add_timed_effect("protection_shield", "player", 5, {"immune_to_damage": false})
	monkey.take_damage(999)
	MatchFlowScript.resolve_deaths(state)
	var player = state.get_player("player")
	assert_eq(int(player.bench_bonuses(4).get("hp", 0)), 4, "bonuses kept")
	assert_eq(int(player.bench_keywords(4).get("thorns", 0)), 3, "thorns kept")
	assert_eq(int(player.bench_keywords(4).get("divine_shield", 0)), 1, "divine shield kept")
	assert_eq(player.bench_treasure(4), TREASURE, "treasure kept")
	var entry: Dictionary = player.bench_entry(4)
	assert_false(entry.has("stealth"), "stealth not carried")
	assert_false(entry.has("mark_target"), "mark not carried")
	assert_false(state.board.has_ground_treasure(Vector2i(3, 6)), "no deathrattle on save")

	# 用备战席直接检查临时状态已清（拿回单位对象验证 timed_effects）。
	var restored = monkey
	assert_eq(restored.active_stealth_turns(), 0, "stealth cleared")
	assert_eq(restored.mark_remaining_turns(), 0, "mark cleared")
	assert_true(restored.get_timed_effect("immobilize").is_empty(), "immobilize cleared")
	assert_true(restored.get_timed_effect("protection_shield").is_empty(), "shield cleared")
	assert_false(restored.has_acted_this_turn, "action record reset")
	assert_false(restored.moved_this_turn, "move record reset")
	assert_eq(restored.attacks_made_this_turn, 0, "attacks record reset")


func test_redeploy_has_summoning_sickness_and_stays_spent() -> void:
	var state = _state()
	var monkey = _add_unit(state, "player", "p_m", _monkey_def(), Vector2i(3, 6))
	_grant(monkey)
	monkey.take_damage(999)
	MatchFlowScript.resolve_deaths(state)
	var result = DeploymentRulesScript.deploy_from_bench(
		state, "player", 4, Vector2i(2, 6), _pieces(), {}, _abilities()
	)
	assert_true(bool(result.get("ok", false)), "redeploy from bench")
	var unit = state.find_unit("p_m")
	assert_true(unit != null, "same unit id on re-entry")
	if unit == null:
		return
	assert_eq(unit.battle_unit_id, "p_m", "unit id preserved")
	assert_eq(unit.entry_seq, monkey.entry_seq, "entry seq preserved")
	assert_eq(str(unit.enhancement_origins.get(HAOMAO, "")), "p_m", "origin preserved")
	assert_true(unit.haomao_spent, "still spent")
	assert_true(unit.summoned_this_turn, "summoning sickness on re-entry")
	assert_true(unit.haomao_rescue_pending == false, "no stale pending")
	unit.take_damage(999)
	MatchFlowScript.resolve_deaths(state)
	assert_true(state.find_unit("p_m") == null, "second lethal is real death")


func test_one_shot_then_real_death() -> void:
	var state = _state()
	var monkey = _add_unit(state, "player", "p_m", _monkey_def(), Vector2i(3, 6))
	_grant(monkey)
	monkey.take_damage(999)
	MatchFlowScript.resolve_deaths(state)
	assert_true(state.find_unit("p_m") == null, "first lethal rescued")
	assert_true(state.get_player("player").bench_piece(4) == "monkey_king", "on bench")
	assert_eq(HaomaoRulesScript.state_of(monkey), "spent", "state spent after rescue")


# ---------------------------------------------------------------------------
# 变身交互
# ---------------------------------------------------------------------------

func test_transform_lethal_rescues_original_monkey() -> void:
	var state = _state()
	var monkey = _add_unit(state, "player", "p_m", _monkey_def(), Vector2i(3, 6))
	_grant(monkey)
	monkey.set_enhancements([QISHIER, HAOMAO])
	monkey.hp = 8
	monkey.max_hp = 8
	monkey.equip_treasure(TREASURE)
	var target = _add_unit(state, "enemy", "e_blade", _blade_def(), Vector2i(3, 5))
	target.hp = 5
	assert_true(bool(QishierRulesScript.apply(
		state, "p_m", "e_blade", _abilities()[QISHIER]
	).get("ok", false)), "transform applied")
	assert_eq(monkey.def_id, "ink_blade", "currently transformed")
	assert_eq(monkey.hp, 5, "copied target hp")

	monkey.take_damage(999)
	MatchFlowScript.resolve_deaths(state)
	assert_true(state.find_unit("p_m") == null, "left board")
	var bench_entry: Dictionary = state.get_player("player").bench_entry(4)
	assert_eq(str(bench_entry.get("piece_id", "")), "monkey_king", "original monkey rescued")
	assert_eq(str(bench_entry.get("unit_id", "")), "p_m", "original id preserved")
	assert_eq(str(bench_entry.get("treasure_id", "")), TREASURE, "original treasure kept")
	assert_true(bool(bench_entry.get("haomao_spent", false)), "original haomao spent")
	assert_false(monkey.is_transformed(), "copy form discarded")
	assert_eq(monkey.def_id, "monkey_king", "original def restored")
	assert_eq(monkey.hp, 8, "original full hp (not copied target hp)")
	assert_false(state.board.has_ground_treasure(Vector2i(3, 6)), "no deathrattle on save")


# ---------------------------------------------------------------------------
# reviewer 覆盖缺口：技能致死 / 真伤（定海神针）致死，走同一致命伤害拦截管线
# ---------------------------------------------------------------------------

func test_skill_lethal_is_intercepted_by_haomao() -> void:
	var state = _state()
	var caster = state.get_hero("player")
	var target = _add_unit(state, "enemy", "e_m", _monkey_def(), Vector2i(1, 6), 3)
	_grant(target)
	target.max_hp = 14
	target.hp = 3
	target.bonuses = {"hp": 4}
	target.equip_treasure(TREASURE)
	# 墨锋式「按目标最大生命百分比」技能 + 玉鸣式「恰好击杀永久 +1」结算。
	var skill_id := "hero_ink_general_skill"
	var ability := {
		"id": skill_id,
		"type": "active",
		"gold_cost": 2,
		"action_cost": "action",
		"target": {"selector": "enemy_non_hero", "range": 1, "pattern": "chebyshev"},
		"effects": [
			{"type": "damage_max_hp_percent", "percent": 0.5},
			{"type": "ability_damage_bonus", "condition": "honorable_kill", "amount": 1},
		],
	}
	var result = AbilityRulesScript.apply_ability(
		state, caster.battle_unit_id, target.battle_unit_id, ability
	)
	assert_true(bool(result.get("ok", false)), "skill cast executed")
	assert_eq(caster.ability_bonus(skill_id), 0, "no honorable-kill +1 when rescued")
	assert_true(state.find_unit("e_m") == null, "target left board (rescued, not dead)")
	assert_false(state.board.has_ground_treasure(Vector2i(1, 6)), "no deathrattle ground treasure")

	var enemy_player = state.get_player("enemy")
	assert_eq(enemy_player.bench_piece(4), "monkey_king", "rescued to enemy bench")
	assert_eq(enemy_player.bench_treasure(4), TREASURE, "treasure kept on rescue")
	assert_eq(int(enemy_player.bench_bonuses(4).get("hp", 0)), 4, "bonuses kept on rescue")
	assert_true(enemy_player.bench_haomao_spent(4), "haomao spent on bench")
	assert_eq(HaomaoRulesScript.state_of(target), "spent", "state is spent after skill save")
	assert_eq(target.hp, target.max_hp, "hp refilled to max (with bonuses)")
	assert_eq(target.hp, 14, "full hp value")
	assert_eq(int(state.haomao_seq), 1, "one public rescue event")


func test_true_damage_lethal_is_intercepted_by_haomao() -> void:
	var state = _state()
	var attacker = _add_unit(state, "player", "p_atk", _monkey_def(), Vector2i(3, 6))
	attacker.equip_treasure(TREASURE)
	attacker.set_keyword("lifesteal", 1)
	var target = _add_unit(state, "enemy", "e_m", _monkey_def(), Vector2i(3, 5), 3)
	_grant(target)
	target.max_hp = 9
	target.hp = 2
	target.equip_treasure(TREASURE)
	var result = AttackRulesScript.apply_attack(
		state, "p_atk", "e_m", _treasures(), {}, null
	)
	assert_true(bool(result.get("ok", false)), "true-damage attack executed")
	assert_true(bool(result.get("true_damage", false)), "attack was true damage")
	assert_eq(int(result.get("hp_lost", 0)), 0, "hp_lost stays zero on save")
	assert_eq(int(result.get("healed", 0)), 0, "lifesteal heals zero (no hp lost)")
	assert_eq(int(result.get("reflected", 0)), 0, "no thorns reflected (target has none)")
	assert_true(state.find_unit("e_m") == null, "target left board (rescued, not dead)")
	assert_false(state.board.has_ground_treasure(Vector2i(3, 5)), "no deathrattle ground treasure")

	var enemy_player = state.get_player("enemy")
	assert_eq(enemy_player.bench_piece(4), "monkey_king", "rescued to enemy bench")
	assert_true(enemy_player.bench_haomao_spent(4), "haomao spent on bench")
	assert_eq(HaomaoRulesScript.state_of(target), "spent", "state is spent")
	assert_eq(target.hp, target.max_hp, "hp refilled to max")
	assert_eq(int(state.haomao_seq), 1, "one public rescue event")


func test_jingang_halving_raises_haomao_threshold() -> void:
	# 先减半再判致命：3 HP + 原始 4 → 减半 2 → HP 1 存活，毫毛不触发。
	var state = _state()
	var attacker = _add_unit(state, "player", "p_atk", _blade_def(), Vector2i(3, 4))
	attacker.atk = 4
	var target = _add_unit(state, "enemy", "e_m", _monkey_def(), Vector2i(3, 5))
	target.hp = 3
	_grant(target)
	target.add_enhancement("monkey_enhance_jingang")
	var survived = AttackRulesScript.apply_attack(
		state, "p_atk", "e_m", _treasures(), {}, null
	)
	assert_true(bool(survived.get("ok", false)), "attack ok")
	assert_eq(target.hp, 1, "3 - ceil(4/2)=1")
	assert_false(bool(target.haomao_rescue_pending), "no fatal hit -> haomao not triggered")
	assert_eq(int(state.haomao_seq), 0, "no rescue event")

	# 原始 6 → 减半 3 仍致命 → 毫毛拦截救回。
	var state2 = _state()
	var attacker2 = _add_unit(state2, "player", "p_atk", _blade_def(), Vector2i(3, 4))
	attacker2.atk = 6
	var target2 = _add_unit(state2, "enemy", "e_m", _monkey_def(), Vector2i(3, 5))
	target2.hp = 2
	_grant(target2)
	target2.add_enhancement("monkey_enhance_jingang")
	var hit = UnitDamageScript.apply(target2, 6)
	assert_true(bool(hit.get("halved", false)), "halved")
	assert_eq(int(hit.get("applied", 0)), 3, "6 -> 3")
	assert_true(bool(target2.haomao_rescue_pending), "fatal after halving -> haomao saves")
	assert_eq(target2.hp, target2.max_hp, "full hp after rescue")


func test_rescue_unregisters_ding_seal_but_keeps_jin() -> void:
	# 原身猴哥带金刚不坏 + 被定身（ding/jin 均在印章表）→ 救命毫毛救回：
	# 定身结束必须注销「定」，不能误删「金」；之后重获「定」应排最右。
	var state = _state()
	var monkey = _add_unit(state, "enemy", "e_m", _monkey_def(), Vector2i(3, 5))
	monkey.hp = 2
	_grant(monkey)
	monkey.add_enhancement("monkey_enhance_jingang")
	StatusSealRulesScript.register(monkey, StatusSealRulesScript.KEY_DING)   # 序号 1
	StatusSealRulesScript.register(monkey, StatusSealRulesScript.KEY_JIN)    # 序号 2
	monkey.add_timed_effect("immobilize", "player", 1)
	assert_eq(
		StatusSealRulesScript.ordered_keys(monkey),
		[StatusSealRulesScript.KEY_DING, StatusSealRulesScript.KEY_JIN],
		"both seals before rescue"
	)
	# 6 点致命伤害先被金刚不坏减半为 3，仍致命 → 毫毛拦截。
	var hit = UnitDamageScript.apply(monkey, 6)
	assert_true(bool(hit.get("halved", false)), "halved before fatal check")
	assert_true(bool(monkey.haomao_rescue_pending), "rescue pending")
	var rescued: Array[String] = HaomaoRulesScript.resolve_rescues(state)
	assert_eq(rescued.size(), 1, "one unit rescued")
	assert_false(
		StatusSealRulesScript.ordered_keys(monkey).has(StatusSealRulesScript.KEY_DING),
		"ding seal removed with immobilize"
	)
	assert_true(
		StatusSealRulesScript.ordered_keys(monkey).has(StatusSealRulesScript.KEY_JIN),
		"jin seal kept (jingang is still owned)"
	)
	assert_eq(
		StatusSealRulesScript.ordered_keys(monkey), [StatusSealRulesScript.KEY_JIN],
		"only jin remains"
	)
	# 再被定身：序号单调递增，排在「金」右边。
	StatusSealRulesScript.register(monkey, StatusSealRulesScript.KEY_DING)
	assert_eq(int(monkey.status_seal_order[StatusSealRulesScript.KEY_DING]), 3, "seq not reused")
	assert_eq(
		StatusSealRulesScript.ordered_keys(monkey),
		[StatusSealRulesScript.KEY_JIN, StatusSealRulesScript.KEY_DING],
		"re-acquired ding goes last"
	)
