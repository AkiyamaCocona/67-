extends "res://tests/test_case.gd"

## 猴哥 3★ 强化「身外化身」（2026-12-20，docs/decisions/0042）：
## 数据 / 几何 / 前提 / 取半取整 / RNG 确定性 / 自动前进 / 自动攻击管线 /
## 击杀英雄 / 死亡与消散 / 与三头六臂·七十二变·法天象地·护罩·定身的交互。

const MatchStateScript = preload("res://core/model/match_state.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const StarRulesScript = preload("res://core/rules/star_rules.gd")
const ShenwaiRulesScript = preload("res://core/rules/shenwai_rules.gd")
const DataScript = preload("res://core/rules/shenwai_rules_data.gd")
const ActionRulesScript = preload("res://core/rules/action_rules.gd")
const ImmobilizeRulesScript = preload("res://core/rules/immobilize_rules.gd")
const ProtectionShieldRulesScript = preload("res://core/rules/protection_shield_rules.gd")
const StealthRulesScript = preload("res://core/rules/stealth_rules.gd")
const KeywordRulesScript = preload("res://core/rules/keyword_rules.gd")
const QishierRulesScript = preload("res://core/rules/qishier_rules.gd")
const FatianRulesScript = preload("res://core/rules/fatian_rules.gd")
const FatianRulesDataScript = preload("res://core/rules/fatian_rules_data.gd")
const BattleRNGScript = preload("res://core/rng/battle_rng.gd")
const UnitDamageScript = preload("res://core/rules/unit_damage.gd")
const SellRulesScript = preload("res://core/rules/sell_rules.gd")
const MergeRulesScript = preload("res://core/rules/merge_rules.gd")

const ENHANCEMENT_ID := "monkey_enhance_shenwaihuashen"
const CLOUD_ID := "monkey_somersault_cloud"
const QISHIER_ID := "monkey_enhance_qishier"
const DINGSHEN_ID := "monkey_enhance_dingshen"
const HUADI_ID := "monkey_enhance_huadi"
const HAOMAO := "monkey_enhance_haomao"


# --- 数据 / 夹具 ---

func _hero_def() -> Dictionary:
	return {
		"is_hero": true, "rarity": 0,
		"attack_pattern": "any", "move_pattern": "any",
		"stats": {"hp": 30, "atk": 1, "mov": 1, "rng": 1},
	}


func _monkey_def(atk := 5, hp := 9) -> Dictionary:
	return {
		"id": "monkey_king", "is_hero": false, "rarity": 1, "cost": 3,
		"attack_pattern": "forward_arc", "move_pattern": "airwalk",
		"tags": ["monkey"], "traits": ["first_strike"],
		"abilities": ["basic_attack", CLOUD_ID],
		"stats": {"hp": hp, "atk": atk, "mov": 2, "rng": 1},
		"flags": {"shop_eligible": true, "sellable": true, "benchable": true, "copyable": true},
	}


func _clone_def() -> Dictionary:
	return {
		"id": "monkey_king_clone", "is_hero": false, "rarity": 1, "cost": 0,
		"attack_pattern": "any", "move_pattern": "orthogonal",
		"tags": [], "traits": [], "abilities": [],
		"stats": {"hp": 1, "atk": 1, "mov": 1, "rng": 2},
		"flags": {
			"shop_eligible": false, "sellable": false, "benchable": false,
			"summon_only": true, "copyable": false,
		},
	}


func _blade_def() -> Dictionary:
	return {
		"id": "ink_blade", "is_hero": false, "rarity": 1, "cost": 3,
		"attack_pattern": "any", "move_pattern": "orthogonal",
		"abilities": ["basic_attack"],
		"stats": {"hp": 10, "atk": 2, "mov": 2, "rng": 1},
		"flags": {"shop_eligible": true, "sellable": true, "benchable": true},
	}


func _pieces() -> Dictionary:
	return {
		"monkey_king": _monkey_def(),
		"monkey_king_clone": _clone_def(),
		"ink_blade": _blade_def(),
	}


func _ability() -> Dictionary:
	return {
		"id": ENHANCEMENT_ID,
		"type": "enhancement",
		"gold_cost": 5,
		"action_cost": "action",
		"target": {"selector": "self"},
		"effects": [{
			"type": "shenwai_clones",
			"clone_def_id": "monkey_king_clone",
			"enemy_threshold": 4,
			"count_radius": 2,
			"summon_radius": 1,
			"max_clones": 4,
			"hp_divisor": 2,
			"atk_divisor": 2,
			"rounding": "ceil",
			"once_per_turn": true,
			"one_batch_per_side": true,
			"forbid_fatian": true,
			"forward_step_by_side": {"player": -1, "enemy": 1},
			"move_blocked_by": ["bounds", "occupied", "ground_treasure", "protection_shield"],
			"honor_taunt": true,
		}],
	}


func _abilities() -> Dictionary:
	return {ENHANCEMENT_ID: _ability()}


func _economy() -> Dictionary:
	return {"mode": "fixed_reset", "grant_per_turn": 100, "reset_on_turn_start": true}


func _state():
	var state = MatchStateScript.new()
	var ok: bool = state.setup(
		{
			"first_side": "player", "max_rounds": 30,
			"heroes": {"player": "h_p", "enemy": "h_e"},
			"star_scaling": {"hp": [1.0, 2.0, 4.0], "atk": [1.0, 2.0, 4.0]},
		},
		{"h_p": _hero_def(), "h_e": _hero_def()},
		{
			"cols": 8, "rows": 8,
			"deployment": {"player": {"rows": [6, 7]}, "enemy": {"rows": [0, 1]}},
			"hero_start": {"player": {"col": 0, "row": 7}, "enemy": {"col": 7, "row": 0}},
		}
	)
	assert_true(ok, "state setup")
	MatchFlowScript.start_match(state, _economy(), _abilities())
	state.get_player("player").ensure_bench()
	state.get_player("enemy").ensure_bench()
	return state


func _add_unit(state, side: String, unit_id: String, def: Dictionary, pos: Vector2i, star := 1):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, str(def.get("id", "")), def, side, pos, star)
	unit.entry_seq = state.next_entry_seq()
	if str(def.get("id", "")) != "":
		StarRulesScript.apply_to_unit(unit, def, state.star_scaling)
	state.get_player(side).add_unit(unit)
	assert_true(state.board.place(unit_id, pos), "place %s" % unit_id)
	return unit


