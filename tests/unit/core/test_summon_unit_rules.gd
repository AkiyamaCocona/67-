extends "res://tests/test_case.gd"

## 贝宁「唤犀」summon_unit 核心规则（数据驱动）：
## - 成功：按星级费用（1★ 3 / 2★ 2 / 3★ 1 金）+ 行动、仅友方区域（player 6-7 / enemy 0-1）、右侧格（player col+1 / enemy col-1）
##   生成 1★ 犀玉（side-aware）、带召唤失调、占棋盘上限、星 1 即使施法贝宁 2★/3★；
## - 每回合限一次（同只再放 ERR_CANNOT_ACT）、多只各自一次、跨回合可再放、多只犀玉共存；
## - 失败零副作用：不在友方区域 / 右格被单位·地面宝器·墙占用 / 出界 / 棋盘上限满 /
##   金币不足 / 召唤失调 / 已行动 / 定身 / pending_merge / pending_chest / 非当前方 / 英雄等；
## - 召唤后自动三合（备战席有问题则 pending）、不触发宝箱；最多 3★；
## - 事件 summon 恰好 8 字段、全量累积 seq==size、start_match 清空；
## - 七十二变复制贝宁可召唤，变回后恢复（无该技能）。

const MatchStateScript = preload("res://core/model/match_state.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const StarRulesScript = preload("res://core/rules/star_rules.gd")
const MergeRulesScript = preload("res://core/rules/merge_rules.gd")
const DeploymentRulesScript = preload("res://core/rules/deployment_rules.gd")
const ImmobilizeRulesScript = preload("res://core/rules/immobilize_rules.gd")
const ActionRulesScript = preload("res://core/rules/action_rules.gd")
const SummonUnitRulesScript = preload("res://core/rules/summon_unit_rules.gd")
const ConfigScript := preload("res://autoload/config_db.gd")

const STAR_SCALING := {"hp": [1.0, 2.0, 4.0], "atk": [1.0, 2.0, 4.0]}
const ABILITY_ID := "beining_huanxi"


class SignalProbe extends RefCounted:
	var calls: Array = []

	func on_merged(events: Array) -> void:
		calls.append(events)


## 测试桩：不挂场景树，记录 _combat 是否调用 emit_merge_if_any。
class CombatDirectorStub extends RefCounted:
	var state = null
	var pieces: Dictionary = {}
	var abilities: Dictionary = {}
	var config = null
	var emit_calls := 0

	func get_node_or_null(path: String):
		return config if path == "/root/ConfigDB" else null

	func emit_merge_if_any() -> void:
		emit_calls += 1


func _hero_def() -> Dictionary:
	return {
		"is_hero": true, "rarity": 0,
		"attack_pattern": "any", "move_pattern": "any",
		"stats": {"hp": 30, "atk": 1, "mov": 1, "rng": 1},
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
			"hero_start": {"player": {"col": 3, "row": 7}, "enemy": {"col": 4, "row": 0}},
		}
	)
	assert_true(ok, "state setup")
	MatchFlowScript.start_match(state)
	state.get_player("player").gold = 100
	state.get_player("enemy").gold = 100
	return state


func _add_unit(state, db, unit_id: String, piece_id: String, side: String,
		pos: Vector2i, star := 1, mark_summoned := false):
	var piece: Dictionary = db.get_piece(piece_id)
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, piece_id, piece, side, pos, star)
	StarRulesScript.apply_to_unit(unit, piece, state.star_scaling)
	if mark_summoned:
		unit.summoned_this_turn = true
		unit.entered_board_this_turn = true
	assert_true(state.board.place(unit_id, pos), "place %s at %s" % [unit_id, str(pos)])
	state.get_player(side).add_unit(unit)
	unit.entry_seq = state.next_entry_seq()
	return unit


func _ability(db) -> Dictionary:
	return db.get_ability(ABILITY_ID)


func _ready_caster(unit) -> void:
	if unit == null:
		return
	unit.has_acted_this_turn = false
	unit.action_skill_used_this_turn = false
	unit.entered_board_this_turn = false
	unit.summoned_this_turn = false


func _apply(state, db, caster_id: String) -> Dictionary:
	return SummonUnitRulesScript.apply(
		state, caster_id, _ability(db), db.pieces, db.abilities
	)


func _expect_fail(state, caster, ability: Dictionary, pieces: Dictionary,
		expected_code: String, target_cell: Vector2i) -> void:
	var side := str(caster.side) if caster != null else ""
	var player = state.get_player(side) if side != "" else null
	var gold_before := int(player.gold) if player != null else -1
	var acted_before := bool(caster.has_acted_this_turn) if caster != null else false
	var skill_before := bool(caster.action_skill_used_this_turn) if caster != null else false
	var count_before: int = state.get_player("player").board_piece_count() \
		+ state.get_player("enemy").board_piece_count()
	var events_before: int = state.summon_events.size()
	var seq_before := int(state.summon_seq)
	var inside: bool = state.board != null and state.board.is_inside(target_cell)
	var occ_before: String = state.board.unit_at(target_cell) if inside else ""
	var caster_id := str(caster.battle_unit_id) if caster != null else "missing_unit"
	var result: Dictionary = SummonUnitRulesScript.apply(state, caster_id, ability, pieces)
	assert_false(bool(result.get("ok", true)), "fail expected: %s" % expected_code)
	assert_eq(str(result.get("error_code", "")), expected_code, "error code")
	assert_eq(result.get("events", null), [], "fail events empty")
	assert_eq(str(result.get("unit_id", "x")), "", "fail unit_id empty")
	assert_eq(str(result.get("piece_id", "x")), "", "fail piece_id empty")
	assert_eq(int(result.get("star", -1)), 0, "fail star 0")
	assert_eq(result.get("cell", null), Vector2i(-1, -1), "fail cell sentinel")
	assert_eq(result.get("merge", null), {}, "fail merge empty")
	if player != null:
		assert_eq(int(player.gold), gold_before, "fail no gold change")
	if caster != null:
		assert_eq(bool(caster.has_acted_this_turn), acted_before, "fail no action mark")
		assert_eq(bool(caster.action_skill_used_this_turn), skill_before, "fail no skill mark")
	assert_eq(state.summon_events.size(), events_before, "fail no summon event")
	assert_eq(int(state.summon_seq), seq_before, "fail seq unchanged")
	assert_eq(
		state.get_player("player").board_piece_count() \
			+ state.get_player("enemy").board_piece_count(),
		count_before, "fail board count unchanged"
	)
	if inside:
		assert_eq(state.board.unit_at(target_cell), occ_before, "fail target cell unchanged")


