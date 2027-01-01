extends "res://tests/test_case.gd"

const MatchStateScript = preload("res://core/model/match_state.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const SnapshotScript = preload("res://core/net/match_snapshot.gd")
const FormatScript = preload("res://core/net/match_snapshot_format.gd")
const QishierRulesScript = preload("res://core/rules/qishier_rules.gd")
const ProtectionShieldRulesScript = preload("res://core/rules/protection_shield_rules.gd")
const MovementRulesScript = preload("res://core/rules/movement_rules.gd")
const EnhancementRulesScript = preload("res://core/rules/enhancement_rules.gd")
const ActionRulesScript = preload("res://core/rules/action_rules.gd")
const DurationRulesScript = preload("res://core/rules/duration_rules.gd")
const XiaoxueFormatScript = preload("res://core/net/match_snapshot_format_xiaoxue.gd")
const MisTargetRulesScript = preload("res://core/rules/mis_target_rules.gd")
const MisTargetRulesDataScript = preload("res://core/rules/mis_target_rules_data.gd")
const TargetConfusionRulesScript = preload("res://core/rules/target_confusion_rules.gd")
const TargetConfusionRulesDataScript = preload("res://core/rules/target_confusion_rules_data.gd")
const DodgeRulesScript = preload("res://core/rules/dodge_rules.gd")
const LimitedSkillRulesScript = preload("res://core/rules/limited_skill_rules.gd")
const XiyuFormatScript = preload("res://core/net/match_snapshot_format_xiyu.gd")
const XiyuApplyScript = preload("res://core/net/match_snapshot_apply_xiyu.gd")

const HUADI_ID := "monkey_enhance_huadi"
const SANTOU_ID := "monkey_enhance_santou"
const QISHIER_ID := "monkey_enhance_qishier"


func _huadi_ability() -> Dictionary:
	return {
		"id": HUADI_ID,
		"type": "enhancement",
		"gold_cost": 5,
		"action_cost": "action",
		"effects": [{
			"type": "protection_shield",
			"duration_turns": 5,
			"hero_duration_turns": 2,
			"max_per_side": 1,
			"casts_per_turn": 1,
		}],
	}


func _add_shield_fixture(state) -> Dictionary:
	# 施法猴哥 + 友方普通棋子（4,5）；返回 {monkey, ally}
	var player = state.get_player("player")
	player.gold = 100
	var monkey = BattleUnitScript.new()
	monkey.setup_from_data("p_huadi", "monkey_king", {
		"stats": {"hp": 3, "atk": 3, "mov": 2, "rng": 1},
		"rarity": 2,
		"abilities": ["basic_attack", "monkey_somersault_cloud"],
		"traits": ["first_strike"],
	}, "player", Vector2i(3, 6), 1)
	monkey.entry_seq = state.next_entry_seq()
	monkey.set_enhancements([HUADI_ID])
	player.add_unit(monkey)
	assert_true(state.board.place(monkey.battle_unit_id, monkey.pos), "place huadi caster")
	var ally = BattleUnitScript.new()
	ally.setup_from_data("p_ally", "ink_blade", {
		"stats": {"hp": 20, "atk": 4, "mov": 3, "rng": 1},
		"rarity": 1,
		"abilities": ["basic_attack"],
	}, "player", Vector2i(4, 5), 1)
	ally.entry_seq = state.next_entry_seq()
	player.add_unit(ally)
	assert_true(state.board.place(ally.battle_unit_id, ally.pos), "place huadi ally")
	return {"monkey": monkey, "ally": ally}


func _hero_def() -> Dictionary:
	return {
		"is_hero": true,
		"rarity": 0,
		"stats": {"hp": 30, "atk": 1, "mov": 1, "rng": 1},
	}


func _state(max_rounds := 5):
	var state = MatchStateScript.new()
	var ok: bool = state.setup(
		{"first_side": "player", "max_rounds": max_rounds, "heroes": {"player": "h_p", "enemy": "h_e"}},
		{"h_p": _hero_def(), "h_e": _hero_def()},
		{
			"cols": 8,
			"rows": 8,
			"hero_start": {
				"player": {"col": 3, "row": 7},
				"enemy": {"col": 4, "row": 0},
			},
		}
	)
	assert_true(ok, "state setup")
	return state


func test_roundtrip_keeps_turn_state() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	MatchFlowScript.end_turn(state, "player")

	var snapshot := SnapshotScript.capture(state)
	assert_true(SnapshotScript.is_valid(snapshot), "captured snapshot is valid")

	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply snapshot")
	assert_eq(mirror.round, 1, "round")
	assert_eq(mirror.max_rounds, 5, "max_rounds")
	assert_eq(mirror.active_side, "enemy", "active_side")
	assert_eq(mirror.phase, MatchFlowScript.PHASE_TURN_ACTIONS, "phase")
	assert_eq(mirror.winner, "", "winner")


func test_hero_state_is_copied() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	state.get_hero("player").take_damage(7)
	state.get_hero("enemy").take_damage(999)

	var snapshot := SnapshotScript.capture(state)
	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply snapshot")

	var player_hero = mirror.get_hero("player")
	var enemy_hero = mirror.get_hero("enemy")
	assert_eq(player_hero.hp, 23, "player hero hp")
	assert_true(player_hero.is_alive(), "player hero alive")
	assert_false(enemy_hero.is_alive(), "enemy hero dead")
	assert_true(bool(mirror.hero_dead.get("enemy", false)), "enemy hero_dead flag")


func test_gold_and_turn_index_are_copied() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	state.get_player("player").gold = 7
	state.get_player("player").own_turn_index = 3
	state.get_player("enemy").gold = 2
	state.get_player("enemy").own_turn_index = 1
	state.get_player("player").shop_level = 3
	state.get_player("player").shop_upgrade_discount = 2
	state.get_player("enemy").shop_level = 2
	state.get_player("enemy").shop_upgrade_discount = 4

	var snapshot := SnapshotScript.capture(state)
	assert_true(SnapshotScript.is_valid(snapshot), "gold snapshot is valid")
	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply gold snapshot")
	assert_eq(mirror.get_player("player").gold, 7, "player gold copied")
	assert_eq(mirror.get_player("player").own_turn_index, 3, "player turn index copied")
	assert_eq(mirror.get_player("enemy").gold, 2, "enemy gold copied")
	assert_eq(mirror.get_player("enemy").own_turn_index, 1, "enemy turn index copied")
	assert_eq(mirror.get_player("player").shop_level, 3, "player shop level copied")
	assert_eq(mirror.get_player("player").shop_upgrade_discount, 2, "player shop discount copied")
	assert_eq(mirror.get_player("enemy").shop_level, 2, "enemy shop level copied")
	assert_eq(mirror.get_player("enemy").shop_upgrade_discount, 4, "enemy shop discount copied")


func test_match_end_state_is_copied() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	state.get_hero("enemy").take_damage(999)
	MatchFlowScript.end_turn(state, "player")

	var snapshot := SnapshotScript.capture(state)
	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply snapshot")
	assert_eq(mirror.winner, "player", "winner")
	assert_eq(mirror.phase, MatchFlowScript.PHASE_MATCH_END, "phase")


func test_unit_positions_and_action_state_are_copied() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	var hero = state.get_hero("player")
	var from_cell: Vector2i = hero.pos
	var to_cell := Vector2i(3, 6)
	assert_true(state.board.move(from_cell, to_cell), "move hero on host board")
	hero.pos = to_cell
	hero.mark_acted()

	var snapshot := SnapshotScript.capture(state)
	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply movement snapshot")

	var mirror_hero = mirror.get_hero("player")
	assert_eq(mirror_hero.pos, to_cell, "hero position copied")
	assert_true(mirror_hero.has_acted_this_turn, "hero acted flag copied")
	assert_eq(mirror.board.unit_at(from_cell), "", "old cell empty")
	assert_eq(mirror.board.unit_at(to_cell), "player_hero", "new cell occupied")


func test_shop_slots_are_private_per_viewer() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	var player = state.get_player("player")
	var enemy = state.get_player("enemy")
	player.shop_slots = [
		{"piece_id": "ink_blade", "star": 1},
		{},
		{},
		{},
		{},
	]
	player.shop_locked = true
	enemy.shop_slots = [
		{"piece_id": "jade_spirit", "star": 1},
		{},
		{},
		{},
		{},
	]

	var player_snapshot := SnapshotScript.capture(state, "player")
	assert_true(SnapshotScript.is_valid(player_snapshot), "player snapshot valid")
	var player_info: Dictionary = player_snapshot.get("players", {}).get("player", {})
	var enemy_info: Dictionary = player_snapshot.get("players", {}).get("enemy", {})
	assert_true(player_info.has("shop_slots"), "viewer keeps own shop slots")
	assert_false(enemy_info.has("shop_slots"), "opponent shop slots are hidden")
	assert_true(bool(player_info.get("shop_locked", false)), "viewer lock copied")
	assert_false(player_snapshot.has("shop_pool_remaining"), "online snapshot hides pool counts")

	var mirror = _state()
	assert_true(SnapshotScript.apply(player_snapshot, mirror), "apply player snapshot")
	assert_eq(
		str(mirror.get_player("player").shop_slots[0].get("piece_id", "")),
		"ink_blade",
		"own shop copied"
	)
	assert_true(mirror.get_player("player").shop_locked, "own lock copied")
	assert_eq(mirror.get_player("enemy").shop_slots.size(), 0, "opponent slots cleared")

	var enemy_snapshot := SnapshotScript.capture(state, "enemy")
	var enemy_view: Dictionary = enemy_snapshot.get("players", {}).get("enemy", {})
	assert_true(enemy_view.has("shop_slots"), "enemy viewer keeps own shop slots")
	assert_false(
		(enemy_snapshot.get("players", {}).get("player", {}) as Dictionary).has("shop_slots"),
		"enemy must not see player shop"
	)


func test_bench_is_public_and_copied() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	var player = state.get_player("player")
	player.set_bench_piece(0, "ink_blade", 1)
	player.set_bench_piece(3, "jade_spirit", 1)

	var snapshot := SnapshotScript.capture(state, "player")
	assert_true(SnapshotScript.is_valid(snapshot), "bench snapshot valid")
	var player_info: Dictionary = snapshot.get("players", {}).get("player", {})
	var enemy_info: Dictionary = snapshot.get("players", {}).get("enemy", {})
	assert_eq((player_info.get("bench", []) as Array).size(), 8, "bench array has eight slots")
	var bench_entry: Dictionary = player_info.get("bench", [])[0]
	assert_eq(str(bench_entry.get("piece_id", "")), "ink_blade", "player bench is captured")
	assert_eq(int(bench_entry.get("star", 0)), 1, "bench star is captured")
	assert_true(enemy_info.has("bench"), "opponent bench is public")

	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply bench snapshot")
	assert_eq(mirror.get_player("player").bench_piece(3), "jade_spirit", "bench copied to client")
	assert_eq(mirror.get_player("player").bench_star(3), 1, "bench star copied to client")
	assert_eq(mirror.get_player("player").bench_piece(1), "", "empty bench slot stays empty")


func test_chest_bench_and_choices_are_copied_per_viewer() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	var player = state.get_player("player")
	player.set_bench_chest(0, 3)
	player.set_bench_chest(1, 4, ["ink_blade", "jade_spirit"])
	state.pending_chest = {"side": "player", "index": 1}

	var own_snapshot := SnapshotScript.capture(state, "player")
	assert_true(SnapshotScript.is_valid(own_snapshot), "own chest snapshot valid")
	var own_bench: Array = own_snapshot.get("players", {}).get("player", {}).get("bench", [])
	assert_eq(str((own_bench[0] as Dictionary).get("kind", "")), "chest", "chest kind captured")
	assert_eq(int((own_bench[0] as Dictionary).get("rarity", 0)), 3, "chest rarity captured")
	assert_eq((own_bench[1] as Dictionary).get("choices", []), ["ink_blade", "jade_spirit"], "owner sees choices")
	assert_eq(
		int((own_snapshot.get("pending_chest", {}) as Dictionary).get("index", -1)),
		1,
		"pending chest index"
	)

	var opponent_snapshot := SnapshotScript.capture(state, "enemy")
	var enemy_bench: Array = opponent_snapshot.get("players", {}).get("player", {}).get("bench", [])
	assert_eq(str((enemy_bench[1] as Dictionary).get("kind", "")), "chest", "opponent sees chest body")
	assert_false((enemy_bench[1] as Dictionary).has("choices"), "opponent cannot see choices")

	var mirror = _state()
	assert_true(SnapshotScript.apply(own_snapshot, mirror), "apply chest snapshot")
	var mirror_player = mirror.get_player("player")
	assert_true(mirror_player.bench_is_chest(0), "chest applied")
	assert_eq(mirror_player.bench_chest_rarity(0), 3, "chest rarity applied")
	assert_eq(mirror_player.bench_chest_choices(1), ["ink_blade", "jade_spirit"], "choices applied")
	assert_true(mirror.is_pending_chest(), "pending chest applied")
	assert_eq(mirror.pending_chest_index(), 1, "pending chest index applied")


func test_shop_pool_remaining_is_debug_only() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	state.shop_pool.order.clear()
	state.shop_pool.order.append("ink_blade")
	state.shop_pool.initial = {"ink_blade": 21}
	state.shop_pool.remaining = {"ink_blade": 3}

	var debug_snapshot := SnapshotScript.capture(state)
	assert_true(debug_snapshot.has("shop_pool_remaining"), "debug snapshot carries remaining")
	assert_true(SnapshotScript.is_valid(debug_snapshot), "debug snapshot valid")
	assert_eq(bool(debug_snapshot.get("shop_sold_out", {}).get("ink_blade", true)), false, "not sold out")

	var mirror = _state()
	assert_true(SnapshotScript.apply(debug_snapshot, mirror), "apply debug snapshot")
	assert_eq(int(mirror.shop_pool.remaining.get("ink_blade", 0)), 3, "remaining copied")


func test_non_hero_unit_is_created_and_removed() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	var unit = BattleUnitScript.new()
	unit.setup_from_data("p_blade", "ink_blade", {
		"stats": {"hp": 70, "atk": 12, "mov": 3, "rng": 1},
		"rarity": 1,
	}, "player", Vector2i(2, 6))
	state.get_player("player").add_unit(unit)
	assert_true(state.board.place(unit.battle_unit_id, unit.pos), "place normal unit")

	var snapshot := SnapshotScript.capture(state)
	assert_eq(snapshot.get("units", []).size(), 3, "snapshot carries every unit")
	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply unit snapshot")

	var copied = mirror.find_unit("p_blade")
	assert_true(copied != null, "normal unit recreated on client")
	if copied != null:
		assert_eq(copied.def_id, "ink_blade")
		assert_eq(copied.max_hp, 70)
		assert_eq(copied.atk, 12)
		assert_eq(copied.pos, Vector2i(2, 6))
		assert_eq(mirror.board.unit_at(Vector2i(2, 6)), "p_blade")

	state.board.remove_at(unit.pos)
	state.get_player("player").remove_unit(unit.battle_unit_id)
	snapshot = SnapshotScript.capture(state)
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply removal snapshot")
	assert_true(mirror.find_unit("p_blade") == null, "removed unit deleted on client")
	assert_eq(mirror.board.unit_at(Vector2i(2, 6)), "", "removed unit cell cleared")


func test_star_bonuses_and_pending_merge_are_copied() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	var player = state.get_player("player")
	var unit = BattleUnitScript.new()
	unit.setup_from_data("p_star", "ink_blade", {
		"stats": {"hp": 140, "atk": 24, "mov": 3, "rng": 1},
		"rarity": 1,
	}, "player", Vector2i(2, 6), 2, {"hp": 10, "atk": 5})
	player.add_unit(unit)
	assert_true(state.board.place(unit.battle_unit_id, unit.pos), "place starred unit")
	player.set_bench_piece(4, "ink_blade", 2, {"hp": 10, "atk": 5})
	state.pending_merge = {
		"side": "player",
		"piece_id": "ink_blade",
		"star": 2,
		"bonuses": {"hp": 10, "atk": 5},
	}
	state.merge_seq = 3
	state.merge_events = [{
		"side": "player",
		"piece_id": "ink_blade",
		"to_star": 2,
		"kind": "bench",
		"index": 4,
		"sources": [{"kind": "bench", "index": 0, "star": 1}],
	}]

	var snapshot := SnapshotScript.capture(state)
	assert_true(SnapshotScript.is_valid(snapshot), "star snapshot valid")
	var unit_info: Dictionary = {}
	for info in snapshot.get("units", []):
		if str(info.get("id", "")) == "p_star":
			unit_info = info
			break
	assert_eq(int(unit_info.get("star", 0)), 2, "unit star captured")
	assert_eq(int((unit_info.get("bonuses", {}) as Dictionary).get("hp", 0)), 10, "unit bonuses captured")
	var pending: Dictionary = snapshot.get("pending_merge", {})
	assert_eq(str(pending.get("piece_id", "")), "ink_blade", "pending piece captured")
	assert_eq(int(snapshot.get("merge_seq", 0)), 3, "merge seq captured")
	assert_eq((snapshot.get("merge_events", []) as Array).size(), 1, "merge events captured")

	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply star snapshot")
	var copied = mirror.find_unit("p_star")
	if copied != null:
		assert_eq(int(copied.star), 2, "unit star copied")
		assert_eq(int(copied.bonuses.get("hp", 0)), 10, "unit bonuses copied")
	assert_eq(mirror.get_player("player").bench_star(4), 2, "bench star copied")
	assert_true(mirror.is_pending_merge(), "pending merge copied")
	assert_eq(int(mirror.pending_merge.get("star", 0)), 2, "pending star copied")
	assert_eq(int(mirror.merge_seq), 3, "merge seq copied")
	assert_eq(mirror.merge_events.size(), 1, "merge events copied")


func test_keywords_and_attack_state_are_copied() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	var player = state.get_player("player")
	var unit = BattleUnitScript.new()
	unit.setup_from_data("p_root", "huge_root", {
		"stats": {"hp": 10, "atk": 4, "mov": 1, "rng": 1},
		"rarity": 1,
		"traits": ["thorns", "taunt"],
		"keyword_values": {"thorns": 3},
	}, "player", Vector2i(2, 6))
	unit.attacks_made_this_turn = 1
	unit.moved_this_turn = true
	player.add_unit(unit)
	assert_true(state.board.place(unit.battle_unit_id, unit.pos), "place keyword unit")
	player.set_bench_piece(0, "huge_root", 1, {}, [], 0, {"thorns": 2, "divine_shield": 1})
	state.pending_merge = {
		"side": "player",
		"piece_id": "huge_root",
		"star": 2,
		"bonuses": {},
		"enhancements": [],
		"keywords": {"thorns": 4, "windfury": 1},
	}

	var snapshot := SnapshotScript.capture(state, "player")
	assert_true(SnapshotScript.is_valid(snapshot), "keyword snapshot valid")
	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply keyword snapshot")

	var copied = mirror.find_unit("p_root")
	assert_true(copied != null, "keyword unit copied")
	if copied != null:
		assert_eq(copied.keyword_value("thorns"), 3, "thorns value copied")
		assert_true(copied.has_trait("taunt"), "taunt copied")
		assert_eq(copied.attacks_made_this_turn, 1, "attacks made copied")
		assert_true(copied.moved_this_turn, "moved flag copied")
	var bench_keywords: Dictionary = mirror.get_player("player").bench_keywords(0)
	assert_eq(int(bench_keywords.get("thorns", 0)), 2, "bench thorns copied")
	assert_eq(int(bench_keywords.get("divine_shield", 0)), 1, "bench shield copied")
	assert_eq(
		int((mirror.pending_merge.get("keywords", {}) as Dictionary).get("thorns", 0)),
		4,
		"pending thorns copied"
	)


func test_ability_events_are_copied() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	state.ability_seq = 2
	state.ability_events = [{
		"type": "ability_used",
		"caster_id": "player_hero",
		"ability_id": "hero_ink_general_skill",
		"target_id": "e_blade",
		"target_cell": Vector2i(4, 4),
		"damage": 35,
		"target_hp": 35,
	}]

	var snapshot := SnapshotScript.capture(state)
	assert_true(SnapshotScript.is_valid(snapshot), "ability snapshot valid")
	assert_eq(int(snapshot.get("ability_seq", 0)), 2, "ability seq captured")
	assert_eq((snapshot.get("ability_events", []) as Array).size(), 1, "ability events captured")

	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply ability snapshot")
	assert_eq(int(mirror.ability_seq), 2, "ability seq copied")
	assert_eq(mirror.ability_events.size(), 1, "ability events copied")
	assert_eq(
		mirror.ability_events[0].get("target_cell", Vector2i.ZERO),
		Vector2i(4, 4),
		"target cell copied"
	)


func test_ability_bonuses_are_copied() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	var hero = state.get_hero("player")
	hero.ability_bonuses["hero_jade_sovereign_skill"] = 2

	var snapshot := SnapshotScript.capture(state)
	assert_true(SnapshotScript.is_valid(snapshot), "ability bonus snapshot valid")
	var unit_info: Dictionary = {}
	for info in snapshot.get("units", []):
		if str(info.get("id", "")) == str(hero.battle_unit_id):
			unit_info = info
			break
	assert_eq(
		int((unit_info.get("ability_bonuses", {}) as Dictionary).get("hero_jade_sovereign_skill", 0)),
		2, "ability bonus captured"
	)

	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply ability bonus snapshot")
	var copied = mirror.get_hero("player")
	assert_eq(copied.ability_bonus("hero_jade_sovereign_skill"), 2, "ability bonus copied")
	assert_eq(copied.ability_bonus("hero_ink_general_skill"), 0, "missing ability defaults to 0")


func test_cloud_state_and_enhancements_are_copied() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	var player = state.get_player("player")
	var unit = BattleUnitScript.new()
	unit.setup_from_data("p_cloud", "monkey_king", {
		"stats": {"hp": 3, "atk": 3, "mov": 2, "rng": 1},
		"rarity": 1,
		"abilities": ["basic_attack", "monkey_somersault_cloud"],
		"traits": ["first_strike"],
	}, "player", Vector2i(2, 0), 1)
	unit.cloud_used_this_turn = true
	unit.begin_stealth(4)
	unit.set_enhancements(["monkey_enhance_yinshen"])
	player.add_unit(unit)
	assert_true(state.board.place(unit.battle_unit_id, unit.pos), "place cloud unit")
	player.set_bench_piece(
		3, "monkey_king", 1, {}, ["monkey_enhance_huoyan"], 2
	)
	state.cloud_seq = 4
	state.cloud_events = [{
		"type": "cloud_used",
		"caster_id": "p_cloud",
		"ability_id": "monkey_somersault_cloud",
		"from_cell": Vector2i(2, 0),
		"to_cell": Vector2i(5, 7),
		"enhancement_id": "monkey_enhance_yinshen",
	}]

	var snapshot := SnapshotScript.capture(state)
	assert_true(SnapshotScript.is_valid(snapshot), "cloud snapshot valid")
	var unit_info: Dictionary = {}
	for info in snapshot.get("units", []):
		if str(info.get("id", "")) == "p_cloud":
			unit_info = info
			break
	assert_true(bool(unit_info.get("cloud_used", false)), "cloud used captured")
	assert_eq(int(unit_info.get("stealth", 0)), 4, "stealth captured")
	assert_eq(
		(unit_info.get("enhancements", []) as Array).size(), 1,
		"unit enhancements captured"
	)
	assert_eq(unit_info.get("traits", []), ["first_strike"], "unit traits captured")
	assert_eq(int(snapshot.get("cloud_seq", 0)), 4, "cloud seq captured")
	var players: Dictionary = snapshot.get("players", {})
	var player_info: Dictionary = players.get("player", {})
	var bench: Array = player_info.get("bench", [])
	assert_eq(
		((bench[3] as Dictionary).get("enhancements", []) as Array).size(), 1,
		"bench enhancements captured"
	)
	assert_eq(int((bench[3] as Dictionary).get("stealth", 0)), 2, "bench stealth captured")

	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply cloud snapshot")
	var copied = mirror.find_unit("p_cloud")
	assert_true(copied != null, "cloud unit copied")
	if copied != null:
		assert_true(copied.cloud_used_this_turn, "cloud used copied")
		assert_eq(copied.active_stealth_turns(), 4, "stealth copied")
		assert_true(copied.has_enhancement("monkey_enhance_yinshen"), "unit enhanced copied")
		assert_true(copied.has_trait("first_strike"), "unit traits copied")
	assert_eq(
		mirror.get_player("player").bench_enhancements(3),
		["monkey_enhance_huoyan"],
		"bench enhancement copied"
	)
	assert_eq(mirror.get_player("player").bench_stealth(3), 2, "bench stealth copied")
	assert_eq(int(mirror.cloud_seq), 4, "cloud seq copied")
	assert_eq(
		mirror.cloud_events[0].get("to_cell", Vector2i.ZERO),
		Vector2i(5, 7),
		"cloud to-cell copied"
	)


func test_huoyan_mark_and_events_are_copied() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	var player = state.get_player("player")
	var monkey = BattleUnitScript.new()
	monkey.setup_from_data("p_huoyan", "monkey_king", {
		"stats": {"hp": 3, "atk": 3, "mov": 2, "rng": 1},
		"rarity": 1,
		"abilities": ["basic_attack", "monkey_somersault_cloud"],
		"traits": ["truesight"],
	}, "player", Vector2i(2, 5), 1)
	monkey.set_enhancements(["monkey_enhance_huoyan"])
	monkey.begin_mark("e_target", 5)
	monkey.huoyan_used_this_turn = true
	player.add_unit(monkey)
	assert_true(state.board.place(monkey.battle_unit_id, monkey.pos), "place huoyan unit")
	var enemy = BattleUnitScript.new()
	enemy.setup_from_data("e_target", "ink_blade", {
		"stats": {"hp": 10, "atk": 3, "mov": 2, "rng": 1},
		"rarity": 1,
	}, "enemy", Vector2i(2, 4), 1)
	state.get_player("enemy").add_unit(enemy)
	assert_true(state.board.place(enemy.battle_unit_id, enemy.pos), "place target")
	state.huoyan_seq = 2
	state.huoyan_events = [{
		"type": "huoyan_used",
		"caster_id": "p_huoyan",
		"target_id": "e_target",
		"revealed": true,
		"mark_turns": 6,
	}]

	var snapshot := SnapshotScript.capture(state)
	assert_true(SnapshotScript.is_valid(snapshot), "huoyan snapshot valid")
	var unit_info: Dictionary = {}
	for info in snapshot.get("units", []):
		if str(info.get("id", "")) == "p_huoyan":
			unit_info = info
			break
	assert_eq(str(unit_info.get("mark_target", "")), "e_target", "mark target captured")
	assert_eq(int(unit_info.get("mark_turns", 0)), 5, "mark turns captured")
	assert_true(bool(unit_info.get("huoyan_used", false)), "huoyan used captured")
	assert_eq(int(snapshot.get("huoyan_seq", 0)), 2, "huoyan seq captured")

	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply huoyan snapshot")
	var copied = mirror.find_unit("p_huoyan")
	assert_true(copied != null, "huoyan unit copied")
	if copied != null:
		assert_eq(copied.mark_target_id(), "e_target", "mark target copied")
		assert_eq(copied.mark_remaining_turns(), 5, "mark turns copied")
		assert_true(copied.huoyan_used_this_turn, "huoyan used copied")
	assert_eq(int(mirror.huoyan_seq), 2, "huoyan seq copied")
	assert_eq(
		str(mirror.huoyan_events[0].get("target_id", "")), "e_target",
		"huoyan event copied"
	)


func test_duplicate_enhancements_are_rejected() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	var snapshot := SnapshotScript.capture(state)
	(snapshot["units"] as Array)[0]["enhancements"] = ["e1", "e1"]
	assert_false(SnapshotScript.is_valid(snapshot), "duplicate enhancements invalid")


func test_invalid_snapshot_rejected() -> void:
	var mirror = _state()
	var bad_format := SnapshotScript.capture(mirror)
	bad_format["format"] = 999
	assert_false(SnapshotScript.is_valid(bad_format), "wrong format")
	assert_false(SnapshotScript.apply(bad_format, mirror), "wrong format apply")

	var bad_side := SnapshotScript.capture(mirror)
	bad_side["active_side"] = "nobody"
	assert_false(SnapshotScript.is_valid(bad_side), "wrong side")

	var bad_round := SnapshotScript.capture(mirror)
	bad_round["round"] = 0
	assert_false(SnapshotScript.is_valid(bad_round), "round must be >= 1")

	var bad_players := SnapshotScript.capture(mirror)
	bad_players["players"] = {
		"player": {"gold": "many", "own_turn_index": 1, "shop_level": 1, "shop_upgrade_discount": 0},
	}
	assert_false(SnapshotScript.is_valid(bad_players), "gold must be numeric")

	var bad_shop := SnapshotScript.capture(mirror)
	bad_shop["players"]["player"]["shop_level"] = "star"
	assert_false(SnapshotScript.is_valid(bad_shop), "shop level must be numeric")

	assert_false(SnapshotScript.is_valid({}), "empty snapshot")


func test_transform_state_is_captured_and_copied() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	state.get_player("player").gold = 100
	var monkey = BattleUnitScript.new()
	monkey.setup_from_data("p_t", "monkey_king", {
		"stats": {"hp": 3, "atk": 3, "mov": 2, "rng": 1},
		"rarity": 1,
		"abilities": ["basic_attack", "monkey_somersault_cloud"],
	}, "player", Vector2i(2, 5), 1)
	monkey.entry_seq = state.next_entry_seq()
	monkey.set_enhancements(["monkey_enhance_qishier"])
	state.get_player("player").add_unit(monkey)
	state.board.place(monkey.battle_unit_id, monkey.pos)
	var blade = BattleUnitScript.new()
	blade.setup_from_data("e_t", "ink_blade", {
		"stats": {"hp": 10, "atk": 4, "mov": 2, "rng": 1},
		"rarity": 2,
		"abilities": ["basic_attack", "ink_veil"],
	}, "enemy", Vector2i(2, 4), 1)
	blade.entry_seq = state.next_entry_seq()
	blade.hp = 6
	blade.begin_stealth(2)
	state.get_player("enemy").add_unit(blade)
	state.board.place(blade.battle_unit_id, blade.pos)
	var ability := {
		"id": "monkey_enhance_qishier",
		"type": "enhancement",
		"gold_cost": 3,
		"action_cost": "action",
		"effects": [{"type": "transform", "duration_turns": 3}],
	}
	monkey.add_trait("truesight")
	assert_true(bool(QishierRulesScript.apply(state, "p_t", "e_t", ability).get("ok", false)), "transform")
	var snapshot := SnapshotScript.capture(state)
	assert_true(SnapshotScript.is_valid(snapshot), "transform snapshot valid")
	var unit_info: Dictionary = {}
	for info in snapshot.get("units", []):
		if str(info.get("id", "")) == "p_t":
			unit_info = info
			break
	assert_eq(str(unit_info.get("def_id", "")), "ink_blade", "copied def captured")
	assert_eq(int(unit_info.get("hp", 0)), 6, "copied current hp captured")
	assert_eq(int(unit_info.get("stealth", 0)), 2, "copied active stealth captured")
	var transform_info = unit_info.get("transform", {})
	assert_eq(str(transform_info.get("original_def_id", "")), "monkey_king", "original captured")
	assert_eq(int(transform_info.get("remaining_turns", 0)), 3, "remaining captured")
	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply transform snapshot")
	var copied = mirror.find_unit("p_t")
	assert_true(copied != null and copied.is_transformed(), "mirror transformed")
	if copied != null:
		assert_eq(str(copied.def_id), "ink_blade", "mirror copied def")
		assert_eq(copied.hp, 6, "mirror copied hp")
		assert_eq(copied.active_stealth_turns(), 2, "mirror copied stealth")
		assert_eq(copied.original_def_id(), "monkey_king", "mirror original identity")
		assert_eq(copied.transform_remaining_turns(), 3, "mirror remaining")

func test_treasure_state_is_copied_publicly() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	var player = state.get_player("player")
	var unit = BattleUnitScript.new()
	unit.setup_from_data("p_treasure", "monkey_king", {
		"stats": {"hp": 3, "atk": 3, "mov": 2, "rng": 1},
		"rarity": 1,
		"abilities": ["basic_attack", "monkey_somersault_cloud"],
		"traits": ["first_strike"],
	}, "player", Vector2i(3, 6), 1)
	unit.treasure_id = "dinghai_shenzhen"
	player.add_unit(unit)
	assert_true(state.board.place(unit.battle_unit_id, unit.pos), "place treasure unit")
	player.set_bench_piece(2, "monkey_king", 2, {}, [], 0, {}, "dinghai_shenzhen")
	state.pending_merge = {
		"side": "player",
		"piece_id": "monkey_king",
		"star": 2,
		"bonuses": {},
		"enhancements": [],
		"treasure_id": "dinghai_shenzhen",
	}
	state.cloud_seq = 2
	state.cloud_events = [{
		"type": "cloud_used",
		"caster_id": "p_treasure",
		"ability_id": "monkey_somersault_cloud",
		"from_cell": Vector2i(3, 0),
		"to_cell": Vector2i(3, 6),
		"enhancement_id": "monkey_enhance_yinshen",
		"enhancement_added": true,
		"treasure_id": "dinghai_shenzhen",
		"treasure_equipped": true,
	}]

	var snapshot := SnapshotScript.capture(state)
	assert_eq(int(snapshot.get("format", 0)), 37, "snapshot format 37")
	assert_true(SnapshotScript.is_valid(snapshot), "treasure snapshot valid")
	var unit_info: Dictionary = {}
	for info in snapshot.get("units", []):
		if str(info.get("id", "")) == "p_treasure":
			unit_info = info
			break
	assert_eq(str(unit_info.get("treasure_id", "")), "dinghai_shenzhen", "unit treasure captured")
	var bench: Array = snapshot.get("players", {}).get("player", {}).get("bench", [])
	assert_eq(str((bench[2] as Dictionary).get("treasure_id", "")), "dinghai_shenzhen",
		"bench treasure captured")
	assert_eq(str((snapshot.get("pending_merge", {}) as Dictionary).get("treasure_id", "")),
		"dinghai_shenzhen", "pending merge treasure captured")
	var events: Array = snapshot.get("cloud_events", [])
	assert_eq(str((events[0] as Dictionary).get("treasure_id", "")), "dinghai_shenzhen",
		"cloud event treasure captured")

	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply treasure snapshot")
	var copied = mirror.find_unit("p_treasure")
	assert_true(copied != null, "treasure unit copied")
	if copied != null:
		assert_eq(copied.treasure_id, "dinghai_shenzhen", "mirror treasure copied")
	assert_eq(mirror.get_player("player").bench_treasure(2), "dinghai_shenzhen",
		"mirror bench treasure copied")
	assert_eq(str((mirror.pending_merge as Dictionary).get("treasure_id", "")),
		"dinghai_shenzhen", "mirror pending treasure copied")

	var bad = snapshot.duplicate(true)
	bad.get("units", [])[0]["treasure_id"] = 123
	assert_false(SnapshotScript.is_valid(bad), "non-string treasure_id rejected")


func test_ground_treasure_roundtrip_is_public_and_validated() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	var pos := Vector2i(4, 4)
	assert_true(state.board.place_ground_treasure(
		"dinghai_shenzhen", pos, ["monkey_enhance_yinshen", "monkey_enhance_huoyan"]
	), "place ground treasure")
	var snapshot := SnapshotScript.capture(state)
	assert_true(SnapshotScript.is_valid(snapshot), "ground treasure snapshot valid")
	var grounds: Array = snapshot.get("ground_treasures", [])
	assert_eq(grounds.size(), 1, "ground treasure captured")
	var entry: Dictionary = grounds[0]
	assert_eq(int(entry.get("col", -1)), pos.x, "ground col")
	assert_eq(int(entry.get("row", -1)), pos.y, "ground row")
	assert_eq(str(entry.get("treasure_id", "")), "dinghai_shenzhen", "ground treasure id")
	assert_eq((entry.get("enhancements", []) as Array).size(), 2, "retained enhancements captured")

	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply ground treasure snapshot")
	var restored: Dictionary = mirror.board.ground_treasure_at(pos)
	assert_eq(str(restored.get("treasure_id", "")), "dinghai_shenzhen", "ground restored")
	assert_eq((restored.get("enhancements", []) as Array).size(), 2, "enhancements restored")
	assert_true(mirror.board.is_occupied(pos), "ground occupies cell on client")
	assert_eq(mirror.board.unit_at(pos), "", "ground is not a unit on client")

	var same_cell = snapshot.duplicate(true)
	same_cell.get("ground_treasures", [])[0]["col"] = 3
	same_cell.get("ground_treasures", [])[0]["row"] = 7
	assert_false(SnapshotScript.is_valid(same_cell), "ground on unit cell rejected")
	var dup = snapshot.duplicate(true)
	dup["ground_treasures"].append((snapshot["ground_treasures"] as Array)[0].duplicate(true))
	assert_false(SnapshotScript.is_valid(dup), "duplicate ground cell rejected")
	var empty_id = snapshot.duplicate(true)
	empty_id.get("ground_treasures", [])[0]["treasure_id"] = ""
	assert_false(SnapshotScript.is_valid(empty_id), "empty ground treasure id rejected")


func test_protection_shield_state_and_events_roundtrip() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	var fixture := _add_shield_fixture(state)
	var monkey = fixture["monkey"]
	var ally = fixture["ally"]
	var result: Dictionary = ProtectionShieldRulesScript.apply(
		state, monkey.battle_unit_id, ally.battle_unit_id, _huadi_ability()
	)
	assert_true(bool(result.get("ok", false)), "host shield cast ok")

	var snapshot := SnapshotScript.capture(state)
	assert_eq(int(snapshot.get("format", 0)), 37, "shield snapshot format 37")
	assert_true(SnapshotScript.is_valid(snapshot), "shield snapshot valid")
	var shields: Array = snapshot.get("protection_shields", [])
	assert_eq(shields.size(), 1, "one active shield captured")
	var entry: Dictionary = shields[0]
	assert_eq(str(entry.get("caster_id", "")), "p_huadi", "caster captured")
	assert_eq(str(entry.get("side", "")), "player", "owner side captured")
	assert_eq(str(entry.get("owner_side", "")), "player", "owner_side captured")
	assert_eq(str(entry.get("target_id", "")), "p_ally", "target captured")
	assert_eq(str(entry.get("target_side", "")), "player", "target side captured")
	assert_eq(int(entry.get("col", -1)), 4, "shield col captured")
	assert_eq(int(entry.get("row", -1)), 5, "shield row captured")
	assert_eq(int(entry.get("remaining_turns", 0)), 5, "remaining turns captured")
	assert_eq(int(entry.get("max_turns", 0)), 5, "max turns captured")
	assert_false(bool(entry.get("is_hero_shield", true)), "normal shield flag captured")
	assert_eq(str(entry.get("enhancement_id", "")), HUADI_ID, "enhancement id captured")
	var player_info: Dictionary = snapshot.get("players", {}).get("player", {})
	assert_eq(int(player_info.get("protection_shield_casts_this_turn", -1)), 1,
		"casts this turn captured")
	assert_eq(int(snapshot.get("shield_seq", 0)), 1, "shield seq captured")
	var shield_events: Array = snapshot.get("shield_events", [])
	assert_eq(shield_events.size(), 1, "shield events captured")
	var cast_event: Dictionary = shield_events[0]
	assert_eq(str(cast_event.get("type", "")), "shield_cast", "cast event type")
	assert_eq(str(cast_event.get("target_id", "")), "p_ally", "cast event target")
	assert_eq(cast_event.get("target_cell", Vector2i.ZERO), Vector2i(4, 5),
		"cast event cell")
	assert_eq(int(cast_event.get("remaining_turns", 0)), 5, "cast event remaining")

	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply shield snapshot")
	var copied_ally = mirror.find_unit("p_ally")
	assert_true(copied_ally != null and ProtectionShieldRulesScript.is_shielded(copied_ally),
		"mirror target shielded")
	assert_true(ProtectionShieldRulesScript.blocks_targeting(copied_ally),
		"mirror target blocks targeting")
	var mirror_info: Dictionary = ProtectionShieldRulesScript.active_shield(mirror, "player")
	assert_eq(str(mirror_info.get("target_id", "")), "p_ally", "mirror active shield target")
	assert_eq(mirror_info.get("cell", Vector2i.ZERO), Vector2i(4, 5), "mirror shield cell")
	assert_eq(int(mirror_info.get("remaining_turns", 0)), 5, "mirror shield remaining")
	assert_false(bool(mirror_info.get("is_hero_shield", true)), "mirror hero flag")
	assert_eq(str(mirror_info.get("enhancement_id", "")), HUADI_ID, "mirror enhancement")
	assert_eq(int(mirror.get_player("player").protection_shield_casts_this_turn), 1,
		"mirror casts copied")
	assert_eq(int(mirror.shield_seq), 1, "mirror shield seq copied")
	assert_eq(str((mirror.shield_events[0] as Dictionary).get("type", "")), "shield_cast",
		"mirror shield event copied")

	# 目标走出罩格（普通移动）：罩提前结束，事件同步；施放次数保持已用。
	var destination := Vector2i(4, 4)
	assert_true(MovementRulesScript.move_unit(
		state.board, ally, destination, {}, state
	), "host ally moves out of shield cell")
	assert_eq(ProtectionShieldRulesScript.all_active_shields(state).size(), 0,
		"host shield ended on move")
	assert_eq(int(state.shield_seq), 2, "move increments shield seq")
	var ended_event: Dictionary = state.shield_events[0]
	assert_eq(str(ended_event.get("type", "")), "shield_ended", "ended event type")
	assert_eq(str(ended_event.get("reason", "")), "moved", "ended event reason")
	assert_eq(str(ended_event.get("target_id", "")), "p_ally", "ended event target")
	assert_eq(int(state.get_player("player").protection_shield_casts_this_turn), 1,
		"cast count stays consumed after shield ends")

	var after_move := SnapshotScript.capture(state)
	assert_true(SnapshotScript.is_valid(after_move), "after-move snapshot valid")
	assert_eq((after_move.get("protection_shields", []) as Array).size(), 0,
		"no shields after move")
	assert_eq(int(after_move.get("shield_seq", 0)), 2, "after-move shield seq")
	assert_eq(
		str((((after_move.get("shield_events", []) as Array)[0]) as Dictionary).get("reason", "")),
		"moved", "after-move ended reason captured"
	)
	assert_true(SnapshotScript.apply(after_move, mirror), "apply after-move snapshot")
	var mirror_after = mirror.find_unit("p_ally")
	assert_false(ProtectionShieldRulesScript.is_shielded(mirror_after),
		"mirror stale shield cleared")
	assert_eq(int(mirror.shield_seq), 2, "mirror after-move seq")
	assert_eq(int(mirror.get_player("player").protection_shield_casts_this_turn), 1,
		"mirror cast count stays consumed")
	assert_eq(
		str((mirror.shield_events[0] as Dictionary).get("reason", "")),
		"moved", "mirror ended event reason"
	)


func test_hero_protection_shield_copies_two_turn_duration() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	var fixture := _add_shield_fixture(state)
	var monkey = fixture["monkey"]
	var hero_id := str(state.get_hero("player").battle_unit_id)
	var result: Dictionary = ProtectionShieldRulesScript.apply(
		state, monkey.battle_unit_id, hero_id, _huadi_ability()
	)
	assert_true(bool(result.get("ok", false)), "hero shield cast ok")
	var snapshot := SnapshotScript.capture(state)
	assert_true(SnapshotScript.is_valid(snapshot), "hero shield snapshot valid")
	var entry: Dictionary = (snapshot.get("protection_shields", []) as Array)[0]
	assert_true(bool(entry.get("is_hero_shield", false)), "hero shield flag captured")
	assert_eq(int(entry.get("remaining_turns", 0)), 2, "hero shield 2 turns captured")
	assert_eq(int(entry.get("max_turns", 0)), 2, "hero shield max 2 captured")
	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply hero shield snapshot")
	var mirror_hero = mirror.get_hero("player")
	assert_true(ProtectionShieldRulesScript.is_shielded(mirror_hero), "mirror hero shielded")
	var mirror_info: Dictionary = ProtectionShieldRulesScript.active_shield_on(mirror, mirror_hero)
	assert_eq(int(mirror_info.get("remaining_turns", 0)), 2, "mirror hero remaining")
	assert_true(bool(mirror_info.get("is_hero_shield", false)), "mirror hero flag")


func test_invalid_protection_shields_are_rejected() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	var fixture := _add_shield_fixture(state)
	var monkey = fixture["monkey"]
	var ally = fixture["ally"]
	assert_true(bool(ProtectionShieldRulesScript.apply(
		state, monkey.battle_unit_id, ally.battle_unit_id, _huadi_ability()
	).get("ok", false)), "shield fixture cast ok")
	var snapshot := SnapshotScript.capture(state)
	assert_true(SnapshotScript.is_valid(snapshot), "base shield snapshot valid")

	var bad_target = snapshot.duplicate(true)
	bad_target["protection_shields"][0]["target_id"] = "nobody"
	assert_false(SnapshotScript.is_valid(bad_target), "unknown shield target rejected")

	var dead_target = snapshot.duplicate(true)
	for info in dead_target["units"]:
		if str(info.get("id", "")) == "p_ally":
			info["alive"] = false
			info["hp"] = 0
	assert_false(SnapshotScript.is_valid(dead_target), "dead shield target rejected")

	var bad_side = snapshot.duplicate(true)
	bad_side["protection_shields"][0]["side"] = "nobody"
	assert_false(SnapshotScript.is_valid(bad_side), "unknown shield side rejected")

	var bad_owner = snapshot.duplicate(true)
	bad_owner["protection_shields"][0]["owner_side"] = "enemy"
	assert_false(SnapshotScript.is_valid(bad_owner), "mismatched owner_side rejected")

	var bad_target_side = snapshot.duplicate(true)
	bad_target_side["protection_shields"][0]["target_side"] = "enemy"
	assert_false(SnapshotScript.is_valid(bad_target_side), "mismatched target_side rejected")

	var bad_cell = snapshot.duplicate(true)
	bad_cell["protection_shields"][0]["col"] = 0
	assert_false(SnapshotScript.is_valid(bad_cell), "shield cell mismatch rejected")

	var bad_remaining = snapshot.duplicate(true)
	bad_remaining["protection_shields"][0]["remaining_turns"] = 0
	assert_false(SnapshotScript.is_valid(bad_remaining), "zero remaining turns rejected")

	var bad_max = snapshot.duplicate(true)
	bad_max["protection_shields"][0]["max_turns"] = 4
	assert_false(SnapshotScript.is_valid(bad_max), "max_turns below remaining rejected")

	var too_many = snapshot.duplicate(true)
	too_many["protection_shields"][0]["remaining_turns"] = 13
	too_many["protection_shields"][0]["max_turns"] = 13
	assert_false(SnapshotScript.is_valid(too_many), "remaining over max turns rejected")

	var bad_hero_flag = snapshot.duplicate(true)
	bad_hero_flag["protection_shields"][0]["is_hero_shield"] = true
	assert_false(SnapshotScript.is_valid(bad_hero_flag), "normal unit marked hero shield rejected")

	var bad_hero_type = snapshot.duplicate(true)
	bad_hero_type["protection_shields"][0]["is_hero_shield"] = 1
	assert_false(SnapshotScript.is_valid(bad_hero_type), "non-bool hero flag rejected")

	var bad_enhancement = snapshot.duplicate(true)
	bad_enhancement["protection_shields"][0]["enhancement_id"] = ""
	assert_false(SnapshotScript.is_valid(bad_enhancement), "empty enhancement id rejected")

	var bad_caster = snapshot.duplicate(true)
	bad_caster["protection_shields"][0]["caster_id"] = 7
	assert_false(SnapshotScript.is_valid(bad_caster), "non-string caster rejected")

	var bad_effect = snapshot.duplicate(true)
	bad_effect["protection_shields"][0]["effect_id"] = "x"
	assert_false(SnapshotScript.is_valid(bad_effect), "non-numeric effect id rejected")

	var missing_field = snapshot.duplicate(true)
	missing_field["protection_shields"][0].erase("owner_side")
	assert_false(SnapshotScript.is_valid(missing_field), "missing owner_side rejected")

	var duplicate = snapshot.duplicate(true)
	duplicate["protection_shields"].append(
		(snapshot["protection_shields"] as Array)[0].duplicate(true)
	)
	assert_false(SnapshotScript.is_valid(duplicate), "duplicate shield target rejected")

	var bad_list = snapshot.duplicate(true)
	bad_list["protection_shields"] = {}
	assert_false(SnapshotScript.is_valid(bad_list), "non-array shields rejected")

	var bad_casts = snapshot.duplicate(true)
	bad_casts["players"]["player"]["protection_shield_casts_this_turn"] = -1
	assert_false(SnapshotScript.is_valid(bad_casts), "negative shield casts rejected")

	var bad_casts_type = snapshot.duplicate(true)
	bad_casts_type["players"]["player"]["protection_shield_casts_this_turn"] = "one"
	assert_false(SnapshotScript.is_valid(bad_casts_type), "non-numeric shield casts rejected")

	var bad_seq = snapshot.duplicate(true)
	bad_seq["shield_seq"] = "x"
	assert_false(SnapshotScript.is_valid(bad_seq), "non-numeric shield seq rejected")

	var bad_events = snapshot.duplicate(true)
	bad_events["shield_events"] = {}
	assert_false(SnapshotScript.is_valid(bad_events), "non-array shield events rejected")


func test_stale_shield_is_cleared_when_snapshot_has_none() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	var initial := SnapshotScript.capture(state)
	assert_true(SnapshotScript.is_valid(initial), "initial snapshot valid")
	var mirror = _state()
	assert_true(SnapshotScript.apply(initial, mirror), "apply initial snapshot")

	var fixture := _add_shield_fixture(state)
	assert_true(bool(ProtectionShieldRulesScript.apply(
		state, fixture["monkey"].battle_unit_id, fixture["ally"].battle_unit_id, _huadi_ability()
	).get("ok", false)), "cast shield")
	var shielded := SnapshotScript.capture(state)
	assert_true(SnapshotScript.apply(shielded, mirror), "apply shielded snapshot")
	assert_eq(ProtectionShieldRulesScript.all_active_shields(mirror).size(), 1,
		"mirror has shield before reset")
	assert_true(SnapshotScript.apply(initial, mirror), "apply older snapshot without shields")
	assert_eq(ProtectionShieldRulesScript.all_active_shields(mirror).size(), 0,
		"mirror stale shield cleared")
	assert_eq(int(mirror.shield_seq), 0, "mirror shield seq reset")
	assert_eq(mirror.shield_events.size(), 0, "mirror shield events reset")


func _santou_ability() -> Dictionary:
	return {
		"id": SANTOU_ID,
		"type": "enhancement",
		"gold_cost": 0,
		"action_cost": "none",
		"effects": [{
			"type": "action_quota",
			"quotas": ["move", "attack", "action_skill"],
		}],
	}


func _qishier_ability() -> Dictionary:
	return {
		"id": QISHIER_ID,
		"type": "enhancement",
		"gold_cost": 3,
		"action_cost": "action",
		"effects": [{"type": "transform", "duration_turns": 3}],
	}


func _find_unit_info(snapshot: Dictionary, unit_id: String) -> Dictionary:
	for info in snapshot.get("units", []):
		if typeof(info) == TYPE_DICTIONARY and str(info.get("id", "")) == unit_id:
			return info
	return {}


func _add_santou_fixture(state) -> Dictionary:
	var player = state.get_player("player")
	player.gold = 100
	var monkey = BattleUnitScript.new()
	monkey.setup_from_data("p_santou", "monkey_king", {
		"stats": {"hp": 3, "atk": 3, "mov": 2, "rng": 1},
		"rarity": 1,
		"abilities": ["basic_attack", "monkey_somersault_cloud"],
		"traits": ["first_strike"],
	}, "player", Vector2i(2, 6), 1)
	monkey.entry_seq = state.next_entry_seq()
	monkey.set_enhancements([SANTOU_ID])
	EnhancementRulesScript.apply_traits(
		monkey, monkey.enhancements, {SANTOU_ID: _santou_ability()}
	)
	player.add_unit(monkey)
	assert_true(state.board.place(monkey.battle_unit_id, monkey.pos), "place santou monkey")
	var plain = BattleUnitScript.new()
	plain.setup_from_data("p_plain", "ink_blade", {
		"stats": {"hp": 20, "atk": 4, "mov": 2, "rng": 1},
		"rarity": 1,
		"abilities": ["basic_attack"],
	}, "player", Vector2i(4, 6), 1)
	plain.entry_seq = state.next_entry_seq()
	player.add_unit(plain)
	assert_true(state.board.place(plain.battle_unit_id, plain.pos), "place plain unit")
	assert_true(ActionRulesScript.uses_separate_quotas(monkey), "fixture monkey uses quotas")
	assert_false(ActionRulesScript.uses_separate_quotas(plain), "fixture plain default rule")
	return {"monkey": monkey, "plain": plain}


func test_santou_action_quotas_and_skill_used_roundtrip() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	var fixture := _add_santou_fixture(state)
	var monkey = fixture["monkey"]
	var plain = fixture["plain"]
	monkey.moved_this_turn = true

	# 回合中段：只用了移动额度；配额类别仍公开为三个 true。
	var mid := SnapshotScript.capture(state)
	assert_eq(int(mid.get("format", 0)), 37, "santou snapshot format 37")
	assert_true(SnapshotScript.is_valid(mid), "mid-turn santou snapshot valid")
	var mid_info := _find_unit_info(mid, "p_santou")
	assert_eq(mid_info.get("action_quotas", {}),
		{"move": true, "attack": true, "action_skill": true},
		"santou quotas captured")
	assert_false(bool(mid_info.get("action_skill_used", true)),
		"action skill unused captured false")
	var mirror = _state()
	assert_true(SnapshotScript.apply(mid, mirror), "apply mid-turn santou snapshot")
	var copied = mirror.find_unit("p_santou")
	assert_true(copied != null, "mirrored monkey exists")
	if copied == null:
		return
	assert_eq(copied.action_quotas,
		{"move": true, "attack": true, "action_skill": true},
		"mirror quotas copied")
	assert_true(ActionRulesScript.uses_separate_quotas(copied), "mirror uses quotas")
	assert_false(ActionRulesScript.can_move(copied), "mirror move spent")
	assert_true(ActionRulesScript.can_attack(copied), "mirror attack still available")
	assert_true(ActionRulesScript.can_use_action_skill(copied), "mirror skill still available")
	assert_false(copied.action_skill_used_this_turn, "mirror skill flag false mid-turn")
	assert_true(ActionRulesScript.can_act(copied), "mirror still actionable mid-turn")

	# 同回合：移动 + 普攻 + 一个耗行动主动技能 全部用尽（顺序任意）。
	monkey.mark_attack()
	monkey.mark_action_skill_used()
	plain.moved_this_turn = true
	var snapshot := SnapshotScript.capture(state)
	assert_true(SnapshotScript.is_valid(snapshot), "exhausted santou snapshot valid")
	var monkey_info := _find_unit_info(snapshot, "p_santou")
	assert_true(bool(monkey_info.get("action_skill_used", false)),
		"action skill used captured true")
	assert_eq(int(monkey_info.get("attacks_made", 0)), 1, "attacks made captured")
	assert_true(bool(monkey_info.get("moved", false)), "moved captured")
	var plain_info := _find_unit_info(snapshot, "p_plain")
	assert_true((plain_info.get("action_quotas", {"x": 1}) as Dictionary).is_empty(),
		"plain unit has empty quotas")
	assert_false(bool(plain_info.get("action_skill_used", true)),
		"plain unit skill flag false")
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply exhausted santou snapshot")
	var copied_after = mirror.find_unit("p_santou")
	assert_true(copied_after.action_skill_used_this_turn, "mirror skill used flag updated")
	assert_true(copied_after.moved_this_turn, "mirror moved flag updated")
	assert_false(ActionRulesScript.can_move(copied_after), "mirror move quota spent")
	assert_false(ActionRulesScript.can_attack(copied_after), "mirror attack quota spent")
	assert_false(ActionRulesScript.can_use_action_skill(copied_after),
		"mirror action skill quota spent")
	assert_false(ActionRulesScript.can_act(copied_after), "mirror no quota left")
	var copied_plain = mirror.find_unit("p_plain")
	assert_true(copied_plain.action_quotas.is_empty(), "mirror plain quotas empty")
	assert_false(ActionRulesScript.uses_separate_quotas(copied_plain),
		"mirror plain falls back to default rule")
	assert_false(copied_plain.action_skill_used_this_turn, "mirror plain skill flag false")


func test_missing_action_fields_default_and_clear_stale() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	var fixture := _add_santou_fixture(state)
	var monkey = fixture["monkey"]
	monkey.mark_action_skill_used()
	var snapshot := SnapshotScript.capture(state)
	assert_true(SnapshotScript.is_valid(snapshot), "full santou snapshot valid")

	# 缺少新字段的旧/裁剪快照仍合法，应用时清空镜像旧值并回落默认规则。
	var stripped := snapshot.duplicate(true)
	var info := _find_unit_info(stripped, "p_santou")
	info.erase("action_quotas")
	info.erase("action_skill_used")
	assert_true(SnapshotScript.is_valid(stripped), "missing action fields snapshot valid")
	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "seed mirror with santou state")
	var seeded = mirror.find_unit("p_santou")
	assert_true(ActionRulesScript.uses_separate_quotas(seeded), "seeded mirror uses quotas")
	assert_true(seeded.action_skill_used_this_turn, "seeded mirror skill used")
	assert_true(SnapshotScript.apply(stripped, mirror), "apply snapshot missing action fields")
	var cleared = mirror.find_unit("p_santou")
	assert_true(cleared.action_quotas.is_empty(), "stale action quotas cleared")
	assert_false(cleared.action_skill_used_this_turn, "stale action skill used cleared")
	assert_false(ActionRulesScript.uses_separate_quotas(cleared), "mirror back to default rule")

	# 合法子集（只声明部分类别）与应用。
	var subset := snapshot.duplicate(true)
	var subset_info := _find_unit_info(subset, "p_santou")
	subset_info["action_quotas"] = {"move": true}
	assert_true(SnapshotScript.is_valid(subset), "quota subset snapshot valid")
	var subset_mirror = _state()
	assert_true(SnapshotScript.apply(subset, subset_mirror), "apply quota subset snapshot")
	var subset_unit = subset_mirror.find_unit("p_santou")
	assert_eq(subset_unit.action_quotas, {"move": true}, "quota subset copied")
	assert_false(ActionRulesScript.can_attack(subset_unit), "missing attack quota unavailable")
	assert_false(ActionRulesScript.can_use_action_skill(subset_unit),
		"missing action skill quota unavailable")

	# 非法形状全部拒绝。
	var invalid_quotas: Array = [
		123,
		[],
		{"move": 1},
		{"move": "yes"},
		{"unknown": true},
		{"move": true, "unknown": true},
		{"move": true, "attack": true, "action_skill": true, "extra": true},
		{"action_skill": null},
	]
	for bad_value in invalid_quotas:
		var bad := snapshot.duplicate(true)
		var bad_quotas_info := _find_unit_info(bad, "p_santou")
		bad_quotas_info["action_quotas"] = bad_value
		assert_false(SnapshotScript.is_valid(bad),
			"invalid action_quotas rejected: %s" % str(bad_value))
	var invalid_used: Array = ["yes", 1, 0, [], {}]
	for bad_used in invalid_used:
		var bad := snapshot.duplicate(true)
		var bad_used_info := _find_unit_info(bad, "p_santou")
		bad_used_info["action_skill_used"] = bad_used
		assert_false(SnapshotScript.is_valid(bad),
			"invalid action_skill_used rejected: %s" % str(bad_used))


