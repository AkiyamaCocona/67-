extends "res://tests/test_case.gd"

## 通用关键词「反击」counterattack（2026-12-28，decisions/0045）：
## - 实际掉血（hp_lost > 0）才触发；来源须为在场敌方单位（pending_death 仍可被反击）；
##   来源在画地为牢护罩内不反击；无视射程/嘲讽/隐身/active_side；致死仍反击。
## - 插入点：普攻 伤害→荆棘（荆棘实际掉血→被荆棘命中者反击原目标 trigger=thorns）→吸血
##   →受击者反击 trigger=attack→死亡检查；技能 伤害→受击者反击 trigger=skill→死亡检查。
## - 反击本体走完整普攻管线但 allow_counterattack=false（无链）；不耗行动/额度、
##   不置 acted/moved/attacks_made、不受召唤失调/定身限制、破隐；
##   火眼金睛标记口径（新口径，旧「不消费」已作废）：反击命中标记目标即消耗标记
##   （与普攻一致，避免同一标记在反击 + 下一次普攻各 +2 却只消耗一次）；不调 mark_attack；
##   不写 attack_events；公开事件恰好 12 字段、全量累积 seq == size。

const MatchStateScript = preload("res://core/model/match_state.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const AttackRulesScript = preload("res://core/rules/attack_rules.gd")
const AttackDamageRulesScript = preload("res://core/rules/attack_damage_rules.gd")
const AbilityRulesScript = preload("res://core/rules/ability_rules.gd")
const CombatResolutionScript = preload("res://core/rules/combat_resolution.gd")
const KeywordRulesScript = preload("res://core/rules/keyword_rules.gd")
const StarRulesScript = preload("res://core/rules/star_rules.gd")
const QishierRulesScript = preload("res://core/rules/qishier_rules.gd")
const ShenwaiRulesScript = preload("res://core/rules/shenwai_rules.gd")
const HaomaoRulesScript = preload("res://core/rules/haomao_rules.gd")


## 无 counterattack_events / counterattack_seq 属性的最小 stub state：验证 meta 兜底读写。
class MetaOnlyState extends RefCounted:
	var units: Dictionary = {}

	func find_unit(unit_id: String):
		return units.get(unit_id, null)

const STAR_SCALING := {"hp": [1.0, 2.0, 4.0], "atk": [1.0, 2.0, 4.0]}
const COUNTER_EVENT_KEYS := [
	"type", "attacker_id", "target_id", "trigger", "cell", "target_cell",
	"damage", "hp_lost", "blocked", "target_hp", "reflected", "ranged",
]
const QISHIER_ID := "monkey_enhance_qishier"


func _hero_def() -> Dictionary:
	return {
		"is_hero": true,
		"rarity": 0,
		"attack_pattern": "any",
		"move_pattern": "any",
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
			"deployment": {"player": {"rows": [6, 7]}, "enemy": {"rows": [0, 1]}},
			"hero_start": {"player": {"col": 3, "row": 7}, "enemy": {"col": 4, "row": 0}},
		}
	)
	assert_true(ok, "state setup")
	MatchFlowScript.start_match(state)
	return state


func _bao_def() -> Dictionary:
	return {
		"id": "bao_an",
		"is_hero": false,
		"rarity": 2,
		"attack_pattern": "any",
		"move_pattern": "orthogonal",
		"abilities": ["basic_attack"],
		"traits": ["counterattack"],
		"stats": {"hp": 12, "atk": 2, "mov": 1, "rng": 2},
		"flags": {"copyable": true, "sellable": true, "benchable": true},
	}


func _add_bao(state, side: String, id: String, cell: Vector2i, star := 1):
	var def := _bao_def()
	var unit = BattleUnitScript.new()
	unit.setup_from_data(id, "bao_an", def, side, cell, star)
	StarRulesScript.apply_to_unit(unit, def, STAR_SCALING)
	unit.entry_seq = state.next_entry_seq()
	state.get_player(side).add_unit(unit)
	assert_true(state.board.place(id, cell), "place " + id)
	return unit


func _add_unit(
	state, side: String, id: String, cell: Vector2i,
	hp := 40, atk := 5, rarity := 1, traits: Array = [],
	keyword_values: Dictionary = {}, rng := 1
):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(id, "test_piece", {
		"is_hero": false,
		"rarity": rarity,
		"attack_pattern": "any",
		"move_pattern": "orthogonal",
		"abilities": ["basic_attack"],
		"stats": {"hp": hp, "atk": atk, "mov": 3, "rng": rng},
		"traits": traits,
		"keyword_values": keyword_values,
	}, side, cell)
	unit.entry_seq = state.next_entry_seq()
	state.get_player(side).add_unit(unit)
	assert_true(state.board.place(id, cell), "place " + id)
	return unit


