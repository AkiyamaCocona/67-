extends "res://tests/test_case.gd"

## 哲宇·炎之男三分球核心单测（decisions/0055 §2）：
## 命中率档位、2★ 落后追分、3★ 炎之三分覆盖与自冻、打铁零联动、确定性随机、
## 公开事件形状、与既有管线联动（火眼 / 风怒 / 卵神 / 闪避 / 荆棘 / 反击 / 毫毛 / 迷途 / 72变）。

const ConfigScript := preload("res://autoload/config_db.gd")
const MatchStateScript := preload("res://core/model/match_state.gd")
const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const StarRulesScript := preload("res://core/rules/star_rules.gd")
const ActionRulesScript := preload("res://core/rules/action_rules.gd")
const AttackRulesScript := preload("res://core/rules/attack_rules.gd")
const ThreePointRulesScript := preload("res://core/rules/three_point_rules.gd")
const ThreePointRulesDataScript := preload("res://core/rules/three_point_rules_data.gd")
const FreezeRulesScript := preload("res://core/rules/freeze_rules.gd")
const BattleRNGScript := preload("res://core/rng/battle_rng.gd")
const QishierRulesScript := preload("res://core/rules/qishier_rules.gd")
const CoinFlipRulesScript := preload("res://core/rules/coin_flip_rules.gd")

const STAR_SCALING := {"hp": [1.0, 2.0, 4.0], "atk": [1.0, 2.0, 4.0]}
const EVENT_FIELDS := ThreePointRulesDataScript.EVENT_FIELDS


func _hero_def() -> Dictionary:
	return {
		"is_hero": true, "rarity": 0,
		"attack_pattern": "any", "move_pattern": "any",
		"stats": {"hp": 30, "atk": 1, "mov": 1, "rng": 1},
	}


func _state(seed_value := 11):
	var state = MatchStateScript.new()
	assert_true(state.setup(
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
	), "state setup")
	state.shop_pool_seed = seed_value
	MatchFlowScript.start_match(state)
	state.get_player("player").gold = 100
	state.get_player("enemy").gold = 100
	return state


func _db():
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	return db


func _add_piece(state, side: String, id: String, def_id: String, cell: Vector2i, db, star := 1):
	var piece: Dictionary = db.get_piece(def_id)
	var unit = BattleUnitScript.new()
	unit.setup_from_data(id, def_id, piece, side, cell, star)
	StarRulesScript.apply_to_unit(unit, piece, STAR_SCALING)
	unit.entry_seq = state.next_entry_seq()
	state.get_player(side).add_unit(unit)
	assert_true(state.board.place(id, cell), "place " + id)
	return unit


func _add_raw(state, side: String, id: String, cell: Vector2i,
	hp := 60, atk := 5, traits: Array = [], keyword_values: Dictionary = {}):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(id, "test_piece", {
		"is_hero": false, "rarity": 1,
		"attack_pattern": "any", "move_pattern": "orthogonal",
		"abilities": ["basic_attack"], "traits": traits,
		"keyword_values": keyword_values,
		"stats": {"hp": hp, "atk": atk, "mov": 3, "rng": 2},
	}, side, cell)
	for key in keyword_values:
		if not unit.has_trait(str(key)):
			unit.set_keyword(str(key), int(keyword_values[key]))
	unit.entry_seq = state.next_entry_seq()
	state.get_player(side).add_unit(unit)
	assert_true(state.board.place(id, cell), "place " + id)
	return unit


## 找一枚首次 randf()*100 落在 [lo, hi) 的确定性种子（注入 BattleRNG）。
func _seed_for_roll(lo: float, hi: float) -> int:
	for seed_value in range(1, 4000):
		var roll: float = BattleRNGScript.new(seed_value).randf() * 100.0
		if roll >= lo and roll < hi:
			return seed_value
	assert_true(false, "seed found for roll [%.1f, %.1f)" % [lo, hi])
	return 1


func _shot(state, attacker_id: String, target_id: String, roll_seed: int,
	db, coin_flip_rng = null) -> Dictionary:
	return AttackRulesScript.apply_attack(
		state, attacker_id, target_id, db.treasures, db.abilities,
		BattleRNGScript.new(roll_seed), Vector2i(-1, -1), coin_flip_rng,
		BattleRNGScript.new(roll_seed)
	)


