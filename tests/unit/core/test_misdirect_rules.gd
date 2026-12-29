extends "res://tests/test_case.gd"

## 被动「误打误撞」attack_misdirect（按 spec 推荐默认）：
## - 仅玩家主动普攻指令 AttackRules.apply_attack（原校验通过后、伤害前）触发，先迷途重定向后被动；
## - 概率读数据 effect.chance；独立 RNG mis_target_rng（与迷途共用同一流）；
## - 候选 = 除当前目标外全部敌方存活单位（含英雄/分身/隐身/护罩/法天象地）；
##   空候选 / 未触发不产事件；触发后绕过原目标限制，走完整普攻管线；
## - 公开事件 misdirect_attack 恰好 15 字段、全量累积 seq == size；返回 misdirected 等字段；
## - 攻墙 / 反击 / 分身自动攻击 / 技能 / 荆棘不触发。

const MatchStateScript = preload("res://core/model/match_state.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const StarRulesScript = preload("res://core/rules/star_rules.gd")
const KeywordRulesScript = preload("res://core/rules/keyword_rules.gd")
const AttackRulesScript = preload("res://core/rules/attack_rules.gd")
const AbilityRulesScript = preload("res://core/rules/ability_rules.gd")
const CombatResolutionScript = preload("res://core/rules/combat_resolution.gd")
const ShenwaiRulesScript = preload("res://core/rules/shenwai_rules.gd")
const AnjianWallRulesScript = preload("res://core/rules/anjian_wall_rules.gd")
const MisTargetRulesScript = preload("res://core/rules/mis_target_rules.gd")
const MisTargetRulesDataScript = preload("res://core/rules/mis_target_rules_data.gd")
const BattleRNGScript = preload("res://core/rng/battle_rng.gd")
const ConfigScript := preload("res://autoload/config_db.gd")

const STAR_SCALING := {"hp": [1.0, 2.0, 4.0], "atk": [1.0, 2.0, 4.0]}
const PASSIVE_ID := "xiaoxue_wudawuzhuang"
const EVENT_KEYS := [
	"type", "attacker_id", "chosen_target_id", "chosen_cell",
	"actual_target_id", "actual_cell", "damage", "hp_lost", "target_hp",
	"ranged", "true_damage", "huoyan_bonus", "attack_fx", "dodged", "immune",
]


func _hero_def() -> Dictionary:
	return {
		"is_hero": true, "rarity": 0,
		"attack_pattern": "any", "move_pattern": "any",
		"stats": {"hp": 30, "atk": 1, "mov": 1, "rng": 1},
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
			"hero_start": {"player": {"col": 7, "row": 7}, "enemy": {"col": 4, "row": 0}},
		}
	)
	assert_true(ok, "state setup")
	MatchFlowScript.start_match(state)
	state.get_player("player").gold = 100
	state.get_player("enemy").gold = 100
	return state


func _add_unit(
	state, side: String, id: String, cell: Vector2i,
	hp := 40, atk := 5, rarity := 1, traits: Array = [],
	keyword_values: Dictionary = {}, abilities: Array = ["basic_attack"], rng := 1,
	def_id := "test_piece", def_override := {}
):
	var def: Dictionary = {
		"is_hero": false, "rarity": rarity,
		"attack_pattern": "any", "move_pattern": "orthogonal",
		"abilities": abilities, "traits": traits, "keyword_values": keyword_values,
		"stats": {"hp": hp, "atk": atk, "mov": 3, "rng": rng},
		"flags": {"copyable": true, "sellable": true, "benchable": true},
	}
	if not def_override.is_empty():
		def.merge(def_override, true)
	var unit = BattleUnitScript.new()
	unit.setup_from_data(id, def_id, def, side, cell)
	for key in keyword_values:
		if not unit.has_trait(str(key)):
			unit.set_keyword(str(key), int(keyword_values[key]))
	unit.entry_seq = state.next_entry_seq()
	state.get_player(side).add_unit(unit)
	assert_true(state.board.place(id, cell), "place " + id)
	return unit


func _abilities_with(chance: float) -> Dictionary:
	return {
		PASSIVE_ID: {
			"id": PASSIVE_ID, "type": "passive", "trigger": "on_basic_attack",
			"effects": [{"type": "attack_misdirect", "chance": chance}],
		},
	}


func _attacker(state, cell: Vector2i, atk := 10, rarity := 4, rng := 2,
		extra_traits: Array = [], keyword_values: Dictionary = {}, abilities: Array = []):
	var ability_list: Array = ["basic_attack", PASSIVE_ID]
	for a in abilities:
		if not ability_list.has(a):
			ability_list.append(a)
	return _add_unit(state, "player", "p_x", cell, 60, atk, rarity, extra_traits,
		keyword_values, ability_list, rng, "xiaoxue")


