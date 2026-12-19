extends "res://tests/test_case.gd"

## 反伤公开事件（format 24）：CombatResolution 产出 thorns_triggered，
## AttackRules 记录到 state.thorns_events / thorns_seq。
## 事件 {source_id,target_id,value(原始N),damage(减半后),jingang_halved,blocked,hp_lost,cell}。
## 攻击者带金刚不坏时，反伤数值同样减半（UnitDamage.apply 统一处理）。

const MatchStateScript = preload("res://core/model/match_state.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const AttackRulesScript = preload("res://core/rules/attack_rules.gd")
const KeywordRulesScript = preload("res://core/rules/keyword_rules.gd")
const JINGANG := "monkey_enhance_jingang"


func _hero_def() -> Dictionary:
	return {
		"is_hero": true,
		"rarity": 0,
		"attack_pattern": "any",
		"stats": {"hp": 30, "atk": 1, "mov": 1, "rng": 1},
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
	return state


func _unit(state, side: String, id: String, cell: Vector2i, hp := 40, atk := 4):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(id, "ink_blade", {
		"rarity": 1, "attack_pattern": "any",
		"abilities": ["basic_attack"],
		"stats": {"hp": hp, "atk": atk, "mov": 2, "rng": 1},
	}, side, cell, 3)
	unit.entry_seq = state.next_entry_seq()
	state.get_player(side).add_unit(unit)
	assert_true(state.board.place(id, cell), "place " + id)
	return unit


func _event_of(result: Dictionary, kind: String) -> Dictionary:
	for raw in result.get("events", []):
		if typeof(raw) == TYPE_DICTIONARY and str((raw as Dictionary).get("type", "")) == kind:
			return raw
	return {}


func test_thorns_event_with_jingang_attacker_is_halved() -> void:
	var state = _state()
	var attacker = _unit(state, "player", "a", Vector2i(2, 2), 40, 4)
	attacker.add_enhancement(JINGANG)
	var defender = _unit(state, "enemy", "d", Vector2i(2, 3), 40, 2)
	KeywordRulesScript.add_keyword(defender, "thorns", 5)
	var result: Dictionary = AttackRulesScript.apply_attack(state, "a", "d")
	assert_true(bool(result.ok), "attack ok")
	var event := _event_of(result, "thorns_triggered")
	assert_eq(str(event.get("source_id", "")), "d", "source is thorns owner")
	assert_eq(str(event.get("target_id", "")), "a", "target is attacker")
	assert_eq(int(event.get("value", -1)), 5, "raw thorns value 5")
	assert_eq(int(event.get("damage", -1)), 3, "ceil(5/2)=3")
	assert_true(bool(event.get("jingang_halved", false)), "jingang halved flag")
	assert_false(bool(event.get("blocked", false)), "not blocked")
	assert_eq(int(event.get("hp_lost", -1)), 3, "actual hp lost 3")
	assert_eq(attacker.hp, 37, "40 - 3")
	assert_eq(int(state.thorns_seq), 1, "thorns seq recorded")
	assert_eq((state.thorns_events as Array).size(), 1, "one public event recorded")
	var recorded: Dictionary = (state.thorns_events as Array)[0]
	assert_eq(int(recorded.get("damage", -1)), 3, "state event damage halved")
	assert_eq(recorded.get("cell", {}), {"col": 2, "row": 2}, "cell is attacker position")


func test_thorns_event_without_jingang_keeps_raw_value() -> void:
	var state = _state()
	var attacker = _unit(state, "player", "a", Vector2i(2, 2), 40, 4)
	var defender = _unit(state, "enemy", "d", Vector2i(2, 3), 40, 2)
	KeywordRulesScript.add_keyword(defender, "thorns", 5)
	var result: Dictionary = AttackRulesScript.apply_attack(state, "a", "d")
	assert_true(bool(result.ok), "attack ok")
	var event := _event_of(result, "thorns_triggered")
	assert_eq(int(event.get("value", -1)), 5, "raw 5")
	assert_eq(int(event.get("damage", -1)), 5, "no halving -> 5")
	assert_false(bool(event.get("jingang_halved", false)), "no halving flag")
	assert_eq(int(event.get("hp_lost", -1)), 5, "hp lost 5")
	assert_eq(attacker.hp, 35, "40 - 5")


func test_thorns_blocked_by_divine_shield_event_shape() -> void:
	var state = _state()
	var attacker = _unit(state, "player", "a", Vector2i(2, 2), 40, 4)
	attacker.add_enhancement(JINGANG)
	KeywordRulesScript.add_keyword(attacker, "divine_shield")
	var defender = _unit(state, "enemy", "d", Vector2i(2, 3), 40, 2)
	KeywordRulesScript.add_keyword(defender, "thorns", 5)
	var result: Dictionary = AttackRulesScript.apply_attack(state, "a", "d")
	assert_true(bool(result.ok), "attack ok")
	var event := _event_of(result, "thorns_triggered")
	assert_eq(int(event.get("value", -1)), 5, "raw value kept")
	assert_eq(int(event.get("damage", -1)), 0, "shield blocks damage")
	assert_true(bool(event.get("blocked", false)), "blocked true")
	assert_eq(int(event.get("hp_lost", -1)), 0, "no hp lost")
	assert_eq(attacker.hp, 40, "shield preserves hp")


func test_thorns_seq_increments_per_attack_batch() -> void:
	var state = _state()
	var attacker = _unit(state, "player", "a", Vector2i(2, 2), 40, 10)
	KeywordRulesScript.add_keyword(attacker, "windfury")
	attacker.add_enhancement(JINGANG)
	var defender = _unit(state, "enemy", "d", Vector2i(2, 3), 80, 2)
	KeywordRulesScript.add_keyword(defender, "thorns", 4)
	var first: Dictionary = AttackRulesScript.apply_attack(state, "a", "d")
	assert_true(bool(first.ok), "first attack ok")
	assert_eq(int(state.thorns_seq), 1, "first batch seq 1")
	var second: Dictionary = AttackRulesScript.apply_attack(state, "a", "d")
	assert_true(bool(second.ok), "windfury second attack ok")
	assert_eq(int(state.thorns_seq), 2, "second batch seq 2")
	assert_eq((state.thorns_events as Array).size(), 1, "latest batch replaces previous")
	var event: Dictionary = (state.thorns_events as Array)[0]
	assert_eq(int(event.get("damage", -1)), 2, "4 halved to 2")
	assert_true(bool(event.get("jingang_halved", false)), "halved flag")
