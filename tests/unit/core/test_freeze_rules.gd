extends "res://tests/test_case.gd"

## 通用「冻结」Q13 B 全面修订基线单测（decisions/0055 §6）：
## 什么都不能动（英雄 / 普通棋子同一套）、自动消耗行动、默认 1 回合 / 自冻 2 回合，
## 只锁棋子行动、与召唤失调 / 定身术 / 护罩并存互不顶替、清除条件、被冻结仍可被攻击选中。

const ConfigScript := preload("res://autoload/config_db.gd")
const MatchStateScript := preload("res://core/model/match_state.gd")
const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const StarRulesScript := preload("res://core/rules/star_rules.gd")
const ActionRulesScript := preload("res://core/rules/action_rules.gd")
const FreezeRulesScript := preload("res://core/rules/freeze_rules.gd")
const ImmobilizeRulesScript := preload("res://core/rules/immobilize_rules.gd")
const MovementRulesScript := preload("res://core/rules/movement_rules.gd")
const AttackRulesScript := preload("res://core/rules/attack_rules.gd")
const AbilityRulesScript := preload("res://core/rules/ability_rules.gd")
const CloudRulesScript := preload("res://core/rules/cloud_rules.gd")
const HuoyanRulesScript := preload("res://core/rules/huoyan_rules.gd")
const HealUnitRulesScript := preload("res://core/rules/heal_unit_rules.gd")
const ThreePointRulesScript := preload("res://core/rules/three_point_rules.gd")
const ProtectionShieldRulesScript := preload("res://core/rules/protection_shield_rules.gd")
const SellRulesScript := preload("res://core/rules/sell_rules.gd")
const MergeRulesScript := preload("res://core/rules/merge_rules.gd")
const QishierRulesScript := preload("res://core/rules/qishier_rules.gd")
const HaomaoRulesScript := preload("res://core/rules/haomao_rules.gd")

const STAR_SCALING := {"hp": [1.0, 2.0, 4.0], "atk": [1.0, 2.0, 4.0]}
const FREEZE_EVENT_FIELDS := [
	"type", "caster_id", "unit_id", "side", "owner_side",
	"reason", "remaining_turns", "cell", "effect_id",
]


func _hero_def() -> Dictionary:
	return {
		"is_hero": true, "rarity": 0,
		"attack_pattern": "any", "move_pattern": "any",
		"stats": {"hp": 30, "atk": 1, "mov": 1, "rng": 1},
	}


func _state(seed_value := 0):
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
	if seed_value != 0:
		state.shop_pool_seed = seed_value
	MatchFlowScript.start_match(state)
	state.get_player("player").gold = 100
	state.get_player("enemy").gold = 100
	return state


func _db():
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	return db


func _add_unit(
	state, side: String, id: String, def_id: String, cell: Vector2i, db, star := 1
):
	var piece: Dictionary = db.get_piece(def_id)
	var unit = BattleUnitScript.new()
	unit.setup_from_data(id, def_id, piece, side, cell, star)
	StarRulesScript.apply_to_unit(unit, piece, STAR_SCALING)
	unit.entry_seq = state.next_entry_seq()
	state.get_player(side).add_unit(unit)
	assert_true(state.board.place(id, cell), "place " + id)
	return unit


func _raw_unit(state, side: String, id: String, cell: Vector2i, abilities: Array = []):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(id, "test_piece", {
		"is_hero": false, "rarity": 1,
		"attack_pattern": "any", "move_pattern": "orthogonal",
		"abilities": abilities, "traits": [],
		"stats": {"hp": 40, "atk": 5, "mov": 3, "rng": 2},
	}, side, cell)
	unit.entry_seq = state.next_entry_seq()
	state.get_player(side).add_unit(unit)
	assert_true(state.board.place(id, cell), "place " + id)
	return unit


func _assert_freeze_event(event: Dictionary) -> void:
	assert_eq(event.size(), FREEZE_EVENT_FIELDS.size(), "freeze event has 9 fields")
	for key in FREEZE_EVENT_FIELDS:
		assert_true(event.has(key), "freeze event has %s" % key)


