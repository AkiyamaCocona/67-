extends "res://tests/test_case.gd"

## S19 酒馆经济（decisions/0054 / 待确认机制.md §33；2026-12-31 用户确认）：
## - base_cap(t) = min(3 + (own_turn_index - 1), 15)，15 只封基础轨道；
## - gold(t) = min(base_cap(t) + max(0, gold_cap_bonus), 999)；永久加成独立叠加，总上限 999；
## - 己方回合开始重置金币 = 当前总上限，不结转 / 无利息 / 无连胜；
## - 肾王加成在自己回合结束累加、下个自己回合生效，不改 MatchFlow.end_turn 顺序；
## - 胖子 temp_turn_gold 不参与上限、回合结束清零；
## - 仅新增数据文件接入既有 ramp_reset 分支，核心 economy_rules / gold_cap_bonus_rules /
##   match_flow 零改动；standard_economy / test_economy 公式不受影响。

const ConfigDBScript := preload("res://autoload/config_db.gd")
const EconomyRulesScript := preload("res://core/rules/economy_rules.gd")
const MatchStateScript := preload("res://core/model/match_state.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const StarRulesScript := preload("res://core/rules/star_rules.gd")
const PlayerStateScript := preload("res://core/model/player_state.gd")

const ECONOMY_ID := "battlegrounds_economy"
const STAR_SCALING := {"hp": [1.0, 2.0, 4.0], "atk": [1.0, 2.0, 4.0]}


func _economy() -> Dictionary:
	return {
		"id": ECONOMY_ID,
		"schema_version": 4,
		"mode": "ramp_reset",
		"first_turn_grant": 3,
		"grant_increment": 1,
		"grant_cap": 15,
		"reset_on_turn_start": true,
		"carry_over": false,
		"holding_cap": null,
		"max_turns_per_side": 30,
		"timeout_result": "draw",
	}


func _abilities() -> Dictionary:
	return {
		"shen_wang_gold_cap": {
			"id": "shen_wang_gold_cap", "type": "passive", "trigger": "on_turn_end",
			"effects": [{
				"type": "gold_cap_bonus",
				"min_atk_by_star": {"1": 6, "2": 12, "3": 18},
				"bonus_by_star": {"1": 1, "2": 2, "3": 3},
			}],
		},
		"pang_zi_jianfei": {
			"id": "pang_zi_jianfei", "type": "passive", "trigger": "on_turn_start",
			"effects": [{
				"type": "self_damage_temp_gold",
				"hp_cost_by_star": {"1": 3, "2": 4, "3": 5},
				"gold_by_star": {"1": 1, "2": 2, "3": 3},
			}],
		},
	}


func _new_state():
	var state = MatchStateScript.new()
	var ok: bool = state.setup(
		{
			"first_side": "player", "max_rounds": 30,
			"heroes": {"player": "h_p", "enemy": "h_e"},
			"star_scaling": STAR_SCALING,
		},
		{
			"h_p": {
				"is_hero": true, "rarity": 0,
				"attack_pattern": "any", "move_pattern": "any",
				"stats": {"hp": 30, "atk": 1, "mov": 1, "rng": 1},
			},
			"h_e": {
				"is_hero": true, "rarity": 0,
				"attack_pattern": "any", "move_pattern": "any",
				"stats": {"hp": 30, "atk": 1, "mov": 1, "rng": 1},
			},
		},
		{
			"cols": 8, "rows": 8,
			"deployment": {"player": {"rows": [6, 7]}, "enemy": {"rows": [0, 1]}},
			"hero_start": {"player": {"col": 0, "row": 7}, "enemy": {"col": 7, "row": 0}},
		}
	)
	assert_true(ok, "state setup")
	return state


func _add_unit(state, unit_id: String, def: Dictionary, side: String, pos: Vector2i, atk_override := -1):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, def["id"], def, side, pos, 1, {})
	StarRulesScript.apply_to_unit(unit, def, STAR_SCALING)
	if atk_override >= 0:
		unit.atk = atk_override
	assert_true(state.board.place(unit_id, pos), "place %s" % unit_id)
	state.get_player(side).add_unit(unit)
	unit.entry_seq = state.next_entry_seq()
	return unit


func _shen_wang_def() -> Dictionary:
	return {
		"id": "shen_wang", "rarity": 2, "cost": 3,
		"attack_pattern": "any", "move_pattern": "orthogonal",
		"abilities": ["basic_attack", "shen_wang_gold_cap"],
		"stats": {"hp": 6, "atk": 1, "mov": 3, "rng": 2},
		"stats_by_star": {
			"1": {"hp": 6, "atk": 1, "mov": 3, "rng": 2},
			"2": {"hp": 12, "atk": 2, "mov": 3, "rng": 2},
			"3": {"hp": 24, "atk": 4, "mov": 3, "rng": 2},
		},
	}


