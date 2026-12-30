extends "res://tests/test_case.gd"

## 胖子「减肥」回合开始被动 self_damage_temp_gold 核心规则（推荐默认，待用户拍板）：
## - 1★ 扣 3 给 1 / 2★ 扣 4 给 2 / 3★ 扣 5 给 3；按当前星级与当前 max_hp（三合后）。
## - 直接扣血（不是伤害）：护罩 / 圣盾 / 减伤 / 金刚 / 毫毛 / 荆棘 / 反击 / 受击管线都不参与。
## - 扣血致死仍照常给金币（pending_death + resolve_deaths 移除单位，金币保留、不打断其它单位）。
## - 临时金币仅本回合可用：回合结束清掉（clear_temp_gold）；不参与上限、不封顶 999。
## - 仅棋盘存活单位（备战席不触发）；多只各自独立叠加；七十二变复制体按当前形态触发。
## - 事件 self_damage_gold 恰好 13 字段、全量累积 seq == size；start_match 清空。
## - MatchFlow.begin_turn：金币重置之后结算；MatchFlow.end_turn：先清结束方临时金币再继续。

const MatchStateScript = preload("res://core/model/match_state.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const StarRulesScript = preload("res://core/rules/star_rules.gd")
const TurnStartRulesScript = preload("res://core/rules/turn_start_rules.gd")
const ProtectionShieldRulesScript = preload("res://core/rules/protection_shield_rules.gd")
const ConfigScript := preload("res://autoload/config_db.gd")

const STAR_SCALING := {"hp": [1.0, 2.0, 4.0], "atk": [1.0, 2.0, 4.0]}
const ABILITY_ID := "pang_zi_jianfei"


func _hero_def() -> Dictionary:
	return {
		"is_hero": true, "rarity": 0,
		"attack_pattern": "any", "move_pattern": "any",
		"stats": {"hp": 30, "atk": 10, "mov": 1, "rng": 1},
	}


func _load_db():
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	return db


func _state(first_side := "player"):
	var state = MatchStateScript.new()
	var ok: bool = state.setup(
		{
			"first_side": first_side, "max_rounds": 30,
			"heroes": {"player": "h_p", "enemy": "h_e"},
			"star_scaling": STAR_SCALING,
		},
		{"h_p": _hero_def(), "h_e": _hero_def()},
		{
			"cols": 8, "rows": 8,
			"deployment": {"player": {"rows": [6, 7]}, "enemy": {"rows": [0, 1]}},
			"hero_start": {"player": {"col": 0, "row": 7}, "enemy": {"col": 7, "row": 0}},
		}
	)
	assert_true(ok, "state setup")
	MatchFlowScript.start_match(state)
	return state


func _add_unit(state, db, unit_id: String, piece_id: String, side: String,
		pos: Vector2i, star := 1, def_override: Dictionary = {}):
	var piece: Dictionary = def_override if not def_override.is_empty() else db.get_piece(piece_id)
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, piece_id, piece, side, pos, star)
	if def_override.is_empty():
		StarRulesScript.apply_to_unit(unit, piece, state.star_scaling)
	assert_true(state.board.place(unit_id, pos), "place %s at %s" % [unit_id, str(pos)])
	state.get_player(side).add_unit(unit)
	unit.entry_seq = state.next_entry_seq()
	return unit


func _assert_event(event: Dictionary) -> void:
	assert_eq(event.size(), 13, "self_damage_gold exactly 13 fields")
	for field in TurnStartRulesScript.EVENT_FIELDS:
		assert_true(event.has(field), "event has field %s" % field)
	assert_eq(str(event.get("type", "")), "self_damage_gold", "event type")


func _fixed_economy() -> Dictionary:
	return {
		"mode": "fixed_reset", "grant_per_turn": 100,
		"reset_on_turn_start": true, "max_turns_per_side": 30,
		"timeout_result": "draw",
	}


