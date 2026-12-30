extends "res://tests/test_case.gd"

## 奶茶妹主动技能「续杯」heal_unit 核心规则（推荐默认，待用户拍板）：
## - 0 金 + 不占行动（免费技能）；每回合每只 1 次；无视召唤失调、已行动照常可放；不置 acted/moved。
## - 1★ 友方非英雄 +5（上限截断）；1★ 英雄不可选 -> ERR_HERO_NOT_ALLOWED；
##   2★ 非英雄 +12 / 英雄 +2；3★ 非英雄回满 / 英雄 +5；满血可放（healed 0 仍成功计已用）。
## - 目标：棋盘存活友方（含自己）；敌方 / 备战席 / 死亡 / 不存在拒绝；罩内不可选；
##   分身 / 七十二变变身中 / 法天象地 作为普通单位可选；隐身友方不拦。
## - 定身（free_skill 被禁）→ ERR_CANNOT_ACT；用过 → ERR_ABILITY_USED_THIS_TURN；失败零副作用。
## - 事件 heal_unit 恰好 11 字段、全量累积 seq == size；start_match 清空。
## - AbilityRules.can_use_free 接 heal_unit 分支；targets() / valid_target_ids() 供 UI 手势。

const MatchStateScript = preload("res://core/model/match_state.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const StarRulesScript = preload("res://core/rules/star_rules.gd")
const HealUnitRulesScript = preload("res://core/rules/heal_unit_rules.gd")
const AbilityRulesScript = preload("res://core/rules/ability_rules.gd")
const ProtectionShieldRulesScript = preload("res://core/rules/protection_shield_rules.gd")
const ConfigScript := preload("res://autoload/config_db.gd")

const STAR_SCALING := {"hp": [1.0, 2.0, 4.0], "atk": [1.0, 2.0, 4.0]}
const ABILITY_ID := "nai_cha_mei_xubei"
const CASTER_ID := "p_ncm"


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


func _ability(db) -> Dictionary:
	return db.get_ability(ABILITY_ID)


func _setup_cast(db, star := 1, caster_pos := Vector2i(2, 6), ally_pos := Vector2i(4, 6)):
	var state = _state()
	var caster = _add_unit(state, db, CASTER_ID, "nai_cha_mei", "player", caster_pos, star)
	var ally = _add_unit(state, db, "p_ally", "pang_zi", "player", ally_pos, 1)
	return {"state": state, "caster": caster, "ally": ally}


func _assert_event_fields(event: Dictionary) -> void:
	assert_eq(event.size(), 11, "heal_unit event exactly 11 fields")
	for field in HealUnitRulesScript.EVENT_FIELDS:
		assert_true(event.has(field), "event has field %s" % field)
	assert_eq(str(event.get("type", "")), "heal_unit", "event type")


func _attach_shield(unit) -> void:
	unit.add_timed_effect("protection_shield", "player", 5, {
		"caster_id": "p_caster", "caster_side": "player",
		"target_id": str(unit.battle_unit_id), "cell": unit.pos, "max_turns": 5,
	})


func _attach_immobilize(unit) -> void:
	unit.add_timed_effect("immobilize", "player", 1, {
		"caster_id": "e_caster", "caster_side": "enemy",
		"blocks": ["move", "attack", "action_skill", "free_skill"],
	})


func test_heal_data_helpers_and_free_action() -> void:
	var db = _load_db()
	assert_eq(db.errors.size(), 0, "no config errors")
	var ability: Dictionary = _ability(db)
	assert_true(HealUnitRulesScript.is_heal_ability(ability), "recognized heal ability")
	assert_false(HealUnitRulesScript.is_heal_ability({}), "empty not heal")
	assert_false(
		HealUnitRulesScript.is_heal_ability({
			"type": "passive", "effects": [{"type": "heal_unit"}],
		}),
		"passive heal_unit rejected"
	)
	assert_true(AbilityRulesScript.is_free_action(ability), "action_cost none is free")
	assert_true(HealUnitRulesScript.allow_hero_for(ability, 1) == false, "1★ no hero")
	assert_true(HealUnitRulesScript.allow_hero_for(ability, 2), "2★ allows hero")
	assert_true(HealUnitRulesScript.allow_hero_for(ability, 3), "3★ allows hero")
	assert_false(HealUnitRulesScript.is_full_heal_for(ability, 1), "1★ not full heal")
	assert_false(HealUnitRulesScript.is_full_heal_for(ability, 2), "2★ not full heal")
	assert_true(HealUnitRulesScript.is_full_heal_for(ability, 3), "3★ full heal")
	assert_eq(HealUnitRulesScript.heal_amount_for(ability, 1, false, 20), 5, "1★ non-hero 5")
	assert_eq(HealUnitRulesScript.heal_amount_for(ability, 1, true, 30), 0, "1★ hero 0")
	assert_eq(HealUnitRulesScript.heal_amount_for(ability, 2, false, 20), 12, "2★ non-hero 12")
	assert_eq(HealUnitRulesScript.heal_amount_for(ability, 2, true, 30), 2, "2★ hero 2")
	assert_eq(HealUnitRulesScript.heal_amount_for(ability, 3, false, 20), 20, "3★ full = max_hp")
	assert_eq(HealUnitRulesScript.heal_amount_for(ability, 3, true, 30), 5, "3★ hero 5")
	db.free()


func test_star1_heals_friendly_non_hero_caps_and_self_and_full_hp() -> void:
	var db = _load_db()
	var ability: Dictionary = _ability(db)
	var ctx = _setup_cast(db, 1)
	var state = ctx["state"]
	var caster = ctx["caster"]
	var ally = ctx["ally"]
	var player = state.get_player("player")
	player.gold = 100
	ally.hp = 2
	var result: Dictionary = HealUnitRulesScript.apply(state, CASTER_ID, "p_ally", ability)
	assert_true(bool(result.get("ok", false)), "1★ heal non-hero ok")
	assert_eq(str(result.get("error_code", "x")), "", "no error code")
	assert_eq(str(result.get("caster_id", "")), CASTER_ID, "result caster_id")
	assert_eq(str(result.get("ability_id", "")), ABILITY_ID, "result ability_id")
	assert_eq(str(result.get("target_id", "")), "p_ally", "result target_id")
	assert_eq(result.get("target_cell", {}), {"col": 4, "row": 6}, "result target_cell")
	assert_eq(int(result.get("star", 0)), 1, "result star")
	assert_eq(int(result.get("hp_before", 0)), 2, "result hp_before")
	assert_eq(int(result.get("hp_after", 0)), 6, "result hp_after capped at 6")
	assert_eq(int(result.get("max_hp", 0)), 6, "result max_hp")
	assert_eq(int(result.get("healed", 0)), 4, "capped heal 4")
	assert_false(bool(result.get("target_is_hero", true)), "target_is_hero false")
	assert_eq(str(result.get("winner", "x")), "", "winner empty")
	var events: Array = result.get("events", [])
	assert_eq(events.size(), 1, "one event")
	var event: Dictionary = events[0]
	_assert_event_fields(event)
	assert_eq(str(event.get("caster_id", "")), CASTER_ID, "event caster")
	assert_eq(str(event.get("ability_id", "")), ABILITY_ID, "event ability_id")
	assert_eq(str(event.get("target_id", "")), "p_ally", "event target_id")
	assert_eq(event.get("target_cell", {}), {"col": 4, "row": 6}, "event target_cell")
	assert_eq(int(event.get("star", 0)), 1, "event star")
	assert_eq(int(event.get("hp_before", 0)), 2, "event hp_before")
	assert_eq(int(event.get("hp_after", 0)), 6, "event hp_after")
	assert_eq(int(event.get("max_hp", 0)), 6, "event max_hp")
	assert_eq(int(event.get("healed", 0)), 4, "event healed")
	assert_false(bool(event.get("target_is_hero", true)), "event target_is_hero false")
	assert_eq(ally.hp, 6, "ally healed to 6")
	assert_eq(state.heal_events.size(), 1, "heal_events appended")
	assert_eq(int(state.heal_seq), 1, "heal_seq 1")
	assert_true(caster.has_free_ability_used(ABILITY_ID), "caster marked used")
	assert_false(caster.has_acted_this_turn, "free skill does not set acted")
	assert_false(caster.moved_this_turn, "free skill does not set moved")
	assert_eq(caster.attacks_made_this_turn, 0, "free skill does not count attacks")
	assert_eq(caster.action_skill_used_this_turn, false, "does not consume action skill quota")
	assert_eq(player.gold, 100, "0 gold cost, gold unchanged")
	assert_false(caster.is_stealthed(), "not stealthed")
	assert_false(caster.has_timed_effect("stealth"), "no stealth attached")

	# 满血施放仍成功（healed=0）并计本回合已用；自愈（目标为自己）。
	var ctx2 = _setup_cast(db, 1, Vector2i(2, 6), Vector2i(4, 6))
	var state2 = ctx2["state"]
	var caster2 = ctx2["caster"]
	var ally2 = ctx2["ally"]
	var full_result: Dictionary = HealUnitRulesScript.apply(state2, CASTER_ID, "p_ally", ability)
	assert_true(bool(full_result.get("ok", false)), "full hp cast still ok")
	assert_eq(int(full_result.get("healed", -1)), 0, "healed 0 at full hp")
	assert_eq(int(full_result.get("hp_after", 0)), 6, "hp stays 6")
	assert_eq(state2.heal_events.size(), 1, "event still recorded")
	assert_true(caster2.has_free_ability_used(ABILITY_ID), "still marked used at full hp")
	var ctx3 = _setup_cast(db, 1, Vector2i(2, 6), Vector2i(4, 6))
	var state3 = ctx3["state"]
	var caster3 = ctx3["caster"]
	caster3.hp = 1
	var self_result: Dictionary = HealUnitRulesScript.apply(state3, CASTER_ID, CASTER_ID, ability)
	assert_true(bool(self_result.get("ok", false)), "self heal allowed")
	assert_eq(int(self_result.get("healed", 0)), 4, "self heal capped 1 -> 5")
	assert_eq(caster3.hp, 5, "caster healed to 5")
	assert_true(bool(self_result.get("target_is_hero", true)) == false, "self not hero")
	db.free()


func test_star1_hero_not_allowed_zero_side_effects() -> void:
	var db = _load_db()
	var ability: Dictionary = _ability(db)
	var ctx = _setup_cast(db, 1)
	var state = ctx["state"]
	var caster = ctx["caster"]
	var hero = state.get_hero("player")
	hero.hp = 20
	var result: Dictionary = HealUnitRulesScript.apply(
		state, CASTER_ID, str(hero.battle_unit_id), ability
	)
	assert_false(bool(result.get("ok", true)), "1★ hero rejected")
	assert_eq(str(result.get("error_code", "")), HealUnitRulesScript.ERR_HERO_NOT_ALLOWED,
		"ERR_HERO_NOT_ALLOWED")
	assert_eq((result.get("events", []) as Array).size(), 0, "no events on failure")
	assert_eq(hero.hp, 20, "hero hp unchanged")
	assert_eq(state.heal_events.size(), 0, "no heal events recorded")
	assert_eq(int(state.heal_seq), 0, "heal_seq stays 0")
	assert_false(caster.has_free_ability_used(ABILITY_ID), "caster not marked used on failure")
	assert_false(
		HealUnitRulesScript.can_target(state, caster, hero, ability), "1★ hero not targetable"
	)
	assert_false(
		HealUnitRulesScript.can_use(state, caster, ability) == false,
		"caster can still use the skill after a rejected target"
	)
	db.free()


func test_star2_non_hero_12_and_hero_2_once_per_turn() -> void:
	var db = _load_db()
	var ability: Dictionary = _ability(db)
	var ctx = _setup_cast(db, 2)
	var state = ctx["state"]
	var caster = ctx["caster"]
	var ally = ctx["ally"]
	ally.max_hp = 24
	ally.hp = 5
	var result: Dictionary = HealUnitRulesScript.apply(state, CASTER_ID, "p_ally", ability)
	assert_true(bool(result.get("ok", false)), "2★ heal non-hero ok")
	assert_eq(int(result.get("healed", 0)), 12, "2★ non-hero +12")
	assert_eq(ally.hp, 17, "5 + 12 = 17")
	assert_eq(int(result.get("star", 0)), 2, "star 2")
	assert_false(bool(result.get("target_is_hero", true)), "non-hero flag")
	# 每回合 1 次：第二次失败且零副作用。
	var second: Dictionary = HealUnitRulesScript.apply(state, CASTER_ID, "p_ally", ability)
	assert_false(bool(second.get("ok", true)), "second cast same turn rejected")
	assert_eq(str(second.get("error_code", "")),
		HealUnitRulesScript.ERR_ABILITY_USED_THIS_TURN, "ERR_ABILITY_USED_THIS_TURN")
	assert_eq(ally.hp, 17, "hp unchanged on failed second cast")
	assert_eq(state.heal_events.size(), 1, "no extra event")
	assert_false(bool(HealUnitRulesScript.can_use(state, caster, ability)), "can_use false when used")
	# 2★ 英雄 +2。
	var ctx2 = _setup_cast(db, 2)
	var state2 = ctx2["state"]
	var hero = state2.get_hero("player")
	hero.hp = 20
	var hero_result: Dictionary = HealUnitRulesScript.apply(
		state2, CASTER_ID, str(hero.battle_unit_id), ability
	)
	assert_true(bool(hero_result.get("ok", false)), "2★ heal hero ok")
	assert_eq(int(hero_result.get("healed", 0)), 2, "2★ hero +2")
	assert_eq(hero.hp, 22, "hero 20 -> 22")
	assert_true(bool(hero_result.get("target_is_hero", false)), "target_is_hero true")
	assert_eq(int(hero_result.get("max_hp", 0)), 30, "hero max_hp 30")
	var hero_event: Dictionary = (hero_result.get("events", []) as Array)[0]
	_assert_event_fields(hero_event)
	assert_true(bool(hero_event.get("target_is_hero", false)), "event hero flag")
	# 英雄上限截断：hp 29 -> 30（只恢复 1）。
	var ctx3 = _setup_cast(db, 2)
	var state3 = ctx3["state"]
	var hero3 = state3.get_hero("player")
	hero3.hp = 29
	var cap_result: Dictionary = HealUnitRulesScript.apply(
		state3, CASTER_ID, str(hero3.battle_unit_id), ability
	)
	assert_true(bool(cap_result.get("ok", false)), "2★ hero cap ok")
	assert_eq(int(cap_result.get("healed", 0)), 1, "hero heal capped at max_hp")
	assert_eq(hero3.hp, 30, "hero clamped to 30")
	db.free()


func test_star3_full_heals_non_hero_and_hero_5() -> void:
	var db = _load_db()
	var ability: Dictionary = _ability(db)
	var ctx = _setup_cast(db, 3)
	var state = ctx["state"]
	var ally = ctx["ally"]
	ally.max_hp = 24
	ally.hp = 7
	var result: Dictionary = HealUnitRulesScript.apply(state, CASTER_ID, "p_ally", ability)
	assert_true(bool(result.get("ok", false)), "3★ full heal ok")
	assert_eq(int(result.get("healed", 0)), 17, "7 -> 24 heals 17")
	assert_eq(ally.hp, 24, "ally full hp 24")
	assert_eq(int(result.get("hp_after", 0)), 24, "result hp_after 24")
	assert_eq(int(result.get("star", 0)), 3, "star 3")
	var ctx2 = _setup_cast(db, 3)
	var state2 = ctx2["state"]
	var hero = state2.get_hero("player")
	hero.hp = 20
	var hero_result: Dictionary = HealUnitRulesScript.apply(
		state2, CASTER_ID, str(hero.battle_unit_id), ability
	)
	assert_true(bool(hero_result.get("ok", false)), "3★ hero heal ok")
	assert_eq(int(hero_result.get("healed", 0)), 5, "3★ hero +5")
	assert_eq(hero.hp, 25, "hero 20 -> 25")
	assert_true(bool(hero_result.get("target_is_hero", false)), "hero flag")
	db.free()


func test_targets_selection_by_star_shield_enemy_self_and_used() -> void:
	var db = _load_db()
	var ability: Dictionary = _ability(db)
	# 1★：含自己 + 友方非英雄；不含英雄、不含敌方。
	var ctx = _setup_cast(db, 1)
	var state = ctx["state"]
	var caster = ctx["caster"]
	_add_unit(state, db, "e_enemy", "pang_zi", "enemy", Vector2i(6, 1), 1)
	var hero = state.get_hero("player")
	var targets1: Dictionary = HealUnitRulesScript.targets(state, caster, ability)
	assert_eq(targets1.size(), 2, "1★ targets = self + normal ally only")
	assert_true(targets1.has(caster.pos), "self included")
	assert_eq(str(targets1.get(caster.pos, "")), CASTER_ID, "self id")
	assert_true(targets1.has(Vector2i(4, 6)), "ally cell included")
	assert_false(targets1.has(hero.pos), "hero excluded at 1★")
	assert_false(targets1.has(Vector2i(6, 1)), "enemy excluded")
	var ids1: Array = HealUnitRulesScript.valid_target_ids(state, caster, ability)
	assert_eq(ids1.size(), 2, "valid_target_ids count")
	assert_true(ids1.has(CASTER_ID) and ids1.has("p_ally"), "valid ids")
	# 2★：含英雄 + 自己；护罩内排除；敌方排除。
	var ctx2 = _setup_cast(db, 2)
	var state2 = ctx2["state"]
	var caster2 = ctx2["caster"]
	var ally2 = ctx2["ally"]
	var hero2 = state2.get_hero("player")
	_add_unit(state2, db, "e_enemy2", "pang_zi", "enemy", Vector2i(6, 1), 1)
	var targets2: Dictionary = HealUnitRulesScript.targets(state2, caster2, ability)
	assert_eq(targets2.size(), 3, "2★ targets = self + ally + hero")
	assert_true(targets2.has(hero2.pos), "hero included at 2★")
	assert_true(targets2.has(caster2.pos), "self included at 2★")
	_attach_shield(ally2)
	assert_true(ProtectionShieldRulesScript.blocks_targeting(ally2), "ally shielded")
	var targets2_shield: Dictionary = HealUnitRulesScript.targets(state2, caster2, ability)
	assert_eq(targets2_shield.size(), 2, "shielded ally excluded")
	assert_false(targets2_shield.has(ally2.pos), "shielded ally cell absent")
	assert_true(targets2_shield.has(hero2.pos), "hero still targetable")
	# 用过之后 targets 返回空；begin_turn 重置后恢复。
	var cast_result: Dictionary = HealUnitRulesScript.apply(
		state2, CASTER_ID, str(hero2.battle_unit_id), ability
	)
	assert_true(bool(cast_result.get("ok", false)), "cast hero at 2★ ok")
	assert_eq(HealUnitRulesScript.targets(state2, caster2, ability).size(), 0,
		"targets empty after used")
	assert_eq(HealUnitRulesScript.valid_target_ids(state2, caster2, ability).size(), 0,
		"valid_target_ids empty after used")
	caster2.begin_turn()
	assert_eq(HealUnitRulesScript.targets(state2, caster2, ability).size(), 2,
		"targets restored after begin_turn (shield still blocks ally)")
	# 定身 / 非己方回合 → targets 空。
	_attach_immobilize(caster2)
	assert_eq(HealUnitRulesScript.targets(state2, caster2, ability).size(), 0,
		"targets empty when immobilized")
	caster2.remove_timed_effects("immobilize")
	state2.active_side = "enemy"
	assert_eq(HealUnitRulesScript.targets(state2, caster2, ability).size(), 0,
		"targets empty when not your turn")
	# 3★：同样含英雄与自己。
	state2.active_side = "player"
	var state3 = _state()
	var caster3 = _add_unit(state3, db, CASTER_ID, "nai_cha_mei", "player", Vector2i(2, 6), 3)
	var hero3 = state3.get_hero("player")
	var targets3: Dictionary = HealUnitRulesScript.targets(state3, caster3, ability)
	assert_eq(targets3.size(), 2, "3★ targets = self + hero")
	assert_true(targets3.has(hero3.pos) and targets3.has(caster3.pos), "3★ hero + self")
	db.free()


func test_invalid_targets_and_errors_zero_side_effects() -> void:
	var db = _load_db()
	var ability: Dictionary = _ability(db)
	# 敌方目标。
	var ctx = _setup_cast(db, 1)
	var state = ctx["state"]
	var caster = ctx["caster"]
	var ally = ctx["ally"]
	var enemy = _add_unit(state, db, "e_pz", "pang_zi", "enemy", Vector2i(6, 1), 1)
	var r_enemy: Dictionary = HealUnitRulesScript.apply(state, CASTER_ID, "e_pz", ability)
	assert_eq(str(r_enemy.get("error_code", "")), HealUnitRulesScript.ERR_INVALID_TARGET,
		"enemy ERR_INVALID_TARGET")
	# 护罩内友方。
	_attach_shield(ally)
	var r_shield: Dictionary = HealUnitRulesScript.apply(state, CASTER_ID, "p_ally", ability)
	assert_eq(str(r_shield.get("error_code", "")), HealUnitRulesScript.ERR_INVALID_TARGET,
		"shielded ally ERR_INVALID_TARGET")
	ally.remove_timed_effects("protection_shield")
	# 不存在 / 空目标。
	assert_eq(
		str(HealUnitRulesScript.apply(state, CASTER_ID, "nope", ability).get("error_code", "")),
		HealUnitRulesScript.ERR_NO_TARGET, "missing target ERR_NO_TARGET"
	)
	assert_eq(
		str(HealUnitRulesScript.apply(state, CASTER_ID, "", ability).get("error_code", "")),
		HealUnitRulesScript.ERR_NO_TARGET, "empty target ERR_NO_TARGET"
	)
	# 备战席不可选（不在 units_by_entry / find_unit）。
	state.get_player("player").set_bench_piece(0, "pang_zi", 1)
	assert_eq(
		str(HealUnitRulesScript.apply(state, CASTER_ID, "p_bench", ability).get("error_code", "")),
		HealUnitRulesScript.ERR_NO_TARGET, "bench not targetable"
	)
	# 死亡目标。
	ally.hp = 0
	ally.pending_death = true
	assert_false(HealUnitRulesScript.can_target(state, caster, ally, ability), "dead not target")
	assert_eq(
		str(HealUnitRulesScript.apply(state, CASTER_ID, "p_ally", ability).get("error_code", "")),
		HealUnitRulesScript.ERR_INVALID_TARGET, "dead target ERR_INVALID_TARGET"
	)
	ally.hp = 6
	ally.pending_death = false
	# 施法者不含该技能。
	var r_no_ability: Dictionary = HealUnitRulesScript.apply(state, "p_ally", CASTER_ID, ability)
	assert_eq(str(r_no_ability.get("error_code", "")), HealUnitRulesScript.ERR_NO_ABILITY,
		"caster without ability ERR_NO_ABILITY")
	# 不存在的施法者。
	assert_eq(
		str(HealUnitRulesScript.apply(state, "ghost", "p_ally", ability).get("error_code", "")),
		HealUnitRulesScript.ERR_NO_CASTER, "missing caster ERR_NO_CASTER"
	)
	# 非 heal 技能。
	var basic_like := {"id": "basic_attack", "type": "basic", "effects": []}
	assert_eq(
		str(HealUnitRulesScript.apply(state, CASTER_ID, "p_ally", basic_like).get("error_code", "")),
		HealUnitRulesScript.ERR_NO_EFFECT, "non-heal ability ERR_NO_EFFECT"
	)
	# 非己方回合。
	state.active_side = "enemy"
	assert_eq(
		str(HealUnitRulesScript.apply(state, CASTER_ID, "p_ally", ability).get("error_code", "")),
		HealUnitRulesScript.ERR_NOT_YOUR_TURN, "wrong turn ERR_NOT_YOUR_TURN"
	)
	state.active_side = "player"
	# 施法者死亡。
	caster.hp = 0
	assert_eq(
		str(HealUnitRulesScript.apply(state, CASTER_ID, "p_ally", ability).get("error_code", "")),
		HealUnitRulesScript.ERR_CANNOT_ACT, "dead caster ERR_CANNOT_ACT"
	)
	assert_eq(caster.hp, 0, "no side effect")
	assert_eq(ally.hp, 6, "ally untouched by all failures")
	assert_false(caster.has_free_ability_used(ABILITY_ID), "never marked used by failures")
	assert_eq(state.heal_events.size(), 0, "no events from failures")
	assert_eq(int(state.heal_seq), 0, "heal_seq 0")
	assert_true(enemy.is_alive(), "enemy untouched")
	db.free()


func test_immobilize_blocks_free_skill() -> void:
	var db = _load_db()
	var ability: Dictionary = _ability(db)
	var ctx = _setup_cast(db, 1)
	var state = ctx["state"]
	var caster = ctx["caster"]
	var ally = ctx["ally"]
	_attach_immobilize(caster)
	assert_false(HealUnitRulesScript.can_use(state, caster, ability),
		"immobilize blocks free skill")
	assert_false(AbilityRulesScript.can_use_free(state, caster, ability),
		"AbilityRules.can_use_free false when immobilized")
	assert_eq(HealUnitRulesScript.targets(state, caster, ability).size(), 0,
		"targets empty when immobilized")
	var result: Dictionary = HealUnitRulesScript.apply(state, CASTER_ID, "p_ally", ability)
	assert_false(bool(result.get("ok", true)), "immobilized cast rejected")
	assert_eq(str(result.get("error_code", "")), HealUnitRulesScript.ERR_CANNOT_ACT,
		"ERR_CANNOT_ACT when immobilized")
	assert_eq(ally.hp, 6, "ally untouched")
	assert_false(caster.has_free_ability_used(ABILITY_ID), "not marked used")
	assert_eq(state.heal_events.size(), 0, "no event")
	# 定身结束后恢复。
	caster.remove_timed_effects("immobilize")
	assert_true(HealUnitRulesScript.can_use(state, caster, ability), "usable after expiry")
	assert_true(AbilityRulesScript.can_use_free(state, caster, ability), "can_use_free true")
	assert_true(bool(HealUnitRulesScript.apply(state, CASTER_ID, "p_ally", ability).get("ok", false)),
		"cast works after immobilize removed")
	db.free()


func test_once_per_turn_free_action_and_ability_rules_integration() -> void:
	var db = _load_db()
	var ability: Dictionary = _ability(db)
	var ctx = _setup_cast(db, 1)
	var state = ctx["state"]
	var caster = ctx["caster"]
	var ally = ctx["ally"]
	ally.hp = 1
	assert_true(AbilityRulesScript.can_use_free(state, caster, ability),
		"AbilityRules.can_use_free true before use")
	# 已行动 / 召唤失调仍可放（免费技能不要求未行动）。
	caster.has_acted_this_turn = true
	caster.moved_this_turn = true
	caster.attacks_made_this_turn = 1
	caster.entered_board_this_turn = true
	caster.summoned_this_turn = true
	assert_true(HealUnitRulesScript.can_use(state, caster, ability),
		"free skill ignores summoning sickness and already-acted")
	var result: Dictionary = HealUnitRulesScript.apply(state, CASTER_ID, "p_ally", ability)
	assert_true(bool(result.get("ok", false)), "cast ok while summoning sick / acted")
	assert_eq(ally.hp, 6, "healed 1 -> 6")
	assert_true(caster.has_acted_this_turn, "acted flag unchanged")
	assert_true(caster.moved_this_turn, "moved flag unchanged")
	assert_true(caster.entered_board_this_turn, "entered_board flag unchanged")
	assert_eq(caster.attacks_made_this_turn, 1, "attacks_made unchanged")
	assert_eq(caster.action_skill_used_this_turn, false, "action skill flag unchanged")
	assert_true(caster.free_ability_used_this_turn.get(ABILITY_ID, false), "used dict set")
	# 第二次失败。
	ally.hp = 1
	var second: Dictionary = HealUnitRulesScript.apply(state, CASTER_ID, "p_ally", ability)
	assert_eq(str(second.get("error_code", "")),
		HealUnitRulesScript.ERR_ABILITY_USED_THIS_TURN, "ERR_ABILITY_USED_THIS_TURN")
	assert_eq(ally.hp, 1, "second cast zero side effect")
	assert_false(AbilityRulesScript.can_use_free(state, caster, ability),
		"AbilityRules.can_use_free false after use")
	# begin_turn 重置（每己方回合 1 次）。
	caster.begin_turn()
	assert_false(caster.has_free_ability_used(ABILITY_ID), "begin_turn clears used")
	assert_true(AbilityRulesScript.can_use_free(state, caster, ability),
		"can_use_free true after begin_turn")
	assert_true(bool(HealUnitRulesScript.apply(state, CASTER_ID, "p_ally", ability).get("ok", false)),
		"cast works again next turn")
	assert_eq(ally.hp, 6, "healed again")
	assert_eq(state.heal_events.size(), 2, "two events total")
	assert_eq(int(state.heal_seq), 2, "heal_seq 2")
	# 新单位 setup_from_data 天然为空。
	var fresh = _add_unit(state, db, "p_fresh", "nai_cha_mei", "player", Vector2i(4, 7), 1)
	assert_false(fresh.has_free_ability_used(ABILITY_ID), "fresh unit not used")
	# MatchFlow.begin_turn 也会重置（对当前方所有单位）。
	MatchFlowScript.begin_turn(state, {}, db.abilities)
	assert_false(caster.has_free_ability_used(ABILITY_ID), "MatchFlow.begin_turn resets used")
	db.free()


func test_special_units_clone_transform_fatian_selectable() -> void:
	var db = _load_db()
	var ability: Dictionary = _ability(db)
	var state = _state()
	var caster = _add_unit(state, db, CASTER_ID, "nai_cha_mei", "player", Vector2i(2, 6), 1)
	var clone = _add_unit(state, db, "p_clone", "monkey_king_clone", "player",
		Vector2i(4, 6), 1, {
			"id": "monkey_king_clone", "rarity": 1,
			"stats": {"hp": 2, "atk": 1, "mov": 1, "rng": 1},
			"abilities": [], "flags": {"summon_only": true},
		})
	clone.hp = 1
	assert_false(clone.is_hero, "clone not hero")
	assert_true(HealUnitRulesScript.can_target(state, caster, clone, ability),
		"clone targetable as normal unit")
	var clone_result: Dictionary = HealUnitRulesScript.apply(state, CASTER_ID, "p_clone", ability)
	assert_true(bool(clone_result.get("ok", false)), "heal clone ok")
	assert_eq(clone.hp, 2, "clone healed 1 -> 2")
	# 七十二变变身中目标按普通单位可选（用新施法者）。
	var state2 = _state()
	var caster2 = _add_unit(state2, db, CASTER_ID, "nai_cha_mei", "player", Vector2i(2, 6), 1)
	var transformed = _add_unit(state2, db, "p_tr", "monkey_king", "player", Vector2i(4, 6), 1, {
		"id": "monkey_king", "rarity": 1,
		"stats": {"hp": 6, "atk": 3, "mov": 2, "rng": 1},
		"abilities": ["basic_attack"],
	})
	transformed.add_timed_effect("transform", "player", 3, {
		"target_unit_id": "x", "target_def_id": "pang_zi", "target_side": "enemy",
		"base_snapshot": {},
	})
	assert_true(transformed.is_transformed(), "target transformed state")
	transformed.hp = 2
	assert_true(HealUnitRulesScript.can_target(state2, caster2, transformed, ability),
		"transformed unit targetable")
	var tr_result: Dictionary = HealUnitRulesScript.apply(state2, CASTER_ID, "p_tr", ability)
	assert_true(bool(tr_result.get("ok", false)), "heal transformed ok")
	assert_eq(transformed.hp, 6, "transformed healed 2 -> 6 capped at 6")
	# 法天象地形态作为普通单位可选。
	var state3 = _state()
	var caster3 = _add_unit(state3, db, CASTER_ID, "nai_cha_mei", "player", Vector2i(2, 6), 1)
	var fatian_unit = _add_unit(state3, db, "p_ft", "monkey_king", "player", Vector2i(4, 6), 1, {
		"id": "monkey_king", "rarity": 1,
		"stats": {"hp": 6, "atk": 3, "mov": 2, "rng": 1},
		"abilities": ["basic_attack"],
	})
	fatian_unit.fatian_active = true
	fatian_unit.fatian_form = {
		"center": fatian_unit.pos, "mult": 5, "base_atk": 3, "base_max_hp": 6,
		"base_hp": 4, "saved_quotas": {}, "footprint_radius": 1,
		"attack_radius": 3, "move_radius": 1,
	}
	fatian_unit.hp = 22
	fatian_unit.max_hp = 30
	assert_true(HealUnitRulesScript.can_target(state3, caster3, fatian_unit, ability),
		"fatian unit targetable")
	var ft_result: Dictionary = HealUnitRulesScript.apply(state3, CASTER_ID, "p_ft", ability)
	assert_true(bool(ft_result.get("ok", false)), "heal fatian unit ok")
	assert_eq(int(ft_result.get("healed", 0)), 5, "1★ heals 5 on fatian panel")
	assert_eq(fatian_unit.hp, 27, "fatian hp 22 -> 27")
	# 隐身友方不拦（只挡敌方指向）。
	var state4 = _state()
	var caster4 = _add_unit(state4, db, CASTER_ID, "nai_cha_mei", "player", Vector2i(2, 6), 1)
	var stealthed = _add_unit(state4, db, "p_stealth", "pang_zi", "player", Vector2i(4, 6), 1)
	stealthed.begin_stealth(3)
	assert_true(HealUnitRulesScript.can_target(state4, caster4, stealthed, ability),
		"stealthed ally still targetable")
	db.free()


func test_heal_does_not_trigger_damage_pipelines_and_events_accumulate() -> void:
	var db = _load_db()
	var ability: Dictionary = _ability(db)
	var ctx = _setup_cast(db, 1)
	var state = ctx["state"]
	var caster = ctx["caster"]
	var ally = ctx["ally"]
	ally.set_keyword("thorns", 5)
	ally.set_keyword("counterattack", 1)
	ally.hp = 2
	caster.set_keyword("thorns", 3)
	var caster_hp_before = caster.hp
	var result: Dictionary = HealUnitRulesScript.apply(state, CASTER_ID, "p_ally", ability)
	assert_true(bool(result.get("ok", false)), "heal ok")
	assert_eq(ally.hp, 6, "ally healed to 6")
	assert_eq(caster.hp, caster_hp_before, "caster hp unchanged (no thorns / counter)")
	assert_eq(int(state.thorns_seq), 0, "no thorns events")
	assert_eq((state.thorns_events as Array).size(), 0, "thorns_events empty")
	assert_eq(int(state.counterattack_seq), 0, "no counterattack events")
	assert_eq((state.counterattack_events as Array).size(), 0, "counterattack_events empty")
	assert_eq(int(state.dodge_seq), 0, "no dodge events")
	assert_eq(int(state.coinflip_seq), 0, "no coin flip events")
	assert_false(ally.pending_death, "target not pending death")
	assert_true(ally.has_trait("thorns"), "thorns untouched")
	# 累积：第二个施法者再治疗一次 → 2 条事件 seq 2。
	var caster2 = _add_unit(state, db, "p_ncm2", "nai_cha_mei", "player", Vector2i(4, 7), 1)
	ally.hp = 1
	var result2: Dictionary = HealUnitRulesScript.apply(state, "p_ncm2", "p_ally", ability)
	assert_true(bool(result2.get("ok", false)), "second healer ok")
	assert_eq(state.heal_events.size(), 2, "heal_events accumulates")
	assert_eq(int(state.heal_seq), 2, "heal_seq == events.size()")
	assert_eq(str((state.heal_events[0] as Dictionary).get("caster_id", "")), CASTER_ID,
		"first event caster")
	assert_eq(str((state.heal_events[1] as Dictionary).get("caster_id", "")), "p_ncm2",
		"second event caster")
	assert_eq(caster2.has_free_ability_used(ABILITY_ID), true, "second caster marked")
	db.free()


func test_start_match_clears_heal_events_and_used() -> void:
	var db = _load_db()
	var ability: Dictionary = _ability(db)
	var ctx = _setup_cast(db, 1)
	var state = ctx["state"]
	var caster = ctx["caster"]
	HealUnitRulesScript.apply(state, CASTER_ID, "p_ally", ability)
	assert_eq(state.heal_events.size(), 1, "one event before reset")
	assert_eq(int(state.heal_seq), 1, "seq 1 before reset")
	assert_true(caster.has_free_ability_used(ABILITY_ID), "used before reset")
	MatchFlowScript.start_match(state)
	assert_eq(state.heal_events.size(), 0, "heal_events cleared on start_match")
	assert_eq(int(state.heal_seq), 0, "heal_seq cleared")
	assert_false(caster.has_free_ability_used(ABILITY_ID),
		"used dict cleared by start_match begin_turn")
	db.free()