func _pang_zi_def() -> Dictionary:
	return {
		"id": "pang_zi", "rarity": 1, "cost": 3,
		"attack_pattern": "any", "move_pattern": "orthogonal",
		"abilities": ["basic_attack", "pang_zi_jianfei"],
		"stats": {"hp": 6, "atk": 2, "mov": 1, "rng": 1},
		"stats_by_star": {
			"1": {"hp": 6, "atk": 2, "mov": 1, "rng": 1},
			"2": {"hp": 12, "atk": 4, "mov": 1, "rng": 1},
			"3": {"hp": 24, "atk": 8, "mov": 1, "rng": 1},
		},
	}


func test_config_db_loads_battlegrounds_economy() -> void:
	var db = ConfigDBScript.new()
	assert_true(db.load_all(), "ConfigDB loads battlegrounds_economy")
	var economy: Dictionary = db.get_economy(ECONOMY_ID)
	assert_false(economy.is_empty(), "battlegrounds_economy exists")
	assert_eq(str(economy.get("id", "")), ECONOMY_ID, "id")
	assert_eq(int(economy.get("schema_version", 0)), 4, "schema_version 4")
	assert_eq(str(economy.get("mode", "")), "ramp_reset", "mode ramp_reset")
	assert_eq(int(economy.get("first_turn_grant", 0)), 3, "first_turn_grant 3")
	assert_eq(int(economy.get("grant_increment", 0)), 1, "grant_increment 1")
	assert_eq(int(economy.get("grant_cap", 0)), 15, "grant_cap 15")
	assert_true(bool(economy.get("reset_on_turn_start", false)), "reset_on_turn_start true")
	assert_false(bool(economy.get("carry_over", true)), "carry_over false")
	assert_true(economy.has("holding_cap") and economy["holding_cap"] == null, "holding_cap null")
	assert_eq(int(economy.get("max_turns_per_side", 0)), 30, "max_turns_per_side 30")
	assert_eq(str(economy.get("timeout_result", "")), "draw", "timeout_result draw")
	assert_eq(db.errors.size(), 0, "no config errors")
	assert_eq(EconomyRulesScript.max_turns_per_side(economy), 30, "EconomyRules max turns")
	assert_eq(EconomyRulesScript.timeout_result(economy), "draw", "EconomyRules timeout result")
	db.free()


func test_base_ramp_three_to_fifteen_and_holds() -> void:
	var economy := _economy()
	assert_eq(EconomyRulesScript.grant_for_turn(economy, 1), 3, "T1 = 3")
	assert_eq(EconomyRulesScript.grant_for_turn(economy, 8), 10, "T8 = 10")
	assert_eq(EconomyRulesScript.grant_for_turn(economy, 12), 14, "T12 = 14")
	assert_eq(EconomyRulesScript.grant_for_turn(economy, 13), 15, "T13 = 15")
	for turn_index in range(1, 16):
		assert_eq(
			EconomyRulesScript.grant_for_turn(economy, turn_index),
			mini(3 + turn_index - 1, 15),
			"base ramp T%d" % turn_index
		)
	for turn_index in [16, 17, 20, 30, 100]:
		assert_eq(
			EconomyRulesScript.grant_for_turn(economy, turn_index), 15,
			"base track capped at 15 on T%d" % turn_index
		)


func test_permanent_bonus_stacks_above_base_cap_and_total_999() -> void:
	assert_eq(EconomyRulesScript.GOLD_CAP_TOTAL_MAX, 999, "total cap constant 999")
	var economy := _economy()
	# 用户确认叠加例证：基础 10 + 1 = 11、14 + 1 = 15、下一回合 15 + 1 = 16。
	assert_eq(EconomyRulesScript.grant_for_turn(economy, 8, 1), 11, "T8 10 + 1 = 11")
	assert_eq(EconomyRulesScript.grant_for_turn(economy, 12, 1), 15, "T12 14 + 1 = 15")
	assert_eq(EconomyRulesScript.grant_for_turn(economy, 13, 1), 16, "T13 15 + 1 = 16")
	assert_eq(EconomyRulesScript.grant_for_turn(economy, 14, 1), 16, "T14 15 + 1 = 16")
	assert_eq(EconomyRulesScript.grant_for_turn(economy, 30, 1), 16, "T30 15 + 1 = 16")
	assert_eq(EconomyRulesScript.grant_for_turn(economy, 13, 5), 20, "T13 15 + 5 = 20")
	assert_eq(EconomyRulesScript.grant_for_turn(economy, 13, -5), 15, "negative bonus ignored")
	# 999 总封顶（基础轨道 + 大额永久加成之后统一封顶）。
	assert_eq(EconomyRulesScript.grant_for_turn(economy, 8, 988), 998, "T8 10 + 988 = 998")
	assert_eq(EconomyRulesScript.grant_for_turn(economy, 8, 989), 999, "T8 10 + 989 -> 999")
	assert_eq(EconomyRulesScript.grant_for_turn(economy, 13, 983), 998, "T13 15 + 983 = 998")
	assert_eq(EconomyRulesScript.grant_for_turn(economy, 13, 984), 999, "T13 15 + 984 -> 999")
	assert_eq(EconomyRulesScript.grant_for_turn(economy, 13, 999), 999, "T13 15 + 999 -> 999")