func _find_seed(chance: float, want_below: bool, need_index := -1, n := 1) -> int:
	for seed_try in range(1, 2000):
		var probe := BattleRNGScript.new(seed_try ^ MisTargetRulesDataScript.SEED_SALT)
		var roll: float = probe.randf()
		if want_below and roll >= chance:
			continue
		if not want_below and roll < chance:
			continue
		if need_index >= 0 and n > 1:
			if int(probe.randi_range(0, n - 1)) != need_index:
				continue
		return seed_try
	return 0


func _seed_for_actual(state, attacker, chosen_id: String, chance: float, actual_id: String) -> int:
	var pool: Array = MisTargetRulesScript.candidates(state, attacker, chosen_id)
	var index := -1
	for i in pool.size():
		if str(pool[i].battle_unit_id) == actual_id:
			index = i
	assert_true(index >= 0, "actual target is a candidate: " + actual_id)
	return _find_seed(chance, true, index, pool.size())


func _assert_event_shape(event: Dictionary) -> void:
	assert_eq(event.size(), 15, "misdirect event has exactly 15 fields")
	for key in EVENT_KEYS:
		assert_true(event.has(key), "event has key %s" % key)
	assert_eq(str(event.get("type", "")), "misdirect_attack", "event type misdirect_attack")


func test_trigger_redirects_to_other_enemy_with_15_field_event() -> void:
	var state = _state()
	var attacker = _attacker(state, Vector2i(4, 4))
	var chosen = _add_unit(state, "enemy", "e_chosen", Vector2i(4, 3), 40, 1, 1)
	var other = _add_unit(state, "enemy", "e_other", Vector2i(0, 6), 30, 1, 1)
	var abilities := _abilities_with(1.0)
	# 候选 = [e_other, enemy_hero]；强制选中 e_other。
	var seed_value := _seed_for_actual(state, attacker, "e_chosen", 1.0, "e_other")
	assert_true(seed_value != 0, "found seed for e_other")
	state.shop_pool_seed = seed_value
	var result: Dictionary = AttackRulesScript.apply_attack(
		state, "p_x", "e_chosen", {}, abilities
	)
	assert_true(bool(result.get("ok", false)), "attack ok")
	assert_true(bool(result.get("misdirected", false)), "misdirected true")
	assert_eq(str(result.get("target_id", "")), "e_other", "result target is actual target")
	assert_eq(str(result.get("chosen_target_id", "")), "e_chosen", "chosen_target_id is original")
	assert_eq(result.get("chosen_target_cell"), Vector2i(4, 3), "chosen_target_cell original")
	assert_eq(int(result.get("damage", -1)), 10, "actual target took ATK 10")
	assert_eq(other.hp, 20, "other 30 - 10 = 20")
	assert_eq(chosen.hp, 40, "chosen untouched")
	assert_eq(state.get_hero("enemy").hp, 30, "enemy hero untouched")
	var events: Array = state.misdirect_events
	assert_eq(events.size(), 1, "one misdirect event")
	assert_eq(int(state.misdirect_seq), 1, "seq == size")
	var event: Dictionary = events[0]
	_assert_event_shape(event)
	assert_eq(str(event.get("attacker_id", "")), "p_x", "attacker_id")
	assert_eq(str(event.get("chosen_target_id", "")), "e_chosen", "chosen id")
	assert_eq(event.get("chosen_cell"), Vector2i(4, 3), "chosen_cell")
	assert_eq(str(event.get("actual_target_id", "")), "e_other", "actual id")
	assert_eq(event.get("actual_cell"), Vector2i(0, 6), "actual_cell")
	assert_eq(int(event.get("damage", -1)), 10, "event damage reported")
	assert_eq(int(event.get("hp_lost", -1)), 10, "event hp_lost")
	assert_eq(int(event.get("target_hp", -1)), 20, "event target_hp")
	assert_true(bool(event.get("ranged", false)), "rng 2 -> ranged")
	assert_false(bool(event.get("true_damage", true)), "not true damage")
	assert_eq(int(event.get("huoyan_bonus", -1)), 0, "no huoyan bonus")
	assert_eq(str(event.get("attack_fx", "")), "", "no attack fx")
	assert_false(bool(event.get("dodged", true)), "not dodged")
	assert_false(bool(event.get("immune", true)), "not immune")
	assert_eq(result.get("misdirect_event"), event, "returned misdirect_event matches")
	var attack_events: Array = state.get_meta("attack_events", [])
	assert_eq(str((attack_events[0] as Dictionary).get("target_id", "")), "e_other", "attack_events actual")
	assert_eq(attack_events[0].get("target_cell"), Vector2i(0, 6), "attack_events actual cell")
	assert_true(attacker.has_acted_this_turn, "attacker acted (chosen still validated first)")


