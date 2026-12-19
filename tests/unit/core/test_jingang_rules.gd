extends "res://tests/test_case.gd"

## 猴哥 3★ 强化「金刚不坏之躯」（2026-12-19，用户已确认）：
## - 当前形态有 monkey_enhance_jingang 即生效，不做 origin 绑定（七十二变复制体可用）。
## - 所有来源伤害 max(1, ceil(amount/2))：普攻 / 真伤 / 英雄星级普攻 / 技能 / 反伤。
## - 管线：护罩免疫 → 圣盾 → damage_cut 减 N → 减半 → take_damage（致命判定）→ 反伤/吸血。
## - 与救命毫毛：先减半再判致命（门槛变高）。
## - 三合去重、变身挂起 / 复制 / 变回恢复。

const MatchStateScript = preload("res://core/model/match_state.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const AttackRulesScript = preload("res://core/rules/attack_rules.gd")
const AbilityRulesScript = preload("res://core/rules/ability_rules.gd")
const CombatResolutionScript = preload("res://core/rules/combat_resolution.gd")
const UnitDamageScript = preload("res://core/rules/unit_damage.gd")
const KeywordRulesScript = preload("res://core/rules/keyword_rules.gd")
const ProtectionShieldRulesScript = preload("res://core/rules/protection_shield_rules.gd")
const QishierRulesScript = preload("res://core/rules/qishier_rules.gd")
const DurationRulesScript = preload("res://core/rules/duration_rules.gd")
const MergeRulesScript = preload("res://core/rules/merge_rules.gd")
const StarRulesScript = preload("res://core/rules/star_rules.gd")
const JingangDataScript = preload("res://core/rules/jingang_rules_data.gd")
const HaomaoDataScript = preload("res://core/rules/haomao_rules_data.gd")
const StatusSealRulesScript = preload("res://core/rules/status_seal_rules.gd")

const JINGANG := "monkey_enhance_jingang"
const QISHIER := "monkey_enhance_qishier"
const HAOMAO := "monkey_enhance_haomao"
const HUADI := "monkey_enhance_huadi"
const TREASURE := "dinghai_shenzhen"

const HALVE_EFFECT := {
	"type": "incoming_damage_halve", "rounding": "ceil", "min": 1, "status_seal": "jin"
}


func _hero_def() -> Dictionary:
	return {
		"is_hero": true,
		"rarity": 0,
		"attack_pattern": "any",
		"stats": {"hp": 30, "atk": 1, "mov": 1, "rng": 1},
	}


func _unit_def(hp := 40, atk := 4) -> Dictionary:
	return {
		"rarity": 1,
		"attack_pattern": "any",
		"move_pattern": "any",
		"abilities": ["basic_attack"],
		"stats": {"hp": hp, "atk": atk, "mov": 2, "rng": 1},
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
			"deployment": {"player": {"rows": [6, 7]}, "enemy": {"rows": [0, 1]}},
			"hero_start": {
				"player": {"col": 0, "row": 7},
				"enemy": {"col": 7, "row": 0},
			},
		}
	)
	assert_true(ok, "state setup")
	MatchFlowScript.start_match(state)
	for side in ["player", "enemy"]:
		state.get_player(side).gold = 100
	return state


func _add_unit(state, side: String, unit_id: String, cell: Vector2i, hp := 40, atk := 4):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, "ink_blade", _unit_def(hp, atk), side, cell, 3)
	unit.entry_seq = state.next_entry_seq()
	state.get_player(side).add_unit(unit)
	assert_true(state.board.place(unit_id, cell), "place " + unit_id)
	return unit


func _jingang(unit) -> void:
	unit.add_enhancement(JINGANG)


func _treasures() -> Dictionary:
	return {
		TREASURE: {
			"id": TREASURE,
			"type": "treasure",
			"unique": true,
			"effects": [{"type": "attack_modifier", "damage_type": "true", "range_bonus": 1}],
		},
	}


