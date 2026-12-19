extends "res://tests/test_case.gd"

## 定海神针「真实伤害」数值管线（2026-12-17 用户确认）：
## - 仅定海神针持有者（宝器 attack_modifier.damage_type = "true"）的普通攻击走真伤；
##   风怒两次都算；七十二变挂起期间宝器无效 → 按物理伤害被减伤；变回恢复。
## - 不绕圣盾：圣盾优先全额挡掉并破盾（不触发减伤/反伤/吸血）。
## - 跳过 damage_cut 关键词减伤与通用 damage_reduction，仍受易伤 damage_taken_multiplier 影响。
## - 火眼金睛 +2 计入原始伤害：持宝器 = ATK + 2 全额真伤；无宝器 = max(1, ATK + 2 - N)。
## - 打英雄不变：普通棋子→英雄仍 rarity 点数；英雄普攻不受宝器影响。
## - 反伤照常触发且为原值；吸血按真伤后的实际掉血回复。

const MatchStateScript = preload("res://core/model/match_state.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const AttackRulesScript = preload("res://core/rules/attack_rules.gd")
const KeywordRulesScript = preload("res://core/rules/keyword_rules.gd")
const StarRulesScript = preload("res://core/rules/star_rules.gd")
const TreasureRulesScript = preload("res://core/rules/treasure_rules.gd")

const STAR_SCALING := {"hp": [1.0, 2.0, 4.0], "atk": [1.0, 2.0, 4.0]}
const TREASURE_ID := "dinghai_shenzhen"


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
		},
	}


func _hero_def() -> Dictionary:
	return {
		"is_hero": true,
		"rarity": 0,
		"attack_pattern": "any",
		"stats": {"hp": 30, "atk": 10, "mov": 1, "rng": 1},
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
			"deployment": {
				"player": {"rows": [6, 7]},
				"enemy": {"rows": [0, 1]},
			},
			"hero_start": {
				"player": {"col": 3, "row": 7},
				"enemy": {"col": 4, "row": 0},
			},
		}
	)
	assert_true(ok, "state setup")
	MatchFlowScript.start_match(state)
	return state


func _mu_nie_piece() -> Dictionary:
	return {
		"id": "mu_nie",
		"rarity": 2,
		"attack_pattern": "any",
		"move_pattern": "orthogonal",
		"stats": {"hp": 9, "atk": 3, "mov": 3, "rng": 1},
		"traits": ["damage_cut"],
		"keyword_values": {"damage_cut": 2},
		"keyword_values_by_star": {
			"1": {"damage_cut": 2},
			"2": {"damage_cut": 4},
			"3": {"damage_cut": 6},
		},
	}


func _add_mu_nie(state, side: String, unit_id: String, pos: Vector2i, star := 1):
	var data := _mu_nie_piece()
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, "mu_nie", data, side, pos, star)
	StarRulesScript.apply_to_unit(unit, data, STAR_SCALING)
	state.get_player(side).add_unit(unit)
	state.board.place(unit_id, pos)
	return unit


func _add_unit(
	state,
	side: String,
	unit_id: String,
	pos: Vector2i,
	hp := 70,
	atk := 12,
	rng := 1,
	attack_pattern := "any",
	rarity := 1,
	traits: Array = [],
	keyword_values: Dictionary = {}
):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, "test_piece", {
		"is_hero": false,
		"rarity": rarity,
		"attack_pattern": attack_pattern,
		"stats": {"hp": hp, "atk": atk, "mov": 3, "rng": rng},
		"traits": traits,
		"keyword_values": keyword_values,
	}, side, pos)
	state.get_player(side).add_unit(unit)
	state.board.place(unit_id, pos)
	return unit


func _event_of(result: Dictionary, event_type: String) -> Dictionary:
	for event in result.get("events", []):
		if str((event as Dictionary).get("type", "")) == event_type:
			return event
	return {}