func _monkey(state, pos := Vector2i(3, 6), side := "player", unit_id := "p_monkey", atk := 5, hp := 9):
	var def := _monkey_def(atk, hp)
	var unit = _add_unit(state, side, unit_id, def, pos)
	unit.set_enhancements([ENHANCEMENT_ID])
	return unit


func _enemies(state, count := 4, side := "enemy") -> Array:
	# 全部落在猴哥 (3,6) 的 5×5 内、8 格外圈之外。
	var cells := [
		Vector2i(1, 5), Vector2i(3, 4), Vector2i(5, 5),
		Vector2i(1, 6), Vector2i(5, 6), Vector2i(1, 7),
	]
	var result: Array = []
	for i in range(mini(count, cells.size())):
		result.append(_add_unit(state, side, "e_blade_%d" % i, _blade_def(), cells[i]))
	return result


func _cast(state, monkey, rng = null) -> Dictionary:
	return ShenwaiRulesScript.apply(state, monkey.battle_unit_id, _ability(), rng, _pieces())


# ---------------------------------------------------------------------------
# 数据 / 几何 / 取半取整
# ---------------------------------------------------------------------------

func test_data_leaf_reads_effect_and_halving() -> void:
	var ability := _ability()
	assert_true(DataScript.is_shenwai_ability(ability), "shenwai effect present")
	assert_true(ShenwaiRulesScript.is_shenwai_ability(ability), "rules delegates data leaf")
	var effect := DataScript.clone_effect(ability)
	assert_eq(DataScript.enemy_threshold(effect), 4, "threshold 4")
	assert_eq(DataScript.count_radius(effect), 2, "count radius 2 -> 5x5/25")
	assert_eq(DataScript.summon_radius(effect), 1, "summon radius 1 -> 8 cells")
	assert_eq(DataScript.max_clones(effect), 4, "at most four clones")
	assert_eq(DataScript.square_cells(Vector2i.ZERO, 2).size(), 25, "25 cells")
	assert_eq(DataScript.ring_cells(Vector2i.ZERO, 1).size(), 8, "8 ring cells")
	assert_eq(DataScript.halve(5, effect, "atk_divisor"), 3, "ceil(5/2)=3")
	assert_eq(DataScript.halve(9, effect, "hp_divisor"), 5, "ceil(9/2)=5")
	assert_eq(DataScript.halve(4, effect, "atk_divisor"), 2, "ceil(4/2)=2")
	assert_eq(DataScript.halve(1, effect, "hp_divisor"), 1, "ceil(1/2)=1, min 1")
	assert_eq(DataScript.forward_step(effect, "player"), -1, "player advances up")
	assert_eq(DataScript.forward_step(effect, "enemy"), 1, "enemy advances down")


func test_auto_target_radius_centers_on_clone() -> void:
	var state = _state()
	var monkey = _monkey(state)
	_enemies(state, 4)
	var result := _cast(state, monkey)
	assert_true(bool(result.get("ok", false)), "cast ok")
	var clone: Dictionary = (state.shenwai_events[0] as Dictionary)["clones"][0]
	var clone_unit = state.find_unit(str(clone["unit_id"]))
	var targets := ShenwaiRulesScript.attack_targets(state, clone_unit, _ability()["effects"][0])
	for cell in targets:
		var delta: Vector2i = cell - clone_unit.pos
		assert_true(maxi(absi(delta.x), absi(delta.y)) <= 2, "target within 5x5 of clone")


# ---------------------------------------------------------------------------
# 释放成本 / 前提失败路径
# ---------------------------------------------------------------------------