func _assert_shot_event(event: Dictionary) -> void:
	assert_eq(event.size(), EVENT_FIELDS.size(), "three_point event has 17 fields")
	for key in EVENT_FIELDS:
		assert_true(event.has(key), "three_point event has %s" % key)
	assert_true(float(event.get("chance", -1.0)) >= 0.0 and float(event.get("chance", 101.0)) <= 100.0, "chance 0..100")


func test_hp_bands_with_equality_and_event_shape() -> void:
	var db = _db()
	var state = _state()
	var zy = _add_piece(state, "player", "p_zy", "zhe_yu", Vector2i(3, 6), db, 1)
	var target = _add_raw(state, "enemy", "e_t", Vector2i(3, 4))
	# 1★ max_hp 8：hp 8 (>50%) → 40%；hp 4 (=50%) → 50%；hp 2 (=25%) → 60%。
	zy.hp = 8
	var r1 := _shot(state, "p_zy", "e_t", _seed_for_roll(40.0, 99.9), db)
	assert_false(bool(r1.get("three_point_hit", true)), "40% band miss on roll 40..100")
	assert_eq(float(r1["three_point_event"].get("chance", 0.0)), 40.0, "40% chance above 50% hp")
	zy.begin_turn()
	zy.hp = 4
	var r2 := _shot(state, "p_zy", "e_t", _seed_for_roll(50.0, 99.9), db)
	assert_eq(float(r2["three_point_event"].get("chance", 0.0)), 50.0, "50% chance at exactly 50% hp")
	assert_false(bool(r2.get("three_point_hit", true)), "50% band miss on roll 50..100")
	zy.begin_turn()
	zy.hp = 2
	var r3 := _shot(state, "p_zy", "e_t", _seed_for_roll(60.0, 99.9), db)
	assert_eq(float(r3["three_point_event"].get("chance", 0.0)), 60.0, "60% chance at exactly 25% hp")
	assert_false(bool(r3.get("three_point_hit", true)), "60% band miss on roll 60..100")
	assert_eq(ThreePointRulesScript.recorded_seq(state), 3, "3 public events")
	assert_eq(ThreePointRulesScript.recorded_events(state).size(), 3, "seq == size")
	for raw in ThreePointRulesScript.recorded_events(state):
		_assert_shot_event(raw)
	assert_eq(int(target.hp), 60, "misses never change target hp")


func test_hit_enters_damage_pipeline_and_miss_zero_side_effects() -> void:
	var db = _db()
	var state = _state()
	var zy = _add_piece(state, "player", "p_zy", "zhe_yu", Vector2i(3, 6), db, 1)
	var target = _add_raw(state, "enemy", "e_t", Vector2i(3, 4), 60, 5, ["thorns", "counterattack"], {"thorns": 2})
	var miss_events_before = state.counterattack_events.duplicate(true)
	var r_miss := _shot(state, "p_zy", "e_t", _seed_for_roll(40.0, 99.0), db)
	assert_false(bool(r_miss.get("three_point_hit", true)), "miss")
	assert_eq(int(r_miss.get("damage", -1)), 0, "0 damage")
	assert_true(zy.has_acted_this_turn, "miss counts as attack attempt")
	assert_eq(int(zy.attacks_made_this_turn), 1, "miss increments attacks_made")
	assert_eq(state.counterattack_events, miss_events_before, "no counterattack on miss")
	assert_eq(int(state.thorns_seq), 0, "no thorns on miss")
	zy.begin_turn()
	var r_hit := _shot(state, "p_zy", "e_t", _seed_for_roll(0.0, 39.0), db)
	assert_true(bool(r_hit.get("three_point_hit", false)), "hit")
	assert_eq(int(r_hit.get("damage", 0)), 4, "raw ATK 4 enters pipeline")
	assert_eq(int(target.hp), 56, "target lost 4 hp")
	assert_eq(int(r_hit.get("reflected", 0)), 2, "thorns triggered on hit")
	assert_eq(int(state.counterattack_events.size()), 1, "counterattack triggered on hit")