func _ability(id: String) -> Dictionary:
	if id == QISHIER:
		return {
			"id": QISHIER, "type": "enhancement", "gold_cost": 3, "action_cost": "action",
			"effects": [{"type": "transform", "duration_turns": 3}],
		}
	if id == JINGANG:
		return {
			"id": JINGANG, "type": "enhancement", "gold_cost": 0, "action_cost": "none",
			"effects": [HALVE_EFFECT.duplicate(true)],
		}
	return {}


func _skill(flat: int, percent := 0.0) -> Dictionary:
	var effects: Array = []
	if percent > 0.0:
		effects.append({"type": "damage_max_hp_percent", "percent": percent})
	if flat > 0:
		effects.append({"type": "damage", "flat": flat, "power": 0.0, "damage_type": "magic"})
	return {
		"id": "test_skill", "type": "active", "gold_cost": 0, "action_cost": "action",
		"target": {"selector": "enemy_non_hero", "range": 3},
		"effects": effects,
	}


# --- 取整向量 / 数据入口 ---

func test_halving_rounding_vector_and_floor() -> void:
	var cases := [[1, 1], [2, 1], [3, 2], [4, 2], [5, 3], [0, 0], [-2, 0]]
	for pair in cases:
		assert_eq(
			JingangDataScript.halve(int(pair[0]), HALVE_EFFECT),
			int(pair[1]),
			"ceil halving %d -> %d" % [int(pair[0]), int(pair[1])]
		)
	assert_true(JingangDataScript.is_halve_ability({"effects": [HALVE_EFFECT]}), "effect detected")
	assert_true(JingangDataScript.is_jingang_ability({"effects": [HALVE_EFFECT]}), "alias detected")
	assert_false(JingangDataScript.is_halve_ability({"effects": []}), "no effect")


func test_has_jingang_follows_current_form_not_origin() -> void:
	var state = _state()
	var unit = _add_unit(state, "player", "p_jg", Vector2i(2, 6))
	assert_false(JingangDataScript.has_jingang(unit), "plain unit has no jingang")
	_jingang(unit)
	assert_true(JingangDataScript.has_jingang(unit), "enhancement grants jingang")
	# 无 origin 绑定也能生效（与救命毫毛不同）。
	assert_true(unit.enhancement_origins.is_empty(), "no origin binding required")


# --- 来源：普攻 / 真伤 / 英雄星级普攻 / 技能 ---

func test_basic_attack_halves_reported_and_hp_lost() -> void:
	var state = _state()
	var attacker = _add_unit(state, "player", "a", Vector2i(2, 2), 40, 5)
	var target = _add_unit(state, "enemy", "e", Vector2i(2, 3), 40, 1)
	_jingang(target)
	var result: Dictionary = AttackRulesScript.apply_attack(state, "a", "e")
	assert_true(bool(result.ok), "attack ok")
	assert_eq(int(result.damage), 3, "reported 5 -> ceil(2.5)=3")
	assert_eq(int(result.hp_lost), 3, "hp lost 3")
	assert_eq(target.hp, 37, "40 - 3")
	var events = result.get("events", [])
	var attack_event: Dictionary = events[0]
	assert_true(bool(attack_event.get("jingang_halved", false)) == false, "no flag on attack event by default")


func test_true_damage_still_halved() -> void:
	var state = _state()
	var attacker = _add_unit(state, "player", "a", Vector2i(2, 2), 40, 5)
	attacker.equip_treasure(TREASURE)
	var target = _add_unit(state, "enemy", "e", Vector2i(2, 3), 40, 1)
	_jingang(target)
	var result: Dictionary = AttackRulesScript.apply_attack(state, "a", "e", _treasures())
	assert_true(bool(result.ok), "true-damage attack ok")
	assert_true(bool(result.get("true_damage", false)), "is true damage")
	assert_eq(int(result.damage), 3, "true damage 5 still halved to 3")
	assert_eq(target.hp, 37, "40 - 3")