func test_no_trigger_real_chance_and_empty_candidates() -> void:
	# 真实 0.5 概率：未命中种子 → 不产事件、照常打原目标。
	var state = _state()
	var attacker = _attacker(state, Vector2i(4, 1))
	_add_unit(state, "enemy", "e_chosen", Vector2i(4, 2), 40, 1, 1)
	_add_unit(state, "enemy", "e_other", Vector2i(0, 6), 40, 1, 1)
	var seed_miss := _find_seed(0.5, false)
	state.shop_pool_seed = seed_miss
	var result: Dictionary = AttackRulesScript.apply_attack(
		state, "p_x", "e_chosen", {}, _abilities_with(0.5)
	)
	assert_true(bool(result.get("ok", false)), "attack ok")
	assert_false(bool(result.get("misdirected", true)), "not misdirected on roll fail")
	assert_eq(str(result.get("target_id", "")), "e_chosen", "hits original target")
	assert_true((result.get("misdirect_event", {}) as Dictionary).is_empty(), "no misdirect_event")
	assert_eq(state.misdirect_events.size(), 0, "no public event on failed roll")
	assert_eq(state.find_unit("e_chosen").hp, 30, "chosen took damage")
	# 真实 0.5 概率：命中种子 → 触发。
	var state2 = _state()
	var attacker2 = _attacker(state2, Vector2i(4, 1))
	_add_unit(state2, "enemy", "e_chosen", Vector2i(4, 2), 40, 1, 1)
	_add_unit(state2, "enemy", "e_other", Vector2i(0, 6), 40, 1, 1)
	var seed_hit := _seed_for_actual(state2, attacker2, "e_chosen", 0.5, "e_other")
	state2.shop_pool_seed = seed_hit
	var result2: Dictionary = AttackRulesScript.apply_attack(
		state2, "p_x", "e_chosen", {}, _abilities_with(0.5)
	)
	assert_true(bool(result2.get("misdirected", false)), "misdirect triggers with real 0.5 chance")
	assert_eq(str(result2.get("target_id", "")), "e_other", "actual target other")
	assert_eq(state2.misdirect_events.size(), 1, "event recorded")
	# 候选为空：只能选敌方英雄，当前目标就是英雄 → 无候选、不掷骰不产事件。
	var state3 = _state()
	_attacker(state3, Vector2i(4, 1))
	var seed_any := _find_seed(0.5, true)
	state3.shop_pool_seed = seed_any
	var hero_before: int = state3.get_hero("enemy").hp
	var result3: Dictionary = AttackRulesScript.apply_attack(
		state3, "p_x", "enemy_hero", {}, _abilities_with(1.0)
	)
	assert_true(bool(result3.get("ok", false)), "hero attack ok")
	assert_false(bool(result3.get("misdirected", true)), "no candidates -> no misdirect")
	assert_eq(state3.misdirect_events.size(), 0, "no event when candidates empty")
	assert_eq(hero_before - state3.get_hero("enemy").hp, 4, "hero takes rarity 4")


func test_candidate_pool_includes_special_enemies_excludes_current_and_ally() -> void:
	var state = _state()
	var attacker = _attacker(state, Vector2i(4, 4))
	var chosen = _add_unit(state, "enemy", "e_chosen", Vector2i(4, 3), 40, 1, 1)
	var stealth = _add_unit(state, "enemy", "e_stealth", Vector2i(6, 6), 40, 1, 1)
	stealth.begin_stealth(2)
	var shielded = _add_unit(state, "enemy", "e_shielded", Vector2i(6, 7), 40, 1, 1)
	shielded.add_timed_effect("protection_shield", "enemy", 2, {})
	var clone = _add_unit(state, "enemy", "e_clone", Vector2i(7, 6), 40, 1, 1)
	clone.shenwai_caster_id = "e_monkey"
	clone.copyable = false
	var far = _add_unit(state, "enemy", "e_far", Vector2i(0, 7), 40, 1, 1)
	far.fatian_active = true
	_add_unit(state, "player", "p_ally", Vector2i(0, 6), 40, 1, 1)
	var pool: Array = MisTargetRulesScript.candidates(state, attacker, "e_chosen")
	var ids: Array = []
	for unit in pool:
		ids.append(str(unit.battle_unit_id))
	assert_true(ids.has("enemy_hero"), "includes enemy hero")
	assert_true(ids.has("e_stealth"), "includes stealthed enemy")
	assert_true(ids.has("e_shielded"), "includes shielded enemy")
	assert_true(ids.has("e_clone"), "includes enemy clone")
	assert_true(ids.has("e_far"), "includes fatian/out-of-range enemy")
	assert_false(ids.has("e_chosen"), "excludes current chosen target")
	assert_false(ids.has("p_x"), "excludes attacker")
	assert_false(ids.has("p_ally"), "excludes ally")
	assert_eq(pool.size(), 5, "hero + 4 other enemies")