func test_true_damage_bypasses_damage_cut_by_star() -> void:
	var expected_hp := [4, 13, 31]
	for index in 3:
		var star: int = index + 1
		var state = _state()
		var target = _add_mu_nie(state, "enemy", "e1", Vector2i(2, 3), star)
		var attacker = _add_unit(state, "player", "a1", Vector2i(2, 2), 70, 5)
		attacker.equip_treasure(TREASURE_ID)
		var result: Dictionary = AttackRulesScript.apply_attack(
			state, "a1", "e1", _treasures()
		)
		assert_true(bool(result.ok), "%d★ treasure attack ok" % star)
		assert_true(bool(result.true_damage), "%d★ true_damage flag" % star)
		assert_eq(int(result.damage), 5, "%d★ full ATK ignores cut" % star)
		assert_eq(int(result.hp_lost), 5, "%d★ hp_lost is full ATK" % star)
		assert_eq(int(result.damage_cut), 0, "%d★ no damage_cut" % star)
		assert_eq(target.hp, expected_hp[index], "%d★ target hp" % star)
		var event: Dictionary = result.events[0]
		assert_eq(int(event.get("damage", -1)), 5, "%d★ event damage full ATK" % star)
		assert_eq(int(event.get("damage_cut", -1)), 0, "%d★ event cut zero" % star)
		assert_true(bool(event.get("true_damage", false)), "%d★ event true flag" % star)

	# 无宝器对照：仍走 max(1, ATK - N)。
	var control_cases := [
		{"star": 1, "atk": 5, "damage": 3, "cut": 2, "hp": 6},
		{"star": 2, "atk": 5, "damage": 1, "cut": 4, "hp": 17},
		{"star": 3, "atk": 8, "damage": 2, "cut": 6, "hp": 34},
	]
	for case in control_cases:
		var state = _state()
		var target = _add_mu_nie(state, "enemy", "e1", Vector2i(2, 3), int(case.star))
		_add_unit(state, "player", "a1", Vector2i(2, 2), 70, int(case.atk))
		var result: Dictionary = AttackRulesScript.apply_attack(state, "a1", "e1")
		assert_true(bool(result.ok), "%d★ control attack ok" % int(case.star))
		assert_false(bool(result.true_damage), "%d★ control is not true damage" % int(case.star))
		assert_eq(int(result.damage), int(case.damage), "%d★ control cut damage" % int(case.star))
		assert_eq(int(result.damage_cut), int(case.cut), "%d★ control cut recorded" % int(case.star))
		assert_eq(target.hp, int(case.hp), "%d★ control target hp" % int(case.star))


func test_true_damage_does_not_bypass_divine_shield() -> void:
	var state = _state()
	var target = _add_mu_nie(state, "enemy", "e1", Vector2i(2, 3), 1)
	KeywordRulesScript.add_keyword(target, "divine_shield")
	var attacker = _add_unit(state, "player", "a1", Vector2i(2, 2), 70, 5)
	attacker.equip_treasure(TREASURE_ID)
	var shielded: Dictionary = AttackRulesScript.apply_attack(
		state, "a1", "e1", _treasures()
	)
	assert_true(bool(shielded.ok), "shielded true-damage attack ok")
	assert_true(bool(shielded.blocked), "shield still blocks true damage")
	assert_true(bool(shielded.true_damage), "true_damage flag still reported")
	assert_eq(int(shielded.damage), 0, "blocked hit reports 0")
	assert_eq(int(shielded.hp_lost), 0, "no hp lost through shield")
	assert_eq(int(shielded.damage_cut), 0, "shield blocks before any cut")
	assert_eq(target.hp, 9, "hp unchanged through shield")
	assert_false(target.has_trait("divine_shield"), "shield breaks")
	assert_eq(
		int((shielded.events[0] as Dictionary).get("damage", -1)), 0,
		"attack event damage is 0 when blocked"
	)

	attacker.begin_turn()
	var second: Dictionary = AttackRulesScript.apply_attack(
		state, "a1", "e1", _treasures()
	)
	assert_true(bool(second.ok), "second attack after shield broke ok")
	assert_eq(int(second.damage), 5, "no shield now: full ATK true damage")
	assert_eq(int(second.damage_cut), 0, "true damage still skips cut")
	assert_eq(target.hp, 4, "9 -> 4")


func test_true_damage_keeps_thorns_and_lifesteal() -> void:
	var state = _state()
	var attacker = _add_unit(
		state, "player", "a1", Vector2i(2, 2), 20, 5, 1, "any", 1, ["lifesteal"]
	)
	attacker.hp = 5
	attacker.equip_treasure(TREASURE_ID)
	var target = _add_mu_nie(state, "enemy", "e1", Vector2i(2, 3), 1)
	KeywordRulesScript.add_keyword(target, "thorns", 4)
	var result: Dictionary = AttackRulesScript.apply_attack(
		state, "a1", "e1", _treasures()
	)
	assert_true(bool(result.ok), "true-damage attack ok")
	assert_eq(int(result.damage), 5, "true damage is full ATK 5")
	assert_eq(int(result.hp_lost), 5, "actual hp lost 5")
	assert_eq(target.hp, 4, "mu_nie 9 - 5 = 4")
	assert_eq(int(result.reflected), 4, "thorns still reflects full 4")
	assert_eq(attacker.hp, 6, "5 - 4 thorns + 5 lifesteal = 6")
	assert_eq(int(result.healed), 5, "lifesteal heals true-damage hp_lost 5")
	var thorns_event := _event_of(result, "thorns_triggered")
	assert_eq(int(thorns_event.get("value", 0)), 4, "thorns event value 4")
	var lifesteal_event := _event_of(result, "lifesteal_triggered")
	assert_eq(int(lifesteal_event.get("heal", 0)), 5, "lifesteal event heal 5")