func test_hero_star_attack_halved() -> void:
	var state = _state()
	var hero = state.get_hero("player")
	var player = state.get_player("player")
	player.shop_level = 5
	var target = _add_unit(state, "enemy", "e", Vector2i(0, 6), 40, 1)
	_jingang(target)
	var result: Dictionary = AttackRulesScript.apply_attack(state, hero.battle_unit_id, "e")
	assert_true(bool(result.ok), "hero attack ok")
	assert_eq(int(result.damage), 3, "hero star 5 -> ceil(2.5)=3")
	assert_eq(target.hp, 37, "40 - 3")


func test_skill_flat_and_percent_damage_halved() -> void:
	var state = _state()
	var caster = _add_unit(state, "player", "caster", Vector2i(3, 5), 40, 4)
	var target = _add_unit(state, "enemy", "e", Vector2i(3, 6), 40, 1)
	_jingang(target)
	var flat: Dictionary = AbilityRulesScript.apply_ability(state, "caster", "e", _skill(3))
	assert_true(bool(flat.ok), "flat skill ok")
	assert_eq(int(flat.damage), 2, "flat 3 -> 2")
	assert_eq(target.hp, 38, "40 - 2")

	var state2 = _state()
	var caster2 = _add_unit(state2, "player", "caster", Vector2i(3, 5), 40, 4)
	var target2 = _add_unit(state2, "enemy", "e", Vector2i(3, 6), 9, 1)
	_jingang(target2)
	var percent: Dictionary = AbilityRulesScript.apply_ability(
		state2, "caster", "e", _skill(0, 0.5)
	)
	assert_true(bool(percent.ok), "percent skill ok")
	# ceil(9*0.5)=5 -> ceil(5/2)=3
	assert_eq(int(percent.damage), 3, "percent 5 -> 3")
	assert_eq(target2.hp, 6, "9 - 3")


# --- 管线顺序：护罩 / 圣盾 / damage_cut / 致命判定 ---

func test_shield_and_divine_shield_take_priority_over_halving() -> void:
	var state = _state()
	var attacker = _add_unit(state, "player", "a", Vector2i(2, 2), 40, 5)
	var target = _add_unit(state, "enemy", "e", Vector2i(2, 3), 40, 1)
	_jingang(target)
	# 画地为牢护罩：完全免疫，减半不参与（罩内单位不可被普攻选中，故直接验伤害入口）。
	assert_true(ProtectionShieldRulesScript.restore_shield(state, {
		"caster_id": "a", "side": "enemy", "target_id": "e",
		"cell": target.pos, "remaining_turns": 5, "max_turns": 5,
	}), "shield restored")
	var hit: Dictionary = UnitDamageScript.apply(target, 5)
	assert_true(bool(hit.get("immune", false)), "immune reported")
	assert_eq(int(hit.applied), 0, "no damage applied")
	assert_eq(target.hp, 40, "shield keeps hp")
	assert_false(bool(hit.get("halved", false)), "halving not involved")

	# 圣盾：先全额挡并破盾，不进入减半。
	var state2 = _state()
	var attacker2 = _add_unit(state2, "player", "a", Vector2i(2, 2), 40, 5)
	var target2 = _add_unit(state2, "enemy", "e", Vector2i(2, 3), 40, 1)
	_jingang(target2)
	KeywordRulesScript.add_keyword(target2, "divine_shield")
	var hit2: Dictionary = UnitDamageScript.apply(target2, 5)
	assert_true(bool(hit2.get("blocked", false)), "divine shield blocks")
	assert_true(bool(hit2.get("shield_broken", false)), "shield broken")
	assert_false(bool(hit2.get("halved", false)), "halving not reached")
	assert_eq(target2.hp, 40, "hp unchanged")