func test_actual_target_runs_full_pipeline_and_special_effects() -> void:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	var abilities := _abilities_with(1.0)
	# 1) 误打 → 敌方普通棋子：ATK + 荆棘/反击/减伤只作用于实际目标。
	var state = _state()
	var attacker = _attacker(state, Vector2i(4, 1), 10, 4, 2)
	var chosen_hero = state.get_hero("enemy")
	var actual = _add_unit(state, "enemy", "e_actual", Vector2i(0, 3), 40, 2, 1,
		["thorns", "counterattack"], {"thorns": 5, "damage_cut": 2})
	var seed1 := _seed_for_actual(state, attacker, "enemy_hero", 1.0, "e_actual")
	state.shop_pool_seed = seed1
	var res: Dictionary = AttackRulesScript.apply_attack(
		state, "p_x", "enemy_hero", {}, abilities
	)
	assert_true(bool(res.get("misdirected", false)), "redirect to normal enemy")
	assert_eq(actual.hp, 32, "actual 40 - (10-2 cut) = 32")
	assert_eq(chosen_hero.hp, 30, "original hero untouched")
	assert_eq(attacker.hp, 53, "attacker 60 - 5 thorns - 2 counterattack = 53")
	assert_eq(state.counterattack_events.size(), 1, "actual target counterattacked")
	assert_eq(str((state.counterattack_events[0] as Dictionary).get("attacker_id", "")), "e_actual", "counterattacker is actual target")
	assert_eq(str((state.counterattack_events[0] as Dictionary).get("target_id", "")), "p_x", "counterattack target attacker")
	var ev1: Dictionary = state.misdirect_events[0]
	assert_eq(int(ev1.get("damage", -1)), 8, "event damage reported 8")
	assert_eq(int(ev1.get("hp_lost", -1)), 8, "event hp_lost 8")
	assert_eq(int(ev1.get("target_hp", -1)), 32, "event target_hp 32")
	# 2) 误打 → 敌方英雄：按攻击者 rarity 点数。
	var state2 = _state()
	var attacker2 = _attacker(state2, Vector2i(4, 1), 12, 4, 2)
	_add_unit(state2, "enemy", "e_chosen", Vector2i(4, 2), 40, 1, 1)
	var seed2 := _seed_for_actual(state2, attacker2, "e_chosen", 1.0, "enemy_hero")
	state2.shop_pool_seed = seed2
	var res2: Dictionary = AttackRulesScript.apply_attack(
		state2, "p_x", "e_chosen", {}, abilities
	)
	assert_true(bool(res2.get("misdirected", false)), "redirect to enemy hero")
	assert_eq(str(res2.get("target_id", "")), "enemy_hero", "actual hero")
	assert_eq(state2.get_hero("enemy").hp, 26, "hero 30 - rarity 4")
	assert_eq(state2.find_unit("e_chosen").hp, 40, "chosen untouched")
	# 3) 误打 → 实际目标有闪避 100：被闪避，事件 dodged true、伤害 0。
	var state3 = _state()
	var attacker3 = _attacker(state3, Vector2i(4, 1), 12, 4, 2)
	_add_unit(state3, "enemy", "e_chosen", Vector2i(4, 2), 40, 1, 1)
	var dodgy = _add_unit(state3, "enemy", "e_dodgy", Vector2i(0, 3), 40, 1, 1,
		[], {"dodge": 100})
	var seed3 := _seed_for_actual(state3, attacker3, "e_chosen", 1.0, "e_dodgy")
	state3.shop_pool_seed = seed3
	var res3: Dictionary = AttackRulesScript.apply_attack(
		state3, "p_x", "e_chosen", {}, abilities
	)
	assert_true(bool(res3.get("dodged", false)), "actual target dodged")
	assert_eq(dodgy.hp, 40, "dodgy untouched")
	assert_true(bool((state3.misdirect_events[0] as Dictionary).get("dodged", false)), "event dodged true")
	assert_eq(int((state3.misdirect_events[0] as Dictionary).get("damage", -1)), 0, "event damage 0")
	assert_eq(int((state3.misdirect_events[0] as Dictionary).get("hp_lost", -1)), 0, "event hp_lost 0")
	# 4) 误打 → 金刚 + 救命毫毛（致命）：被拦截回满、事件 immune 意象按实际结算。
	var state4 = _state()
	var attacker4 = _attacker(state4, Vector2i(4, 1), 99, 4, 2)
	_add_unit(state4, "enemy", "e_chosen", Vector2i(4, 2), 40, 1, 1)
	var monkey = _add_unit(state4, "enemy", "e_monkey", Vector2i(0, 3), 10, 1, 1,
		[], {}, ["basic_attack"], 1, "monkey_king")
	monkey.add_enhancement("monkey_enhance_jingang")
	monkey.add_enhancement("monkey_enhance_haomao")
	monkey.enhancement_origins["monkey_enhance_haomao"] = "e_monkey"
	var seed4 := _seed_for_actual(state4, attacker4, "e_chosen", 1.0, "e_monkey")
	state4.shop_pool_seed = seed4
	var res4: Dictionary = AttackRulesScript.apply_attack(
		state4, "p_x", "e_chosen", {}, abilities
	)
	assert_true(bool(res4.get("misdirected", false)), "redirect to monkey")
	assert_eq(int(res4.get("hp_lost", -1)), 0, "lethal intercepted by haomao, hp_lost 0")
	assert_true(state4.find_unit("e_monkey") == null, "rescued monkey moved to bench")
	var rescued_to_bench := false
	var enemy_player = state4.get_player("enemy")
	enemy_player.ensure_bench()
	for i in enemy_player.bench.size():
		if enemy_player.bench_unit_id(i) == "e_monkey":
			rescued_to_bench = true
			assert_eq(enemy_player.bench_star(i), 1, "rescued monkey star kept")
			assert_false(enemy_player.bench_haomao_spent(i) == false, "haomao marked spent")
	assert_true(rescued_to_bench, "rescued monkey in bench with same unit_id")
	assert_false(state4.is_match_over(), "match not over")
	# 5) 火眼标记：只对实际目标加减伤/消耗（标记原目标不触发、不消耗）。
	var state5 = _state()
	var attacker5 = _attacker(state5, Vector2i(4, 4), 10, 4, 2)
	var chosen5 = _add_unit(state5, "enemy", "e_chosen", Vector2i(4, 3), 40, 1, 1)
	var actual5 = _add_unit(state5, "enemy", "e_actual", Vector2i(0, 3), 40, 1, 1)
	attacker5.begin_mark("e_chosen", 3)
	var seed5 := _seed_for_actual(state5, attacker5, "e_chosen", 1.0, "e_actual")
	state5.shop_pool_seed = seed5
	var res5: Dictionary = AttackRulesScript.apply_attack(
		state5, "p_x", "e_chosen", {}, abilities
	)
	assert_true(bool(res5.get("misdirected", false)), "redirect with mark on chosen")
	assert_eq(actual5.hp, 30, "no huoyan bonus on non-marked actual target")
	assert_eq(int(res5.get("huoyan_bonus", -1)), 0, "huoyan_bonus 0")
	assert_eq(attacker5.mark_target_id(), "e_chosen", "mark on chosen not consumed")
	assert_eq(chosen5.hp, 40, "chosen untouched")
	# 标记实际目标：+2 并消耗。
	var state6 = _state()
	var attacker6 = _attacker(state6, Vector2i(4, 4), 10, 4, 2)
	_add_unit(state6, "enemy", "e_chosen", Vector2i(4, 3), 40, 1, 1)
	var actual6 = _add_unit(state6, "enemy", "e_actual", Vector2i(0, 3), 40, 1, 1)
	attacker6.begin_mark("e_actual", 3)
	var seed6 := _seed_for_actual(state6, attacker6, "e_chosen", 1.0, "e_actual")
	state6.shop_pool_seed = seed6
	var res6: Dictionary = AttackRulesScript.apply_attack(
		state6, "p_x", "e_chosen", {}, abilities
	)
	assert_true(bool(res6.get("misdirected", false)), "redirect with mark on actual")
	assert_eq(actual6.hp, 28, "actual takes 10 + 2 huoyan")
	assert_eq(int(res6.get("huoyan_bonus", -1)), 2, "huoyan_bonus 2")
	assert_false(attacker6.has_mark(), "mark on actual consumed")
	# 6) 宝器真伤 / attack_fx 写入事件。
	var state7 = _state()
	var attacker7 = _attacker(state7, Vector2i(4, 4), 10, 4, 2)
	_add_unit(state7, "enemy", "e_chosen", Vector2i(4, 3), 40, 1, 1)
	_add_unit(state7, "enemy", "e_actual", Vector2i(0, 3), 40, 1, 1,
		[], {}, ["basic_attack"], 1, "xiaoxue")
	attacker7.equip_treasure("dinghai_shenzhen")
	var treasures := {
		"dinghai_shenzhen": {
			"id": "dinghai_shenzhen", "type": "treasure",
			"effects": [{"type": "attack_modifier", "range_bonus": 1, "ignore_taunt": true, "damage_type": "true"}],
			"visual": {"attack_fx": "dinghai_strike"},
		},
	}
	var seed7 := _seed_for_actual(state7, attacker7, "e_chosen", 1.0, "e_actual")
	state7.shop_pool_seed = seed7
	var res7: Dictionary = AttackRulesScript.apply_attack(
		state7, "p_x", "e_chosen", treasures, abilities
	)
	assert_true(bool(res7.get("misdirected", false)), "redirect with treasure")
	var ev7: Dictionary = state7.misdirect_events[0]
	assert_true(bool(ev7.get("true_damage", false)), "event true_damage")
	assert_eq(str(ev7.get("attack_fx", "")), "dinghai_strike", "event attack_fx")
	# 7) 护罩内实际目标：允许选中，最终 0 且 immune。
	var state8 = _state()
	var attacker8 = _attacker(state8, Vector2i(4, 4), 10, 4, 2)
	_add_unit(state8, "enemy", "e_chosen", Vector2i(4, 3), 40, 1, 1)
	var guarded = _add_unit(state8, "enemy", "e_guarded", Vector2i(0, 3), 40, 1, 1)
	guarded.add_timed_effect("protection_shield", "enemy", 2, {})
	var seed8 := _seed_for_actual(state8, attacker8, "e_chosen", 1.0, "e_guarded")
	state8.shop_pool_seed = seed8
	var res8: Dictionary = AttackRulesScript.apply_attack(
		state8, "p_x", "e_chosen", {}, abilities
	)
	assert_true(bool(res8.get("misdirected", false)), "shielded enemy is valid misdirect candidate")
	assert_eq(guarded.hp, 40, "guarded hp unchanged")
	assert_true(bool(res8.get("immune", false)), "result immune true")
	var ev8: Dictionary = state8.misdirect_events[0]
	assert_true(bool(ev8.get("immune", false)), "event immune true")
	assert_eq(int(ev8.get("damage", -1)), 0, "event damage 0")
	db.free()