func test_cast_summons_four_clones_and_spends_five_gold() -> void:
	var state = _state()
	var monkey = _monkey(state)
	_enemies(state, 4)
	var gold_before := int(state.get_player("player").gold)
	var result := _cast(state, monkey)
	assert_true(bool(result.get("ok", false)), "cast ok")
	assert_eq(int(state.get_player("player").gold), gold_before - 5, "5 gold deducted")
	assert_true(monkey.has_acted_this_turn, "caster acted")
	assert_true(monkey.action_skill_used_this_turn, "action skill used")
	assert_false(monkey.moved_this_turn, "not a move")
	assert_eq(int(state.shenwai_seq), 1, "seq incremented")
	var event: Dictionary = state.shenwai_events[0]
	assert_eq(str(event.get("type", "")), "shenwai_summon", "summon event")
	assert_eq(str(event.get("caster_id", "")), monkey.battle_unit_id, "caster id")
	assert_eq(int(event.get("count", 0)), 4, "four clones")
	var clones := ShenwaiRulesScript.clones_of(state, "player")
	assert_eq(clones.size(), 4, "four clones registered")
	var seen: Dictionary = {}
	for clone in clones:
		assert_eq(str(clone.def_id), "monkey_king_clone", "independent def id")
		assert_eq(str(clone.shenwai_caster_id), monkey.battle_unit_id, "caster binding")
		assert_eq(int(clone.shenwai_born_turn), 1, "born turn")
		assert_eq(int(clone.atk), 3, "ceil(5/2)=3")
		assert_eq(int(clone.max_hp), 5, "ceil(9/2)=5")
		assert_eq(int(clone.hp), 5, "full hp")
		assert_eq(int(clone.rarity), 1, "rarity 1")
		assert_eq(int(clone.star), 1, "star mirrors caster")
		assert_false(bool(clone.is_hero), "not hero")
		assert_false(bool(clone.fatian_active), "no fatian")
		assert_true(clone.abilities.is_empty(), "no abilities")
		assert_true(clone.traits.is_empty(), "no traits")
		assert_eq(str(clone.treasure_id), "", "no treasure")
		assert_true(clone.enhancements.is_empty(), "no enhancements")
		assert_false(bool(clone.copyable), "clones cannot be copied")
		assert_false(clone.has_protection_shield(), "no shield")
		assert_false(clone.is_stealthed(), "no stealth")
		var delta: Vector2i = clone.pos - monkey.pos
		assert_eq(maxi(absi(delta.x), absi(delta.y)), 1, "landed on 8-ring")
		assert_false(seen.has(str(clone.pos)), "distinct cells")
		seen[str(clone.pos)] = true


func test_cast_rejects_bad_preconditions_without_spending() -> void:
	var state = _state()
	var monkey = _monkey(state)
	_enemies(state, 4)
	var gold_before := int(state.get_player("player").gold)

	# 未拥有强化。
	monkey.set_enhancements([])
	assert_eq(_cast(state, monkey).get("error_code", ""),
		ShenwaiRulesScript.ERR_NO_EFFECT, "no enhancement")
	monkey.set_enhancements([ENHANCEMENT_ID])
	# 召唤失调 / 已行动。
	monkey.entered_board_this_turn = true
	assert_eq(_cast(state, monkey).get("error_code", ""),
		ShenwaiRulesScript.ERR_CANNOT_ACT, "summoning sick")
	monkey.entered_board_this_turn = false
	# 法天象地中。
	monkey.fatian_active = true
	assert_eq(_cast(state, monkey).get("error_code", ""),
		ShenwaiRulesScript.ERR_FATIAN_ACTIVE, "fatian active")
	monkey.fatian_active = false
	# 金币不足。
	state.get_player("player").gold = 4
	assert_eq(_cast(state, monkey).get("error_code", ""),
		ShenwaiRulesScript.ERR_NOT_ENOUGH_GOLD, "not enough gold")
	state.get_player("player").gold = gold_before
	# 非当前回合方。
	assert_eq(_cast(state, state.get_hero("enemy")).get("error_code", ""),
		ShenwaiRulesScript.ERR_NO_CASTER, "hero / wrong side")
	# 敌方不足 4。
	state.get_player("enemy").remove_unit("e_blade_3")
	state.board.remove_at(Vector2i(1, 6))
	assert_eq(_cast(state, monkey).get("error_code", ""),
		ShenwaiRulesScript.ERR_NOT_ENOUGH_ENEMIES, "not enough enemies")
	# 恢复敌人后成功一次，再试「已有分身」。
	var restored = _add_unit(state, "enemy", "e_blade_3", _blade_def(), Vector2i(1, 6))
	restored.set_enhancements([])
	assert_true(bool(_cast(state, monkey).get("ok", false)), "restored cast succeeds")
	monkey.has_acted_this_turn = false
	monkey.action_skill_used_this_turn = false
	state.shenwai_cast_turn["player"] = 0
	assert_eq(_cast(state, monkey).get("error_code", ""),
		ShenwaiRulesScript.ERR_CLONES_ALIVE, "friendly clones already alive")
	assert_eq(int(state.get_player("player").gold), gold_before - 5, "no extra gold spent")


func test_cast_fails_when_all_eight_cells_are_full() -> void:
	var state = _state()
	var monkey = _monkey(state)
	_enemies(state, 4)
	var ring := [
		Vector2i(2, 5), Vector2i(3, 5), Vector2i(4, 5),
		Vector2i(2, 6), Vector2i(4, 6),
		Vector2i(2, 7), Vector2i(3, 7), Vector2i(4, 7),
	]
	for i in range(ring.size()):
		_add_unit(state, "player", "p_filler_%d" % i, _blade_def(), ring[i])
	assert_eq(_cast(state, monkey).get("error_code", ""),
		ShenwaiRulesScript.ERR_NO_EMPTY_CELL, "no empty ring cell")


func test_fewer_empty_cells_summon_fewer_but_still_cost_five() -> void:
	var state = _state()
	var monkey = _monkey(state)
	_enemies(state, 4)
	_add_unit(state, "player", "p_blocker_a", _blade_def(), Vector2i(2, 5))
	_add_unit(state, "player", "p_blocker_b", _blade_def(), Vector2i(3, 5))
	_add_unit(state, "player", "p_blocker_c", _blade_def(), Vector2i(4, 5))
	_add_unit(state, "player", "p_blocker_d", _blade_def(), Vector2i(2, 6))
	_add_unit(state, "player", "p_blocker_e", _blade_def(), Vector2i(4, 6))
	var gold_before := int(state.get_player("player").gold)
	var result := _cast(state, monkey)
	assert_true(bool(result.get("ok", false)), "cast ok with three free cells")
	assert_eq(int(result.get("count", 0)), 3, "three clones")
	assert_eq(int(state.get_player("player").gold), gold_before - 5, "still full 5 gold")


