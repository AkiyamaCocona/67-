extends "res://tests/test_case.gd"

## 3★ 限定技能「雪中迷途」target_confusion（按 spec 推荐默认）：
## - 4 金 + 行动、整局一次（limited_used 持久）、挂在敌方英雄 1 个完整回合（敌下回合结束到期）；
## - 重定向白名单：attack / ability（英雄技能）/ enhancement（火眼、定身、画地、七十二变）；
##   原命令先通过正常全部合法性校验，之后掷骰（共用 mis_target_rng），触发后绕过原目标限制；
## - 候选：普攻=双方存活全部单位；技能/强化=双方存活非英雄 copyable；排除行动者与原目标；
## - 公开事件 confusion_cast(6) / confusion_redirect(9) / confusion_expired(4)，全量累积 seq==size。

const MatchStateScript = preload("res://core/model/match_state.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const StarRulesScript = preload("res://core/rules/star_rules.gd")
const MergeRulesScript = preload("res://core/rules/merge_rules.gd")
const DeploymentRulesScript = preload("res://core/rules/deployment_rules.gd")
const KeywordRulesScript = preload("res://core/rules/keyword_rules.gd")
const AttackRulesScript = preload("res://core/rules/attack_rules.gd")
const AbilityRulesScript = preload("res://core/rules/ability_rules.gd")
const HuoyanRulesScript = preload("res://core/rules/huoyan_rules.gd")
const ImmobilizeRulesScript = preload("res://core/rules/immobilize_rules.gd")
const ProtectionShieldRulesScript = preload("res://core/rules/protection_shield_rules.gd")
const QishierRulesScript = preload("res://core/rules/qishier_rules.gd")
const ShenwaiRulesScript = preload("res://core/rules/shenwai_rules.gd")
const AnjianWallRulesScript = preload("res://core/rules/anjian_wall_rules.gd")
const DurationRulesScript = preload("res://core/rules/duration_rules.gd")
const TargetConfusionRulesScript = preload("res://core/rules/target_confusion_rules.gd")
const TargetConfusionRulesDataScript = preload("res://core/rules/target_confusion_rules_data.gd")
const MisTargetRulesScript = preload("res://core/rules/mis_target_rules.gd")
const MisTargetRulesDataScript = preload("res://core/rules/mis_target_rules_data.gd")
const LimitedSkillRulesScript = preload("res://core/rules/limited_skill_rules.gd")
const HaomaoRulesScript = preload("res://core/rules/haomao_rules.gd")
const BattleRNGScript = preload("res://core/rng/battle_rng.gd")
const ConfigScript := preload("res://autoload/config_db.gd")

const STAR_SCALING := {"hp": [1.0, 2.0, 4.0], "atk": [1.0, 2.0, 4.0]}
const SKILL_ID := "xiaoxue_xuezhongmitu"
const HUOYAN_ID := "monkey_enhance_huoyan"
const DINGSHEN_ID := "monkey_enhance_dingshen"
const HUADI_ID := "monkey_enhance_huadi"
const QISHIER_ID := "monkey_enhance_qishier"
const CAST_KEYS := ["type", "caster_id", "caster_side", "target_side", "cell", "remaining_turns"]
const REDIRECT_KEYS := [
	"type", "actor_id", "actor_side", "action", "ability_id",
	"chosen_target_id", "chosen_cell", "actual_target_id", "actual_cell",
]
const EXPIRED_KEYS := ["type", "target_side", "owner_side", "reason"]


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
	hp := 40, atk := 6, rarity := 1, traits: Array = [],
	keyword_values: Dictionary = {}, abilities: Array = ["basic_attack"], rng := 1,
	def_id := "test_piece", star := 1
):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(id, def_id, {
		"is_hero": false, "rarity": rarity,
		"attack_pattern": "any", "move_pattern": "orthogonal",
		"abilities": abilities, "traits": traits, "keyword_values": keyword_values,
		"stats": {"hp": hp, "atk": atk, "mov": 3, "rng": rng},
		"flags": {"copyable": true, "sellable": true, "benchable": true},
	}, side, cell, star)
	for key in keyword_values:
		if not unit.has_trait(str(key)):
			unit.set_keyword(str(key), int(keyword_values[key]))
	unit.entry_seq = state.next_entry_seq()
	state.get_player(side).add_unit(unit)
	assert_true(state.board.place(id, cell), "place " + id)
	return unit


func _xiaoxue_db(state, side: String, id: String, cell: Vector2i, star: int, db):
	var piece: Dictionary = db.get_piece("xiaoxue")
	var unit = BattleUnitScript.new()
	unit.setup_from_data(id, "xiaoxue", piece, side, cell, star)
	StarRulesScript.apply_to_unit(unit, piece, STAR_SCALING)
	unit.entry_seq = state.next_entry_seq()
	state.get_player(side).add_unit(unit)
	assert_true(state.board.place(id, cell), "place " + id)
	return unit


func _attach_confusion(state, side: String, owner_side: String, chance := 0.5, turns := 1):
	var hero = state.get_hero(side)
	hero.add_timed_effect("target_confusion", owner_side, turns, {
		"caster_id": owner_side + "_hero", "caster_side": owner_side,
		"chance": chance, "ability_id": SKILL_ID,
	})
	return hero


func _find_redirect_seed(
	state, actor, action: String, chosen_id: String, chance: float,
	want_actual_id: String, want_trigger := true
) -> int:
	var pool: Array = TargetConfusionRulesScript._candidates(state, actor, action, chosen_id)
	var idx := -1
	for i in pool.size():
		if str(pool[i].battle_unit_id) == want_actual_id:
			idx = i
	if want_trigger:
		assert_true(idx >= 0, "want_actual_id %s must be in candidate pool" % want_actual_id)
	for seed_try in range(1, 4000):
		var probe := BattleRNGScript.new(seed_try ^ MisTargetRulesDataScript.SEED_SALT)
		var roll: float = probe.randf()
		if want_trigger and roll >= chance:
			continue
		if not want_trigger and roll < chance:
			continue
		if want_trigger and pool.size() > 1:
			if int(probe.randi_range(0, pool.size() - 1)) != idx:
				continue
		return seed_try
	return 0


func _stress_seed(state, actor, action, chosen_id, chance, want_actual_id) -> int:
	var seed_value := _find_redirect_seed(state, actor, action, chosen_id, chance, want_actual_id)
	assert_true(seed_value != 0, "found redirect seed")
	state.shop_pool_seed = seed_value
	MisTargetRulesScript.reset_rng(state)
	return seed_value