func test_pang_zi_turn_start_tiers_and_event_fields() -> void:
	var db = _load_db()
	var state = _state()
	var player = state.get_player("player")
	player.gold = 100
	var u1 = _add_unit(state, db, "p_pz1", "pang_zi", "player", Vector2i(1, 6), 1)
	var u2 = _add_unit(state, db, "p_pz2", "pang_zi", "player", Vector2i(3, 6), 2)
	var u3 = _add_unit(state, db, "p_pz3", "pang_zi", "player", Vector2i(5, 6), 3)
	var events: Array = TurnStartRulesScript.resolve_turn_start(state, "player", db.abilities)
	assert_eq(events.size(), 3, "three pang_zi trigger in entry order")
	var expected_hp := [3, 8, 19]
	var expected_cost := [3, 4, 5]
	var expected_gold := [1, 2, 3]
	var expected_after := [101, 103, 106]
	var expected_temp := [1, 3, 6]
	var units := [u1, u2, u3]
	for i in 3:
		var event: Dictionary = events[i]
		_assert_event(event)
		assert_eq(str(event.get("side", "")), "player", "event side")
		assert_eq(str(event.get("unit_id", "")), "p_pz%d" % (i + 1), "event unit_id")
		assert_eq(str(event.get("ability_id", "")), ABILITY_ID, "event ability_id")
		assert_eq(int(event.get("star", 0)), i + 1, "event star")
		assert_eq(int(event.get("hp_cost", 0)), expected_cost[i], "event hp_cost")
		assert_eq(int(event.get("hp_before", 0)), units[i].max_hp, "event hp_before")
		assert_eq(int(event.get("hp_after", 0)), expected_hp[i], "event hp_after")
		assert_eq(int(event.get("gold_gain", 0)), expected_gold[i], "event gold_gain")
		assert_eq(int(event.get("gold_after", 0)), expected_after[i], "event gold_after")
		assert_eq(int(event.get("temp_gold_after", 0)), expected_temp[i], "event temp_gold_after")
		assert_eq(bool(event.get("died", true)), false, "event died false")
		var cell: Dictionary = event.get("cell", {})
		assert_eq(int(cell.get("col", -1)), units[i].pos.x, "event cell col")
		assert_eq(int(cell.get("row", -1)), units[i].pos.y, "event cell row")
		assert_eq(units[i].hp, expected_hp[i], "unit hp after")
		assert_false(units[i].pending_death, "unit stays alive")
	assert_eq(player.gold, 106, "player gold cumulative 106")
	assert_eq(player.temp_turn_gold, 6, "temp gold cumulative 6")
	assert_eq(state.get_player("enemy").gold, 0, "enemy untouched")
	db.free()


func test_died_pang_zi_still_grants_gold_and_death_check_removes() -> void:
	var db = _load_db()
	var state = _state()
	var player = state.get_player("player")
	player.gold = 100
	var doomed = _add_unit(state, db, "p_doom", "pang_zi", "player", Vector2i(1, 6), 1)
	doomed.hp = 2
	var survivor = _add_unit(state, db, "p_surv", "pang_zi", "player", Vector2i(3, 6), 1)
	var events: Array = TurnStartRulesScript.resolve_turn_start(state, "player", db.abilities)
	assert_eq(events.size(), 2, "both pangzi processed")
	var first: Dictionary = events[0]
	assert_eq(int(first.get("hp_before", 0)), 2, "hp_before 2")
	assert_eq(int(first.get("hp_after", 0)), -1, "negative hp_after recorded")
	assert_true(bool(first.get("died", false)), "died flag true")
	assert_eq(int(first.get("gold_gain", 0)), 1, "gold still granted on death")
	assert_eq(int(first.get("gold_after", 0)), 101, "gold_after 101")
	assert_eq(int(first.get("temp_gold_after", 0)), 1, "temp_gold_after 1")
	assert_true(doomed.pending_death, "pending_death set")
	assert_true(state.find_unit("p_doom") != null, "not removed before death check")
	assert_eq(int(events[1].get("hp_after", 0)), 3, "second pangzi still processed")
	assert_eq(int(events[1].get("gold_after", 0)), 102, "second gold cumulative 102")
	assert_eq(survivor.hp, 3, "survivor hp 3")
	assert_eq(player.gold, 102, "gold 102")
	assert_eq(player.temp_turn_gold, 2, "temp 2")
	# 死亡检查：普通棋子永久移除；金币照常保留。
	var removed: Array = MatchFlowScript.resolve_deaths(state, db.abilities, {}, null)
	assert_true(removed.has("p_doom"), "doomed pangzi removed")
	assert_eq(state.find_unit("p_doom"), null, "doomed removed from state")
	assert_eq(state.board.unit_at(Vector2i(1, 6)), "", "doomed cell freed")
	assert_true(state.find_unit("p_surv") != null, "survivor remains")
	assert_eq(player.gold, 102, "gold persists after death")
	assert_eq(player.temp_turn_gold, 2, "temp gold persists after death")
	db.free()