func test_summon_helpers() -> void:
	var db = _load_db()
	assert_eq(SummonUnitRulesScript.right_step("player"), Vector2i(1, 0), "player right +x")
	assert_eq(SummonUnitRulesScript.right_step("enemy"), Vector2i(-1, 0), "enemy right -x")
	var ability = _ability(db)
	assert_true(SummonUnitRulesScript.is_summon_ability(ability), "beining_huanxi is summon")
	assert_false(SummonUnitRulesScript.is_summon_ability({}), "empty not summon")
	assert_false(
		SummonUnitRulesScript.is_summon_ability(db.get_ability("basic_attack")),
		"basic attack not summon"
	)
	assert_eq(SummonUnitRulesScript.gold_cost_for(ability, 1), 3, "1★ gold cost 3")
	assert_eq(SummonUnitRulesScript.gold_cost_for(ability, 2), 2, "2★ gold cost 2")
	assert_eq(SummonUnitRulesScript.gold_cost_for(ability, 3), 1, "3★ gold cost 1")
	assert_eq(SummonUnitRulesScript.gold_cost_for(ability), 3, "default star 1 = 3")
	var state = _state()
	var caster = _add_unit(state, db, "p_b", "beining", "player", Vector2i(2, 6))
	assert_eq(SummonUnitRulesScript.target_cell_for(caster), Vector2i(3, 6), "player target cell")
	assert_eq(SummonUnitRulesScript.check(null, caster, ability),
		SummonUnitRulesScript.ERR_NO_MATCH, "null state rejected")
	assert_eq(SummonUnitRulesScript.check(state, null, ability),
		SummonUnitRulesScript.ERR_NO_CASTER, "null caster rejected")
	assert_eq(SummonUnitRulesScript.can_cast_any(state, caster, ability), "", "can cast any ok")
	assert_true(SummonUnitRulesScript.can_cast(state, caster, ability), "can_cast true")
	db.free()


func test_summon_success_player_zone_and_event_fields() -> void:
	var db = _load_db()
	var ability = _ability(db)
	var state = _state()
	var caster = _add_unit(state, db, "p_beining", "beining", "player", Vector2i(2, 6))
	var result: Dictionary = _apply(state, db, "p_beining")
	assert_true(bool(result.get("ok", false)), "summon ok")
	assert_eq(str(result.get("error_code", "")), "", "no error")
	assert_eq(str(result.get("unit_id", "")), "player_xiyu_1", "unit id from serial")
	assert_eq(str(result.get("piece_id", "")), "xiyu", "piece id xiyu")
	assert_eq(int(result.get("star", 0)), 1, "summoned star 1")
	assert_eq(result.get("cell", null), Vector2i(3, 6), "adjacent right (col+1)")
	assert_eq(str(result.get("side", "")), "player", "side player")
	assert_eq(str(result.get("caster_id", "")), "p_beining", "caster id")
	assert_eq(str(result.get("ability_id", "")), ABILITY_ID, "ability id")
	var merge: Dictionary = result.get("merge", {})
	assert_true(bool(merge.get("ok", false)), "try_merge called ok")
	assert_eq((merge.get("merges", []) as Array).size(), 0, "no merge with 1 xiyu")
	assert_false(bool(merge.get("pending", true)), "no pending")
	var player = state.get_player("player")
	assert_eq(int(player.gold), 97, "gold 100 - 3")
	assert_true(caster.has_acted_this_turn, "caster action consumed")
	assert_true(caster.action_skill_used_this_turn, "action skill quota consumed")
	assert_eq(player.board_piece_count(), 2, "caster + xiyu count toward board cap")
	var unit = state.find_unit("player_xiyu_1")
	assert_true(unit != null, "summoned unit exists")
	if unit != null:
		assert_eq(str(unit.def_id), "xiyu", "def_id xiyu")
		assert_eq(str(unit.side), "player", "unit side player")
		assert_eq(unit.pos, Vector2i(3, 6), "unit pos")
		assert_eq(int(unit.star), 1, "unit star 1")
		assert_eq(int(unit.rarity), 1, "unit rarity 1")
		assert_eq(unit.max_hp, 7, "1★ xiyu hp 7")
		assert_eq(unit.hp, 7, "full hp")
		assert_eq(unit.atk, 2, "atk 2")
		assert_eq(unit.mov, 2, "mov 2")
		assert_eq(unit.rng, 1, "rng 1")
		assert_true(unit.summoned_this_turn, "summoned this turn")
		assert_true(unit.entered_board_this_turn, "summoning sick")
		assert_true(unit.entry_seq > caster.entry_seq, "entry_seq assigned after caster")
		assert_true(unit.abilities.has("basic_attack"), "basic_attack")
		assert_true(unit.abilities.has("xiyu_yurun"), "xiyu_yurun passive")
	# 召唤失调：同回合不能行动（移动 / 攻击 / 主动技能）。
	var fresh = state.find_unit("player_xiyu_1")
	assert_true(fresh.entered_board_this_turn, "xiyu is summoning sick this turn")
	assert_false(ActionRulesScript.can_act(fresh), "sick xiyu cannot act this turn")
	# 事件恰好 8 字段。
	assert_eq(state.summon_events.size(), 1, "one summon event")
	assert_eq(int(state.summon_seq), 1, "summon seq 1")
	var event: Dictionary = state.summon_events[0]
	assert_eq(event.size(), 8, "event exactly 8 fields")
	for field in SummonUnitRulesScript.EVENT_FIELDS:
		assert_true(event.has(field), "event has field %s" % field)
	assert_eq(str(event.get("type", "")), "summon", "event type summon")
	assert_eq(str(event.get("caster_id", "")), "p_beining", "event caster_id")
	assert_eq(str(event.get("ability_id", "")), ABILITY_ID, "event ability_id")
	assert_eq(str(event.get("unit_id", "")), "player_xiyu_1", "event unit_id")
	assert_eq(str(event.get("def_id", "")), "xiyu", "event def_id")
	assert_eq(int(event.get("star", 0)), 1, "event star 1")
	assert_eq(str(event.get("side", "")), "player", "event side")
	assert_eq(event.get("cell", null), {"col": 3, "row": 6}, "event cell dict {col,row}")
	# 另一只贝宁在 row 7 也成功（最下两行 row 6 / row 7 均可）。
	var caster2 = _add_unit(state, db, "p_beining2", "beining", "player", Vector2i(5, 7))
	var result2: Dictionary = _apply(state, db, "p_beining2")
	assert_true(bool(result2.get("ok", false)), "row 7 friendly zone ok")
	assert_eq(result2.get("cell", null), Vector2i(6, 7), "row 7 right cell")
	assert_eq(int(player.gold), 94, "gold 97 - 3")
	# 2★ / 3★ 贝宁仍召唤 1★ 犀玉。
	for star in [2, 3]:
		var star_state = _state()
		_add_unit(star_state, db, "p_beining_%d" % star, "beining", "player",
			Vector2i(2, 6), star)
		var star_result: Dictionary = _apply(star_state, db, "p_beining_%d" % star)
		assert_true(bool(star_result.get("ok", false)), "%d★ beining can summon" % star)
		assert_eq(int(star_result.get("star", 0)), 1, "%d★ beining summons 1★" % star)
		var summoned = star_state.find_unit(str(star_result.get("unit_id", "")))
		assert_true(summoned != null and int(summoned.star) == 1, "%d★ summon stays 1★" % star)
	# 正好 3 金也可施放（扣到 0）。
	var exact_state = _state()
	exact_state.get_player("player").gold = 3
	_add_unit(exact_state, db, "p_b", "beining", "player", Vector2i(2, 6))
	var exact_result: Dictionary = _apply(exact_state, db, "p_b")
	assert_true(bool(exact_result.get("ok", false)), "exact 3 gold ok")
	assert_eq(int(exact_state.get_player("player").gold), 0, "gold 3 - 3 = 0")
	db.free()