func _add_transform_santou_fixture(state, target_has_santou: bool) -> Dictionary:
	var player = state.get_player("player")
	player.gold = 100
	var monkey = BattleUnitScript.new()
	monkey.setup_from_data("p_t", "monkey_king", {
		"stats": {"hp": 3, "atk": 3, "mov": 2, "rng": 1},
		"rarity": 1,
		"abilities": ["basic_attack", "monkey_somersault_cloud"],
		"traits": ["first_strike"],
	}, "player", Vector2i(2, 5), 1)
	monkey.entry_seq = state.next_entry_seq()
	monkey.set_enhancements([SANTOU_ID, QISHIER_ID])
	var abilities := {SANTOU_ID: _santou_ability(), QISHIER_ID: _qishier_ability()}
	EnhancementRulesScript.apply_traits(monkey, monkey.enhancements, abilities)
	player.add_unit(monkey)
	assert_true(state.board.place(monkey.battle_unit_id, monkey.pos), "place transform monkey")
	var target = BattleUnitScript.new()
	target.setup_from_data("e_t", "ink_blade", {
		"stats": {"hp": 10, "atk": 4, "mov": 2, "rng": 1},
		"rarity": 2,
		"abilities": ["basic_attack", "ink_veil"],
	}, "enemy", Vector2i(2, 4), 1)
	target.entry_seq = state.next_entry_seq()
	if target_has_santou:
		target.set_enhancements([SANTOU_ID])
		EnhancementRulesScript.apply_traits(target, target.enhancements, abilities)
	state.get_player("enemy").add_unit(target)
	assert_true(state.board.place(target.battle_unit_id, target.pos), "place transform target")
	return {"monkey": monkey, "target": target}