func test_cast_checks_side_effects_and_event_shape() -> void:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	var ability: Dictionary = db.get_ability(SKILL_ID)
	var state = _state()
	var caster = _xiaoxue_db(state, "player", "p_x", Vector2i(3, 4), 3, db)
	assert_true(caster.abilities.has(SKILL_ID), "3★ unlocks skill")
	assert_eq(TargetConfusionRulesScript.check(state, caster, ability), "", "baseline castable")
	# 金币不足：reject + 零副作用。
	state.get_player("player").gold = 3
	assert_eq(TargetConfusionRulesScript.check(state, caster, ability),
		TargetConfusionRulesScript.DataScript.ERR_NOT_ENOUGH_GOLD, "needs 4 gold")
	var fail_res: Dictionary = TargetConfusionRulesScript.apply(state, "p_x", ability)
	assert_false(bool(fail_res.get("ok", true)), "apply fails on gold")
	assert_eq(int(state.get_player("player").gold), 3, "gold unchanged on failure")
	assert_false(caster.has_acted_this_turn, "action unchanged on failure")
	assert_eq(state.confusion_events.size(), 0, "no events on failure")
	assert_true(caster.limited_used.is_empty(), "limited_used unchanged on failure")
	assert_true(TargetConfusionRulesScript.active_confusion(state, "enemy").is_empty(), "no effect on failure")
	state.get_player("player").gold = 100
	# 其他失败条件：side / phase / pending / 非英雄 / 召唤失调 / 已行动 / 定身 / 非 3★ / 不在棋盘。
	var enemy_turn = _state()
	var ec = _xiaoxue_db(enemy_turn, "player", "p_x", Vector2i(3, 4), 3, db)
	enemy_turn.active_side = "enemy"
	assert_eq(TargetConfusionRulesScript.check(enemy_turn, ec, ability),
		TargetConfusionRulesDataScript.ERR_NOT_YOUR_TURN, "wrong turn")
	enemy_turn.active_side = "player"
	enemy_turn.phase = "TURN_END"
	assert_eq(TargetConfusionRulesScript.check(enemy_turn, ec, ability),
		TargetConfusionRulesDataScript.ERR_PHASE, "wrong phase")
	enemy_turn.phase = "TURN_ACTIONS"
	enemy_turn.pending_merge = {"side": "player"}
	assert_eq(TargetConfusionRulesScript.check(enemy_turn, ec, ability),
		TargetConfusionRulesDataScript.ERR_PENDING_MERGE, "pending merge")
	enemy_turn.pending_merge = {}
	enemy_turn.pending_chest = {"side": "player", "index": 0}
	assert_eq(TargetConfusionRulesScript.check(enemy_turn, ec, ability),
		TargetConfusionRulesDataScript.ERR_PENDING_CHEST, "pending chest")
	enemy_turn.pending_chest = {}
	assert_eq(TargetConfusionRulesScript.check(enemy_turn, enemy_turn.get_hero("player"), ability),
		TargetConfusionRulesDataScript.ERR_NO_CASTER, "hero cannot cast")
	ec.entered_board_this_turn = true
	assert_eq(TargetConfusionRulesScript.check(enemy_turn, ec, ability),
		TargetConfusionRulesDataScript.ERR_CANNOT_ACT, "summoning sick")
	ec.entered_board_this_turn = false
	ec.has_acted_this_turn = true
	assert_eq(TargetConfusionRulesScript.check(enemy_turn, ec, ability),
		TargetConfusionRulesDataScript.ERR_CANNOT_ACT, "already acted")
	ec.has_acted_this_turn = false
	ec.add_timed_effect("immobilize", "enemy", 1, {"blocks": ["action_skill"]})
	assert_eq(TargetConfusionRulesScript.check(enemy_turn, ec, ability),
		TargetConfusionRulesDataScript.ERR_CANNOT_ACT, "immobilized action skill")
	ec.remove_timed_effects("immobilize")
	state.board.remove_at(Vector2i(3, 4))
	assert_eq(TargetConfusionRulesScript.check(state, caster, ability),
		TargetConfusionRulesDataScript.ERR_NO_CASTER, "caster must occupy board cell")
	assert_true(state.board.place("p_x", Vector2i(3, 4)), "restore")
	# 2★ 未解锁技能。
	var two = _xiaoxue_db(state, "player", "p_x2", Vector2i(1, 6), 2, db)
	assert_eq(TargetConfusionRulesScript.check(state, two, ability),
		TargetConfusionRulesDataScript.ERR_NO_EFFECT, "2★ has no skill")
	# 成功施放：扣 4 金 + 行动 + limited_used + 挂敌方英雄 + 事件 6 字段。
	var res: Dictionary = TargetConfusionRulesScript.apply(state, "p_x", ability)
	assert_true(bool(res.get("ok", false)), "cast ok")
	assert_eq(str(res.get("error_code", "x")), "", "no error code")
	assert_eq(str(res.get("caster_id", "")), "p_x", "result caster_id")
	assert_eq(str(res.get("ability_id", "")), SKILL_ID, "result ability_id")
	assert_eq(str(res.get("target_side", "")), "enemy", "result target side")
	assert_eq(int(res.get("remaining_turns", 0)), 1, "result turns 1")
	assert_eq((res.get("events", []) as Array).size(), 1, "one event returned")
	assert_eq(int(state.get_player("player").gold), 96, "4 gold spent")
	assert_true(caster.has_acted_this_turn, "action consumed")
	assert_true(caster.action_skill_used_this_turn, "action skill used flag")
	assert_true(LimitedSkillRulesScript.is_used(caster, SKILL_ID), "limited_used recorded")
	var hero = state.get_hero("enemy")
	var effect: Dictionary = hero.get_timed_effect("target_confusion")
	assert_false(effect.is_empty(), "enemy hero has effect")
	assert_eq(str(effect.get("owner_side", "")), "player", "owner_side is caster side")
	assert_eq(int(effect.get("remaining_turns", 0)), 1, "1 full turn")
	var payload: Dictionary = effect.get("payload", {})
	assert_eq(str(payload.get("caster_id", "")), "p_x", "payload caster_id")
	assert_eq(str(payload.get("caster_side", "")), "player", "payload caster_side")
	assert_almost_eq(float(payload.get("chance", 0.0)), 0.5, 0.0001, "payload chance 0.5")
	assert_eq(str(payload.get("ability_id", "")), SKILL_ID, "payload ability_id")
	assert_eq(state.confusion_events.size(), 1, "one event")
	assert_eq(int(state.confusion_seq), 1, "seq == size")
	var event: Dictionary = state.confusion_events[0]
	assert_eq(event.size(), 6, "confusion_cast has 6 fields")
	for key in CAST_KEYS:
		assert_true(event.has(key), "cast event has %s" % key)
	assert_eq(str(event.get("type", "")), "confusion_cast", "cast type")
	assert_eq(str(event.get("caster_id", "")), "p_x", "event caster")
	assert_eq(str(event.get("caster_side", "")), "player", "event caster_side")
	assert_eq(str(event.get("target_side", "")), "enemy", "event target_side")
	assert_eq(event.get("cell"), Vector2i(4, 0), "event cell enemy hero pos")
	assert_eq(int(event.get("remaining_turns", 0)), 1, "event remaining_turns")
	# 限定已用：重置行动后仍拒绝 ERR_LIMITED_USED，零副作用。
	caster.begin_turn()
	assert_eq(TargetConfusionRulesScript.check(state, caster, ability),
		TargetConfusionRulesDataScript.ERR_LIMITED_USED, "limited used error")
	var again: Dictionary = TargetConfusionRulesScript.apply(state, "p_x", ability)
	assert_false(bool(again.get("ok", true)), "second cast rejected")
	assert_eq(str(again.get("error_code", "")), TargetConfusionRulesDataScript.ERR_LIMITED_USED,
		"error code ERR_LIMITED_USED")
	assert_eq(int(state.get_player("player").gold), 96, "no extra gold spent")
	assert_eq(state.confusion_events.size(), 1, "no extra event")
	db.free()


func test_expiry_on_enemy_turn_end_and_active_helpers() -> void:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	var ability: Dictionary = db.get_ability(SKILL_ID)
	var state = _state()
	var caster = _xiaoxue_db(state, "player", "p_x", Vector2i(3, 4), 3, db)
	assert_true(TargetConfusionRulesScript.active_confusion(state, "enemy").is_empty(), "no active")
	assert_eq(TargetConfusionRulesScript.confusion_turns(state, "enemy"), 0, "turns 0")
	assert_true(TargetConfusionRulesScript.apply(state, "p_x", ability).get("ok", false), "cast ok")
	var active: Dictionary = TargetConfusionRulesScript.active_confusion(state, "enemy")
	assert_eq(int(active.get("remaining_turns", 0)), 1, "active remaining 1")
	assert_almost_eq(float(active.get("chance", 0.0)), 0.5, 0.0001, "active chance 0.5")
	assert_eq(str(active.get("caster_id", "")), "p_x", "active caster id")
	assert_eq(str(active.get("caster_side", "")), "player", "active caster side")
	assert_eq(str(active.get("ability_id", "")), SKILL_ID, "active ability id")
	assert_eq(TargetConfusionRulesScript.confusion_turns(state, "enemy"), 1, "turns 1")
	# 施法方回合结束不扣；敌方（目标方）回合结束到期并写 confusion_expired。
	var caster_player = state.get_player("player")
	caster_player.gold = 100
	var end_player: Dictionary = MatchFlowScript.end_turn(state, "player")
	assert_true(bool(end_player.get("ok", false)), "player end turn ok")
	assert_eq(TargetConfusionRulesScript.confusion_turns(state, "enemy"), 1, "owner turn end does not tick")
	var end_enemy: Dictionary = MatchFlowScript.end_turn(state, "enemy")
	assert_true(bool(end_enemy.get("ok", false)), "enemy end turn ok")
	assert_eq(TargetConfusionRulesScript.confusion_turns(state, "enemy"), 0, "expired at enemy turn end")
	assert_true(state.get_hero("enemy").get_timed_effect("target_confusion").is_empty(), "effect removed")
	assert_eq(state.confusion_events.size(), 2, "cast + expired")
	assert_eq(int(state.confusion_seq), 2, "seq == size")
	var expired: Dictionary = state.confusion_events[1]
	assert_eq(expired.size(), 4, "confusion_expired has 4 fields")
	for key in EXPIRED_KEYS:
		assert_true(expired.has(key), "expired event has %s" % key)
	assert_eq(str(expired.get("type", "")), "confusion_expired", "expired type")
	assert_eq(str(expired.get("target_side", "")), "enemy", "expired target_side")
	assert_eq(str(expired.get("owner_side", "")), "player", "expired owner_side")
	assert_eq(str(expired.get("reason", "")), "expired", "expired reason")
	# 施法者死亡 / 移除不影响效果；到期后不再重定向。
	var state2 = _state()
	var caster2 = _xiaoxue_db(state2, "player", "p_x", Vector2i(3, 4), 3, db)
	TargetConfusionRulesScript.apply(state2, "p_x", ability)
	state2.board.remove_at(Vector2i(3, 4))
	state2.get_player("player").remove_unit("p_x")
	assert_eq(TargetConfusionRulesScript.confusion_turns(state2, "enemy"), 1,
		"caster removal does not end effect")
	assert_false(caster2 == null, "caster reference still exists")
	# 重复施放（另一名 3★ 小雪）：刷新不叠层、只剩 1 条效果。
	var second = _xiaoxue_db(state2, "player", "p_x2", Vector2i(2, 4), 3, db)
	var first_effect_id := int(state2.get_hero("enemy").get_timed_effect("target_confusion").get("id", -1))
	var res2: Dictionary = TargetConfusionRulesScript.apply(state2, "p_x2", ability)
	assert_true(bool(res2.get("ok", false)), "second caster refresh ok")
	var count := 0
	for eff in state2.get_hero("enemy").timed_effects:
		if str(eff.get("kind", "")) == "target_confusion":
			count += 1
	assert_eq(count, 1, "refresh does not stack effects")
	var refreshed: Dictionary = state2.get_hero("enemy").get_timed_effect("target_confusion")
	assert_true(int(refreshed.get("id", -1)) != first_effect_id, "old effect replaced by new")
	assert_eq(str(refreshed.get("payload", {}).get("caster_id", "")), "p_x2", "payload caster refreshed")
	db.free()