func test_summon_enemy_right_direction() -> void:
	var db = _load_db()
	var state = _state("enemy")
	var caster = _add_unit(state, db, "e_beining", "beining", "enemy", Vector2i(2, 1))
	assert_eq(SummonUnitRulesScript.target_cell_for(caster), Vector2i(1, 1), "enemy right col-1")
	var result: Dictionary = _apply(state, db, "e_beining")
	assert_true(bool(result.get("ok", false)), "enemy summon ok")
	assert_eq(result.get("cell", null), Vector2i(1, 1), "enemy cell col-1 same row")
	assert_eq(str(result.get("side", "")), "enemy", "side enemy")
	assert_eq(int(state.get_player("enemy").gold), 97, "enemy gold -3")
	assert_eq(int(state.get_player("player").gold), 100, "player gold untouched")
	var unit = state.find_unit(str(result.get("unit_id", "")))
	assert_true(unit != null, "enemy xiyu exists")
	if unit != null:
		assert_eq(str(unit.side), "enemy", "unit side enemy")
		assert_eq(unit.pos, Vector2i(1, 1), "enemy unit pos")
		assert_true(unit.entered_board_this_turn, "sick")
	assert_eq(state.summon_events.size(), 1, "enemy event recorded")
	assert_eq(str((state.summon_events[0] as Dictionary).get("side", "")), "enemy", "event side enemy")
	# 敌方 row 0 同样属于友方区域（row 0-1）。
	var state0 = _state("enemy")
	_add_unit(state0, db, "e_b0", "beining", "enemy", Vector2i(2, 0))
	var result0: Dictionary = _apply(state0, db, "e_b0")
	assert_true(bool(result0.get("ok", false)), "enemy row 0 ok")
	assert_eq(result0.get("cell", null), Vector2i(1, 0), "enemy row 0 cell")
	db.free()


func test_summon_once_per_turn_two_casters_and_cross_turn() -> void:
	var db = _load_db()
	var ability = _ability(db)
	var state = _state()
	var caster_a = _add_unit(state, db, "p_a", "beining", "player", Vector2i(1, 6))
	var caster_b = _add_unit(state, db, "p_b", "beining", "player", Vector2i(4, 6))
	var first: Dictionary = _apply(state, db, "p_a")
	assert_true(bool(first.get("ok", false)), "A first cast ok")
	assert_eq(state.board.unit_at(Vector2i(2, 6)), str(first.get("unit_id", "")), "A summons at (2,6)")
	# 同一只同回合再放 → ERR_CANNOT_ACT，零副作用。
	_expect_fail(state, caster_a, ability, db.pieces,
		SummonUnitRulesScript.ERR_CANNOT_ACT, Vector2i(2, 6))
	# 另一只贝宁各自每回合可召唤一次。
	var second: Dictionary = _apply(state, db, "p_b")
	assert_true(bool(second.get("ok", false)), "B cast ok")
	assert_eq(state.board.unit_at(Vector2i(5, 6)), str(second.get("unit_id", "")), "B summons at (5,6)")
	assert_eq(state.get_player("player").gold, 94, "two casts cost 6")
	assert_eq(state.summon_events.size(), 2, "two summon events")
	# 多只犀玉共存。
	assert_ne(state.board.unit_at(Vector2i(2, 6)), "", "first xiyu still on board")
	assert_ne(state.board.unit_at(Vector2i(5, 6)), "", "second xiyu still on board")
	# 跨回合：清理右格后的同一只贝宁可再次召唤。
	var first_unit_id := str(first.get("unit_id", ""))
	var player = state.get_player("player")
	state.board.remove_at(Vector2i(2, 6))
	player.remove_unit(first_unit_id)
	MatchFlowScript.end_turn(state, "player")
	MatchFlowScript.end_turn(state, "enemy")
	assert_eq(state.active_side, "player", "back to player turn")
	assert_false(caster_a.has_acted_this_turn, "A reset next turn")
	var third: Dictionary = _apply(state, db, "p_a")
	assert_true(bool(third.get("ok", false)), "A casts again next turn")
	assert_eq(state.get_player("player").gold, 91, "third cast cost 3")
	assert_eq(state.summon_events.size(), 3, "three events total")
	assert_eq(int(state.summon_seq), 3, "seq == size")
	db.free()