func test_santou_form_quotas_follow_transform_and_restore() -> void:
	# 1) 变成没有三头六臂的目标：本回合剩余额度立即失去（快照空配额）；变回恢复。
	var state = _state()
	MatchFlowScript.start_match(state)
	var fixture := _add_transform_santou_fixture(state, false)
	var monkey = fixture["monkey"]
	assert_true(bool(QishierRulesScript.apply(
		state, "p_t", "e_t", _qishier_ability()
	).get("ok", false)), "transform into non-santou target")
	assert_true(monkey.action_quotas.is_empty(), "host loses quotas when target lacks santou")
	assert_true(monkey.action_skill_used_this_turn, "transform cast spends action skill quota")
	assert_false(ActionRulesScript.uses_separate_quotas(monkey),
		"host transformed falls back to default action rule")
	var during := SnapshotScript.capture(state)
	assert_true(SnapshotScript.is_valid(during), "transformed snapshot valid")
	var during_info := _find_unit_info(during, "p_t")
	assert_true(during_info.has("transform"), "transform info captured")
	assert_true((during_info.get("action_quotas", {"x": 1}) as Dictionary).is_empty(),
		"transformed snapshot has empty quotas")
	assert_true(bool(during_info.get("action_skill_used", false)),
		"transformed snapshot keeps action skill used")
	var mirror = _state()
	assert_true(SnapshotScript.apply(during, mirror), "apply transformed snapshot")
	var mirrored = mirror.find_unit("p_t")
	assert_true(mirrored != null and mirrored.is_transformed(), "mirror transformed")
	assert_true(mirrored.action_quotas.is_empty(), "mirror transformed quotas cleared")
	assert_false(ActionRulesScript.uses_separate_quotas(mirrored),
		"mirror transformed uses default rule")
	assert_true(mirrored.action_skill_used_this_turn, "mirror keeps action skill used")

	for i in 3:
		DurationRulesScript.tick_turn_end(state, "enemy")
	assert_false(monkey.is_transformed(), "host restored from transform")
	assert_eq(monkey.action_quotas,
		{"move": true, "attack": true, "action_skill": true},
		"host restore recovers original quotas")
	assert_true(monkey.action_skill_used_this_turn,
		"action skill used state not reset by restore")
	var restored := SnapshotScript.capture(state)
	assert_true(SnapshotScript.is_valid(restored), "restored snapshot valid")
	assert_true(SnapshotScript.apply(restored, mirror), "apply restored snapshot")
	var mirror_restored = mirror.find_unit("p_t")
	assert_true(mirror_restored != null and not mirror_restored.is_transformed(),
		"mirror restored from transform")
	assert_eq(mirror_restored.action_quotas,
		{"move": true, "attack": true, "action_skill": true},
		"mirror restore recovers quotas")
	assert_true(ActionRulesScript.uses_separate_quotas(mirror_restored),
		"mirror restored uses quotas")
	assert_true(mirror_restored.action_skill_used_this_turn,
		"mirror restore keeps action skill used")

	# 2) 变成也拥有三头六臂的目标：保留复制到的额度，已用技能额度不重置。
	var state2 = _state()
	MatchFlowScript.start_match(state2)
	var fixture2 := _add_transform_santou_fixture(state2, true)
	var monkey2 = fixture2["monkey"]
	assert_true(bool(QishierRulesScript.apply(
		state2, "p_t", "e_t", _qishier_ability()
	).get("ok", false)), "transform into santou target")
	assert_eq(monkey2.action_quotas,
		{"move": true, "attack": true, "action_skill": true},
		"host copies santou quotas")
	assert_true(ActionRulesScript.uses_separate_quotas(monkey2),
		"host transformed uses copied quotas")
	assert_true(monkey2.action_skill_used_this_turn,
		"action skill spent by transform cast")
	assert_false(ActionRulesScript.can_use_action_skill(monkey2),
		"copied action skill quota already spent")
	assert_true(ActionRulesScript.can_move(monkey2), "copied move quota available")
	assert_true(ActionRulesScript.can_attack(monkey2), "copied attack quota available")
	var snapshot2 := SnapshotScript.capture(state2)
	assert_true(SnapshotScript.is_valid(snapshot2), "transformed-with-santou snapshot valid")
	var mirror2 = _state()
	assert_true(SnapshotScript.apply(snapshot2, mirror2), "apply transformed-with-santou snapshot")
	var mirrored2 = mirror2.find_unit("p_t")
	assert_eq(mirrored2.action_quotas,
		{"move": true, "attack": true, "action_skill": true},
		"mirror copies santou quotas")
	assert_true(mirrored2.action_skill_used_this_turn, "mirror copied skill used")
	assert_false(ActionRulesScript.can_use_action_skill(mirrored2),
		"mirror copied action skill quota spent")
	assert_true(ActionRulesScript.can_move(mirrored2), "mirror copied move quota available")
	assert_true(ActionRulesScript.can_attack(mirrored2), "mirror copied attack quota available")


# ---------------------------------------------------------------------------
# 定身术（format 22）：units[].immobilized_turns、immobilize_seq/events、连续记录
# ---------------------------------------------------------------------------

const DINGSHEN_ID := "monkey_enhance_dingshen"


func _immobilize_ability() -> Dictionary:
	return {
		"id": DINGSHEN_ID,
		"type": "enhancement",
		"gold_cost": 3,
		"action_cost": "action",
		"target": {"selector": "enemy_board_any", "global": true},
		"effects": [{"type": "immobilize", "duration_turns": 1}],
	}


## 施法猴哥（player）+ 敌方目标（enemy）；直接挂公开定身效果，专注快照层（不执行规则）。
func _add_immobilize_fixture(state) -> Dictionary:
	var player = state.get_player("player")
	player.gold = 100
	var monkey = BattleUnitScript.new()
	monkey.setup_from_data("p_ds", "monkey_king", {
		"stats": {"hp": 3, "atk": 3, "mov": 2, "rng": 1},
		"rarity": 2,
		"abilities": ["basic_attack", "monkey_somersault_cloud"],
		"traits": ["first_strike"],
	}, "player", Vector2i(2, 6), 2)
	monkey.entry_seq = state.next_entry_seq()
	monkey.set_enhancements([DINGSHEN_ID])
	player.add_unit(monkey)
	assert_true(state.board.place(monkey.battle_unit_id, monkey.pos), "place immobilize caster")

	var enemy_player = state.get_player("enemy")
	var target = BattleUnitScript.new()
	target.setup_from_data("e_ds", "ink_blade", {
		"stats": {"hp": 10, "atk": 3, "mov": 2, "rng": 1},
		"rarity": 1,
		"abilities": ["basic_attack"],
	}, "enemy", Vector2i(2, 1), 1)
	target.entry_seq = state.next_entry_seq()
	enemy_player.add_unit(target)
	assert_true(state.board.place(target.battle_unit_id, target.pos), "place immobilize target")
	return {"monkey": monkey, "target": target}


func _immobilize(state, target, effect_id := 7) -> void:
	# owner_side = 施法方（目标方对手）；1 个完整回合，在目标方回合结束到期。
	target.add_timed_effect("immobilize", "player", 1, {
		"effect_id": effect_id,
		"enhancement_id": DINGSHEN_ID,
	})
	state.immobilize_seq = 1
	state.immobilize_events = [{
		"type": "immobilize_cast",
		"caster_id": "p_ds",
		"caster_side": "player",
		"enhancement_id": DINGSHEN_ID,
		"target_id": target.battle_unit_id,
		"target_side": "enemy",
		"target_cell": target.pos,
		"owner_side": "player",
		"remaining_turns": 1,
		"max_turns": 1,
		"effect_id": effect_id,
		"is_hero": false,
	}]
	state.get_player("player").last_immobilized_unit_id = target.battle_unit_id
	state.get_player("player").last_immobilized_turn_index = 1


func test_immobilize_state_and_events_roundtrip() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	var fixture := _add_immobilize_fixture(state)
	var target = fixture["target"]
	_immobilize(state, target)

	var snapshot := SnapshotScript.capture(state)
	assert_eq(int(snapshot.get("format", 0)), 37, "immobilize snapshot format 37")
	assert_true(SnapshotScript.is_valid(snapshot), "immobilize snapshot valid")
	var target_info := _find_unit_info(snapshot, "e_ds")
	assert_eq(int(target_info.get("immobilized_turns", 0)), 1, "immobilized_turns captured")
	var monkey_info := _find_unit_info(snapshot, "p_ds")
	assert_eq(int(monkey_info.get("immobilized_turns", -1)), 0, "caster not immobilized")
	var player_info: Dictionary = snapshot.get("players", {}).get("player", {})
	assert_eq(str(player_info.get("last_immobilized_unit_id", "")), "e_ds",
		"last immobilized unit captured")
	assert_eq(int(player_info.get("last_immobilized_turn_index", 0)), 1,
		"last immobilized turn index captured")
	assert_eq(int(snapshot.get("immobilize_seq", 0)), 1, "immobilize seq captured")
	var events: Array = snapshot.get("immobilize_events", [])
	assert_eq(events.size(), 1, "immobilize events captured")
	var cast_event: Dictionary = events[0]
	assert_eq(str(cast_event.get("type", "")), "immobilize_cast", "cast event type")
	assert_eq(str(cast_event.get("target_id", "")), "e_ds", "cast event target")
	assert_eq(str(cast_event.get("enhancement_id", "")), DINGSHEN_ID, "cast event enhancement")
	assert_eq(int(cast_event.get("remaining_turns", 0)), 1, "cast event remaining")

	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply immobilize snapshot")
	var copied = mirror.find_unit("e_ds")
	assert_true(copied != null, "mirror immobilized target exists")
	if copied != null:
		var effect: Dictionary = copied.get_timed_effect("immobilize")
		assert_false(effect.is_empty(), "mirror immobilize effect restored")
		assert_eq(int(effect.get("remaining_turns", 0)), 1, "mirror immobilized turns restored")
		assert_eq(str(effect.get("owner_side", "")), "player", "mirror immobilize owner side")
		var payload: Dictionary = effect.get("payload", {})
		assert_eq(int(payload.get("effect_id", -1)), 7, "mirror immobilize effect id restored")
		assert_eq(str(payload.get("enhancement_id", "")), DINGSHEN_ID,
			"mirror immobilize enhancement restored")
	assert_eq(str(mirror.get_player("player").last_immobilized_unit_id), "e_ds",
		"mirror last immobilized unit copied")
	assert_eq(int(mirror.get_player("player").last_immobilized_turn_index), 1,
		"mirror last immobilized turn index copied")
	assert_eq(int(mirror.immobilize_seq), 1, "mirror immobilize seq copied")
	assert_eq(mirror.immobilize_events.size(), 1, "mirror immobilize events copied")


func test_immobilize_missing_fields_default_and_clear_stale() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	var fixture := _add_immobilize_fixture(state)
	_immobilize(state, fixture["target"])
	var snapshot := SnapshotScript.capture(state)
	assert_true(SnapshotScript.is_valid(snapshot), "full immobilize snapshot valid")

	# 缺字段的旧/裁剪快照仍合法；应用时清空镜像旧值并回落默认。
	var stripped := snapshot.duplicate(true)
	_find_unit_info(stripped, "e_ds").erase("immobilized_turns")
	var stripped_player: Dictionary = stripped.get("players", {}).get("player", {})
	stripped_player.erase("last_immobilized_unit_id")
	stripped_player.erase("last_immobilized_turn_index")
	stripped.erase("immobilize_seq")
	stripped.erase("immobilize_events")
	assert_true(SnapshotScript.is_valid(stripped), "missing immobilize fields snapshot valid")
	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "seed mirror with immobilize state")
	var seeded = mirror.find_unit("e_ds")
	assert_false(seeded.get_timed_effect("immobilize").is_empty(), "seeded mirror immobilized")
	assert_true(SnapshotScript.apply(stripped, mirror), "apply snapshot missing immobilize fields")
	var cleared = mirror.find_unit("e_ds")
	assert_true(cleared.get_timed_effect("immobilize").is_empty(),
		"stale immobilize effect cleared")
	assert_eq(str(mirror.get_player("player").last_immobilized_unit_id), "",
		"stale last immobilized unit cleared")
	assert_eq(int(mirror.get_player("player").last_immobilized_turn_index), 0,
		"stale last immobilized turn index cleared")
	assert_eq(int(mirror.immobilize_seq), 0, "stale immobilize seq reset")
	assert_eq(mirror.immobilize_events.size(), 0, "stale immobilize events reset")


func test_immobilize_invalid_fields_rejected() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	var fixture := _add_immobilize_fixture(state)
	_immobilize(state, fixture["target"])
	var snapshot := SnapshotScript.capture(state)
	assert_true(SnapshotScript.is_valid(snapshot), "base immobilize snapshot valid")

	for bad_turns in [13, -1, "x", [], {}]:
		var bad := snapshot.duplicate(true)
		_find_unit_info(bad, "e_ds")["immobilized_turns"] = bad_turns
		assert_false(SnapshotScript.is_valid(bad),
			"invalid immobilized_turns rejected: %s" % str(bad_turns))
	for bad_seq in [-1, "x", {}]:
		var bad := snapshot.duplicate(true)
		bad["immobilize_seq"] = bad_seq
		assert_false(SnapshotScript.is_valid(bad),
			"invalid immobilize_seq rejected: %s" % str(bad_seq))
	var bad_events := snapshot.duplicate(true)
	bad_events["immobilize_events"] = {}
	assert_false(SnapshotScript.is_valid(bad_events), "non-array immobilize events rejected")
	var bad_type := snapshot.duplicate(true)
	(bad_type["immobilize_events"] as Array)[0]["type"] = "unknown_event"
	assert_false(SnapshotScript.is_valid(bad_type), "unknown immobilize event type rejected")
	var bad_effect := snapshot.duplicate(true)
	(bad_effect["immobilize_events"] as Array)[0]["effect_id"] = "x"
	assert_false(SnapshotScript.is_valid(bad_effect), "non-numeric effect id rejected")
	var bad_id := snapshot.duplicate(true)
	bad_id["players"]["player"]["last_immobilized_unit_id"] = 123
	assert_false(SnapshotScript.is_valid(bad_id), "non-string last unit id rejected")
	var bad_index := snapshot.duplicate(true)
	bad_index["players"]["player"]["last_immobilized_turn_index"] = -1
	assert_false(SnapshotScript.is_valid(bad_index), "negative last turn index rejected")


func test_immobilize_hero_target_roundtrip() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	var fixture := _add_immobilize_fixture(state)
	var hero = state.get_hero("enemy")
	hero.add_timed_effect("immobilize", "player", 1, {
		"effect_id": 9, "enhancement_id": DINGSHEN_ID,
	})
	var snapshot := SnapshotScript.capture(state)
	assert_true(SnapshotScript.is_valid(snapshot), "hero immobilize snapshot valid")
	var hero_info := _find_unit_info(snapshot, hero.battle_unit_id)
	assert_true(bool(hero_info.get("is_hero", false)), "hero target flagged")
	assert_eq(int(hero_info.get("immobilized_turns", 0)), 1, "hero immobilized turns captured")
	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply hero immobilize snapshot")
	var mirror_hero = mirror.get_hero("enemy")
	assert_false(mirror_hero.get_timed_effect("immobilize").is_empty(),
		"mirror hero immobilized effect restored")


# ---------------------------------------------------------------------------
# 救命毫毛（format 23）：公开 origin / 三态 / 救回事件，无隐藏信息
# ---------------------------------------------------------------------------

const HAOMAO_ID := "monkey_enhance_haomao"


func _add_haomao_fixture(state) -> Dictionary:
	var player = state.get_player("player")
	player.gold = 100
	var monkey = BattleUnitScript.new()
	monkey.setup_from_data("p_haomao", "monkey_king", {
		"stats": {"hp": 10, "atk": 3, "mov": 2, "rng": 1},
		"rarity": 1,
		"abilities": ["basic_attack", "monkey_somersault_cloud"],
		"traits": ["first_strike"],
	}, "player", Vector2i(2, 6), 3)
	monkey.entry_seq = state.next_entry_seq()
	monkey.set_enhancements([HAOMAO_ID])
	monkey.enhancement_origins = {HAOMAO_ID: "p_haomao"}
	player.add_unit(monkey)
	assert_true(state.board.place(monkey.battle_unit_id, monkey.pos), "place haomao monkey")
	player.set_bench_piece(
		4, "monkey_king", 3, {}, [HAOMAO_ID], 0, {}, "",
		"p_saved", 9, {HAOMAO_ID: "p_saved"}, true
	)
	state.haomao_seq = 2
	state.haomao_events = [{
		"type": "haomao_rescue",
		"unit_id": "p_saved",
		"side": "player",
		"from_cell": Vector2i(3, 5),
		"bench_index": 4,
		"full_hp": 40,
	}]
	return {"monkey": monkey}


func test_haomao_state_and_event_roundtrip() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	_add_haomao_fixture(state)
	var snapshot := SnapshotScript.capture(state, "enemy")
	assert_eq(int(snapshot.get("format", 0)), 37, "haomao snapshot format 37")
	assert_true(SnapshotScript.is_valid(snapshot), "haomao snapshot valid")
	var info := _find_unit_info(snapshot, "p_haomao")
	assert_eq(str((info.get("enhancement_origins", {}) as Dictionary).get(HAOMAO_ID, "")),
		"p_haomao", "origin captured")
	assert_eq(str(info.get("haomao_state", "")), "valid", "valid state captured")
	assert_eq(int(snapshot.get("haomao_seq", 0)), 2, "haomao seq captured")
	assert_eq((snapshot.get("haomao_events", []) as Array).size(), 1, "haomao events captured")
	# 备战席是公开信息（含救回保留的身份/绑定），客机按 viewer 也能看到。
	var bench: Array = (snapshot.get("players", {}) as Dictionary) \
		.get("player", {}).get("bench", [])
	var saved_entry: Dictionary = bench[4]
	assert_eq(str(saved_entry.get("unit_id", "")), "p_saved", "bench rescued unit id public")
	assert_eq(int(saved_entry.get("entry_seq", 0)), 9, "bench rescued entry seq public")
	assert_eq(str((saved_entry.get("enhancement_origins", {}) as Dictionary).get(HAOMAO_ID, "")),
		"p_saved", "bench origin public")
	assert_true(bool(saved_entry.get("haomao_spent", false)), "bench spent public")

	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply haomao snapshot")
	var copied = mirror.find_unit("p_haomao")
	assert_true(copied != null, "haomao unit recreated")
	if copied != null:
		assert_eq(str(copied.enhancement_origins.get(HAOMAO_ID, "")), "p_haomao",
			"origin restored")
		assert_false(copied.haomao_spent, "valid state means not spent")
		var mirror_bench = mirror.get_player("player")
		assert_eq(mirror_bench.bench_unit_id(4), "p_saved", "bench unit id restored")
		assert_eq(mirror_bench.bench_entry_seq(4), 9, "bench entry seq restored")
		assert_eq(str(mirror_bench.bench_enhancement_origins(4).get(HAOMAO_ID, "")),
			"p_saved", "bench origin restored")
		assert_true(mirror_bench.bench_haomao_spent(4), "bench spent restored")
	assert_eq(int(mirror.haomao_seq), 2, "mirror seq copied")
	assert_eq(mirror.haomao_events.size(), 1, "mirror events copied")
	assert_eq(str((mirror.haomao_events[0] as Dictionary).get("unit_id", "")),
		"p_saved", "mirror event unit copied")
	assert_eq((mirror.haomao_events[0] as Dictionary).get("from_cell", Vector2i.ZERO),
		Vector2i(3, 5), "mirror event from cell copied")


func test_haomao_spent_state_restores_spent_flag() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	_add_haomao_fixture(state)
	# capture 从单位数据计算状态；把单位标记为已失效再捕获以得到公开 spent 状态。
	state.find_unit("p_haomao").haomao_spent = true
	var snapshot := SnapshotScript.capture(state)
	assert_eq(str(_find_unit_info(snapshot, "p_haomao").get("haomao_state", "")),
		"spent", "spent state captured")
	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply spent snapshot")
	assert_true(mirror.find_unit("p_haomao").haomao_spent, "spent flag restored from state")


func test_haomao_missing_fields_default_and_clear_stale() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	_add_haomao_fixture(state)
	var full := SnapshotScript.capture(state)
	var mirror = _state()
	assert_true(SnapshotScript.apply(full, mirror), "seed mirror with haomao state")
	assert_true(mirror.find_unit("p_haomao").enhancement_origins.has(HAOMAO_ID),
		"seeded mirror has origin")

	# 缺省字段兼容：去掉全部救命毫毛字段后仍合法，应用时先清后恢复默认。
	var stripped := full.duplicate(true)
	_find_unit_info(stripped, "p_haomao").erase("enhancement_origins")
	_find_unit_info(stripped, "p_haomao").erase("haomao_state")
	var stripped_bench: Dictionary = stripped.get("players", {}).get("player", {}).get("bench", [])[4]
	stripped_bench.erase("unit_id")
	stripped_bench.erase("entry_seq")
	stripped_bench.erase("enhancement_origins")
	stripped_bench.erase("haomao_spent")
	stripped.erase("haomao_seq")
	stripped.erase("haomao_events")
	assert_true(SnapshotScript.is_valid(stripped), "missing haomao fields snapshot valid")
	assert_true(SnapshotScript.apply(stripped, mirror), "apply missing-haomao snapshot")
	assert_true(mirror.find_unit("p_haomao").enhancement_origins.is_empty(),
		"stale origin cleared")
	assert_false(mirror.find_unit("p_haomao").haomao_spent, "stale spent cleared")
	assert_eq(int(mirror.haomao_seq), 0, "stale haomao seq reset")
	assert_eq(mirror.haomao_events.size(), 0, "stale haomao events reset")


func test_haomao_invalid_fields_rejected() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	_add_haomao_fixture(state)
	var snapshot := SnapshotScript.capture(state)
	assert_true(SnapshotScript.is_valid(snapshot), "base haomao snapshot valid")

	var bad_state := snapshot.duplicate(true)
	_find_unit_info(bad_state, "p_haomao")["haomao_state"] = "bogus"
	assert_false(SnapshotScript.is_valid(bad_state), "unknown haomao_state rejected")
	var bad_state_type := snapshot.duplicate(true)
	_find_unit_info(bad_state_type, "p_haomao")["haomao_state"] = 1
	assert_false(SnapshotScript.is_valid(bad_state_type), "non-string haomao_state rejected")
	var bad_origin := snapshot.duplicate(true)
	_find_unit_info(bad_origin, "p_haomao")["enhancement_origins"] = {HAOMAO_ID: 7}
	assert_false(SnapshotScript.is_valid(bad_origin), "non-string origin rejected")
	var bad_origin_list := snapshot.duplicate(true)
	_find_unit_info(bad_origin_list, "p_haomao")["enhancement_origins"] = []
	assert_false(SnapshotScript.is_valid(bad_origin_list), "non-dict origins rejected")
	var bad_seq := snapshot.duplicate(true)
	bad_seq["haomao_seq"] = -1
	assert_false(SnapshotScript.is_valid(bad_seq), "negative haomao_seq rejected")
	var bad_events := snapshot.duplicate(true)
	bad_events["haomao_events"] = {}
	assert_false(SnapshotScript.is_valid(bad_events), "non-array haomao events rejected")
	var bad_event_type := snapshot.duplicate(true)
	(bad_event_type["haomao_events"] as Array)[0]["type"] = "unknown"
	assert_false(SnapshotScript.is_valid(bad_event_type), "unknown haomao event rejected")
	var bad_bench_spent := snapshot.duplicate(true)
	var bench: Array = bad_bench_spent.get("players", {}).get("player", {}).get("bench", [])
	(bench[4] as Dictionary)["haomao_spent"] = "yes"
	assert_false(SnapshotScript.is_valid(bad_bench_spent), "non-bool bench spent rejected")


# ---------------------------------------------------------------------------
# 格式 24：状态印章容器 + 荆棘公开事件（公开信息，无新命令 / 无隐藏信息）
# ---------------------------------------------------------------------------

func test_format24_status_seals_and_thorns_roundtrip() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	var unit = BattleUnitScript.new()
	unit.setup_from_data("p_jg", "monkey_king", {
		"rarity": 1, "attack_pattern": "any",
		"stats": {"hp": 40, "atk": 4, "mov": 2, "rng": 1},
	}, "player", Vector2i(2, 6), 3)
	unit.entry_seq = state.next_entry_seq()
	state.get_player("player").add_unit(unit)
	assert_true(state.board.place("p_jg", unit.pos), "place jingang monkey")
	unit.add_enhancement("monkey_enhance_jingang")
	unit.status_seal_order = {"ding": 1, "jin": 2}
	unit.status_seal_seq = 2
	state.thorns_seq = 3
	state.thorns_events = [{
		"source_id": "e_d", "target_id": "p_jg", "value": 5, "damage": 3,
		"jingang_halved": true, "blocked": false, "hp_lost": 3,
		"cell": {"col": 2, "row": 6},
	}]

	var snapshot: Dictionary = SnapshotScript.capture(state)
	assert_eq(int(snapshot.get("format", 0)), 37, "format 37")
	assert_true(SnapshotScript.is_valid(snapshot), "format 37 snapshot valid")
	assert_eq(int(snapshot.get("thorns_seq", 0)), 3, "thorns seq captured")
	assert_eq((snapshot.get("thorns_events", []) as Array).size(), 1, "thorns event captured")
	assert_eq(
		_find_unit_info(snapshot, "p_jg").get("status_seal_order", {}),
		{"ding": 1, "jin": 2},
		"status seals captured"
	)

	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply format 37")
	var copied = mirror.find_unit("p_jg")
	assert_true(copied != null, "unit recreated")
	if copied != null:
		assert_eq(copied.status_seal_order, {"ding": 1, "jin": 2}, "seals copied")
		assert_eq(int(copied.status_seal_seq), 2, "allocator restored")
	assert_eq(int(mirror.thorns_seq), 3, "thorns seq copied")
	assert_eq(mirror.thorns_events.size(), 1, "thorns events copied")
	var copied_event: Dictionary = mirror.thorns_events[0]
	assert_eq(int(copied_event.get("damage", 0)), 3, "halved damage copied")
	assert_true(bool(copied_event.get("jingang_halved", false)), "halved flag copied")


func test_format24_missing_fields_default_and_clear_stale() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	var unit = BattleUnitScript.new()
	unit.setup_from_data("p_jg", "monkey_king", {
		"rarity": 1,
		"stats": {"hp": 40, "atk": 4, "mov": 2, "rng": 1},
	}, "player", Vector2i(2, 6), 3)
	state.get_player("player").add_unit(unit)
	assert_true(state.board.place("p_jg", unit.pos), "place unit")
	unit.status_seal_order = {"jin": 1}
	state.thorns_seq = 2
	state.thorns_events = [{"damage": 1}]
	var full := SnapshotScript.capture(state)
	var mirror = _state()
	assert_true(SnapshotScript.apply(full, mirror), "seed mirror with thorns/status-seal fields")
	assert_true(mirror.find_unit("p_jg").status_seal_order.has("jin"), "seeded seal")

	var stripped := full.duplicate(true)
	_find_unit_info(stripped, "p_jg").erase("status_seal_order")
	stripped.erase("thorns_seq")
	stripped.erase("thorns_events")
	assert_true(SnapshotScript.is_valid(stripped), "missing thorns/status-seal fields valid")
	assert_true(SnapshotScript.apply(stripped, mirror), "apply stripped snapshot")
	assert_true(mirror.find_unit("p_jg").status_seal_order.is_empty(), "stale seals cleared")
	assert_eq(int(mirror.thorns_seq), 0, "stale thorns seq cleared")
	assert_eq(mirror.thorns_events.size(), 0, "stale thorns events cleared")


