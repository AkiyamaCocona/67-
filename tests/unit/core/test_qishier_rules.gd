extends "res://tests/test_case.gd"

## 七十二变（2026-12-15 确认）：
## 施放条件 / 目标校验 / 复制当前状态 / 3 完整回合拥有者相对到期 /
## “伤害保留”变回 HP / 自身强化挂起但照常倒计 / 不参与三合 / 非入场 /
## 复制其他猴哥 / 出售按原身份返池。

const MatchStateScript = preload("res://core/model/match_state.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const QishierRulesScript = preload("res://core/rules/qishier_rules.gd")
const DurationRulesScript = preload("res://core/rules/duration_rules.gd")
const MergeRulesScript = preload("res://core/rules/merge_rules.gd")
const SellRulesScript = preload("res://core/rules/sell_rules.gd")
const ShopPoolRulesScript = preload("res://core/rules/shop_pool_rules.gd")
const StarRulesScript = preload("res://core/rules/star_rules.gd")

const QISHIER_ID := "monkey_enhance_qishier"


func _hero_def() -> Dictionary:
	return {
		"is_hero": true,
		"rarity": 0,
		"attack_pattern": "any",
		"stats": {"hp": 30, "atk": 1, "mov": 1, "rng": 1},
	}


func _monkey_def() -> Dictionary:
	return {
		"id": "monkey_king",
		"is_hero": false,
		"rarity": 1,
		"cost": 3,
		"attack_pattern": "forward_arc",
		"move_pattern": "airwalk",
		"abilities": ["basic_attack", "monkey_somersault_cloud"],
		"traits": ["first_strike"],
		"stats": {"hp": 3, "atk": 3, "mov": 2, "rng": 1},
		"flags": {"shop_eligible": true, "sellable": true},
	}


func _blade_def() -> Dictionary:
	return {
		"id": "ink_blade",
		"is_hero": false,
		"rarity": 2,
		"cost": 3,
		"attack_pattern": "any",
		"move_pattern": "orthogonal",
		"abilities": ["basic_attack", "ink_veil"],
		"traits": ["first_strike"],
		"stats": {"hp": 10, "atk": 4, "mov": 2, "rng": 2},
		"flags": {"shop_eligible": true, "sellable": true},
	}


func _ability() -> Dictionary:
	return {
		"id": QISHIER_ID,
		"type": "enhancement",
		"gold_cost": 3,
		"action_cost": "action",
		"target": {"selector": "any_board_non_hero", "global": true},
		"effects": [{"type": "transform", "duration_turns": 3, "copy": "current_state"}],
	}


func _state():
	var state = MatchStateScript.new()
	var ok: bool = state.setup(
		{
			"first_side": "player",
			"max_rounds": 30,
			"heroes": {"player": "h_p", "enemy": "h_e"},
			"star_scaling": {"hp": [1.0, 2.0, 4.0], "atk": [1.0, 2.0, 4.0]},
		},
		{"h_p": _hero_def(), "h_e": _hero_def()},
		{
			"cols": 8,
			"rows": 8,
			"deployment": {
				"player": {"rows": [6, 7]},
				"enemy": {"rows": [0, 1]},
			},
			"hero_start": {
				"player": {"col": 3, "row": 7},
				"enemy": {"col": 4, "row": 0},
			},
		}
	)
	assert_true(ok, "state setup")
	MatchFlowScript.start_match(state)
	state.get_player("player").gold = 100
	state.get_player("enemy").gold = 100
	return state


func _add_unit(state, side: String, unit_id: String, def: Dictionary, pos: Vector2i, star := 1):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, str(def.get("id", "test")), def, side, pos, star)
	unit.entry_seq = state.next_entry_seq()
	if def.has("id") and str(def.get("id", "")) != "test":
		StarRulesScript.apply_to_unit(unit, def, state.star_scaling)
	state.get_player(side).add_unit(unit)
	assert_true(state.board.place(unit_id, pos), "place unit %s" % unit_id)
	return unit


func _monkey(state, pos: Vector2i, side := "player", unit_id := "p_monkey", star := 1):
	var monkey = _add_unit(state, side, unit_id, _monkey_def(), pos, star)
	monkey.set_enhancements([QISHIER_ID])
	return monkey