func test_redirect_attack_helpers_and_same_side_rules() -> void:
	var state = _state()
	# 玩家英雄被敌方挂迷途（owner_side=enemy），玩家方行动被重定向。
	_attach_confusion(state, "player", "enemy", 0.5, 1)
	var attacker = _add_unit(state, "player", "p_atk", Vector2i(4, 4), 60, 12, 4)
	var chosen = _add_unit(state, "enemy", "e_chosen", Vector2i(4, 3), 40, 2, 1)
	var ally = _add_unit(state, "player", "p_ally", Vector2i(0, 6), 40, 5, 1,
		["counterattack", "thorns"], {"thorns": 3, "dodge": 100})
	var other_enemy = _add_unit(state, "enemy", "e_other", Vector2i(0, 3), 40, 2, 1)
	# attack 候选 = 双方存活全部（含英雄），排除 actor 与 chosen。
	var pool: Array = TargetConfusionRulesScript._candidates(state, attacker, "attack", "e_chosen")
	var ids: Array = []
	for u in pool:
		ids.append(str(u.battle_unit_id))
	for expected_id in ["player_hero", "enemy_hero", "p_ally", "e_other"]:
		assert_true(ids.has(expected_id), "attack pool includes " + expected_id)
	assert_false(ids.has("p_atk"), "attack pool excludes actor")
	assert_false(ids.has("e_chosen"), "attack pool excludes chosen")
	# 无效 action 不掷骰不产事件。
	assert_true(TargetConfusionRulesScript.maybe_redirect(state, attacker, "move", "", "e_chosen",
		Vector2i(4, 3)).is_empty(), "move not redirected")
	assert_eq(state.confusion_events.size(), 0, "no event for move")
	# 未触发种子：正常打原目标，无事件。
	var miss_seed := _find_redirect_seed(state, attacker, "attack", "e_chosen", 0.5, "", false)
	assert_true(miss_seed != 0, "found no-trigger seed")
	state.shop_pool_seed = miss_seed
	MisTargetRulesScript.reset_rng(state)
	var miss_res: Dictionary = AttackRulesScript.apply_attack(state, "p_atk", "e_chosen")
	assert_true(bool(miss_res.get("ok", false)), "attack ok")
	assert_eq(str(miss_res.get("target_id", "")), "e_chosen", "not redirected hits chosen")
	assert_eq(chosen.hp, 28, "chosen 40 - 12")
	assert_eq(state.confusion_events.size(), 0, "no redirect event on roll fail")
	# 重置战斗状态后测触发到己方普通棋子（友伤：不反击、不闪避、卵神不掷币，但荆棘照常）。
	var state2 = _state()
	_attach_confusion(state2, "player", "enemy", 0.5, 1)
	var attacker2 = _add_unit(state2, "player", "p_atk", Vector2i(4, 4), 60, 12, 4)
	var chosen2 = _add_unit(state2, "enemy", "e_chosen", Vector2i(4, 3), 40, 2, 1)
	var ally2 = _add_unit(state2, "player", "p_ally", Vector2i(0, 6), 40, 5, 1,
		["counterattack", "thorns"], {"thorns": 3, "dodge": 100})
	_add_unit(state2, "enemy", "e_other", Vector2i(0, 3), 40, 2, 1)
	_stress_seed(state2, attacker2, "attack", "e_chosen", 0.5, "p_ally")
	var res2: Dictionary = AttackRulesScript.apply_attack(state2, "p_atk", "e_chosen")
	assert_true(bool(res2.get("ok", false)), "redirected attack ok")
	assert_eq(str(res2.get("target_id", "")), "p_ally", "redirected to ally")
	assert_eq(chosen2.hp, 40, "chosen untouched")
	# 普攻 12 打到己方普通棋子（ATK 管线 12）；不闪避、不反击、卵神不掷币，荆棘照常。
	assert_eq(ally2.hp, 28, "ally 40 - 12 = 28")
	assert_eq(attacker2.hp, 57, "attacker 60 - 3 thorns = 57")
	assert_eq(state2.counterattack_events.size(), 0, "same side does not counterattack")
	assert_eq(state2.dodge_events.size(), 0, "same side does not dodge")
	assert_eq(state2.confusion_events.size(), 1, "one redirect event")
	var ev: Dictionary = state2.confusion_events[0]
	assert_eq(ev.size(), 9, "confusion_redirect has 9 fields")
	for key in REDIRECT_KEYS:
		assert_true(ev.has(key), "redirect event has %s" % key)
	assert_eq(str(ev.get("type", "")), "confusion_redirect", "event type")
	assert_eq(str(ev.get("actor_id", "")), "p_atk", "actor_id")
	assert_eq(str(ev.get("actor_side", "")), "player", "actor_side")
	assert_eq(str(ev.get("action", "")), "attack", "action attack")
	assert_eq(str(ev.get("ability_id", "")), "", "attack ability_id empty")
	assert_eq(str(ev.get("chosen_target_id", "")), "e_chosen", "chosen id")
	assert_eq(ev.get("chosen_cell"), Vector2i(4, 3), "chosen cell")
	assert_eq(str(ev.get("actual_target_id", "")), "p_ally", "actual id")
	assert_eq(ev.get("actual_cell"), Vector2i(0, 6), "actual cell")
	# 重定向到己方英雄：普通棋子 → 英雄按 rarity 4；致死则己方英雄死亡 → 对方胜（match_end）。
	var state3 = _state()
	_attach_confusion(state3, "player", "enemy", 0.5, 1)
	var attacker3 = _add_unit(state3, "player", "p_atk", Vector2i(4, 4), 60, 12, 4)
	_add_unit(state3, "enemy", "e_chosen", Vector2i(4, 3), 40, 2, 1)
	_add_unit(state3, "player", "p_ally", Vector2i(0, 6), 40, 5, 1)
	_add_unit(state3, "enemy", "e_other", Vector2i(0, 3), 40, 2, 1)
	state3.get_hero("player").hp = 4
	_stress_seed(state3, attacker3, "attack", "e_chosen", 0.5, "player_hero")
	var res3: Dictionary = AttackRulesScript.apply_attack(state3, "p_atk", "e_chosen")
	assert_true(bool(res3.get("ok", false)), "friendly hero redirect ok")
	assert_eq(str(res3.get("winner", "")), "enemy", "killing own hero loses match")
	assert_eq(str(state3.winner), "enemy", "state winner enemy")
	assert_true(state3.is_match_over(), "match over")
	# 重定向到敌方英雄 / 隐身 / 护罩 / 射程外 / 嘲讽：绕过原目标限制。
	var state4 = _state()
	_attach_confusion(state4, "player", "enemy", 0.5, 1)
	var attacker4 = _add_unit(state4, "player", "p_atk", Vector2i(4, 4), 60, 12, 4)
	var taunt_chosen = _add_unit(state4, "enemy", "e_taunt", Vector2i(4, 3), 40, 2, 1,
		["taunt"], {})
	var far = _add_unit(state4, "enemy", "e_far", Vector2i(0, 7), 40, 2, 1)
	_add_unit(state4, "player", "p_ally", Vector2i(0, 6), 40, 5, 1)
	_stress_seed(state4, attacker4, "attack", "e_taunt", 0.5, "e_far")
	var res4: Dictionary = AttackRulesScript.apply_attack(state4, "p_atk", "e_taunt")
	assert_true(bool(res4.get("ok", false)), "taunt chosen valid; redirect to far enemy")
	assert_eq(str(res4.get("target_id", "")), "e_far", "redirected to out-of-range enemy")
	assert_eq(far.hp, 28, "far enemy took 12")
	assert_eq(taunt_chosen.hp, 40, "taunt chosen untouched")
	# 隐身 / 护罩目标。
	var state5 = _state()
	_attach_confusion(state5, "player", "enemy", 0.5, 1)
	var attacker5 = _add_unit(state5, "player", "p_atk", Vector2i(4, 4), 60, 12, 4)
	_add_unit(state5, "enemy", "e_chosen", Vector2i(4, 3), 40, 2, 1)
	var stealth = _add_unit(state5, "enemy", "e_stealth", Vector2i(0, 6), 40, 2, 1)
	stealth.begin_stealth(2)
	var guarded = _add_unit(state5, "enemy", "e_guard", Vector2i(0, 7), 40, 2, 1)
	guarded.add_timed_effect("protection_shield", "enemy", 2, {})
	_add_unit(state5, "player", "p_ally", Vector2i(1, 6), 40, 5, 1)
	_stress_seed(state5, attacker5, "attack", "e_chosen", 0.5, "e_stealth")
	var res5: Dictionary = AttackRulesScript.apply_attack(state5, "p_atk", "e_chosen")
	assert_true(bool(res5.get("ok", false)), "stealth redirect ok")
	assert_eq(stealth.hp, 28, "stealth enemy took 12 (can be targeted)")
	assert_true(stealth.is_stealthed(), "stealth not broken by being hit")
	# 再打一次（重置 actor 行动）重定向到护罩内目标 → 免疫 0。
	attacker5.begin_turn()
	_stress_seed(state5, attacker5, "attack", "e_chosen", 0.5, "e_guard")
	var res5b: Dictionary = AttackRulesScript.apply_attack(state5, "p_atk", "e_chosen")
	assert_true(bool(res5b.get("ok", false)), "shielded redirect ok")
	assert_eq(guarded.hp, 40, "shielded enemy immune")
	assert_true(bool(res5b.get("immune", false)), "immune true")