func test_summon_failures_zero_side_effects() -> void:
	var db = _load_db()
	var ability = _ability(db)
	# 不在友方区域：player row 5 / row 4 / 敌方区域。
	var state = _state()
	var b_row5 = _add_unit(state, db, "p_row5", "beining", "player", Vector2i(2, 5))
	_expect_fail(state, b_row5, ability, db.pieces,
		SummonUnitRulesScript.ERR_NOT_IN_FRIENDLY_ZONE, Vector2i(3, 5))
	var b_row4 = _add_unit(state, db, "p_row4", "beining", "player", Vector2i(2, 4))
	_expect_fail(state, b_row4, ability, db.pieces,
		SummonUnitRulesScript.ERR_NOT_IN_FRIENDLY_ZONE, Vector2i(3, 4))
	var b_enemy_zone = _add_unit(state, db, "p_ezone", "beining", "player", Vector2i(2, 2))
	_expect_fail(state, b_enemy_zone, ability, db.pieces,
		SummonUnitRulesScript.ERR_NOT_IN_FRIENDLY_ZONE, Vector2i(3, 2))
	# 右侧格被单位占用。
	var b_unit = _add_unit(state, db, "p_block_unit", "beining", "player", Vector2i(0, 6))
	_add_unit(state, db, "p_blocker", "ink_blade", "player", Vector2i(1, 6))
	_expect_fail(state, b_unit, ability, db.pieces,
		SummonUnitRulesScript.ERR_SUMMON_CELL_BLOCKED, Vector2i(1, 6))
	# 右侧格被地面宝器占用。
	var b_treasure = _add_unit(state, db, "p_block_treasure", "beining", "player", Vector2i(3, 6))
	assert_true(state.board.place_ground_treasure("dinghai_shenzhen", Vector2i(4, 6), []),
		"place ground treasure")
	_expect_fail(state, b_treasure, ability, db.pieces,
		SummonUnitRulesScript.ERR_SUMMON_CELL_BLOCKED, Vector2i(4, 6))
	# 右侧格被墙占用。
	var b_wall = _add_unit(state, db, "p_block_wall", "beining", "player", Vector2i(5, 6))
	assert_true(state.board.place_wall("w_test", "e_owner", "enemy", [Vector2i(6, 6)], 30, 30, true, true),
		"place wall")
	_expect_fail(state, b_wall, ability, db.pieces,
		SummonUnitRulesScript.ERR_SUMMON_CELL_BLOCKED, Vector2i(6, 6))
	# 右侧出界（player col 7）。
	var b_edge = _add_unit(state, db, "p_edge", "beining", "player", Vector2i(7, 6))
	_expect_fail(state, b_edge, ability, db.pieces,
		SummonUnitRulesScript.ERR_SUMMON_CELL_BLOCKED, Vector2i(8, 6))
	# 敌方右侧出界（enemy col 0）。
	var enemy_state = _state("enemy")
	var e_edge = _add_unit(enemy_state, db, "e_edge", "beining", "enemy", Vector2i(0, 1))
	_expect_fail(enemy_state, e_edge, ability, db.pieces,
		SummonUnitRulesScript.ERR_SUMMON_CELL_BLOCKED, Vector2i(-1, 1))
	# 金币不足。
	var gold_state = _state()
	var b_gold = _add_unit(gold_state, db, "p_gold", "beining", "player", Vector2i(2, 6))
	gold_state.get_player("player").gold = 2
	_expect_fail(gold_state, b_gold, ability, db.pieces,
		SummonUnitRulesScript.ERR_NOT_ENOUGH_GOLD, Vector2i(3, 6))
	# 召唤失调 / 已行动 / 定身。
	var act_state = _state()
	var b_sick = _add_unit(act_state, db, "p_sick", "beining", "player", Vector2i(2, 6), 1, true)
	_expect_fail(act_state, b_sick, ability, db.pieces,
		SummonUnitRulesScript.ERR_CANNOT_ACT, Vector2i(3, 6))
	b_sick.entered_board_this_turn = false
	b_sick.summoned_this_turn = false
	b_sick.has_acted_this_turn = true
	_expect_fail(act_state, b_sick, ability, db.pieces,
		SummonUnitRulesScript.ERR_CANNOT_ACT, Vector2i(3, 6))
	b_sick.has_acted_this_turn = false
	b_sick.add_timed_effect("immobilize", "player", 1, {"blocks": ["action_skill"]})
	assert_true(ImmobilizeRulesScript.blocks(b_sick, "action_skill"), "immobilize blocks skill")
	_expect_fail(act_state, b_sick, ability, db.pieces,
		SummonUnitRulesScript.ERR_CANNOT_ACT, Vector2i(3, 6))
	# pending_merge / pending_chest / 非当前方 / 阶段。
	var gate_state = _state()
	var b_gate = _add_unit(gate_state, db, "p_gate", "beining", "player", Vector2i(2, 6))
	var e_cast = _add_unit(gate_state, db, "e_beining", "beining", "enemy", Vector2i(6, 1))
	gate_state.pending_merge = {"side": "player", "piece_id": "ink_blade", "star": 2}
	_expect_fail(gate_state, b_gate, ability, db.pieces,
		SummonUnitRulesScript.ERR_PENDING_MERGE, Vector2i(3, 6))
	gate_state.pending_merge = {}
	gate_state.pending_chest = {"side": "player", "index": 0}
	_expect_fail(gate_state, b_gate, ability, db.pieces,
		SummonUnitRulesScript.ERR_PENDING_CHEST, Vector2i(3, 6))
	gate_state.pending_chest = {}
	_expect_fail(gate_state, e_cast, ability, db.pieces,
		SummonUnitRulesScript.ERR_NOT_YOUR_TURN, Vector2i(5, 1))
	gate_state.phase = "TURN_END"
	_expect_fail(gate_state, b_gate, ability, db.pieces,
		SummonUnitRulesScript.ERR_PHASE, Vector2i(3, 6))
	gate_state.phase = "TURN_ACTIONS"
	gate_state.winner = "player"
	_expect_fail(gate_state, b_gate, ability, db.pieces,
		SummonUnitRulesScript.ERR_PHASE, Vector2i(3, 6))
	# 英雄不能作为施法者（ERR_NO_CASTER）。
	var hero_state = _state()
	var hero = hero_state.get_hero("player")
	_expect_fail(hero_state, hero, ability, db.pieces,
		SummonUnitRulesScript.ERR_NO_CASTER, Vector2i(4, 7))
	# 棋子本体：无该技能 → ERR_NO_EFFECT；非法技能形态 → ERR_NO_EFFECT。
	var shape_state = _state()
	var b_ok = _add_unit(shape_state, db, "p_ok", "beining", "player", Vector2i(2, 6))
	var not_beining = _add_unit(shape_state, db, "p_blade", "ink_blade", "player", Vector2i(6, 6))
	_expect_fail(shape_state, not_beining, ability, db.pieces,
		SummonUnitRulesScript.ERR_NO_EFFECT, Vector2i(7, 6))
	var wrong_type := ability.duplicate(true)
	wrong_type["type"] = "passive"
	_expect_fail(shape_state, b_ok, wrong_type, db.pieces,
		SummonUnitRulesScript.ERR_NO_EFFECT, Vector2i(3, 6))
	var wrong_cost := ability.duplicate(true)
	wrong_cost["action_cost"] = "none"
	_expect_fail(shape_state, b_ok, wrong_cost, db.pieces,
		SummonUnitRulesScript.ERR_NO_EFFECT, Vector2i(3, 6))
	var wrong_placement := ability.duplicate(true)
	(wrong_placement["effects"][0] as Dictionary)["placement"] = "nearest"
	_expect_fail(shape_state, b_ok, wrong_placement, db.pieces,
		SummonUnitRulesScript.ERR_NO_EFFECT, Vector2i(3, 6))
	_expect_fail(shape_state, b_ok, db.get_ability("xiyu_yurun"), db.pieces,
		SummonUnitRulesScript.ERR_NO_EFFECT, Vector2i(3, 6))
	# 施法者不在棋盘（仍在 units 里）→ ERR_NO_CASTER。
	var off_state = _state()
	var b_off = _add_unit(off_state, db, "p_off", "beining", "player", Vector2i(2, 6))
	off_state.board.remove_at(Vector2i(2, 6))
	_expect_fail(off_state, b_off, ability, db.pieces,
		SummonUnitRulesScript.ERR_NO_CASTER, Vector2i(3, 6))
	# 棋盘上限已满（Beining 自己算 1 枚；7 枚满）→ ERR_BOARD_CAP；解锁 1 格后成功。
	var cap_state = _state()
	var cap_caster = _add_unit(cap_state, db, "p_cap_b", "beining", "player", Vector2i(2, 6))
	var cap_cells := [
		Vector2i(0, 3), Vector2i(1, 3), Vector2i(2, 3),
		Vector2i(3, 3), Vector2i(4, 3), Vector2i(5, 3),
	]
	for i in cap_cells.size():
		_add_unit(cap_state, db, "p_filler_%d" % i, "ink_blade", "player", cap_cells[i])
	assert_eq(cap_state.get_player("player").board_piece_count(), 7, "7 ordinary pieces = cap")
	_expect_fail(cap_state, cap_caster, ability, db.pieces,
		SummonUnitRulesScript.ERR_BOARD_CAP, Vector2i(3, 6))
	var player = cap_state.get_player("player")
	player.bench_unlocked_count = 1
	var cap_result: Dictionary = _apply(cap_state, db, "p_cap_b")
	assert_true(bool(cap_result.get("ok", false)), "cap 8 with unlock ok")
	assert_eq(player.board_piece_count(), 8, "board count reaches cap 8")
	db.free()