func test_check_requires_action_gold_enhancement_and_not_transformed() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 5))
	var blade = _add_unit(state, "enemy", "e_blade", _blade_def(), Vector2i(3, 4))
	var ability := _ability()
	assert_eq(QishierRulesScript.check(state, monkey, ability), "", "baseline castable")

	state.get_player("player").gold = 2
	assert_eq(QishierRulesScript.check(state, monkey, ability),
		QishierRulesScript.ERR_NOT_ENOUGH_GOLD, "needs 3 gold")
	state.get_player("player").gold = 100

	monkey.entered_board_this_turn = true
	assert_eq(QishierRulesScript.check(state, monkey, ability),
		QishierRulesScript.ERR_CANNOT_ACT, "summoning sick cannot cast")
	monkey.entered_board_this_turn = false

	monkey.mark_acted()
	assert_eq(QishierRulesScript.check(state, monkey, ability),
		QishierRulesScript.ERR_CANNOT_ACT, "already acted cannot cast")
	monkey.has_acted_this_turn = false

	monkey.set_enhancements([])
	assert_eq(QishierRulesScript.check(state, monkey, ability),
		QishierRulesScript.ERR_NO_EFFECT, "needs enhancement")
	monkey.set_enhancements([QISHIER_ID])

	# 非法目标：自己 / 英雄 / 变身中的棋子 / 敌方隐身且无真视。
	assert_false(QishierRulesScript.can_target(state, monkey, monkey, ability), "self invalid")
	assert_false(
		QishierRulesScript.can_target(state, monkey, state.get_hero("enemy"), ability),
		"hero invalid"
	)
	blade.begin_stealth(1)
	assert_false(QishierRulesScript.can_target(state, monkey, blade, ability),
		"stealth enemy blocked without truesight")
	# 己方隐身普通棋子可被选（隐身只挡敌方直接指向）。
	var ally = _add_unit(state, "player", "p_ally", _blade_def(), Vector2i(4, 5))
	ally.begin_stealth(1)
	assert_true(QishierRulesScript.can_target(state, monkey, ally, ability),
		"stealthed ally can be target")

	# 非法目标尝试不扣金、不耗行动。
	var gold_before: int = state.get_player("player").gold
	var failed: Dictionary = QishierRulesScript.apply(
		state, monkey.battle_unit_id, state.get_hero("enemy").battle_unit_id, ability
	)
	assert_false(bool(failed.get("ok", false)), "hero cast fails")
	assert_eq(int(state.get_player("player").gold), gold_before, "failed cast keeps gold")
	assert_false(monkey.has_acted_this_turn, "failed cast keeps action")


func test_apply_copies_current_state_preserves_identity_and_entry_order() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 5))
	var entry_before: int = monkey.entry_seq
	var blade = _add_unit(state, "enemy", "e_blade", _blade_def(), Vector2i(3, 4))
	blade.hp = 6  # 当前 HP 6/10（旧伤 4）
	blade.atk = 7  # 永久加成后的当前值
	blade.max_hp = 10
	blade.bonuses = {"atk": 3}
	blade.keyword_stacks = {"taunt": 1}
	blade.traits.append("taunt")
	blade.add_enhancement("monkey_enhance_huoyan")
	blade.traits.append("truesight")
	blade.begin_stealth(2)
	blade.begin_mark("p_monkey", 2)  # 目标的标记不应被复制
	blade.has_acted_this_turn = true  # 目标本回合状态不应被复制
	monkey.add_trait("truesight")  # 火眼金睛真视才能选隐身的敌方墨刀客
	var ability := _ability()
	var gold_before: int = state.get_player("player").gold

	var result: Dictionary = QishierRulesScript.apply(
		state, monkey.battle_unit_id, blade.battle_unit_id, ability
	)
	assert_true(bool(result.get("ok", false)), "cast ok")
	assert_eq(int(state.get_player("player").gold), gold_before - 3, "3 gold spent")
	assert_true(monkey.has_acted_this_turn, "cast consumes action")
	assert_true(monkey.is_transformed(), "caster transformed")

	assert_eq(str(monkey.def_id), "ink_blade", "copied def_id")
	assert_eq(monkey.battle_unit_id, "p_monkey", "unit id unchanged")
	assert_eq(monkey.entry_seq, entry_before, "entry_seq unchanged (not re-entered)")
	assert_eq(monkey.hp, 6, "copies target current hp")
	assert_eq(monkey.max_hp, 10, "copies target max hp")
	assert_eq(monkey.atk, 7, "copies current atk")
	assert_eq(monkey.rarity, 2, "copies rarity")
	assert_eq(monkey.star, 1, "copies star")
	assert_eq(monkey.bonuses.get("atk", 0), 3, "copies bonuses")
	assert_true(monkey.keyword_stacks.has("taunt"), "copies keywords")
	assert_true(monkey.has_enhancement("monkey_enhance_huoyan"), "copies enhancements")
	assert_true(monkey.has_trait("truesight"), "copies traits")
	assert_true(monkey.is_stealthed(), "copies target active stealth")
	assert_eq(monkey.active_stealth_turns(), 2, "copies remaining stealth turns")
	assert_eq(monkey.mark_target_id(), "", "does not copy target mark")
	assert_false(monkey.has_mark(), "no active mark during transform")
	assert_true(monkey.has_timed_effect("stealth"), "copied stealth exists")
	assert_eq(monkey.original_def_id(), "monkey_king", "original identity kept for sell")
	assert_eq(monkey.transform_remaining_turns(), 3, "3 turns")
	# 不视为入场：不触发召唤失调，不触发宝箱 / 三合；不改变棋盘占用。
	assert_false(monkey.entered_board_this_turn, "transform does not summon")
	assert_true(state.get_player("player").is_bench_empty(0), "no chest spawned")
	# 自己是复制体形态：原猴哥强化（七十二变）已不在当前强化列表里？
	# 规则上自身强化挂起；目标强化列表覆盖当前形态（目标没有七十二变）。
	assert_false(monkey.has_enhancement(QISHIER_ID), "own enhancement suspended")
	assert_eq(QishierRulesScript.check(state, monkey, _ability()),
		QishierRulesScript.ERR_NO_EFFECT if not monkey.has_enhancement(QISHIER_ID) \
			else QishierRulesScript.ERR_ALREADY_TRANSFORMED,
		"cannot recast while transformed")