func test_legality_checked_before_roll_and_no_event_on_reject() -> void:
	var db = _db()
	var state = _state()
	var zy = _add_piece(state, "player", "p_zy", "zhe_yu", Vector2i(3, 6), db, 1)
	var far = _add_raw(state, "enemy", "e_far", Vector2i(3, 1))
	zy.entered_board_this_turn = true
	var res := _shot(state, "p_zy", "e_far", _seed_for_roll(0.0, 10.0), db)
	assert_false(bool(res.get("ok", false)), "summoning sick attack rejected")
	assert_eq(str(res.get("error_code", "")), "ERR_CANNOT_ACT", "reject code")
	assert_eq(ThreePointRulesScript.recorded_seq(state), 0, "no roll event on rejection")
	zy.entered_board_this_turn = false
	res = _shot(state, "p_zy", "e_far", _seed_for_roll(0.0, 10.0), db)
	assert_eq(str(res.get("error_code", "")), "ERR_OUT_OF_RANGE", "range checked before roll")
	assert_eq(ThreePointRulesScript.recorded_seq(state), 0, "still no roll event")


func test_chase_plus_ten_and_one_point_five_including_hero() -> void:
	var db = _db()
	var state = _state()
	var zy = _add_piece(state, "player", "p_zy", "zhe_yu", Vector2i(3, 6), db, 2)
	zy.hp = 16
	var target = _add_raw(state, "enemy", "e_t", Vector2i(3, 4), 60, 1)
	# 己方英雄 30 >= 敌方英雄 30：不满足追分，40% / ×1.0。
	var r_none := _shot(state, "p_zy", "e_t", _seed_for_roll(40.0, 49.0), db)
	assert_eq(float(r_none["three_point_event"].get("chance", 0.0)), 40.0, "no chase 40%")
	assert_false(bool(r_none.get("three_point_hit", true)), "roll 40..50 misses 40%")
	zy.begin_turn()
	var enemy_hero = state.get_hero("enemy")
	enemy_hero.hp = 31  # 己方 30 < 31
	var r_chase := _shot(state, "p_zy", "e_t", _seed_for_roll(40.0, 49.0), db)
	assert_true(bool(r_chase.get("three_point_hit", false)), "chase +10% hits at 45")
	assert_eq(float(r_chase["three_point_event"].get("chance", 0.0)), 50.0, "40 + 10 = 50")
	assert_eq(float(r_chase["three_point_event"].get("multiplier", 1.0)), 1.5, "x1.5")
	assert_eq(int(r_chase.get("damage", 0)), 12, "floor(8 * 1.5) = 12")
	assert_eq(int(target.hp), 48, "target lost 12")
	# 把哲宇移到英雄射程内：打英雄 2★ rarity 2 点数 ×1.5 = 3。
	zy.begin_turn()
	assert_true(state.board.move(Vector2i(3, 6), Vector2i(4, 2)), "move near enemy hero")
	zy.pos = Vector2i(4, 2)
	var r_hero := _shot(state, "p_zy", "enemy_hero", _seed_for_roll(0.0, 49.0), db)
	assert_eq(int(r_hero.get("damage", 0)), 3, "floor(rarity 2 * 1.5) = 3 vs hero")
	assert_eq(int(enemy_hero.hp), 28, "hero lost 3")


func test_active_cast_conditions_and_once_per_turn_and_zero_side_effects() -> void:
	var db = _db()
	var state = _state()
	var zy = _add_piece(state, "player", "p_zy", "zhe_yu", Vector2i(3, 6), db, 3)
	var active = db.get_ability("zheyu_yanzhisanfen")
	assert_eq(ThreePointRulesScript.can_cast(state, zy, active), "ERR_CONDITION_NOT_MET", "blocked before condition")
	var gold_before: int = int(state.get_player("player").gold)
	var fail := ThreePointRulesScript.apply_cast(state, zy.battle_unit_id, active)
	assert_false(bool(fail.get("ok", false)), "cast fails")
	assert_eq(state.get_player("player").gold, gold_before, "no gold spent on failure")
	assert_false(ThreePointRulesScript.next_shot_buff(zy), "no buff on failure")
	assert_eq(ThreePointRulesScript.recorded_seq(state), 0, "no event on failure")
	# 含等号：己方英雄 HP = 15。
	state.get_hero("player").hp = 15
	var cast := ThreePointRulesScript.apply_cast(state, zy.battle_unit_id, active)
	assert_true(bool(cast.get("ok", false)), "hero hp 15 condition met")
	assert_eq(state.get_player("player").gold, gold_before - 3, "3 gold spent")
	assert_true(ThreePointRulesScript.next_shot_buff(zy), "buff active")
	assert_false(zy.has_acted_this_turn, "free skill does not consume action")
	assert_eq(str(cast["three_point_event"].get("type", "")), "three_point_cast", "cast event")
	_assert_shot_event(cast["three_point_event"])
	assert_eq(ThreePointRulesScript.can_cast(state, zy, active), "ERR_ALREADY_USED", "once per turn")
	state.get_hero("player").hp = 30
	assert_true(ThreePointRulesScript.next_shot_buff(zy), "buff persists after condition invalid")