func test_self_damage_zero_health_boundary() -> void:
	var db = _load_db()
	var state = _state()
	var player = state.get_player("player")
	player.gold = 100
	var unit = _add_unit(state, db, "p_zero", "pang_zi", "player", Vector2i(2, 6), 1)
	unit.hp = 3
	var events: Array = TurnStartRulesScript.resolve_turn_start(state, "player", db.abilities)
	assert_eq(events.size(), 1, "trigger once")
	assert_eq(int(events[0].get("hp_after", 99)), 0, "hp_after exactly 0")
	assert_true(bool(events[0].get("died", false)), "hp == 0 counts as died")
	assert_true(unit.pending_death, "pending_death true at 0")
	assert_eq(player.gold, 101, "gold granted at exact 0")
	db.free()


func test_self_damage_bypasses_damage_pipeline_shield_and_haomao() -> void:
	var db = _load_db()
	var state = _state()
	var player = state.get_player("player")
	player.gold = 100
	var unit = _add_unit(state, db, "p_pipe", "pang_zi", "player", Vector2i(1, 6), 1)
	unit.set_keyword("divine_shield", 1)
	unit.set_keyword("damage_cut", 6)
	unit.set_keyword("counterattack", 1)
	unit.set_keyword("thorns", 3)
	unit.add_timed_effect("protection_shield", "player", 5, {
		"caster_id": "p_caster", "caster_side": "player",
		"target_id": "p_pipe", "cell": unit.pos, "max_turns": 5,
	})
	assert_true(ProtectionShieldRulesScript.is_shielded(unit), "shield attached")
	var monkey_def := {
		"id": "monkey_king", "rarity": 1,
		"stats": {"hp": 6, "atk": 3, "mov": 2, "rng": 1},
		"attack_pattern": "forward_arc", "move_pattern": "airwalk",
		"abilities": ["basic_attack", ABILITY_ID],
	}
	var monkey = _add_unit(state, db, "p_hao", "monkey_king", "player", Vector2i(3, 6),
		1, monkey_def)
	monkey.add_enhancement("monkey_enhance_haomao")
	monkey.enhancement_origins["monkey_enhance_haomao"] = "p_hao"
	monkey.hp = 2
	var events: Array = TurnStartRulesScript.resolve_turn_start(state, "player", db.abilities)
	assert_eq(events.size(), 2, "both units trigger")
	# 护罩内照常扣血；圣盾 / 减伤 / 荆棘 / 反击都不参与；不走伤害管线。
	assert_eq(unit.hp, 3, "shielded pangzi still loses exact hp_cost (no reduction)")
	assert_false(unit.pending_death, "not dead")
	assert_true(unit.has_trait("divine_shield"), "divine shield not consumed")
	assert_true(unit.has_trait("counterattack"), "counterattack kept")
	assert_eq(unit.keyword_value("damage_cut"), 6, "damage_cut untouched")
	assert_true(ProtectionShieldRulesScript.is_shielded(unit), "shield still attached")
	assert_eq(int(state.thorns_seq), 0, "no thorns events")
	assert_eq((state.thorns_events as Array).size(), 0, "no thorns events recorded")
	assert_eq(int(state.counterattack_seq), 0, "no counterattack events")
	assert_eq((state.counterattack_events as Array).size(), 0, "no counterattack recorded")
	assert_false(state.has_meta("attack_events") and not (state.get_meta("attack_events") as Array).is_empty(),
		"no attack events")
	# 致命自伤：救命毫毛不拦截（不是伤害）。
	assert_eq(monkey.hp, -1, "monkey hp goes negative, haomao not intercepting")
	assert_true(monkey.pending_death, "pending_death set")
	assert_false(monkey.haomao_rescue_pending, "no haomao pending rescue")
	assert_false(monkey.haomao_spent, "haomao unchanged")
	var removed: Array = MatchFlowScript.resolve_deaths(state, db.abilities, {}, null)
	assert_true(removed.has("p_hao"), "monkey dies normally (no rescue)")
	assert_eq(monkey.haomao_spent, false, "haomao not spent")
	assert_true(state.find_unit("p_pipe") != null, "other unit unaffected")
	assert_eq(player.gold, 102, "gold granted for both")
	db.free()


func test_clear_temp_gold_rules() -> void:
	var db = _load_db()
	var state = _state()
	var player = state.get_player("player")
	player.gold = 101
	player.temp_turn_gold = 1
	TurnStartRulesScript.clear_temp_gold(player)
	assert_eq(player.gold, 100, "101 - 1 = 100")
	assert_eq(player.temp_turn_gold, 0, "temp cleared")
	player.gold = 71
	player.temp_turn_gold = 1
	TurnStartRulesScript.clear_temp_gold(player)
	assert_eq(player.gold, 70, "spend 30 then clear: 71 -> 70")
	player.gold = 0
	player.temp_turn_gold = 1
	TurnStartRulesScript.clear_temp_gold(player)
	assert_eq(player.gold, 0, "spent everything: 0 -> 0 (clamped)")
	assert_eq(player.temp_turn_gold, 0, "temp cleared")
	player.gold = 50
	player.temp_turn_gold = 0
	TurnStartRulesScript.clear_temp_gold(player)
	assert_eq(player.gold, 50, "no temp gold unchanged")
	TurnStartRulesScript.clear_temp_gold(null)
	db.free()