func test_damage_cut_applies_before_halving() -> void:
	var state = _state()
	var attacker = _add_unit(state, "player", "a", Vector2i(2, 2), 40, 5)
	var target = _add_unit(state, "enemy", "e", Vector2i(2, 3), 40, 1)
	_jingang(target)
	target.traits.append("damage_cut")
	target.keyword_stacks["damage_cut"] = 2
	var result: Dictionary = AttackRulesScript.apply_attack(state, "a", "e")
	assert_true(bool(result.ok), "attack ok")
	assert_eq(int(result.get("damage_cut", -1)), 2, "damage_cut removed 2")
	assert_eq(int(result.damage), 2, "effective 3 -> ceil(1.5)=2")
	assert_eq(target.hp, 38, "40 - 2")


func test_haomao_threshold_is_after_halving() -> void:
	# 3 HP + raw 4：先减半 2 → HP 1 存活；若先判致命则会被毫毛救（HP 回满）。
	var state = _state()
	var attacker = _add_unit(state, "player", "a", Vector2i(2, 2), 40, 4)
	var target = _add_unit(state, "enemy", "e", Vector2i(2, 3), 3, 1)
	_jingang(target)
	target.add_enhancement(HAOMAO)
	target.enhancement_origins = {HAOMAO: target.battle_unit_id}
	var result: Dictionary = AttackRulesScript.apply_attack(state, "a", "e")
	assert_true(bool(result.ok), "attack ok")
	assert_false(bool(target.haomao_rescue_pending), "not fatal after halving")
	assert_eq(target.hp, 1, "3 - 2 = 1")

	# 1 HP + raw 6：减半 3 仍致命 → 毫毛拦截救回（回满血）。
	var state2 = _state()
	var attacker2 = _add_unit(state2, "player", "a", Vector2i(2, 2), 40, 6)
	var target2 = _add_unit(state2, "enemy", "e", Vector2i(2, 3), 1, 1)
	target2.def_id = "monkey_king"  # 救命毫毛只认猴哥本人
	_jingang(target2)
	target2.add_enhancement(HAOMAO)
	target2.enhancement_origins = {HAOMAO: target2.battle_unit_id}
	var hit: Dictionary = UnitDamageScript.apply(target2, 6)
	assert_true(bool(hit.get("halved", false)), "halved")
	assert_true(bool(target2.haomao_rescue_pending), "still fatal -> haomao saves")
	assert_eq(target2.hp, int(target2.max_hp), "full hp after rescue")


# --- 七十二变 / 三合 ---

func test_transform_copy_suspend_and_restore() -> void:
	var state = _state()
	var monkey = _add_unit(state, "player", "p_jg", Vector2i(2, 6), 30, 4)
	monkey.add_enhancement(QISHIER)
	_jingang(monkey)
	var plain = _add_unit(state, "enemy", "e_plain", Vector2i(2, 1), 20, 2)
	var abilities := {QISHIER: _ability(QISHIER), JINGANG: _ability(JINGANG)}
	var cast: Dictionary = QishierRulesScript.apply(
		state, monkey.battle_unit_id, plain.battle_unit_id, abilities[QISHIER]
	)
	assert_true(bool(cast.ok), "transform ok: %s" % str(cast.get("error_code", "")))
	assert_false(JingangDataScript.has_jingang(monkey), "original jingang suspended")

	# 复制到带金刚不坏的猴哥：当前形态立刻拥有。
	var state2 = _state()
	var caster = _add_unit(state2, "player", "p_plain", Vector2i(2, 6), 30, 4)
	caster.add_enhancement(QISHIER)
	var template = _add_unit(state2, "enemy", "e_jg", Vector2i(2, 1), 20, 2)
	_jingang(template)
	var cast2: Dictionary = QishierRulesScript.apply(
		state2, caster.battle_unit_id, template.battle_unit_id, abilities[QISHIER]
	)
	assert_true(bool(cast2.ok), "transform onto jingang monkey ok")
	assert_true(JingangDataScript.has_jingang(caster), "copied jingang active")

	# 变回：3 个完整回合后按原身形态恢复（owner = 猴哥方，对手回合结束扣 1）。
	for i in range(3):
		DurationRulesScript.tick_turn_end(state2, "enemy")
	assert_false(caster.is_transformed(), "transform expired")
	assert_false(JingangDataScript.has_jingang(caster), "original plain form restored")
	assert_eq(caster.def_id, "ink_blade", "original def restored")