func test_cast_once_per_own_turn() -> void:
	var state = _state()
	var monkey = _monkey(state)
	_enemies(state, 4)
	assert_true(bool(_cast(state, monkey).get("ok", false)), "first cast ok")
	monkey.has_acted_this_turn = false
	monkey.action_skill_used_this_turn = false
	# 移除分身以排除「已有分身」，同一己方回合仍被 once_per_turn 拦住。
	for clone in ShenwaiRulesScript.clones_of(state, "player"):
		state.get_player("player").remove_unit(clone.battle_unit_id)
		state.board.remove_at(clone.pos)
	assert_eq(_cast(state, monkey).get("error_code", ""),
		ShenwaiRulesScript.ERR_ALREADY_USED, "once per own turn")
	# 下一个己方回合恢复。
	MatchFlowScript.end_turn(state, "player", _economy(), {}, _abilities())
	MatchFlowScript.end_turn(state, "enemy", _economy(), {}, _abilities())
	monkey = state.find_unit(monkey.battle_unit_id)
	monkey.set_enhancements([ENHANCEMENT_ID])
	var second := ShenwaiRulesScript.apply(
		state, monkey.battle_unit_id, _ability(), null, _pieces()
	)
	assert_true(bool(second.get("ok", false)), "next own turn can cast again")


func test_rng_determinism() -> void:
	var clone_cells: Array = []
	for seed in [7, 7, 99]:
		var state = _state()
		var monkey = _monkey(state)
		_enemies(state, 4)
		var rng = BattleRNGScript.new(seed)
		var result := _cast(state, monkey, rng)
		assert_true(bool(result.get("ok", false)), "cast ok seed %d" % seed)
		var cells: Array = []
		for clone in result["clone_ids"]:
			cells.append(str(state.find_unit(str(clone)).pos))
		cells.sort()
		clone_cells.append(cells)
	assert_eq(clone_cells[0], clone_cells[1], "same seed -> same clone cells")
	assert_true(clone_cells[0] != clone_cells[2] or clone_cells[1] != clone_cells[2],
		"different seed may differ (non-blocking sanity)")


# ---------------------------------------------------------------------------
# 自动前进 / 自动攻击
# ---------------------------------------------------------------------------

func test_auto_move_advances_toward_opponent_and_is_blocked() -> void:
	var state = _state()
	var monkey = _monkey(state)
	_enemies(state, 4)
	assert_true(bool(_cast(state, monkey).get("ok", false)), "cast ok")
	# 手动触发己方回合开始的自动前进（clear 上一批事件以免干扰断言）。
	state.shenwai_events = []
	var moved := ShenwaiRulesScript.auto_move(state, "player", _abilities())
	# 落点 (3,7) 的分身前方是猴哥所在格，会被挡住；其余正常前进。
	assert_true(moved.size() >= 3, "most clones advance")
	for event in moved:
		var to: Vector2i = DataScript.public_to_cell(event["to"])
		var from: Vector2i = DataScript.public_to_cell(event["from"])
		assert_eq(to, from + Vector2i(0, -1), "player clone advances one row up")
		assert_eq(state.board.unit_at(to), str(event["clone_id"]), "clone occupies new cell")
	# 再触发一次：前方被占则不动、不产事件。
	state.shenwai_events = []
	var first_id := str((moved[0] as Dictionary)["clone_id"])
	var clone0 = state.find_unit(first_id)
	var ahead: Vector2i = clone0.pos + Vector2i(0, -1)
	_add_unit(state, "enemy", "e_blocker", _blade_def(), ahead)
	var move2 := ShenwaiRulesScript.auto_move(state, "player", _abilities())
	assert_true(_event_for(move2, first_id).is_empty(), "blocked clone does not move")


func test_auto_attack_uses_basic_pipeline_and_not_attack_events() -> void:
	var state = _state()
	var monkey = _monkey(state)
	_enemies(state, 4)
	assert_true(bool(_cast(state, monkey).get("ok", false)), "cast ok")
	# 让一枚敌方棋子带圣盾：自动攻击走普通管线（护罩/圣盾优先）。
	var target = state.find_unit("e_blade_0")
	target.set_keyword("divine_shield", 1)
	var events := ShenwaiRulesScript.auto_attack(
		state, "player", BattleRNGScript.new(7), _abilities()
	)
	assert_true(events.size() >= 1, "clones auto attack")
	for event in events:
		assert_eq(str(event.get("type", "")), "shenwai_attack", "shenwai event only")
		assert_false(str(event.get("clone_id", "")).is_empty(), "clone id present")
		assert_false(str(event.get("target_id", "")).is_empty(), "target id present")
		assert_true(event.has("target_cell"), "target cell present")
		assert_true(event.has("damage"), "damage present")
		assert_true(event.has("target_died"), "target died flag present")
	# 不写 attack_events[]（format 27 玩家攻击事件）。
	assert_eq(int(state.get_meta("attack_seq", 0)), 0, "no attack_seq written")
	var meta = state.get_meta("attack_events", [])
	assert_true(meta == null or (meta is Array and (meta as Array).is_empty()),
		"no attack_events written")