func test_redirect_hero_ability_pool_and_execution() -> void:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	var ink: Dictionary = db.get_ability("hero_ink_general_skill")
	var state = _state()
	var hero = state.get_hero("player")
	var hero_id := str(hero.battle_unit_id)
	_attach_confusion(state, "player", "enemy", 0.5, 1)
	var chosen = _add_unit(state, "enemy", "e_chosen", Vector2i(6, 6), 40, 2, 1)
	var ally = _add_unit(state, "player", "p_ally", Vector2i(2, 7), 40, 5, 1,
		["counterattack"], {})
	var enemy_other = _add_unit(state, "enemy", "e_other", Vector2i(5, 5), 40, 2, 1)
	var clone = _add_unit(state, "enemy", "e_clone", Vector2i(1, 6), 40, 2, 1, [], {},
		["basic_attack"], 1, "monkey_king_clone")
	clone.copyable = false
	clone.shenwai_caster_id = "e_monkey"
	var pool: Array = TargetConfusionRulesScript._candidates(state, hero, "ability", "e_chosen")
	var ids: Array = []
	for u in pool:
		ids.append(str(u.battle_unit_id))
	assert_true(ids.has("p_ally"), "ability pool includes ally non-hero")
	assert_true(ids.has("e_other"), "ability pool includes enemy non-hero")
	assert_false(ids.has("enemy_hero"), "ability pool excludes heroes")
	assert_false(ids.has("player_hero"), "ability pool excludes actor hero")
	assert_false(ids.has("e_clone"), "ability pool excludes non-copyable clone")
	assert_false(ids.has("e_chosen"), "ability pool excludes chosen")
	# 未触发：打原目标。
	var miss_seed := _find_redirect_seed(state, hero, "ability", "e_chosen", 0.5, "", false)
	state.shop_pool_seed = miss_seed
	MisTargetRulesScript.reset_rng(state)
	var miss_res: Dictionary = AbilityRulesScript.apply_ability(state, hero_id, "e_chosen", ink)
	assert_true(bool(miss_res.get("ok", false)), "skill ok")
	assert_eq(chosen.hp, 20, "chosen took ceil(40*0.5)=20")
	assert_eq(state.confusion_events.size(), 0, "no redirect event on fail")
	# 触发 → 己方普通棋子（友伤，不反击）。
	var state2 = _state()
	var hero2 = state2.get_hero("player")
	_attach_confusion(state2, "player", "enemy", 0.5, 1)
	var chosen2 = _add_unit(state2, "enemy", "e_chosen", Vector2i(6, 6), 40, 2, 1)
	var ally2 = _add_unit(state2, "player", "p_ally", Vector2i(2, 7), 40, 5, 1,
		["counterattack"], {})
	var other2 = _add_unit(state2, "enemy", "e_other", Vector2i(5, 5), 40, 2, 1)
	_stress_seed(state2, hero2, "ability", "e_chosen", 0.5, "p_ally")
	var res2: Dictionary = AbilityRulesScript.apply_ability(
		state2, str(hero2.battle_unit_id), "e_chosen", ink
	)
	assert_true(bool(res2.get("ok", false)), "redirected skill ok")
	assert_eq(str(res2.get("target_id", "")), "p_ally", "result target ally")
	assert_eq(result_target_cell(res2), Vector2i(2, 7), "result target cell ally pos")
	assert_eq(ally2.hp, 20, "ally took 50% max hp = 20")
	assert_eq(chosen2.hp, 40, "chosen untouched")
	assert_eq(state2.get_player("player").gold, 98, "gold spent 2")
	assert_true(hero2.has_acted_this_turn, "action consumed")
	assert_eq(state2.counterattack_events.size(), 0, "same side no counterattack")
	assert_eq(state2.ability_events.size(), 1, "ability event recorded")
	var ab_event: Dictionary = state2.ability_events[0]
	assert_eq(str(ab_event.get("target_id", "")), "p_ally", "ability event target actual")
	assert_eq(ab_event.get("target_cell"), Vector2i(2, 7), "ability event cell actual")
	assert_eq(state2.confusion_events.size(), 1, "one redirect event")
	var ev: Dictionary = state2.confusion_events[0]
	assert_eq(str(ev.get("action", "")), "ability", "action ability")
	assert_eq(str(ev.get("ability_id", "")), "hero_ink_general_skill", "ability id hero skill")
	assert_eq(str(ev.get("chosen_target_id", "")), "e_chosen", "chosen")
	assert_eq(str(ev.get("actual_target_id", "")), "p_ally", "actual")
	assert_eq(ev.get("chosen_cell"), Vector2i(6, 6), "chosen cell")
	assert_eq(ev.get("actual_cell"), Vector2i(2, 7), "actual cell")
	# 触发 → 敌方其他非英雄。
	hero2.begin_turn()
	_stress_seed(state2, hero2, "ability", "e_chosen", 0.5, "e_other")
	var res3: Dictionary = AbilityRulesScript.apply_ability(
		state2, str(hero2.battle_unit_id), "e_chosen", ink
	)
	assert_true(bool(res3.get("ok", false)), "redirect enemy ok")
	assert_eq(str(res3.get("target_id", "")), "e_other", "hits enemy other")
	assert_eq(other2.hp, 20, "enemy other took 20")
	assert_eq(state2.counterattack_events.size(), 0, "no counterattack keyword")


func result_target_cell(res: Dictionary) -> Vector2i:
	return res.get("target_cell", Vector2i(-1, -1))


func _monkey_with(state, cell: Vector2i, enh_ids: Array):
	var monkey = _add_unit(state, "player", "p_monkey", cell, 20, 4, 1, [], {},
		["basic_attack"], 1, "monkey_king")
	for enh in enh_ids:
		monkey.add_enhancement(enh)
	return monkey