func test_owner_relative_duration_and_revert_hp_damage_carry() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 5))
	var blade = _add_unit(state, "enemy", "e_blade", _blade_def(), Vector2i(3, 4))
	blade.hp = 5  # 目标旧伤 5
	var entry_before: int = monkey.entry_seq
	assert_true(bool(QishierRulesScript.apply(
		state, monkey.battle_unit_id, blade.battle_unit_id, _ability()
	).get("ok", false)), "transform")
	# 目标死亡不影响变身继续。
	blade.take_damage(999)
	MatchFlowScript.resolve_deaths(state)
	assert_true(monkey.is_transformed(), "target death does not end transform")

	# 变身期间受到 2 点伤害（原身 3 HP → 变回 3-2=1；目标旧伤不回算）。
	monkey.take_damage(2)
	assert_eq(monkey.hp, 3, "copy current hp 5 - 2")

	# 己方①结束不扣 → 敌方①结束 2 → 己方②结束 2 → 敌方②结束 1 → 己方③结束 1 → 敌方③结束 0 变回。
	var expected := [3, 2, 2, 1, 1]
	for i in expected.size():
		MatchFlowScript.end_turn(state, str(state.active_side))
		assert_true(monkey.is_transformed(), "still transformed after end %d" % (i + 1))
		assert_eq(monkey.transform_remaining_turns(), int(expected[i]), "countdown %d" % (i + 1))
	MatchFlowScript.end_turn(state, str(state.active_side))
	assert_false(monkey.is_transformed(), "reverted after third opponent turn end")
	assert_eq(str(state.active_side), "player", "own next turn started")
	assert_eq(str(monkey.def_id), "monkey_king", "reverted to monkey")
	assert_eq(monkey.entry_seq, entry_before, "entry_seq unchanged after revert")
	assert_eq(monkey.hp, 1, "damage carried back: 3 - 2 = 1")
	assert_eq(monkey.max_hp, 3, "original max hp restored")
	assert_false(monkey.is_stealthed(), "copied stealth removed")
	assert_true(monkey.has_enhancement(QISHIER_ID), "own enhancement restored")


func test_revert_can_die_from_damage_taken_while_transformed() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 5))
	var blade = _add_unit(state, "enemy", "e_blade", _blade_def(), Vector2i(3, 4))
	blade.hp = 8
	assert_true(bool(QishierRulesScript.apply(
		state, monkey.battle_unit_id, blade.battle_unit_id, _ability()
	).get("ok", false)), "transform")
	monkey.take_damage(3)
	for i in 6:
		MatchFlowScript.end_turn(state, str(state.active_side))
	# 第 6 次 end_turn 里变回 HP 0 → 随后死亡检查直接移除（不留在场上）。
	assert_false(monkey.is_transformed(), "not transformed after death")
	assert_eq(monkey.hp, 0, "3 - 3 = 0")
	assert_eq(state.find_unit(monkey.battle_unit_id), null, "dead on revert removed")