# ---------------------------------------------------------------------------
# 格式 27：攻击公开事件 attack_seq / attack_events（target_cell 保真，无新隐藏信息）
# ---------------------------------------------------------------------------

func test_format27_attack_events_roundtrip_with_target_cell() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	state.set_meta("attack_seq", 3)
	state.set_meta("attack_events", [{
		"attacker_id": "p_attacker",
		"target_id": "e_fatian",
		"target_cell": Vector2i(3, 1),
	}])
	var snapshot: Dictionary = SnapshotScript.capture(state)
	assert_eq(int(snapshot.get("format", 0)), 37, "snapshot format 37")
	assert_true(SnapshotScript.is_valid(snapshot), "format 37 snapshot valid")
	assert_eq(int(snapshot.get("attack_seq", 0)), 3, "attack seq captured")
	var events: Array = snapshot.get("attack_events", [])
	assert_eq(events.size(), 1, "one attack event captured")
	var event: Dictionary = events[0]
	assert_eq(str(event.get("attacker_id", "")), "p_attacker", "attacker id")
	assert_eq(str(event.get("target_id", "")), "e_fatian", "target id")
	assert_eq(event.get("target_cell", {}), {"col": 3, "row": 1}, "target_cell Vector2i -> {col,row}")

	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply format 37")
	assert_eq(int(mirror.get_meta("attack_seq", 0)), 3, "attack seq mirrored")
	var mirrored_events: Array = mirror.get_meta("attack_events", [])
	assert_eq(mirrored_events.size(), 1, "attack events mirrored")
	assert_eq(
		(mirrored_events[0] as Dictionary).get("target_cell", {}),
		{"col": 3, "row": 1},
		"mirrored event keeps public target_cell"
	)


func test_format28_missing_fields_default_and_compatible_with_30() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	state.set_meta("attack_seq", 2)
	state.set_meta("attack_events", [{"attacker_id": "a", "target_id": "e", "target_cell": Vector2i(1, 1)}])
	FormatScript.set_shenwai_events(state, 2, [{
		"type": "shenwai_summon", "caster_id": "a", "count": 1,
		"clones": [{
			"unit_id": "c1", "cell": Vector2i(3, 4), "atk": 2, "max_hp": 3
		}],
	}])
	var full := SnapshotScript.capture(state)
	var mirror = _state()
	assert_true(SnapshotScript.apply(full, mirror), "seed mirror with format 37 fields")
	assert_eq(int(mirror.get_meta("attack_seq", 0)), 2, "seeded attack seq")
	assert_eq(int(FormatScript.shenwai_seq_of(mirror)), 2, "seeded shenwai seq")

	# 旧 format 36（ACCEPTED 下界）：缺省可选字段（shenwai / 反击 / 墙 / 小雪事件）仍须合法，
	# 以及缺省可选的 shenwai / 反击字段，仍须合法并回落 seq 0 / 空事件。
	var stripped := full.duplicate(true)
	stripped.erase("shenwai_seq")
	stripped.erase("shenwai_events")
	stripped.erase("counterattack_seq")
	stripped.erase("counterattack_events")
	stripped.erase("walls")
	stripped.erase("wall_seq")
	stripped.erase("wall_events")
	for entry in stripped.get("units", []):
		if typeof(entry) == TYPE_DICTIONARY:
			(entry as Dictionary).erase("shenwai_caster_id")
			(entry as Dictionary).erase("shenwai_born_turn")
	stripped["format"] = 36
	assert_true(SnapshotScript.is_valid(stripped), "legacy format 32 (no shenwai/wall fields) valid")
	assert_true(SnapshotScript.apply(stripped, mirror), "apply legacy format 32 snapshot")
	assert_eq(int(FormatScript.shenwai_seq_of(mirror)), 0, "stale shenwai seq cleared")
	assert_eq(FormatScript.shenwai_events_of(mirror).size(), 0, "stale shenwai events cleared")
	assert_eq(int(FormatScript.wall_seq_of(mirror)), 0, "legacy snapshot wall seq cleared")
	# format 32 已被 [36,37] 拒收。
	var too_old := stripped.duplicate(true)
	too_old["format"] = 32
	assert_false(SnapshotScript.is_valid(too_old), "format 32 rejected by ACCEPTED [36,37]")


func test_format27_default_no_events_and_invalid_fields_rejected() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	var snapshot: Dictionary = SnapshotScript.capture(state)
	assert_eq(int(snapshot.get("attack_seq", 0)), 0, "no attack -> seq 0")
	assert_eq((snapshot.get("attack_events", []) as Array).size(), 0, "no attack -> empty events")

	var bad_seq := snapshot.duplicate(true)
	bad_seq["attack_seq"] = -1
	assert_false(SnapshotScript.is_valid(bad_seq), "negative attack_seq rejected")
	var bad_events := snapshot.duplicate(true)
	bad_events["attack_events"] = {}
	assert_false(SnapshotScript.is_valid(bad_events), "non-array attack events rejected")
	var bad_cell := snapshot.duplicate(true)
	bad_cell["attack_events"] = [{
		"attacker_id": "a", "target_id": "e", "target_cell": {"col": "x", "row": 1},
	}]
	assert_false(SnapshotScript.is_valid(bad_cell), "malformed target_cell rejected")


func test_format24_invalid_fields_rejected() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	var unit = BattleUnitScript.new()
	unit.setup_from_data("p_jg", "monkey_king", {
		"rarity": 1,
		"stats": {"hp": 40, "atk": 4, "mov": 2, "rng": 1},
	}, "player", Vector2i(2, 6), 3)
	state.get_player("player").add_unit(unit)
	assert_true(state.board.place("p_jg", unit.pos), "place unit")
	var snapshot := SnapshotScript.capture(state)
	assert_true(SnapshotScript.is_valid(snapshot), "base snapshot valid")

	var bad_seals := snapshot.duplicate(true)
	_find_unit_info(bad_seals, "p_jg")["status_seal_order"] = {"unknown": 1}
	assert_false(SnapshotScript.is_valid(bad_seals), "unknown status seal key rejected")
	var bad_seq := snapshot.duplicate(true)
	bad_seq["thorns_seq"] = -1
	assert_false(SnapshotScript.is_valid(bad_seq), "negative thorns_seq rejected")
	var bad_events := snapshot.duplicate(true)
	bad_events["thorns_events"] = {}
	assert_false(SnapshotScript.is_valid(bad_events), "non-array thorns events rejected")


# ---------------------------------------------------------------------------
# 格式 28：身外化身公开事件 shenwai_seq / shenwai_events[] + 分身 units[] 公开字段
# ---------------------------------------------------------------------------

func _shenwai_snapshot(state) -> Dictionary:
	var caster := BattleUnitScript.new()
	caster.setup_from_data("p_caster", "monkey_king", {
		"rarity": 3,
		"stats": {"hp": 12, "atk": 12, "mov": 2, "rng": 1},
	}, "player", Vector2i(3, 6), 3)
	caster.entry_seq = state.next_entry_seq()
	state.get_player("player").add_unit(caster)
	assert_true(state.board.place("p_caster", caster.pos), "place caster")

	var clone := BattleUnitScript.new()
	clone.setup_from_data("shenwai_p_caster_1", "monkey_king_clone", {
		"rarity": 1,
		"stats": {"hp": 6, "atk": 6, "mov": 1, "rng": 1},
	}, "player", Vector2i(2, 6), 3)
	clone.entry_seq = state.next_entry_seq()
	clone.shenwai_caster_id = "p_caster"
	clone.shenwai_born_turn = 1
	state.get_player("player").add_unit(clone)
	assert_true(state.board.place(clone.battle_unit_id, clone.pos), "place clone")

	FormatScript.set_shenwai_events(state, 4, [
		{
			"type": "shenwai_summon", "caster_id": "p_caster", "count": 1,
			"clones": [{
				"unit_id": "shenwai_p_caster_1", "cell": Vector2i(2, 6),
				"atk": 6, "max_hp": 6
			}],
		},
		{
			"type": "shenwai_move", "clone_id": "shenwai_p_caster_1",
			"from": Vector2i(2, 6), "to": Vector2i(2, 5),
		},
		{
			"type": "shenwai_attack", "clone_id": "shenwai_p_caster_1",
			"target_id": "e_hero", "target_cell": Vector2i(3, 3),
			"damage": 3, "target_died": false,
		},
		{
			"type": "shenwai_dispel", "clone_id": "shenwai_p_caster_1",
			"reason": "caster_death",
		},
	])
	return SnapshotScript.capture(state)


func test_format28_shenwai_events_and_unit_fields_roundtrip() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	var snapshot := _shenwai_snapshot(state)
	assert_eq(int(snapshot.get("format", 0)), 37, "snapshot format 37")
	assert_true(SnapshotScript.is_valid(snapshot), "format 37 snapshot valid")
	assert_eq(int(snapshot.get("shenwai_seq", 0)), 4, "shenwai seq captured")
	var events: Array = snapshot.get("shenwai_events", [])
	assert_eq(events.size(), 4, "four public shenwai events captured")
	# 逻辑层 Vector2i → 公开 {col,row}，全程保真。
	var summon: Dictionary = events[0]
	assert_eq(str(summon.get("type", "")), "shenwai_summon", "summon type")
	assert_eq(str(summon.get("caster_id", "")), "p_caster", "summon caster id")
	assert_eq(int(summon.get("count", 0)), 1, "summon count")
	var clones: Array = summon.get("clones", [])
	assert_eq(clones.size(), 1, "one clone info")
	assert_eq((clones[0] as Dictionary).get("cell", {}), {"col": 2, "row": 6}, "clone cell → {col,row}")
	var move: Dictionary = events[1]
	assert_eq(move.get("from", {}), {"col": 2, "row": 6}, "move from {col,row}")
	assert_eq(move.get("to", {}), {"col": 2, "row": 5}, "move to {col,row}")
	var attack: Dictionary = events[2]
	assert_eq(attack.get("target_cell", {}), {"col": 3, "row": 3}, "attack target_cell {col,row}")
	assert_eq(int(attack.get("damage", 0)), 3, "attack damage")
	assert_false(bool(attack.get("target_died", true)), "attack target_died")
	assert_eq(str((events[3] as Dictionary).get("reason", "")), "caster_death", "dispel reason")

	# 分身字段并入 units[]。
	var clone_info := _find_unit_info(snapshot, "shenwai_p_caster_1")
	assert_eq(str(clone_info.get("shenwai_caster_id", "")), "p_caster", "clone caster id public")
	assert_eq(int(clone_info.get("shenwai_born_turn", 0)), 1, "clone born turn public")
	assert_eq(str(_find_unit_info(snapshot, "p_caster").get("shenwai_caster_id", "")), "", "normal unit default")

	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply format 37")
	assert_eq(int(FormatScript.shenwai_seq_of(mirror)), 4, "shenwai seq mirrored")
	assert_eq(FormatScript.shenwai_events_of(mirror).size(), 4, "shenwai events mirrored")
	var mirrored_event: Dictionary = FormatScript.shenwai_events_of(mirror)[0]
	assert_eq((mirrored_event.get("clones", []) as Array)[0].get("cell", {}),
		{"col": 2, "row": 6}, "mirrored event keeps public cell")
	var mirrored_clone = mirror.find_unit("shenwai_p_caster_1")
	assert_eq(str(mirrored_clone.shenwai_caster_id), "p_caster", "mirror clone caster id")
	assert_eq(int(mirrored_clone.shenwai_born_turn), 1, "mirror clone born turn")
	assert_eq(str(mirror.find_unit("p_caster").shenwai_caster_id), "", "mirror normal unit default")


func test_format28_missing_fields_default_and_clear_stale() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	var snapshot := _shenwai_snapshot(state)
	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "seed mirror with shenwai fields")
	assert_eq(int(FormatScript.shenwai_seq_of(mirror)), 4, "seeded seq")
	assert_eq(str(mirror.find_unit("shenwai_p_caster_1").shenwai_caster_id), "p_caster", "seeded field")

	# 旧快照（format 32）无 shenwai 字段 → 回落 seq 0 / 空事件 / 字段空串 + 0，清理镜像残留。
	var legacy := snapshot.duplicate(true)
	legacy["format"] = 36
	legacy.erase("shenwai_seq")
	legacy.erase("shenwai_events")
	legacy.erase("counterattack_seq")
	legacy.erase("counterattack_events")
	legacy.erase("walls")
	legacy.erase("wall_seq")
	legacy.erase("wall_events")
	for entry in legacy.get("units", []):
		if typeof(entry) == TYPE_DICTIONARY:
			(entry as Dictionary).erase("shenwai_caster_id")
			(entry as Dictionary).erase("shenwai_born_turn")
	# format 32 快照仍含分身单位（def_id=clone），字段缺省合法。
	assert_true(SnapshotScript.is_valid(legacy), "format 32 snapshot valid")
	assert_true(SnapshotScript.apply(legacy, mirror), "apply format 32 snapshot")
	assert_eq(int(FormatScript.shenwai_seq_of(mirror)), 0, "stale shenwai seq cleared")
	assert_eq(FormatScript.shenwai_events_of(mirror).size(), 0, "stale shenwai events cleared")
	assert_eq(str(mirror.find_unit("shenwai_p_caster_1").shenwai_caster_id), "", "stale caster id cleared")
	assert_eq(int(mirror.find_unit("shenwai_p_caster_1").shenwai_born_turn), 0, "stale born turn cleared")


func test_format28_invalid_fields_rejected() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	var snapshot := _shenwai_snapshot(state)

	var bad_seq := snapshot.duplicate(true)
	bad_seq["shenwai_seq"] = -1
	assert_false(SnapshotScript.is_valid(bad_seq), "negative shenwai_seq rejected")
	var bad_events := snapshot.duplicate(true)
	bad_events["shenwai_events"] = {}
	assert_false(SnapshotScript.is_valid(bad_events), "non-array shenwai events rejected")
	var bad_type := snapshot.duplicate(true)
	(bad_type["shenwai_events"] as Array)[1]["type"] = "unknown_event"
	assert_false(SnapshotScript.is_valid(bad_type), "unknown shenwai event type rejected")

	# 重复 clone unit_id：同一召唤事件内两条相同 id 拒绝。
	var duplicate := snapshot.duplicate(true)
	var summon: Dictionary = (duplicate["shenwai_events"] as Array)[0]
	var clone_copy: Dictionary = (summon["clones"] as Array)[0].duplicate(true)
	(summon["clones"] as Array).append(clone_copy)
	assert_false(SnapshotScript.is_valid(duplicate), "duplicate clone unit_id rejected")

	# 越界格：召唤落点 col=8 越出 8×8 棋盘，拒绝。
	var outside := snapshot.duplicate(true)
	var out_summon: Dictionary = (outside["shenwai_events"] as Array)[0]
	((out_summon["clones"] as Array)[0] as Dictionary)["cell"] = {"col": 8, "row": 6}
	assert_false(SnapshotScript.is_valid(outside), "out-of-board shenwai cell rejected")
	var negative := snapshot.duplicate(true)
	var neg_summon: Dictionary = (negative["shenwai_events"] as Array)[0]
	((neg_summon["clones"] as Array)[0] as Dictionary)["cell"] = {"col": -1, "row": 6}
	assert_false(SnapshotScript.is_valid(negative), "negative shenwai cell rejected")

	# 错误 side：分身的施法者若在快照里，必须同阵营。
	var wrong_side := snapshot.duplicate(true)
	_find_unit_info(wrong_side, "p_caster")["side"] = "enemy"
	assert_false(SnapshotScript.is_valid(wrong_side), "caster side mismatch rejected")

	# 分身字段类型错误。
	var bad_field := snapshot.duplicate(true)
	_find_unit_info(bad_field, "shenwai_p_caster_1")["shenwai_born_turn"] = -3
	assert_false(SnapshotScript.is_valid(bad_field), "negative shenwai_born_turn rejected")
	var bad_field2 := snapshot.duplicate(true)
	_find_unit_info(bad_field2, "shenwai_p_caster_1")["shenwai_caster_id"] = 99
	assert_false(SnapshotScript.is_valid(bad_field2), "non-string shenwai_caster_id rejected")


# ---------------------------------------------------------------------------
# 格式 29：卵神抛硬币公开事件 coinflip_seq / coinflip_events[]（全量累积、seq=size、
# 客机新切片回放；随机归房主、无新命令 / 无新隐藏信息，见 decisions/0044）
# ---------------------------------------------------------------------------

func _coinflip_event(
	type := "coin_flip_out",
	result := "heads",
	caster := "p_luan",
	source := "p_luan",
	target := "e_blade",
	num := 3,
	den := 1,
	before := 6,
	after := 18,
	cell = Vector2i(2, 6)
) -> Dictionary:
	return {
		"type": type,
		"caster_id": caster,
		"source_id": source,
		"target_id": target,
		"result": result,
		"multiplier_num": num,
		"multiplier_den": den,
		"damage_before": before,
		"damage_after": after,
		"cell": cell,
	}


func _seed_coinflip_events(state, events: Array, seq := -1) -> Dictionary:
	MatchFlowScript.start_match(state)
	var caster := BattleUnitScript.new()
	caster.setup_from_data("p_luan", "luan_shen", {
		"rarity": 3,
		"stats": {"hp": 6, "atk": 6, "mov": 2, "rng": 1},
	}, "player", Vector2i(2, 6), 1)
	caster.entry_seq = state.next_entry_seq()
	state.get_player("player").add_unit(caster)
	assert_true(state.board.place("p_luan", caster.pos), "place luan shen caster")
	FormatScript.set_coinflip_events(
		state, events.size() if seq < 0 else seq, events
	)
	var snapshot := SnapshotScript.capture(state)
	assert_true(SnapshotScript.is_valid(snapshot), "seeded coinflip snapshot valid")
	return snapshot


func test_format29_coinflip_events_roundtrip_and_public_fields() -> void:
	var state = _state()
	var snapshot := _seed_coinflip_events(state, [
		_coinflip_event("coin_flip_out", "heads", "p_luan", "p_luan", "e_blade", 3, 1, 6, 18, Vector2i(2, 6)),
		_coinflip_event("coin_flip_in", "tails", "e_blade", "e_blade", "p_luan", 3, 1, 12, 4, {"col": 3, "row": 2}),
		_coinflip_event("coin_flip_out", "tails", "p_luan", "p_luan", "e_blade", 1, 3, 9, 3, Vector2i(4, 5)),
	])
	assert_eq(int(snapshot.get("format", 0)), 37, "snapshot format 37")
	assert_true(SnapshotScript.is_valid(snapshot), "format 37 snapshot valid")
	assert_eq(int(snapshot.get("coinflip_seq", 0)), 3, "coinflip seq = cumulative event count")
	var events: Array = snapshot.get("coinflip_events", [])
	assert_eq(events.size(), 3, "three public coinflip events captured")

	# 全字段公开、逻辑层 cell（Vector2i / {col,row}）统一收敛为 {col,row}。
	var out_heads: Dictionary = events[0]
	assert_eq(str(out_heads.get("type", "")), "coin_flip_out", "out type")
	assert_eq(str(out_heads.get("caster_id", "")), "p_luan", "caster id public")
	assert_eq(str(out_heads.get("source_id", "")), "p_luan", "source id public")
	assert_eq(str(out_heads.get("target_id", "")), "e_blade", "target id public")
	assert_eq(str(out_heads.get("result", "")), "heads", "heads result public")
	assert_eq(int(out_heads.get("multiplier_num", 0)), 3, "multiplier_num public")
	assert_eq(int(out_heads.get("multiplier_den", 0)), 1, "multiplier_den public")
	assert_eq(int(out_heads.get("damage_before", 0)), 6, "damage_before public")
	assert_eq(int(out_heads.get("damage_after", 0)), 18, "damage_after public")
	assert_eq(out_heads.get("cell", {}), {"col": 2, "row": 6}, "Vector2i cell -> {col,row}")
	var in_tails: Dictionary = events[1]
	assert_eq(str(in_tails.get("type", "")), "coin_flip_in", "in type")
	assert_eq(str(in_tails.get("result", "")), "tails", "tails result public")
	assert_eq(in_tails.get("cell", {}), {"col": 3, "row": 2}, "dict cell kept as {col,row}")
	assert_eq(int(in_tails.get("damage_after", 0)), 4, "in damage_after public")

	# 无新隐藏信息：按视角裁剪的快照仍带同一份公开事件，池余量仍私有。
	var online := SnapshotScript.capture(state, "enemy")
	assert_true(online.has("coinflip_seq") and online.has("coinflip_events"),
		"online snapshot carries public coinflip events")
	assert_eq(online.get("coinflip_events"), events, "both sides see identical coinflip events")
	assert_false(online.has("shop_pool_remaining"), "online snapshot hides pool counts")

	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply format 37 snapshot")
	assert_eq(int(FormatScript.coinflip_seq_of(mirror)), 3, "coinflip seq mirrored")
	var mirrored: Array = FormatScript.coinflip_events_of(mirror)
	assert_eq(mirrored.size(), 3, "coinflip events mirrored")
	assert_eq((mirrored[0] as Dictionary).get("cell", {}), {"col": 2, "row": 6}, "mirrored cell preserved")
	assert_eq(str((mirrored[1] as Dictionary).get("result", "")), "tails", "mirrored result preserved")


func test_format29_coinflip_missing_fields_default_and_clear_stale() -> void:
	var state = _state()
	var snapshot := _seed_coinflip_events(
		state, [_coinflip_event(), _coinflip_event("coin_flip_in", "tails")]
	)
	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "seed mirror with coinflip events")
	assert_eq(int(FormatScript.coinflip_seq_of(mirror)), 2, "seeded coinflip seq")

	# format 32 旧快照无 coinflip 字段 → 合法、回落 seq 0 / 空事件、清理镜像残留。
	var legacy := snapshot.duplicate(true)
	legacy["format"] = 36
	legacy.erase("coinflip_seq")
	legacy.erase("coinflip_events")
	legacy.erase("counterattack_seq")
	legacy.erase("counterattack_events")
	legacy.erase("walls")
	legacy.erase("wall_seq")
	legacy.erase("wall_events")
	assert_true(SnapshotScript.is_valid(legacy), "format 32 (no coinflip fields) valid")
	assert_true(SnapshotScript.apply(legacy, mirror), "format 32 snapshot applies without error")
	assert_eq(int(FormatScript.coinflip_seq_of(mirror)), 0, "stale coinflip seq cleared")
	assert_eq(FormatScript.coinflip_events_of(mirror).size(), 0, "stale coinflip events cleared")


func test_format29_coinflip_slice_replay_contract() -> void:
	# 全量累积 + seq=size：客机按 [seq_before:seq_after] 只回放新切片，不重播历史。
	var state = _state()
	var first := _seed_coinflip_events(state, [
		_coinflip_event("coin_flip_out", "heads"),
		_coinflip_event("coin_flip_in", "tails"),
	])
	assert_eq((first.get("coinflip_events", []) as Array).size(), 2, "first snapshot has 2 events")
	assert_eq(int(first.get("coinflip_seq", 0)), 2, "first seq = 2")

	var all_events := [
		_coinflip_event("coin_flip_out", "heads"),
		_coinflip_event("coin_flip_in", "tails"),
		_coinflip_event("coin_flip_out", "tails", "p_luan", "p_luan", "e_blade", 1, 3, 9, 3, Vector2i(4, 5)),
		_coinflip_event("coin_flip_in", "heads", "e_blade", "e_blade", "p_luan", 3, 1, 12, 36, Vector2i(3, 4)),
	]
	FormatScript.set_coinflip_events(state, all_events.size(), all_events)
	var second := SnapshotScript.capture(state)
	assert_eq((second.get("coinflip_events", []) as Array).size(), 4, "second snapshot has cumulative 4")
	assert_eq(int(second.get("coinflip_seq", 0)), 4, "second seq = 4")

	var seq_before := int(first.get("coinflip_seq", 0))
	var seq_after := int(second.get("coinflip_seq", 0))
	var all: Array = second.get("coinflip_events", [])
	var new_slice: Array = []
	for i in range(seq_before, seq_after):
		new_slice.append((all[i] as Dictionary).duplicate(true))
	assert_eq(new_slice.size(), 2, "only 2 new events in slice")
	assert_eq(str((new_slice[0] as Dictionary).get("type", "")), "coin_flip_out", "slice starts at index 2")
	assert_eq(str((new_slice[1] as Dictionary).get("type", "")), "coin_flip_in", "slice keeps order")
	assert_eq((new_slice[0] as Dictionary).get("damage_before", 0), 9, "slice keeps public damage")


func test_format29_coinflip_invalid_fields_rejected() -> void:
	var state = _state()
	var snapshot := _seed_coinflip_events(state, [_coinflip_event()])

	var bad_seq := snapshot.duplicate(true)
	bad_seq["coinflip_seq"] = -1
	assert_false(SnapshotScript.is_valid(bad_seq), "negative coinflip_seq rejected")
	# S2 收紧：顶层全量累积契约 seq == events.size()，两者缺一或长度不一致都拒。
	var seq_mismatch := snapshot.duplicate(true)
	seq_mismatch["coinflip_seq"] = 2
	assert_false(SnapshotScript.is_valid(seq_mismatch), "coinflip_seq != events.size() rejected")
	var missing_seq := snapshot.duplicate(true)
	missing_seq.erase("coinflip_seq")
	assert_false(SnapshotScript.is_valid(missing_seq), "events without coinflip_seq rejected")
	var missing_events := snapshot.duplicate(true)
	missing_events.erase("coinflip_events")
	assert_false(SnapshotScript.is_valid(missing_events), "coinflip_seq without events rejected")
	# 空事件数组 + seq 0 合法（无硬币事件的正常对局）。
	var empty_ok := snapshot.duplicate(true)
	empty_ok["coinflip_events"] = []
	empty_ok["coinflip_seq"] = 0
	assert_true(SnapshotScript.is_valid(empty_ok), "empty coinflip events with seq 0 valid")
	var empty_bad_seq := snapshot.duplicate(true)
	empty_bad_seq["coinflip_events"] = []
	empty_bad_seq["coinflip_seq"] = 1
	assert_false(SnapshotScript.is_valid(empty_bad_seq), "empty events with seq 1 rejected")
	var bad_events := snapshot.duplicate(true)
	bad_events["coinflip_events"] = {}
	assert_false(SnapshotScript.is_valid(bad_events), "non-array coinflip events rejected")
	# 每条事件 10 个公开字段必填：缺任一字段都拒（不再缺省兼容）。
	for field in ["type", "caster_id", "source_id", "target_id", "result",
		"multiplier_num", "multiplier_den", "damage_before", "damage_after", "cell"]:
		var missing_field := snapshot.duplicate(true)
		(missing_field["coinflip_events"] as Array)[0].erase(field)
		assert_false(SnapshotScript.is_valid(missing_field), "missing coinflip field %s rejected" % field)
	var bad_type := snapshot.duplicate(true)
	(bad_type["coinflip_events"] as Array)[0]["type"] = "coin_flip_sideways"
	assert_false(SnapshotScript.is_valid(bad_type), "unknown coinflip event type rejected")
	var bad_result := snapshot.duplicate(true)
	(bad_result["coinflip_events"] as Array)[0]["result"] = "edge"
	assert_false(SnapshotScript.is_valid(bad_result), "invalid coinflip result enum rejected")
	var bad_caster := snapshot.duplicate(true)
	(bad_caster["coinflip_events"] as Array)[0]["caster_id"] = 7
	assert_false(SnapshotScript.is_valid(bad_caster), "non-string coinflip caster rejected")
	var bad_num := snapshot.duplicate(true)
	(bad_num["coinflip_events"] as Array)[0]["multiplier_num"] = -3
	assert_false(SnapshotScript.is_valid(bad_num), "negative coinflip multiplier rejected")
	# S2：multiplier_num / multiplier_den 必须与 ConfigDB 对齐 >= 1（0 会让倍率退化）。
	var zero_num := snapshot.duplicate(true)
	(zero_num["coinflip_events"] as Array)[0]["multiplier_num"] = 0
	assert_false(SnapshotScript.is_valid(zero_num), "zero coinflip multiplier_num rejected")
	var zero_den := snapshot.duplicate(true)
	(zero_den["coinflip_events"] as Array)[0]["multiplier_den"] = 0
	assert_false(SnapshotScript.is_valid(zero_den), "zero coinflip multiplier_den rejected")
	var neg_den := snapshot.duplicate(true)
	(neg_den["coinflip_events"] as Array)[0]["multiplier_den"] = -1
	assert_false(SnapshotScript.is_valid(neg_den), "negative coinflip multiplier_den rejected")
	var bad_damage := snapshot.duplicate(true)
	(bad_damage["coinflip_events"] as Array)[0]["damage_after"] = "many"
	assert_false(SnapshotScript.is_valid(bad_damage), "non-numeric coinflip damage rejected")
	var negative_damage := snapshot.duplicate(true)
	(negative_damage["coinflip_events"] as Array)[0]["damage_before"] = -1
	assert_false(SnapshotScript.is_valid(negative_damage), "negative coinflip damage rejected")
	var bad_side := snapshot.duplicate(true)
	(bad_side["coinflip_events"] as Array)[0]["side"] = "nobody"
	assert_false(SnapshotScript.is_valid(bad_side), "invalid coinflip side rejected")
	var outside := snapshot.duplicate(true)
	(outside["coinflip_events"] as Array)[0]["cell"] = {"col": 8, "row": 6}
	assert_false(SnapshotScript.is_valid(outside), "out-of-board coinflip cell rejected")
	var negative := snapshot.duplicate(true)
	(negative["coinflip_events"] as Array)[0]["cell"] = {"col": -1, "row": 6}
	assert_false(SnapshotScript.is_valid(negative), "negative coinflip cell rejected")
	var malformed := snapshot.duplicate(true)
	(malformed["coinflip_events"] as Array)[0]["cell"] = {"col": "x", "row": 6}
	assert_false(SnapshotScript.is_valid(malformed), "malformed coinflip cell rejected")