func test_auto_attack_can_kill_hero_by_rarity() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 6))
	_enemies(state, 4)
	assert_true(bool(_cast(state, monkey).get("ok", false)), "cast ok")
	# 施放后移除敌方普通棋子，只留英雄；把英雄挪到某分身正前方一格。
	for i in range(4):
		var blade = state.find_unit("e_blade_%d" % i)
		if blade != null:
			state.board.remove_at(blade.pos)
			state.get_player("enemy").remove_unit(blade.battle_unit_id)
	var clone = ShenwaiRulesScript.clones_of(state, "player")[0]
	var hero = state.get_hero("enemy")
	var cell: Vector2i = clone.pos + Vector2i(0, -1)
	if not state.board.is_inside(cell) or state.board.is_occupied(cell):
		cell = clone.pos + Vector2i(1, 0)
	state.board.remove_at(hero.pos)
	hero.pos = cell
	state.board.place(hero.battle_unit_id, hero.pos)
	hero.hp = 1
	var events := ShenwaiRulesScript.auto_attack(
		state, "player", BattleRNGScript.new(3), _abilities()
	)
	var event := _event_for_target(events, hero.battle_unit_id)
	assert_false(event.is_empty(), "hero was targeted")
	assert_eq(int(event.get("damage", 0)), 1, "clone rarity 1 point vs hero")
	assert_true(bool(event.get("target_died", false)), "hero died")
	assert_true(hero.hp <= 0, "hero hp <= 0")


func test_auto_attack_respects_taunt_stealth_shield_and_immobilize() -> void:
	var state = _state()
	var monkey = _monkey(state)
	_enemies(state, 4)
	assert_true(bool(_cast(state, monkey).get("ok", false)), "cast ok")
	var clone = ShenwaiRulesScript.clones_of(state, "player")[0]
	var effect: Dictionary = (_ability()["effects"] as Array)[0]

	# 嘲讽拦截：5×5 内有生效嘲讽者时，合法目标只剩它。
	var taunter = state.find_unit("e_blade_0")
	taunter.set_keyword("taunt", 1)
	var targets := ShenwaiRulesScript.attack_targets(state, clone, effect)
	assert_eq(targets.size(), 1, "only taunter legal")
	assert_true(targets.values().has(taunter.battle_unit_id), "taunter is the target")
	taunter.set_keyword("taunt", 0)

	# 隐身 / 护罩不可选。
	var stealthy = state.find_unit("e_blade_1")
	stealthy.begin_stealth(3)
	targets = ShenwaiRulesScript.attack_targets(state, clone, effect)
	assert_false(targets.values().has(stealthy.battle_unit_id), "stealth excluded")
	var shielded = state.find_unit("e_blade_2")
	shielded.add_timed_effect("protection_shield", "enemy", 5, {"cell": shielded.pos})
	targets = ShenwaiRulesScript.attack_targets(state, clone, effect)
	assert_false(targets.values().has(shielded.battle_unit_id), "shield excluded")

	# 定身中的分身不自动攻击（直接挂效果验证，敌人回合才可指定敌方分身）。
	clone.add_timed_effect("immobilize", "enemy", 1, {
		"blocks": ["move", "attack", "action_skill", "free_skill"], "consecutive_turns": 1,
	})
	var events := ShenwaiRulesScript.auto_attack(state, "player", BattleRNGScript.new(7), _abilities())
	assert_true(_event_for(events, clone.battle_unit_id).is_empty(), "immobilized clone cannot attack")


# ---------------------------------------------------------------------------
# 生命周期 / 交互
# ---------------------------------------------------------------------------

func test_dispel_on_caster_death_and_sell() -> void:
	var state = _state()
	var monkey = _monkey(state)
	_enemies(state, 4)
	assert_true(bool(_cast(state, monkey).get("ok", false)), "cast ok")
	assert_eq(ShenwaiRulesScript.clones_of(state, "player").size(), 4, "four clones")

	# 施法者死亡：死亡检查统一消散名下分身。
	monkey.hp = 0
	monkey.pending_death = true
	MatchFlowScript.check_match_end(state, _abilities(), {}, null)
	assert_eq(ShenwaiRulesScript.clones_of(state, "player").size(), 0, "clones dispelled")
	# 事件累积契约：summon(1) + 4×dispel = 5，seq == events.size()。
	assert_eq(int(state.shenwai_seq), state.shenwai_events.size(), "seq == accumulated events")
	assert_eq(int(state.shenwai_seq), 5, "summon + four dispel events")
	var dispel := _event_with_type(state.shenwai_events, "shenwai_dispel")
	assert_false(dispel.is_empty(), "dispel event recorded")
	assert_eq(str(dispel.get("reason", "")), "caster_death", "dispel reason")

	# 再放一批，随后模拟出售（玩家移除施法者 unit_id），孤儿兜底清理。
	var monkey2 = _monkey(state, Vector2i(3, 6), "player", "p_monkey_2")
	state.shenwai_cast_turn["player"] = 0
	monkey2.set_enhancements([ENHANCEMENT_ID])
	assert_true(bool(_cast(state, monkey2).get("ok", false)), "second batch ok")
	assert_eq(ShenwaiRulesScript.clones_of(state, "player").size(), 4, "four clones again")
	state.get_player("player").remove_unit(monkey2.battle_unit_id)
	MatchFlowScript.check_match_end(state, _abilities(), {}, null)
	assert_eq(ShenwaiRulesScript.clones_of(state, "player").size(), 0, "orphans dispelled")