func test_active_self_hp_quarter_condition_and_summ_sick_cast() -> void:
	var db = _db()
	var state = _state()
	var zy = _add_piece(state, "player", "p_zy", "zhe_yu", Vector2i(3, 6), db, 3)
	zy.hp = 9  # 3★ max_hp 32；32 * 25% = 8 → 9 不满足
	var active = db.get_ability("zheyu_yanzhisanfen")
	assert_eq(ThreePointRulesScript.can_cast(state, zy, active), "ERR_CONDITION_NOT_MET", "9/32 > 25%")
	zy.hp = 8  # 等号满足
	zy.entered_board_this_turn = true
	assert_eq(ThreePointRulesScript.can_cast(state, zy, active), "", "summoning sick can cast free skill")
	assert_true(bool(ThreePointRulesScript.apply_cast(state, zy.battle_unit_id, active).get("ok", false)), "cast at exactly 25% hp")
	assert_false(ActionRulesScript.can_attack(zy), "summoning sick still blocks attack")


func test_active_overrides_chase_and_expires_on_turn_end() -> void:
	var db = _db()
	var state = _state()
	var zy = _add_piece(state, "player", "p_zy", "zhe_yu", Vector2i(3, 6), db, 3)
	state.get_hero("player").hp = 15
	state.get_hero("enemy").hp = 30  # 2★ 落后追分条件也满足
	assert_true(bool(ThreePointRulesScript.apply_cast(state, zy.battle_unit_id, db.get_ability("zheyu_yanzhisanfen")).get("ok", false)), "cast")
	var target = _add_raw(state, "enemy", "e_t", Vector2i(3, 4), 100, 1)
	var r := _shot(state, "p_zy", "e_t", _seed_for_roll(40.0, 89.0), db)
	assert_eq(float(r["three_point_event"].get("chance", 0.0)), 90.0, "fixed 90% overrides band + chase +10%")
	assert_eq(float(r["three_point_event"].get("multiplier", 1.0)), 3.0, "fixed x3.0 overrides x1.5 (no x4.5)")
	assert_eq(int(r.get("damage", 0)), 48, "floor(16 * 3.0) = 48")
	assert_false(ThreePointRulesScript.next_shot_buff(zy), "buff consumed by shot")
	assert_eq(int(FreezeRulesScript.frozen_turns(zy)), 0, "no self freeze when target survives")
	zy.begin_turn()
	assert_true(bool(ThreePointRulesScript.apply_cast(state, zy.battle_unit_id, db.get_ability("zheyu_yanzhisanfen")).get("ok", false)), "cast again next turn")
	MatchFlowScript.end_turn(state, "player")
	assert_false(ThreePointRulesScript.next_shot_buff(zy), "buff expires at own turn end")