func test_transform_back_drops_copied_seal_then_reacquire_goes_last() -> void:
	# G1 规则级回归：七十二变复制带「定」的目标 → 变回清除 → 重获排在最后。
	var state = _state()
	var monkey = _add_unit(state, "player", "p_jg", Vector2i(2, 6), 30, 4)
	monkey.add_enhancement(QISHIER)
	var target = _add_unit(state, "enemy", "e_d", Vector2i(2, 1), 20, 2)
	target.add_timed_effect("immobilize", "player", 1)
	StatusSealRulesScript.register(target, StatusSealRulesScript.KEY_DING)
	var abilities := {QISHIER: _ability(QISHIER)}
	var cast: Dictionary = QishierRulesScript.apply(
		state, monkey.battle_unit_id, target.battle_unit_id, abilities[QISHIER]
	)
	assert_true(bool(cast.ok), "transform ok")
	assert_eq(
		StatusSealRulesScript.ordered_keys(monkey),
		[StatusSealRulesScript.KEY_DING],
		"copied ding appended during transform"
	)
	# 3 个对手回合结束：transform 到期变回，目标定身也到期。
	for i in range(3):
		DurationRulesScript.tick_turn_end(state, "enemy")
	assert_false(monkey.is_transformed(), "transform expired")
	assert_true(
		StatusSealRulesScript.ordered_keys(monkey).is_empty(),
		"copied ding not leaked after restore"
	)
	# 原身之后先得「金」再被「定」：顺序按重获先后 = 金左定右。
	StatusSealRulesScript.register(monkey, StatusSealRulesScript.KEY_JIN)
	StatusSealRulesScript.register(monkey, StatusSealRulesScript.KEY_DING)
	assert_eq(
		StatusSealRulesScript.ordered_keys(monkey),
		[StatusSealRulesScript.KEY_JIN, StatusSealRulesScript.KEY_DING],
		"re-acquired ding goes to the right"
	)


func test_merge_dedups_jingang_enhancement() -> void:
	var state = _state()
	var player = state.get_player("player")
	player.ensure_bench()
	var pieces := {"monkey_king": {
		"id": "monkey_king", "rarity": 1, "is_hero": false,
		"flags": {"shop_eligible": true},
		"stats": {"hp": 10, "atk": 3, "mov": 2, "rng": 1},
	}}
	var cells := [Vector2i(1, 7), Vector2i(2, 7), Vector2i(3, 7)]
	for i in cells.size():
		var id := "p_mk_%d" % i
		var unit = BattleUnitScript.new()
		unit.setup_from_data(id, "monkey_king", pieces["monkey_king"], "player", cells[i], 1)
		unit.set_enhancements([JINGANG, "other"])
		StarRulesScript.apply_to_unit(unit, pieces["monkey_king"], state.star_scaling)
		player.add_unit(unit)
		assert_true(state.board.place(id, cells[i]), "place merge source")
	var result: Dictionary = MergeRulesScript.try_merge(state, "player", "monkey_king", 1, pieces)
	assert_true(bool(result.ok), "merge ok")
	var bench = player.bench
	var found: Array = []
	for entry in bench:
		if typeof(entry) == TYPE_DICTIONARY \
			and str(entry.get("piece_id", "")) == "monkey_king":
			found = entry.get("enhancements", [])
	assert_eq((found as Array).size(), 2, "jingang deduped: [other, jingang]")
	assert_eq((found as Array).count(JINGANG), 1, "only one jingang")