func test_redirect_enhancements_and_original_validation_precedence() -> void:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	var huoyan: Dictionary = db.get_ability(HUOYAN_ID)
	var dingshen: Dictionary = db.get_ability(DINGSHEN_ID)
	var huadi: Dictionary = db.get_ability(HUADI_ID)
	var qishier: Dictionary = db.get_ability(QISHIER_ID)
	# 火眼金睛：原目标合法（敌方普通）→ 改指己方普通并用其破隐。
	var s1 = _state()
	_attach_confusion(s1, "player", "enemy", 0.5, 1)
	var monkey1 = _monkey_with(s1, Vector2i(3, 4), [HUOYAN_ID])
	var chosen1 = _add_unit(s1, "enemy", "e_chosen", Vector2i(4, 3), 40, 2, 1)
	var ally1 = _add_unit(s1, "player", "p_ally", Vector2i(0, 6), 40, 5, 1)
	ally1.begin_stealth(2)
	_add_unit(s1, "enemy", "e_other", Vector2i(0, 3), 40, 2, 1)
	_stress_seed(s1, monkey1, "enhancement", "e_chosen", 0.5, "p_ally")
	var r1: Dictionary = HuoyanRulesScript.apply(s1, "p_monkey", "e_chosen", huoyan)
	assert_true(bool(r1.get("ok", false)), "huoyan redirect ok")
	assert_eq(str(r1.get("target_id", "")), "p_ally", "huoyan redirected to ally")
	assert_eq(monkey1.mark_target_id(), "p_ally", "ally marked")
	assert_false(ally1.is_stealthed(), "ally stealth revealed")
	assert_eq(chosen1.hp, 40, "chosen unaffected")
	assert_eq(int(s1.get_player("player").gold), 99, "huoyan 1 gold spent")
	assert_true(monkey1.huoyan_used_this_turn, "huoyan used this turn")
	assert_eq(str(s1.confusion_events[0].get("action", "")), "enhancement", "action enhancement")
	assert_eq(str(s1.confusion_events[0].get("ability_id", "")), HUOYAN_ID, "huoyan ability id")
	# 火眼原目标非法（己方）→ 校验先失败、不掷骰不产事件。
	var s1b = _state()
	_attach_confusion(s1b, "player", "enemy", 0.5, 1)
	var monkey1b = _monkey_with(s1b, Vector2i(3, 4), [HUOYAN_ID])
	_add_unit(s1b, "player", "p_ally", Vector2i(0, 6), 40, 5, 1)
	var bad1: Dictionary = HuoyanRulesScript.apply(s1b, "p_monkey", "p_ally", huoyan)
	assert_false(bool(bad1.get("ok", true)), "huoyan on ally rejected before redirect")
	assert_eq(int(s1b.confusion_events.size()), 0, "no redirect event on invalid original target")
	assert_eq(int(s1b.get_player("player").gold), 100, "no gold spent")
	# 定身术：原目标敌方合法 → 改指己方普通（同为定身效果，owner=caster side）。
	var s2 = _state()
	_attach_confusion(s2, "player", "enemy", 0.5, 1)
	var monkey2 = _monkey_with(s2, Vector2i(3, 4), [DINGSHEN_ID])
	var chosen2 = _add_unit(s2, "enemy", "e_chosen", Vector2i(4, 3), 40, 2, 1)
	var ally2 = _add_unit(s2, "player", "p_ally", Vector2i(0, 6), 40, 5, 1)
	_add_unit(s2, "enemy", "e_other", Vector2i(0, 3), 40, 2, 1)
	_stress_seed(s2, monkey2, "enhancement", "e_chosen", 0.5, "p_ally")
	var r2: Dictionary = ImmobilizeRulesScript.apply(s2, "p_monkey", "e_chosen", dingshen)
	assert_true(bool(r2.get("ok", false)), "dingshen redirect ok")
	assert_eq(str(r2.get("target_id", "")), "p_ally", "dingshen redirected to ally")
	assert_true(ally2.has_timed_effect("immobilize"), "ally immobilized")
	var eff2: Dictionary = ally2.get_timed_effect("immobilize")
	assert_eq(str(eff2.get("owner_side", "")), "player", "immobilize owner is caster side")
	assert_false(chosen2.has_timed_effect("immobilize"), "chosen not immobilized")
	assert_eq(s2.get_player("player").last_immobilized_unit_id, "p_ally", "consecutive record uses actual")
	assert_eq(int(s2.get_player("player").gold), 97, "dingshen 3 gold spent")
	assert_true(monkey2.has_acted_this_turn, "action consumed")
	# 定身原目标非法（己方）→ 拒绝、无事件。
	var s2b = _state()
	_attach_confusion(s2b, "player", "enemy", 0.5, 1)
	_monkey_with(s2b, Vector2i(3, 4), [DINGSHEN_ID])
	_add_unit(s2b, "player", "p_ally", Vector2i(0, 6), 40, 5, 1)
	var bad2: Dictionary = ImmobilizeRulesScript.apply(s2b, "p_monkey", "p_ally", dingshen)
	assert_false(bool(bad2.get("ok", true)), "dingshen on ally rejected")
	assert_eq(s2b.confusion_events.size(), 0, "no event")
	# 画地为牢：原目标己方合法 → 改指敌方普通（护罩 owner=施法方，对任意阵营生效）。
	var s3 = _state()
	_attach_confusion(s3, "player", "enemy", 0.5, 1)
	var monkey3 = _monkey_with(s3, Vector2i(3, 4), [HUADI_ID])
	var chosen3 = _add_unit(s3, "player", "p_ally", Vector2i(4, 5), 40, 5, 1)
	var enemy3 = _add_unit(s3, "enemy", "e_other", Vector2i(4, 3), 40, 2, 1)
	_stress_seed(s3, monkey3, "enhancement", "p_ally", 0.5, "e_other")
	var r3: Dictionary = ProtectionShieldRulesScript.apply(s3, "p_monkey", "p_ally", huadi)
	assert_true(bool(r3.get("ok", false)), "huadi redirect ok")
	assert_eq(str(r3.get("target_id", "")), "e_other", "huadi redirected to enemy")
	assert_true(ProtectionShieldRulesScript.is_shielded(enemy3), "enemy got shield")
	assert_false(ProtectionShieldRulesScript.is_shielded(chosen3), "chosen ally not shielded")
	var info: Dictionary = ProtectionShieldRulesScript.active_shield_on(s3, enemy3)
	assert_eq(str(info.get("owner_side", "")), "player", "shield owner is caster side")
	assert_eq(str(info.get("target_side", "")), "enemy", "shield target side enemy")
	assert_eq(int(s3.get_player("player").gold), 95, "huadi 5 gold spent")
	assert_true(monkey3.has_acted_this_turn, "action consumed")
	assert_eq(str(s3.shield_events[0].get("target_id", "")), "e_other", "shield event target actual")
	# 画地原目标非法（敌方不被 friendly_board_any 接受）→ 拒绝无事件。
	var s3b = _state()
	_attach_confusion(s3b, "player", "enemy", 0.5, 1)
	_monkey_with(s3b, Vector2i(3, 4), [HUADI_ID])
	_add_unit(s3b, "enemy", "e_enemy", Vector2i(4, 3), 40, 2, 1)
	var bad3: Dictionary = ProtectionShieldRulesScript.apply(s3b, "p_monkey", "e_enemy", huadi)
	assert_false(bool(bad3.get("ok", true)), "huadi on enemy rejected before redirect")
	assert_eq(s3b.confusion_events.size(), 0, "no event")
	# 七十二变：原目标敌方普通合法 → 改指己方普通（可复制己方合资格非英雄）。
	var s4 = _state()
	_attach_confusion(s4, "player", "enemy", 0.5, 1)
	var monkey4 = _monkey_with(s4, Vector2i(3, 4), [QISHIER_ID])
	var chosen4 = _add_unit(s4, "enemy", "e_chosen", Vector2i(4, 3), 40, 2, 1, [], {},
		["basic_attack"], 1, "ink_blade")
	var ally_target = _add_unit(s4, "player", "p_ally", Vector2i(0, 6), 33, 7, 2, [], {},
		["basic_attack"], 1, "ink_blade", 2)
	var clone4 = _add_unit(s4, "enemy", "e_clone", Vector2i(1, 6), 5, 2, 1, [], {},
		["basic_attack"], 1, "monkey_king_clone")
	clone4.copyable = false
	clone4.shenwai_caster_id = "e_monkey"
	var pool4: Array = TargetConfusionRulesScript._candidates(s4, monkey4, "enhancement", "e_chosen")
	var ids4: Array = []
	for u in pool4:
		ids4.append(str(u.battle_unit_id))
	assert_true(ids4.has("p_ally"), "qishier pool includes ally")
	assert_false(ids4.has("e_clone"), "qishier pool excludes clone")
	assert_false(ids4.has("enemy_hero"), "qishier pool excludes hero")
	_stress_seed(s4, monkey4, "enhancement", "e_chosen", 0.5, "p_ally")
	var r4: Dictionary = QishierRulesScript.apply(s4, "p_monkey", "e_chosen", qishier)
	assert_true(bool(r4.get("ok", false)), "qishier redirect ok")
	assert_eq(str(r4.get("target_id", "")), "p_ally", "qishier redirected to ally")
	assert_eq(monkey4.def_id, "ink_blade", "monkey copied ally def")
	assert_eq(monkey4.max_hp, 33, "monkey copied ally max hp")
	assert_eq(monkey4.star, 2, "monkey copied ally star")
	assert_eq(chosen4.hp, 40, "chosen untouched")
	assert_eq(str(s4.transform_events[0].get("target_id", "")), "p_ally", "transform event actual")
	assert_eq(int(s4.get_player("player").gold), 97, "qishier 3 gold spent")
	# 72原本目标非法（英雄）→ 拒绝无事件。
	var s4b = _state()
	_attach_confusion(s4b, "player", "enemy", 0.5, 1)
	_monkey_with(s4b, Vector2i(3, 4), [QISHIER_ID])
	var bad4: Dictionary = QishierRulesScript.apply(s4b, "p_monkey", "enemy_hero", qishier)
	assert_false(bool(bad4.get("ok", true)), "qishier on hero rejected")
	assert_eq(s4b.confusion_events.size(), 0, "no event")
	db.free()