func test_temp_gold_not_capped_and_after_gold_reset() -> void:
	var db = _load_db()
	var state = _state()
	var player = state.get_player("player")
	player.gold = 999
	_add_unit(state, db, "p_cap", "pang_zi", "player", Vector2i(1, 6), 1)
	var events: Array = TurnStartRulesScript.resolve_turn_start(state, "player", db.abilities)
	assert_eq(events.size(), 1, "triggers")
	assert_eq(player.gold, 1000, "temp gold not capped at 999")
	assert_eq(player.temp_turn_gold, 1, "temp 1")
	# begin_turn：先金币重置（基础 + 上限加成封顶 999），再加临时金币（不参与上限）。
	var state2 = _state()
	var p2 = state2.get_player("player")
	p2.gold_cap_bonus = 999
	_add_unit(state2, db, "p_cap2", "pang_zi", "player", Vector2i(1, 6), 1)
	MatchFlowScript.begin_turn(state2, _fixed_economy(), db.abilities)
	assert_eq(p2.gold, 1000, "reset 999 then +1 temp = 1000")
	assert_eq(p2.temp_turn_gold, 1, "temp 1 after reset")
	assert_eq(int(state2.turn_start_seq), 1, "turn_start_seq 1")
	db.free()


func test_end_turn_chain_clears_temp_gold_and_does_not_leak() -> void:
	var db = _load_db()
	var state = _state()
	var player = state.get_player("player")
	var enemy = state.get_player("enemy")
	player.gold = 50
	enemy.gold = 50
	_add_unit(state, db, "p_pz", "pang_zi", "player", Vector2i(1, 6), 1)
	_add_unit(state, db, "e_pz", "pang_zi", "enemy", Vector2i(6, 1), 1)
	var economy := _fixed_economy()
	MatchFlowScript.begin_turn(state, economy, db.abilities)
	assert_eq(player.gold, 101, "100 reset + 1 temp")
	assert_eq(player.temp_turn_gold, 1, "player temp 1")
	assert_eq(player.own_turn_index, 1, "player turn index 1")
	assert_eq(int(state.turn_start_seq), 1, "turn_start event recorded")
	# 花费 30：101 - 30 = 71；回合结束清临时金币 → 70；对方回合不继承玩家临时金币。
	player.gold = 71
	var result: Dictionary = MatchFlowScript.end_turn(
		state, "player", economy, {}, db.abilities, null, {}
	)
	assert_true(bool(result.get("ok", false)), "end_turn player ok")
	assert_eq(player.gold, 70, "player temp gold removed at end_turn: 71 -> 70")
	assert_eq(player.temp_turn_gold, 0, "player temp cleared")
	assert_eq(state.active_side, "enemy", "enemy turn")
	assert_eq(enemy.gold, 101, "enemy reset 100 + own pangzi 1")
	assert_eq(enemy.temp_turn_gold, 1, "enemy temp 1 (not inherited from player)")
	assert_eq(player.gold, 70, "player gold not reset until own next turn")
	assert_eq(int(state.turn_start_seq), 2, "turn_start seq 2")
	# 敌方结束：清敌方临时金币 101 -> 100；玩家新回合重置 100 + 1 = 101，
	# 玩家胖子 hp 3 -> 0 死亡并在 begin_turn 的死亡检查移除；金币仍 +1 保留。
	var result2: Dictionary = MatchFlowScript.end_turn(
		state, "enemy", economy, {}, db.abilities, null, {}
	)
	assert_true(bool(result2.get("ok", false)), "end_turn enemy ok")
	assert_eq(enemy.gold, 100, "enemy temp cleared: 101 -> 100")
	assert_eq(enemy.temp_turn_gold, 0, "enemy temp 0")
	assert_eq(player.gold, 101, "player new turn 100 + 1")
	assert_eq(player.temp_turn_gold, 1, "player new temp 1")
	assert_eq(state.find_unit("p_pz"), null, "player pangzi died at turn start and removed")
	assert_eq(state.board.unit_at(Vector2i(1, 6)), "", "cell freed")
	assert_eq(int(state.turn_start_seq), 3, "turn_start seq 3")
	assert_eq(state.turn_start_events.size(), 3, "events accumulated")
	db.free()