func test_huoyan_bonus_with_and_without_treasure() -> void:
	var armed_state = _state()
	var armed = _add_unit(armed_state, "player", "p_monkey", Vector2i(2, 2), 70, 5)
	armed.equip_treasure(TREASURE_ID)
	var armed_target = _add_mu_nie(armed_state, "enemy", "e1", Vector2i(2, 3), 1)
	armed.begin_mark("e1", 3)
	var armed_hit: Dictionary = AttackRulesScript.apply_attack(
		armed_state, "p_monkey", "e1", _treasures()
	)
	assert_true(bool(armed_hit.ok), "armed huoyan attack ok")
	assert_eq(int(armed_hit.huoyan_bonus), 2, "huoyan bonus +2")
	assert_eq(int(armed_hit.damage), 7, "treasure: ATK 5 + 2 = 7 full true damage")
	assert_eq(int(armed_hit.damage_cut), 0, "huoyan true damage is not cut")
	assert_eq(armed_target.hp, 2, "mu_nie 9 - 7 = 2")
	assert_false(armed.has_mark(), "mark consumed after hit")

	var plain_state = _state()
	var plain = _add_unit(plain_state, "player", "p_monkey", Vector2i(2, 2), 70, 5)
	var plain_target = _add_mu_nie(plain_state, "enemy", "e1", Vector2i(2, 3), 1)
	plain.begin_mark("e1", 3)
	var plain_hit: Dictionary = AttackRulesScript.apply_attack(plain_state, "p_monkey", "e1")
	assert_true(bool(plain_hit.ok), "plain huoyan attack ok")
	assert_false(bool(plain_hit.true_damage), "no treasure is not true damage")
	assert_eq(int(plain_hit.huoyan_bonus), 2, "huoyan bonus +2")
	assert_eq(int(plain_hit.damage), 5, "max(1, 5 + 2 - 2) = 5")
	assert_eq(int(plain_hit.damage_cut), 2, "plain huoyan hit is cut by 2")
	assert_eq(plain_target.hp, 4, "mu_nie 9 - 5 = 4")


func test_transform_suspends_true_damage_and_restores_after() -> void:
	var state = _state()
	var monkey = _add_unit(state, "player", "p_monkey", Vector2i(2, 2), 70, 5)
	monkey.equip_treasure(TREASURE_ID)
	var first = _add_mu_nie(state, "enemy", "e1", Vector2i(2, 3), 1)
	var second = _add_mu_nie(state, "enemy", "e2", Vector2i(3, 3), 1)
	var third = _add_mu_nie(state, "enemy", "e3", Vector2i(1, 3), 1)

	var before: Dictionary = AttackRulesScript.apply_attack(
		state, "p_monkey", "e1", _treasures()
	)
	assert_true(bool(before.ok), "pre-transform attack ok")
	assert_true(bool(before.true_damage), "pre-transform true damage")
	assert_eq(int(before.damage), 5, "pre-transform full ATK")
	assert_eq(int(before.damage_cut), 0, "pre-transform no cut")
	assert_eq(first.hp, 4, "e1 9 - 5 = 4")

	monkey.add_timed_effect("transform", "player", 1, {"base_snapshot": monkey.snapshot_form()})
	assert_true(monkey.is_transformed(), "monkey transformed")
	assert_eq(monkey.active_treasure_id(), "", "treasure suspended while transformed")
	monkey.begin_turn()
	var during: Dictionary = AttackRulesScript.apply_attack(
		state, "p_monkey", "e2", _treasures()
	)
	assert_true(bool(during.ok), "transformed attack ok")
	assert_false(bool(during.true_damage), "transformed attack loses true damage")
	assert_eq(int(during.damage), 3, "transformed attack is cut: 5 - 2 = 3")
	assert_eq(int(during.damage_cut), 2, "transformed attack records cut 2")
	assert_eq(second.hp, 6, "e2 9 - 3 = 6")

	monkey.remove_timed_effects("transform")
	assert_eq(monkey.active_treasure_id(), TREASURE_ID, "treasure active again")
	monkey.begin_turn()
	var after: Dictionary = AttackRulesScript.apply_attack(
		state, "p_monkey", "e3", _treasures()
	)
	assert_true(bool(after.ok), "post-transform attack ok")
	assert_true(bool(after.true_damage), "true damage restored after transform")
	assert_eq(int(after.damage), 5, "post-transform full ATK")
	assert_eq(int(after.damage_cut), 0, "post-transform no cut")
	assert_eq(third.hp, 4, "e3 9 - 5 = 4")