func test_default_duration_and_owner_turn_end_tick() -> void:
	var state = _state()
	var unit = _raw_unit(state, "player", "p_u", Vector2i(2, 6))
	var event := FreezeRulesScript.apply(state, unit)
	assert_eq(str(event.get("type", "")), "freeze_applied", "applied event")
	assert_eq(int(event.get("remaining_turns", 0)), 1, "default 1 turn")
	assert_eq(FreezeRulesScript.frozen_turns(unit), 1, "frozen turns 1")
	assert_true(ActionRulesScript.is_frozen(unit), "is frozen")
	assert_false(ActionRulesScript.can_act(unit), "auto consumes turn action")
	assert_eq(FreezeRulesScript.recorded_seq(state), 1, "seq 1")
	_assert_freeze_event(FreezeRulesScript.recorded_events(state)[0])
	# 对手回合结束不扣拥有者的冻结。
	MatchFlowScript.end_turn(state, "enemy")
	assert_eq(FreezeRulesScript.frozen_turns(unit), 1, "still 1 on opponent turn end")
	# 拥有者自己回合结束 -1 → 0。
	MatchFlowScript.end_turn(state, "player")
	assert_eq(FreezeRulesScript.frozen_turns(unit), 0, "expired on own turn end")
	assert_false(FreezeRulesScript.is_frozen(unit), "not frozen")
	assert_eq(FreezeRulesScript.recorded_seq(state), 2, "seq 2")
	var expired: Dictionary = FreezeRulesScript.recorded_events(state)[1]
	assert_eq(str(expired.get("type", "")), "freeze_expired", "expired event")
	assert_eq(str(expired.get("reason", "")), "expired", "reason expired")
	_assert_freeze_event(expired)
	assert_eq(FreezeRulesScript.recorded_events(state).size(), FreezeRulesScript.recorded_seq(state), "seq == size")


func test_self_freeze_two_own_turns_spans_opponent_turn() -> void:
	var state = _state()
	var unit = _raw_unit(state, "player", "p_u", Vector2i(2, 6))
	FreezeRulesScript.apply(state, unit, 2, "three_point_kill", "p_u")
	assert_eq(FreezeRulesScript.frozen_turns(unit), 2, "self freeze 2")
	MatchFlowScript.end_turn(state, "player")
	assert_eq(FreezeRulesScript.frozen_turns(unit), 1, "2 -> 1 at own turn end")
	MatchFlowScript.end_turn(state, "enemy")
	assert_eq(FreezeRulesScript.frozen_turns(unit), 1, "covers whole enemy turn")
	assert_false(ActionRulesScript.can_act(unit), "frozen on next own turn")
	MatchFlowScript.end_turn(state, "player")
	assert_eq(FreezeRulesScript.frozen_turns(unit), 0, "1 -> 0 at next own turn end")
	assert_true(ActionRulesScript.can_act(unit), "action restored after expiry")


func test_freeze_blocks_every_action_category_for_normal_and_hero() -> void:
	var db = _db()
	var state = _state()
	var attacker = _add_unit(state, "player", "p_zy", "zhe_yu", Vector2i(2, 6), db, 3)
	var hero = state.get_hero("player")
	hero.hp = 15
	var target = _raw_unit(state, "enemy", "e_t", Vector2i(3, 6))
	assert_true(ThreePointRulesScript.can_cast(state, attacker, db.get_ability("zheyu_yanzhisanfen")) == "", "buff castable before freeze")
	assert_true(AbilityRulesScript.apply_ability(
		state, "player_hero", "e_t", db.get_ability("hero_ink_general_skill")
	).get("ok", false), "hero skill works before freeze")
	hero.begin_turn()
	FreezeRulesScript.apply(state, attacker, 2)
	FreezeRulesScript.apply(state, hero, 2)
	# 普通棋子：移动 / 普攻 / 耗行动技能 / 免费技能 / 额度动作全禁。
	assert_false(ActionRulesScript.can_move(attacker), "no move")
	assert_false(ActionRulesScript.can_attack(attacker), "no attack")
	assert_false(ActionRulesScript.can_use_action_skill(attacker), "no action skill")
	assert_false(ActionRulesScript.can_act(attacker), "no any action")
	assert_true(ActionRulesScript.available_actions(attacker).is_empty(), "no available actions")
	assert_true(MovementRulesScript.reachable_cells(state.board, attacker).is_empty(), "no move cells")
	assert_false(MovementRulesScript.move_unit(state.board, attacker, Vector2i(3, 5), {}, state), "move_unit rejected")
	assert_false(AttackRulesScript.can_start_attack(state, attacker.battle_unit_id), "cannot start attack")
	assert_eq(AttackRulesScript.apply_attack(state, attacker.battle_unit_id, target.battle_unit_id).get("error_code", ""), "ERR_CANNOT_ACT", "attack rejected")
	assert_eq(ThreePointRulesScript.can_cast(state, attacker, db.get_ability("zheyu_yanzhisanfen")), "ERR_CANNOT_ACT", "free active blocked")
	# 英雄：英雄技能也被冻结全禁（Q13 B 修订后与普攻同套）。
	assert_false(ActionRulesScript.can_move(hero), "hero no move")
	assert_false(ActionRulesScript.can_attack(hero), "hero no attack")
	assert_false(ActionRulesScript.can_use_action_skill(hero), "hero no action skill")
	assert_eq(AbilityRulesScript.apply_ability(
		state, "player_hero", "e_t", db.get_ability("hero_ink_general_skill")
	).get("error_code", ""), "ERR_CANNOT_ACT", "hero skill blocked by freeze")
	db.free()