## S2：capture 的 coinflip_seq 按**实际捕获后的事件数组长度**写，保证 seq == events.size()。
func test_format29_coinflip_capture_seq_equals_events_size() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	FormatScript.set_coinflip_events(state, 99, [_coinflip_event()])
	var snapshot := SnapshotScript.capture(state)
	assert_eq(int(snapshot.get("coinflip_seq", -1)), 1, "capture seq = captured events length")
	assert_eq((snapshot.get("coinflip_events", []) as Array).size(), 1, "captured one event")
	assert_true(SnapshotScript.is_valid(snapshot), "normalized seq/events snapshot valid")
	FormatScript.set_coinflip_events(state, 5, [])
	var empty := SnapshotScript.capture(state)
	assert_eq(int(empty.get("coinflip_seq", -1)), 0, "capture empty events -> seq 0")
	assert_true(SnapshotScript.is_valid(empty), "empty captured coinflip snapshot valid")
	var mirror = _state()
	assert_true(SnapshotScript.apply(empty, mirror), "empty coinflip snapshot applies")
	assert_eq(FormatScript.coinflip_events_of(mirror).size(), 0, "mirror coinflip events empty")


## 未知额外字段前向兼容：事件里若带未列入 0044 §8 的额外字段（如历史实现曾附带过的
## ability_id / direction，或未来新增字段），capture 按公开字段白名单收敛（不把额外字段
## 写进快照公开契约）、validate 不因额外字段误拒。
func test_format29_coinflip_core_extra_fields_tolerated() -> void:
	var state = _state()
	var snapshot := _seed_coinflip_events(state, [{
		"type": "coin_flip_out",
		"ability_id": "luan_shen_yishi_jiluan",
		"direction": "out",
		"caster_id": "p_luan",
		"source_id": "p_luan",
		"target_id": "e_blade",
		"result": "heads",
		"multiplier_num": 3,
		"multiplier_den": 1,
		"damage_before": 6,
		"damage_after": 18,
		"cell": {"col": 2, "row": 6},
	}])
	var events: Array = snapshot.get("coinflip_events", [])
	assert_eq(events.size(), 1, "coinflip event with core extras captured")
	var event: Dictionary = events[0]
	assert_eq(str(event.get("caster_id", "")), "p_luan", "public caster kept")
	assert_eq(str(event.get("result", "")), "heads", "public result kept")
	assert_eq(event.get("cell", {}), {"col": 2, "row": 6}, "public cell kept")

	var with_extras := snapshot.duplicate(true)
	(with_extras["coinflip_events"] as Array)[0]["ability_id"] = "luan_shen_yishi_jiluan"
	(with_extras["coinflip_events"] as Array)[0]["direction"] = "out"
	assert_true(SnapshotScript.is_valid(with_extras), "validator tolerates ability_id/direction")
	var mirror = _state()
	assert_true(SnapshotScript.apply(with_extras, mirror), "apply snapshot with extra fields")
	assert_eq(FormatScript.coinflip_events_of(mirror).size(), 1, "extra fields do not break mirror")


# ---------------------------------------------------------------------------
# 格式 30：反击公开事件 counterattack_seq / counterattack_events[]（全量累积、
# seq=size、每条恰好 12 字段、客机切片回放；无新命令 / 无新隐藏信息，见 decisions/0045）
# ---------------------------------------------------------------------------

const COUNTERATTACK_FIELDS := [
	"type", "attacker_id", "target_id", "trigger", "cell", "target_cell",
	"damage", "hp_lost", "blocked", "target_hp", "reflected", "ranged",
]


func _counterattack_event(
	trigger := "attack",
	attacker := "p_bao_an",
	target := "e_blade",
	cell = Vector2i(2, 6),
	target_cell = Vector2i(3, 5),
	damage := 2,
	hp_lost := 2,
	blocked := false,
	target_hp := 8,
	reflected := 0,
	ranged := true
) -> Dictionary:
	return {
		"type": "counterattack",
		"attacker_id": attacker,
		"target_id": target,
		"trigger": trigger,
		"cell": cell,
		"target_cell": target_cell,
		"damage": damage,
		"hp_lost": hp_lost,
		"blocked": blocked,
		"target_hp": target_hp,
		"reflected": reflected,
		"ranged": ranged,
	}


func _seed_counterattack_events(state, events: Array, seq := -1) -> Dictionary:
	MatchFlowScript.start_match(state)
	var guard := BattleUnitScript.new()
	guard.setup_from_data("p_bao_an", "bao_an", {
		"rarity": 2,
		"stats": {"hp": 12, "atk": 2, "mov": 1, "rng": 2},
	}, "player", Vector2i(2, 6), 1)
	guard.entry_seq = state.next_entry_seq()
	state.get_player("player").add_unit(guard)
	assert_true(state.board.place("p_bao_an", guard.pos), "place bao an guard")
	FormatScript.set_counterattack_events(
		state, events.size() if seq < 0 else seq, events
	)
	var snapshot := SnapshotScript.capture(state)
	assert_true(SnapshotScript.is_valid(snapshot), "seeded counterattack snapshot valid")
	return snapshot


func test_format30_counterattack_events_roundtrip_and_public_fields() -> void:
	var state = _state()
	var snapshot := _seed_counterattack_events(state, [
		_counterattack_event("attack", "p_bao_an", "e_blade", Vector2i(2, 6), Vector2i(3, 5)),
		_counterattack_event(
			"skill", "p_bao_an", "h_e", {"col": 4, "row": 0}, Vector2i(2, 6),
			2, 2, false, 26, 0, true
		),
		_counterattack_event(
			"thorns", "p_bao_an", "e_thorns", Vector2i(2, 6), Vector2i(5, 3),
			0, 0, true, 10, 1, false
		),
	])
	assert_eq(int(snapshot.get("format", 0)), 37, "snapshot format 37")
	assert_true(SnapshotScript.is_valid(snapshot), "format 37 snapshot valid")
	# 共享常量字段表必须与实际公开的 12 个字段一致（capture/validate 同源，无未用常量）。
	assert_eq(FormatScript.COUNTERATTACK_EVENT_FIELDS.size(), 12, "EVENT_FIELDS lists 12 fields")
	var sorted_const: Array = FormatScript.COUNTERATTACK_EVENT_FIELDS.duplicate()
	sorted_const.sort()
	var sorted_expected: Array = COUNTERATTACK_FIELDS.duplicate()
	sorted_expected.sort()
	assert_eq(sorted_const, sorted_expected, "EVENT_FIELDS matches actual 12 public fields")
	assert_eq(int(snapshot.get("counterattack_seq", 0)), 3, "counterattack seq = cumulative count")
	var events: Array = snapshot.get("counterattack_events", [])
	assert_eq(events.size(), 3, "three public counterattack events captured")

	# 每条事件恰好 12 个公开字段（无 ability_id / allow 等额外字段）。
	for raw in events:
		assert_eq((raw as Dictionary).size(), 12, "event exposes exactly 12 public fields")
		for field in COUNTERATTACK_FIELDS:
			assert_true((raw as Dictionary).has(field), "field %s present" % field)

	var attack_event: Dictionary = events[0]
	assert_eq(str(attack_event.get("type", "")), "counterattack", "event type")
	assert_eq(str(attack_event.get("attacker_id", "")), "p_bao_an", "attacker id (counterattacker)")
	assert_eq(str(attack_event.get("target_id", "")), "e_blade", "target id (damage source)")
	assert_eq(str(attack_event.get("trigger", "")), "attack", "trigger attack")
	assert_eq(attack_event.get("cell", {}), {"col": 2, "row": 6}, "Vector2i cell -> {col,row}")
	assert_eq(attack_event.get("target_cell", {}), {"col": 3, "row": 5}, "Vector2i target_cell -> {col,row}")
	assert_eq(int(attack_event.get("damage", 0)), 2, "damage public")
	assert_eq(int(attack_event.get("hp_lost", 0)), 2, "hp_lost public")
	assert_false(bool(attack_event.get("blocked", true)), "blocked public")
	assert_eq(int(attack_event.get("target_hp", 0)), 8, "target_hp public")
	assert_eq(int(attack_event.get("reflected", 0)), 0, "reflected public")
	assert_true(bool(attack_event.get("ranged", false)), "ranged public")

	var skill_event: Dictionary = events[1]
	assert_eq(str(skill_event.get("trigger", "")), "skill", "trigger skill")
	assert_eq(skill_event.get("cell", {}), {"col": 4, "row": 0}, "dict cell kept as {col,row}")
	assert_eq(skill_event.get("target_cell", {}), {"col": 2, "row": 6}, "dict target_cell kept")
	assert_eq(int(skill_event.get("target_hp", 0)), 26, "hero target hp public")
	var thorns_event: Dictionary = events[2]
	assert_eq(str(thorns_event.get("trigger", "")), "thorns", "trigger thorns")
	assert_true(bool(thorns_event.get("blocked", false)), "blocked flag public")
	assert_eq(int(thorns_event.get("reflected", 0)), 1, "reflected public")
	assert_false(bool(thorns_event.get("ranged", true)), "ranged false public")

	# 无新隐藏信息：按视角裁剪的快照仍带同一份公开事件，池余量仍私有。
	var online := SnapshotScript.capture(state, "enemy")
	assert_true(online.has("counterattack_seq") and online.has("counterattack_events"),
		"online snapshot carries public counterattack events")
	assert_eq(online.get("counterattack_events"), events, "both sides see identical events")
	assert_false(online.has("shop_pool_remaining"), "online snapshot hides pool counts")

	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply format 37 snapshot")
	assert_eq(int(FormatScript.counterattack_seq_of(mirror)), 3, "seq mirrored")
	var mirrored: Array = FormatScript.counterattack_events_of(mirror)
	assert_eq(mirrored.size(), 3, "events mirrored")
	assert_eq((mirrored[0] as Dictionary).get("cell", {}), {"col": 2, "row": 6}, "mirrored cell kept")
	assert_eq(str((mirrored[1] as Dictionary).get("trigger", "")), "skill", "mirrored trigger kept")
	assert_true(bool((mirrored[0] as Dictionary).get("ranged", false)), "mirrored bool kept")


func test_format30_counterattack_missing_fields_default_and_clear_stale() -> void:
	var state = _state()
	var snapshot := _seed_counterattack_events(
		state, [_counterattack_event(), _counterattack_event("thorns")]
	)
	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "seed mirror with counterattack events")
	assert_eq(int(FormatScript.counterattack_seq_of(mirror)), 2, "seeded seq")

	# format 32 旧快照无 counterattack 字段 → 合法、回落 seq 0 / 空事件、清理镜像残留。
	var legacy := snapshot.duplicate(true)
	legacy["format"] = 36
	legacy.erase("counterattack_seq")
	legacy.erase("counterattack_events")
	legacy.erase("walls")
	legacy.erase("wall_seq")
	legacy.erase("wall_events")
	assert_true(SnapshotScript.is_valid(legacy), "format 32 (no counterattack fields) valid")
	assert_true(SnapshotScript.apply(legacy, mirror), "format 32 snapshot applies without error")
	assert_eq(int(FormatScript.counterattack_seq_of(mirror)), 0, "stale counterattack seq cleared")
	assert_eq(FormatScript.counterattack_events_of(mirror).size(), 0, "stale events cleared")


func test_format30_counterattack_slice_replay_contract() -> void:
	# 全量累积 + seq=size：客机按 [seq_before:seq_after] 只回放新切片，不重播历史。
	var state = _state()
	var first := _seed_counterattack_events(state, [
		_counterattack_event("attack"),
		_counterattack_event("skill", "p_bao_an", "h_e", Vector2i(2, 6), Vector2i(4, 0)),
	])
	assert_eq(int(first.get("counterattack_seq", 0)), 2, "first seq = 2")
	var all_events := [
		_counterattack_event("attack"),
		_counterattack_event("skill", "p_bao_an", "h_e", Vector2i(2, 6), Vector2i(4, 0)),
		_counterattack_event("attack", "p_bao_an", "e_blade2", Vector2i(2, 6), Vector2i(3, 4)),
		_counterattack_event("thorns"),
	]
	FormatScript.set_counterattack_events(state, all_events.size(), all_events)
	var second := SnapshotScript.capture(state)
	assert_eq(int(second.get("counterattack_seq", 0)), 4, "second seq = 4")
	var all: Array = second.get("counterattack_events", [])
	assert_eq(all.size(), 4, "cumulative events kept")
	var new_slice: Array = []
	for i in range(int(first.get("counterattack_seq", 0)), int(second.get("counterattack_seq", 0))):
		new_slice.append((all[i] as Dictionary).duplicate(true))
	assert_eq(new_slice.size(), 2, "only 2 new events in slice")
	assert_eq(str((new_slice[0] as Dictionary).get("target_id", "")), "e_blade2", "slice starts at index 2")
	assert_eq(str((new_slice[1] as Dictionary).get("trigger", "")), "thorns", "slice keeps order")


func test_format30_counterattack_invalid_fields_rejected() -> void:
	var state = _state()
	var snapshot := _seed_counterattack_events(state, [_counterattack_event()])

	var bad_seq := snapshot.duplicate(true)
	bad_seq["counterattack_seq"] = -1
	assert_false(SnapshotScript.is_valid(bad_seq), "negative counterattack_seq rejected")
	var seq_mismatch := snapshot.duplicate(true)
	seq_mismatch["counterattack_seq"] = 2
	assert_false(SnapshotScript.is_valid(seq_mismatch), "seq != events.size() rejected")
	var missing_seq := snapshot.duplicate(true)
	missing_seq.erase("counterattack_seq")
	assert_false(SnapshotScript.is_valid(missing_seq), "events without seq rejected")
	var missing_events := snapshot.duplicate(true)
	missing_events.erase("counterattack_events")
	assert_false(SnapshotScript.is_valid(missing_events), "seq without events rejected")
	var empty_ok := snapshot.duplicate(true)
	empty_ok["counterattack_events"] = []
	empty_ok["counterattack_seq"] = 0
	assert_true(SnapshotScript.is_valid(empty_ok), "empty events with seq 0 valid")
	var empty_bad_seq := snapshot.duplicate(true)
	empty_bad_seq["counterattack_events"] = []
	empty_bad_seq["counterattack_seq"] = 1
	assert_false(SnapshotScript.is_valid(empty_bad_seq), "empty events with seq 1 rejected")
	var bad_events := snapshot.duplicate(true)
	bad_events["counterattack_events"] = {}
	assert_false(SnapshotScript.is_valid(bad_events), "non-array counterattack events rejected")
	var bad_entry := snapshot.duplicate(true)
	bad_entry["counterattack_events"] = ["counterattack"]
	assert_false(SnapshotScript.is_valid(bad_entry), "non-dict counterattack event rejected")

	# 每条事件 12 个公开字段必填：缺任一字段都拒。
	for field in COUNTERATTACK_FIELDS:
		var missing_field := snapshot.duplicate(true)
		(missing_field["counterattack_events"] as Array)[0].erase(field)
		assert_false(SnapshotScript.is_valid(missing_field), "missing field %s rejected" % field)

	var bad_type := snapshot.duplicate(true)
	(bad_type["counterattack_events"] as Array)[0]["type"] = "counterattack_extra"
	assert_false(SnapshotScript.is_valid(bad_type), "wrong event type rejected")
	var bad_trigger := snapshot.duplicate(true)
	(bad_trigger["counterattack_events"] as Array)[0]["trigger"] = "magic"
	assert_false(SnapshotScript.is_valid(bad_trigger), "invalid trigger rejected")
	var empty_attacker := snapshot.duplicate(true)
	(empty_attacker["counterattack_events"] as Array)[0]["attacker_id"] = ""
	assert_false(SnapshotScript.is_valid(empty_attacker), "empty attacker_id rejected")
	var bad_target := snapshot.duplicate(true)
	(bad_target["counterattack_events"] as Array)[0]["target_id"] = 7
	assert_false(SnapshotScript.is_valid(bad_target), "non-string target_id rejected")
	var bad_number := snapshot.duplicate(true)
	(bad_number["counterattack_events"] as Array)[0]["damage"] = "two"
	assert_false(SnapshotScript.is_valid(bad_number), "non-numeric damage rejected")
	var negative_number := snapshot.duplicate(true)
	(negative_number["counterattack_events"] as Array)[0]["hp_lost"] = -1
	assert_false(SnapshotScript.is_valid(negative_number), "negative hp_lost rejected")
	var bad_bool := snapshot.duplicate(true)
	(bad_bool["counterattack_events"] as Array)[0]["blocked"] = 1
	assert_false(SnapshotScript.is_valid(bad_bool), "non-bool blocked rejected")
	var bad_bool2 := snapshot.duplicate(true)
	(bad_bool2["counterattack_events"] as Array)[0]["ranged"] = "yes"
	assert_false(SnapshotScript.is_valid(bad_bool2), "non-bool ranged rejected")
	var outside := snapshot.duplicate(true)
	(outside["counterattack_events"] as Array)[0]["cell"] = {"col": 8, "row": 6}
	assert_false(SnapshotScript.is_valid(outside), "out-of-board cell rejected")
	var outside_target := snapshot.duplicate(true)
	(outside_target["counterattack_events"] as Array)[0]["target_cell"] = {"col": 3, "row": 8}
	assert_false(SnapshotScript.is_valid(outside_target), "out-of-board target_cell rejected")
	var negative_cell := snapshot.duplicate(true)
	(negative_cell["counterattack_events"] as Array)[0]["cell"] = {"col": -1, "row": 6}
	assert_false(SnapshotScript.is_valid(negative_cell), "negative cell rejected")
	var malformed_cell := snapshot.duplicate(true)
	(malformed_cell["counterattack_events"] as Array)[0]["target_cell"] = {"col": "x", "row": 6}
	assert_false(SnapshotScript.is_valid(malformed_cell), "malformed target_cell rejected")

	# 超全量累积上限 4096 拒绝（防御恶意超长数组）。
	var too_many := snapshot.duplicate(true)
	var bloated: Array = []
	for i in 4097:
		bloated.append(_counterattack_event())
	too_many["counterattack_events"] = bloated
	too_many["counterattack_seq"] = 4097
	assert_false(SnapshotScript.is_valid(too_many), "over 4096 events rejected")


func test_format30_counterattack_capture_seq_equals_events_size() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	FormatScript.set_counterattack_events(state, 99, [_counterattack_event()])
	var snapshot := SnapshotScript.capture(state)
	assert_eq(int(snapshot.get("counterattack_seq", -1)), 1, "capture seq = events length")
	assert_eq((snapshot.get("counterattack_events", []) as Array).size(), 1, "one event captured")
	assert_true(SnapshotScript.is_valid(snapshot), "normalized seq/events snapshot valid")
	FormatScript.set_counterattack_events(state, 5, [])
	var empty := SnapshotScript.capture(state)
	assert_eq(int(empty.get("counterattack_seq", -1)), 0, "capture empty -> seq 0")
	assert_true(SnapshotScript.is_valid(empty), "empty captured snapshot valid")
	var mirror = _state()
	assert_true(SnapshotScript.apply(empty, mirror), "empty counterattack snapshot applies")
	assert_eq(FormatScript.counterattack_events_of(mirror).size(), 0, "mirror events empty")


## 未知额外字段前向兼容：capture 按 12 字段白名单收敛（不把额外字段写入公开契约），
## validate 不因额外字段误拒。
func test_format30_counterattack_core_extra_fields_tolerated() -> void:
	var state = _state()
	var event := _counterattack_event()
	event["ability_id"] = "ink_blade_strike"
	event["allow"] = true
	var snapshot := _seed_counterattack_events(state, [event])
	var events: Array = snapshot.get("counterattack_events", [])
	assert_eq(events.size(), 1, "event with core extras captured")
	var captured: Dictionary = events[0]
	assert_eq(captured.size(), 12, "capture whitelists exactly 12 fields")
	assert_false(captured.has("ability_id"), "extra ability_id not exposed")
	assert_false(captured.has("allow"), "extra allow not exposed")
	assert_eq(str(captured.get("attacker_id", "")), "p_bao_an", "public attacker kept")

	var with_extras := snapshot.duplicate(true)
	(with_extras["counterattack_events"] as Array)[0]["ability_id"] = "ink_blade_strike"
	(with_extras["counterattack_events"] as Array)[0]["allow"] = true
	assert_true(SnapshotScript.is_valid(with_extras), "validator tolerates extra fields")
	var mirror = _state()
	assert_true(SnapshotScript.apply(with_extras, mirror), "apply snapshot with extra fields")
	assert_eq(FormatScript.counterattack_events_of(mirror).size(), 1, "extra fields do not break mirror")


# ---------------------------------------------------------------------------
# 格式 31：安检墙 walls[] / wall_seq / wall_events[]（全量累积、seq=size；
# walls 每条恰好 6 字段、spawn 7 / damaged 11 / destroyed 5 字段；旧 30 缺省清残留；
# 无新隐藏信息、无随机，见 spec §4.1）
# ---------------------------------------------------------------------------

const WALL_FIELDS_LIST := ["wall_id", "owner_id", "owner_side", "cells", "hp", "max_hp"]
const WALL_SPAWN_FIELDS := [
	"type", "wall_id", "owner_id", "owner_side", "cells", "hp", "max_hp",
]
const WALL_DAMAGED_FIELDS := [
	"type", "wall_id", "owner_id", "owner_side", "attacker_id", "target_cell",
	"cells", "damage", "hp", "max_hp", "ranged",
]
const WALL_DESTROYED_FIELDS := ["type", "wall_id", "owner_id", "owner_side", "cells"]
const WALL_FIXTURE_CELLS := [Vector2i(2, 5), Vector2i(3, 5), Vector2i(4, 5)]


func _wall_cells_vec(cells = null) -> Array:
	return (WALL_FIXTURE_CELLS if cells == null else cells).duplicate()


func _wall_spawn_event(
	cells = null, hp := 90, max_hp := 90, wall_id := "wall_1"
) -> Dictionary:
	return {
		"type": "spawn", "wall_id": wall_id, "owner_id": "p_bao",
		"owner_side": "player", "cells": _wall_cells_vec(cells),
		"hp": hp, "max_hp": max_hp,
	}


func _wall_damaged_event(
	target_cell := Vector2i(3, 5), damage := 50, hp := 40, max_hp := 90,
	ranged := false, cells = null, attacker_id := "e_probe", wall_id := "wall_1"
) -> Dictionary:
	return {
		"type": "damaged", "wall_id": wall_id, "owner_id": "p_bao",
		"owner_side": "player", "attacker_id": attacker_id,
		"target_cell": target_cell, "cells": _wall_cells_vec(cells),
		"damage": damage, "hp": hp, "max_hp": max_hp, "ranged": ranged,
	}


func _wall_destroyed_event(cells = null, wall_id := "wall_1") -> Dictionary:
	return {
		"type": "destroyed", "wall_id": wall_id, "owner_id": "p_bao",
		"owner_side": "player", "cells": _wall_cells_vec(cells),
	}


func _seed_wall_snapshot(
	state, events: Array, with_wall := true, wall_hp := 40, wall_max_hp := 90, seq := -1,
	wall_cells = null
) -> Dictionary:
	MatchFlowScript.start_match(state)
	if with_wall:
		assert_true(
			state.board.place_wall(
				"wall_1", "p_bao", "player", _wall_cells_vec(wall_cells),
				wall_hp, wall_max_hp
			),
			"place wall fixture"
		)
	FormatScript.set_wall_events(state, events.size() if seq < 0 else seq, events)
	var snapshot := SnapshotScript.capture(state)
	assert_true(SnapshotScript.is_valid(snapshot), "seeded wall snapshot valid")
	return snapshot


func test_format31_walls_and_events_roundtrip_and_public_fields() -> void:
	assert_eq(FormatScript.WALL_FIELDS, WALL_FIELDS_LIST, "WALL_FIELDS matches 6 fields")
	assert_eq(FormatScript.WALL_EVENT_FIELDS["spawn"], WALL_SPAWN_FIELDS, "spawn fields")
	assert_eq(FormatScript.WALL_EVENT_FIELDS["damaged"], WALL_DAMAGED_FIELDS, "damaged fields")
	assert_eq(
		FormatScript.WALL_EVENT_FIELDS["destroyed"], WALL_DESTROYED_FIELDS, "destroyed fields"
	)
	var state = _state()
	var snapshot := _seed_wall_snapshot(state, [
		_wall_spawn_event(),
		_wall_damaged_event(Vector2i(3, 5), 50, 40, 90, false),
	])
	assert_eq(int(snapshot.get("format", 0)), 37, "snapshot format 37")
	assert_true(SnapshotScript.is_valid(snapshot), "format 37 snapshot valid")
	assert_eq(int(snapshot.get("wall_seq", 0)), 2, "wall_seq == wall_events.size()")
	var walls: Array = snapshot.get("walls", [])
	assert_eq(walls.size(), 1, "one active wall captured")
	var wall: Dictionary = walls[0]
	assert_eq(wall.size(), 6, "wall entry exposes exactly 6 public fields")
	for field in WALL_FIELDS_LIST:
		assert_true(wall.has(field), "wall field %s present" % field)
	assert_eq(str(wall.get("wall_id", "")), "wall_1", "wall id public")
	assert_eq(str(wall.get("owner_id", "")), "p_bao", "owner id public")
	assert_eq(str(wall.get("owner_side", "")), "player", "owner side public")
	assert_eq(wall.get("cells", []), [
		{"col": 2, "row": 5}, {"col": 3, "row": 5}, {"col": 4, "row": 5},
	], "cells Vector2i -> public {col,row} in order")
	assert_eq(int(wall.get("hp", 0)), 40, "wall hp public")
	assert_eq(int(wall.get("max_hp", 0)), 90, "wall max_hp public")

	var events: Array = snapshot.get("wall_events", [])
	assert_eq(events.size(), 2, "two public wall events captured")
	var spawn_event: Dictionary = events[0]
	assert_eq(spawn_event.size(), 7, "spawn event exactly 7 fields")
	for field in WALL_SPAWN_FIELDS:
		assert_true(spawn_event.has(field), "spawn field %s present" % field)
	assert_eq(str(spawn_event.get("type", "")), "spawn", "spawn type")
	assert_eq(spawn_event.get("cells", []), [
		{"col": 2, "row": 5}, {"col": 3, "row": 5}, {"col": 4, "row": 5},
	], "spawn cells public")
	assert_eq(int(spawn_event.get("hp", 0)), 90, "spawn hp public")
	assert_eq(int(spawn_event.get("max_hp", 0)), 90, "spawn max_hp public")
	var damaged_event: Dictionary = events[1]
	assert_eq(damaged_event.size(), 11, "damaged event exactly 11 fields")
	for field in WALL_DAMAGED_FIELDS:
		assert_true(damaged_event.has(field), "damaged field %s present" % field)
	assert_eq(str(damaged_event.get("attacker_id", "")), "e_probe", "attacker id public")
	assert_eq(damaged_event.get("target_cell", {}), {"col": 3, "row": 5},
		"target_cell Vector2i -> {col,row}")
	assert_eq(int(damaged_event.get("damage", 0)), 50, "damage public")
	assert_eq(int(damaged_event.get("hp", 0)), 40, "damaged hp public")
	assert_eq(int(damaged_event.get("max_hp", 0)), 90, "damaged max_hp public")
	assert_eq(typeof(damaged_event.get("ranged", null)), TYPE_BOOL, "ranged is bool")
	assert_false(bool(damaged_event.get("ranged", true)), "ranged value public")

	# 无新隐藏信息：按视角裁剪的快照仍带同一份公开 walls / 事件，池余量仍私有。
	var online := SnapshotScript.capture(state, "enemy")
	assert_true(online.has("walls") and online.has("wall_seq") and online.has("wall_events"),
		"online snapshot carries public wall state/events")
	assert_eq(online.get("walls"), walls, "both sides see identical walls")
	assert_eq(online.get("wall_events"), events, "both sides see identical wall events")
	assert_false(online.has("shop_pool_remaining"), "online snapshot hides pool counts")

	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply format 37 snapshot")
	assert_eq(mirror.wall_seq, 2, "wall_seq mirrored")
	assert_eq(mirror.wall_events.size(), 2, "wall events mirrored")
	var mirrored_wall: Dictionary = mirror.board.wall_info("wall_1")
	assert_true(not mirrored_wall.is_empty(), "wall restored on mirror board")
	assert_eq(mirrored_wall.get("cells", []), WALL_FIXTURE_CELLS, "wall cells restored as Vector2i")
	assert_eq(int(mirrored_wall.get("hp", 0)), 40, "wall hp restored")
	assert_eq(int(mirrored_wall.get("max_hp", 0)), 90, "wall max_hp restored")
	assert_true(mirror.board.is_occupied(Vector2i(3, 5)), "mirror wall occupies cell")
	assert_eq(str(mirror.board.unit_at(Vector2i(3, 5))), "", "wall is not a unit")
	assert_eq(int(mirror.next_wall_serial), 2, "next_wall_serial derived from wall id")
	var mirrored_spawn: Dictionary = mirror.wall_events[0]
	assert_eq(mirrored_spawn.get("cells", []), WALL_FIXTURE_CELLS,
		"mirrored spawn cells converted back to Vector2i")
	var mirrored_damaged: Dictionary = mirror.wall_events[1]
	assert_eq(mirrored_damaged.get("target_cell"), Vector2i(3, 5),
		"mirrored target_cell converted back to Vector2i")
	assert_eq(int(mirrored_damaged.get("damage", 0)), 50, "mirrored damage kept")