func test_hero_target_and_hero_attacker_unchanged() -> void:
	# 普通棋子持宝器打英雄：仍按 rarity 点数，真伤标记不改变数值。
	var state = _state()
	var attacker = _add_unit(state, "player", "p_hitter", Vector2i(4, 1), 70, 12, 1, "any", 2)
	attacker.equip_treasure(TREASURE_ID)
	var hero_hit: Dictionary = AttackRulesScript.apply_attack(
		state, "p_hitter", "enemy_hero", _treasures()
	)
	assert_true(bool(hero_hit.ok), "normal→hero treasure attack ok")
	assert_eq(int(hero_hit.damage), 2, "hero takes rarity 2, not ATK/true damage")
	assert_eq(int(hero_hit.hp_lost), 2, "hero hp lost rarity 2")
	assert_eq(int(hero_hit.damage_cut), 0, "hero target receives no cut")
	assert_true(bool(hero_hit.true_damage), "attacker true-damage flag unchanged")
	assert_eq(state.get_hero("enemy").hp, 28, "enemy hero 30 -> 28")

	# 英雄普攻不受宝器影响（英雄不可装备；即使强制写入也不生效）。
	var hero_state = _state()
	hero_state.get_player("player").shop_level = 5
	var target = _add_mu_nie(hero_state, "enemy", "e_munie", Vector2i(4, 6), 1)
	var hero = hero_state.get_hero("player")
	assert_false(
		TreasureRulesScript.can_equip(hero_state, hero, TREASURE_ID, _treasures()),
		"heroes cannot equip treasure"
	)
	hero.equip_treasure(TREASURE_ID)
	assert_false(
		TreasureRulesScript.attack_has_true_damage(hero, _treasures()),
		"hero attacks never gain treasure true damage"
	)
	var hero_attack: Dictionary = AttackRulesScript.apply_attack(
		hero_state, "player_hero", "e_munie", _treasures()
	)
	assert_true(bool(hero_attack.ok), "hero attack ok")
	assert_false(bool(hero_attack.true_damage), "hero attack is not true damage")
	assert_eq(int(hero_attack.damage), 3, "hero 5 - cut 2 = 3")
	assert_eq(int(hero_attack.damage_cut), 2, "hero attack still cut by target keyword")
	assert_eq(target.hp, 6, "mu_nie 9 - 3 = 6")


func test_true_damage_skips_generic_reduction_but_keeps_vulnerability() -> void:
	var state = _state()
	var target = _add_unit(state, "enemy", "t1", Vector2i(2, 3), 70, 1)
	target.damage_reduction = 0.5
	target.damage_taken_multiplier = 1.5
	var attacker = _add_unit(state, "player", "a1", Vector2i(2, 2), 70, 20)
	attacker.equip_treasure(TREASURE_ID)
	var hit: Dictionary = AttackRulesScript.apply_attack(
		state, "a1", "t1", _treasures()
	)
	assert_true(bool(hit.ok), "true-damage attack ok")
	assert_true(bool(hit.true_damage), "true_damage flagged")
	assert_eq(int(hit.damage), 30, "20 skips 50% reduction, x1.5 vulnerability = 30")
	assert_eq(int(hit.hp_lost), 30, "actual hp lost 30")
	assert_eq(int(hit.damage_cut), 0, "no keyword cut")
	assert_eq(target.hp, 40, "70 - 30 = 40")

	# 无宝器对照：通用减伤 50% 与易伤 1.5 都生效。
	var control_state = _state()
	var control_target = _add_unit(control_state, "enemy", "t1", Vector2i(2, 3), 70, 1)
	control_target.damage_reduction = 0.5
	control_target.damage_taken_multiplier = 1.5
	_add_unit(control_state, "player", "a1", Vector2i(2, 2), 70, 20)
	var control: Dictionary = AttackRulesScript.apply_attack(control_state, "a1", "t1")
	assert_true(bool(control.ok), "control attack ok")
	assert_false(bool(control.true_damage), "control is physical")
	assert_eq(int(control.damage), 15, "20 x0.5 reduction x1.5 vulnerability = 15")
	assert_eq(control_target.hp, 55, "70 - 15 = 55")

	# 真伤 + 目涅关键词减伤 + 通用减伤 + 易伤：只乘易伤。
	var mixed_state = _state()
	var mixed_target = _add_mu_nie(mixed_state, "enemy", "e1", Vector2i(2, 3), 2)
	mixed_target.hp = 70
	mixed_target.max_hp = 70
	mixed_target.damage_reduction = 0.5
	mixed_target.damage_taken_multiplier = 1.5
	var mixed_attacker = _add_unit(mixed_state, "player", "a1", Vector2i(2, 2), 70, 20)
	mixed_attacker.equip_treasure(TREASURE_ID)
	var mixed: Dictionary = AttackRulesScript.apply_attack(
		mixed_state, "a1", "e1", _treasures()
	)
	assert_true(bool(mixed.ok), "mixed true-damage attack ok")
	assert_eq(int(mixed.damage), 30, "skips cut 4 and reduction 50%, keeps x1.5")
	assert_eq(int(mixed.damage_cut), 0, "no keyword cut under true damage")
	assert_eq(mixed_target.hp, 40, "70 - 30 = 40")