## S20 必修①：风怒单位打完第一击后若被自冻（3★ 炎之三分击杀，2 回合），
## can_attack_extra 必须与 _base_ready 同口径返回 false，不能再追加第二击。
func test_freeze_blocks_windfury_extra_attack_after_first_hit() -> void:
	var state = _state()
	var unit = _raw_unit(state, "player", "p_wf", Vector2i(2, 6))
	assert_true(unit.add_trait("windfury"), "gain windfury")
	unit.mark_attack()
	assert_eq(unit.attacks_made_this_turn, 1, "first attack recorded")
	assert_true(ActionRulesScript.can_attack_extra(unit),
		"windfury second hit available before freeze")
	FreezeRulesScript.apply(state, unit, 2, "three_point_kill", unit.battle_unit_id)
	assert_true(ActionRulesScript.is_frozen(unit), "self frozen after buffed kill")
	assert_false(ActionRulesScript.can_attack_extra(unit),
		"no windfury extra attack while frozen")
	assert_false(ActionRulesScript.can_attack(unit), "no attack while frozen")


## S20 必修①：三头六臂独立额度下，移动 / 放技能后仍保留攻击类别额度时自冻，
## can_attack_extra 同样必须返回 false（额度动作也在 Q13 B 冻结全禁集合内）。
func test_freeze_blocks_quota_remaining_attack_extra() -> void:
	var state = _state()
	var unit = _raw_unit(state, "player", "p_st", Vector2i(2, 6))
	unit.enable_action_categories(["move", "attack", "action_skill"])
	unit.mark_moved()
	assert_true(ActionRulesScript.uses_separate_quotas(unit), "quota unit")
	assert_eq(ActionRulesScript.attacks_left(unit), 1, "one attack quota left after move")
	assert_true(ActionRulesScript.can_attack_extra(unit),
		"quota attack append available before freeze")
	FreezeRulesScript.apply(state, unit, 2, "three_point_kill", unit.battle_unit_id)
	assert_true(ActionRulesScript.is_frozen(unit), "self frozen")
	assert_false(ActionRulesScript.can_attack_extra(unit),
		"frozen quota unit cannot append attack")
	assert_false(ActionRulesScript.can_attack(unit), "frozen quota unit cannot attack")


## 回归对照：非冻结单位的风怒第二击与三头六臂剩余攻击额度不受本次补漏影响。
func test_extra_attack_unaffected_without_freeze() -> void:
	var state = _state()
	var windfury = _raw_unit(state, "player", "p_wf2", Vector2i(3, 6))
	assert_true(windfury.add_trait("windfury"), "gain windfury")
	windfury.mark_attack()
	assert_true(ActionRulesScript.can_attack_extra(windfury),
		"windfury second hit still allowed without freeze")
	windfury.mark_attack()
	assert_false(ActionRulesScript.can_attack_extra(windfury),
		"no third attack after windfury cap exhausted")
	var quota = _raw_unit(state, "player", "p_q", Vector2i(4, 6))
	quota.enable_action_categories(["move", "attack", "action_skill"])
	quota.mark_action_skill_used()
	assert_eq(ActionRulesScript.attacks_left(quota), 1, "attack quota untouched by skill")
	assert_true(ActionRulesScript.can_attack_extra(quota),
		"quota attack after action skill still available without freeze")