func test_other_actions_do_not_trigger_misdirect() -> void:
	var state = _state()
	var abilities := _abilities_with(1.0)
	# 反击：拥有被动的单位作为反击者时也不触发误打。
	var bao = _add_unit(state, "enemy", "e_bao", Vector2i(4, 3), 40, 2, 2,
		["counterattack"], {}, ["basic_attack", PASSIVE_ID], 1, "bao_an")
	var attacker = _add_unit(state, "player", "p_plain", Vector2i(4, 4), 60, 10, 1,
		[], {}, ["basic_attack"], 1, "ink_blade")
	_add_unit(state, "player", "p_ally", Vector2i(0, 6), 40, 1, 1)
	var res: Dictionary = AttackRulesScript.apply_attack(state, "p_plain", "e_bao", {}, abilities)
	assert_true(bool(res.get("ok", false)), "normal attack ok")
	assert_eq(state.counterattack_events.size(), 1, "counterattack happened")
	assert_true(state.misdirect_events.is_empty(), "counterattack does not trigger misdirect")
	# 技能：英雄技能不触发持有者的误打被动。
	var state2 = _state()
	var hero = state2.get_hero("player")
	hero.abilities.clear()
	hero.abilities.append("basic_attack")
	hero.abilities.append(PASSIVE_ID)
	var target = _add_unit(state2, "enemy", "e_t", Vector2i(6, 6), 40, 1, 1)
	_add_unit(state2, "enemy", "e_other", Vector2i(0, 6), 40, 1, 1)
	var ink := {
		"id": "hero_ink_general_skill", "type": "active", "gold_cost": 2,
		"target": {"selector": "enemy_non_hero", "pattern": "chebyshev", "range": 1},
		"effects": [{"type": "damage_max_hp_percent", "percent": 0.5, "rounding": "ceil"}],
	}
	var skill_res: Dictionary = AbilityRulesScript.apply_ability(
		state2, str(hero.battle_unit_id), "e_t", ink, {}, abilities
	)
	assert_true(bool(skill_res.get("ok", false)), "hero skill ok")
	assert_eq(target.hp, 20, "skill hit chosen target")
	assert_true(state2.misdirect_events.is_empty(), "skill does not trigger misdirect")
	# 分身自动攻击不触发误打。
	var state3 = _state()
	var clone = _add_unit(state3, "enemy", "e_clone", Vector2i(4, 3), 5, 4, 1,
		[], {}, [PASSIVE_ID], 2)
	clone.shenwai_caster_id = "e_monkey"
	var p_target = _add_unit(state3, "player", "p_t", Vector2i(4, 4), 40, 1, 1)
	_add_unit(state3, "player", "p_ally2", Vector2i(0, 6), 40, 1, 1)
	var batch: Array = []
	ShenwaiRulesScript._resolve_attack(state3, clone, p_target, Vector2i(4, 4), batch, abilities)
	assert_true(state3.misdirect_events.is_empty(), "shenwai auto attack does not trigger misdirect")
	# 攻击安检墙不触发误打。
	var state4 = _state()
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	var bao_piece: Dictionary = db.get_piece("bao_an")
	var wall_bao = BattleUnitScript.new()
	wall_bao.setup_from_data("e_bao", "bao_an", bao_piece, "enemy", Vector2i(3, 4), 2)
	StarRulesScript.apply_to_unit(wall_bao, bao_piece, STAR_SCALING)
	wall_bao.entry_seq = state4.next_entry_seq()
	state4.get_player("enemy").add_unit(wall_bao)
	assert_true(state4.board.place("e_bao", Vector2i(3, 4)), "place wall caster")
	state4.active_side = "enemy"
	var wall_res: Dictionary = AnjianWallRulesScript.apply(
		state4, "e_bao", db.get_ability("bao_an_anjian"), Vector2i(3, 2)
	)
	state4.active_side = "player"
	assert_true(bool(wall_res.get("ok", false)), "wall cast ok: %s" % str(wall_res))
	var wall_id := str(wall_res.get("wall_id", wall_res.get("id", "")))
	var xiao = _attacker(state4, Vector2i(3, 1), 10, 4, 2)
	var wall_cell = wall_res.get("cells", [Vector2i(3, 2)])[0]
	var wall_attack: Dictionary = AnjianWallRulesScript.attack_wall(
		state4, "p_x", wall_id, wall_cell, {}
	)
	assert_true(bool(wall_attack.get("ok", false)), "attack wall ok: %s" % str(wall_attack))
	assert_eq(str(xiao.battle_unit_id), "p_x", "attacker exists")
	assert_true(state4.misdirect_events.is_empty(), "attack_wall does not trigger misdirect")
	db.free()