func test_windfury_true_damage_and_attack_count_unchanged() -> void:
	var state = _state()
	var attacker = _add_unit(
		state, "player", "a1", Vector2i(2, 2), 70, 5, 1, "any", 1, ["windfury"]
	)
	attacker.equip_treasure(TREASURE_ID)
	var target = _add_mu_nie(state, "enemy", "e1", Vector2i(2, 3), 1)
	target.hp = 30
	target.max_hp = 30
	var first: Dictionary = AttackRulesScript.apply_attack(
		state, "a1", "e1", _treasures()
	)
	assert_true(bool(first.ok), "first windfury attack ok")
	assert_true(bool(first.true_damage), "first attack true damage")
	assert_eq(int(first.damage), 5, "first hit full ATK")
	assert_eq(int(first.damage_cut), 0, "first hit no cut")
	assert_eq(int(attacker.attacks_made_this_turn), 1, "one attack recorded")
	assert_eq(target.hp, 25, "30 - 5 = 25")

	var second: Dictionary = AttackRulesScript.apply_attack(
		state, "a1", "e1", _treasures()
	)
	assert_true(bool(second.ok), "second windfury attack ok")
	assert_true(bool(second.true_damage), "second attack true damage")
	assert_eq(int(second.damage), 5, "second hit full ATK")
	assert_eq(int(second.damage_cut), 0, "second hit no cut")
	assert_eq(int(attacker.attacks_made_this_turn), 2, "two attacks recorded")
	assert_eq(target.hp, 20, "25 - 5 = 20")

	var third: Dictionary = AttackRulesScript.apply_attack(
		state, "a1", "e1", _treasures()
	)
	assert_false(bool(third.ok), "third attack rejected")
	assert_eq(str(third.error_code), AttackRulesScript.ERR_CANNOT_ACT, "no extra action from true damage")


func test_true_damage_is_halved_by_jingang() -> void:
	# X1：真伤不无视目标被动减半（金刚不坏）；只改描述文案，真伤管线不动。
	var state = _state()
	var attacker = _add_unit(state, "player", "a1", Vector2i(2, 2), 70, 5)
	attacker.equip_treasure(TREASURE_ID)
	var target = _add_unit(state, "enemy", "e1", Vector2i(2, 3), 40, 1)
	target.add_enhancement("monkey_enhance_jingang")
	var result: Dictionary = AttackRulesScript.apply_attack(
		state, "a1", "e1", _treasures()
	)
	assert_true(bool(result.ok), "true attack ok")
	assert_true(bool(result.true_damage), "true damage stays true")
	assert_eq(int(result.damage_cut), 0, "true damage skips damage_cut")
	assert_eq(int(result.damage), 3, "true damage 5 halved to 3")
	assert_eq(target.hp, 37, "40 - 3")


func test_treasure_description_no_longer_claims_ignoring_all_reduction() -> void:
	var file := FileAccess.open(
		"res://data/localization/zh_CN.csv", FileAccess.READ
	)
	assert_true(file != null, "open localization csv")
	if file == null:
		return
	var text := file.get_as_text()
	file.close()
	assert_false(text.contains("无视一切减伤"), "old wording removed")
	assert_true(text.contains("无视一切关键词/百分比减伤"), "new wording present")
