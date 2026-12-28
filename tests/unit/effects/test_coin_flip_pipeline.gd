extends "res://tests/test_case.gd"

## 卵神双被动在普攻批次中的固定插入点（decisions/0044 §4）：
##   被动1(out) → damage_cut → 被动2(in) → UnitDamage.apply（护罩/圣盾/金刚不坏）→ 荆棘 → 吸血 → 死亡。
## 覆盖：镜像双触发顺序、圣盾/护罩不掷骰、金刚不坏在倍率之后、风怒两击各掷、
## 召唤失调不消失、七十二变继承、身外化身分身普攻触发被动2。

const MatchStateScript = preload("res://core/model/match_state.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const AttackRulesScript = preload("res://core/rules/attack_rules.gd")
const CombatResolutionScript = preload("res://core/rules/combat_resolution.gd")
const KeywordRulesScript = preload("res://core/rules/keyword_rules.gd")
const CoinFlipRulesScript = preload("res://core/rules/coin_flip_rules.gd")
const ShenwaiRulesScript = preload("res://core/rules/shenwai_rules.gd")
const ConfigScript = preload("res://autoload/config_db.gd")

const STAR_SCALING := {"hp": [1.0, 2.0, 4.0], "atk": [1.0, 2.0, 4.0]}
const OUT_ID := "luan_shen_yishi_jiluan"
const IN_ID := "luan_shen_yiluan_jishi"
const JINGANG := "monkey_enhance_jingang"


class SequenceRNG extends RefCounted:
	var rolls: Array[int] = []
	var index: int = 0
	func _init(values: Array[int]) -> void:
		rolls = values
	func randi_range(from: int, to: int) -> int:
		var value: int = rolls[index] if index < rolls.size() else 1
		index += 1
		return clampi(value, from, to)


func _hero_def() -> Dictionary:
	return {
		"is_hero": true,
		"rarity": 0,
		"attack_pattern": "any",
		"move_pattern": "any",
		"stats": {"hp": 30, "atk": 10, "mov": 1, "rng": 1},
	}


func _state():
	var state = MatchStateScript.new()
	var ok: bool = state.setup(
		{
			"first_side": "player",
			"max_rounds": 30,
			"heroes": {"player": "h_p", "enemy": "h_e"},
			"star_scaling": STAR_SCALING,
		},
		{"h_p": _hero_def(), "h_e": _hero_def()},
		{
			"cols": 8,
			"rows": 8,
			"deployment": {"player": {"rows": [6, 7]}, "enemy": {"rows": [0, 1]}},
			"hero_start": {"player": {"col": 3, "row": 7}, "enemy": {"col": 4, "row": 0}},
		}
	)
	assert_true(ok, "state setup")
	MatchFlowScript.start_match(state)
	return state


func _abilities() -> Dictionary:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	var result: Dictionary = {}
	for id in [OUT_ID, IN_ID, JINGANG]:
		result[id] = (db.abilities.get(id, {}) as Dictionary).duplicate(true)
	db.free()
	return result


func _luan_def() -> Dictionary:
	return {
		"id": "luan_shen",
		"rarity": 3,
		"attack_pattern": "any",
		"move_pattern": "orthogonal",
		"abilities": ["basic_attack", OUT_ID, IN_ID],
		"stats": {"hp": 6, "atk": 6, "mov": 2, "rng": 1},
	}


func _add_luan(state, side: String, id: String, cell: Vector2i, star := 1):
	var piece := _luan_def()
	var unit = BattleUnitScript.new()
	unit.setup_from_data(id, "luan_shen", piece, side, cell, star)
	unit.entry_seq = state.next_entry_seq()
	state.get_player(side).add_unit(unit)
	assert_true(state.board.place(id, cell), "place " + id)
	return unit


func _add_unit(
	state, side: String, id: String, cell: Vector2i,
	hp := 200, atk := 6, rarity := 1, star := 1, traits: Array = []
):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(id, "test_piece", {
		"is_hero": false,
		"rarity": rarity,
		"attack_pattern": "any",
		"move_pattern": "any",
		"abilities": ["basic_attack"],
		"traits": traits,
		"stats": {"hp": hp, "atk": atk, "mov": 2, "rng": 1},
	}, side, cell, star)
	unit.entry_seq = state.next_entry_seq()
	state.get_player(side).add_unit(unit)
	assert_true(state.board.place(id, cell), "place " + id)
	return unit


func _attack(state, attacker_id: String, target_id: String, abilities: Dictionary, rng):
	return AttackRulesScript.apply_attack(
		state, attacker_id, target_id, {}, abilities, null, Vector2i(-1, -1), rng
	)


func test_mirror_both_passives_order_and_independent_flips() -> void:
	var abilities := _abilities()
	# 双正面：out 6→18；in 18→ceil(18/3)=6。
	var state = _state()
	var attacker = _add_luan(state, "player", "p_luan", Vector2i(2, 2))
	var target = _add_luan(state, "enemy", "e_luan", Vector2i(2, 3))
	var result: Dictionary = _attack(
		state, "p_luan", "e_luan", abilities,
		SequenceRNG.new([1, 1])
	)
	assert_true(bool(result.get("ok", false)), "mirror attack ok")
	var events := CoinFlipRulesScript.recorded_events(state)
	assert_eq(events.size(), 2, "two coin flips")
	var first: Dictionary = events[0]
	var second: Dictionary = events[1]
	assert_eq(str(first.get("type", "")), "coin_flip_out", "out first")
	assert_eq(str(second.get("type", "")), "coin_flip_in", "in second")
	assert_eq(int(first.get("damage_before", 0)), 6, "out before 6")
	assert_eq(int(first.get("damage_after", 0)), 18, "out after 18")
	assert_eq(int(second.get("damage_before", 0)), 18, "in before 18")
	assert_eq(int(second.get("damage_after", 0)), 6, "in after 6")
	assert_eq(target.hp, 0, "18 -> 6, 6 hp -> 0")
	assert_eq(CoinFlipRulesScript.recorded_seq(state), 2, "seq 2")
	# 双反面：out ceil(6/3)=2；in 2×3=6。
	var tails_state = _state()
	_add_luan(tails_state, "player", "p_luan", Vector2i(2, 2))
	var tails_target = _add_luan(tails_state, "enemy", "e_luan", Vector2i(2, 3))
	var tails: Dictionary = _attack(
		tails_state, "p_luan", "e_luan", abilities, SequenceRNG.new([2, 2])
	)
	assert_true(bool(tails.get("ok", false)), "mirror tails attack ok")
	var tail_events := CoinFlipRulesScript.recorded_events(tails_state)
	assert_eq(int((tail_events[0] as Dictionary).get("damage_after", 0)), 2, "out after 2")
	assert_eq(int((tail_events[1] as Dictionary).get("damage_before", 0)), 2, "in before 2")
	assert_eq(int((tail_events[1] as Dictionary).get("damage_after", 0)), 6, "in after 6")
	assert_eq(tails_target.hp, 0, "6 hp -> 0")


func test_divine_shield_blocks_without_flipping() -> void:
	var abilities := _abilities()
	var state = _state()
	var target = _add_luan(state, "enemy", "e_luan", Vector2i(2, 3))
	KeywordRulesScript.add_keyword(target, "divine_shield")
	_add_unit(state, "player", "p_attacker", Vector2i(2, 2), 200, 6, 1, 1)
	var result: Dictionary = _attack(state, "p_attacker", "e_luan", abilities, SequenceRNG.new([2]))
	assert_true(bool(result.get("ok", false)), "attack ok")
	assert_true(bool(result.get("blocked", false)), "shield blocked")
	assert_eq(target.hp, 6, "hp unchanged")
	assert_false(target.has_trait("divine_shield"), "shield broke")
	assert_eq(CoinFlipRulesScript.recorded_events(state).size(), 0, "no coin flip on shield block")


func test_protection_shield_immune_without_flipping() -> void:
	var abilities := _abilities()
	var state = _state()
	var target = _add_luan(state, "enemy", "e_luan", Vector2i(2, 3))
	target.add_timed_effect("protection_shield", "enemy", 3, {"immune_to_damage": true})
	var attacker = _add_unit(state, "player", "p_attacker", Vector2i(2, 2), 200, 6, 1, 1)
	# 罩内单位不可被普攻选中（AttackRules 前置拒绝），因此直接走批次验证「掷骰前置早退」。
	var result: Dictionary = CombatResolutionScript.resolve_basic_attack(
		state, attacker, target, 6, false, abilities, SequenceRNG.new([2])
	)
	assert_true(bool(result.get("immune", false)), "shield immune")
	assert_eq(int(result.get("damage", -1)), 0, "no hp lost")
	assert_eq(target.hp, 6, "hp unchanged")
	assert_eq(CoinFlipRulesScript.recorded_events(state).size(), 0, "no coin flip on immune")


func test_jingang_halves_after_out_multiplier() -> void:
	var abilities := _abilities()
	var state = _state()
	_add_luan(state, "player", "p_luan", Vector2i(2, 2))
	var target = _add_unit(state, "enemy", "e_target", Vector2i(2, 3), 200, 1, 3, 1)
	target.add_enhancement(JINGANG)
	var result: Dictionary = _attack(state, "p_luan", "e_target", abilities, SequenceRNG.new([1]))
	assert_true(bool(result.get("ok", false)), "attack ok")
	assert_eq(int(result.get("damage", 0)), 9, "out ×3 = 18, then ceil(18/2)=9")
	assert_eq(target.hp, 191, "200 - 9")
	var event: Dictionary = CoinFlipRulesScript.recorded_events(state)[0]
	assert_eq(int(event.get("damage_after", 0)), 18, "event reports 18 (before halving)")

	# 受击向：卵神带金刚不坏，heads ⌈6/3⌉=2 后再减半 → 1。
	var incoming_state = _state()
	var luan = _add_luan(incoming_state, "enemy", "e_luan", Vector2i(2, 3))
	luan.add_enhancement(JINGANG)
	_add_unit(incoming_state, "player", "p_attacker", Vector2i(2, 2), 200, 6, 1, 1)
	var incoming: Dictionary = _attack(
		incoming_state, "p_attacker", "e_luan", abilities, SequenceRNG.new([1])
	)
	assert_true(bool(incoming.get("ok", false)), "incoming attack ok")
	assert_eq(int(incoming.get("damage", 0)), 1, "2 then ceil(2/2)=1")
	assert_eq(luan.hp, 5, "6 - 1")


func test_damage_cut_is_between_two_flips() -> void:
	var abilities := _abilities()
	var state = _state()
	_add_luan(state, "player", "p_luan", Vector2i(2, 2))
	var target = _add_luan(state, "enemy", "e_luan", Vector2i(2, 3))
	target.set_keyword("damage_cut", 2)
	var result: Dictionary = _attack(
		state, "p_luan", "e_luan", abilities, SequenceRNG.new([1, 1])
	)
	assert_true(bool(result.get("ok", false)), "attack ok")
	assert_eq(int(result.get("damage_cut", 0)), 2, "damage_cut 2")
	var events := CoinFlipRulesScript.recorded_events(state)
	assert_eq(int((events[0] as Dictionary).get("damage_after", 0)), 18, "out 6 -> 18")
	assert_eq(int((events[1] as Dictionary).get("damage_before", 0)), 16, "cut first: 18 - 2 = 16")
	assert_eq(int((events[1] as Dictionary).get("damage_after", 0)), 6, "in ceil(16/3) = 6")


func test_windfury_two_hits_each_flip() -> void:
	var abilities := _abilities()
	var state = _state()
	var attacker = _add_luan(state, "player", "p_luan", Vector2i(2, 2))
	attacker.add_trait("windfury")
	var target = _add_unit(state, "enemy", "e_target", Vector2i(2, 3), 200, 1, 3, 1)
	var first: Dictionary = _attack(state, "p_luan", "e_target", abilities, SequenceRNG.new([1]))
	var second: Dictionary = _attack(state, "p_luan", "e_target", abilities, SequenceRNG.new([2]))
	assert_true(bool(first.get("ok", false)), "first hit ok")
	assert_true(bool(second.get("ok", false)), "second hit ok")
	assert_eq(int(first.get("damage", 0)), 18, "first heads ×3")
	assert_eq(int(second.get("damage", 0)), 2, "second tails ⌈6/3⌉")
	assert_eq(CoinFlipRulesScript.recorded_events(state).size(), 2, "one flip per hit")
	assert_eq(target.hp, 180, "200 - 18 - 2")


func test_summoning_sick_target_still_triggers_incoming_passive() -> void:
	var abilities := _abilities()
	var state = _state()
	var target = _add_luan(state, "enemy", "e_luan", Vector2i(2, 3))
	target.entered_board_this_turn = true
	_add_unit(state, "player", "p_attacker", Vector2i(2, 2), 200, 6, 1, 1)
	var result: Dictionary = _attack(state, "p_attacker", "e_luan", abilities, SequenceRNG.new([2]))
	assert_true(bool(result.get("ok", false)), "attack ok")
	assert_eq(CoinFlipRulesScript.recorded_events(state).size(), 1, "passive not lost to summoning sick")
	assert_eq(int(result.get("damage", 0)), 18, "tails ×3")


func test_copy_inherits_both_passives_via_form_snapshot() -> void:
	var abilities := _abilities()
	var source = _add_luan(_state(), "player", "p_source", Vector2i(0, 7))
	var form: Dictionary = source.snapshot_form()
	var state = _state()
	var copy = _add_unit(state, "player", "p_copy", Vector2i(2, 2), 200, 6, 3, 1)
	copy.apply_form_snapshot(form)
	copy.atk = 6
	copy.hp = 6
	copy.max_hp = 6
	assert_true(copy.abilities.has(OUT_ID), "copy has out passive")
	assert_true(copy.abilities.has(IN_ID), "copy has in passive")
	var target = _add_unit(state, "enemy", "e_target", Vector2i(2, 3), 200, 1, 3, 1)
	var result: Dictionary = _attack(state, "p_copy", "e_target", abilities, SequenceRNG.new([1]))
	assert_true(bool(result.get("ok", false)), "copy attack ok")
	assert_eq(int(result.get("damage", 0)), 18, "copy triggers out passive")
	assert_eq(CoinFlipRulesScript.recorded_events(state).size(), 1, "one flip from copy")


func test_clone_auto_attack_triggers_incoming_passive() -> void:
	var abilities := _abilities()
	var state = _state()
	var clone = _add_unit(state, "player", "p_clone", Vector2i(0, 7), 200, 6, 1, 1)
	clone.shenwai_caster_id = "p_caster"
	clone.shenwai_born_turn = 1
	# 放在分身 5×5 内、敌方英雄（4,0）射程外，保证分身只打到卵神。
	var target = _add_luan(state, "enemy", "e_luan", Vector2i(2, 7))
	# 注入固定反面：分身普攻只有一枚被动2 掷骰，命中后 ×3 = 18。
	state.set_meta(CoinFlipRulesScript.RNG_META, SequenceRNG.new([2]))
	var events: Array = ShenwaiRulesScript.auto_attack(state, "player", null, abilities)
	assert_gt(events.size(), 0, "clone auto attack happened")
	assert_eq(CoinFlipRulesScript.recorded_events(state).size(), 1, "incoming passive triggered")
	assert_true(target.hp <= 0, "tails ×3 = 18, luan dies")


## P3（decisions/0044 §5.1）：真伤普攻照常吃被动1(out) 的 ×3 / ⌈1/3⌉。
## 真伤只跳过 damage_cut（这里给目标挂减伤 2 以验证确实被跳过），不跳过 coin_flip 倍率。
func test_true_damage_basic_attack_still_applies_out_multiplier() -> void:
	var abilities := _abilities()
	# 正面：1★ atk6 → ×3 = 18。
	var heads_state = _state()
	var heads_attacker = _add_luan(heads_state, "player", "p_luan", Vector2i(2, 2))
	var heads_target = _add_unit(
		heads_state, "enemy", "e_target", Vector2i(2, 3), 200, 1, 3, 1
	)
	heads_target.set_keyword("damage_cut", 2)
	var heads: Dictionary = CombatResolutionScript.resolve_basic_attack(
		heads_state, heads_attacker, heads_target, heads_attacker.atk, true,
		abilities, SequenceRNG.new([1])
	)
	assert_true(bool(heads.get("true_damage", false)), "true damage attack")
	assert_eq(int(heads.get("damage_cut", -1)), 0, "true damage skips damage_cut")
	assert_eq(int(heads.get("damage", 0)), 18, "atk 6 ×3 = 18 even on true damage")
	assert_eq(heads_target.hp, 182, "200 - 18, not 200 - 16")
	var heads_events := CoinFlipRulesScript.recorded_events(heads_state)
	assert_eq(heads_events.size(), 1, "one coin flip event on true damage")
	var heads_event: Dictionary = heads_events[0]
	assert_eq(str(heads_event.get("type", "")), "coin_flip_out", "out event type")
	assert_eq(str(heads_event.get("result", "")), "heads", "heads")
	assert_eq(int(heads_event.get("damage_before", 0)), 6, "before 6")
	assert_eq(int(heads_event.get("damage_after", 0)), 18, "after 18")
	# 反面：⌈6/3⌉ = 2。
	var tails_state = _state()
	var tails_attacker = _add_luan(tails_state, "player", "p_luan", Vector2i(2, 2))
	var tails_target = _add_unit(
		tails_state, "enemy", "e_target", Vector2i(2, 3), 200, 1, 3, 1
	)
	var tails: Dictionary = CombatResolutionScript.resolve_basic_attack(
		tails_state, tails_attacker, tails_target, tails_attacker.atk, true,
		abilities, SequenceRNG.new([2])
	)
	assert_true(bool(tails.get("true_damage", false)), "true damage attack")
	assert_eq(int(tails.get("damage", 0)), 2, "ceil(6/3) = 2 on true damage")
	assert_eq(tails_target.hp, 198, "200 - 2")
	var tails_event: Dictionary = CoinFlipRulesScript.recorded_events(tails_state)[0]
	assert_eq(str(tails_event.get("type", "")), "coin_flip_out", "out event type")
	assert_eq(str(tails_event.get("result", "")), "tails", "tails")
	assert_eq(int(tails_event.get("damage_before", 0)), 6, "before 6")
	assert_eq(int(tails_event.get("damage_after", 0)), 2, "after 2")


## P3 的另一侧：被动2(in) 对真伤普攻不触发（方向不同、不矛盾）；damage_cut 也为 0。
func test_true_damage_basic_attack_does_not_trigger_in_passive() -> void:
	var abilities := _abilities()
	var state = _state()
	# 受击方卵神 1★（rarity 3 / star 1），攻击者 rarity 1 / star 1 → in 条件本会满足。
	var target = _add_luan(state, "enemy", "e_luan", Vector2i(2, 3), 1)
	target.set_keyword("damage_cut", 2)
	var attacker = _add_unit(state, "player", "p_attacker", Vector2i(2, 2), 200, 6, 1, 1)
	var result: Dictionary = CombatResolutionScript.resolve_basic_attack(
		state, attacker, target, 6, true, abilities, SequenceRNG.new([2])
	)
	assert_true(bool(result.get("true_damage", false)), "true damage attack")
	assert_eq(int(result.get("damage_cut", -1)), 0, "true damage skips damage_cut")
	assert_eq(int(result.get("damage", 0)), 6, "no in multiplier: raw 6 stays 6")
	assert_eq(target.hp, 0, "6 - 6 = 0, no ×3")
	assert_eq(CoinFlipRulesScript.recorded_events(state).size(), 0, "no coin_flip_in on true damage")


## 被动1（out）方向：目标带圣盾 / 画地为牢护罩时同样前置早退，不掷骰、不产事件。
func test_outgoing_skips_flip_on_divine_shield_and_protection_shield() -> void:
	var abilities := _abilities()
	# 圣盾：攻击方卵神（out 条件本会满足：目标 rarity 3 / star 1 >= 自身 3 / 1）。
	var shield_state = _state()
	_add_luan(shield_state, "player", "p_luan", Vector2i(2, 2))
	var shield_target = _add_luan(shield_state, "enemy", "e_luan", Vector2i(2, 3))
	KeywordRulesScript.add_keyword(shield_target, "divine_shield")
	var blocked: Dictionary = _attack(
		shield_state, "p_luan", "e_luan", abilities, SequenceRNG.new([1])
	)
	assert_true(bool(blocked.get("ok", false)), "outgoing shield attack ok")
	assert_true(bool(blocked.get("blocked", false)), "divine shield blocked")
	assert_false(shield_target.has_trait("divine_shield"), "shield broke")
	assert_eq(shield_target.hp, 6, "shield target hp unchanged")
	assert_eq(
		CoinFlipRulesScript.recorded_events(shield_state).size(), 0,
		"outgoing: no flip on divine shield"
	)
	# 护罩：罩内单位免疫、不掷骰、不产事件（直接走批次覆盖前置早退）。
	var immune_state = _state()
	var attacker = _add_luan(immune_state, "player", "p_luan", Vector2i(2, 2))
	var shield_luan = _add_luan(immune_state, "enemy", "e_luan", Vector2i(2, 3))
	shield_luan.add_timed_effect("protection_shield", "enemy", 3, {"immune_to_damage": true})
	var res: Dictionary = CombatResolutionScript.resolve_basic_attack(
		immune_state, attacker, shield_luan, 6, false, abilities, SequenceRNG.new([1])
	)
	assert_true(bool(res.get("immune", false)), "protection shield immune")
	assert_eq(int(res.get("damage", -1)), 0, "no hp lost")
	assert_eq(shield_luan.hp, 6, "shield luan hp unchanged")
	assert_eq(
		CoinFlipRulesScript.recorded_events(immune_state).size(), 0,
		"outgoing: no flip in protection shield"
	)


## 七十二变复制体按当前 rarity / star 判定条件（非原身值）。
func test_copy_current_rarity_and_star_drive_conditions() -> void:
	var abilities := _abilities()
	var source = _add_luan(_state(), "player", "p_source", Vector2i(0, 7))
	var form: Dictionary = source.snapshot_form()
	# out：复制体当前 rarity 5 / star 2（原身 3 / 1）→ target(3/1) < self，条件不满足、不掷骰。
	var out_state = _state()
	var copy = _add_unit(out_state, "player", "p_copy", Vector2i(2, 2), 6, 6, 3, 1)
	copy.apply_form_snapshot(form)
	copy.rarity = 5
	copy.star = 2
	var target = _add_unit(out_state, "enemy", "e_target", Vector2i(2, 3), 200, 1, 3, 1)
	var no_flip: Dictionary = _attack(out_state, "p_copy", "e_target", abilities, SequenceRNG.new([1]))
	assert_true(bool(no_flip.get("ok", false)), "copy outgoing attack ok")
	assert_eq(
		CoinFlipRulesScript.recorded_events(out_state).size(), 0,
		"current rarity 5 / star 2 blocks out condition"
	)
	assert_eq(int(no_flip.get("damage", 0)), 6, "plain atk 6, no ×3")
	assert_eq(target.hp, 194, "200 - 6")
	# 当前值改回 1 / 1 → 条件重新满足（按当前值实时判定）。
	copy.rarity = 1
	copy.star = 1
	assert_false(
		CoinFlipRulesScript.outgoing(copy, target, abilities).is_empty(),
		"current rarity 1 / star 1 satisfies out condition"
	)
	# in：复制体受击，当前 rarity 5 / star 2；攻击者 4 / 1 → 4<=5 且 1<=2，触发（正面 ceil(6/3)=2）。
	var in_state = _state()
	var in_copy = _add_unit(in_state, "enemy", "e_copy", Vector2i(2, 3), 6, 6, 3, 1)
	in_copy.apply_form_snapshot(form)
	in_copy.rarity = 5
	in_copy.star = 2
	_add_unit(in_state, "player", "p_attacker", Vector2i(2, 2), 60, 6, 4, 1)
	var hit: Dictionary = _attack(in_state, "p_attacker", "e_copy", abilities, SequenceRNG.new([1]))
	assert_true(bool(hit.get("ok", false)), "copy incoming attack ok")
	assert_eq(
		CoinFlipRulesScript.recorded_events(in_state).size(), 1,
		"current rarity 5 / star 2 satisfies in condition"
	)
	assert_eq(int(hit.get("damage", 0)), 2, "heads ceil(6/3) = 2")
	# 当前 rarity 2 / star 1：攻击者 rarity 4 <= 2 不成立 → 不掷骰。
	var low_state = _state()
	var low_copy = _add_unit(low_state, "enemy", "e_copy", Vector2i(2, 3), 60, 6, 3, 1)
	low_copy.apply_form_snapshot(form)
	low_copy.hp = 60
	low_copy.max_hp = 60
	low_copy.rarity = 2
	low_copy.star = 1
	_add_unit(low_state, "player", "p_attacker", Vector2i(2, 2), 60, 6, 4, 1)
	var no_in: Dictionary = _attack(low_state, "p_attacker", "e_copy", abilities, SequenceRNG.new([1]))
	assert_true(bool(no_in.get("ok", false)), "copy incoming low attack ok")
	assert_eq(
		CoinFlipRulesScript.recorded_events(low_state).size(), 0,
		"current rarity 2 blocks in condition"
	)
	assert_eq(int(no_in.get("damage", 0)), 6, "plain atk 6")
	assert_eq(low_copy.hp, 54, "60 - 6")


## 同一 state 重复 start_match：属性与 meta 的旧事件 / 旧 RNG 都不残留累积。
func test_repeated_start_match_clears_events_and_rng() -> void:
	var abilities := _abilities()
	var state = _state()
	var old_event := {"type": "coin_flip_out", "caster_id": "old", "source_id": "old",
		"target_id": "old", "result": "heads", "multiplier_num": 3, "multiplier_den": 1,
		"damage_before": 6, "damage_after": 18, "cell": {"col": 0, "row": 0}}
	CoinFlipRulesScript.record_events(state, [old_event, old_event])
	assert_eq(CoinFlipRulesScript.recorded_seq(state), 2, "two stale events recorded")
	CoinFlipRulesScript.rng_for(state)
	assert_true(state.has_meta(CoinFlipRulesScript.RNG_META), "old rng cached")
	state.shop_pool_seed = 4242
	MatchFlowScript.start_match(state)
	assert_eq(CoinFlipRulesScript.recorded_seq(state), 0, "seq reset after restart")
	assert_eq(CoinFlipRulesScript.recorded_events(state).size(), 0, "events reset after restart")
	assert_eq(int(state.coinflip_seq), 0, "property seq reset")
	assert_eq((state.coinflip_events as Array).size(), 0, "property events reset")
	assert_false(state.has_meta(CoinFlipRulesScript.RNG_META), "old rng meta cleared")
	assert_eq(
		(state.get_meta(CoinFlipRulesScript.EVENTS_META) as Array).size(), 0,
		"meta events reset"
	)
	# 重开后第一次掷骰 seq 从 1 重新计（不接旧 2）。
	_add_luan(state, "player", "p_luan", Vector2i(2, 2))
	_add_unit(state, "enemy", "e_target", Vector2i(2, 3), 200, 1, 3, 1)
	CoinFlipRulesScript.rng_for(state)
	assert_eq(
		CoinFlipRulesScript.recorded_seed(state), 4242 ^ CoinFlipRulesScript.COIN_FLIP_SEED_SALT,
		"rng re-derived from current match seed after restart"
	)
	# 用固定 rng 注入（避免依赖派生序列正反面）；注入前清除缓存让 seed 断言已成立。
	state.set_meta(CoinFlipRulesScript.RNG_META, SequenceRNG.new([1]))
	var result: Dictionary = _attack(state, "p_luan", "e_target", abilities, null)
	assert_true(bool(result.get("ok", false)), "attack after restart ok")
	assert_eq(CoinFlipRulesScript.recorded_seq(state), 1, "seq restarts at 1")
	assert_eq(CoinFlipRulesScript.recorded_events(state).size(), 1, "only new event kept")