func test_haomao_rescue_keeps_clones_real_path() -> void:
	var state = _state()
	var monkey = _monkey(state)
	# 真实救命毫毛路径：带强化 + 原持有者绑定，才能被 take_damage 拦截。
	monkey.set_enhancements([ENHANCEMENT_ID, HAOMAO])
	monkey.enhancement_origins = {HAOMAO: monkey.battle_unit_id}
	_enemies(state, 4)
	assert_true(bool(_cast(state, monkey).get("ok", false)), "cast ok")
	assert_eq(ShenwaiRulesScript.clones_of(state, "player").size(), 4, "four clones")

	# 致命伤害 → 毫毛拦截、挂起救回（此时并未真实死亡）。
	UnitDamageScript.apply(monkey, 999)
	assert_true(bool(monkey.haomao_rescue_pending), "rescue pending")
	# 死亡检查：毫毛把猴哥救回备战席，unit_id 不变、离开 player.units。
	MatchFlowScript.resolve_deaths(state, _abilities(), {}, null)
	assert_eq(state.find_unit(monkey.battle_unit_id), null, "monkey no longer on board")
	assert_true(_bench_index_of_unit(state, "player", monkey.battle_unit_id) >= 0,
		"monkey rescued into bench with same unit_id")

	# 关键回归：孤儿兜底不得把「救回备战席的施法者」当成已离场而误消散分身。
	var seq_before := int(state.shenwai_seq)
	MatchFlowScript.check_match_end(state, _abilities(), {}, null)
	assert_eq(ShenwaiRulesScript.clones_of(state, "player").size(), 4, "clones kept after haomao rescue")
	assert_eq(int(state.shenwai_seq), seq_before, "no new shenwai event")
	assert_true(_event_with_type(state.shenwai_events, "shenwai_dispel").is_empty(),
		"no dispel emitted for rescued caster")


func test_haomao_rescue_bench_full_real_death_dispels_clones() -> void:
	var state = _state()
	var monkey = _monkey(state)
	monkey.set_enhancements([ENHANCEMENT_ID, HAOMAO])
	monkey.enhancement_origins = {HAOMAO: monkey.battle_unit_id}
	_enemies(state, 4)
	assert_true(bool(_cast(state, monkey).get("ok", false)), "cast ok")
	# 备战席塞满：毫毛救回失败 → 恢复真实死亡 → 分身按 caster_death 消散。
	var player = state.get_player("player")
	for i in player.bench.size():
		player.set_bench_piece(i, "ink_blade")
	UnitDamageScript.apply(monkey, 999)
	assert_true(bool(monkey.haomao_rescue_pending), "rescue pending")
	MatchFlowScript.resolve_deaths(state, _abilities(), {}, null)
	assert_eq(ShenwaiRulesScript.clones_of(state, "player").size(), 0, "clones dispelled on real death")
	var dispel := _event_with_type(state.shenwai_events, "shenwai_dispel")
	assert_false(dispel.is_empty(), "dispel event recorded")
	assert_eq(str(dispel.get("reason", "")), "caster_death", "reason caster_death")


func test_transform_keeps_clones() -> void:
	var state = _state()
	var monkey = _monkey(state)
	_enemies(state, 4)
	assert_true(bool(_cast(state, monkey).get("ok", false)), "cast ok")
	# 七十二变变身（unit_id 不变）不触发消散。
	monkey.add_timed_effect("transform", "player", 3, {"base_snapshot": monkey.snapshot_form()})
	monkey.add_timed_effect("stealth", "player", 3, {})
	MatchFlowScript.check_match_end(state, _abilities(), {}, null)
	assert_eq(ShenwaiRulesScript.clones_of(state, "player").size(), 4, "clones kept on transform")


func test_true_death_still_dispels_clones() -> void:
	var state = _state()
	var monkey = _monkey(state)
	_enemies(state, 4)
	assert_true(bool(_cast(state, monkey).get("ok", false)), "cast ok")
	monkey.hp = 0
	monkey.pending_death = true
	MatchFlowScript.resolve_deaths(state, _abilities(), {}, null)
	assert_eq(ShenwaiRulesScript.clones_of(state, "player").size(), 0, "clones dispelled on death")
	var dispel := _event_with_type(state.shenwai_events, "shenwai_dispel")
	assert_eq(str(dispel.get("reason", "")), "caster_death", "reason caster_death")


func test_clone_cannot_be_transform_target_and_santou_quota() -> void:
	var state = _state()
	var monkey = _monkey(state)
	_enemies(state, 4)
	# 三头六臂：耗 1 个 action_skill 额度。
	monkey.enable_action_categories(["move", "attack", "action_skill"])
	assert_true(bool(_cast(state, monkey).get("ok", false)), "cast with santou ok")
	assert_true(monkey.action_skill_used_this_turn, "action_skill quota consumed")
	var clone = ShenwaiRulesScript.clones_of(state, "player")[0]
	# 七十二变不可选分身（copyable=false）。
	var qishier := {
		"id": QISHIER_ID, "type": "enhancement", "gold_cost": 3, "action_cost": "action",
		"effects": [{"type": "transform", "duration_turns": 3, "copy": "current_state"}],
	}
	var other = state.find_unit("e_blade_0")
	other.set_enhancements([QISHIER_ID])
	state.phase = "TURN_ACTIONS"
	state.active_side = "enemy"
	monkey.has_acted_this_turn = false
	state.set("active_side", "enemy")
	assert_false(QishierRulesScript.can_target(state, other, clone, qishier),
		"clones are not valid qishier targets")


func test_fatian_inner_ring_blocked_by_clone() -> void:
	var state = _state()
	var monkey = _monkey(state)
	_enemies(state, 4)
	assert_true(bool(_cast(state, monkey).get("ok", false)), "cast ok")
	var clone = ShenwaiRulesScript.clones_of(state, "player")[0]
	assert_true(state.board.is_occupied(clone.pos), "clone physically blocks its cell")
	assert_false(FatianRulesScript.is_stepable(state, monkey, clone.pos),
		"fatian inner ring cannot step onto clone cell")
	assert_false(FatianRulesDataScript.is_active(monkey), "monkey not in fatian form")