func test_format31_destroyed_event_and_wall_removed_roundtrip() -> void:
	var state = _state()
	var snapshot := _seed_wall_snapshot(state, [
		_wall_spawn_event(),
		_wall_damaged_event(Vector2i(4, 5), 40, 0, 90, true),
		_wall_destroyed_event(),
	], false)
	assert_eq((snapshot.get("walls", []) as Array).size(), 0, "no active walls after destroy")
	assert_eq(int(snapshot.get("wall_seq", 0)), 3, "seq = 3 accumulated events")
	var events: Array = snapshot.get("wall_events", [])
	var destroyed_event: Dictionary = events[2]
	assert_eq(destroyed_event.size(), 5, "destroyed event exactly 5 fields")
	for field in WALL_DESTROYED_FIELDS:
		assert_true(destroyed_event.has(field), "destroyed field %s present" % field)
	assert_eq(destroyed_event.get("cells", []), [
		{"col": 2, "row": 5}, {"col": 3, "row": 5}, {"col": 4, "row": 5},
	], "destroyed cells public")

	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply destroyed snapshot")
	assert_true(mirror.board.wall_ids().is_empty(), "mirror has no wall after destroyed")
	assert_false(mirror.board.is_occupied(Vector2i(3, 5)), "destroyed wall cells freed")
	assert_eq(mirror.wall_events.size(), 3, "destroyed events mirrored")
	assert_eq(mirror.wall_events[2].get("cells", []), WALL_FIXTURE_CELLS,
		"mirrored destroyed cells Vector2i")
	assert_eq(int(mirror.next_wall_serial), 1, "no active walls -> next serial 1")


func test_format31_legacy_format30_clears_wall_state() -> void:
	var state = _state()
	var snapshot := _seed_wall_snapshot(state, [
		_wall_spawn_event(),
		_wall_damaged_event(),
	])
	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "seed mirror with wall state")
	assert_true(not mirror.board.wall_info("wall_1").is_empty(), "seeded wall present")
	assert_eq(mirror.wall_seq, 2, "seeded seq")
	assert_eq(mirror.wall_events.size(), 2, "seeded events")
	assert_eq(int(mirror.next_wall_serial), 2, "seeded serial")

	# 旧快照（format 32）无 walls / wall_seq / wall_events → 合法、无墙 / seq 0 / 空事件、清残留。
	var legacy := snapshot.duplicate(true)
	legacy["format"] = 36
	legacy.erase("walls")
	legacy.erase("wall_seq")
	legacy.erase("wall_events")
	assert_true(SnapshotScript.is_valid(legacy), "format 32 (no wall fields) valid")
	assert_true(SnapshotScript.apply(legacy, mirror), "format 32 snapshot applies")
	assert_true(mirror.board.wall_ids().is_empty(), "stale walls cleared by legacy snapshot")
	assert_false(mirror.board.is_occupied(Vector2i(3, 5)), "stale wall cells freed")
	assert_eq(mirror.wall_seq, 0, "stale wall seq cleared")
	assert_eq(mirror.wall_events.size(), 0, "stale wall events cleared")
	assert_eq(int(mirror.next_wall_serial), 1, "serial reset for legacy snapshot")


func test_format31_walls_invalid_fields_rejected() -> void:
	var state = _state()
	var snapshot := _seed_wall_snapshot(state, [_wall_spawn_event()])
	assert_true(SnapshotScript.is_valid(snapshot), "base wall snapshot valid")

	var not_array := snapshot.duplicate(true)
	not_array["walls"] = {}
	assert_false(SnapshotScript.is_valid(not_array), "non-array walls rejected")
	var entry_not_dict := snapshot.duplicate(true)
	entry_not_dict["walls"] = ["wall_1"]
	assert_false(SnapshotScript.is_valid(entry_not_dict), "non-dict wall entry rejected")

	for field in WALL_FIELDS_LIST:
		var missing := snapshot.duplicate(true)
		((missing["walls"] as Array)[0] as Dictionary).erase(field)
		assert_false(SnapshotScript.is_valid(missing), "wall missing field %s rejected" % field)

	var empty_id := snapshot.duplicate(true)
	((empty_id["walls"] as Array)[0] as Dictionary)["wall_id"] = ""
	assert_false(SnapshotScript.is_valid(empty_id), "empty wall_id rejected")
	var long_id := snapshot.duplicate(true)
	((long_id["walls"] as Array)[0] as Dictionary)["wall_id"] = "x".repeat(33)
	assert_false(SnapshotScript.is_valid(long_id), "overlong wall_id rejected")
	var non_string_id := snapshot.duplicate(true)
	((non_string_id["walls"] as Array)[0] as Dictionary)["wall_id"] = 7
	assert_false(SnapshotScript.is_valid(non_string_id), "non-string wall_id rejected")
	var duplicate_id := snapshot.duplicate(true)
	var copy_wall: Dictionary = ((duplicate_id["walls"] as Array)[0] as Dictionary).duplicate(true)
	copy_wall["cells"] = [{"col": 5, "row": 5}]
	(duplicate_id["walls"] as Array).append(copy_wall)
	assert_false(SnapshotScript.is_valid(duplicate_id), "duplicate wall_id rejected")
	var empty_owner := snapshot.duplicate(true)
	((empty_owner["walls"] as Array)[0] as Dictionary)["owner_id"] = ""
	assert_false(SnapshotScript.is_valid(empty_owner), "empty owner_id rejected")
	var bad_side := snapshot.duplicate(true)
	((bad_side["walls"] as Array)[0] as Dictionary)["owner_side"] = "npc"
	assert_false(SnapshotScript.is_valid(bad_side), "invalid owner_side rejected")

	var bad_cells_variants := [
		{}, [], [],
		# format 31 / 3★ 1×5：cells 上限 WALL_CELLS_MAX=5 → 6 格连续非法（4/5 格连续合法）。
		[{"col": 0, "row": 5}, {"col": 1, "row": 5}, {"col": 2, "row": 5},
			{"col": 3, "row": 5}, {"col": 4, "row": 5}, {"col": 5, "row": 5}],
		# 5 格非连续（0,1,2,4,5 缺 3；max-min+1=6 != 5）。
		[{"col": 0, "row": 5}, {"col": 1, "row": 5}, {"col": 2, "row": 5},
			{"col": 4, "row": 5}, {"col": 5, "row": 5}],
		# 5 格跨行。
		[{"col": 1, "row": 5}, {"col": 2, "row": 5}, {"col": 3, "row": 5},
			{"col": 4, "row": 5}, {"col": 5, "row": 6}],
		# 5 格重复。
		[{"col": 1, "row": 5}, {"col": 2, "row": 5}, {"col": 2, "row": 5},
			{"col": 3, "row": 5}, {"col": 4, "row": 5}],
		# 5 格越界（col=8）。
		[{"col": 4, "row": 5}, {"col": 5, "row": 5}, {"col": 6, "row": 5},
			{"col": 7, "row": 5}, {"col": 8, "row": 5}],
		[{"col": 8, "row": 5}],
		[{"col": -1, "row": 5}],
		[{"col": 2, "row": 5}, {"col": 2, "row": 5}],
		[{"col": 2, "row": 5}, {"col": 3, "row": 6}],
		[{"col": 2, "row": 5}, {"col": 4, "row": 5}],
		# 4 格跨行 / 不连续仍非法。
		[{"col": 1, "row": 5}, {"col": 2, "row": 5}, {"col": 3, "row": 5},
			{"col": 4, "row": 6}],
		[{"col": 1, "row": 5}, {"col": 2, "row": 5}, {"col": 4, "row": 5},
			{"col": 5, "row": 5}],
		[{"col": "x", "row": 5}],
	]
	for bad_cells in bad_cells_variants:
		var bad := snapshot.duplicate(true)
		((bad["walls"] as Array)[0] as Dictionary)["cells"] = bad_cells
		assert_false(SnapshotScript.is_valid(bad), "invalid wall cells rejected: %s" % str(bad_cells))

	var zero_hp := snapshot.duplicate(true)
	((zero_hp["walls"] as Array)[0] as Dictionary)["hp"] = 0
	assert_false(SnapshotScript.is_valid(zero_hp), "active wall hp=0 rejected")
	var over_hp := snapshot.duplicate(true)
	((over_hp["walls"] as Array)[0] as Dictionary)["hp"] = 91
	assert_false(SnapshotScript.is_valid(over_hp), "active wall hp>max_hp rejected")
	var negative_hp := snapshot.duplicate(true)
	((negative_hp["walls"] as Array)[0] as Dictionary)["hp"] = -1
	assert_false(SnapshotScript.is_valid(negative_hp), "negative wall hp rejected")
	var bad_hp_type := snapshot.duplicate(true)
	((bad_hp_type["walls"] as Array)[0] as Dictionary)["hp"] = "90"
	assert_false(SnapshotScript.is_valid(bad_hp_type), "non-numeric wall hp rejected")
	var zero_max := snapshot.duplicate(true)
	((zero_max["walls"] as Array)[0] as Dictionary)["max_hp"] = 0
	((zero_max["walls"] as Array)[0] as Dictionary)["hp"] = 0
	assert_false(SnapshotScript.is_valid(zero_max), "wall max_hp<=0 rejected")
	var huge_max := snapshot.duplicate(true)
	((huge_max["walls"] as Array)[0] as Dictionary)["max_hp"] = 1000000
	assert_false(SnapshotScript.is_valid(huge_max), "wall max_hp over limit rejected")
	var too_many := snapshot.duplicate(true)
	var many: Array = []
	for i in 129:
		var entry: Dictionary = ((snapshot["walls"] as Array)[0] as Dictionary).duplicate(true)
		entry["wall_id"] = "wall_%d" % (i + 1)
		many.append(entry)
	too_many["walls"] = many
	assert_false(SnapshotScript.is_valid(too_many), "over 128 walls rejected")


func test_format31_wall_events_invalid_fields_rejected() -> void:
	var state = _state()
	var snapshot := _seed_wall_snapshot(state, [
		_wall_spawn_event(),
		_wall_damaged_event(),
		_wall_destroyed_event(),
	], false)
	assert_true(SnapshotScript.is_valid(snapshot), "base wall events snapshot valid")

	var negative_seq := snapshot.duplicate(true)
	negative_seq["wall_seq"] = -1
	assert_false(SnapshotScript.is_valid(negative_seq), "negative wall_seq rejected")
	var mismatch := snapshot.duplicate(true)
	mismatch["wall_seq"] = 2
	assert_false(SnapshotScript.is_valid(mismatch), "wall_seq != events.size() rejected")
	var only_seq := snapshot.duplicate(true)
	only_seq.erase("wall_events")
	assert_false(SnapshotScript.is_valid(only_seq), "wall_seq without wall_events rejected")
	var only_events := snapshot.duplicate(true)
	only_events.erase("wall_seq")
	assert_false(SnapshotScript.is_valid(only_events), "wall_events without wall_seq rejected")
	var bad_seq_type := snapshot.duplicate(true)
	bad_seq_type["wall_seq"] = "3"
	assert_false(SnapshotScript.is_valid(bad_seq_type), "non-numeric wall_seq rejected")
	var empty_bad_seq := snapshot.duplicate(true)
	empty_bad_seq["wall_events"] = []
	empty_bad_seq["wall_seq"] = 1
	assert_false(SnapshotScript.is_valid(empty_bad_seq), "empty events with non-zero seq rejected")
	var empty_ok := snapshot.duplicate(true)
	empty_ok["wall_events"] = []
	empty_ok["wall_seq"] = 0
	assert_true(SnapshotScript.is_valid(empty_ok), "empty events with seq 0 valid")
	var non_array := snapshot.duplicate(true)
	non_array["wall_events"] = {}
	assert_false(SnapshotScript.is_valid(non_array), "non-array wall_events rejected")
	var non_dict := snapshot.duplicate(true)
	non_dict["wall_events"] = ["spawn"]
	assert_false(SnapshotScript.is_valid(non_dict), "non-dict wall event rejected")
	var bad_type := snapshot.duplicate(true)
	bad_type["wall_events"] = [{"type": "explode"}]
	bad_type["wall_seq"] = 1
	assert_false(SnapshotScript.is_valid(bad_type), "unknown wall event type rejected")

	# 三类事件必填字段：缺任一字段都拒。
	for field in WALL_SPAWN_FIELDS:
		var missing := snapshot.duplicate(true)
		((missing["wall_events"] as Array)[0] as Dictionary).erase(field)
		assert_false(SnapshotScript.is_valid(missing), "spawn missing %s rejected" % field)
	for field in WALL_DAMAGED_FIELDS:
		var missing := snapshot.duplicate(true)
		((missing["wall_events"] as Array)[1] as Dictionary).erase(field)
		assert_false(SnapshotScript.is_valid(missing), "damaged missing %s rejected" % field)
	for field in WALL_DESTROYED_FIELDS:
		var missing := snapshot.duplicate(true)
		((missing["wall_events"] as Array)[2] as Dictionary).erase(field)
		assert_false(SnapshotScript.is_valid(missing), "destroyed missing %s rejected" % field)

	var bad_event_wall_id := snapshot.duplicate(true)
	((bad_event_wall_id["wall_events"] as Array)[0] as Dictionary)["wall_id"] = ""
	assert_false(SnapshotScript.is_valid(bad_event_wall_id), "event empty wall_id rejected")
	var bad_event_side := snapshot.duplicate(true)
	((bad_event_side["wall_events"] as Array)[0] as Dictionary)["owner_side"] = "npc"
	assert_false(SnapshotScript.is_valid(bad_event_side), "event invalid owner_side rejected")
	var bad_event_cells := snapshot.duplicate(true)
	((bad_event_cells["wall_events"] as Array)[0] as Dictionary)["cells"] = []
	assert_false(SnapshotScript.is_valid(bad_event_cells), "event empty cells rejected")
	var bad_event_cells_gap := snapshot.duplicate(true)
	((bad_event_cells_gap["wall_events"] as Array)[0] as Dictionary)["cells"] = [
		{"col": 2, "row": 5}, {"col": 4, "row": 5},
	]
	assert_false(SnapshotScript.is_valid(bad_event_cells_gap), "event non-contiguous cells rejected")
	var bad_event_hp := snapshot.duplicate(true)
	((bad_event_hp["wall_events"] as Array)[0] as Dictionary)["hp"] = 91
	assert_false(SnapshotScript.is_valid(bad_event_hp), "event hp>max_hp rejected")
	var negative_event_hp := snapshot.duplicate(true)
	((negative_event_hp["wall_events"] as Array)[1] as Dictionary)["hp"] = -1
	assert_false(SnapshotScript.is_valid(negative_event_hp), "event negative hp rejected")
	var zero_event_max := snapshot.duplicate(true)
	((zero_event_max["wall_events"] as Array)[0] as Dictionary)["max_hp"] = 0
	assert_false(SnapshotScript.is_valid(zero_event_max), "event max_hp<=0 rejected")
	# G2：spawn 事件必须 hp >= 1（生成即满血，不接受 0）；damaged 的 hp == 0 仍合法（见摧毁用例）。
	var zero_spawn_hp := snapshot.duplicate(true)
	((zero_spawn_hp["wall_events"] as Array)[0] as Dictionary)["hp"] = 0
	assert_false(SnapshotScript.is_valid(zero_spawn_hp), "spawn event hp=0 rejected")
	var zero_damage := snapshot.duplicate(true)
	((zero_damage["wall_events"] as Array)[1] as Dictionary)["damage"] = 0
	assert_false(SnapshotScript.is_valid(zero_damage), "damaged damage<=0 rejected")
	var negative_damage := snapshot.duplicate(true)
	((negative_damage["wall_events"] as Array)[1] as Dictionary)["damage"] = -3
	assert_false(SnapshotScript.is_valid(negative_damage), "damaged negative damage rejected")
	var non_number_damage := snapshot.duplicate(true)
	((non_number_damage["wall_events"] as Array)[1] as Dictionary)["damage"] = "50"
	assert_false(SnapshotScript.is_valid(non_number_damage), "damaged non-numeric damage rejected")
	var bad_ranged := snapshot.duplicate(true)
	((bad_ranged["wall_events"] as Array)[1] as Dictionary)["ranged"] = 1
	assert_false(SnapshotScript.is_valid(bad_ranged), "damaged non-bool ranged rejected")
	var bad_attacker := snapshot.duplicate(true)
	((bad_attacker["wall_events"] as Array)[1] as Dictionary)["attacker_id"] = ""
	assert_false(SnapshotScript.is_valid(bad_attacker), "damaged empty attacker_id rejected")
	var bad_target_cell := snapshot.duplicate(true)
	((bad_target_cell["wall_events"] as Array)[1] as Dictionary)["target_cell"] = {
		"col": 8, "row": 5,
	}
	assert_false(SnapshotScript.is_valid(bad_target_cell), "damaged target_cell out of board rejected")
	var malformed_target_cell := snapshot.duplicate(true)
	((malformed_target_cell["wall_events"] as Array)[1] as Dictionary)["target_cell"] = {
		"col": "x", "row": 5,
	}
	assert_false(SnapshotScript.is_valid(malformed_target_cell),
		"damaged malformed target_cell rejected")

	# 超 4096 条拒绝（防御恶意超长数组）。
	var too_many := snapshot.duplicate(true)
	var bloated: Array = []
	for i in 4097:
		bloated.append(_wall_destroyed_event())
	too_many["wall_events"] = bloated
	too_many["wall_seq"] = 4097
	assert_false(SnapshotScript.is_valid(too_many), "over 4096 wall events rejected")


func test_format31_capture_seq_equals_events_size_and_extra_fields_whitelisted() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	var event := _wall_spawn_event()
	event["gold"] = 999
	event["secret"] = "hidden"
	FormatScript.set_wall_events(state, 99, [event])
	var snapshot := SnapshotScript.capture(state)
	assert_eq(int(snapshot.get("wall_seq", -1)), 1, "capture seq = events length")
	var events: Array = snapshot.get("wall_events", [])
	assert_eq(events.size(), 1, "one event captured")
	var captured: Dictionary = events[0]
	assert_eq(captured.size(), 7, "capture whitelists exactly 7 spawn fields")
	assert_false(captured.has("gold"), "extra gold not exposed")
	assert_false(captured.has("secret"), "extra secret not exposed")
	assert_true(SnapshotScript.is_valid(snapshot), "normalized snapshot valid")

	FormatScript.set_wall_events(state, 5, [])
	var empty := SnapshotScript.capture(state)
	assert_eq(int(empty.get("wall_seq", -1)), 0, "capture empty -> seq 0")
	assert_true(SnapshotScript.is_valid(empty), "empty captured snapshot valid")

	var with_extras := snapshot.duplicate(true)
	(with_extras["wall_events"] as Array)[0]["grant"] = "gold"
	assert_true(SnapshotScript.is_valid(with_extras), "validator tolerates extra wall fields")
	var mirror = _state()
	assert_true(SnapshotScript.apply(with_extras, mirror), "apply snapshot with extra wall fields")
	assert_eq(mirror.wall_events.size(), 1, "extra fields do not break mirror")


## G1：walls 跨表/墙间重叠校验（validate 层拒绝，不等 apply 才失败）。
## 墙格不得压单位 / 多格占位 board_cells / 地面宝器；同快照两面墙不得共享格；不重叠仍合法。
func test_format31_walls_overlap_rejected_and_legal_non_overlap_ok() -> void:
	var state = _state()
	var snapshot := _seed_wall_snapshot(state, [_wall_spawn_event()])
	assert_true(SnapshotScript.is_valid(snapshot), "base wall snapshot valid")
	# 正例：墙与棋子（英雄在 (3,7)/(4,0)）不重叠的 wall+unit roundtrip 已在 roundtrip 用例覆盖；
	# 这里再确认墙 + 不重叠地面宝器合法。
	var legal_ground := snapshot.duplicate(true)
	legal_ground["ground_treasures"] = [
		{"col": 7, "row": 7, "treasure_id": "dinghai_shenzhen"},
	]
	assert_true(SnapshotScript.is_valid(legal_ground), "wall + non-overlapping ground valid")

	# 负例 1：墙格压单位（敌方英雄在 (4,0)）。
	var over_unit := snapshot.duplicate(true)
	((over_unit["walls"] as Array)[0] as Dictionary)["cells"] = [
		{"col": 3, "row": 0}, {"col": 4, "row": 0},
	]
	assert_false(SnapshotScript.is_valid(over_unit), "wall cells overlapping unit rejected")

	# 负例 2：墙格压多格占位 board_cells（法天象地 footprint）。
	var over_board_cell := snapshot.duplicate(true)
	over_board_cell["board_cells"] = [
		{"col": 2, "row": 5, "unit_id": "player_hero", "fatian": false},
	]
	assert_false(SnapshotScript.is_valid(over_board_cell), "wall cells overlapping board_cells rejected")
	var legal_board_cell := snapshot.duplicate(true)
	legal_board_cell["board_cells"] = [
		{"col": 7, "row": 7, "unit_id": "player_hero", "fatian": false},
	]
	assert_true(SnapshotScript.is_valid(legal_board_cell), "wall + non-overlapping board_cells valid")

	# 负例 3：墙格压地面宝器（walls 写入 seen_cells 后由既有一致性机制拒绝重叠）。
	var over_ground := snapshot.duplicate(true)
	over_ground["ground_treasures"] = [
		{"col": 3, "row": 5, "treasure_id": "dinghai_shenzhen"},
	]
	assert_false(SnapshotScript.is_valid(over_ground), "wall cells overlapping ground treasure rejected")

	# 负例 4：两墙共享格（wall_2 覆盖 wall_1 的 (4,5)）。
	var overlap_walls := snapshot.duplicate(true)
	var wall2: Dictionary = ((overlap_walls["walls"] as Array)[0] as Dictionary).duplicate(true)
	wall2["wall_id"] = "wall_2"
	wall2["cells"] = [{"col": 4, "row": 5}, {"col": 5, "row": 5}]
	wall2["hp"] = 60
	wall2["max_hp"] = 60
	(overlap_walls["walls"] as Array).append(wall2)
	assert_false(SnapshotScript.is_valid(overlap_walls), "two walls sharing a cell rejected")

	# 正例：两面互不重叠的墙合法。
	var disjoint_walls := snapshot.duplicate(true)
	var wall2_ok: Dictionary = wall2.duplicate(true)
	wall2_ok["cells"] = [{"col": 5, "row": 5}, {"col": 6, "row": 5}]
	(disjoint_walls["walls"] as Array).append(wall2_ok)
	assert_true(SnapshotScript.is_valid(disjoint_walls), "two non-overlapping walls valid")

	# 旧 format 33（缺省可选字段）仍合法。
	var legacy := snapshot.duplicate(true)
	legacy["format"] = 36
	legacy.erase("walls")
	legacy.erase("wall_seq")
	legacy.erase("wall_events")
	assert_true(SnapshotScript.is_valid(legacy), "legacy format 32 still valid")


## S3：pending_merge.unit_id 与 bench[].unit_id 可选字段（三合预留 / 毫毛救回保留）：
## 存在时必须为非空 String 且长度 <= 64；缺省容忍；apply 原样恢复。
func test_pending_merge_and_bench_unit_id_validation() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	var player = state.get_player("player")
	player.ensure_bench()
	state.pending_merge = {
		"side": "player", "piece_id": "bao_an", "star": 2, "bonuses": {},
		"unit_id": "player_bao_an_9",
	}
	player.set_bench_piece(0, "bao_an", 2, {}, [], 0, {}, "", "player_bao_an_10")
	var snapshot := SnapshotScript.capture(state)
	assert_true(SnapshotScript.is_valid(snapshot), "valid pending/bench unit_id snapshot")
	assert_eq(str(state.pending_merge.get("unit_id", "")), "player_bao_an_9", "seed pending id")
	var bench_entry: Dictionary = (snapshot["players"]["player"]["bench"] as Array)[0]
	assert_eq(str(bench_entry.get("unit_id", "")), "player_bao_an_10", "captured bench id")

	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply snapshot with unit ids")
	assert_eq(str(mirror.pending_merge.get("unit_id", "")), "player_bao_an_9", "pending id mirrored")
	assert_eq(str(mirror.get_player("player").bench_unit_id(0)), "player_bao_an_10",
		"bench id mirrored")

	# 缺省容忍：清掉两处 unit_id 后仍合法。
	var no_ids := snapshot.duplicate(true)
	(no_ids["pending_merge"] as Dictionary).erase("unit_id")
	((no_ids["players"] as Dictionary)["player"]["bench"] as Array)[0].erase("unit_id")
	assert_true(SnapshotScript.is_valid(no_ids), "missing unit_id fields tolerated")

	# pending_merge.unit_id 非法：空 / 非字符串 / 超长。
	for bad in ["", 7, "u".repeat(65)]:
		var bad_pending := snapshot.duplicate(true)
		(bad_pending["pending_merge"] as Dictionary)["unit_id"] = bad
		assert_false(SnapshotScript.is_valid(bad_pending),
			"invalid pending_merge.unit_id rejected: %s" % str(bad))

	# bench[].unit_id 非法：空 / 非字符串 / 超长。
	for bad in ["", 7, "u".repeat(65)]:
		var bad_bench := snapshot.duplicate(true)
		var bench_list: Array = (bad_bench["players"] as Dictionary)["player"]["bench"]
		(bench_list[0] as Dictionary)["unit_id"] = bad
		assert_false(SnapshotScript.is_valid(bad_bench),
			"invalid bench unit_id rejected: %s" % str(bad))


# ---------------------------------------------------------------------------
# 3★ 安检墙 1×5 / 每格 60（满 300）：format 仍 31，只把 cells 上限放宽到 1..5
# ---------------------------------------------------------------------------

const STAR3_WALL_CELLS := [
	Vector2i(1, 5), Vector2i(2, 5), Vector2i(3, 5), Vector2i(4, 5), Vector2i(5, 5),
]