func test_freeze_blocks_free_skills() -> void:
	var db = _db()
	var state = _state()
	var monkey = _add_unit(state, "player", "p_monkey", "monkey_king", Vector2i(1, 1), db)
	monkey.set_enhancements(["monkey_enhance_yinshen", "monkey_enhance_huoyan"])
	monkey.begin_mark("e_t", 3)
	var healer = _add_unit(state, "player", "p_nai", "nai_cha_mei", Vector2i(5, 6), db)
	var target = _raw_unit(state, "enemy", "e_t", Vector2i(3, 2))
	FreezeRulesScript.apply(state, monkey, 2)
	FreezeRulesScript.apply(state, healer, 2)
	# 筋斗云 / 火眼金睛 / 续杯均被冻结禁用。
	assert_eq(CloudRulesScript.check(state, monkey, db.get_ability("monkey_somersault_cloud")), "ERR_CANNOT_ACT", "cloud blocked")
	assert_eq(HuoyanRulesScript.check_caster(state, monkey, db.get_ability("monkey_enhance_huoyan")), "ERR_CANNOT_ACT", "huoyan blocked")
	assert_false(HealUnitRulesScript.can_use(state, healer, db.get_ability("nai_cha_mei_xubei")), "heal blocked")
	assert_eq(HealUnitRulesScript.apply(state, healer.battle_unit_id, healer.battle_unit_id, db.get_ability("nai_cha_mei_xubei")).get("error_code", ""), "ERR_CANNOT_ACT", "heal cast blocked")
	assert_false(AbilityRulesScript.can_use_free(state, monkey, db.get_ability("monkey_somersault_cloud")), "can_use_free false")
	assert_false(AbilityRulesScript.can_use_free(state, healer, db.get_ability("nai_cha_mei_xubei")), "can_use_free heal false")
	db.free()


func test_freeze_coexists_with_summ_sick_immobilize_and_shield() -> void:
	var state = _state()
	var unit = _raw_unit(state, "player", "p_u", Vector2i(2, 6))
	unit.entered_board_this_turn = true
	FreezeRulesScript.apply(state, unit, 2)
	unit.add_timed_effect("protection_shield", "player", 5)
	unit.add_timed_effect("immobilize", "enemy", 1, {"blocks": ["move", "attack", "action_skill", "free_skill"]})
	assert_eq(FreezeRulesScript.frozen_turns(unit), 2, "freeze intact")
	assert_true(unit.has_timed_effect("immobilize"), "immobilize intact")
	assert_true(unit.has_protection_shield(), "shield intact")
	assert_true(unit.entered_board_this_turn, "summoning sick intact")
	ProtectionShieldRulesScript.end_shield_on_unit(state, unit, "manual")
	assert_eq(FreezeRulesScript.frozen_turns(unit), 2, "shield end does not clear freeze")
	assert_true(unit.has_timed_effect("immobilize"), "shield end does not clear immobilize")


func test_frozen_unit_still_targetable_and_takes_damage() -> void:
	var state = _state()
	var attacker = _raw_unit(state, "player", "p_a", Vector2i(3, 6))
	var target = _raw_unit(state, "enemy", "e_t", Vector2i(3, 4))
	FreezeRulesScript.apply(state, target, 2)
	var result := AttackRulesScript.apply_attack(state, "p_a", "e_t")
	assert_true(bool(result.get("ok", false)), "frozen target can be attacked")
	assert_eq(int(result.get("damage", 0)), 5, "takes normal ATK damage")
	assert_eq(int(target.hp), 35, "hp reduced")
	assert_eq(FreezeRulesScript.frozen_turns(target), 2, "damage does not clear freeze")


