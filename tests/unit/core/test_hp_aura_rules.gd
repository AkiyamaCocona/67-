extends "res://tests/test_case.gd"

## 犀玉回合结束被动「玉润」friendly_stat_buff 核心规则：
## - 1★：周围 8 邻格友方普通棋子 max_hp/hp/bonuses.hp 各 +1；2★ +2 仍 1C；3★ +3 半径 2C（24 格）；
## - 排除自身 / 英雄 / 敌方 / 备战席 / 死亡(pending_death) / 范围外；满血与受伤目标都 +hp；
## - 不是回血（不回到满血、不走治疗管线）；多只叠加、跨回合永久累加、无封顶；
## - 三合后 bonuses.hp 相加继承；定身 / 隐身 / 护罩 / 已行动 / 召唤失调照常触发；
## - 七十二变复制体按当前形态触发；分身 abilities 为空不触发；法天象地走面板增益；
## - 事件 hp_aura_buff 恰好 10 字段、只在 end_turn 返回列表；
## - MatchFlow.end_turn 顺序：passive → gold_cap → hp_aura → duration。

const MatchStateScript = preload("res://core/model/match_state.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const StarRulesScript = preload("res://core/rules/star_rules.gd")
const MergeRulesScript = preload("res://core/rules/merge_rules.gd")
const DeploymentRulesScript = preload("res://core/rules/deployment_rules.gd")
const HpAuraRulesScript = preload("res://core/rules/hp_aura_rules.gd")
const FatianRulesDataScript := preload("res://core/rules/fatian_rules_data.gd")
const ConfigScript := preload("res://autoload/config_db.gd")

const STAR_SCALING := {"hp": [1.0, 2.0, 4.0], "atk": [1.0, 2.0, 4.0]}
const ABILITY_ID := "xiyu_yurun"


func _hero_def() -> Dictionary:
	return {
		"is_hero": true, "rarity": 0,
		"attack_pattern": "any", "move_pattern": "any",
		"stats": {"hp": 30, "atk": 1, "mov": 1, "rng": 1},
	}


func _ally_def() -> Dictionary:
	return {
		"id": "ally", "rarity": 1, "cost": 3,
		"stats": {"hp": 10, "atk": 2, "mov": 1, "rng": 1},
		"attack_pattern": "any", "move_pattern": "orthogonal",
		"abilities": ["basic_attack"], "traits": [],
		"flags": {"shop_eligible": true},
	}


func _clone_def() -> Dictionary:
	return {
		"id": "clone", "rarity": 1, "cost": 0,
		"stats": {"hp": 1, "atk": 1, "mov": 1, "rng": 1},
		"attack_pattern": "any", "move_pattern": "orthogonal",
		"abilities": [], "traits": [],
		"flags": {"summon_only": true},
	}


func _load_db():
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	return db


func _setup_state(state, first_side := "player") -> bool:
	return state.setup(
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


func _state():
	var state = MatchStateScript.new()
	assert_true(_setup_state(state), "state setup")
	MatchFlowScript.start_match(state)
	return state


func _add_unit(state, db, unit_id: String, piece_id: String, side: String,
		pos: Vector2i, star := 1, def_override: Dictionary = {}):
	var piece: Dictionary = def_override if not def_override.is_empty() else db.get_piece(piece_id)
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, piece_id, piece, side, pos, star)
	StarRulesScript.apply_to_unit(unit, piece, state.star_scaling)
	assert_true(state.board.place(unit_id, pos), "place %s at %s" % [unit_id, str(pos)])
	state.get_player(side).add_unit(unit)
	unit.entry_seq = state.next_entry_seq()
	return unit


func _assert_aura_event(event: Dictionary, source_id: String, target_id: String,
		star: int, amount: int) -> void:
	assert_eq(event.size(), 10, "hp_aura_buff exactly 10 fields")
	for field in HpAuraRulesScript.EVENT_FIELDS:
		assert_true(event.has(field), "event has field %s" % field)
	assert_eq(str(event.get("type", "")), "hp_aura_buff", "event type")
	assert_eq(str(event.get("side", "")), "player", "event side")
	assert_eq(str(event.get("source_id", "")), source_id, "event source_id")
	assert_eq(str(event.get("ability_id", "")), ABILITY_ID, "event ability_id")
	assert_eq(int(event.get("star", 0)), star, "event star")
	assert_eq(int(event.get("amount", 0)), amount, "event amount")
	assert_eq(str(event.get("target_id", "")), target_id, "event target_id")


func test_hp_aura_helpers() -> void:
	var db = _load_db()
	var ability: Dictionary = db.get_ability(ABILITY_ID)
	assert_true(HpAuraRulesScript.is_hp_aura_passive(ability), "xiyu_yurun is hp aura passive")
	var effect: Dictionary = HpAuraRulesScript.effect_for(ability)
	assert_false(effect.is_empty(), "effect_for finds friendly_stat_buff")
	for star in [1, 2, 3]:
		assert_eq(HpAuraRulesScript.amount_for(star, effect), star, "amount %d★" % star)
		assert_eq(
			HpAuraRulesScript.radius_for(star, "chebyshev", effect),
			1 if star < 3 else 2, "radius %d★" % star
		)
	assert_eq(HpAuraRulesScript.amount_for(0, effect), 1, "star clamped to 1")
	assert_eq(HpAuraRulesScript.amount_for(9, effect), 3, "star clamped to 3")
	assert_eq(HpAuraRulesScript.radius_for(3, "manhattan", effect), 0, "unsupported pattern -> 0")
	assert_eq(HpAuraRulesScript.amount_for(1, {}), 0, "missing map -> 0")
	assert_false(HpAuraRulesScript.is_hp_aura_passive({}), "empty rejected")
	assert_false(
		HpAuraRulesScript.is_hp_aura_passive({"type": "active", "effects": [
			{"type": "friendly_stat_buff"}
		]}), "active rejected"
	)
	assert_false(
		HpAuraRulesScript.is_hp_aura_passive({"type": "passive", "effects": [
			{"type": "gold_cap_bonus"}
		]}), "other passive rejected"
	)
	assert_eq(HpAuraRulesScript.EVENT_FIELDS.size(), 10, "event field contract 10")
	db.free()


func test_xiyu_1_star_buffs_adjacent_friendly_normal_only() -> void:
	var db = _load_db()
	var state = _state()
	var src = _add_unit(state, db, "src", "xiyu", "player", Vector2i(3, 6), 1)
	var ally_a = _add_unit(state, db, "ally_a", "ally", "player", Vector2i(2, 5), 1, _ally_def())
	var ally_b = _add_unit(state, db, "ally_b", "ally", "player", Vector2i(4, 6), 1, _ally_def())
	var ally_c = _add_unit(state, db, "ally_c", "ally", "player", Vector2i(2, 7), 1, _ally_def())
	var ally_out_row = _add_unit(state, db, "ally_out_row", "ally", "player",
		Vector2i(5, 6), 1, _ally_def())
	var ally_out_diag = _add_unit(state, db, "ally_out_diag", "ally", "player",
		Vector2i(5, 7), 1, _ally_def())
	var enemy_near = _add_unit(state, db, "enemy_near", "ally", "enemy",
		Vector2i(4, 5), 1, _ally_def())
	var dead = _add_unit(state, db, "dead", "ally", "player", Vector2i(3, 7), 1, _ally_def())
	dead.hp = 0
	dead.pending_death = true
	ally_a.hp = 7  # damaged: 10 max, 7 current
	state.get_player("player").ensure_bench()
	state.get_player("player").set_bench_piece(0, "xiyu", 1)
	var events: Array = HpAuraRulesScript.resolve_turn_end(state, "player", db.abilities)
	assert_eq(events.size(), 3, "only three adjacent friendly normal pieces buffed")
	# 受伤目标：hp / max_hp / bonuses 同步 +1，不回到满血（不是治疗）。
	assert_eq(ally_a.max_hp, 11, "ally_a max_hp 10+1")
	assert_eq(ally_a.hp, 8, "ally_a hp 7+1 (still damaged, not healed to full)")
	assert_eq(int(ally_a.bonuses.get("hp", 0)), 1, "ally_a bonuses.hp 1")
	assert_eq(ally_b.max_hp, 11, "ally_b (orth) max_hp 11")
	assert_eq(ally_b.hp, 11, "ally_b full target also +hp")
	assert_eq(int(ally_b.bonuses.get("hp", 0)), 1, "ally_b bonuses.hp 1")
	assert_eq(ally_c.max_hp, 11, "ally_c (diag) max_hp 11")
	assert_eq(ally_c.hp, 11, "ally_c hp 11")
	assert_eq(int(ally_c.bonuses.get("hp", 0)), 1, "ally_c bonuses.hp 1")
	# 范围外 / 敌方 / 自身 / 英雄 / 死亡 / 备战席不受影响。
	assert_eq(ally_out_row.max_hp, 10, "cheb 2 ally unaffected at 1★")
	assert_eq(ally_out_row.hp, 10, "cheb 2 ally hp unchanged")
	assert_true(ally_out_row.bonuses.is_empty(), "no bonuses outside radius")
	assert_eq(ally_out_diag.max_hp, 10, "diag cheb 2 ally unaffected at 1★")
	assert_eq(enemy_near.max_hp, 10, "enemy unaffected")
	assert_true(enemy_near.bonuses.is_empty(), "enemy no bonuses")
	assert_eq(src.max_hp, 7, "self excluded")
	assert_true(src.bonuses.is_empty(), "self no bonuses")
	var hero = state.get_hero("player")
	assert_eq(hero.max_hp, 30, "hero unaffected")
	assert_true(hero.bonuses.is_empty(), "hero no bonuses")
	assert_eq(dead.max_hp, 10, "dead / pending_death target unaffected")
	assert_true(dead.bonuses.is_empty(), "dead no bonuses")
	assert_true(state.get_player("player").bench_bonuses(0).is_empty(), "bench piece unaffected")
	# 事件逐个校验（3 个目标，按 entry_seq 顺序：ally_a / ally_b / ally_c）。
	_assert_aura_event(events[0], "src", "ally_a", 1, 1)
	assert_eq(int((events[0] as Dictionary).get("target_hp", 0)), 8, "event 0 target_hp post-buff")
	assert_eq(int((events[0] as Dictionary).get("target_max_hp", 0)), 11, "event 0 target_max_hp")
	assert_eq((events[0] as Dictionary).get("cell", null), {"col": 2, "row": 5}, "event 0 cell")
	_assert_aura_event(events[1], "src", "ally_b", 1, 1)
	assert_eq((events[1] as Dictionary).get("cell", null), {"col": 4, "row": 6}, "event 1 cell")
	_assert_aura_event(events[2], "src", "ally_c", 1, 1)
	db.free()


func test_xiyu_2_star_and_3_star_radius_and_amount() -> void:
	var db = _load_db()
	# 2★：+2、仍只 8 邻格（1C）。
	var state2 = _state()
	_add_unit(state2, db, "src2", "xiyu", "player", Vector2i(3, 6), 2)
	var in2 = _add_unit(state2, db, "in2", "ally", "player", Vector2i(4, 6), 1, _ally_def())
	var out2 = _add_unit(state2, db, "out2", "ally", "player", Vector2i(5, 6), 1, _ally_def())
	var events2: Array = HpAuraRulesScript.resolve_turn_end(state2, "player", db.abilities)
	assert_eq(events2.size(), 1, "2★ only cheb 1 target")
	assert_eq(in2.max_hp, 12, "2★ +2 max_hp")
	assert_eq(in2.hp, 12, "2★ +2 hp")
	assert_eq(int(in2.bonuses.get("hp", 0)), 2, "2★ +2 bonuses")
	assert_eq(out2.max_hp, 10, "cheb 2 still unaffected at 2★")
	_assert_aura_event(events2[0], "src2", "in2", 2, 2)
	# 3★：+3、半径 2C（24 格）；(2,0) 受 / (3,0) 不受 / (2,2) 受 / (0,-2) 受。
	var state3 = _state()
	_add_unit(state3, db, "src3", "xiyu", "player", Vector2i(3, 3), 3)
	var t_a = _add_unit(state3, db, "t_a", "ally", "player", Vector2i(5, 3), 1, _ally_def())
	var t_out = _add_unit(state3, db, "t_out", "ally", "player", Vector2i(6, 3), 1, _ally_def())
	var t_diag = _add_unit(state3, db, "t_diag", "ally", "player", Vector2i(5, 5), 1, _ally_def())
	var t_up = _add_unit(state3, db, "t_up", "ally", "player", Vector2i(3, 1), 1, _ally_def())
	var t_far = _add_unit(state3, db, "t_far", "ally", "player", Vector2i(0, 3), 1, _ally_def())
	var events3: Array = HpAuraRulesScript.resolve_turn_end(state3, "player", db.abilities)
	assert_eq(events3.size(), 3, "3★ radius 2 chebyshev hits three targets")
	for unit in [t_a, t_diag, t_up]:
		assert_eq(unit.max_hp, 13, "3★ +3 max_hp")
		assert_eq(unit.hp, 13, "3★ +3 hp")
		assert_eq(int(unit.bonuses.get("hp", 0)), 3, "3★ +3 bonuses")
	assert_eq(t_out.max_hp, 10, "(3,0) outside 2C")
	assert_eq(t_far.max_hp, 10, "(-3,0) outside 2C")
	_assert_aura_event(events3[0], "src3", "t_a", 3, 3)
	db.free()


func test_hp_aura_excludes_hero_self_bench_and_dead() -> void:
	var db = _load_db()
	var state = _state()
	# 源 (1,6)：与己方英雄 (0,7) 切比雪夫邻接，用于验证英雄不受影响。
	_add_unit(state, db, "src", "xiyu", "player", Vector2i(1, 6), 1)
	var ally = _add_unit(state, db, "ally", "ally", "player", Vector2i(2, 6), 1, _ally_def())
	var enemy = _add_unit(state, db, "enemy", "ally", "enemy", Vector2i(0, 6), 1, _ally_def())
	var dead_a = _add_unit(state, db, "dead_a", "ally", "player", Vector2i(1, 5), 1, _ally_def())
	dead_a.hp = 0
	dead_a.pending_death = true
	var dead_b = _add_unit(state, db, "dead_b", "ally", "player", Vector2i(2, 7), 1, _ally_def())
	dead_b.alive = false
	state.get_player("player").ensure_bench()
	state.get_player("player").set_bench_piece(0, "xiyu", 1)
	var hero = state.get_hero("player")
	var events: Array = HpAuraRulesScript.resolve_turn_end(state, "player", db.abilities)
	assert_eq(events.size(), 1, "only ally buffed")
	assert_eq(str((events[0] as Dictionary).get("target_id", "")), "ally", "event target ally")
	assert_eq(ally.max_hp, 11, "ally buffed")
	assert_eq(hero.max_hp, 30, "hero excluded even in range")
	assert_true(hero.bonuses.is_empty(), "hero no bonus")
	assert_eq(enemy.max_hp, 10, "enemy excluded")
	assert_eq(dead_a.max_hp, 10, "pending_death excluded")
	assert_eq(dead_b.max_hp, 10, "dead excluded")
	assert_eq(state.get_player("player").bench_bonuses(0), {}, "bench excluded")
	db.free()


func test_hp_aura_stacks_multiple_turns_and_no_cap() -> void:
	var db = _load_db()
	var state = _state()
	_add_unit(state, db, "src1", "xiyu", "player", Vector2i(2, 6), 1)
	_add_unit(state, db, "src2", "xiyu", "player", Vector2i(4, 6), 1)
	var ally = _add_unit(state, db, "ally", "ally", "player", Vector2i(3, 6), 1, _ally_def())
	var events: Array = HpAuraRulesScript.resolve_turn_end(state, "player", db.abilities)
	assert_eq(events.size(), 2, "two xiyu each trigger once")
	assert_eq(str((events[0] as Dictionary).get("source_id", "")), "src1", "source order entry_seq")
	assert_eq(int((events[0] as Dictionary).get("target_max_hp", 0)), 11, "first reads 11")
	assert_eq(str((events[1] as Dictionary).get("source_id", "")), "src2", "second source")
	assert_eq(int((events[1] as Dictionary).get("target_max_hp", 0)), 12,
		"second reads cumulative 12")
	assert_eq(ally.max_hp, 12, "ally +2 in one turn")
	assert_eq(ally.hp, 12, "ally hp 12")
	assert_eq(int(ally.bonuses.get("hp", 0)), 2, "ally bonuses 2")
	# 再 2 个回合：共 3 次结算 → +6。
	HpAuraRulesScript.resolve_turn_end(state, "player", db.abilities)
	HpAuraRulesScript.resolve_turn_end(state, "player", db.abilities)
	assert_eq(ally.max_hp, 16, "two sources x 3 turns = +6")
	assert_eq(ally.hp, 16, "hp linear +6")
	assert_eq(int(ally.bonuses.get("hp", 0)), 6, "bonuses.hp 6")
	# 无封顶：单只犀玉 + 目标跨 105 回合永久累加（超过 99 / 100 不钳制）。
	var long_state = _state()
	_add_unit(long_state, db, "src_long", "xiyu", "player", Vector2i(3, 6), 1)
	var target = _add_unit(long_state, db, "ally_long", "ally", "player", Vector2i(4, 6), 1,
		_ally_def())
	for i in 105:
		HpAuraRulesScript.resolve_turn_end(long_state, "player", db.abilities)
	assert_eq(target.max_hp, 115, "unbounded: 10 + 105 = 115")
	assert_eq(target.hp, 115, "unbounded hp 115")
	assert_eq(int(target.bonuses.get("hp", 0)), 105, "unbounded bonuses.hp 105")
	db.free()


func test_hp_aura_damaged_target_not_healed_and_merge_inheritance() -> void:
	var db = _load_db()
	var state = _state()
	_add_unit(state, db, "src", "xiyu", "player", Vector2i(3, 6), 2)
	var ally_a = _add_unit(state, db, "ally_a", "ally", "player", Vector2i(2, 5), 1, _ally_def())
	var ally_b = _add_unit(state, db, "ally_b", "ally", "player", Vector2i(4, 5), 1, _ally_def())
	var ally_c = _add_unit(state, db, "ally_c", "ally", "player", Vector2i(2, 7), 1, _ally_def())
	ally_a.hp = 4  # heavily damaged (max 10)
	HpAuraRulesScript.resolve_turn_end(state, "player", db.abilities)
	assert_eq(ally_a.max_hp, 12, "2★ buff: max 10+2")
	assert_eq(ally_a.hp, 6, "hp 4+2 (not full heal 12)")
	assert_false(ally_a.pending_death, "no pending_death triggered")
	# 三合继承：三枚 1★ 各带 bonuses.hp 2 → 2★ 合体 bonuses.hp 6、面板 20+6=26。
	var pieces := {"ally": _ally_def()}
	var merged: Dictionary = MergeRulesScript.try_merge(state, "player", "ally", 1, pieces)
	assert_true(bool(merged.get("ok", false)), "ally merge ok")
	var player = state.get_player("player")
	assert_eq(player.bench_piece(4), "ally", "merged 2★ on bench")
	assert_eq(player.bench_star(4), 2, "merged star 2")
	assert_eq(int(player.bench_bonuses(4).get("hp", 0)), 6, "bonuses hp summed 2+2+2")
	var deployed: Dictionary = DeploymentRulesScript.deploy_from_bench(
		state, "player", 4, Vector2i(1, 6), pieces
	)
	assert_true(bool(deployed.get("ok", false)), "deploy merged ally")
	var merged_unit = state.find_unit(str(deployed.get("unit_id", "")))
	assert_true(merged_unit != null, "merged ally on board")
	if merged_unit != null:
		assert_eq(merged_unit.max_hp, 26, "2★ base 20 + bonuses 6 = 26")
		assert_eq(merged_unit.hp, 26, "full hp 26")
		assert_eq(int(merged_unit.bonuses.get("hp", 0)), 6, "keeps bonuses")
	# ally_a 已被吃掉；ally_b/c 仍带 bonuses 2。
	assert_true(ally_b.max_hp == 12 and ally_c.max_hp == 12, "benched merge only took three copies")
	db.free()


func test_hp_aura_turn_end_order_with_gold_cap_and_duration() -> void:
	var db = _load_db()
	var state = _state()
	_add_unit(state, db, "src", "xiyu", "player", Vector2i(3, 6), 1)
	var ally = _add_unit(state, db, "ally", "ally", "player", Vector2i(4, 6), 1, _ally_def())
	var involution: Array[String] = ["basic_attack", "involution"]
	ally.abilities = involution
	ally.add_timed_effect("stealth", "enemy", 1)
	var kidney = _add_unit(state, db, "kidney", "shen_wang", "player", Vector2i(2, 6), 1)
	kidney.atk = 6
	var economy := {
		"mode": "fixed_reset", "grant_per_turn": 100, "reset_on_turn_start": true,
	}
	MatchFlowScript.start_match(state, economy, db.abilities)
	assert_eq(state.get_player("player").gold, 100, "turn start grant 100")
	var result: Dictionary = MatchFlowScript.end_turn(state, "player", economy, {}, db.abilities)
	assert_true(bool(result.get("ok", false)), "end_turn ok")
	var types: Array = []
	for event in result.get("events", []):
		types.append(str((event as Dictionary).get("type", "")))
	var turn_end_idx := types.find("turn_end")
	var passive_idx := types.find("passive_triggered")
	var gold_cap_idx := types.find("gold_cap_bonus")
	var hp_aura_idx := types.find("hp_aura_buff")
	var duration_idx := types.find("stealth_expired")
	assert_true(turn_end_idx >= 0, "turn_end present")
	assert_true(passive_idx > turn_end_idx, "passive after turn_end")
	assert_true(gold_cap_idx > passive_idx, "gold_cap after passive")
	assert_true(hp_aura_idx > gold_cap_idx, "hp_aura after gold_cap")
	assert_true(duration_idx > hp_aura_idx, "duration after hp_aura")
	var hp_event: Dictionary = result.events[hp_aura_idx]
	assert_eq(str(hp_event.get("source_id", "")), "src", "hp aura source")
	assert_eq(int(hp_event.get("amount", 0)), 1, "hp aura amount 1")
	# involution 先 +1/+1，aura 再 +1/+1：10 + 1 + 1 = 12。
	assert_eq(ally.max_hp, 12, "ally max_hp 12 after involution + aura")
	assert_eq(int(ally.bonuses.get("hp", 0)), 2, "ally bonuses hp 2")
	assert_eq(int(hp_event.get("target_max_hp", 0)), 12, "event reports cumulative max_hp 12")
	assert_eq(state.get_player("player").gold_cap_bonus, 1, "kidney gold cap bonus still applies")
	db.free()


func test_hp_aura_statuses_transform_clone_and_rebuild() -> void:
	var db = _load_db()
	# 召唤失调 / 已行动 / 定身 / 隐身 / 护罩内均照常触发。
	var state = _state()
	var src = _add_unit(state, db, "src", "xiyu", "player", Vector2i(3, 6), 1)
	src.entered_board_this_turn = true
	src.summoned_this_turn = true
	src.has_acted_this_turn = true
	src.add_timed_effect("immobilize", "player", 1, {"blocks": ["move", "attack", "action_skill"]})
	src.add_timed_effect("stealth", "player", 3)
	src.add_timed_effect("protection_shield", "player", 5, {
		"caster_id": "other", "caster_side": "player", "target_id": "src",
		"cell": src.pos, "max_turns": 5,
	})
	var ally = _add_unit(state, db, "ally", "ally", "player", Vector2i(4, 6), 1, _ally_def())
	var events: Array = HpAuraRulesScript.resolve_turn_end(state, "player", db.abilities)
	assert_eq(events.size(), 1, "xiyu with statuses still triggers")
	assert_eq(ally.max_hp, 11, "ally buffed by sick/controlled xiyu")
	# 七十二变复制体按当前形态（复制到的星级与能力）触发。
	var copy_state = _state()
	var monkey = _add_unit(copy_state, db, "p_monkey", "monkey_king", "player", Vector2i(3, 6), 1)
	var target = _add_unit(copy_state, db, "e_xiyu", "xiyu", "enemy", Vector2i(5, 0), 2)
	monkey.apply_form_snapshot(target.snapshot_form())
	assert_true(monkey.abilities.has(ABILITY_ID), "monkey copies yurun")
	var copy_ally = _add_unit(copy_state, db, "ally2", "ally", "player",
		Vector2i(4, 6), 1, _ally_def())
	var copy_events: Array = HpAuraRulesScript.resolve_turn_end(
		copy_state, "player", db.abilities
	)
	assert_eq(copy_events.size(), 1, "transform copy triggers in monkey's side")
	assert_eq(str((copy_events[0] as Dictionary).get("source_id", "")), "p_monkey", "copy source id")
	assert_eq(int((copy_events[0] as Dictionary).get("star", 0)), 2, "copy uses copied star 2")
	assert_eq(copy_ally.max_hp, 12, "copied 2★ aura +2")
	# 身外化身分身 abilities 为空：不触发。
	var clone_state = _state()
	_add_unit(clone_state, db, "clone", "clone", "player", Vector2i(3, 6), 1, _clone_def())
	var clone_ally = _add_unit(clone_state, db, "ally3", "ally", "player",
		Vector2i(4, 6), 1, _ally_def())
	var clone_events: Array = HpAuraRulesScript.resolve_turn_end(
		clone_state, "player", db.abilities
	)
	assert_eq(clone_events.size(), 0, "clone with empty abilities does not trigger")
	assert_eq(clone_ally.max_hp, 10, "clone ally unchanged")
	# 重建 / 重赛（setup 重来）不受旧 buff 影响。
	var rebuilt = MatchStateScript.new()
	assert_true(_setup_state(rebuilt), "rebuild state setup")
	MatchFlowScript.start_match(rebuilt)
	assert_eq(rebuilt.get_hero("player").max_hp, 30, "fresh hero base hp 30")
	assert_eq(rebuilt.get_player("player").board_piece_count(), 0, "no leftover units")
	var rebuilt_events: Array = HpAuraRulesScript.resolve_turn_end(
		rebuilt, "player", db.abilities
	)
	assert_eq(rebuilt_events.size(), 0, "no aura residual after rebuild")
	db.free()


func test_hp_aura_fatian_target_uses_panel_bonus() -> void:
	var db = _load_db()
	var state = _state()
	_add_unit(state, db, "src", "xiyu", "player", Vector2i(2, 6), 1)
	var target = _add_unit(state, db, "ally_fatian", "ally", "player", Vector2i(3, 6), 1, _ally_def())
	FatianRulesDataScript.activate(target, {"amplifier": 5})
	assert_eq(target.max_hp, 50, "fatian panel 10x5")
	var events: Array = HpAuraRulesScript.resolve_turn_end(state, "player", db.abilities)
	assert_eq(events.size(), 1, "fatian ally buffed")
	assert_eq(int(target.bonuses.get("hp", 0)), 1, "bonuses.hp +1 underlying")
	assert_eq(int(FatianRulesDataScript.form_of(target).get("base_max_hp", 0)), 11,
		"fatian base_max_hp 10+1")
	assert_eq(target.max_hp, 55, "fatian panel (10+1)x5 = 55")
	assert_eq(target.hp, 55, "fatian hp 55")
	assert_eq(int((events[0] as Dictionary).get("target_max_hp", 0)), 55, "event reports panel 55")
	db.free()