func test_limited_used_persists_through_bench_pending_transform_haomao() -> void:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	var ability: Dictionary = db.get_ability(SKILL_ID)
	var state = _state()
	var caster = _xiaoxue_db(state, "player", "p_x", Vector2i(3, 4), 3, db)
	assert_true(TargetConfusionRulesScript.apply(state, "p_x", ability).get("ok", false), "cast ok")
	assert_true(LimitedSkillRulesScript.is_used(caster, SKILL_ID), "limited_used marked")
	# 七十二变形态快照携带 limited_used；变回恢复原身列表。
	var snap: Dictionary = caster.snapshot_form()
	assert_eq(snap.get("limited_used", []), [SKILL_ID], "snapshot_form carries limited_used")
	var monkey = _add_unit(state, "player", "p_monkey", Vector2i(5, 4), 20, 4, 1, [], {},
		["basic_attack"], 1, "monkey_king")
	monkey.set_enhancements([QISHIER_ID])
	var qishier: Dictionary = db.get_ability(QISHIER_ID)
	state.get_player("player").gold = 100
	monkey.begin_turn()
	var qres: Dictionary = QishierRulesScript.apply(state, "p_monkey", "p_x", qishier)
	assert_true(bool(qres.get("ok", false)), "transform onto caster ok")
	assert_true(LimitedSkillRulesScript.is_used(monkey, SKILL_ID), "copied limited_used")
	for i in 3:
		DurationRulesScript.tick_turn_end(state, "enemy")
	assert_false(LimitedSkillRulesScript.is_used(monkey, SKILL_ID), "restored monkey has own empty list")
	# 三合（bench 分支）保留 limited_used 并集；部署后仍拦截施放。
	var s2 = _state()
	var p2 = s2.get_player("player")
	p2.ensure_bench()
	for i in 3:
		var lim: Array = [SKILL_ID] if i == 0 else []
		p2.set_bench_piece(i, "xiaoxue", 1, {}, [], 0, {}, "", "", 0, {}, false, lim)
	var merged: Dictionary = MergeRulesScript.try_merge(s2, "player", "xiaoxue", 1, db.pieces)
	var idx := int(((merged.get("merges", []) as Array)[0] as Dictionary).get("index", -1))
	assert_eq(p2.bench_limited_used(idx), [SKILL_ID], "bench merge keeps limited_used union")
	assert_eq(
		(((merged.get("merges", []) as Array)[0] as Dictionary).get("limited_used", []) as Array),
		[SKILL_ID], "merge result carries limited_used"
	)
	p2.gold = 100
	var deployed: Dictionary = DeploymentRulesScript.deploy_from_bench(
		s2, "player", idx, Vector2i(2, 6), db.pieces
	)
	var unit2 = s2.find_unit(str(deployed.get("unit_id", "")))
	assert_true(unit2 != null, "merged unit deployed")
	if unit2 != null:
		assert_true(LimitedSkillRulesScript.is_used(unit2, SKILL_ID), "deployed unit keeps limited_used")
	# 3★ 兵临城下？直接用 2★ 单位检查也会 ERR_LIMITED_USED（是否解锁技能先于 limited？顺序为 abilities 检查）
	# 为此用 3★ 三合（2★×3 -> 3★）验证：直接构造 3 个 2★ 合 3★。
	var s3 = _state()
	var p3 = s3.get_player("player")
	p3.ensure_bench()
	for i in 3:
		var lim3: Array = [SKILL_ID] if i == 2 else []
		p3.set_bench_piece(i, "xiaoxue", 2, {}, [], 0, {"dodge": 30}, "", "", 0, {}, false, lim3)
	var merged3: Dictionary = MergeRulesScript.try_merge(s3, "player", "xiaoxue", 2, db.pieces)
	var idx3 := int(((merged3.get("merges", []) as Array)[0] as Dictionary).get("index", -1))
	p3.gold = 100
	var deployed3: Dictionary = DeploymentRulesScript.deploy_from_bench(
		s3, "player", idx3, Vector2i(2, 6), db.pieces
	)
	var unit3 = s3.find_unit(str(deployed3.get("unit_id", "")))
	assert_true(unit3 != null, "3★ merged unit deployed")
	if unit3 != null:
		assert_true(unit3.abilities.has(SKILL_ID), "3★ has skill")
		assert_true(LimitedSkillRulesScript.is_used(unit3, SKILL_ID), "3★ keeps limited_used")
		unit3.begin_turn()
		assert_eq(TargetConfusionRulesScript.check(s3, unit3, ability),
			TargetConfusionRulesDataScript.ERR_LIMITED_USED, "used limit blocks cast after redeploy")
	# pending_merge 分支：棋盘 3 个 2★ 小雪 + 备战席满（宝箱占位）→ pending 带 limited_used → 落点后保留。
	var s4 = _state()
	var p4 = s4.get_player("player")
	p4.ensure_bench()
	for i in 8:
		p4.set_bench_chest(i, 2)
	for i in 3:
		var u = _xiaoxue_db(s4, "player", "b_x%d" % i, Vector2i(i + 1, 6), 2, db)
		if i == 1:
			LimitedSkillRulesScript.mark_used(u, SKILL_ID)
	var merged4: Dictionary = MergeRulesScript.try_merge(s4, "player", "xiaoxue", 2, db.pieces)
	var placement4: Dictionary = (merged4.get("merges", []) as Array)[0]
	assert_eq(str(placement4.get("kind", "")), "pending", "bench full -> pending merge")
	assert_eq(s4.pending_merge.get("limited_used", []), [SKILL_ID], "pending_merge carries limited_used")
	var place_res: Dictionary = MergeRulesScript.place_pending(
		s4, "player", Vector2i(5, 6), db.pieces
	)
	assert_true(bool(place_res.get("ok", false)), "place pending ok")
	var placed = s4.find_unit(str(place_res.get("unit_id", "")))
	assert_true(placed != null, "placed unit exists")
	if placed != null:
		assert_true(LimitedSkillRulesScript.is_used(placed, SKILL_ID), "placed unit keeps limited_used")
		assert_true(placed.abilities.has(SKILL_ID), "placed 3★ unlocks skill")
	# 救命毫毛救回备战席：limited_used 传入 bench 条目，再部署保留。
	var s5 = _state()
	var monkey5 = _add_unit(s5, "player", "p_monkey", Vector2i(3, 4), 5, 4, 1, [], {},
		["basic_attack"], 1, "monkey_king")
	monkey5.add_enhancement("monkey_enhance_haomao")
	monkey5.enhancement_origins["monkey_enhance_haomao"] = "p_monkey"
	LimitedSkillRulesScript.mark_used(monkey5, SKILL_ID)
	monkey5.hp = 5
	monkey5.haomao_rescue_pending = true
	monkey5.haomao_rescue_from_cell = Vector2i(3, 4)
	HaomaoRulesScript.resolve_rescues(s5)
	var p5 = s5.get_player("player")
	var rescued_idx := -1
	for i in p5.bench.size():
		if p5.bench_unit_id(i) == "p_monkey":
			rescued_idx = i
	assert_true(rescued_idx >= 0, "monkey rescued to bench")
	if rescued_idx >= 0:
		assert_eq(p5.bench_limited_used(rescued_idx), [SKILL_ID], "rescued bench keeps limited_used")
	# 新买 1★ 单位没有 limited_used；start_match 清空事件。
	var s6 = _state()
	var fresh = _xiaoxue_db(s6, "player", "p_fresh", Vector2i(1, 6), 3, db)
	assert_true(fresh.limited_used.is_empty(), "fresh unit has empty limited_used")
	TargetConfusionRulesScript.apply(s6, "p_fresh", ability)
	assert_eq(s6.confusion_events.size(), 1, "event recorded")
	MatchFlowScript.start_match(s6)
	assert_eq(s6.confusion_events.size(), 0, "start_match clears confusion_events")
	assert_eq(int(s6.confusion_seq), 0, "start_match resets confusion_seq")
	assert_eq(s6.get_meta(TargetConfusionRulesDataScript.EVENTS_META, [1]), [], "meta cleared")
	db.free()