func test_shield_on_clone_ends_when_clone_leaves_cell() -> void:
	var state = _state()
	var monkey = _monkey(state)
	_enemies(state, 4)
	assert_true(bool(_cast(state, monkey).get("ok", false)), "cast ok")
	var clone = ShenwaiRulesScript.clones_of(state, "player")[0]
	clone.add_timed_effect("protection_shield", "player", 5, {"cell": clone.pos})
	assert_true(clone.has_protection_shield(), "clone shielded")
	var moved := ShenwaiRulesScript.auto_move(state, "player", _abilities())
	assert_false(_event_for(moved, clone.battle_unit_id) == {}, "clone moved")
	assert_false(clone.has_protection_shield(), "shield ends on leaving cell")


# ---------------------------------------------------------------------------
# I2：事件累积契约（attack → move 同批、seq == 全量 events.size()）
# ---------------------------------------------------------------------------

func test_events_accumulate_across_turn_with_attack_then_move() -> void:
	var state = _state()
	var monkey = _monkey(state)
	_enemies(state, 4)
	assert_true(bool(_cast(state, monkey).get("ok", false)), "cast ok")
	# 敌方分身（caster 绑定真实存在的敌方英雄，避免孤儿兜底误清）作为攻击/移动对象。
	var enemy_hero_id: String = str(state.get_hero("enemy").battle_unit_id)
	_add_clone(state, "enemy", "e_clone_target", Vector2i(4, 3), enemy_hero_id, 100)
	var seq_before := int(state.shenwai_seq)

	# 一次 end_turn：本方分身回合结束自动攻击 → 下一方回合开始敌方分身自动前进。
	MatchFlowScript.end_turn(
		state, "player", _economy(), {}, _abilities(), BattleRNGScript.new(7)
	)
	var fresh: Array = state.shenwai_events.slice(seq_before)
	assert_false(_event_with_type(fresh, "shenwai_attack").is_empty(), "attack event appended")
	assert_false(_event_with_type(fresh, "shenwai_move").is_empty(), "move event appended")
	var attack_idx := -1
	var move_idx := -1
	for i in fresh.size():
		var t := str((fresh[i] as Dictionary).get("type", ""))
		if t == "shenwai_attack" and attack_idx < 0:
			attack_idx = i
		if t == "shenwai_move" and move_idx < 0:
			move_idx = i
	assert_true(attack_idx >= 0 and move_idx > attack_idx, "attack before move in same turn")
	assert_eq(int(state.shenwai_seq), state.shenwai_events.size(), "seq == accumulated events size")


# ---------------------------------------------------------------------------
# G1：出售 / 三合施法者 → 分身即时消散（不经 end_turn / check_match_end）
# ---------------------------------------------------------------------------

func test_sell_board_caster_dispels_clones_immediately() -> void:
	var state = _state()
	var monkey = _monkey(state)
	_enemies(state, 4)
	assert_true(bool(_cast(state, monkey).get("ok", false)), "cast ok")
	var result := SellRulesScript.sell_unit(
		state, "player", monkey.battle_unit_id, _pieces(), 1
	)
	assert_true(bool(result.get("ok", false)), "sell board monkey ok")
	assert_eq(ShenwaiRulesScript.clones_of(state, "player").size(), 0, "clones dispelled immediately")
	var last: Dictionary = state.shenwai_events.back()
	assert_eq(str(last.get("type", "")), "shenwai_dispel", "dispel event")
	assert_eq(str(last.get("reason", "")), "caster_sell", "reason caster_sell")


func test_sell_bench_haomao_caster_dispels_clones_immediately() -> void:
	var state = _state()
	var monkey = _monkey(state)
	monkey.set_enhancements([ENHANCEMENT_ID, HAOMAO])
	monkey.enhancement_origins = {HAOMAO: monkey.battle_unit_id}
	_enemies(state, 4)
	assert_true(bool(_cast(state, monkey).get("ok", false)), "cast ok")
	UnitDamageScript.apply(monkey, 999)
	MatchFlowScript.resolve_deaths(state, _abilities(), {}, null)
	var idx := _bench_index_of_unit(state, "player", monkey.battle_unit_id)
	assert_true(idx >= 0, "monkey rescued into bench")
	var result := SellRulesScript.sell_bench(state, "player", idx, _pieces(), 1)
	assert_true(bool(result.get("ok", false)), "sell bench monkey ok")
	assert_eq(ShenwaiRulesScript.clones_of(state, "player").size(), 0, "clones dispelled immediately")
	var last: Dictionary = state.shenwai_events.back()
	assert_eq(str(last.get("reason", "")), "caster_sell", "reason caster_sell")


func test_merge_eats_caster_dispels_clones_immediately() -> void:
	var state = _state()
	var monkey = _monkey(state)
	_enemies(state, 4)
	assert_true(bool(_cast(state, monkey).get("ok", false)), "cast ok")
	# 另外两枚 1★ 猴哥 → 三合吃掉施法猴哥（含棋盘分支 _remove_copy）。
	_monkey(state, Vector2i(5, 6), "player", "p_monkey_2")
	_monkey(state, Vector2i(6, 6), "player", "p_monkey_3")
	var result := MergeRulesScript.try_merge(state, "player", "monkey_king", 1, _pieces())
	assert_true(bool(result.get("ok", false)), "merge ok")
	assert_eq(int((result.get("merges", []) as Array).size()), 1, "one merge happened")
	assert_eq(ShenwaiRulesScript.clones_of(state, "player").size(), 0, "clones dispelled immediately")
	var last: Dictionary = state.shenwai_events.back()
	assert_eq(str(last.get("type", "")), "shenwai_dispel", "dispel event")
	assert_eq(str(last.get("reason", "")), "caster_merge", "reason caster_merge")