func test_format31_star3_wall_five_cells_roundtrip_and_bounds() -> void:
	assert_eq(FormatScript.WALL_CELLS_MAX, 5, "WALL_CELLS_MAX is 5")
	assert_eq(FormatScript.FORMAT_VERSION, 37, "format version is 37")
	var expected_cells_public: Array = []
	for cell in STAR3_WALL_CELLS:
		expected_cells_public.append({"col": cell.x, "row": cell.y})

	# 5 格连续 / hp 200 max_hp 300：capture→validate→apply roundtrip。
	var state = _state()
	var snapshot5 := _seed_wall_snapshot(state, [
		_wall_spawn_event(STAR3_WALL_CELLS, 300, 300),
		_wall_damaged_event(Vector2i(4, 5), 100, 200, 300, true, STAR3_WALL_CELLS),
	], true, 200, 300, -1, STAR3_WALL_CELLS)
	assert_eq(int(snapshot5.get("format", 0)), 37, "3★ wall snapshot format 37")
	assert_true(SnapshotScript.is_valid(snapshot5), "5-cell 300hp wall snapshot valid")
	assert_eq(int(snapshot5.get("wall_seq", 0)), 2, "3★ wall seq 2")
	var walls5: Array = snapshot5.get("walls", [])
	assert_eq(walls5.size(), 1, "one 3★ wall captured")
	var wall5: Dictionary = walls5[0]
	assert_eq(wall5.size(), 6, "3★ wall still exactly 6 public fields")
	assert_eq(wall5.get("cells", []), expected_cells_public, "5 cells in col order")
	assert_eq(int(wall5.get("hp", 0)), 200, "3★ wall damaged hp 200")
	assert_eq(int(wall5.get("max_hp", 0)), 300, "3★ wall max_hp 300")
	var events5: Array = snapshot5.get("wall_events", [])
	assert_eq(events5.size(), 2, "3★ wall two events")
	var spawn5: Dictionary = events5[0]
	assert_eq(spawn5.size(), 7, "3★ spawn 7 fields")
	assert_eq(spawn5.get("cells", []), expected_cells_public, "3★ spawn cells 5")
	assert_eq(int(spawn5.get("hp", 0)), 300, "3★ spawn hp 300")
	assert_eq(int(spawn5.get("max_hp", 0)), 300, "3★ spawn max_hp 300")
	var damaged5: Dictionary = events5[1]
	assert_eq(damaged5.size(), 11, "3★ damaged 11 fields")
	assert_eq(damaged5.get("target_cell", {}), {"col": 4, "row": 5}, "3★ damaged target cell")
	assert_eq(int(damaged5.get("damage", 0)), 100, "3★ damaged damage")
	assert_eq(int(damaged5.get("hp", 0)), 200, "3★ damaged hp 200")
	assert_eq(int(damaged5.get("max_hp", 0)), 300, "3★ damaged max_hp 300")
	assert_true(bool(damaged5.get("ranged", false)), "3★ damaged ranged public")

	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot5, mirror), "apply 3★ wall snapshot")
	var mirrored: Dictionary = mirror.board.wall_info("wall_1")
	assert_true(not mirrored.is_empty(), "3★ wall restored on mirror")
	assert_eq(mirrored.get("cells", []), STAR3_WALL_CELLS, "mirror 5 cells Vector2i order")
	assert_eq(int(mirrored.get("hp", 0)), 200, "mirror 3★ hp 200")
	assert_eq(int(mirrored.get("max_hp", 0)), 300, "mirror 3★ max_hp 300")
	for cell in STAR3_WALL_CELLS:
		assert_true(mirror.board.is_occupied(cell), "3★ wall occupies %s" % str(cell))
		assert_eq(str(mirror.board.unit_at(cell)), "", "3★ wall cell has no unit")
	assert_eq(mirror.wall_seq, 2, "mirror 3★ seq 2")
	assert_eq(mirror.wall_events[0].get("cells", []), STAR3_WALL_CELLS,
		"mirror 3★ spawn cells Vector2i")
	assert_eq(mirror.wall_events[1].get("target_cell"), Vector2i(4, 5),
		"mirror 3★ damaged target Vector2i")
	assert_eq(int(mirror.next_wall_serial), 2, "mirror serial 2")

	# 摧毁：damaged(hp 0) + destroyed 同批，wall 从 walls[] 消失、5 格全释放。
	var state_dead = _state()
	var destroyed_snapshot := _seed_wall_snapshot(state_dead, [
		_wall_spawn_event(STAR3_WALL_CELLS, 300, 300),
		_wall_damaged_event(Vector2i(2, 5), 200, 0, 300, false, STAR3_WALL_CELLS),
		_wall_destroyed_event(STAR3_WALL_CELLS),
	], false)
	assert_true(SnapshotScript.is_valid(destroyed_snapshot), "3★ destroyed snapshot valid")
	assert_eq(int(destroyed_snapshot.get("wall_seq", 0)), 3, "3★ destroyed seq 3")
	var mirror_dead = _state()
	assert_true(SnapshotScript.apply(destroyed_snapshot, mirror_dead),
		"apply 3★ destroyed snapshot")
	assert_true(mirror_dead.board.wall_ids().is_empty(), "mirror 3★ wall removed")
	for cell in STAR3_WALL_CELLS:
		assert_false(mirror_dead.board.is_occupied(cell), "3★ destroyed cell freed %s" % str(cell))
	assert_eq(mirror_dead.wall_events[2].get("cells", []), STAR3_WALL_CELLS,
		"mirror 3★ destroyed cells Vector2i")

	# 4 格连续合法（校验统一 1..5 连续）：1×4 / 240。
	var state4 = _state()
	var four_cells := [Vector2i(2, 5), Vector2i(3, 5), Vector2i(4, 5), Vector2i(5, 5)]
	var snapshot4 := _seed_wall_snapshot(state4, [
		_wall_spawn_event(four_cells, 240, 240),
	], true, 240, 240, -1, four_cells)
	assert_true(SnapshotScript.is_valid(snapshot4), "4-cell contiguous wall valid")

	# 边界负例：5 格 hp=301 > max_hp=300 拒绝；spawn hp=0 拒绝；max_hp=300 合法已由上覆盖；
	# 事件 cells 超 5（6 格）/ 5 格非连续 也走同一校验拒绝。
	var over_hp := snapshot5.duplicate(true)
	((over_hp["walls"] as Array)[0] as Dictionary)["hp"] = 301
	assert_false(SnapshotScript.is_valid(over_hp), "5-cell hp>max_hp rejected")
	var spawn_zero := snapshot5.duplicate(true)
	((spawn_zero["wall_events"] as Array)[0] as Dictionary)["hp"] = 0
	assert_false(SnapshotScript.is_valid(spawn_zero), "5-cell spawn hp=0 rejected")
	var six_cells_public: Array = []
	for i in range(0, 6):
		six_cells_public.append({"col": i, "row": 5})
	var bad_event_six := destroyed_snapshot.duplicate(true)
	((bad_event_six["wall_events"] as Array)[2] as Dictionary)["cells"] = six_cells_public
	assert_false(SnapshotScript.is_valid(bad_event_six), "event cells >5 rejected")
	var bad_event_gap := destroyed_snapshot.duplicate(true)
	((bad_event_gap["wall_events"] as Array)[2] as Dictionary)["cells"] = [
		{"col": 1, "row": 5}, {"col": 2, "row": 5}, {"col": 3, "row": 5},
		{"col": 5, "row": 5}, {"col": 6, "row": 5},
	]
	assert_false(SnapshotScript.is_valid(bad_event_gap), "event 5-cell non-contiguous rejected")


# ---------------------------------------------------------------------------
# format 32 · 小雪：误打误撞 / 雪中迷途 / 闪避公开事件 + confusion_turns + limited_used
# ---------------------------------------------------------------------------

func _add_fixture_unit(state, unit_id: String, side: String, cell: Vector2i) -> void:
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, "ink_blade", {
		"stats": {"hp": 20, "atk": 4, "mov": 3, "rng": 1},
		"rarity": 1,
		"abilities": ["basic_attack"],
	}, side, cell, 1)
	unit.entry_seq = state.next_entry_seq()
	state.get_player(side).add_unit(unit)
	assert_true(state.board.place(unit_id, cell), "place fixture unit %s" % unit_id)


func _misdirect_event(
	actual_id := "e_other", immune := false, dodged := false, fx := ""
) -> Dictionary:
	return MisTargetRulesDataScript.build_event(
		"p_xue", "e_target", Vector2i(2, 5), actual_id, Vector2i(4, 3),
		24, 24, 16, true, false, 0, fx, dodged, immune
	)


func _confusion_cast_event() -> Dictionary:
	return TargetConfusionRulesDataScript.build_cast_event(
		"p_xue", "player", "enemy", Vector2i(4, 0), 1
	)


func _confusion_redirect_event() -> Dictionary:
	return TargetConfusionRulesDataScript.build_redirect_event(
		"e_probe", "enemy", "attack", "", "p_xue", Vector2i(2, 6),
		"p_other", Vector2i(3, 6)
	)


func _confusion_expired_event() -> Dictionary:
	return {
		"type": "confusion_expired",
		"target_side": "enemy",
		"owner_side": "player",
		"reason": "expired",
	}


func _dodge_event(
	unit_id := "p_xue", source_id := "e_probe", kind := "attack",
	cell := Vector2i(2, 6)
) -> Dictionary:
	return {
		"type": "dodge",
		"unit_id": unit_id,
		"source_id": source_id,
		"source_kind": kind,
		"cell": cell,
	}


func _seed_xiaoxue_snapshot(state) -> Dictionary:
	MatchFlowScript.start_match(state)
	state.get_hero("enemy").add_timed_effect("target_confusion", "player", 1, {
		"caster_id": "p_xue", "caster_side": "player", "chance": 0.5,
		"ability_id": "xiaoxue_xuezhongmitu",
	})
	MisTargetRulesScript.record_events(state, [
		_misdirect_event(), _misdirect_event("e_other2", true, true, "dinghai_strike"),
	])
	TargetConfusionRulesScript.record_events(state, [
		_confusion_cast_event(), _confusion_redirect_event(), _confusion_expired_event(),
	])
	DodgeRulesScript.record_events(state, [
		_dodge_event(), _dodge_event("p_xue", "", "skill", Vector2i(5, 5)),
	])
	var snapshot := SnapshotScript.capture(state)
	assert_true(SnapshotScript.is_valid(snapshot), "seeded format 37 snapshot valid")
	return snapshot


func test_format32_misdirect_events_roundtrip_and_public_fields() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	var core_event := _misdirect_event("e_other", true, false, "dinghai_strike")
	core_event["extra_secret"] = "drop"  # 核心额外字段不进公开快照（白名单捕获）
	MisTargetRulesScript.record_events(state, [core_event])
	var snapshot := SnapshotScript.capture(state)
	assert_eq(int(snapshot.get("format", 0)), 37, "format 37")
	assert_eq(int(snapshot.get("misdirect_seq", -1)), 1, "capture seq == events size")
	assert_eq(snapshot.get("misdirect_seq"), (snapshot.get("misdirect_events") as Array).size(),
		"seq == events.size()")
	var events: Array = snapshot.get("misdirect_events", [])
	assert_eq(events.size(), 1, "one misdirect event captured")
	var public_event: Dictionary = events[0]
	assert_eq(public_event.size(), 15, "misdirect event exactly 15 public fields")
	for field in XiaoxueFormatScript.MISDIRECT_EVENT_FIELDS:
		assert_true(public_event.has(field), "missing public field %s" % field)
	assert_false(public_event.has("extra_secret"), "extra core field not captured")
	assert_eq(str(public_event.get("type", "")), "misdirect_attack", "type")
	assert_eq(public_event.get("chosen_cell"), {"col": 2, "row": 5}, "chosen_cell public")
	assert_eq(public_event.get("actual_cell"), {"col": 4, "row": 3}, "actual_cell public")
	assert_eq(int(public_event.get("damage", -1)), 24, "damage")
	assert_true(bool(public_event.get("immune", false)), "immune")
	assert_false(bool(public_event.get("dodged", true)), "dodged")
	assert_eq(str(public_event.get("attack_fx", "")), "dinghai_strike", "attack_fx")
	# 未知额外字段容忍（前向兼容）。
	var with_extras := snapshot.duplicate(true)
	((with_extras["misdirect_events"] as Array)[0] as Dictionary)["grant"] = "gold"
	assert_true(SnapshotScript.is_valid(with_extras), "extra misdirect fields tolerated")

	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply misdirect snapshot")
	assert_eq(XiaoxueFormatScript.misdirect_seq_of(mirror), 1, "mirror seq")
	var mirrored: Array = XiaoxueFormatScript.misdirect_events_of(mirror)
	assert_eq(mirrored.size(), 1, "mirror events")
	var first: Dictionary = mirrored[0]
	assert_eq(first.get("chosen_cell"), Vector2i(2, 5), "mirror chosen_cell Vector2i")
	assert_eq(first.get("actual_cell"), Vector2i(4, 3), "mirror actual_cell Vector2i")
	assert_eq(str(first.get("attacker_id", "")), "p_xue", "attacker_id roundtrip")
	assert_eq(str(first.get("chosen_target_id", "")), "e_target", "chosen_target_id roundtrip")
	assert_eq(str(first.get("actual_target_id", "")), "e_other", "actual_target_id roundtrip")
	assert_true(bool(first.get("immune", false)), "immune roundtrip")
	assert_eq(int((mirror.get_meta("misdirect_seq", -1))), 1, "meta seq synced")
	assert_eq((mirror.get_meta("misdirect_events", []) as Array).size(), 1, "meta events synced")


func test_format32_confusion_events_roundtrip_and_player_turns() -> void:
	var state = _state()
	var snapshot := _seed_xiaoxue_snapshot(state)
	assert_eq(int(snapshot.get("confusion_seq", -1)), 3, "confusion seq == events size")
	var events: Array = snapshot.get("confusion_events", [])
	assert_eq(events.size(), 3, "three confusion events")
	var cast: Dictionary = events[0]
	assert_eq(cast.size(), 6, "confusion_cast exactly 6 fields")
	assert_eq(cast.get("cell"), {"col": 4, "row": 0}, "cast cell public")
	var redirect: Dictionary = events[1]
	assert_eq(redirect.size(), 9, "confusion_redirect exactly 9 fields")
	assert_eq(redirect.get("chosen_cell"), {"col": 2, "row": 6}, "redirect chosen_cell public")
	assert_eq(redirect.get("actual_cell"), {"col": 3, "row": 6}, "redirect actual_cell public")
	var expired: Dictionary = events[2]
	assert_eq(expired.size(), 4, "confusion_expired exactly 4 fields")
	assert_eq(str(expired.get("reason", "")), "expired", "expired reason")
	var players: Dictionary = snapshot.get("players", {})
	assert_eq(int((players["player"] as Dictionary).get("confusion_turns", -1)), 0,
		"player confusion_turns 0")
	assert_eq(int((players["enemy"] as Dictionary).get("confusion_turns", -1)), 1,
		"enemy confusion_turns 1 from active timed effect")

	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply confusion snapshot")
	assert_eq(XiaoxueFormatScript.confusion_seq_of(mirror), 3, "mirror confusion seq")
	var mirrored: Array = XiaoxueFormatScript.confusion_events_of(mirror)
	assert_eq(mirrored.size(), 3, "mirror confusion events")
	assert_eq((mirrored[0] as Dictionary).get("cell"), Vector2i(4, 0), "mirror cast cell Vector2i")
	assert_eq((mirrored[1] as Dictionary).get("chosen_cell"), Vector2i(2, 6),
		"mirror redirect chosen_cell Vector2i")
	assert_eq((mirrored[1] as Dictionary).get("actual_cell"), Vector2i(3, 6),
		"mirror redirect actual_cell Vector2i")
	assert_eq(TargetConfusionRulesScript.confusion_turns(mirror, "enemy"), 1,
		"mirror enemy hero confusion turns restored")
	assert_eq(TargetConfusionRulesScript.confusion_turns(mirror, "player"), 0,
		"mirror player hero not confused")
	var active: Dictionary = TargetConfusionRulesScript.active_confusion(mirror, "enemy")
	assert_eq(str(active.get("caster_side", "")), "player", "restored owner side = opponent")
	assert_eq(str(active.get("caster_id", "")), "player_hero", "restored caster id = opposing hero")
	assert_true(absf(float(active.get("chance", 0.0)) - 0.5) < 0.0001, "restored chance 0.5")

	# 清零恢复：confusion_turns 0 → 清两英雄旧 target_confusion。
	var cleared := snapshot.duplicate(true)
	((cleared["players"] as Dictionary)["enemy"] as Dictionary)["confusion_turns"] = 0
	assert_true(SnapshotScript.apply(cleared, mirror), "apply cleared confusion_turns snapshot")
	assert_eq(TargetConfusionRulesScript.confusion_turns(mirror, "enemy"), 0,
		"confusion cleared when turns 0")


func test_format32_dodge_events_roundtrip_and_roundtrip_cells() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	DodgeRulesScript.record_events(state, [
		_dodge_event(), _dodge_event("p_xue", "", "skill", Vector2i(5, 5)),
	])
	var snapshot := SnapshotScript.capture(state)
	assert_eq(int(snapshot.get("dodge_seq", -1)), 2, "dodge seq == events size")
	var events: Array = snapshot.get("dodge_events", [])
	assert_eq(events.size(), 2, "two dodge events")
	var first: Dictionary = events[0]
	assert_eq(first.size(), 5, "dodge event exactly 5 public fields")
	assert_eq(str(first.get("unit_id", "")), "p_xue", "dodge unit_id")
	assert_eq(str(first.get("source_id", "")), "e_probe", "dodge source_id")
	assert_eq(str(first.get("source_kind", "")), "attack", "dodge source_kind")
	assert_eq(first.get("cell"), {"col": 2, "row": 6}, "dodge cell public")
	assert_eq(str((events[1] as Dictionary).get("source_id", "x")), "", "empty source_id allowed")
	var with_extras := snapshot.duplicate(true)
	((with_extras["dodge_events"] as Array)[0] as Dictionary)["extra"] = 1
	assert_true(SnapshotScript.is_valid(with_extras), "extra dodge fields tolerated")

	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply dodge snapshot")
	assert_eq(XiaoxueFormatScript.dodge_seq_of(mirror), 2, "mirror dodge seq")
	var mirrored: Array = XiaoxueFormatScript.dodge_events_of(mirror)
	assert_eq(mirrored.size(), 2, "mirror dodge events")
	assert_eq((mirrored[0] as Dictionary).get("cell"), Vector2i(2, 6), "mirror dodge cell Vector2i")
	assert_eq((mirrored[1] as Dictionary).get("cell"), Vector2i(5, 5), "mirror second dodge cell")


func test_format32_limited_used_units_bench_pending_roundtrip_and_clearing() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	_add_fixture_unit(state, "p_xue", "player", Vector2i(2, 6))
	var unit = state.find_unit("p_xue")
	LimitedSkillRulesScript.mark_used(unit, "xiaoxue_xuezhongmitu")
	var player = state.get_player("player")
	player.set_bench_piece(
		0, "xiaoxue", 3, {}, [], 0, {}, "", "", 0, {}, false, ["xiaoxue_xuezhongmitu"]
	)
	state.pending_merge = {
		"side": "player", "piece_id": "xiaoxue", "star": 3, "bonuses": {},
		"limited_used": ["xiaoxue_xuezhongmitu"],
	}
	var snapshot := SnapshotScript.capture(state)
	assert_true(SnapshotScript.is_valid(snapshot), "limited_used snapshot valid")
	var units: Array = snapshot.get("units", [])
	var xue_entry: Dictionary = {}
	var hero_entry: Dictionary = {}
	for raw in units:
		var info: Dictionary = raw
		if str(info.get("id", "")) == "p_xue":
			xue_entry = info
		elif str(info.get("id", "")) == "player_hero":
			hero_entry = info
	assert_eq(xue_entry.get("limited_used", []), ["xiaoxue_xuezhongmitu"],
		"unit limited_used captured")
	assert_false(hero_entry.has("limited_used"), "empty limited_used not captured on normal unit")
	var bench: Array = (snapshot["players"]["player"] as Dictionary).get("bench", [])
	assert_eq((bench[0] as Dictionary).get("limited_used", []), ["xiaoxue_xuezhongmitu"],
		"bench limited_used captured")
	assert_eq((snapshot["pending_merge"] as Dictionary).get("limited_used", []),
		["xiaoxue_xuezhongmitu"], "pending_merge limited_used captured")

	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply limited_used snapshot")
	assert_true(LimitedSkillRulesScript.is_used(mirror.find_unit("p_xue"), "xiaoxue_xuezhongmitu"),
		"mirror unit limited_used restored")
	assert_eq(mirror.get_player("player").bench_limited_used(0), ["xiaoxue_xuezhongmitu"],
		"mirror bench limited_used restored")
	assert_eq((mirror.pending_merge.get("limited_used", []) as Array),
		["xiaoxue_xuezhongmitu"], "mirror pending_merge limited_used restored")

	# 空形态（新快照不带 limited_used）→ 清镜像残留；旧 31 亦同。
	var stripped := snapshot.duplicate(true)
	for raw in stripped.get("units", []):
		if typeof(raw) == TYPE_DICTIONARY:
			(raw as Dictionary).erase("limited_used")
	((((stripped["players"] as Dictionary)["player"] as Dictionary)["bench"] as Array)[0] as Dictionary) 		.erase("limited_used")
	(stripped["pending_merge"] as Dictionary).erase("limited_used")
	stripped["format"] = 36
	assert_true(SnapshotScript.is_valid(stripped), "stripped legacy 31 valid without limited_used")
	assert_true(SnapshotScript.apply(stripped, mirror), "apply stripped legacy snapshot")
	assert_false(LimitedSkillRulesScript.is_used(mirror.find_unit("p_xue"), "xiaoxue_xuezhongmitu"),
		"stale unit limited_used cleared")
	assert_eq(mirror.get_player("player").bench_limited_used(0).size(), 0,
		"stale bench limited_used cleared")
	assert_false((mirror.pending_merge as Dictionary).has("limited_used"),
		"stale pending_merge limited_used cleared")

	# 空数组合法（可选字段允许空列表）；负例：形状非法（非数组 / 空串 / 非字符串 / 超长 /
	# 超过 16 项）在 units / bench / pending 均拒绝。
	var empty_list := snapshot.duplicate(true)
	for raw in empty_list.get("units", []):
		if typeof(raw) == TYPE_DICTIONARY:
			(raw as Dictionary)["limited_used"] = []
	((((empty_list["players"] as Dictionary)["player"] as Dictionary)["bench"] as Array)[0] as Dictionary) \
		["limited_used"] = []
	(empty_list["pending_merge"] as Dictionary)["limited_used"] = []
	assert_true(SnapshotScript.is_valid(empty_list), "empty limited_used list valid")
	var bad_values: Array = ["not_array", [""], [7], ["u".repeat(65)]]
	var many: Array = []
	for i in 17:
		many.append("skill_%d" % i)
	bad_values.append(many)
	for bad in bad_values:
		var bad_unit := snapshot.duplicate(true)
		for raw in bad_unit.get("units", []):
			if typeof(raw) == TYPE_DICTIONARY and str((raw as Dictionary).get("id", "")) == "p_xue":
				(raw as Dictionary)["limited_used"] = bad
		assert_false(SnapshotScript.is_valid(bad_unit),
			"invalid unit limited_used rejected: %s" % str(bad))
		var bad_bench := snapshot.duplicate(true)
		var bench_list: Array = (bad_bench["players"] as Dictionary)["player"]["bench"]
		(bench_list[0] as Dictionary)["limited_used"] = bad
		assert_false(SnapshotScript.is_valid(bad_bench),
			"invalid bench limited_used rejected: %s" % str(bad))
		var bad_pending := snapshot.duplicate(true)
		(bad_pending["pending_merge"] as Dictionary)["limited_used"] = bad
		assert_false(SnapshotScript.is_valid(bad_pending),
			"invalid pending_merge limited_used rejected: %s" % str(bad))


func test_format32_legacy_format31_defaults_and_clears_new_residue() -> void:
	var state = _state()
	_add_fixture_unit(state, "p_xue", "player", Vector2i(2, 6))
	LimitedSkillRulesScript.mark_used(state.find_unit("p_xue"), "xiaoxue_xuezhongmitu")
	var snapshot := _seed_xiaoxue_snapshot(state)
	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "seed mirror with format 37 fields")
	assert_eq(XiaoxueFormatScript.misdirect_seq_of(mirror), 2, "seeded misdirect seq")
	assert_eq(XiaoxueFormatScript.confusion_seq_of(mirror), 3, "seeded confusion seq")
	assert_eq(XiaoxueFormatScript.dodge_seq_of(mirror), 2, "seeded dodge seq")
	assert_eq(TargetConfusionRulesScript.confusion_turns(mirror, "enemy"), 1, "seeded confusion turns")
	assert_true(LimitedSkillRulesScript.is_used(mirror.find_unit("p_xue"), "xiaoxue_xuezhongmitu"),
		"seeded limited_used")

	# 旧 format 32（已接受旧格式）缺小雪字段 → 合法 + 清残留（0 / [] / 无效果）。
	var legacy := snapshot.duplicate(true)
	legacy["format"] = 36
	for key in ["misdirect_seq", "misdirect_events", "confusion_seq", "confusion_events",
		"dodge_seq", "dodge_events"]:
		legacy.erase(key)
	for side in ["player", "enemy"]:
		((legacy["players"] as Dictionary)[side] as Dictionary).erase("confusion_turns")
	for raw in legacy.get("units", []):
		if typeof(raw) == TYPE_DICTIONARY:
			(raw as Dictionary).erase("limited_used")
	assert_true(SnapshotScript.is_valid(legacy), "legacy format 32 (missing xiaoxue fields) valid")
	assert_true(SnapshotScript.apply(legacy, mirror), "apply legacy format 32 snapshot")
	assert_eq(XiaoxueFormatScript.misdirect_seq_of(mirror), 0, "stale misdirect seq cleared")
	assert_eq(XiaoxueFormatScript.misdirect_events_of(mirror).size(), 0, "stale misdirect cleared")
	assert_eq(XiaoxueFormatScript.confusion_seq_of(mirror), 0, "stale confusion seq cleared")
	assert_eq(XiaoxueFormatScript.confusion_events_of(mirror).size(), 0, "stale confusion cleared")
	assert_eq(XiaoxueFormatScript.dodge_seq_of(mirror), 0, "stale dodge seq cleared")
	assert_eq(XiaoxueFormatScript.dodge_events_of(mirror).size(), 0, "stale dodge cleared")
	assert_eq(TargetConfusionRulesScript.confusion_turns(mirror, "enemy"), 0,
		"stale confusion turns cleared")
	assert_false(LimitedSkillRulesScript.is_used(mirror.find_unit("p_xue"), "xiaoxue_xuezhongmitu"),
		"stale limited_used cleared")

	# 拒收格式：32（过旧）与 38（未来）都拒绝。
	var old := snapshot.duplicate(true)
	old["format"] = 32
	assert_false(SnapshotScript.is_valid(old), "format 32 rejected by ACCEPTED [36,37]")
	var future := snapshot.duplicate(true)
	future["format"] = 38
	assert_false(SnapshotScript.is_valid(future), "format 38 rejected by ACCEPTED [36,37]")
	var too_old_31 := snapshot.duplicate(true)
	too_old_31["format"] = 32
	assert_false(SnapshotScript.is_valid(too_old_31), "format 32 rejected by ACCEPTED [36,37]")


func test_format32_events_and_player_turns_negative_validation() -> void:
	var state = _state()
	var snapshot := _seed_xiaoxue_snapshot(state)
	assert_true(SnapshotScript.is_valid(snapshot), "base format 37 snapshot valid")

	# 成对 / seq == size 契约。
	for pair in [["misdirect_seq", "misdirect_events"], ["confusion_seq", "confusion_events"],
		["dodge_seq", "dodge_events"]]:
		var missing_events := snapshot.duplicate(true)
		missing_events.erase(pair[1])
		assert_false(SnapshotScript.is_valid(missing_events), "seq without events rejected: %s" % pair[0])
		var missing_seq := snapshot.duplicate(true)
		missing_seq.erase(pair[0])
		assert_false(SnapshotScript.is_valid(missing_seq), "events without seq rejected: %s" % pair[1])
		var mismatch := snapshot.duplicate(true)
		mismatch[pair[0]] = int(mismatch[pair[0]]) + 1
		assert_false(SnapshotScript.is_valid(mismatch), "seq != events size rejected: %s" % pair[0])
		var bad_seq := snapshot.duplicate(true)
		bad_seq[pair[0]] = -1
		assert_false(SnapshotScript.is_valid(bad_seq), "negative seq rejected: %s" % pair[0])
		var bad_events := snapshot.duplicate(true)
		bad_events[pair[1]] = "not_array"
		assert_false(SnapshotScript.is_valid(bad_events), "non-array events rejected: %s" % pair[1])

	# 上限 4096：4097 条拒绝。
	var too_many := snapshot.duplicate(true)
	var repeated: Array = []
	var one: Dictionary = ((too_many["dodge_events"] as Array)[0] as Dictionary).duplicate(true)
	for i in 4097:
		repeated.append(one)
	too_many["dodge_events"] = repeated
	too_many["dodge_seq"] = 4097
	assert_false(SnapshotScript.is_valid(too_many), "events above 4096 rejected")

	# misdirect 字段负例：缺字段 / 类型错 / 负数 / 非法格 / bool 错 / 非法 type / attack_fx 错。
	for field in XiaoxueFormatScript.MISDIRECT_EVENT_FIELDS:
		var missing := snapshot.duplicate(true)
		(((missing["misdirect_events"] as Array)[0]) as Dictionary).erase(field)
		assert_false(SnapshotScript.is_valid(missing), "misdirect missing %s rejected" % field)
	var misdirect_cases: Array = [
		["type", "wrong_type"], ["attacker_id", ""], ["chosen_target_id", 7],
		["actual_target_id", "u".repeat(65)], ["attack_fx", 7],
		["chosen_cell", {"col": 8, "row": 0}], ["actual_cell", {"col": -1, "row": 0}],
		["actual_cell", "x"], ["damage", -1], ["hp_lost", "2"], ["target_hp", -5],
		["huoyan_bonus", -1], ["ranged", 1], ["true_damage", "yes"], ["dodged", 0],
		["immune", null],
	]
	for item in misdirect_cases:
		var bad := snapshot.duplicate(true)
		(((bad["misdirect_events"] as Array)[0]) as Dictionary)[item[0]] = item[1]
		assert_false(SnapshotScript.is_valid(bad),
			"invalid misdirect %s rejected: %s" % [str(item[0]), str(item[1])])

	# confusion 三类事件负例。
	var confusion_cases: Array = [
		[0, "type", "confusion_unknown"],
		[0, "caster_id", ""], [0, "caster_side", "neutral"], [0, "target_side", ""],
		[0, "cell", {"col": 0, "row": 8}], [0, "remaining_turns", 0],
		[0, "remaining_turns", "1"],
		[1, "actor_id", ""], [1, "actor_side", "x"], [1, "action", "move"],
		[1, "ability_id", 7], [1, "chosen_target_id", ""], [1, "chosen_cell", {"col": 9, "row": 0}],
		[1, "actual_target_id", 5], [1, "actual_cell", {"col": 0, "row": -1}],
		[2, "target_side", "nobody"], [2, "owner_side", ""], [2, "reason", "stolen"],
	]
	for item in confusion_cases:
		var bad := snapshot.duplicate(true)
		(((bad["confusion_events"] as Array)[item[0]]) as Dictionary)[item[1]] = item[2]
		assert_false(SnapshotScript.is_valid(bad),
			"invalid confusion %s rejected: %s" % [str(item[1]), str(item[2])])
	for field in XiaoxueFormatScript.CONFUSION_CAST_FIELDS:
		var missing := snapshot.duplicate(true)
		(((missing["confusion_events"] as Array)[0]) as Dictionary).erase(field)
		assert_false(SnapshotScript.is_valid(missing), "confusion_cast missing %s rejected" % field)
	for field in XiaoxueFormatScript.CONFUSION_REDIRECT_FIELDS:
		var missing := snapshot.duplicate(true)
		(((missing["confusion_events"] as Array)[1]) as Dictionary).erase(field)
		assert_false(SnapshotScript.is_valid(missing), "confusion_redirect missing %s rejected" % field)
	for field in XiaoxueFormatScript.CONFUSION_EXPIRED_FIELDS:
		var missing := snapshot.duplicate(true)
		(((missing["confusion_events"] as Array)[2]) as Dictionary).erase(field)
		assert_false(SnapshotScript.is_valid(missing), "confusion_expired missing %s rejected" % field)
	# reason "cleared" 也是合法预留值。
	var cleared_reason := snapshot.duplicate(true)
	(((cleared_reason["confusion_events"] as Array)[2]) as Dictionary)["reason"] = "cleared"
	assert_true(SnapshotScript.is_valid(cleared_reason), "confusion_expired reason cleared valid")

	# dodge 负例。
	for field in XiaoxueFormatScript.DODGE_EVENT_FIELDS:
		var missing := snapshot.duplicate(true)
		(((missing["dodge_events"] as Array)[0]) as Dictionary).erase(field)
		assert_false(SnapshotScript.is_valid(missing), "dodge missing %s rejected" % field)
	var dodge_cases: Array = [
		["type", "evade"], ["unit_id", ""], ["unit_id", 3], ["source_id", 5],
		["source_kind", "magic"], ["cell", {"col": 0, "row": 8}], ["cell", "x"],
	]
	for item in dodge_cases:
		var bad := snapshot.duplicate(true)
		(((bad["dodge_events"] as Array)[0]) as Dictionary)[item[0]] = item[1]
		assert_false(SnapshotScript.is_valid(bad),
			"invalid dodge %s rejected: %s" % [str(item[0]), str(item[1])])
	for kind in XiaoxueFormatScript.DODGE_SOURCE_KINDS:
		var ok_kind := snapshot.duplicate(true)
		(((ok_kind["dodge_events"] as Array)[0]) as Dictionary)["source_kind"] = kind
		assert_true(SnapshotScript.is_valid(ok_kind), "dodge source_kind %s valid" % kind)

	# players[].confusion_turns 0..12；缺省 / 越界 / 非数字拒绝。
	for value in [0, 12]:
		var ok_turns := snapshot.duplicate(true)
		((ok_turns["players"] as Dictionary)["player"] as Dictionary)["confusion_turns"] = value
		assert_true(SnapshotScript.is_valid(ok_turns), "confusion_turns %d valid" % value)
	for bad_value in [-1, 13, "1", true, null]:
		var bad_turns := snapshot.duplicate(true)
		((bad_turns["players"] as Dictionary)["player"] as Dictionary)["confusion_turns"] = bad_value
		assert_false(SnapshotScript.is_valid(bad_turns),
			"invalid confusion_turns rejected: %s" % str(bad_value))
	var no_turns := snapshot.duplicate(true)
	((no_turns["players"] as Dictionary)["player"] as Dictionary).erase("confusion_turns")
	((no_turns["players"] as Dictionary)["enemy"] as Dictionary).erase("confusion_turns")
	assert_true(SnapshotScript.is_valid(no_turns), "missing confusion_turns tolerated (legacy)")