func test_confusion_redirect_runs_before_misdirect_passive() -> void:
	var state = _state()
	# 玩家英雄被挂上 target_confusion（施法方=enemy），攻击者带误打被动（chance 1.0）。
	state.get_hero("player").add_timed_effect("target_confusion", "enemy", 1, {
		"caster_id": "enemy_hero", "caster_side": "enemy",
		"chance": 0.5, "ability_id": "xiaoxue_xuezhongmitu",
	})
	var attacker = _attacker(state, Vector2i(4, 4), 10, 4, 2)
	var chosen = _add_unit(state, "enemy", "e_chosen", Vector2i(4, 3), 40, 1, 1)
	var other = _add_unit(state, "enemy", "e_other", Vector2i(0, 6), 40, 1, 1)
	var ally = _add_unit(state, "player", "p_ally", Vector2i(0, 7), 40, 1, 1)
	# 迷途候选（attack）：双方存活除 actor(pre_x) 与 chosen → [p_ally, enemy_hero, e_other]
	# 先选中间目标 e_other（索引 2），再误打候选=敌方除 e_other → [e_chosen, enemy_hero] 选 enemy_hero。
	var mid_pool: Array = []
	for unit in state.units_by_entry():
		if str(unit.battle_unit_id) == "p_x" or str(unit.battle_unit_id) == "e_chosen":
			continue
		mid_pool.append(unit)
	var mid_index := -1
	for i in mid_pool.size():
		if str(mid_pool[i].battle_unit_id) == "e_other":
			mid_index = i
	assert_true(mid_index >= 0, "e_other in confusion pool")
	var abilities := _abilities_with(1.0)
	var seed_value := 0
	for seed_try in range(1, 5000):
		var probe := BattleRNGScript.new(seed_try ^ MisTargetRulesDataScript.SEED_SALT)
		if probe.randf() >= 0.5:
			continue
		if int(probe.randi_range(0, mid_pool.size() - 1)) != mid_index:
			continue
		var n2 := 2
		var second_pool: Array = MisTargetRulesScript.candidates(state, attacker, "e_other")
		n2 = second_pool.size()
		var idx2 := -1
		for i in n2:
			if str(second_pool[i].battle_unit_id) == "enemy_hero":
				idx2 = i
		if idx2 < 0:
			continue
		if probe.randf() >= 1.0:
			continue
		if int(probe.randi_range(0, n2 - 1)) != idx2:
			continue
		seed_value = seed_try
		break
	assert_true(seed_value != 0, "found seed for both redirects")
	state.shop_pool_seed = seed_value
	var res: Dictionary = AttackRulesScript.apply_attack(
		state, "p_x", "e_chosen", {}, abilities
	)
	assert_true(bool(res.get("ok", false)), "attack ok")
	assert_true(bool(res.get("misdirected", false)), "misdirect triggered after confusion")
	assert_eq(state.confusion_events.size(), 1, "one confusion redirect event first")
	var conf_event: Dictionary = state.confusion_events[0]
	assert_eq(str(conf_event.get("type", "")), "confusion_redirect", "confusion event type")
	assert_eq(str(conf_event.get("action", "")), "attack", "action attack")
	assert_eq(str(conf_event.get("chosen_target_id", "")), "e_chosen", "confusion chosen")
	assert_eq(str(conf_event.get("actual_target_id", "")), "e_other", "confusion intermediate")
	assert_eq(state.misdirect_events.size(), 1, "one misdirect event second")
	var md_event: Dictionary = state.misdirect_events[0]
	assert_eq(str(md_event.get("chosen_target_id", "")), "e_other", "misdirect chosen is intermediate")
	assert_eq(str(md_event.get("actual_target_id", "")), "enemy_hero", "misdirect final target")
	assert_eq(int(res.get("damage", -1)), 4, "hero takes rarity 4")
	assert_eq(state.get_hero("enemy").hp, 26, "enemy hero 30 - 4")
	assert_eq(chosen.hp, 40, "original chosen untouched")
	assert_eq(other.hp, 40, "intermediate untouched")
	assert_eq(ally.hp, 40, "ally untouched")