# ---------------------------------------------------------------------------
# G2：分身自动攻击跨所有分身累积一个 thorns_events 批次（复用 format 24）
# ---------------------------------------------------------------------------

func test_auto_attack_batches_thorns_events_across_clones() -> void:
	var state = _state()
	var monkey = _monkey(state)
	_enemies(state, 4)
	assert_true(bool(_cast(state, monkey).get("ok", false)), "cast ok")
	# 清掉默认敌人，放两枚带反伤 + 金刚不坏的目标，落在不同分身的 5x5 内。
	for i in range(4):
		var blade = state.find_unit("e_blade_%d" % i)
		if blade != null:
			state.board.remove_at(blade.pos)
			state.get_player("enemy").remove_unit(blade.battle_unit_id)
	var a = _add_unit(state, "enemy", "e_thorns_a", _blade_def(), Vector2i(1, 4))
	var b = _add_unit(state, "enemy", "e_thorns_b", _blade_def(), Vector2i(5, 4))
	for target in [a, b]:
		target.set_keyword("thorns", 2)
		target.add_enhancement("monkey_enhance_jingang")
	var seq_before := int(state.thorns_seq)
	var events := ShenwaiRulesScript.auto_attack(state, "player", null, _abilities())
	assert_true(events.size() >= 2, "multiple clones attacked")
	# 一个命令只写一批：seq +1，events 与攻击一一对应，且同批含多个反伤目标。
	assert_eq(int(state.thorns_seq), seq_before + 1, "single thorns batch")
	assert_eq(state.thorns_events.size(), events.size(), "one thorns event per attack")
	var sources: Dictionary = {}
	for thorn in state.thorns_events:
		sources[str((thorn as Dictionary).get("source_id", ""))] = true
	assert_true(sources.size() >= 2, "multiple thorns targets in same batch")
	for thorn in state.thorns_events:
		assert_true((thorn as Dictionary).has("jingang_halved"), "thorns field mapping present")
		assert_true((thorn as Dictionary).has("cell"), "thorns cell present")


# ---------------------------------------------------------------------------
# S1：attack_include_clone / attack_exclude_shield 字段驱动（默认 true 行为不变）
# ---------------------------------------------------------------------------

func test_attack_target_flags_are_data_driven() -> void:
	var state = _state()
	var monkey = _monkey(state)
	_enemies(state, 4)
	assert_true(bool(_cast(state, monkey).get("ok", false)), "cast ok")
	var clone = ShenwaiRulesScript.clones_of(state, "player")[0]
	var effect: Dictionary = (_ability()["effects"] as Array)[0].duplicate(true)

	# 敌方分身：默认 attack_include_clone=true 可选；false 时排除。
	var enemy_hero_id: String = str(state.get_hero("enemy").battle_unit_id)
	var cell: Vector2i = clone.pos + Vector2i(0, -1)
	if not state.board.is_inside(cell) or state.board.is_occupied(cell):
		cell = clone.pos + Vector2i(1, 0)
	var enemy_clone = _add_clone(state, "enemy", "e_clone_target", cell, enemy_hero_id, 50)
	assert_true(ShenwaiRulesScript.attack_targets(state, clone, effect).values().has(
		enemy_clone.battle_unit_id), "enemy clone included by default")
	var off: Dictionary = effect.duplicate(true)
	off["attack_include_clone"] = false
	assert_false(ShenwaiRulesScript.attack_targets(state, clone, off).values().has(
		enemy_clone.battle_unit_id), "enemy clone excluded when flag false")

	# 护罩内目标：默认 attack_exclude_shield=true 不可选；false 时可选。
	var shielded = state.find_unit("e_blade_0")
	shielded.add_timed_effect("protection_shield", "enemy", 5, {"cell": shielded.pos})
	assert_false(ShenwaiRulesScript.attack_targets(state, clone, effect).values().has(
		shielded.battle_unit_id), "shielded target excluded by default")
	off = effect.duplicate(true)
	off["attack_exclude_shield"] = false
	assert_true(ShenwaiRulesScript.attack_targets(state, clone, off).values().has(
		shielded.battle_unit_id), "shielded target included when flag false")


# ---------------------------------------------------------------------------
# 辅助
# ---------------------------------------------------------------------------

## 直接构造一枚分身（绕开前提校验，专测自动行为 / 消散 / 反伤批处理）。
func _add_clone(state, side: String, unit_id: String, pos: Vector2i, caster_id: String, hp := 100):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, "monkey_king_clone", _clone_def(), side, pos, 1)
	unit.shenwai_caster_id = caster_id
	unit.max_hp = hp
	unit.hp = hp
	unit.entry_seq = state.next_entry_seq()
	state.get_player(side).add_unit(unit)
	assert_true(state.board.place(unit_id, pos), "place %s" % unit_id)
	return unit


func _bench_index_of_unit(state, side: String, unit_id: String) -> int:
	var player = state.get_player(side)
	for i in player.bench.size():
		if player.bench_unit_id(i) == unit_id:
			return i
	return -1


func _event_with_type(events: Array, type: String) -> Dictionary:
	for event in events:
		if str((event as Dictionary).get("type", "")) == type:
			return event
	return {}


func _event_for(events: Array, clone_id: String) -> Dictionary:
	for event in events:
		if str((event as Dictionary).get("clone_id", "")) == clone_id:
			return event
	return {}


func _event_for_target(events: Array, target_id: String) -> Dictionary:
	for event in events:
		if str((event as Dictionary).get("target_id", "")) == target_id:
			return event
	return {}