func test_own_suspended_stealth_and_mark_tick_normally_and_restore() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 5))
	var blade = _add_unit(state, "enemy", "e_blade", _blade_def(), Vector2i(3, 4))
	# 原猴哥挂着 3 回合隐身 + 3 回合标记（同回合施放七十二变）。
	monkey.begin_stealth(3)
	monkey.begin_mark(blade.battle_unit_id, 3)
	assert_true(bool(QishierRulesScript.apply(
		state, monkey.battle_unit_id, blade.battle_unit_id, _ability()
	).get("ok", false)), "transform")
	# 目标没有隐身/标记：当前形态不生效，但挂起的原效果仍存在并继续计时。
	assert_false(monkey.is_stealthed(), "own stealth suspended while transformed")
	assert_eq(monkey.mark_target_id(), "", "own mark suspended while transformed")
	assert_eq(monkey.active_stealth_turns(), 0, "no active stealth on copy")
	# 变身 3 回合期间，挂起的原隐身 / 标记照常按拥有者相对倒计并到期。
	for i in 6:
		MatchFlowScript.end_turn(state, str(state.active_side))
	assert_false(monkey.is_transformed(), "reverted")
	assert_false(monkey.is_stealthed(), "suspended stealth expired during transform")
	assert_eq(monkey.mark_target_id(), "", "suspended mark expired during transform")


func test_copied_stealth_uses_new_owner_clock_example() -> void:
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 5), "player", "p_monkey")
	monkey.add_trait("truesight")
	# 先进入敌方回合（上一回合），敌方回合①部署墨刀客并获得 1 回合隐身。
	MatchFlowScript.end_turn(state, "player")
	assert_eq(str(state.active_side), "enemy", "enemy turn")
	var blade = _add_unit(state, "enemy", "e_blade", _blade_def(), Vector2i(3, 4))
	blade.begin_stealth(1)
	# 敌方回合结束：不扣敌方自己的隐身（拥有者的对手尚未结束）。
	MatchFlowScript.end_turn(state, "enemy")
	assert_eq(str(state.active_side), "player", "player turn")
	assert_eq(blade.active_stealth_turns(), 1, "blade still has 1 at player turn start")
	assert_true(bool(QishierRulesScript.apply(
		state, monkey.battle_unit_id, blade.battle_unit_id, _ability()
	).get("ok", false)), "monkey copies blade")
	assert_eq(monkey.active_stealth_turns(), 1, "copy has 1 stealth")
	# 己方回合结束：只扣敌方的墨刀客（拥有者=敌方，对手己方回合结束）。
	MatchFlowScript.end_turn(state, "player")
	assert_false(blade.is_stealthed(), "original blade expired before enemy's next turn")
	assert_true(monkey.is_stealthed(), "copy still stealthed in enemy turn")
	# 敌方回合结束：复制体（拥有者=己方）扣到 0。
	MatchFlowScript.end_turn(state, "enemy")
	assert_false(monkey.is_stealthed(), "copy expired before player's next turn")
	assert_true(monkey.is_transformed(), "transform itself still lasting")


func test_merge_skips_transformed_unit() -> void:
	var state = _state()
	var pieces := {"monkey_king": _monkey_def()}
	var a = _monkey(state, Vector2i(2, 5), "player", "p_a")
	var b = _monkey(state, Vector2i(4, 5), "player", "p_b")
	var c = _monkey(state, Vector2i(5, 5), "player", "p_c")
	a.set_enhancements([QISHIER_ID, "monkey_enhance_yinshen"])
	var blade = _add_unit(state, "enemy", "e_blade", _blade_def(), Vector2i(3, 4))
	assert_true(bool(QishierRulesScript.apply(
		state, c.battle_unit_id, blade.battle_unit_id, _ability()
	).get("ok", false)), "c transforms")
	# c 的 def_id 变成 ink_blade 且带变身标记；不作为猴哥三合材料，也不成为合成结果。
	var result: Dictionary = MergeRulesScript.try_merge(state, "player", "monkey_king", 1, pieces)
	assert_true(bool(result.get("ok", false)), "merge check ok")
	assert_eq((result.get("merges", []) as Array).size(), 0, "only 2 eligible monkeys, no merge")
	assert_true(c.is_transformed(), "transformed unit untouched")
	# 另外两枚同名猴哥不受影响，可正常三合。
	var d = _monkey(state, Vector2i(1, 5), "player", "p_d")
	var merged: Dictionary = MergeRulesScript.try_merge(state, "player", "monkey_king", 1, pieces)
	assert_eq((merged.get("merges", []) as Array).size(), 1, "other 3 monkeys merge normally")