func _treasures() -> Dictionary:
	return {
		"dinghai_shenzhen": {
			"id": "dinghai_shenzhen",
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


func _ink_ability() -> Dictionary:
	return {
		"id": "hero_ink_general_skill",
		"type": "active",
		"gold_cost": 2,
		"target": {
			"selector": "enemy_non_hero", "pattern": "chebyshev",
			"range": 1, "max_targets": 1,
		},
		"effects": [{
			"type": "damage_max_hp_percent", "percent": 0.5, "rounding": "ceil",
		}],
	}


func _jade_ability() -> Dictionary:
	return {
		"id": "hero_jade_sovereign_skill",
		"type": "active",
		"gold_cost": 3,
		"target": {
			"selector": "enemy_non_hero", "pattern": "chebyshev",
			"range": 3, "max_targets": 1,
		},
		"effects": [
			{"type": "damage", "damage_type": "magic", "power": 0.0, "flat": 3},
			{"type": "ability_damage_bonus", "condition": "honorable_kill", "amount": 1},
		],
	}


func _assert_event_shape(event: Dictionary) -> void:
	assert_eq(event.size(), 12, "counterattack event has exactly 12 fields")
	for key in COUNTER_EVENT_KEYS:
		assert_true(event.has(key), "event has key %s" % key)
	assert_eq(str(event.get("type", "")), "counterattack", "event type counterattack")
	assert_false(event.has("ability_id"), "no ability_id field")
	assert_false(event.has("allow"), "no allow field")
	assert_false(event.has("direction"), "no direction field")


func test_basic_attack_triggers_counterattack_with_exact_event_fields() -> void:
	var state = _state()
	var bao = _add_bao(state, "enemy", "e_bao", Vector2i(2, 3))
	var attacker = _add_unit(state, "player", "a1", Vector2i(2, 2), 40, 5)
	var result: Dictionary = AttackRulesScript.apply_attack(state, "a1", "e_bao")
	assert_true(bool(result.ok), "attack ok")
	assert_eq(bao.hp, 7, "bao 12 - 5 = 7")
	assert_eq(attacker.hp, 38, "attacker 40 - 2 = 38")
	var events: Array = state.counterattack_events
	assert_eq(events.size(), 1, "one counterattack event")
	assert_eq(int(state.counterattack_seq), 1, "seq == size")
	var event: Dictionary = events[0]
	_assert_event_shape(event)
	assert_eq(str(event.get("attacker_id", "")), "e_bao", "attacker is the counterattacker")
	assert_eq(str(event.get("target_id", "")), "a1", "target is the damage source")
	assert_eq(str(event.get("trigger", "")), "attack", "trigger attack")
	assert_eq(event.get("cell"), Vector2i(2, 3), "cell is counterattacker position")
	assert_eq(event.get("target_cell"), Vector2i(2, 2), "target_cell is source position")
	assert_eq(int(event.get("damage", -1)), 2, "damage 2")
	assert_eq(int(event.get("hp_lost", -1)), 2, "hp_lost 2")
	assert_false(bool(event.get("blocked", true)), "not blocked")
	assert_eq(int(event.get("target_hp", -1)), 38, "target_hp 38")
	assert_eq(int(event.get("reflected", -1)), 0, "no reflection on counterattack")
	assert_true(bool(event.get("ranged", false)), "rng 2 => ranged true")
	assert_eq((result.get("counterattack_events", []) as Array).size(), 1, "result carries event")
	# 不写 attack_events：外层攻击 1 条，反击不追加。
	assert_eq((state.get_meta("attack_events", []) as Array).size(), 1, "one attack event")
	assert_eq(int(state.get_meta("attack_seq", 0)), 1, "attack seq 1")
	# 反击不算反击者行动、不记普攻次数。
	assert_false(bao.has_acted_this_turn, "counterattack does not mark acted")
	assert_eq(bao.attacks_made_this_turn, 0, "counterattack does not count as attack made")
	assert_true(attacker.has_acted_this_turn, "outer attacker still acted")
	assert_eq(attacker.attacks_made_this_turn, 1, "outer attacker attack count 1")


func test_counterattack_unaffected_by_sickness_immobilize_and_quotas() -> void:
	var state = _state()
	var bao = _add_bao(state, "enemy", "e_bao", Vector2i(2, 3))
	var attacker = _add_unit(state, "player", "a1", Vector2i(2, 2), 40, 5)
	bao.entered_board_this_turn = true
	bao.summoned_this_turn = true
	bao.add_timed_effect("immobilize", "enemy", 1, {
		"blocks": ["move", "attack", "action_skill", "free_skill"],
	})
	bao.enable_action_categories(["move", "attack", "action_skill"])
	var result: Dictionary = AttackRulesScript.apply_attack(state, "a1", "e_bao")
	assert_true(bool(result.ok), "attack ok")
	assert_eq((state.counterattack_events as Array).size(), 1, "sick/immobilized still counters")
	assert_eq(attacker.hp, 38, "source takes 2")
	assert_false(bao.has_acted_this_turn, "not acted")
	assert_eq(bao.attacks_made_this_turn, 0, "attacks_made unchanged")
	assert_eq(bao.moved_this_turn, false, "moved unchanged")
	assert_false(bao.action_skill_used_this_turn, "action skill flag unchanged")
	assert_eq(bao.action_quotas, {"move": true, "attack": true, "action_skill": true}, "quotas intact")


func test_hero_attacker_is_counterattacked_for_rarity_points() -> void:
	var state = _state()
	state.get_player("player").shop_level = 4
	var bao = _add_bao(state, "enemy", "e_bao", Vector2i(3, 6))
	var hero = state.get_hero("player")
	var result: Dictionary = AttackRulesScript.apply_attack(state, "player_hero", "e_bao")
	assert_true(bool(result.ok), "hero attack ok")
	assert_eq(bao.hp, 8, "hero 4 damage: 12 -> 8")
	assert_eq(hero.hp, 28, "hero 30 - rarity 2 = 28")
	var event: Dictionary = (state.counterattack_events as Array)[0]
	_assert_event_shape(event)
	assert_eq(str(event.get("attacker_id", "")), "e_bao", "attacker bao")
	assert_eq(str(event.get("target_id", "")), "player_hero", "target hero")
	assert_eq(str(event.get("trigger", "")), "attack", "trigger attack")
	assert_eq(int(event.get("damage", 0)), 2, "counter damage = bao rarity 2")
	assert_eq(int(event.get("hp_lost", 0)), 2, "hero hp lost 2")
	assert_eq(int(event.get("target_hp", -1)), 28, "target_hp hero 28")


func test_hero_with_counterattack_counterattacks_with_shop_level_damage() -> void:
	var state = _state()
	state.active_side = "enemy"
	var hero = state.get_hero("player")
	KeywordRulesScript.add_keyword(hero, "counterattack")
	state.get_player("player").shop_level = 3
	var attacker = _add_unit(state, "enemy", "e_atk", Vector2i(3, 6), 40, 5)
	var result: Dictionary = AttackRulesScript.apply_attack(state, "e_atk", "player_hero")
	assert_true(bool(result.ok), "attack ok")
	assert_eq(hero.hp, 29, "normal->hero deals rarity 1: 30 - 1 = 29")
	assert_eq(attacker.hp, 37, "hero counterattacks with shop level 3")
	var event: Dictionary = (state.counterattack_events as Array)[0]
	_assert_event_shape(event)
	assert_eq(str(event.get("attacker_id", "")), "player_hero", "hero is counterattacker")
	assert_eq(str(event.get("target_id", "")), "e_atk", "source is target")
	assert_eq(int(event.get("damage", 0)), 3, "hero damage = shop_level")
	assert_false(bool(event.get("ranged", true)), "hero rng 1 => melee")


func test_skill_triggers_counterattack_against_caster_hero() -> void:
	var ink_state = _state()
	ink_state.get_player("player").gold = 100
	var ink_bao = _add_bao(ink_state, "enemy", "e_bao", Vector2i(3, 6))
	var ink_result: Dictionary = AbilityRulesScript.apply_ability(
		ink_state, "player_hero", "e_bao", _ink_ability()
	)
	assert_true(bool(ink_result.ok), "ink skill ok")
	assert_eq(ink_bao.hp, 6, "ceil(12 * 0.5) = 6 skill damage: 12 -> 6")
	var ink_hero = ink_state.get_hero("player")
	assert_eq(ink_hero.hp, 28, "hero takes 2 from counterattack")
	assert_eq((ink_state.counterattack_events as Array).size(), 1, "one counter event (skill)")
	var ink_event: Dictionary = (ink_state.counterattack_events as Array)[0]
	_assert_event_shape(ink_event)
	assert_eq(str(ink_event.get("trigger", "")), "skill", "trigger skill")
	assert_eq(str(ink_event.get("attacker_id", "")), "e_bao", "bao counters")
	assert_eq(str(ink_event.get("target_id", "")), "player_hero", "caster is target")
	assert_eq(int(ink_event.get("damage", 0)), 2, "bao rarity 2 points")
	assert_eq(int(ink_event.get("target_hp", -1)), 28, "hero 28")
	assert_eq((ink_result.get("counterattack_events", []) as Array).size(), 1, "result field")
	assert_eq((ink_state.ability_events as Array).size(), 1, "ability_events unchanged")
	assert_eq(int(ink_state.ability_seq), 1, "ability seq 1")
	assert_eq(int(ink_state.get_player("player").gold), 98, "gold 100 - 2")

	var jade_state = _state()
	jade_state.get_player("player").gold = 100
	var jade_bao = _add_bao(jade_state, "enemy", "e_bao", Vector2i(3, 6))
	var jade_result: Dictionary = AbilityRulesScript.apply_ability(
		jade_state, "player_hero", "e_bao", _jade_ability()
	)
	assert_true(bool(jade_result.ok), "jade skill ok")
	assert_eq(jade_bao.hp, 9, "flat 3: 12 -> 9")
	assert_eq(jade_state.get_hero("player").hp, 28, "hero takes 2")
	assert_eq((jade_state.counterattack_events as Array).size(), 1, "one counter event (jade)")
	var jade_event: Dictionary = (jade_state.counterattack_events as Array)[0]
	assert_eq(str(jade_event.get("trigger", "")), "skill", "trigger skill")
	assert_eq(int(jade_event.get("damage", 0)), 2, "damage 2")


func test_skill_counterattack_can_kill_caster_hero_and_end_match() -> void:
	var state = _state()
	state.get_player("player").gold = 100
	var hero = state.get_hero("player")
	hero.hp = 2
	var bao = _add_bao(state, "enemy", "e_bao", Vector2i(3, 6))
	var result: Dictionary = AbilityRulesScript.apply_ability(
		state, "player_hero", "e_bao", _ink_ability()
	)
	assert_true(bool(result.ok), "skill ok")
	assert_eq(bao.hp, 6, "skill deals 6")
	assert_eq(str(result.get("winner", "")), "enemy", "caster hero death ends match")
	assert_true(state.is_match_over(), "match over")
	assert_eq((state.counterattack_events as Array).size(), 1, "one counter event")
	var event: Dictionary = (state.counterattack_events as Array)[0]
	assert_eq(str(event.get("trigger", "")), "skill", "trigger skill")
	assert_eq(int(event.get("target_hp", -1)), 0, "hero hp 0")
	assert_eq((state.ability_events as Array).size(), 1, "ability event still written")


func test_skill_lethal_damage_still_counterattacks_and_match_end_event() -> void:
	# 玉鸣把保安打到 HP<=0 → 保安仍反击（trigger=skill）；英雄存活时无胜者、保安死亡检查移除。
	var state = _state()
	state.get_player("player").gold = 100
	var bao = _add_bao(state, "enemy", "e_bao", Vector2i(3, 6))
	bao.hp = 3
	var result: Dictionary = AbilityRulesScript.apply_ability(
		state, "player_hero", "e_bao", _jade_ability()
	)
	assert_true(bool(result.ok), "jade skill ok")
	assert_eq(str(result.get("winner", "x")), "", "no winner while caster alive")
	assert_eq(state.get_hero("player").hp, 28, "lethal bao still counters for 2")
	assert_eq((state.counterattack_events as Array).size(), 1, "one counter event")
	var event: Dictionary = (state.counterattack_events as Array)[0]
	_assert_event_shape(event)
	assert_eq(str(event.get("trigger", "")), "skill", "trigger skill")
	assert_eq(int(event.get("target_hp", -1)), 28, "caster hero hp 28")
	assert_true(state.find_unit("e_bao") == null, "lethal victim removed after death check")

	# 玉鸣打死保安且反击击杀施法英雄 → winner 正确 + match_end 事件出现。
	var kill_state = _state()
	kill_state.get_player("player").gold = 100
	var kill_bao = _add_bao(kill_state, "enemy", "e_bao", Vector2i(3, 6))
	kill_bao.hp = 3
	kill_state.get_hero("player").hp = 2
	var kill_result: Dictionary = AbilityRulesScript.apply_ability(
		kill_state, "player_hero", "e_bao", _jade_ability()
	)
	assert_true(bool(kill_result.ok), "lethal jade skill ok")
	assert_eq(str(kill_result.get("winner", "")), "enemy", "hero caster dead => enemy wins")
	assert_true(kill_state.is_match_over(), "match over")
	var end_event := {}
	for raw in kill_result.get("events", []):
		if typeof(raw) == TYPE_DICTIONARY \
			and str((raw as Dictionary).get("type", "")) == "match_end":
			end_event = raw
	assert_eq(str(end_event.get("winner", "")), "enemy", "match_end event carries winner")
	assert_eq((kill_state.counterattack_events as Array).size(), 1, "counter still happened")
	var kill_event: Dictionary = (kill_state.counterattack_events as Array)[0]
	assert_eq(int(kill_event.get("target_hp", -1)), 0, "hero hp 0")
	assert_eq(str(kill_event.get("trigger", "")), "skill", "trigger skill")


func test_ability_counterattack_nested_thorns_recorded_to_state() -> void:
	var state = _state()
	state.get_player("player").gold = 100
	var bao = _add_bao(state, "enemy", "e_bao", Vector2i(3, 6))
	var hero = state.get_hero("player")
	hero.set_keyword("thorns", 1)
	var result: Dictionary = AbilityRulesScript.apply_ability(
		state, "player_hero", "e_bao", _ink_ability()
	)
	assert_true(bool(result.ok), "skill ok")
	var event: Dictionary = (state.counterattack_events as Array)[0]
	assert_eq(int(event.get("reflected", -1)), 1, "counterattacker takes thorns 1")
	assert_eq(bao.hp, 5, "12 - 6 skill - 1 thorns = 5")
	assert_eq(hero.hp, 28, "hero 30 - 2 = 28")
	assert_eq(int(state.thorns_seq), 1, "nested thorns seq 1")
	var batch: Array = state.thorns_events
	assert_eq(batch.size(), 1, "single thorns event from nested counter")
	var thorn: Dictionary = batch[0]
	assert_eq(str(thorn.get("source_id", "")), "player_hero", "thorns owner hero")
	assert_eq(str(thorn.get("target_id", "")), "e_bao", "reflected onto counterattacker")
	assert_eq(int(thorn.get("value", 0)), 1, "value 1")
	assert_eq(int(thorn.get("hp_lost", 0)), 1, "hp lost 1")
	assert_eq(thorn.get("cell", {}), {"col": 3, "row": 6}, "cell is counterattacker pos")


func test_thorns_reflect_triggers_counterattack_with_thorns_trigger() -> void:
	var state = _state()
	var bao = _add_bao(state, "player", "p_bao", Vector2i(2, 2))
	var target = _add_unit(
		state, "enemy", "e_thorn", Vector2i(2, 3), 40, 1, 1,
		["thorns"], {"thorns": 1}
	)
	var result: Dictionary = AttackRulesScript.apply_attack(state, "p_bao", "e_thorn")
	assert_true(bool(result.ok), "attack ok")
	assert_eq(target.hp, 36, "40 - 2 outer - 2 counter = 36")
	assert_eq(bao.hp, 10, "12 - 1 outer thorns - 1 nested thorns = 10")
	var events: Array = state.counterattack_events
	assert_eq(events.size(), 1, "one counter event (thorns)")
	var event: Dictionary = events[0]
	_assert_event_shape(event)
	assert_eq(str(event.get("trigger", "")), "thorns", "trigger thorns")
	assert_eq(str(event.get("attacker_id", "")), "p_bao", "counterattacker bao")
	assert_eq(str(event.get("target_id", "")), "e_thorn", "target is thorns owner")
	assert_eq(int(event.get("damage", 0)), 2, "counter damage 2")
	assert_eq(int(event.get("hp_lost", 0)), 2, "hp lost 2")
	assert_eq(int(event.get("target_hp", -1)), 36, "target hp 36")
	assert_eq(int(event.get("reflected", -1)), 1, "counter itself ate 1 thorns")
	assert_eq(int(result.get("reflected", -1)), 1, "outer attack reflected 1")
	assert_eq((state.thorns_events as Array).size(), 2, "outer + nested thorns events")
	assert_eq(int(state.thorns_seq), 1, "one thorns batch")


func test_nested_thorns_from_counterattack_uses_counterattacker_cell() -> void:
	var state = _state()
	var bao = _add_bao(state, "enemy", "e_bao", Vector2i(2, 3))
	var attacker = _add_unit(
		state, "player", "a1", Vector2i(2, 2), 40, 5, 1,
		["thorns"], {"thorns": 1}
	)
	var result: Dictionary = AttackRulesScript.apply_attack(state, "a1", "e_bao")
	assert_true(bool(result.ok), "attack ok")
	assert_eq(attacker.hp, 38, "a1 40 - 2 = 38")
	assert_eq(bao.hp, 6, "12 - 5 - 1 thorns = 6")
	var events: Array = state.counterattack_events
	assert_eq(events.size(), 1, "one counter event")
	var event: Dictionary = events[0]
	assert_eq(int(event.get("reflected", -1)), 1, "counterattacker takes thorns 1")
	assert_eq(int(event.get("hp_lost", 0)), 2, "source loses 2")
	assert_eq(int(event.get("target_hp", -1)), 38, "source hp 38")
	assert_eq(int(result.get("reflected", -1)), 0, "outer attack has no thorns on target")
	assert_eq(int(state.thorns_seq), 1, "nested thorns batch seq 1")
	var batch: Array = state.thorns_events
	assert_eq(batch.size(), 1, "one nested thorns event")
	var thorn: Dictionary = batch[0]
	assert_eq(str(thorn.get("source_id", "")), "a1", "thorns owner a1")
	assert_eq(str(thorn.get("target_id", "")), "e_bao", "reflect target bao")
	assert_eq(thorn.get("cell", {}), {"col": 2, "row": 3}, "cell is counterattacker (bao) cell")


func test_no_counterattack_when_blocked_immune_or_zero_damage() -> void:
	# 圣盾挡下（hp_lost=0）不触发；破盾后下一次触发。
	var shield_state = _state()
	var shield_bao = _add_bao(shield_state, "enemy", "e_bao", Vector2i(2, 3))
	KeywordRulesScript.add_keyword(shield_bao, "divine_shield")
	var attacker = _add_unit(shield_state, "player", "a1", Vector2i(2, 2), 40, 5)
	var first: Dictionary = AttackRulesScript.apply_attack(shield_state, "a1", "e_bao")
	assert_true(bool(first.ok), "shielded attack ok")
	assert_true(bool(first.blocked), "hit blocked by shield")
	assert_eq(shield_bao.hp, 12, "no hp lost")
	assert_eq((shield_state.counterattack_events as Array).size(), 0, "blocked => no counter")
	assert_false(shield_bao.has_trait("divine_shield"), "shield broke")
	attacker.begin_turn()
	var second: Dictionary = AttackRulesScript.apply_attack(shield_state, "a1", "e_bao")
	assert_true(bool(second.ok), "second attack ok")
	assert_eq((shield_state.counterattack_events as Array).size(), 1, "next hit triggers counter")
	assert_eq(attacker.hp, 38, "source takes 2")

	# 画地为牢护罩免疫（hp_lost=0）不触发（直接走 resolution；apply_attack 会拒绝选中罩内目标）。
	var immune_state = _state()
	var immune_bao = _add_bao(immune_state, "enemy", "e_bao", Vector2i(2, 3))
	immune_bao.add_timed_effect("protection_shield", "enemy", 2, {})
	var immune_attacker = _add_unit(immune_state, "player", "a1", Vector2i(2, 2), 40, 5)
	var immune_res: Dictionary = CombatResolutionScript.resolve_basic_attack(
		immune_state, immune_attacker, immune_bao, 5
	)
	assert_true(bool(immune_res.get("immune", false)), "shield immune")
	assert_eq((immune_state.counterattack_events as Array).size(), 0, "immune => no counter")

	# 原始伤害 0（hp_lost=0）不触发。
	var zero_state = _state()
	var zero_bao = _add_bao(zero_state, "enemy", "e_bao", Vector2i(2, 3))
	var zero_attacker = _add_unit(zero_state, "player", "a1", Vector2i(2, 2), 40, 5)
	CombatResolutionScript.resolve_basic_attack(zero_state, zero_attacker, zero_bao, 0)
	assert_eq((zero_state.counterattack_events as Array).size(), 0, "zero damage => no counter")


func test_source_inside_protection_shield_is_not_counterattacked() -> void:
	var state = _state()
	var bao = _add_bao(state, "enemy", "e_bao", Vector2i(2, 3))
	var attacker = _add_unit(state, "player", "a1", Vector2i(2, 2), 40, 5)
	attacker.add_timed_effect("protection_shield", "player", 2, {})
	var result: Dictionary = AttackRulesScript.apply_attack(state, "a1", "e_bao")
	assert_true(bool(result.ok), "shielded attacker can attack")
	assert_eq(bao.hp, 7, "bao still takes 5")
	assert_eq((state.counterattack_events as Array).size(), 0, "shielded source => no counter")
	assert_eq(int(state.counterattack_seq), 0, "seq stays 0")
	var direct: Dictionary = CombatResolutionScript.try_counterattack(
		state, bao, attacker, "attack"
	)
	assert_true(direct.is_empty(), "try_counterattack rejects shielded source")


func test_counterattack_rejected_when_source_or_victim_invalid() -> void:
	var state = _state()
	var bao = _add_bao(state, "enemy", "e_bao", Vector2i(2, 3))
	var source = _add_unit(state, "player", "a1", Vector2i(2, 2), 40, 5)
	# 非法 trigger。
	assert_true(
		CombatResolutionScript.try_counterattack(state, bao, source, "bogus").is_empty(),
		"illegal trigger rejected"
	)
	# 同阵营来源。
	var ally = _add_unit(state, "enemy", "e_ally", Vector2i(3, 3), 40, 5)
	assert_true(
		CombatResolutionScript.try_counterattack(state, bao, ally, "attack").is_empty(),
		"same-side source rejected"
	)
	# 来源已移除（不在 find_unit）。
	state.board.remove_at(source.pos)
	state.get_player("player").remove_unit("a1")
	assert_true(
		CombatResolutionScript.try_counterattack(state, bao, source, "attack").is_empty(),
		"removed source rejected"
	)
	# 来源 alive=false。
	var dead_source = _add_unit(state, "player", "a2", Vector2i(1, 2), 40, 5)
	dead_source.alive = false
	assert_true(
		CombatResolutionScript.try_counterattack(state, bao, dead_source, "attack").is_empty(),
		"dead source rejected"
	)
	# 反击者已不存活。
	var live_source = _add_unit(state, "player", "a3", Vector2i(2, 2), 40, 5)
	bao.alive = false
	assert_true(
		CombatResolutionScript.try_counterattack(state, bao, live_source, "attack").is_empty(),
		"dead victim rejected"
	)
	# 空参数。
	assert_true(
		CombatResolutionScript.try_counterattack(null, bao, live_source, "attack").is_empty(),
		"null state rejected"
	)
	assert_eq((state.counterattack_events as Array).size(), 0, "no events recorded")
	assert_eq(int(state.counterattack_seq), 0, "seq stays 0")


func test_lethal_damage_still_counterattacks_and_source_can_die() -> void:
	var state = _state()
	var bao = _add_bao(state, "enemy", "e_bao", Vector2i(2, 3))
	bao.hp = 2
	var attacker = _add_unit(state, "player", "a1", Vector2i(2, 2), 40, 5)
	var result: Dictionary = AttackRulesScript.apply_attack(state, "a1", "e_bao")
	assert_true(bool(result.ok), "lethal attack ok")
	assert_eq(attacker.hp, 38, "lethal victim still counters")
	assert_eq((state.counterattack_events as Array).size(), 1, "one event")
	assert_true(state.find_unit("e_bao") == null, "victim removed after death check")

	var kill_state = _state()
	_add_bao(kill_state, "enemy", "e_bao", Vector2i(2, 3))
	var doomed = _add_unit(kill_state, "player", "a1", Vector2i(2, 2), 2, 5)
	var kill_result: Dictionary = AttackRulesScript.apply_attack(kill_state, "a1", "e_bao")
	assert_true(bool(kill_result.ok), "attack ok")
	assert_eq(int((kill_state.counterattack_events as Array)[0].get("target_hp", -1)), 0, "target hp 0")
	assert_true(kill_state.find_unit("a1") == null, "source killed by counterattack is removed")
	assert_true(doomed.hp <= 0, "source hp <= 0")


func test_source_already_pending_death_can_still_be_counterattacked() -> void:
	var state = _state()
	var bao = _add_bao(state, "enemy", "e_bao", Vector2i(2, 3))
	KeywordRulesScript.add_keyword(bao, "thorns", 1)
	var attacker = _add_unit(state, "player", "a1", Vector2i(2, 2), 1, 5)
	var result: Dictionary = AttackRulesScript.apply_attack(state, "a1", "e_bao")
	assert_true(bool(result.ok), "attack ok")
	assert_true(attacker.hp <= 0, "source dropped to <= 0 via thorns before counter")
	assert_eq((state.counterattack_events as Array).size(), 1, "pending-death source still countered")
	var event: Dictionary = (state.counterattack_events as Array)[0]
	assert_eq(str(event.get("attacker_id", "")), "e_bao", "bao counters")
	assert_eq(str(event.get("target_id", "")), "a1", "target pending-death source")
	assert_eq(str(event.get("trigger", "")), "attack", "trigger attack")
	assert_eq(int(event.get("target_hp", -1)), 0, "target hp reported 0")
	assert_true(state.find_unit("a1") == null, "pending-death source removed at batch end")


func test_counterattack_can_kill_hero_source_and_end_match() -> void:
	var state = _state()
	state.active_side = "enemy"
	state.get_player("enemy").shop_level = 3
	var enemy_hero = state.get_hero("enemy")
	enemy_hero.hp = 2
	var bao = _add_bao(state, "player", "p_bao", Vector2i(4, 1))
	var result: Dictionary = AttackRulesScript.apply_attack(state, "enemy_hero", "p_bao")
	assert_true(bool(result.ok), "enemy hero attack ok")
	assert_eq(str(result.get("winner", "")), "player", "hero death ends match")
	assert_true(state.is_match_over(), "match over")
	assert_eq(bao.hp, 9, "bao 12 - 3 = 9")
	var event: Dictionary = (state.counterattack_events as Array)[0]
	assert_eq(str(event.get("attacker_id", "")), "p_bao", "bao counters")
	assert_eq(str(event.get("target_id", "")), "enemy_hero", "target is hero source")
	assert_eq(int(event.get("target_hp", -1)), 0, "hero hp 0")
	assert_eq(int(event.get("damage", 0)), 2, "bao rarity 2 points")


func test_shenwai_clone_auto_attack_triggers_counterattack_on_clone() -> void:
	var state = _state()
	var bao = _add_bao(state, "enemy", "e_bao", Vector2i(5, 6))
	var clone = BattleUnitScript.new()
	clone.setup_from_data("c_clone", "monkey_king_clone", {
		"is_hero": false,
		"rarity": 1,
		"attack_pattern": "any",
		"move_pattern": "orthogonal",
		"abilities": [],
		"traits": [],
		"stats": {"hp": 20, "atk": 3, "mov": 1, "rng": 2},
	}, "player", Vector2i(5, 5))
	clone.shenwai_caster_id = "p_caster"
	clone.entry_seq = state.next_entry_seq()
	state.get_player("player").add_unit(clone)
	assert_true(state.board.place("c_clone", Vector2i(5, 5)), "place clone")
	var abilities := {
		"monkey_enhance_shenwaihuashen": {
			"id": "monkey_enhance_shenwaihuashen",
			"type": "enhancement",
			"effects": [{
				"type": "shenwai_clones", "attack_radius": 2, "honor_taunt": true,
			}],
		},
	}
	var attack_events: Array = ShenwaiRulesScript.auto_attack(state, "player", null, abilities)
	assert_eq(attack_events.size(), 1, "clone auto attack resolved once")
	assert_eq(bao.hp, 9, "bao 12 - 3 clone attack = 9")
	assert_eq(clone.hp, 18, "clone 20 - 2 counter = 18")
	var events: Array = state.counterattack_events
	assert_eq(events.size(), 1, "one counterattack event from clone attack")
	var event: Dictionary = events[0]
	_assert_event_shape(event)
	assert_eq(str(event.get("attacker_id", "")), "e_bao", "bao counters")
	assert_eq(str(event.get("target_id", "")), "c_clone", "clone is counterattack target")
	assert_eq(str(event.get("trigger", "")), "attack", "trigger attack")
	assert_eq(int(event.get("damage", 0)), 2, "bao atk 2")
	assert_eq(int(event.get("hp_lost", 0)), 2, "clone hp lost 2")
	assert_eq(int(event.get("target_hp", -1)), 18, "clone hp 18 reported")
	assert_eq(int(state.counterattack_seq), 1, "seq 1")


func test_windfury_two_attacks_each_trigger_counterattack() -> void:
	var state = _state()
	var bao = _add_bao(state, "enemy", "e_bao", Vector2i(2, 3))
	var attacker = _add_unit(
		state, "player", "a1", Vector2i(2, 2), 40, 4, 1, ["windfury"]
	)
	var first: Dictionary = AttackRulesScript.apply_attack(state, "a1", "e_bao")
	assert_true(bool(first.ok), "first attack ok")
	var second: Dictionary = AttackRulesScript.apply_attack(state, "a1", "e_bao")
	assert_true(bool(second.ok), "windfury second attack ok")
	assert_eq(attacker.attacks_made_this_turn, 2, "windfury attacks made 2")
	assert_eq(bao.hp, 4, "12 - 4 - 4 = 4")
	assert_eq(attacker.hp, 36, "40 - 2 - 2 = 36")
	var events: Array = state.counterattack_events
	assert_eq(events.size(), 2, "two counter events")
	assert_eq(int(state.counterattack_seq), 2, "seq == 2")
	assert_eq(int((events[1] as Dictionary).get("target_hp", -1)), 36, "second event target_hp 36")


func test_mutual_counterattack_does_not_chain() -> void:
	var state = _state()
	var bao = _add_bao(state, "enemy", "e_bao", Vector2i(2, 3))
	var attacker = _add_unit(
		state, "player", "a1", Vector2i(2, 2), 40, 5, 1, ["counterattack"]
	)
	var result: Dictionary = AttackRulesScript.apply_attack(state, "a1", "e_bao")
	assert_true(bool(result.ok), "attack ok")
	assert_eq((state.counterattack_events as Array).size(), 1, "only one counter (no chain)")
	assert_eq(bao.hp, 7, "bao 12 - 5 = 7")
	assert_eq(attacker.hp, 38, "attacker 40 - 2 = 38")
	var event: Dictionary = (state.counterattack_events as Array)[0]
	assert_eq(str(event.get("attacker_id", "")), "e_bao", "only the defender counters")
	assert_eq(attacker.attacks_made_this_turn, 1, "counter does not add attacker attacks")


func test_counterattack_ignores_range_taunt_stealth_and_breaks_own_stealth() -> void:
	var state = _state()
	var bao = _add_bao(state, "enemy", "e_bao", Vector2i(3, 6))
	var source = _add_unit(state, "player", "a1", Vector2i(0, 1), 40, 5)
	KeywordRulesScript.add_keyword(source, "taunt")
	bao.begin_stealth(3)
	assert_true(bao.is_stealthed(), "victim starts stealthed")
	var result: Dictionary = CombatResolutionScript.try_counterattack(state, bao, source, "attack")
	assert_false(result.is_empty(), "counterattack lands regardless of range/taunt/stealth")
	var event: Dictionary = result.get("public_event", {})
	_assert_event_shape(event)
	assert_eq(int(event.get("hp_lost", -1)), 2, "source takes 2 at distance 5")
	assert_false(bao.is_stealthed(), "counterattack breaks the counterattacker's stealth")
	assert_eq(source.hp, 38, "source hp 38")
	assert_eq(state.active_side, "player", "victim need not be active side")


func test_counterattack_consumes_huoyan_mark_when_target_matches() -> void:
	# 新口径（reviewer S6；旧「反击不消耗火眼标记」作废）：
	# 拥有反击且有火眼标记的单位被标记目标攻击 → 反击本次含 +2，且命中后消耗标记；
	# 之后该单位的下一次普通普攻不再享受 +2。
	var state = _state()
	var bao = _add_bao(state, "enemy", "e_bao", Vector2i(2, 3))
	var attacker = _add_unit(state, "player", "a1", Vector2i(2, 2), 40, 5)
	bao.begin_mark("a1", 3)
	assert_true(bao.has_mark(), "mark active before attack")
	var result: Dictionary = AttackRulesScript.apply_attack(state, "a1", "e_bao")
	assert_true(bool(result.ok), "attack ok")
	assert_eq((state.counterattack_events as Array).size(), 1, "counter happened")
	var event: Dictionary = (state.counterattack_events as Array)[0]
	assert_eq(int(event.get("damage", -1)), 4, "counter 2 + 2 mark bonus = 4")
	assert_eq(attacker.hp, 36, "source took 4")
	assert_false(bao.has_mark(), "mark consumed by counterattack hit")
	assert_eq(bao.mark_target_id(), "", "mark target cleared")
	assert_eq(bao.mark_remaining_turns(), 0, "mark remaining 0")
	# 之后保安普通普攻同一目标：不再有 +2。
	state.active_side = "enemy"
	var follow_up: Dictionary = AttackRulesScript.apply_attack(state, "e_bao", "a1")
	assert_true(bool(follow_up.ok), "bao follow-up basic attack ok")
	assert_eq(int(follow_up.get("damage", -1)), 2, "no mark bonus after consumed")
	assert_eq(attacker.hp, 34, "36 - 2 = 34")
	assert_eq((state.counterattack_events as Array).size(), 1, "follow-up attack adds no counter")


func test_counterattack_preserves_huoyan_mark_for_other_target_or_no_mark() -> void:
	# 反击打的是未标记目标（或无标记）→ 不消耗标记（保持原行为）。
	var other_state = _state()
	var bao = _add_bao(other_state, "enemy", "e_bao", Vector2i(2, 3))
	var attacker = _add_unit(other_state, "player", "a1", Vector2i(2, 2), 40, 5)
	bao.begin_mark("other_unit", 3)
	var result: Dictionary = AttackRulesScript.apply_attack(other_state, "a1", "e_bao")
	assert_true(bool(result.ok), "attack ok")
	var event: Dictionary = (other_state.counterattack_events as Array)[0]
	assert_eq(int(event.get("damage", -1)), 2, "no bonus against unmarked target")
	assert_eq(attacker.hp, 38, "source took 2")
	assert_eq(bao.mark_target_id(), "other_unit", "mark for another target preserved")
	assert_eq(bao.mark_remaining_turns(), 3, "mark remaining turns preserved")

	var no_mark_state = _state()
	_add_bao(no_mark_state, "enemy", "e_bao", Vector2i(2, 3))
	var no_mark_attacker = _add_unit(no_mark_state, "player", "a1", Vector2i(2, 2), 40, 5)
	var no_mark_result: Dictionary = AttackRulesScript.apply_attack(
		no_mark_state, "a1", "e_bao"
	)
	assert_true(bool(no_mark_result.ok), "attack ok")
	assert_eq(int((no_mark_state.counterattack_events as Array)[0].get("damage", -1)), 2, "plain 2")
	assert_eq(no_mark_attacker.hp, 38, "source took 2")
	assert_false(no_mark_state.find_unit("e_bao").has_mark(), "still no mark")


func test_counterattack_blocked_by_source_divine_shield() -> void:
	var state = _state()
	var bao = _add_bao(state, "enemy", "e_bao", Vector2i(2, 3))
	var attacker = _add_unit(state, "player", "a1", Vector2i(2, 2), 40, 5)
	KeywordRulesScript.add_keyword(attacker, "divine_shield")
	var result: Dictionary = AttackRulesScript.apply_attack(state, "a1", "e_bao")
	assert_true(bool(result.ok), "attack ok")
	assert_eq(attacker.hp, 40, "counter blocked by shield")
	assert_false(attacker.has_trait("divine_shield"), "shield breaks on counter")
	var event: Dictionary = (state.counterattack_events as Array)[0]
	_assert_event_shape(event)
	assert_true(bool(event.get("blocked", false)), "blocked flag")
	assert_eq(int(event.get("damage", -1)), 0, "reported damage 0")
	assert_eq(int(event.get("hp_lost", -1)), 0, "hp lost 0")
	assert_eq(int(event.get("target_hp", -1)), 40, "target hp unchanged")


func test_counterattacker_lifesteal_heals_by_actual_hp_lost() -> void:
	var state = _state()
	var bao = _add_bao(state, "enemy", "e_bao", Vector2i(2, 3))
	KeywordRulesScript.add_keyword(bao, "lifesteal")
	bao.hp = 10
	var attacker = _add_unit(state, "player", "a1", Vector2i(2, 2), 40, 5)
	var result: Dictionary = AttackRulesScript.apply_attack(state, "a1", "e_bao")
	assert_true(bool(result.ok), "attack ok")
	assert_eq(bao.hp, 7, "10 - 5 + 2 heal = 7")
	assert_eq(attacker.hp, 38, "source 40 - 2 = 38")
	assert_eq(int((state.counterattack_events as Array)[0].get("hp_lost", -1)), 2, "hp_lost 2")


func test_counterattack_seq_accumulates_and_start_match_clears() -> void:
	var state = _state()
	_add_bao(state, "enemy", "e_bao", Vector2i(2, 3))
	var attacker = _add_unit(state, "player", "a1", Vector2i(2, 2), 40, 5)
	AttackRulesScript.apply_attack(state, "a1", "e_bao")
	attacker.begin_turn()
	AttackRulesScript.apply_attack(state, "a1", "e_bao")
	var events: Array = state.counterattack_events
	assert_eq(events.size(), 2, "two accumulated events")
	assert_eq(int(state.counterattack_seq), events.size(), "seq == events.size()")
	assert_eq(int((events[0] as Dictionary).get("target_hp", -1)), 38, "first event target_hp 38")
	assert_eq(int((events[1] as Dictionary).get("target_hp", -1)), 36, "second event target_hp 36")
	assert_eq((state.get_meta("counterattack_events", []) as Array).size(), 2, "meta events mirrored")
	assert_eq(int(state.get_meta("counterattack_seq", -1)), 2, "meta seq mirrored")

	MatchFlowScript.start_match(state)
	assert_eq((state.counterattack_events as Array).size(), 0, "start_match clears events property")
	assert_eq(int(state.counterattack_seq), 0, "start_match clears seq property")
	assert_eq(
		CombatResolutionScript.recorded_counterattack_events(state).size(), 0,
		"recorded_counterattack_events empty after start_match"
	)
	assert_eq(
		(state.get_meta("counterattack_events", ["sentinel"]) as Array).size(), 0,
		"start_match clears meta events to []"
	)
	assert_eq(int(state.get_meta("counterattack_seq", -1)), 0, "start_match clears meta seq to 0")
	# clear_counterattack_events 属性 + meta 同步清 [] / 0（直接调用也一致）。
	CombatResolutionScript.record_counterattack_event(state, (events[0] as Dictionary).duplicate(true))
	CombatResolutionScript.clear_counterattack_events(state)
	assert_eq((state.counterattack_events as Array).size(), 0, "clear clears events property")
	assert_eq(int(state.counterattack_seq), 0, "clear clears seq property")
	assert_eq((state.get_meta("counterattack_events", null) as Array).size(), 0, "clear clears meta events")
	assert_eq(int(state.get_meta("counterattack_seq", -1)), 0, "clear clears meta seq")
	var fresh = _state()
	assert_eq((fresh.counterattack_events as Array).size(), 0, "setup initializes events empty")
	assert_eq(int(fresh.counterattack_seq), 0, "setup initializes seq 0")


func test_meta_only_stub_state_record_and_try_counterattack_fallback() -> void:
	var stub = MetaOnlyState.new()
	assert_false("counterattack_events" in stub, "stub has no counterattack_events property")
	var bao = BattleUnitScript.new()
	bao.setup_from_data("e_bao", "bao_an", _bao_def(), "enemy", Vector2i(2, 3))
	var source = BattleUnitScript.new()
	source.setup_from_data("a1", "test_piece", {
		"is_hero": false,
		"rarity": 1,
		"attack_pattern": "any",
		"move_pattern": "orthogonal",
		"abilities": ["basic_attack"],
		"stats": {"hp": 40, "atk": 5, "mov": 3, "rng": 1},
	}, "player", Vector2i(2, 2))
	stub.units["e_bao"] = bao
	stub.units["a1"] = source
	var result: Dictionary = CombatResolutionScript.try_counterattack(stub, bao, source, "attack")
	assert_false(result.is_empty(), "try_counterattack works on meta-only stub")
	assert_false("counterattack_events" in stub, "no property created on stub")
	assert_eq(source.hp, 38, "source took 2")
	assert_eq(CombatResolutionScript.recorded_counterattack_events(stub).size(), 1, "meta read 1")
	assert_eq(
		(stub.get_meta("counterattack_events", []) as Array).size(), 1,
		"meta events 1"
	)
	assert_eq(int(stub.get_meta("counterattack_seq", -1)), 1, "meta seq 1")
	var first: Dictionary = CombatResolutionScript.recorded_counterattack_events(stub)[0]
	assert_eq(int(first.get("damage", -1)), 2, "meta event damage 2")
	# 再写一条：seq == events.size() 一致，且属性仍不存在。
	var extra := {
		"type": "counterattack", "attacker_id": "e_bao", "target_id": "a1",
		"trigger": "attack", "cell": Vector2i(2, 3), "target_cell": Vector2i(2, 2),
		"damage": 2, "hp_lost": 2, "blocked": false, "target_hp": 36,
		"reflected": 0, "ranged": true,
	}
	CombatResolutionScript.record_counterattack_event(stub, extra)
	assert_eq(CombatResolutionScript.recorded_counterattack_events(stub).size(), 2, "meta events 2")
	assert_eq(int(stub.get_meta("counterattack_seq", -1)), 2, "meta seq == size 2")
	CombatResolutionScript.clear_counterattack_events(stub)
	assert_eq(CombatResolutionScript.recorded_counterattack_events(stub).size(), 0, "cleared events")
	assert_eq(
		(stub.get_meta("counterattack_events", ["sentinel"]) as Array).size(), 0,
		"meta events cleared to []"
	)
	assert_eq(int(stub.get_meta("counterattack_seq", -1)), 0, "meta seq cleared to 0")


func test_attack_damage_rules_matches_attack_rules() -> void:
	var state = _state()
	state.get_player("player").shop_level = 3
	var bao = _add_bao(state, "enemy", "e_bao", Vector2i(3, 6))
	var hero = state.get_hero("player")
	var enemy_hero = state.get_hero("enemy")
	var attacker = _add_unit(state, "player", "a1", Vector2i(2, 2), 40, 5, 2)
	# 普通 → 普通。
	assert_eq(
		AttackRulesScript.damage_for(state, attacker, bao),
		AttackDamageRulesScript.attack_damage_for(state, attacker, bao),
		"normal->normal equal"
	)
	assert_eq(AttackDamageRulesScript.attack_damage_for(state, attacker, bao), 5, "raw = atk")
	# 宝器真伤类型同源透传。
	attacker.equip_treasure("dinghai_shenzhen")
	assert_eq(
		AttackRulesScript.damage_for(state, attacker, bao, _treasures()),
		AttackDamageRulesScript.attack_damage_for(state, attacker, bao, _treasures()),
		"treasure normal->normal equal"
	)
	attacker.equip_treasure("")
	# 普通 → 英雄 = rarity。
	assert_eq(
		AttackRulesScript.damage_for(state, attacker, enemy_hero),
		AttackDamageRulesScript.attack_damage_for(state, attacker, enemy_hero),
		"normal->hero equal"
	)
	assert_eq(AttackDamageRulesScript.attack_damage_for(state, attacker, enemy_hero), 2, "rarity 2")
	# 英雄 → 普通 / 英雄 = 商店等级。
	assert_eq(
		AttackRulesScript.damage_for(state, hero, bao),
		AttackDamageRulesScript.attack_damage_for(state, hero, bao),
		"hero->normal equal"
	)
	assert_eq(AttackDamageRulesScript.attack_damage_for(state, hero, bao), 3, "shop level 3")
	assert_eq(
		AttackRulesScript.damage_for(state, hero, enemy_hero),
		AttackDamageRulesScript.attack_damage_for(state, hero, enemy_hero),
		"hero->hero equal"
	)
	assert_eq(
		AttackRulesScript.hero_damage_for(state, hero),
		AttackDamageRulesScript.hero_damage_for(state, hero),
		"hero_damage_for equal"
	)
	# null 守卫。
	assert_eq(AttackDamageRulesScript.attack_damage_for(state, null, bao), 0, "null attacker")
	assert_eq(AttackDamageRulesScript.attack_damage_for(state, attacker, null), 0, "null target")
	assert_eq(AttackDamageRulesScript.hero_damage_for(null, hero), 0, "null state hero dmg")
	assert_eq(AttackDamageRulesScript.hero_damage_for(state, null), 0, "null attacker hero dmg")


func test_counterattack_true_damage_treasure_skips_damage_cut_and_ranged_flag() -> void:
	# 正例：反击者装备定海神针（真伤）→ 反击 raw 走真伤跳过目标 damage_cut；宝器加值后 rng>1。
	var state = _state()
	var bao = _add_bao(state, "enemy", "e_bao", Vector2i(2, 3))
	bao.equip_treasure("dinghai_shenzhen")
	var attacker = _add_unit(state, "player", "a1", Vector2i(2, 2), 40, 5)
	attacker.set_keyword("damage_cut", 5)
	var result: Dictionary = AttackRulesScript.apply_attack(
		state, "a1", "e_bao", _treasures()
	)
	assert_true(bool(result.ok), "attack ok")
	assert_eq(bao.hp, 7, "bao 12 - 5 = 7")
	assert_eq(attacker.hp, 38, "true-damage counter 2 skips damage_cut 5 (40 -> 38)")
	var event: Dictionary = (state.counterattack_events as Array)[0]
	assert_eq(int(event.get("damage", -1)), 2, "true damage raw 2 uncut")
	assert_eq(int(event.get("hp_lost", -1)), 2, "hp_lost 2")
	assert_true(bool(event.get("ranged", false)), "treasure range bonus => effective rng 3 > 1")

	# 对照：无宝器同场景受 damage_cut 5 限制 → 2 被减到最低 1；保安基础 rng 2 仍 ranged。
	var control = _state()
	_add_bao(control, "enemy", "e_bao", Vector2i(2, 3))
	var control_attacker = _add_unit(control, "player", "a1", Vector2i(2, 2), 40, 5)
	control_attacker.set_keyword("damage_cut", 5)
	AttackRulesScript.apply_attack(control, "a1", "e_bao")
	assert_eq(control_attacker.hp, 39, "without treasure physical 2 is cut to 1")
	var control_event: Dictionary = (control.counterattack_events as Array)[0]
	assert_eq(int(control_event.get("damage", -1)), 1, "damage_cut floors counter at 1")
	assert_true(bool(control_event.get("ranged", false)), "bao base rng 2 => ranged true")

	# ranged 反例：rng 1 且无宝器的反击者 → ranged false。
	var melee_state = _state()
	_add_unit(melee_state, "enemy", "e_rng1", Vector2i(2, 3), 40, 5, 1, ["counterattack"])
	_add_unit(melee_state, "player", "a1", Vector2i(2, 2), 40, 5)
	AttackRulesScript.apply_attack(melee_state, "a1", "e_rng1")
	var melee_event: Dictionary = (melee_state.counterattack_events as Array)[0]
	assert_false(bool(melee_event.get("ranged", true)), "rng 1 no treasure => ranged false")


func test_qishier_copy_with_counterattack_triggers_and_suspends_treasure() -> void:
	var state = _state()
	state.get_player("player").gold = 100
	var monkey = _add_unit(state, "player", "p_monkey", Vector2i(2, 4), 40, 5)
	monkey.set_enhancements([QISHIER_ID])
	monkey.equip_treasure("dinghai_shenzhen")
	_add_bao(state, "enemy", "e_bao", Vector2i(2, 5))
	var attacker = _add_unit(state, "enemy", "e_atk", Vector2i(2, 3), 40, 5)
	attacker.set_keyword("damage_cut", 5)
	var ability := {
		"id": QISHIER_ID,
		"type": "enhancement",
		"gold_cost": 3,
		"action_cost": "action",
		"target": {"selector": "any_board_non_hero", "global": true},
		"effects": [{"type": "transform", "duration_turns": 3, "copy": "current_state"}],
	}
	var transform_result: Dictionary = QishierRulesScript.apply(
		state, "p_monkey", "e_bao", ability
	)
	assert_true(bool(transform_result.ok), "qishier ok")
	assert_true(monkey.has_trait("counterattack"), "copied counterattack trait")
	assert_eq(monkey.rarity, 2, "copied rarity 2")
	assert_eq(monkey.active_treasure_id(), "", "treasure suspended while transformed")
	# 敌方回合：攻击者打变身后的猴哥（12 hp）→ 猴哥反击；宝器挂起 → 物理伤害被减伤。
	state.active_side = "enemy"
	var attack_result: Dictionary = AttackRulesScript.apply_attack(
		state, "e_atk", "p_monkey", _treasures()
	)
	assert_true(bool(attack_result.ok), "attack transformed monkey ok")
	assert_eq(monkey.hp, 7, "12 - 5 = 7")
	var events: Array = state.counterattack_events
	assert_eq(events.size(), 1, "copied counterattack triggers")
	var event: Dictionary = events[0]
	_assert_event_shape(event)
	assert_eq(str(event.get("attacker_id", "")), "p_monkey", "monkey unit id counters")
	assert_eq(str(event.get("trigger", "")), "attack", "trigger attack")
	assert_eq(int(event.get("damage", -1)), 1, "physical 2 cut by 5 => floor 1 (no true damage)")
	assert_eq(int(event.get("hp_lost", -1)), 1, "target hp lost 1")
	assert_eq(attacker.hp, 39, "attacker 40 - 1 = 39")
	assert_true(bool(event.get("ranged", false)), "copied rng 2 => ranged")


func test_repeated_add_keyword_counterattack_does_not_stack() -> void:
	var state = _state()
	var unit = _add_unit(state, "player", "u1", Vector2i(1, 1))
	assert_false(KeywordRulesScript.has_counterattack(unit), "no keyword initially")
	var first: Dictionary = KeywordRulesScript.add_keyword(unit, "counterattack")
	assert_true(bool(first.get("added", false)), "first add succeeds")
	assert_eq(int(first.get("stacks", 0)), 1, "stacks 1")
	var second: Dictionary = KeywordRulesScript.add_keyword(unit, "counterattack", 5)
	assert_false(bool(second.get("added", true)), "second add does not change")
	assert_eq(int(second.get("stacks", 0)), 1, "stays one stack")
	assert_eq(unit.keyword_value("counterattack"), 1, "keyword value 1")
	assert_true(KeywordRulesScript.has_counterattack(unit), "helper true")


func test_haomao_intercept_hp_lost_zero_does_not_counterattack() -> void:
	# 救命毫毛有效拦截致命伤害 → 伤害被抹掉 hp_lost == 0 → 不触发反击；单位被救回满血。
	var state = _state()
	state.get_player("player").ensure_bench()
	state.get_player("enemy").ensure_bench()
	var victim = BattleUnitScript.new()
	victim.setup_from_data("e_m", "monkey_king", {
		"id": "monkey_king",
		"is_hero": false,
		"rarity": 1,
		"attack_pattern": "any",
		"move_pattern": "orthogonal",
		"abilities": ["basic_attack", "monkey_somersault_cloud"],
		"traits": ["counterattack"],
		"stats": {"hp": 10, "atk": 2, "mov": 2, "rng": 1},
		"flags": {"copyable": true, "sellable": true, "benchable": true},
	}, "enemy", Vector2i(2, 3))
	victim.entry_seq = state.next_entry_seq()
	victim.set_enhancements(["monkey_enhance_haomao"])
	victim.enhancement_origins = {"monkey_enhance_haomao": "e_m"}
	victim.hp = 4
	state.get_player("enemy").add_unit(victim)
	assert_true(state.board.place("e_m", Vector2i(2, 3)), "place haomao victim")
	assert_eq(HaomaoRulesScript.state_of(victim), "valid", "haomao is valid")
	var attacker = _add_unit(state, "player", "a1", Vector2i(2, 2), 40, 5)
	var result: Dictionary = AttackRulesScript.apply_attack(state, "a1", "e_m")
	assert_true(bool(result.ok), "fatal attack command still ok")
	assert_eq(int(result.get("hp_lost", -1)), 0, "haomao erases damage => hp_lost 0")
	assert_eq(victim.hp, 10, "victim refilled to full hp")
	assert_eq((state.counterattack_events as Array).size(), 0, "no counterattack on hp_lost 0")
	assert_eq(int(state.counterattack_seq), 0, "seq stays 0")
	assert_eq((result.get("counterattack_events", []) as Array).size(), 0, "result has no counter")
	assert_eq(attacker.hp, 40, "source took no counter damage")
	assert_eq(int(state.haomao_seq), 1, "haomao rescue resolved")
	assert_true(state.find_unit("e_m") == null, "rescued victim left the board")
	var enemy_player = state.get_player("enemy")
	assert_eq(enemy_player.bench_unit_id(4), "e_m", "victim rescued to enemy bench")
	assert_true(enemy_player.bench_haomao_spent(4), "haomao marked spent")


func test_counterattack_against_jingang_target_is_halved() -> void:
	# 反击 raw=2 打带金刚不坏的来源 → UnitDamage.apply 减半 max(1, ceil(2/2)) = 1。
	var state = _state()
	var bao = _add_bao(state, "enemy", "e_bao", Vector2i(2, 3))
	var attacker = _add_unit(state, "player", "a1", Vector2i(2, 2), 40, 5)
	attacker.add_enhancement("monkey_enhance_jingang")
	var result: Dictionary = AttackRulesScript.apply_attack(state, "a1", "e_bao")
	assert_true(bool(result.ok), "attack ok")
	assert_eq(bao.hp, 7, "bao 12 - 5 = 7")
	assert_eq(attacker.hp, 39, "jingang halves raw 2 -> 1 (40 -> 39)")
	var event: Dictionary = (state.counterattack_events as Array)[0]
	_assert_event_shape(event)
	assert_eq(str(event.get("attacker_id", "")), "e_bao", "bao counters")
	assert_eq(str(event.get("target_id", "")), "a1", "jingang source is target")
	assert_eq(int(event.get("damage", -1)), 1, "event reported damage 1")
	assert_eq(int(event.get("hp_lost", -1)), 1, "event hp_lost 1")
	assert_eq(int(event.get("target_hp", -1)), 39, "target hp 39")

	# raw=3 边界：ceil(3/2)=2。
	var odd_state = _state()
	var odd_bao = _add_bao(odd_state, "enemy", "e_bao", Vector2i(2, 3))
	odd_bao.atk = 3
	var odd_attacker = _add_unit(odd_state, "player", "a1", Vector2i(2, 2), 40, 5)
	odd_attacker.add_enhancement("monkey_enhance_jingang")
	AttackRulesScript.apply_attack(odd_state, "a1", "e_bao")
	assert_eq(odd_attacker.hp, 38, "jingang halves raw 3 -> ceil(1.5)=2 (40 -> 38)")
	var odd_event: Dictionary = (odd_state.counterattack_events as Array)[0]
	assert_eq(int(odd_event.get("damage", -1)), 2, "odd raw reported 2")
	assert_eq(int(odd_event.get("hp_lost", -1)), 2, "odd raw hp_lost 2")
	assert_eq(int(odd_event.get("target_hp", -1)), 38, "target hp 38")


func test_is_match_over_blocks_counterattack() -> void:
	var state = _state()
	var bao = _add_bao(state, "enemy", "e_bao", Vector2i(2, 3))
	var attacker = _add_unit(state, "player", "a1", Vector2i(2, 2), 40, 5)
	state.winner = "player"
	state.phase = "MATCH_END"
	var direct: Dictionary = CombatResolutionScript.try_counterattack(
		state, bao, attacker, "attack"
	)
	assert_true(direct.is_empty(), "match over rejects try_counterattack")
	var result: Dictionary = AttackRulesScript.apply_attack(state, "a1", "e_bao")
	assert_false(bool(result.get("ok", true)), "attack rejected after match over")
	assert_eq((state.counterattack_events as Array).size(), 0, "no events after match over")
	assert_eq(int(state.counterattack_seq), 0, "seq stays 0")