func test_does_not_lock_shop_and_clears_on_sell_merge_death_and_rescue() -> void:
	var db = _db()
	var state = _state()
	var unit = _add_unit(state, "player", "p_nai", "nai_cha_mei", Vector2i(2, 6), db)
	FreezeRulesScript.apply(state, unit, 2)
	# 出售不受冻结限制，且清除冻结并写公开事件。
	var sell: Dictionary = SellRulesScript.sell_unit(state, "player", "p_nai", db.pieces)
	assert_true(bool(sell.get("ok", false)), "frozen unit can be sold")
	assert_false(FreezeRulesScript.is_frozen(unit), "freeze cleared on sell")
	var events := FreezeRulesScript.recorded_events(state)
	assert_eq(str(events.back().get("reason", "")), "sold", "sell clear reason")
	# 三合清除冻结。
	var u1 = _add_unit(state, "player", "p_m1", "feng_ge", Vector2i(1, 6), db)
	var u2 = _add_unit(state, "player", "p_m2", "feng_ge", Vector2i(2, 6), db)
	var u3 = _add_unit(state, "player", "p_m3", "feng_ge", Vector2i(3, 6), db)
	FreezeRulesScript.apply(state, u3, 2)
	assert_true(bool(MergeRulesScript.try_merge(state, "player", "feng_ge", 1, db.pieces).get("ok", false)), "merge succeeds")
	assert_false(FreezeRulesScript.is_frozen(u3), "freeze cleared on merge")
	# 死亡清除冻结。
	var dying = _raw_unit(state, "enemy", "e_d", Vector2i(3, 1))
	FreezeRulesScript.apply(state, dying, 2)
	dying.take_damage(100)
	MatchFlowScript.check_match_end(state)
	assert_false(FreezeRulesScript.is_frozen(dying), "freeze cleared on death")
	assert_eq(str(FreezeRulesScript.recorded_events(state).back().get("reason", "")), "target_died", "death clear reason")
	# 救命毫毛救回清除冻结。
	var monkey = _add_unit(state, "player", "p_mk", "monkey_king", Vector2i(4, 6), db)
	monkey.add_enhancement("monkey_enhance_haomao")
	monkey.enhancement_origins["monkey_enhance_haomao"] = monkey.battle_unit_id
	FreezeRulesScript.apply(state, monkey, 2)
	monkey.take_damage(100)
	assert_true(bool(monkey.haomao_rescue_pending), "haomao pending")
	HaomaoRulesScript.resolve_rescues(state)
	assert_false(FreezeRulesScript.is_frozen(monkey), "freeze cleared on haomao rescue")
	assert_eq(str(FreezeRulesScript.recorded_events(state).back().get("reason", "")), "haomao_rescue", "rescue clear reason")
	db.free()


func test_transform_follows_current_form_and_immobilize_events_independent() -> void:
	var db = _db()
	var state = _state()
	var monkey = _add_unit(state, "player", "p_mk", "monkey_king", Vector2i(4, 6), db)
	var target = _add_unit(state, "enemy", "e_zy", "zhe_yu", Vector2i(4, 3), db)
	var transform_ability = db.get_ability("monkey_enhance_qishier")
	monkey.add_enhancement("monkey_enhance_qishier")
	assert_true(QishierRulesScript.apply(state, monkey.battle_unit_id, target.battle_unit_id, transform_ability).get("ok", false), "transform ok")
	FreezeRulesScript.apply(state, monkey, 2)
	assert_true(FreezeRulesScript.is_frozen(monkey), "transformed form frozen")
	assert_false(ActionRulesScript.can_act(monkey), "transformed frozen cannot act")
	var before_immobilize_seq := int(state.immobilize_seq)
	FreezeRulesScript.clear_on_unit(state, monkey, "test_clear")
	assert_eq(int(state.immobilize_seq), before_immobilize_seq, "freeze clear does not touch immobilize events")
	assert_eq(FreezeRulesScript.recorded_events(state).size(), FreezeRulesScript.recorded_seq(state), "seq == size")
	db.free()


func test_start_match_clears_freeze_events_and_rng() -> void:
	var state = _state(7)
	var unit = _raw_unit(state, "player", "p_u", Vector2i(2, 6))
	FreezeRulesScript.apply(state, unit, 2)
	assert_eq(FreezeRulesScript.recorded_seq(state), 1, "one event")
	MatchFlowScript.start_match(state)
	assert_eq(FreezeRulesScript.recorded_seq(state), 0, "events cleared on start_match")
	assert_true(FreezeRulesScript.recorded_events(state).is_empty(), "events empty")
	assert_eq(FreezeRulesScript.frozen_turns(unit), 2, "start_match does not mutate existing unit timed effects; rematch rebuilds units")