func test_summon_gold_cost_by_caster_star() -> void:
	var db = _load_db()
	var ability = _ability(db)
	var expected_costs := [3, 2, 1]
	for index in 3:
		var star: int = index + 1
		var cost: int = expected_costs[index]
		var state = _state()
		var caster = _add_unit(state, db, "p_cost_%d" % star, "beining", "player",
			Vector2i(2, 6), star)
		var player = state.get_player("player")
		assert_eq(
			SummonUnitRulesScript.gold_cost_for(ability, star), cost,
			"%d★ gold cost %d" % [star, cost]
		)
		# 金币差 1（1★: 2 / 2★: 1 / 3★: 0）→ ERR_NOT_ENOUGH_GOLD，零副作用。
		player.gold = cost - 1
		_expect_fail(state, caster, ability, db.pieces,
			SummonUnitRulesScript.ERR_NOT_ENOUGH_GOLD, Vector2i(3, 6))
		# 正好费用 → 成功扣到 0、仍召 1★ 犀玉、正常耗行动与记事件。
		player.gold = cost
		var result: Dictionary = _apply(state, db, str(caster.battle_unit_id))
		assert_true(bool(result.get("ok", false)), "%d★ summon ok with %d gold" % [star, cost])
		assert_eq(int(player.gold), 0, "%d★ deducts %d gold" % [star, cost])
		assert_eq(int(result.get("star", 0)), 1, "%d★ beining still summons 1★" % star)
		var unit = state.find_unit(str(result.get("unit_id", "")))
		assert_true(unit != null and int(unit.star) == 1, "%d★ summoned unit star 1" % star)
		assert_true(caster.has_acted_this_turn, "%d★ consumes action" % star)
		assert_eq(state.summon_events.size(), 1, "%d★ exactly one summon event" % star)


