extends "res://tests/test_case.gd"

const MatchStateScript = preload("res://core/model/match_state.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const SnapshotScript = preload("res://core/net/match_snapshot.gd")
const QishierRulesScript = preload("res://core/rules/qishier_rules.gd")
const ProtectionShieldRulesScript = preload("res://core/rules/protection_shield_rules.gd")
const MovementRulesScript = preload("res://core/rules/movement_rules.gd")

const HUADI_ID := "monkey_enhance_huadi"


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
	assert_eq(int(snapshot.get("format", 0)), 20, "snapshot format 20")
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
	assert_eq(int(snapshot.get("format", 0)), 20, "shield snapshot format 20")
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