func test_start_match_clears_misdirect_state_and_rng() -> void:
	var state = _state()
	var attacker = _attacker(state, Vector2i(4, 4))
	var chosen = _add_unit(state, "enemy", "e_chosen", Vector2i(4, 3), 40, 1, 1)
	_add_unit(state, "enemy", "e_other", Vector2i(0, 6), 40, 1, 1)
	var seed_value := _seed_for_actual(state, attacker, "e_chosen", 1.0, "e_other")
	state.shop_pool_seed = seed_value
	AttackRulesScript.apply_attack(state, "p_x", "e_chosen", {}, _abilities_with(1.0))
	assert_eq(state.misdirect_events.size(), 1, "event recorded")
	MisTargetRulesScript.rng_for(state)
	assert_true(state.has_meta(MisTargetRulesDataScript.RNG_META), "rng cached")
	MatchFlowScript.start_match(state)
	assert_eq(state.misdirect_events.size(), 0, "start_match clears events")
	assert_eq(int(state.misdirect_seq), 0, "start_match resets seq")
	assert_false(state.has_meta(MisTargetRulesDataScript.RNG_META), "start_match resets rng")
	assert_eq(state.get_meta(MisTargetRulesDataScript.EVENTS_META, [1]), [], "meta events cleared")
	assert_eq(int(state.get_meta(MisTargetRulesDataScript.SEQ_META, 1)), 0, "meta seq cleared")
	# 同种子重新开局：同一结果（确定性）。
	var s1 = _state()
	var a1 = _attacker(s1, Vector2i(4, 4))
	_add_unit(s1, "enemy", "e_chosen", Vector2i(4, 3), 40, 1, 1)
	_add_unit(s1, "enemy", "e_other", Vector2i(0, 6), 40, 1, 1)
	s1.shop_pool_seed = seed_value
	AttackRulesScript.apply_attack(s1, "p_x", "e_chosen", {}, _abilities_with(1.0))
	var s2 = _state()
	var a2 = _attacker(s2, Vector2i(4, 4))
	_add_unit(s2, "enemy", "e_chosen", Vector2i(4, 3), 40, 1, 1)
	_add_unit(s2, "enemy", "e_other", Vector2i(0, 6), 40, 1, 1)
	s2.shop_pool_seed = seed_value
	AttackRulesScript.apply_attack(s2, "p_x", "e_chosen", {}, _abilities_with(1.0))
	assert_eq(
		str(s1.misdirect_events[0].get("actual_target_id", "")),
		str(s2.misdirect_events[0].get("actual_target_id", "")),
		"same seed same misdirect target"
	)