func test_apply_turn_start_resets_gold_and_matches_cap() -> void:
	var economy := _economy()
	var player = PlayerStateScript.new()
	player.setup("player", "h_p", "hero_p")
	player.gold = 77
	assert_eq(player.gold_cap_bonus, 0, "setup clears gold_cap_bonus")
	for turn_index in [1, 8, 12, 13, 14, 30]:
		var expected := mini(3 + turn_index - 1, 15)
		assert_eq(
			EconomyRulesScript.apply_turn_start(player, economy, turn_index), expected,
			"apply_turn_start T%d" % turn_index
		)
		assert_eq(player.gold, expected, "gold reset without carry-over on T%d" % turn_index)
		player.own_turn_index = turn_index
		assert_eq(
			EconomyRulesScript.gold_cap_for_player(economy, player), expected,
			"gold_cap_for_player matches grant on T%d" % turn_index
		)
	player.gold_cap_bonus = 1
	player.own_turn_index = 13
	assert_eq(EconomyRulesScript.apply_turn_start(player, economy, 13), 16, "T13 15 + 1 = 16")
	assert_eq(player.gold, 16, "gold reset to 16")
	assert_eq(EconomyRulesScript.gold_cap_for_player(economy, player), 16, "cap 16")
	player.gold_cap_bonus = 999
	assert_eq(EconomyRulesScript.apply_turn_start(player, economy, 13), 999, "total cap 999")
	assert_eq(EconomyRulesScript.gold_cap_for_player(economy, player), 999, "cap 999")
	assert_eq(EconomyRulesScript.gold_cap_for_player(economy, null), 0, "null player -> 0")
	assert_eq(
		EconomyRulesScript.grant_for_turn({"mode": "unknown", "grant_per_turn": 100}, 1, 4),
		0, "unknown mode returns 0"
	)
	assert_eq(EconomyRulesScript.grant_for_turn({}, 1, 4), 0, "empty mode returns 0")


func test_shen_wang_bonus_accumulates_at_turn_end_and_applies_next_own_turn() -> void:
	var economy := _economy()
	var state = _new_state()
	MatchFlowScript.start_match(state, economy, _abilities())
	var player = state.get_player("player")
	for turn_index in range(1, 13):
		assert_eq(player.own_turn_index, turn_index, "player own turn index %d" % turn_index)
		assert_eq(
			player.gold, mini(3 + turn_index - 1, 15),
			"player T%d gold before end_turn" % turn_index
		)
		if turn_index == 12:
			_add_unit(state, "p_kid", _shen_wang_def(), "player", Vector2i(1, 6), 6)
		var result: Dictionary = MatchFlowScript.end_turn(
			state, "player", economy, {}, _abilities()
		)
		assert_true(bool(result.get("ok", false)), "player end_turn ok T%d" % turn_index)
		if turn_index == 12:
			_assert_gold_cap_event_order(result, player)
		assert_eq(state.active_side, "enemy", "active side switched to enemy")
		var enemy_result: Dictionary = MatchFlowScript.end_turn(
			state, "enemy", economy, {}, _abilities()
		)
		assert_true(bool(enemy_result.get("ok", false)), "enemy end_turn ok T%d" % turn_index)
	# 己方 T12 结束 +1 → 己方 T13 发放 15 + 1 = 16（下个自己回合生效）。
	assert_eq(player.gold_cap_bonus, 1, "shen wang +1 accumulated at T12 end")
	assert_eq(player.own_turn_index, 13, "player T13 begun")
	assert_eq(player.gold, 16, "T13 grants 15 + 1 = 16")
	assert_eq(EconomyRulesScript.gold_cap_for_player(economy, player), 16, "T13 cap 16")