## 数据驱动：3★ buffed 命中率必须读 next_shot_buff.chance（与 UI 同一权威源），
## 不再有隐藏硬编码 0.9；把能力数据副本的 chance 改为 0.8 后，判定百分比与命中结果跟随。
func test_buffed_chance_reads_next_shot_buff_data() -> void:
	var db = _db()
	var state = _state()
	var zy = _add_piece(state, "player", "p_zy", "zhe_yu", Vector2i(3, 6), db, 3)
	state.get_hero("player").hp = 15
	# 只改 duplicate(true) 的测试副本，不写生产 JSON / ConfigDB。
	var abilities: Dictionary = db.abilities.duplicate(true)
	var active: Dictionary = abilities["zheyu_yanzhisanfen"]
	var buff_effect := ThreePointRulesDataScript.find_effect(
		active, ThreePointRulesDataScript.EFFECT_NEXT_SHOT_BUFF
	)
	assert_false(buff_effect.is_empty(), "real ability has next_shot_buff")
	assert_eq(float(buff_effect.get("chance", 0.0)), 0.9, "production data chance is 0.9")
	buff_effect["chance"] = 0.8
	assert_true(bool(ThreePointRulesScript.apply_cast(
		state, zy.battle_unit_id, active
	).get("ok", false)), "cast with mutated ability data")
	var target = _add_raw(state, "enemy", "e_t", Vector2i(3, 4), 100, 1)
	# roll ∈ [80,90)：新口径 80% 打铁；旧实现恒 90% 时该 roll 会命中（变异可杀）。
	var roll_seed := _seed_for_roll(80.0, 90.0)
	var r := AttackRulesScript.apply_attack(
		state, "p_zy", "e_t", db.treasures, abilities,
		BattleRNGScript.new(roll_seed), Vector2i(-1, -1), null,
		BattleRNGScript.new(roll_seed)
	)
	assert_true(bool(r.get("ok", false)), "attack resolves")
	assert_eq(float(r["three_point_event"].get("chance", 0.0)), 80.0, "chance follows data 0.8 → 80%")
	assert_false(bool(r.get("three_point_hit", true)), "roll [80,90) misses at 80% (hardcoded 0.9 would hit)")
	assert_eq(int(r.get("damage", -1)), 0, "miss deals no damage")
	assert_eq(int(target.hp), 100, "target hp unchanged on miss")
	# 兼容回退：缺 buff effect / 缺 chance 键 / 非数值 / 越界 → 90%（直接锁定 helper 口径）。
	var shot_def := {"chance_bands": [{"hp_gt_percent": 0, "chance": 0.4}]}
	var strike_only := {"effects": [{"type": "three_point_strike"}]}
	assert_eq(
		ThreePointRulesScript._chance_percent(zy, shot_def, false, true, strike_only),
		90.0, "missing buff effect falls back to 90"
	)
	var missing_key := {"effects": [
		{"type": "three_point_strike"},
		{"type": "next_shot_buff", "damage_multiplier": 3.0},
	]}
	assert_eq(
		ThreePointRulesScript._chance_percent(zy, shot_def, false, true, missing_key),
		90.0, "missing chance key falls back to 90"
	)
	var non_numeric := {"effects": [
		{"type": "three_point_strike"},
		{"type": "next_shot_buff", "chance": "0.8"},
	]}
	assert_eq(
		ThreePointRulesScript._chance_percent(zy, shot_def, false, true, non_numeric),
		90.0, "non-numeric chance falls back to 90"
	)
	var out_of_range := {"effects": [
		{"type": "three_point_strike"},
		{"type": "next_shot_buff", "chance": 1.5},
	]}
	assert_eq(
		ThreePointRulesScript._chance_percent(zy, shot_def, false, true, out_of_range),
		90.0, "out-of-range chance falls back to 90"
	)
	var valid := {"effects": [
		{"type": "three_point_strike"},
		{"type": "next_shot_buff", "chance": 0.8},
	]}
	assert_eq(
		ThreePointRulesScript._chance_percent(zy, shot_def, false, true, valid),
		80.0, "direct helper also follows 0.8"
	)


func test_buff_consumed_on_miss_and_miss_zero_damage() -> void:
	var db = _db()
	var state = _state()
	var zy = _add_piece(state, "player", "p_zy", "zhe_yu", Vector2i(3, 6), db, 3)
	state.get_hero("player").hp = 15
	assert_true(bool(ThreePointRulesScript.apply_cast(state, zy.battle_unit_id, db.get_ability("zheyu_yanzhisanfen")).get("ok", false)), "cast")
	var target = _add_raw(state, "enemy", "e_t", Vector2i(3, 4), 100, 1)
	var r := _shot(state, "p_zy", "e_t", _seed_for_roll(90.0, 99.9), db)
	assert_false(bool(r.get("three_point_hit", true)), "90% can miss")
	assert_eq(int(r.get("damage", -1)), 0, "miss 0 damage")
	assert_eq(int(target.hp), 100, "target hp unchanged")
	assert_false(ThreePointRulesScript.next_shot_buff(zy), "buff consumed on miss")
	assert_eq(int(FreezeRulesScript.frozen_turns(zy)), 0, "no self freeze on miss")