func test_copy_other_monkey_copies_its_enhancements_and_cannot_target_transformed() -> void:
	var state = _state()
	var a = _monkey(state, Vector2i(2, 5), "player", "p_a")
	var b = _monkey(state, Vector2i(4, 5), "player", "p_b")
	b.add_enhancement("monkey_enhance_yinshen")
	b.begin_stealth(2)
	b.begin_mark("e_target", 3)  # 火眼金睛标记记在 b 身上，不复制
	var ability := _ability()
	assert_true(QishierRulesScript.can_target(state, a, b, ability), "ally monkey valid target")
	assert_true(bool(QishierRulesScript.apply(
		state, a.battle_unit_id, b.battle_unit_id, ability
	).get("ok", false)), "a copies b")
	assert_eq(str(a.def_id), "monkey_king", "copied monkey")
	assert_true(a.has_enhancement("monkey_enhance_yinshen"), "copies b enhancements")
	assert_true(a.has_enhancement(QISHIER_ID), "copies b qishier too")
	assert_true(a.is_stealthed(), "copies b stealth")
	assert_eq(a.mark_target_id(), "", "does not copy b mark")
	# 变身中不能再次释放（即使复制体强化里带七十二变）。
	assert_eq(QishierRulesScript.check(state, a, ability),
		QishierRulesScript.ERR_ALREADY_TRANSFORMED, "transformed monkey cannot recast")
	# 变身中的 a 不能被另一个猴哥选为目标。
	var c = _monkey(state, Vector2i(6, 5), "player", "p_c")
	assert_false(QishierRulesScript.can_target(state, c, a, ability),
		"transformed unit cannot be target")


func test_sell_transformed_uses_original_monkey_identity_and_star() -> void:
	var state = _state()
	# 给共享池一个可追踪的猴哥余量。
	var pieces := {"monkey_king": _monkey_def(), "ink_blade": _blade_def()}
	var pool_data := {
		"slots": 5,
		"refresh_cost": 1,
		"draw_mode": "flat_copies",
		"copies_by_rarity": {"1": 20, "2": 18, "3": 16, "4": 14, "5": 12},
		"entries": [{"piece_id": "monkey_king"}, {"piece_id": "ink_blade"}],
	}
	ShopPoolRulesScript.ensure_pool(state, pool_data, pieces)
	var player = state.get_player("player")
	player.shop_owned["monkey_king"] = 1
	state.shop_pool.remaining["monkey_king"] = 19
	var monkey = _monkey(state, Vector2i(3, 5))
	var blade = _add_unit(state, "enemy", "e_blade", _blade_def(), Vector2i(3, 4))
	assert_true(bool(QishierRulesScript.apply(
		state, monkey.battle_unit_id, blade.battle_unit_id, _ability()
	).get("ok", false)), "transform")
	var gold_before: int = int(player.gold)
	var result: Dictionary = SellRulesScript.sell_unit(
		state, "player", monkey.battle_unit_id, pieces, 1
	)
	assert_true(bool(result.get("ok", false)), "transformed unit can be sold")
	assert_eq(str(result.get("piece_id", "")), "monkey_king", "returns original monkey identity")
	assert_eq(int(result.get("star", 0)), 1, "returns original monkey star")
	assert_eq(int(result.get("gold", 0)), 1, "sells for 1 gold")
	assert_eq(int(player.gold), gold_before + 1, "gold added")
	assert_eq(int(result.get("returned", 0)), 1, "returns 1 monkey copy to pool")
	assert_eq(state.find_unit(monkey.battle_unit_id), null, "removed, not reverted")


func test_duration_rules_helper_turns_and_entry_order() -> void:
	assert_eq(DurationRulesScript.turns_for_effect({"duration_turns": 3}), 3, "new field")
	assert_eq(DurationRulesScript.turns_for_effect({"own_turns": 3, "enemy_turns": 3}), 3, "legacy 3/3")
	assert_eq(DurationRulesScript.turns_for_effect({"own_turns": 1, "enemy_turns": 1}), 1, "legacy 1/1")
	var state = _state()
	var late = _monkey(state, Vector2i(1, 5), "player", "p_z", 1)
	var early = _monkey(state, Vector2i(2, 5), "player", "p_a", 1)
	# 手动调换 entry_seq，确认排序按入场序号而不是 id / 字典顺序。
	late.entry_seq = 100
	early.entry_seq = 1
	var ordered: Array = state.units_by_entry("player")
	var filtered: Array = []
	for unit in ordered:
		if not unit.is_hero:
			filtered.append(str(unit.battle_unit_id))
	assert_eq(filtered, ["p_a", "p_z"], "entry_seq order")