func test_multiple_stack_bench_ignored_other_side_only() -> void:
	var db = _load_db()
	var state = _state()
	var player = state.get_player("player")
	player.gold = 100
	_add_unit(state, db, "p_a", "pang_zi", "player", Vector2i(1, 6), 1)
	_add_unit(state, db, "p_b", "pang_zi", "player", Vector2i(2, 6), 1)
	_add_unit(state, db, "e_a", "pang_zi", "enemy", Vector2i(6, 1), 1)
	player.set_bench_piece(0, "pang_zi", 1)
	var events: Array = TurnStartRulesScript.resolve_turn_start(state, "player", db.abilities)
	assert_eq(events.size(), 2, "two board pangzi; bench does not trigger")
	assert_eq(player.gold, 102, "two stack to +2")
	assert_eq(player.temp_turn_gold, 2, "temp 2")
	assert_eq(state.get_player("enemy").gold, 0, "enemy unchanged on player turn")
	assert_eq(state.get_player("enemy").temp_turn_gold, 0, "enemy temp unchanged")
	# 敌方回合只触发敌方胖子。
	var enemy_events: Array = TurnStartRulesScript.resolve_turn_start(
		state, "enemy", db.abilities
	)
	assert_eq(enemy_events.size(), 1, "enemy own turn triggers enemy pangzi")
	assert_eq(state.get_player("enemy").gold, 1, "enemy +1")
	assert_eq(player.gold, 102, "player untouched by enemy turn start")
	db.free()


func test_transform_copy_triggers_and_restores() -> void:
	var db = _load_db()
	var state = _state()
	var player = state.get_player("player")
	player.gold = 100
	var monkey_def := {
		"id": "monkey_king", "rarity": 1,
		"stats": {"hp": 3, "atk": 3, "mov": 2, "rng": 1},
		"attack_pattern": "forward_arc", "move_pattern": "airwalk",
		"abilities": ["basic_attack"],
	}
	var monkey = _add_unit(state, db, "p_monkey", "monkey_king", "player", Vector2i(1, 6),
		1, monkey_def)
	var target = _add_unit(state, db, "e_target", "pang_zi", "enemy", Vector2i(6, 0), 1)
	monkey.apply_form_snapshot(target.snapshot_form())
	assert_true(monkey.abilities.has(ABILITY_ID), "copied pangzi ability")
	assert_eq(monkey.max_hp, 6, "copied hp 6")
	var events: Array = TurnStartRulesScript.resolve_turn_start(state, "player", db.abilities)
	assert_eq(events.size(), 1, "transform copy triggers as its current form")
	assert_eq(str(events[0].get("unit_id", "")), "p_monkey", "event unit id is monkey")
	assert_eq(monkey.hp, 3, "copied hp 6 - 3")
	assert_eq(player.gold, 101, "gold +1 from copy")
	var base_snap := {
		"def_id": "monkey_king", "faction": "zoo", "copyable": true,
		"hp": 3, "max_hp": 3, "atk": 3, "mov": 2, "rng": 1, "rarity": 1, "star": 1,
		"abilities": ["basic_attack"],
	}
	monkey.apply_form_snapshot(base_snap)
	player.gold = 100
	var after_restore: Array = TurnStartRulesScript.resolve_turn_start(
		state, "player", db.abilities
	)
	assert_eq(after_restore.size(), 0, "restored monkey without passive does not trigger")
	assert_eq(player.gold, 100, "no gold after restore")
	db.free()


func test_start_match_clears_temp_gold_and_events() -> void:
	var db = _load_db()
	var state = _state()
	var player = state.get_player("player")
	var enemy = state.get_player("enemy")
	player.temp_turn_gold = 5
	enemy.temp_turn_gold = 2
	state.turn_start_events = [{"type": "stale"}]
	state.turn_start_seq = 1
	state.heal_events = [{"type": "stale"}]
	state.heal_seq = 1
	MatchFlowScript.start_match(state)
	assert_eq(player.temp_turn_gold, 0, "player temp cleared on start_match")
	assert_eq(enemy.temp_turn_gold, 0, "enemy temp cleared on start_match")
	assert_eq(state.turn_start_events.size(), 0, "turn_start_events cleared")
	assert_eq(int(state.turn_start_seq), 0, "turn_start_seq cleared")
	assert_eq(state.heal_events.size(), 0, "heal_events cleared")
	assert_eq(int(state.heal_seq), 0, "heal_seq cleared")
	db.free()