func _assert_gold_cap_event_order(result: Dictionary, player) -> void:
	var events: Array = result.get("events", [])
	var gold_event_index := -1
	var turn_start_index := -1
	for i in events.size():
		var event_type := str((events[i] as Dictionary).get("type", ""))
		if event_type == "gold_cap_bonus":
			gold_event_index = i
		elif event_type == "turn_start":
			turn_start_index = i
	assert_gt(float(gold_event_index), -1.0, "gold_cap_bonus event present in end_turn")
	assert_eq(int((events[gold_event_index] as Dictionary).get("bonus", 0)), 1, "event bonus 1")
	assert_eq(
		int((events[gold_event_index] as Dictionary).get("gold_cap_bonus", 0)), 1,
		"event cumulative bonus 1"
	)
	assert_gt(float(turn_start_index), float(gold_event_index), "bonus added before next begin_turn")
	assert_eq(player.gold, 14, "T12 gold unchanged at turn end (next-turn effect)")


func test_pang_zi_temp_gold_stacks_above_cap_and_clears_at_end_turn() -> void:
	var economy := _economy()
	var state = _new_state()
	var player = state.get_player("player")
	player.own_turn_index = 12
	var pang = _add_unit(state, "p_pang", _pang_zi_def(), "player", Vector2i(1, 6))
	MatchFlowScript.begin_turn(state, economy, _abilities())
	# T13 重置到基础 15，随后回合开始被动扣 3 血 +1 临时金币 → 16（不占上限）。
	assert_eq(player.own_turn_index, 13, "player T13")
	assert_eq(int(pang.hp), 3, "pang_zi hp 6 -> 3")
	assert_eq(EconomyRulesScript.gold_cap_for_player(economy, player), 15, "cap stays 15")
	assert_eq(player.temp_turn_gold, 1, "temp_turn_gold = 1")
	assert_eq(player.gold, 16, "gold = cap 15 + temp 1")
	var last_event: Dictionary = state.turn_start_events[state.turn_start_events.size() - 1]
	assert_eq(str(last_event.get("type", "")), "self_damage_gold", "turn start event recorded")
	assert_eq(int(last_event.get("gold_gain", 0)), 1, "gold gain 1")
	assert_eq(int(last_event.get("temp_gold_after", 0)), 1, "temp gold after 1")
	# 花掉 4 金（含临时金币）后结束回合：临时金币扣回，不结转。
	player.gold = 12
	var result: Dictionary = MatchFlowScript.end_turn(
		state, "player", economy, {}, _abilities()
	)
	assert_true(bool(result.get("ok", false)), "player end_turn ok")
	assert_eq(player.temp_turn_gold, 0, "temp gold cleared at turn end")
	assert_eq(player.gold, 11, "temp gold removed from remaining gold")
	MatchFlowScript.end_turn(state, "enemy", economy, {}, _abilities())
	assert_eq(player.own_turn_index, 14, "player T14")
	assert_eq(player.gold, 16, "T14 resets to 15 + temp 1")
	assert_eq(player.temp_turn_gold, 1, "T14 temp gold 1")
	assert_eq(EconomyRulesScript.gold_cap_for_player(economy, player), 15, "T14 cap stays 15")


func test_classic_economies_unchanged() -> void:
	var db = ConfigDBScript.new()
	assert_true(db.load_all(), "ConfigDB loads classic economies")
	var standard: Dictionary = db.get_economy("standard_economy")
	var test_econ: Dictionary = db.get_economy("test_economy")
	assert_eq(int(standard.get("grant_cap", 0)), 10, "standard cap remains 10")
	assert_eq(int(test_econ.get("grant_per_turn", 0)), 100, "test grant remains 100")
	assert_eq(EconomyRulesScript.grant_for_turn(standard, 1), 3, "standard T1 = 3")
	assert_eq(EconomyRulesScript.grant_for_turn(standard, 8), 10, "standard T8 = 10")
	assert_eq(EconomyRulesScript.grant_for_turn(standard, 100), 10, "standard cap 10")
	assert_eq(EconomyRulesScript.grant_for_turn(standard, 8, 2), 12, "standard 10 + 2 = 12")
	assert_eq(EconomyRulesScript.grant_for_turn(standard, 8, 989), 999, "standard total cap 999")
	assert_eq(EconomyRulesScript.grant_for_turn(test_econ, 1), 100, "test T1 = 100")
	assert_eq(EconomyRulesScript.grant_for_turn(test_econ, 10), 100, "test T10 = 100")
	assert_eq(EconomyRulesScript.grant_for_turn(test_econ, 1, 2), 102, "test 100 + 2 = 102")
	assert_eq(EconomyRulesScript.grant_for_turn(test_econ, 1, 899), 999, "test total cap 999")
	db.free()