func test_self_freeze_two_on_buffed_kill_and_not_on_regular_kill() -> void:
	var db = _db()
	var state = _state()
	var zy = _add_piece(state, "player", "p_zy", "zhe_yu", Vector2i(3, 6), db, 3)
	var target = _add_raw(state, "enemy", "e_t", Vector2i(3, 4), 15, 1)
	# 40% 档命中普通击杀（16 伤 ≥ 15 HP）不自冻。
	var r_normal := _shot(state, "p_zy", "e_t", _seed_for_roll(0.0, 39.0), db)
	assert_true(bool(r_normal.get("three_point_hit", false)), "normal hit")
	assert_false(target.is_alive(), "normal target killed and removed")
	assert_eq(int(FreezeRulesScript.frozen_turns(zy)), 0, "normal kill no freeze")
	# 覆盖普攻击杀 → 自冻 2。
	zy.begin_turn()
	var target2 = _add_raw(state, "enemy", "e_t2", Vector2i(4, 4), 15, 1)
	state.get_hero("player").hp = 15
	assert_true(bool(ThreePointRulesScript.apply_cast(state, zy.battle_unit_id, db.get_ability("zheyu_yanzhisanfen")).get("ok", false)), "cast")
	var r_buff := _shot(state, "p_zy", "e_t2", _seed_for_roll(0.0, 89.0), db)
	assert_true(bool(r_buff.get("three_point_hit", false)), "buffed hit")
	assert_false(target2.is_alive(), "target killed and removed")
	assert_eq(int(FreezeRulesScript.frozen_turns(zy)), 2, "self freeze 2")
	assert_eq(int(r_buff["three_point_event"].get("frozen_turns", 0)), 2, "event frozen_turns 2")
	var last_freeze: Dictionary = FreezeRulesScript.recorded_events(state).back()
	assert_eq(str(last_freeze.get("type", "")), "freeze_applied", "freeze event written before DEATH_CHECK")
	assert_eq(str(last_freeze.get("reason", "")), "three_point_kill", "freeze reason")


func test_self_freeze_on_hero_kill_without_writing_after_match_over() -> void:
	var db = _db()
	var state = _state()
	var zy = _add_piece(state, "player", "p_zy", "zhe_yu", Vector2i(4, 2), db, 3)
	state.get_hero("player").hp = 15
	var enemy_hero = state.get_hero("enemy")
	enemy_hero.hp = 5  # floor(rarity 2 * 3.0) = 6 >= 5
	assert_true(bool(ThreePointRulesScript.apply_cast(state, zy.battle_unit_id, db.get_ability("zheyu_yanzhisanfen")).get("ok", false)), "cast")
	var r := _shot(state, "p_zy", "enemy_hero", _seed_for_roll(0.0, 89.0), db)
	assert_true(bool(r.get("three_point_hit", false)), "hit hero")
	assert_eq(int(r.get("damage", 0)), 6, "6 damage to hero")
	assert_false(enemy_hero.is_alive(), "hero died")
	assert_eq(int(FreezeRulesScript.frozen_turns(zy)), 2, "self freeze written before check_match_end")
	assert_eq(str(r.get("winner", "")), "player", "hero death ends match")
	var freeze_seq := FreezeRulesScript.recorded_seq(state)
	var before := FreezeRulesScript.frozen_turns(zy)
	var event := ThreePointRulesScript.maybe_self_freeze(state, zy, enemy_hero, {"buffed": true, "freeze_turns": 2})
	assert_true(event.is_empty(), "no freeze after match over")
	assert_eq(FreezeRulesScript.recorded_seq(state), freeze_seq, "no event after match over")
	assert_eq(FreezeRulesScript.frozen_turns(zy), before, "frozen turns unchanged")


func test_no_self_freeze_on_divine_shield_dodge_or_haomao() -> void:
	var db = _db()
	var state = _state()
	var zy = _add_piece(state, "player", "p_zy", "zhe_yu", Vector2i(3, 6), db, 3)
	state.get_hero("player").hp = 15
	# 圣盾全额挡下：0 掉血、不 pending_death、不自冻。
	var shielded = _add_raw(state, "enemy", "e_s", Vector2i(3, 4), 10, 0, ["divine_shield"])
	assert_true(bool(ThreePointRulesScript.apply_cast(state, zy.battle_unit_id, db.get_ability("zheyu_yanzhisanfen")).get("ok", false)), "cast 1")
	var r1 := _shot(state, "p_zy", "e_s", _seed_for_roll(0.0, 89.0), db)
	assert_eq(int(r1.get("damage", -1)), 0, "divine shield blocks all")
	assert_false(bool(shielded.pending_death), "no pending_death")
	assert_eq(int(FreezeRulesScript.frozen_turns(zy)), 0, "no self freeze on divine shield block")
	# 救命毫毛救回：hp_lost 0，无 pending_death，不自冻。
	zy.begin_turn()
	var haomao = _add_piece(state, "enemy", "e_hm", "monkey_king", Vector2i(4, 4), db)
	haomao.add_enhancement("monkey_enhance_haomao")
	haomao.enhancement_origins["monkey_enhance_haomao"] = haomao.battle_unit_id
	assert_true(bool(ThreePointRulesScript.apply_cast(state, zy.battle_unit_id, db.get_ability("zheyu_yanzhisanfen")).get("ok", false)), "cast 2")
	var r2 := _shot(state, "p_zy", "e_hm", _seed_for_roll(0.0, 89.0), db)
	assert_eq(int(r2.get("hp_lost", -1)), 0, "haomao intercepts")
	assert_false(bool(haomao.pending_death), "no pending_death")
	assert_eq(int(FreezeRulesScript.frozen_turns(zy)), 0, "no self freeze on haomao rescue")