func test_wall_move_and_auto_actions_not_redirected() -> void:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	var state = _state()
	_attach_confusion(state, "player", "enemy", 0.5, 1)
	var bao_piece: Dictionary = db.get_piece("bao_an")
	var wall_bao = BattleUnitScript.new()
	wall_bao.setup_from_data("e_bao", "bao_an", bao_piece, "enemy", Vector2i(3, 4), 2)
	StarRulesScript.apply_to_unit(wall_bao, bao_piece, STAR_SCALING)
	wall_bao.entry_seq = state.next_entry_seq()
	state.get_player("enemy").add_unit(wall_bao)
	assert_true(state.board.place("e_bao", Vector2i(3, 4)), "place enemy bao")
	state.active_side = "enemy"
	var wall_res: Dictionary = AnjianWallRulesScript.apply(
		state, "e_bao", db.get_ability("bao_an_anjian"), Vector2i(3, 2)
	)
	state.active_side = "player"
	assert_true(bool(wall_res.get("ok", false)), "enemy wall cast ok")
	var wall_id := str(wall_res.get("wall_id", wall_res.get("id", "")))
	var wall_cell = wall_res.get("cells", [Vector2i(3, 2)])[0]
	var attacker = _add_unit(state, "player", "p_atk", Vector2i(3, 1), 60, 10, 4, [], {},
		["basic_attack"], 2)
	# 选一个必然触发的种子（若 attack_wall 走重定向就会产事件）。
	var seed_value := _find_redirect_seed(state, attacker, "attack", "", 0.5, "", false)
	assert_true(seed_value != 0, "seed found")
	state.shop_pool_seed = seed_value
	MisTargetRulesScript.reset_rng(state)
	var wall_attack: Dictionary = AnjianWallRulesScript.attack_wall(
		state, "p_atk", wall_id, wall_cell, {}
	)
	assert_true(bool(wall_attack.get("ok", false)), "attack wall ok")
	assert_eq(state.confusion_events.size(), 0, "attack_wall not redirected")
	# 技能 / 白名单外动作（move）不重定向。
	assert_true(TargetConfusionRulesScript.maybe_redirect(
		state, attacker, "move", "", "enemy_hero").is_empty(), "move never redirects")
	assert_eq(state.confusion_events.size(), 0, "no event for move")
	# 分身自动攻击不重定向。
	var state2 = _state()
	_attach_confusion(state2, "player", "enemy", 0.5, 1)
	var target = _add_unit(state2, "enemy", "e_target", Vector2i(4, 4), 40, 2, 1)
	_add_unit(state2, "enemy", "e_other", Vector2i(0, 6), 40, 2, 1)
	var clone = _add_unit(state2, "player", "p_clone", Vector2i(4, 3), 5, 4, 1, [], {},
		[], 2, "monkey_king_clone")
	clone.shenwai_caster_id = "p_monkey"
	var batch: Array = []
	ShenwaiRulesScript._resolve_attack(state2, clone, target, Vector2i(4, 4), batch, {})
	assert_eq(target.hp, 36, "clone hits original target (not redirected)")
	assert_eq(state2.confusion_events.size(), 0, "shenwai auto attack not redirected")
	db.free()


func test_enhancement_candidates_exclude_transformed_and_fatian() -> void:
	var state = _state()
	_attach_confusion(state, "player", "enemy", 0.5, 1)
	var actor = _monkey_with(state, Vector2i(3, 4), [HUADI_ID])
	_add_unit(state, "enemy", "e_chosen", Vector2i(4, 3), 40, 2, 1)
	var normal = _add_unit(state, "enemy", "e_normal", Vector2i(0, 3), 40, 2, 1)
	var transformed = _add_unit(state, "enemy", "e_trans", Vector2i(0, 4), 40, 2, 1)
	transformed.add_timed_effect("transform", "enemy", 2, {})
	var fatian = _add_unit(state, "enemy", "e_fatian", Vector2i(0, 5), 40, 2, 1)
	fatian.fatian_active = true
	fatian.fatian_form = {"active": true}
	var clone = _add_unit(state, "enemy", "e_clone", Vector2i(1, 5), 40, 2, 1)
	clone.copyable = false
	clone.shenwai_caster_id = "e_monkey"
	var ally = _add_unit(state, "player", "p_ally", Vector2i(1, 6), 40, 2, 1)

	var enh_pool: Array = TargetConfusionRulesScript._candidates(
		state, actor, "enhancement", "e_chosen"
	)
	var enh_ids: Array = []
	for u in enh_pool:
		enh_ids.append(str(u.battle_unit_id))
	assert_true(enh_ids.has("e_normal"), "enhancement pool includes normal enemy")
	assert_true(enh_ids.has("p_ally"), "enhancement pool includes normal ally")
	assert_false(enh_ids.has("e_trans"), "enhancement pool excludes transformed unit")
	assert_false(enh_ids.has("e_fatian"), "enhancement pool excludes fatian unit")
	assert_false(enh_ids.has("e_clone"), "enhancement pool excludes non-copyable clone")
	assert_false(enh_ids.has("enemy_hero"), "enhancement pool excludes enemy hero")
	assert_false(enh_ids.has("player_hero"), "enhancement pool excludes player hero")
	assert_false(enh_ids.has("e_chosen"), "enhancement pool excludes chosen target")
	assert_false(enh_ids.has("p_monkey"), "enhancement pool excludes actor")
	assert_eq(enh_pool.size(), 2, "only e_normal + p_ally eligible for enhancement")

	var ability_pool: Array = TargetConfusionRulesScript._candidates(
		state, actor, "ability", "e_chosen"
	)
	var ability_ids: Array = []
	for u in ability_pool:
		ability_ids.append(str(u.battle_unit_id))
	assert_true(ability_ids.has("e_trans"), "ability pool still includes transformed non-hero")
	assert_true(ability_ids.has("e_fatian"), "ability pool still includes fatian non-hero")
	assert_true(ability_ids.has("e_normal"), "ability pool includes normal enemy")
	assert_false(ability_ids.has("e_clone"), "ability pool excludes non-copyable clone")
	assert_false(ability_ids.has("enemy_hero"), "ability pool excludes heroes")

	var attack_pool: Array = TargetConfusionRulesScript._candidates(
		state, actor, "attack", "e_chosen"
	)
	var attack_ids: Array = []
	for u in attack_pool:
		attack_ids.append(str(u.battle_unit_id))
	assert_true(attack_ids.has("e_trans"), "attack pool includes transformed unit")
	assert_true(attack_ids.has("e_fatian"), "attack pool includes fatian unit")
	assert_true(attack_ids.has("e_clone"), "attack pool includes clone")
	assert_true(attack_ids.has("enemy_hero"), "attack pool includes enemy hero")
	assert_true(attack_ids.has("player_hero"), "attack pool includes player hero")
	assert_false(attack_ids.has("e_chosen"), "attack pool excludes chosen")
	assert_false(attack_ids.has("p_monkey"), "attack pool excludes actor")

	# 固定种子构造验证：同一随机流下，enhancement 池只含 2 个合格项（老池 4 项会取到变身/法天象地）。
	var chosen_seed := 0
	for seed_try in range(1, 4000):
		var probe_pair := BattleRNGScript.new(seed_try ^ MisTargetRulesDataScript.SEED_SALT)
		if probe_pair.randf() >= 0.5:
			continue
		if int(probe_pair.randi_range(0, 1)) != 1:
			continue
		var probe_old := BattleRNGScript.new(seed_try ^ MisTargetRulesDataScript.SEED_SALT)
		probe_old.randf()
		if int(probe_old.randi_range(0, 3)) not in [1, 2]:
			continue
		chosen_seed = seed_try
		break
	assert_true(chosen_seed != 0, "found seed distinguishing tightened pool")
	state.shop_pool_seed = chosen_seed
	MisTargetRulesScript.reset_rng(state)
	var redir_enh: Dictionary = TargetConfusionRulesScript.maybe_redirect(
		state, actor, "enhancement", HUADI_ID, "e_chosen", Vector2i(4, 3), false
	)
	assert_true(bool(redir_enh.get("redirected", false)), "enhancement redirect triggers")
	assert_eq(str(redir_enh.get("actual_target_id", "")), "p_ally",
		"tightened pool selects p_ally, not transformed/fatian")
	# 同一套单位在 attack 池里可用固定种子选到变身中单位。
	var atk_seed := _find_redirect_seed(state, actor, "attack", "e_chosen", 0.5, "e_trans")
	assert_true(atk_seed != 0, "found seed for attack->transformed")
	state.shop_pool_seed = atk_seed
	MisTargetRulesScript.reset_rng(state)
	var redir_atk: Dictionary = TargetConfusionRulesScript.maybe_redirect(
		state, actor, "attack", "", "e_chosen", Vector2i(4, 3), false
	)
	assert_true(bool(redir_atk.get("redirected", false)), "attack redirect triggers")
	assert_eq(str(redir_atk.get("actual_target_id", "")), "e_trans",
		"attack pool can redirect to transformed unit")
	# ability 池同样可选到法天象地单位。
	var ab_seed := _find_redirect_seed(state, actor, "ability", "e_chosen", 0.5, "e_fatian")
	assert_true(ab_seed != 0, "found seed for ability->fatian")
	state.shop_pool_seed = ab_seed
	MisTargetRulesScript.reset_rng(state)
	var redir_ab: Dictionary = TargetConfusionRulesScript.maybe_redirect(
		state, actor, "ability", "hero_ink_general_skill", "e_chosen", Vector2i(4, 3), false
	)
	assert_true(bool(redir_ab.get("redirected", false)), "ability redirect triggers")
	assert_eq(str(redir_ab.get("actual_target_id", "")), "e_fatian",
		"ability pool can redirect to fatian non-hero")
	assert_eq(state.confusion_events.size(), 0, "commit=false records no events")
	assert_true(normal != null and ally != null, "units referenced")