func test_summon_gold_cost_after_merge_star_up() -> void:
	var db = _load_db()
	var ability = _ability(db)
	# 3×1★ 贝宁三合 -> 2★：部署后按 2 金收费。
	var state2 = _state()
	var player2 = state2.get_player("player")
	player2.ensure_bench()
	for i in 3:
		player2.set_bench_piece(i, "beining", 1)
	var merged2: Dictionary = MergeRulesScript.try_merge(
		state2, "player", "beining", 1, db.pieces
	)
	assert_true(bool(merged2.get("ok", false)), "1★ x3 -> 2★ beining merge ok")
	var idx2 := int(((merged2.get("merges", []) as Array)[0] as Dictionary).get("index", -1))
	assert_eq(player2.bench_star(idx2), 2, "merged beining star 2 on bench")
	var deployed2: Dictionary = DeploymentRulesScript.deploy_from_bench(
		state2, "player", idx2, Vector2i(2, 6), db.pieces
	)
	assert_true(bool(deployed2.get("ok", false)), "deploy 2★ beining ok")
	var unit2 = state2.find_unit(str(deployed2.get("unit_id", "")))
	assert_true(unit2 != null and int(unit2.star) == 2, "2★ beining on board")
	_ready_caster(unit2)
	player2.gold = 1
	_expect_fail(state2, unit2, ability, db.pieces,
		SummonUnitRulesScript.ERR_NOT_ENOUGH_GOLD, Vector2i(3, 6))
	player2.gold = 2
	var res2: Dictionary = SummonUnitRulesScript.apply(
		state2, str(unit2.battle_unit_id), ability, db.pieces, db.abilities
	)
	assert_true(bool(res2.get("ok", false)), "2★ merged beining summons with 2 gold")
	assert_eq(int(player2.gold), 0, "2★ merged beining deducts 2 gold")
	assert_eq(int(res2.get("star", 0)), 1, "2★ merged beining summons 1★ xiyu")
	# 3×2★ 贝宁三合 -> 3★：部署后按 1 金收费。
	var state3 = _state()
	var player3 = state3.get_player("player")
	player3.ensure_bench()
	for i in 3:
		player3.set_bench_piece(i, "beining", 2)
	var merged3: Dictionary = MergeRulesScript.try_merge(
		state3, "player", "beining", 2, db.pieces
	)
	assert_true(bool(merged3.get("ok", false)), "2★ x3 -> 3★ beining merge ok")
	var idx3 := int(((merged3.get("merges", []) as Array)[0] as Dictionary).get("index", -1))
	assert_eq(player3.bench_star(idx3), 3, "merged beining star 3 on bench")
	var deployed3: Dictionary = DeploymentRulesScript.deploy_from_bench(
		state3, "player", idx3, Vector2i(2, 6), db.pieces
	)
	assert_true(bool(deployed3.get("ok", false)), "deploy 3★ beining ok")
	var unit3 = state3.find_unit(str(deployed3.get("unit_id", "")))
	assert_true(unit3 != null and int(unit3.star) == 3, "3★ beining on board")
	_ready_caster(unit3)
	player3.gold = 0
	_expect_fail(state3, unit3, ability, db.pieces,
		SummonUnitRulesScript.ERR_NOT_ENOUGH_GOLD, Vector2i(3, 6))
	player3.gold = 1
	var res3: Dictionary = SummonUnitRulesScript.apply(
		state3, str(unit3.battle_unit_id), ability, db.pieces, db.abilities
	)
	assert_true(bool(res3.get("ok", false)), "3★ merged beining summons with 1 gold")
	assert_eq(int(player3.gold), 0, "3★ merged beining deducts 1 gold")
	assert_eq(int(res3.get("star", 0)), 1, "3★ merged beining summons 1★ xiyu")


func test_summon_auto_merge_and_no_chest() -> void:
	var db = _load_db()
	var state = _state()
	var player = state.get_player("player")
	_add_unit(state, db, "p_xiyu_a", "xiyu", "player", Vector2i(0, 3))
	_add_unit(state, db, "p_xiyu_b", "xiyu", "player", Vector2i(1, 3))
	_add_unit(state, db, "p_beining", "beining", "player", Vector2i(2, 6))
	player.ensure_bench()
	var result: Dictionary = _apply(state, db, "p_beining")
	assert_true(bool(result.get("ok", false)), "summon ok")
	var summon_id := str(result.get("unit_id", ""))
	var merge: Dictionary = result.get("merge", {})
	assert_true(bool(merge.get("ok", false)), "merge ok")
	assert_eq((merge.get("merges", []) as Array).size(), 1, "one 1★ -> 2★ merge")
	assert_false(bool(merge.get("pending", true)), "bench has room -> no pending")
	assert_false(state.is_pending_merge(), "no pending merge")
	assert_eq(player.bench_piece(4), "xiyu", "merged 2★ placed on bench slot 4")
	assert_eq(player.bench_star(4), 2, "bench star 2")
	assert_eq(state.board.unit_at(Vector2i(0, 3)), "", "first 1★ removed")
	assert_eq(state.board.unit_at(Vector2i(1, 3)), "", "second 1★ removed")
	assert_eq(state.board.unit_at(Vector2i(3, 6)), "", "summoned 1★ merged away")
	assert_eq(state.board.unit_at(Vector2i(2, 6)), "p_beining", "caster stays")
	assert_eq(player.board_piece_count(), 1, "only caster remains on board")
	assert_eq(state.summon_events.size(), 1, "summon event still recorded")
	assert_eq(str((state.summon_events[0] as Dictionary).get("unit_id", "")), summon_id,
		"event unit id matches summoned id")
	assert_eq(state.merge_events.size(), 1, "merge event recorded")
	assert_eq(int(state.merge_seq), 1, "merge seq 1")
	assert_false(state.is_pending_chest(), "summon never opens pending chest")
	for i in player.bench.size():
		assert_false(player.bench_is_chest(i), "no chest on bench slot %d" % i)
	db.free()