func test_huoyan_windfury_and_misdirect_interactions() -> void:
	var db = _db()
	var state = _state()
	var zy = _add_piece(state, "player", "p_zy", "zhe_yu", Vector2i(3, 6), db, 1)
	zy.set_keyword("windfury", 1)
	var target = _add_raw(state, "enemy", "e_t", Vector2i(3, 4), 100, 1)
	zy.begin_mark("e_t", 3)  # 火眼 +2
	var first := _shot(state, "p_zy", "e_t", _seed_for_roll(0.0, 39.0), db)
	assert_eq(float(first["three_point_event"].get("multiplier", 1.0)), 1.0, "no chase raw x1")
	assert_eq(int(first.get("damage", 0)), 6, "ATK 4 + huoyan 2")
	assert_false(zy.has_mark(), "huoyan consumed on attack")
	zy.begin_turn()
	zy.begin_mark("e_t", 3)
	var second := _shot(state, "p_zy", "e_t", _seed_for_roll(0.0, 39.0), db)
	assert_true(bool(second.get("three_point_hit", false)), "windfury second hit")
	assert_eq(int(ThreePointRulesScript.recorded_seq(state)), 2, "two shot events for windfury")
	zy.begin_turn()
	zy.set_enhancements(["xiaoxue_wudawuzhuang"])
	var mis_seed := _seed_for_roll(0.0, 39.0)
	var third := _shot(state, "p_zy", "e_t", mis_seed, db, BattleRNGScript.new(mis_seed))
	assert_true(bool(third.get("ok", false)), "attack with misdirect succeeds")
	assert_eq(int(ThreePointRulesScript.recorded_seq(state)), 3, "third shot event recorded")


func test_coin_flip_dodge_and_true_damage_on_hit_only() -> void:
	var db = _db()
	var state = _state()
	var zy = _add_piece(state, "player", "p_zy", "zhe_yu", Vector2i(3, 6), db, 2)
	var target = _add_raw(state, "enemy", "e_t", Vector2i(3, 4), 100, 1, ["dodge"], {"dodge": 100})
	var target2 = _add_raw(state, "enemy", "e_cf", Vector2i(4, 4), 100, 1)
	var r1 := _shot(state, "p_zy", "e_t", _seed_for_roll(0.0, 49.0), db)
	assert_true(bool(r1.get("dodged", false)), "dodge triggered on three-point hit")
	assert_eq(int(CoinFlipRulesScript.recorded_events(state).size()), 0, "no coin flip on dodged hit")
	assert_eq(int(r1["three_point_event"].get("damage", -1)), 0, "reported 0 damage on dodge")
	zy.begin_turn()
	var r2 := _shot(state, "p_zy", "e_cf", _seed_for_roll(50.0, 99.0), db)
	assert_false(bool(r2.get("three_point_hit", true)), "miss")
	assert_eq(int(CoinFlipRulesScript.recorded_events(state).size()), 0, "no coin flip on miss")