func test_huadi_redirect_replaces_existing_shield_on_target() -> void:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	var huadi: Dictionary = db.get_ability(HUADI_ID)
	var state = _state()
	_attach_confusion(state, "player", "enemy", 0.5, 1)
	var monkey = _monkey_with(state, Vector2i(3, 4), [HUADI_ID])
	var chosen_ally = _add_unit(state, "player", "p_ally", Vector2i(4, 5), 40, 5, 1)
	var shielded_enemy = _add_unit(state, "enemy", "e_shielded", Vector2i(4, 3), 40, 2, 1)
	# 旧护罩：敌对 owner（enemy）挂在敌方普通棋子身上。
	shielded_enemy.add_timed_effect("protection_shield", "enemy", 4, {
		"caster_id": "enemy_hero", "caster_side": "enemy",
		"target_id": "e_shielded", "cell": Vector2i(4, 3), "max_turns": 4,
		"is_hero_shield": false, "enhancement_id": HUADI_ID,
	})
	assert_true(ProtectionShieldRulesScript.is_shielded(shielded_enemy), "old shield present")
	var old_owner := str(ProtectionShieldRulesScript.active_shield_on(
		state, shielded_enemy).get("owner_side", ""))
	assert_eq(old_owner, "enemy", "old shield owned by enemy")
	# 候选 = [e_shielded]（chosen ally 排除、heroes/clone/trans/fatian 排除）→ 固定种子触发重定向。
	_stress_seed(state, monkey, "enhancement", "p_ally", 0.5, "e_shielded")
	var res: Dictionary = ProtectionShieldRulesScript.apply(state, "p_monkey", "p_ally", huadi)
	assert_true(bool(res.get("ok", false)), "huadi redirect over existing shield ok")
	assert_eq(str(res.get("target_id", "")), "e_shielded", "redirected to shielded enemy")
	assert_eq(str(res.get("owner_side", res.get("side", ""))), "player", "result owner is caster side")
	assert_false(ProtectionShieldRulesScript.is_shielded(chosen_ally), "chosen ally not shielded")
	# 旧罩被移除 / 替换：只剩 1 个护罩 timed_effect，owner = 施法方（player）。
	var shield_count := 0
	for eff in shielded_enemy.timed_effects:
		if str(eff.get("kind", "")) == "protection_shield":
			shield_count += 1
	assert_eq(shield_count, 1, "no double shield on redirected target")
	var info: Dictionary = ProtectionShieldRulesScript.active_shield_on(state, shielded_enemy)
	assert_eq(str(info.get("owner_side", "")), "player", "new shield owned by player")
	assert_eq(str(info.get("caster_id", "")), "p_monkey", "new shield caster is monkey")
	assert_eq(str(info.get("target_side", "")), "enemy", "shield target still enemy")
	assert_eq(int(info.get("remaining_turns", 0)), 5, "normal piece shield 5 turns")
	assert_eq(str(ProtectionShieldRulesScript.active_shield(state, "enemy").get("owner_side", "")),
		"", "old enemy shield removed")
	assert_eq(
		ProtectionShieldRulesScript.active_shields_of_side(state, "player").size(), 1,
		"player active shield is the redirected one"
	)
	assert_eq(int(ProtectionShieldRulesScript.side_casts_this_turn(state, "player")), 1,
		"cast count increments for caster side")
	assert_eq(int(state.shield_seq), 1, "one shield batch recorded")
	var ev: Dictionary = state.shield_events[0]
	assert_eq(str(ev.get("type", "")), "shield_cast", "shield cast event")
	assert_eq(str(ev.get("target_id", "")), "e_shielded", "shield event target actual")
	assert_eq(str(ev.get("owner_side", "")), "player", "shield event owner caster side")
	assert_eq(state.confusion_events.size(), 1, "one redirect event")
	assert_eq(str(state.confusion_events[0].get("actual_target_id", "")), "e_shielded", "redirect actual")
	assert_eq(int(state.get_player("player").gold), 95, "5 gold spent")
	assert_true(monkey.has_acted_this_turn, "action consumed")


func test_ability_zero_damage_does_not_leave_orphan_redirect() -> void:
	var state = _state()
	var hero = state.get_hero("player")
	var hero_id := str(hero.battle_unit_id)
	_attach_confusion(state, "player", "enemy", 0.5, 1)
	_add_unit(state, "enemy", "e_chosen", Vector2i(6, 6), 40, 2, 1)
	_add_unit(state, "enemy", "e_other", Vector2i(5, 5), 40, 2, 1)
	# 效果数值为 0（damage_max_hp_percent 0% 不计伤害 → effect_damage == 0）。
	var zero_ability := {
		"id": "test_zero_skill", "type": "active", "gold_cost": 2,
		"target": {"selector": "enemy_non_hero", "pattern": "chebyshev", "range": 1},
		"effects": [{"type": "damage_max_hp_percent", "percent": 0.0, "rounding": "ceil"}],
	}
	# 选一个必然触发重定向的种子（若先掷骰就会记录事件，旧实现会留孤儿）。
	var trigger_seed := 0
	for seed_try in range(1, 500):
		if BattleRNGScript.new(seed_try ^ MisTargetRulesDataScript.SEED_SALT).randf() < 0.5:
			trigger_seed = seed_try
			break
	assert_true(trigger_seed != 0, "found trigger seed")
	state.shop_pool_seed = trigger_seed
	MisTargetRulesScript.reset_rng(state)
	var res: Dictionary = AbilityRulesScript.apply_ability(
		state, hero_id, "e_chosen", zero_ability
	)
	assert_false(bool(res.get("ok", true)), "zero damage skill fails")
	assert_eq(str(res.get("error_code", "")), AbilityRulesScript.ERR_NO_EFFECT, "ERR_NO_EFFECT")
	assert_eq(state.confusion_events.size(), 0, "no orphan confusion_redirect event")
	assert_eq(int(state.confusion_seq), 0, "confusion_seq unchanged")
	assert_eq(int(state.get_player("player").gold), 100, "no gold spent")
	assert_false(hero.has_acted_this_turn, "no action consumed")
	assert_eq(state.ability_events.size(), 0, "no ability event")
	assert_eq(int(state.ability_seq), 0, "ability_seq unchanged")
	assert_false(hero.action_skill_used_this_turn, "action_skill_used flag unchanged")
	# 直接验证 maybe_redirect(commit=false) 不写事件、手动 commit 后才写。
	state.shop_pool_seed = trigger_seed
	MisTargetRulesScript.reset_rng(state)
	var pending: Dictionary = TargetConfusionRulesScript.maybe_redirect(
		state, hero, "ability", "test_zero_skill", "e_chosen", Vector2i(6, 6), false
	)
	assert_true(bool(pending.get("redirected", false)), "deferred redirect triggered")
	assert_eq(state.confusion_events.size(), 0, "deferred redirect not recorded yet")
	TargetConfusionRulesScript.record_events(state, [pending.get("event", {})])
	assert_eq(state.confusion_events.size(), 1, "manual commit records event once")
	assert_eq(int(state.confusion_seq), 1, "seq synced on commit")


func test_redirect_to_same_side_luan_shen_does_not_roll_coin_flip() -> void:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	var state = _state()
	_attach_confusion(state, "player", "enemy", 0.5, 1)
	var attacker = _add_unit(state, "player", "p_atk", Vector2i(4, 4), 60, 10, 4, [], {},
		["basic_attack"], 2)
	var chosen = _add_unit(state, "enemy", "e_chosen", Vector2i(4, 3), 40, 2, 1)
	var luan = _add_unit(state, "player", "p_luan", Vector2i(0, 6), 40, 6, 3, [], {},
		["basic_attack", "luan_shen_yishi_jiluan", "luan_shen_yiluan_jishi"], 1, "luan_shen")
	_add_unit(state, "enemy", "e_other", Vector2i(0, 3), 40, 2, 1)
	_stress_seed(state, attacker, "attack", "e_chosen", 0.5, "p_luan")
	var res: Dictionary = AttackRulesScript.apply_attack(
		state, "p_atk", "e_chosen", {}, db.abilities
	)
	assert_true(bool(res.get("ok", false)), "redirected attack ok")
	assert_eq(str(res.get("target_id", "")), "p_luan", "redirected to same-side luan shen")
	assert_eq(luan.hp, 30, "luan took ATK 10")
	assert_eq(chosen.hp, 40, "chosen enemy untouched")
	assert_eq(state.coinflip_events.size(), 0, "same-side target does not roll coin flip")
	assert_eq(int(state.coinflip_seq), 0, "coin flip seq unchanged")
	for ev in res.get("events", []):
		if typeof(ev) == TYPE_DICTIONARY:
			assert_false(str((ev as Dictionary).get("type", "")).begins_with("coin_flip"),
				"no coin flip event in resolution")
	assert_eq(state.confusion_events.size(), 1, "one redirect event")
	assert_eq(str(state.confusion_events[0].get("actual_target_id", "")), "p_luan", "redirect actual")
	db.free()