func test_summon_auto_merge_pending_when_bench_full() -> void:
	var db = _load_db()
	var state = _state()
	var player = state.get_player("player")
	_add_unit(state, db, "p_xiyu_a", "xiyu", "player", Vector2i(0, 3))
	_add_unit(state, db, "p_xiyu_b", "xiyu", "player", Vector2i(1, 3))
	_add_unit(state, db, "p_beining", "beining", "player", Vector2i(2, 6))
	player.ensure_bench()
	for i in player.bench.size():
		player.set_bench_piece(i, "jade_spirit", 1)
	var result: Dictionary = _apply(state, db, "p_beining")
	assert_true(bool(result.get("ok", false)), "summon ok")
	var merge: Dictionary = result.get("merge", {})
	assert_true(bool(merge.get("ok", false)), "merge ok")
	assert_true(bool(merge.get("pending", false)), "bench full -> pending")
	assert_true(state.is_pending_merge(), "state pending merge")
	assert_eq(state.pending_merge_count(), 1, "pending count 1")
	assert_eq(str(state.pending_merge.get("side", "")), "player", "pending side")
	assert_eq(str(state.pending_merge.get("piece_id", "")), "xiyu", "pending piece xiyu")
	assert_eq(int(state.pending_merge.get("star", 0)), 2, "pending star 2")
	assert_false(state.is_pending_chest(), "no pending chest")
	assert_eq(state.summon_events.size(), 1, "summon event recorded even when pending")
	db.free()


func test_summon_chain_merge_to_three_star_and_max_star() -> void:
	var db = _load_db()
	var state = _state()
	var player = state.get_player("player")
	_add_unit(state, db, "p_xiyu_2a", "xiyu", "player", Vector2i(0, 3), 2)
	_add_unit(state, db, "p_xiyu_2b", "xiyu", "player", Vector2i(1, 3), 2)
	_add_unit(state, db, "p_xiyu_1a", "xiyu", "player", Vector2i(2, 3), 1)
	_add_unit(state, db, "p_xiyu_1b", "xiyu", "player", Vector2i(3, 3), 1)
	_add_unit(state, db, "p_beining", "beining", "player", Vector2i(2, 6))
	player.ensure_bench()
	var result: Dictionary = _apply(state, db, "p_beining")
	assert_true(bool(result.get("ok", false)), "summon ok")
	var merge: Dictionary = result.get("merge", {})
	assert_eq((merge.get("merges", []) as Array).size(), 2, "chained 1★->2★->3★")
	assert_false(state.is_pending_merge(), "chain placed on bench")
	# 1★→2★ 先进 bench slot 4；随即 3×2★ → 3★ 吃掉 slot 4 的 2★ 并落回最早空位 slot 4。
	assert_eq(player.bench_piece(4), "xiyu", "final 3★ lands on first free bench slot 4")
	assert_eq(player.bench_star(4), 3, "3★ star")
	assert_eq(player.bench_piece(5), "", "next bench slot left empty")
	for cell in [Vector2i(0, 3), Vector2i(1, 3), Vector2i(2, 3), Vector2i(3, 3), Vector2i(3, 6)]:
		assert_eq(state.board.unit_at(cell), "", "xiyu removed from %s" % str(cell))
	# 已达 3★：不再合成（最高 3★）。
	var max_result: Dictionary = MergeRulesScript.try_merge(state, "player", "xiyu", 3, db.pieces)
	assert_true(bool(max_result.get("ok", false)), "max star try_merge ok")
	assert_eq((max_result.get("merges", []) as Array).size(), 0, "no merge above 3★")
	db.free()


func test_summon_events_accumulate_and_start_match_resets() -> void:
	var db = _load_db()
	var state = _state()
	_add_unit(state, db, "p_a", "beining", "player", Vector2i(1, 6))
	_add_unit(state, db, "p_b", "beining", "player", Vector2i(4, 6))
	assert_true(bool(_apply(state, db, "p_a").get("ok", false)), "first cast ok")
	assert_true(bool(_apply(state, db, "p_b").get("ok", false)), "second cast ok")
	assert_eq(state.summon_events.size(), 2, "events accumulate")
	assert_eq(int(state.summon_seq), 2, "seq == size")
	for event in state.summon_events:
		assert_eq((event as Dictionary).size(), 8, "every event exactly 8 fields")
		var cell: Dictionary = (event as Dictionary).get("cell", {})
		assert_true(cell.has("col") and cell.has("row"), "cell dict has col/row")
	assert_eq(str((state.summon_events[0] as Dictionary).get("caster_id", "")), "p_a", "event 0 caster")
	assert_eq(str((state.summon_events[1] as Dictionary).get("caster_id", "")), "p_b", "event 1 caster")
	MatchFlowScript.start_match(state)
	assert_eq(state.summon_events, [], "start_match clears summon events")
	assert_eq(int(state.summon_seq), 0, "start_match resets summon seq")
	db.free()