func test_dinghai_true_damage_and_confusion_redirect_interactions() -> void:
	var db = _db()
	var state = _state(77)
	var zy = _add_piece(state, "player", "p_zy", "zhe_yu", Vector2i(3, 6), db, 1)
	var egg = _add_piece(state, "enemy", "e_luan", "luan_shen", Vector2i(3, 4), db)
	var ally = _add_piece(state, "player", "p_ally", "zhe_yu", Vector2i(4, 6), db, 1)
	# 迷途重定向：挂敌方英雄 target_confusion；命中同一敌方卵神触发被动2 抛硬币。
	var enemy_hero = state.get_hero("enemy")
	enemy_hero.add_timed_effect("target_confusion", "player", 1, {"chance": 0.5})
	var seed := _seed_for_roll(0.0, 39.0)
	var r := _shot(state, "p_zy", "e_luan", seed, db, BattleRNGScript.new(seed))
	assert_true(bool(r.get("ok", false)), "attack with confusion + coin flip resolves")
	assert_eq(int(ThreePointRulesScript.recorded_seq(state)), 1, "one three_point event")
	var actual_target: String = str(r.get("target_id", ""))
	if actual_target == "p_ally":
		assert_eq(int(CoinFlipRulesScript.recorded_events(state).size()), 0, "same-side redirect no coin flip")
	else:
		assert_eq(int(CoinFlipRulesScript.recorded_events(state).size()), 1, "enemy target coin flip on hit")
	# 打铁不进入卵神抛硬币管线。
	zy.begin_turn()
	zy.hp = zy.max_hp
	var egg_miss = _add_piece(state, "enemy", "e_luan_m", "luan_shen", Vector2i(2, 4), db)
	var flip_before := CoinFlipRulesScript.recorded_events(state).size()
	var miss := _shot(state, "p_zy", "e_luan_m", _seed_for_roll(60.0, 99.0), db, BattleRNGScript.new(77))
	assert_false(bool(miss.get("three_point_hit", true)), "miss: %s" % str(miss))
	assert_eq(int(CoinFlipRulesScript.recorded_events(state).size()), flip_before, "no coin flip on miss")
	# 定海神针真伤：真伤标记保留，被动2 按既有管线不触发（decisions/0044 §5.2）。
	zy.begin_turn()
	zy.equip_treasure("dinghai_shenzhen")
	var egg2 = _add_piece(state, "enemy", "e_luan2", "luan_shen", Vector2i(4, 4), db)
	var flips_before := CoinFlipRulesScript.recorded_events(state).size()
	var true_hit := _shot(state, "p_zy", "e_luan2", _seed_for_roll(0.0, 39.0), db, BattleRNGScript.new(77))
	assert_true(bool(true_hit.get("true_damage", false)), "dinghai true damage retained on hit")
	assert_eq(int(CoinFlipRulesScript.recorded_events(state).size()), flips_before, "true damage skips incoming coin flip")
	assert_true(bool(true_hit.get("three_point_hit", false)), "hit confirmed")


func test_determinism_same_seed_and_event_clearing() -> void:
	var db = _db()
	var signatures: Array = []
	for run in 2:
		var state = _state(12345)
		var zy = _add_piece(state, "player", "p_zy", "zhe_yu", Vector2i(3, 6), db, 2)
		var target = _add_raw(state, "enemy", "e_t", Vector2i(3, 4), 100, 1)
		zy.begin_mark("e_t", 3)
		var r1 := _shot(state, "p_zy", "e_t", _seed_for_roll(0.0, 49.0), db)
		zy.begin_turn()
		var r2 := _shot(state, "p_zy", "e_t", _seed_for_roll(50.0, 99.0), db)
		signatures.append([
			r1.get("damage"), r1.get("three_point_hit"),
			r2.get("damage"), r2.get("three_point_hit"),
			target.hp, ThreePointRulesScript.recorded_seq(state),
		])
	assert_eq(signatures[0], signatures[1], "same seed produces identical results")
	var state = _state(12345)
	assert_eq(ThreePointRulesScript.recorded_seq(state), 0, "start_match clears three_point events")


func test_qishier_copy_and_freeze_gate() -> void:
	var db = _db()
	var state = _state()
	var monkey = _add_piece(state, "player", "p_mk", "monkey_king", Vector2i(4, 6), db)
	var zy = _add_piece(state, "enemy", "e_zy", "zhe_yu", Vector2i(4, 3), db, 3)
	var ability = db.get_ability("monkey_enhance_qishier")
	monkey.add_enhancement("monkey_enhance_qishier")
	assert_true(bool(QishierRulesScript.apply(state, monkey.battle_unit_id, zy.battle_unit_id, ability).get("ok", false)), "transform into zhe_yu")
	assert_true(monkey.abilities.has("zheyu_sanfen"), "copy gains sanfen")
	assert_true(monkey.abilities.has("zheyu_yanzhisanfen"), "copy gains yanzhisanfen")
	assert_true(ThreePointRulesScript.shot_effect(monkey, db.abilities).has("chance_bands"), "copy shoots three-pointers")
	FreezeRulesScript.apply(state, monkey, 2)
	assert_eq(ThreePointRulesScript.can_cast(state, monkey, db.get_ability("zheyu_yanzhisanfen")), "ERR_CANNOT_ACT", "frozen copy cannot cast")