# ---------------------------------------------------------------------------
# format 33 · 肾王被动：players[].gold_cap_bonus（公开信息，0..999；无新命令 / 无隐藏信息）
# ---------------------------------------------------------------------------

func test_format33_gold_cap_bonus_roundtrip_public_field_and_clamp() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	state.get_player("player").gold_cap_bonus = 3
	state.get_player("enemy").gold_cap_bonus = 0
	var snapshot := SnapshotScript.capture(state)
	assert_eq(int(snapshot.get("format", 0)), 37, "format 37")
	assert_true(SnapshotScript.is_valid(snapshot), "format 37 snapshot valid")
	var players: Dictionary = snapshot.get("players", {})
	assert_eq(
		int((players["player"] as Dictionary).get("gold_cap_bonus", -1)), 3,
		"player gold_cap_bonus public"
	)
	assert_eq(
		int((players["enemy"] as Dictionary).get("gold_cap_bonus", -1)), 0,
		"enemy gold_cap_bonus public"
	)
	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply format 37 snapshot")
	assert_eq(mirror.get_player("player").gold_cap_bonus, 3, "mirror player bonus restored")
	assert_eq(mirror.get_player("enemy").gold_cap_bonus, 0, "mirror enemy bonus restored")
	# capture clamp：过高 / 负数被钳到 0..GOLD_CAP_BONUS_MAX。
	assert_eq(FormatScript.GOLD_CAP_BONUS_MAX, 999, "GOLD_CAP_BONUS_MAX is 999")
	var big = _state()
	MatchFlowScript.start_match(big)
	big.get_player("player").gold_cap_bonus = 5000
	big.get_player("enemy").gold_cap_bonus = -4
	var clamped := SnapshotScript.capture(big)
	assert_eq(
		int(((clamped["players"] as Dictionary)["player"] as Dictionary).get("gold_cap_bonus", -1)),
		999, "capture clamps high to 999"
	)
	assert_eq(
		int(((clamped["players"] as Dictionary)["enemy"] as Dictionary).get("gold_cap_bonus", -1)),
		0, "capture clamps negative to 0"
	)
	assert_true(SnapshotScript.is_valid(clamped), "clamped snapshot valid")


func test_format33_legacy_format32_defaults_and_clears_gold_cap_bonus_residue() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	state.get_player("player").gold_cap_bonus = 5
	var snapshot := SnapshotScript.capture(state)
	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "seed mirror with bonus 5")
	assert_eq(mirror.get_player("player").gold_cap_bonus, 5, "seeded bonus")
	# 旧 format 32 缺字段 → 合法 + 按 0 回落并清残留。
	var legacy := snapshot.duplicate(true)
	legacy["format"] = 36
	for side in ["player", "enemy"]:
		((legacy["players"] as Dictionary)[side] as Dictionary).erase("gold_cap_bonus")
	assert_true(SnapshotScript.is_valid(legacy), "legacy format 32 valid")
	assert_true(SnapshotScript.apply(legacy, mirror), "apply legacy format 32 snapshot")
	assert_eq(mirror.get_player("player").gold_cap_bonus, 0, "legacy clears stale bonus")
	# 拒收：32（过旧）与 38（未来）。
	var old := snapshot.duplicate(true)
	old["format"] = 32
	assert_false(SnapshotScript.is_valid(old), "format 32 rejected by ACCEPTED [36,37]")
	var future := snapshot.duplicate(true)
	future["format"] = 38
	assert_false(SnapshotScript.is_valid(future), "format 38 rejected by ACCEPTED [36,37]")


func test_format33_gold_cap_bonus_negative_validation() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	var snapshot := SnapshotScript.capture(state)
	for value in [0, 1, 999]:
		var ok := snapshot.duplicate(true)
		((ok["players"] as Dictionary)["player"] as Dictionary)["gold_cap_bonus"] = value
		assert_true(SnapshotScript.is_valid(ok), "gold_cap_bonus %d valid" % value)
	for bad_value in [-1, 1000, 1.5, "3", true, null]:
		var bad := snapshot.duplicate(true)
		((bad["players"] as Dictionary)["player"] as Dictionary)["gold_cap_bonus"] = bad_value
		assert_false(
			SnapshotScript.is_valid(bad),
			"invalid gold_cap_bonus rejected: %s" % str(bad_value)
		)
	var missing := snapshot.duplicate(true)
	((missing["players"] as Dictionary)["player"] as Dictionary).erase("gold_cap_bonus")
	assert_true(SnapshotScript.is_valid(missing), "missing gold_cap_bonus tolerated")


# ---------------------------------------------------------------------------
# format 34 引入（当前 format 37）· 贝宁 / 犀玉：summon_seq/summon_events（公开召唤事件 8 字段）
# 与 pending_merge_queue（三合排队，形状同 pending_merge）；公开信息、无新隐藏信息。
# ---------------------------------------------------------------------------

const SUMMON_EVENT_FIELDS_LIST := [
	"type", "caster_id", "ability_id", "unit_id", "def_id", "star", "side", "cell",
]


func _summon_event(
	caster_id := "p_bn", ability_id := "beining_huanxi", unit_id := "player_xiyu_1",
	def_id := "xiyu", star := 1, side := "player", cell = {"col": 4, "row": 6}
) -> Dictionary:
	return {
		"type": "summon",
		"caster_id": caster_id,
		"ability_id": ability_id,
		"unit_id": unit_id,
		"def_id": def_id,
		"star": star,
		"side": side,
		"cell": cell,
	}


func _seed_xiyu_snapshot(state) -> Dictionary:
	MatchFlowScript.start_match(state)
	var e1 := _summon_event()
	e1["cell"] = Vector2i(4, 6)  # 核心 / 夹具若写 Vector2i，capture 时归一成 {col,row}
	e1["secret_extra"] = "drop"  # 核心额外字段不进公开快照（白名单捕获）
	var e2 := _summon_event("e_bn", "beining_huanxi", "enemy_xiyu_1", "xiyu", 1, "enemy",
		{"col": 2, "row": 1})
	XiyuFormatScript.set_summon_events(state, 2, [e1, e2])
	# 不变量（G1）：三合队列非空时顶层 head pending_merge 必须非空。
	state.pending_merge = {
		"side": "player", "piece_id": "xiyu", "star": 2, "bonuses": {},
	}
	XiyuFormatScript.set_pending_merge_queue(state, [
		{
			"side": "player", "piece_id": "xiyu", "star": 2, "bonuses": {},
			"limited_used": ["xiaoxue_xuezhongmitu"],
		},
		{
			"side": "enemy", "piece_id": "xiyu", "star": 3, "bonuses": {"hp": 1},
			"unit_id": "enemy_xiyu_3", "keywords": {"thorns": 2},
		},
	])
	return SnapshotScript.capture(state)


func test_format34_summon_events_and_queue_roundtrip_and_public_fields() -> void:
	var state = _state()
	var snapshot := _seed_xiyu_snapshot(state)
	assert_eq(int(snapshot.get("format", 0)), 37, "format 37")
	assert_true(SnapshotScript.is_valid(snapshot), "format 37 snapshot valid")
	assert_eq(int(snapshot.get("summon_seq", -1)), 2, "summon_seq == events size")
	assert_eq(snapshot.get("summon_seq"), (snapshot.get("summon_events", []) as Array).size(),
		"seq == events.size()")
	var events: Array = snapshot.get("summon_events", [])
	assert_eq(events.size(), 2, "two summon events captured")
	var first: Dictionary = events[0]
	assert_eq(first.size(), 8, "summon event exactly 8 public fields")
	for field in SUMMON_EVENT_FIELDS_LIST:
		assert_true(first.has(field), "summon field %s present" % field)
	assert_false(first.has("secret_extra"), "extra core field not captured")
	assert_eq(str(first.get("type", "")), "summon", "event type summon")
	assert_eq(str(first.get("caster_id", "")), "p_bn", "caster_id public")
	assert_eq(str(first.get("ability_id", "")), "beining_huanxi", "ability_id public")
	assert_eq(str(first.get("unit_id", "")), "player_xiyu_1", "unit_id public")
	assert_eq(str(first.get("def_id", "")), "xiyu", "def_id public")
	assert_eq(first.get("star"), 1, "star public int")
	assert_eq(str(first.get("side", "")), "player", "side public")
	assert_eq(first.get("cell", {}), {"col": 4, "row": 6}, "Vector2i cell -> {col,row}")
	assert_eq((events[1] as Dictionary).get("cell", {}), {"col": 2, "row": 1},
		"dict cell kept as {col,row}")
	assert_eq(str((events[1] as Dictionary).get("side", "")), "enemy", "enemy side public")
	# 三合排队：元素形状与 pending_merge 相同、limited_used 规范化。
	var queue: Array = snapshot.get("pending_merge_queue", [])
	assert_eq(queue.size(), 2, "two queued pending merges captured")
	var q1: Dictionary = queue[0]
	assert_eq(str(q1.get("piece_id", "")), "xiyu", "queue entry piece_id")
	assert_eq(int(q1.get("star", 0)), 2, "queue entry star")
	assert_eq(q1.get("limited_used", []), ["xiaoxue_xuezhongmitu"], "queue limited_used kept")
	# 顶层 head pending_merge 一同公开（队列非空 ⇒ head 非空不变量）。
	assert_eq(str((snapshot["pending_merge"] as Dictionary).get("side", "")), "player",
		"head pending_merge captured")
	assert_eq(str((queue[1] as Dictionary).get("unit_id", "")), "enemy_xiyu_3",
		"queue unit_id kept")
	# 无新隐藏信息：按视角裁剪的快照仍带同一份公开事件 / 排队，池余量仍私有。
	var online := SnapshotScript.capture(state, "enemy")
	assert_true(online.has("summon_seq") and online.has("summon_events"),
		"online snapshot carries public summon events")
	assert_eq(online.get("summon_events"), events, "both sides see identical summon events")
	assert_eq(online.get("pending_merge_queue"), queue, "both sides see identical merge queue")
	assert_false(online.has("shop_pool_remaining"), "online snapshot hides pool counts")

	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply format 37 snapshot")
	assert_eq(XiyuFormatScript.summon_seq_of(mirror), 2, "summon seq accessor mirrored")
	assert_eq(XiyuFormatScript.summon_events_of(mirror).size(), 2, "summon events accessor")
	assert_eq(mirror.summon_seq, 2, "mirror state.summon_seq property")
	assert_eq((mirror.summon_events as Array).size(), 2, "mirror state.summon_events property")
	var mirrored: Dictionary = mirror.summon_events[0]
	assert_eq(mirrored.size(), 8, "mirror event exactly 8 fields")
	assert_eq(mirrored.get("cell", {}), {"col": 4, "row": 6}, "mirror cell stays {col,row}")
	assert_eq(str(mirrored.get("def_id", "")), "xiyu", "mirror def_id")
	assert_eq(int((mirror.summon_events[1] as Dictionary).get("star", 0)), 1, "mirror star")
	assert_eq(int(mirror.get_meta("summon_seq", -1)), 2, "meta seq synced")
	assert_eq((mirror.pending_merge_queue as Array).size(), 2, "mirror pending_merge_queue property")
	var mq: Dictionary = mirror.pending_merge_queue[0]
	assert_eq(str(mq.get("side", "")), "player", "mirror queue side")
	assert_eq(mq.get("limited_used", []), ["xiaoxue_xuezhongmitu"], "mirror queue limited_used")
	assert_eq(XiyuFormatScript.pending_merge_queue_of(mirror).size(), 2, "queue accessor mirrored")
	assert_eq(str((mirror.pending_merge as Dictionary).get("piece_id", "")), "xiyu",
		"mirror head pending_merge restored")
	# 未知额外字段容忍（前向兼容）。
	var with_extras := snapshot.duplicate(true)
	((with_extras["summon_events"] as Array)[0] as Dictionary)["future_field"] = 1
	((with_extras["pending_merge_queue"] as Array)[0] as Dictionary)["future_field"] = true
	assert_true(SnapshotScript.is_valid(with_extras), "unknown extra fields tolerated")


func test_format34_legacy_format33_defaults_and_clears_residue() -> void:
	var state = _state()
	var snapshot := _seed_xiyu_snapshot(state)
	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "seed mirror with format 37 fields")
	assert_eq(mirror.summon_seq, 2, "seeded summon seq")
	assert_eq((mirror.pending_merge_queue as Array).size(), 2, "seeded merge queue")
	# 旧 format 33（缺三字段）→ 合法 + 清残留（seq 0 / [] / []）。
	var legacy := snapshot.duplicate(true)
	legacy["format"] = 36
	for key in ["summon_seq", "summon_events", "pending_merge_queue"]:
		legacy.erase(key)
	assert_true(SnapshotScript.is_valid(legacy), "legacy format 33 (missing new fields) valid")
	assert_true(SnapshotScript.apply(legacy, mirror), "apply legacy format 33 snapshot")
	assert_eq(mirror.summon_seq, 0, "legacy clears stale summon seq")
	assert_eq((mirror.summon_events as Array).size(), 0, "legacy clears stale summon events")
	assert_eq((mirror.pending_merge_queue as Array).size(), 0, "legacy clears stale merge queue")
	# 旧 33 缺省清残留后 head 仍在、不出现「待三合但 side 为空」软锁。
	assert_eq(str(mirror.pending_merge.get("side", "")), "player", "legacy keeps head pending_merge")
	assert_eq(XiyuFormatScript.summon_seq_of(mirror), 0, "legacy clears meta seq")
	assert_eq(int(mirror.get_meta("summon_seq", -1)), 0, "legacy clears meta seq value")
	assert_eq(XiyuFormatScript.pending_merge_queue_of(mirror).size(), 0, "legacy clears meta queue")
	# 拒收格式：35 / 34 / 33 / 32 / 31（过旧）与 38（未来）；37 为当前、36 为兼容上一版。
	for bad_format in [35, 34, 33, 32, 31, 38]:
		var old := snapshot.duplicate(true)
		old["format"] = bad_format
		assert_false(SnapshotScript.is_valid(old),
			"format %d rejected by ACCEPTED [36,37]" % bad_format)


func test_format34_summon_events_negative_validation() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	XiyuFormatScript.set_summon_events(state, 1, [_summon_event()])
	var snapshot := SnapshotScript.capture(state)
	assert_true(SnapshotScript.is_valid(snapshot), "base format 37 summon snapshot valid")

	# 成对 / seq == size / 上限。
	var no_events := snapshot.duplicate(true)
	no_events.erase("summon_events")
	assert_false(SnapshotScript.is_valid(no_events), "seq without events rejected")
	var no_seq := snapshot.duplicate(true)
	no_seq.erase("summon_seq")
	assert_false(SnapshotScript.is_valid(no_seq), "events without seq rejected")
	var mismatch := snapshot.duplicate(true)
	mismatch["summon_seq"] = 2
	assert_false(SnapshotScript.is_valid(mismatch), "seq != events size rejected")
	for bad_seq in [-1, 1.5, "1", true, null]:
		var bad := snapshot.duplicate(true)
		bad["summon_seq"] = bad_seq
		assert_false(SnapshotScript.is_valid(bad), "invalid summon_seq rejected: %s" % str(bad_seq))
	var not_array := snapshot.duplicate(true)
	not_array["summon_events"] = {}
	assert_false(SnapshotScript.is_valid(not_array), "non-array summon events rejected")
	var not_dict := snapshot.duplicate(true)
	not_dict["summon_events"] = ["summon"]
	assert_false(SnapshotScript.is_valid(not_dict), "non-dict summon event rejected")

	# 必填 8 字段缺一拒绝。
	for field in SUMMON_EVENT_FIELDS_LIST:
		var missing := snapshot.duplicate(true)
		((missing["summon_events"] as Array)[0] as Dictionary).erase(field)
		assert_false(SnapshotScript.is_valid(missing), "missing summon field rejected: %s" % field)

	# type 非 summon 拒绝。
	for bad_type in ["summon_unit", "", 7]:
		var bad_event := snapshot.duplicate(true)
		((bad_event["summon_events"] as Array)[0] as Dictionary)["type"] = bad_type
		assert_false(SnapshotScript.is_valid(bad_event), "invalid summon type rejected: %s" % str(bad_type))

	# 字符串字段：空 / 超长 / 非字符串拒绝。
	for field in ["caster_id", "ability_id", "unit_id", "def_id"]:
		for bad_value in ["", "x".repeat(65), 7, null]:
			var bad_str := snapshot.duplicate(true)
			((bad_str["summon_events"] as Array)[0] as Dictionary)[field] = bad_value
			assert_false(SnapshotScript.is_valid(bad_str),
				"invalid %s rejected: %s" % [field, str(bad_value)])

	# star：整数 1..3；拒 0/4/float/string/bool/null。
	for bad_star in [0, 4, 1.0, "1", true, null]:
		var bad_s := snapshot.duplicate(true)
		((bad_s["summon_events"] as Array)[0] as Dictionary)["star"] = bad_star
		assert_false(SnapshotScript.is_valid(bad_s), "invalid summon star rejected: %s" % str(bad_star))
	for ok_star in [1, 2, 3]:
		var ok := snapshot.duplicate(true)
		((ok["summon_events"] as Array)[0] as Dictionary)["star"] = ok_star
		assert_true(SnapshotScript.is_valid(ok), "summon star %d valid" % ok_star)

	# side 枚举。
	for bad_side in ["draw", "", 1]:
		var bad_side_snap := snapshot.duplicate(true)
		((bad_side_snap["summon_events"] as Array)[0] as Dictionary)["side"] = bad_side
		assert_false(SnapshotScript.is_valid(bad_side_snap),
			"invalid summon side rejected: %s" % str(bad_side))
	var ok_side := snapshot.duplicate(true)
	((ok_side["summon_events"] as Array)[0] as Dictionary)["side"] = "enemy"
	assert_true(SnapshotScript.is_valid(ok_side), "enemy side valid")

	# cell：严格 {col:int,row:int} 0..7；拒越界 / 缺键 / float / 非字典。
	var bad_cells: Array = [
		{"col": 8, "row": 0}, {"col": 0, "row": 8}, {"col": -1, "row": 0}, {"col": 0, "row": -1},
		{"col": 1.0, "row": 0}, {"col": "1", "row": 0}, {"col": 1}, {"row": 1}, {}, "cell",
		Vector2i(1, 1),
	]
	for bad_cell in bad_cells:
		var bad_c := snapshot.duplicate(true)
		((bad_c["summon_events"] as Array)[0] as Dictionary)["cell"] = bad_cell
		assert_false(SnapshotScript.is_valid(bad_c),
			"invalid summon cell rejected: %s" % str(bad_cell))
	for ok_cell in [{"col": 0, "row": 0}, {"col": 7, "row": 7}]:
		var ok_c := snapshot.duplicate(true)
		((ok_c["summon_events"] as Array)[0] as Dictionary)["cell"] = ok_cell
		assert_true(SnapshotScript.is_valid(ok_c), "cell %s valid" % str(ok_cell))

	# 未知额外字段容忍。
	var extras := snapshot.duplicate(true)
	((extras["summon_events"] as Array)[0] as Dictionary)["extra"] = {"any": true}
	assert_true(SnapshotScript.is_valid(extras), "extra summon fields tolerated")

	# 条数上限 4096：4097 条拒绝。
	var many: Array = []
	for i in 4097:
		many.append(_summon_event("p_bn", "beining_huanxi", "player_xiyu_%d" % (i + 1)))
	var too_many := snapshot.duplicate(true)
	too_many["summon_events"] = many
	too_many["summon_seq"] = many.size()
	assert_false(SnapshotScript.is_valid(too_many), "4097 summon events rejected (max 4096)")


func test_format34_pending_merge_queue_validation() -> void:
	var state = _state()
	var snapshot := _seed_xiyu_snapshot(state)
	assert_true(SnapshotScript.is_valid(snapshot), "base queue snapshot valid")

	# 缺失（旧 33 兼容）/ 空数组合法。
	var missing := snapshot.duplicate(true)
	missing.erase("pending_merge_queue")
	assert_true(SnapshotScript.is_valid(missing), "missing pending_merge_queue tolerated")
	var empty := snapshot.duplicate(true)
	empty["pending_merge_queue"] = []
	assert_true(SnapshotScript.is_valid(empty), "empty pending_merge_queue valid")

	# 非数组 / 非法条目拒绝。
	for bad_queue in [{}, "q", 7]:
		var bad := snapshot.duplicate(true)
		bad["pending_merge_queue"] = bad_queue
		assert_false(SnapshotScript.is_valid(bad),
			"non-array pending_merge_queue rejected: %s" % str(bad_queue))
	for bad_item in ["x", 7, []]:
		var bad_item_snap := snapshot.duplicate(true)
		bad_item_snap["pending_merge_queue"] = [bad_item, _queue_entry()]
		assert_false(SnapshotScript.is_valid(bad_item_snap),
			"non-dict queue entry rejected: %s" % str(bad_item))
	var empty_item := snapshot.duplicate(true)
	empty_item["pending_merge_queue"] = [{}]
	assert_false(SnapshotScript.is_valid(empty_item), "empty dict queue entry rejected")

	# 逐字段非法条目拒绝（复用 pending_merge 形状校验）。
	var bad_entries: Array = [
		{"side": "draw", "piece_id": "xiyu", "star": 2, "bonuses": {}},
		{"side": "player", "piece_id": "", "star": 2, "bonuses": {}},
		{"side": "player", "piece_id": 7, "star": 2, "bonuses": {}},
		{"side": "player", "piece_id": "xiyu", "star": "2", "bonuses": {}},
		{"side": "player", "piece_id": "xiyu", "star": 2, "bonuses": []},
		{"side": "player", "piece_id": "xiyu", "star": 2, "bonuses": {"hp": "1"}},
		{"side": "player", "piece_id": "xiyu", "star": 2, "bonuses": {}, "enhancements": ["a", "a"]},
		{"side": "player", "piece_id": "xiyu", "star": 2, "bonuses": {}, "stealth": -1},
		{"side": "player", "piece_id": "xiyu", "star": 2, "bonuses": {}, "stealth": 100},
		{"side": "player", "piece_id": "xiyu", "star": 2, "bonuses": {}, "keywords": {"thorns": 0}},
		{"side": "player", "piece_id": "xiyu", "star": 2, "bonuses": {}, "treasure_id": 7},
		{"side": "player", "piece_id": "xiyu", "star": 2, "bonuses": {},
			"enhancement_origins": {"k": 7}},
		{"side": "player", "piece_id": "xiyu", "star": 2, "bonuses": {}, "haomao_spent": 1},
		{"side": "player", "piece_id": "xiyu", "star": 2, "bonuses": {}, "unit_id": ""},
		{"side": "player", "piece_id": "xiyu", "star": 2, "bonuses": {},
			"limited_used": [""]},
	]
	for bad_entry in bad_entries:
		var bad_snap := snapshot.duplicate(true)
		bad_snap["pending_merge_queue"] = [bad_entry]
		assert_false(SnapshotScript.is_valid(bad_snap),
			"invalid queue entry rejected: %s" % str(bad_entry))

	# 长度上限 32：32 项合法、33 项拒绝。
	var exactly_32: Array = []
	for i in 32:
		exactly_32.append(_queue_entry())
	var ok_32 := snapshot.duplicate(true)
	ok_32["pending_merge_queue"] = exactly_32
	assert_true(SnapshotScript.is_valid(ok_32), "32 queue entries valid")
	var too_many: Array = exactly_32.duplicate(true)
	too_many.append(_queue_entry())
	var bad_33 := snapshot.duplicate(true)
	bad_33["pending_merge_queue"] = too_many
	assert_false(SnapshotScript.is_valid(bad_33), "33 queue entries rejected (max 32)")

	# 顶层 pending_merge 仍走同一套条目校验（不回归）。
	var bad_top := snapshot.duplicate(true)
	bad_top["pending_merge"] = {"side": "player", "piece_id": "", "star": 2, "bonuses": {}}
	assert_false(SnapshotScript.is_valid(bad_top), "invalid top-level pending_merge still rejected")


func _queue_entry() -> Dictionary:
	return {"side": "player", "piece_id": "xiyu", "star": 2, "bonuses": {}}


## G1：队列非空 ⇒ 顶层 head pending_merge 非空（校验拒绝孤儿队列）；
## 客机 apply 对畸形快照直接拒绝且不改状态；防御路径把队首晋升为 head，避免软锁。
func test_format34_queue_requires_head_and_apply_never_softlocks() -> void:
	var state = _state()
	var snapshot := _seed_xiyu_snapshot(state)
	assert_true(SnapshotScript.is_valid(snapshot), "non-empty head + non-empty queue valid")
	assert_false((snapshot["pending_merge"] as Dictionary).is_empty(), "head pending_merge non-empty")

	# 负例：queue 非空 + pending_merge 缺失 / {} / 非字典 → 校验失败。
	var no_head := snapshot.duplicate(true)
	no_head.erase("pending_merge")
	assert_false(SnapshotScript.is_valid(no_head), "queue without pending_merge head rejected")
	var empty_head := snapshot.duplicate(true)
	empty_head["pending_merge"] = {}
	assert_false(SnapshotScript.is_valid(empty_head), "queue with empty pending_merge head rejected")
	var bad_head := snapshot.duplicate(true)
	bad_head["pending_merge"] = []
	assert_false(SnapshotScript.is_valid(bad_head), "queue with non-dict pending_merge rejected")
	# 空队列 + 空 head 仍合法（正常无待三合状态）。
	var both_empty := snapshot.duplicate(true)
	both_empty["pending_merge"] = {}
	both_empty["pending_merge_queue"] = []
	assert_true(SnapshotScript.is_valid(both_empty), "empty head + empty queue valid")

	# 客机 apply：畸形快照被校验拒绝且镜像状态不变（不会进入软锁态）。
	var mirror = _state()
	MatchFlowScript.start_match(mirror)
	mirror.pending_merge = {"side": "enemy", "piece_id": "xiyu", "star": 1, "bonuses": {}}
	assert_false(SnapshotScript.apply(no_head, mirror), "apply rejects queue-without-head snapshot")
	assert_false(SnapshotScript.apply(empty_head, mirror), "apply rejects queue-with-empty-head snapshot")
	assert_eq(str(mirror.pending_merge.get("side", "")), "enemy", "mirror state unchanged after rejected apply")
	assert_true((mirror.pending_merge_queue as Array).is_empty(), "mirror queue unchanged after rejected apply")

	# 防御路径：若绕过校验直接写镜像且 head 为空 + queue 非空，apply 把队首晋升为 head（移出队列），
	# 保证 is_pending_merge()==true 时 pending_merge_side() 永不为空。
	var orphan = _state()
	MatchFlowScript.start_match(orphan)
	assert_false(orphan.is_pending_merge(), "fresh state has no pending merge")
	XiyuApplyScript.apply_pending_merge_queue(orphan, {"pending_merge_queue": [
		{"side": "player", "piece_id": "xiyu", "star": 2, "bonuses": {}},
	]})
	assert_true(orphan.is_pending_merge(), "defensive promote makes state pending")
	assert_eq(orphan.pending_merge_side(), "player", "pending_merge_side never empty after promote")
	assert_eq(str((orphan.pending_merge as Dictionary).get("piece_id", "")), "xiyu",
		"orphan queue front promoted to head")
	assert_true((orphan.pending_merge_queue as Array).is_empty(),
		"promoted entry removed from queue")
	assert_eq(int(orphan.pending_merge_count()), 1, "promoted head counted once")