func test_director_use_ability_summon_dispatches_and_emits_merge() -> void:
	var db = _load_db()
	var combat = preload("res://scripts/match/match_director_combat.gd").new()
	var director = CombatDirectorStub.new()
	director.config = db
	director.pieces = db.pieces
	director.abilities = db.abilities
	combat.setup(director)
	# 召唤触发三合：use_ability 分发到 SummonUnitRules.apply，成功即调用 emit_merge_if_any。
	var state = _state()
	director.state = state
	_add_unit(state, db, "p_xiyu_a", "xiyu", "player", Vector2i(0, 3))
	_add_unit(state, db, "p_xiyu_b", "xiyu", "player", Vector2i(1, 3))
	_add_unit(state, db, "p_beining", "beining", "player", Vector2i(2, 6))
	var result: Dictionary = combat.use_ability("p_beining", "beining_huanxi", "")
	assert_true(bool(result.get("ok", false)), "combat dispatches summon ability")
	assert_eq(int(state.merge_seq), 1, "summon triggered a merge")
	assert_eq(director.emit_calls, 1, "emit_merge_if_any called after ok summon")
	# 无三合仍然 ok 且调用 emit（emit_merge_if_any 自身按 merge_seq 幂等）。
	var state2 = _state()
	director.state = state2
	_add_unit(state2, db, "p_b2", "beining", "player", Vector2i(2, 6))
	var result2: Dictionary = combat.use_ability("p_b2", "beining_huanxi", "")
	assert_true(bool(result2.get("ok", false)), "summon without merge ok")
	assert_eq(int(state2.merge_seq), 0, "no merge seq change")
	assert_eq(director.emit_calls, 2, "emit_merge_if_any called on every ok summon")
	# 失败：不调用 emit_merge_if_any、返回错误码。
	var state3 = _state()
	director.state = state3
	_add_unit(state3, db, "p_b3", "beining", "player", Vector2i(2, 5))
	var result3: Dictionary = combat.use_ability("p_b3", "beining_huanxi", "")
	assert_false(bool(result3.get("ok", true)), "out-of-zone cast fails")
	assert_eq(
		str(result3.get("error_code", "")),
		SummonUnitRulesScript.ERR_NOT_IN_FRIENDLY_ZONE, "error code propagated"
	)
	assert_eq(director.emit_calls, 2, "failed cast does not call emit_merge_if_any")
	# 真实 MatchDirector.emit_merge_if_any：merge_seq 前进后发 units_merged 并对齐游标。
	var real_director = preload("res://scripts/match/match_director.gd").new()
	var merged_state = _state()
	_add_unit(merged_state, db, "p_xiyu_a", "xiyu", "player", Vector2i(0, 3))
	_add_unit(merged_state, db, "p_xiyu_b", "xiyu", "player", Vector2i(1, 3))
	_add_unit(merged_state, db, "p_beining", "beining", "player", Vector2i(2, 6))
	real_director.state = merged_state
	real_director._last_merge_seq = int(merged_state.merge_seq)
	var probe = SignalProbe.new()
	real_director.units_merged.connect(probe.on_merged)
	var summon_result: Dictionary = SummonUnitRulesScript.apply(
		merged_state, "p_beining", _ability(db), db.pieces, db.abilities
	)
	assert_true(bool(summon_result.get("ok", false)), "summon ok for signal check")
	assert_eq(int(merged_state.merge_seq), 1, "merge_seq advanced by summon")
	real_director.emit_merge_if_any()
	assert_eq(probe.calls.size(), 1, "units_merged emitted once")
	assert_eq((probe.calls[0] as Array).size(), 1, "signal carries merge events")
	assert_eq(int(real_director._last_merge_seq), 1, "last merge seq aligned")
	real_director.emit_merge_if_any()
	assert_eq(probe.calls.size(), 1, "emit_merge_if_any idempotent")
	real_director.free()
	db.free()


func test_summon_via_qishier_copy_and_revert() -> void:
	var db = _load_db()
	var state = _state()
	var monkey = _add_unit(state, db, "p_monkey", "monkey_king", "player", Vector2i(2, 6))
	var base_snapshot: Dictionary = monkey.snapshot_form()
	var target = _add_unit(state, db, "e_beining", "beining", "enemy", Vector2i(5, 1), 2)
	var copied: Dictionary = target.snapshot_form()
	monkey.apply_form_snapshot(copied)
	assert_true(monkey.abilities.has(ABILITY_ID), "copied beining skill available")
	assert_eq(int(monkey.star), 2, "copied star 2 (still summons 1★)")
	var result: Dictionary = _apply(state, db, "p_monkey")
	assert_true(bool(result.get("ok", false)), "transformed monkey can summon")
	assert_eq(str(result.get("side", "")), "player", "summon belongs to monkey side")
	assert_eq(result.get("cell", null), Vector2i(3, 6), "monkey-side right cell")
	assert_eq(int(result.get("star", 0)), 1, "summoned star 1 even copied 2★")
	assert_eq(
		SummonUnitRulesScript.gold_cost_for(_ability(db), int(monkey.star)), 2,
		"copied 2★ beining skill costs 2 gold"
	)
	assert_eq(int(state.get_player("player").gold), 98, "player pays 2 gold (copied 2★)")
	var unit = state.find_unit(str(result.get("unit_id", "")))
	assert_true(unit != null and str(unit.side) == "player", "xiyu belongs to player")
	# 变回原形：能力恢复（不再拥有 beining_huanxi）。
	monkey.apply_form_snapshot(base_snapshot)
	assert_false(monkey.abilities.has(ABILITY_ID), "reverted monkey loses copied skill")
	_expect_fail(state, monkey, _ability(db), db.pieces,
		SummonUnitRulesScript.ERR_NO_EFFECT, SummonUnitRulesScript.target_cell_for(monkey))
	db.free()
