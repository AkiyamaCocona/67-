extends "res://tests/test_case.gd"

## 宝器接口与「定海神针」：筋斗云返回按概率自动装备（任意星级；2026-12-27 起真实数据 chance=0.2）、
## 唯一同名宝器全场最多 1 把（没了可再产生）、三合/备战席/出售/七十二变规则。

const MatchStateScript = preload("res://core/model/match_state.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const CloudRulesScript = preload("res://core/rules/cloud_rules.gd")
const TreasureRulesScript = preload("res://core/rules/treasure_rules.gd")
const DeploymentRulesScript = preload("res://core/rules/deployment_rules.gd")
const MergeRulesScript = preload("res://core/rules/merge_rules.gd")
const SellRulesScript = preload("res://core/rules/sell_rules.gd")
const MovementRulesScript = preload("res://core/rules/movement_rules.gd")
const BattleRNGScript = preload("res://core/rng/battle_rng.gd")

const CLOUD_ID := "monkey_somersault_cloud"
const TREASURE_ID := "dinghai_shenzhen"


func _hero_def() -> Dictionary:
	return {
		"is_hero": true,
		"rarity": 0,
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
		"tags": ["monkey"],
		"abilities": ["basic_attack", CLOUD_ID],
		"stats": {"hp": 3, "atk": 3, "mov": 2, "rng": 1},
	}


func _treasures() -> Dictionary:
	return {
		TREASURE_ID: {
			"id": TREASURE_ID,
			"type": "treasure",
			"name_key": "treasure.dinghai_shenzhen.name",
			"description_key": "treasure.dinghai_shenzhen.desc",
			"unique": true,
			"effects": [{
				"type": "attack_modifier",
				"range_bonus": 1,
				"ignore_taunt": true,
				"damage_type": "true",
			}],
			"deathrattle": {
				"type": "ground_treasure",
				"max_retained_enhancements": 3,
			},
		},
	}


func _enhancement_abilities(ids: Array) -> Dictionary:
	var result: Dictionary = {}
	for value in ids:
		var enhancement_id := str(value)
		result[enhancement_id] = {"id": enhancement_id, "type": "enhancement"}
	return result


func _ability(chance := 1.0) -> Dictionary:
	return {
		"id": CLOUD_ID,
		"type": "active",
		"action_cost": "none",
		"gold_cost": 0,
		"effects": [{"type": "cloud_move", "grant_enhancement": true}],
		"enhancement_pools": {
			"1": ["e1", "e2", "e3"],
			"2": ["e4", "e5", "e6"],
			"3": ["e7", "e8", "e9"],
		},
		"treasure_grants": [{"treasure_id": TREASURE_ID, "chance": chance}],
	}


func _state() -> Variant:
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
				"player": {"col": 0, "row": 7},
				"enemy": {"col": 7, "row": 0},
			},
		}
	)
	assert_true(ok, "state setup")
	MatchFlowScript.start_match(state)
	var player = state.get_player("player")
	player.gold = 100
	player.ensure_bench()
	return state


func _add_monkey(state, pos: Vector2i, star := 1, side := "player", unit_id := ""):
	var player = state.get_player(side)
	var unit = BattleUnitScript.new()
	if unit_id == "":
		unit_id = "%s_monkey_king_%d" % [side, player.units.size() + 1]
	unit.setup_from_data(unit_id, "monkey_king", _monkey_def(), side, pos, star)
	assert_true(state.board.place(unit.battle_unit_id, pos), "place monkey")
	player.add_unit(unit)
	return unit


func test_cloud_return_equips_treasure_at_any_star_and_still_grants_enhancement() -> void:
	for star in [1, 2, 3]:
		var state = _state()
		var monkey = _add_monkey(state, Vector2i(3, 0), star)
		var result: Dictionary = CloudRulesScript.apply(
			state, monkey.battle_unit_id, Vector2i(3, 7), _ability(), BattleRNGScript.new(3),
			_treasures()
		)
		assert_true(bool(result.get("ok", false)), "apply ok at star %d" % star)
		assert_eq(monkey.treasure_id, TREASURE_ID, "treasure equipped at star %d" % star)
		assert_eq(str(result.get("treasure_id", "")), TREASURE_ID, "result treasure id")
		assert_true(bool(result.get("treasure_equipped", false)), "result treasure_equipped")
		assert_true(monkey.enhancements.size() == 1, "random enhancement still granted")
		var event: Dictionary = state.cloud_events[0]
		assert_eq(str(event.get("treasure_id", "")), TREASURE_ID, "event treasure id")
		assert_true(bool(event.get("treasure_equipped", false)), "event treasure equipped")


func test_unique_treasure_only_one_on_field_and_regenerates_after_loss() -> void:
	var state = _state()
	var first = _add_monkey(state, Vector2i(3, 0), 1, "player", "p_m1")
	var second = _add_monkey(state, Vector2i(4, 0), 2, "player", "p_m2")
	var first_result: Dictionary = CloudRulesScript.apply(
		state, first.battle_unit_id, Vector2i(3, 7), _ability(), BattleRNGScript.new(1),
		_treasures()
	)
	assert_true(bool(first_result.get("ok", false)), "first cloud ok")
	assert_eq(first.treasure_id, TREASURE_ID, "first monkey equips")

	var second_result: Dictionary = CloudRulesScript.apply(
		state, second.battle_unit_id, Vector2i(4, 7), _ability(), BattleRNGScript.new(2),
		_treasures()
	)
	assert_true(bool(second_result.get("ok", false)), "second cloud ok")
	assert_eq(second.treasure_id, "", "second monkey cannot get a duplicate")
	assert_eq(str(second_result.get("treasure_id", "")), "", "second result no treasure")
	assert_false(bool(second_result.get("treasure_equipped", false)), "second not equipped")
	assert_eq(second.enhancements.size(), 1, "second still learns an enhancement")

	# 持有者从场上消失（死亡/出售）后，本局可以再产生一把。
	assert_eq(state.board.remove_at(first.pos), first.battle_unit_id, "remove holder from board")
	state.get_player("player").remove_unit(first.battle_unit_id)
	assert_false(TreasureRulesScript.treasure_exists_on_field(state, TREASURE_ID),
		"no treasure on field after holder removed")
	# second 回到敌方区域才能再次激活筋斗云。
	assert_true(state.board.move(second.pos, Vector2i(4, 0)), "second moves back to enemy area")
	second.pos = Vector2i(4, 0)
	second.cloud_used_this_turn = false
	var again: Dictionary = CloudRulesScript.apply(
		state, second.battle_unit_id, Vector2i(5, 7), _ability(), BattleRNGScript.new(3),
		_treasures()
	)
	assert_true(bool(again.get("ok", false)), "cloud again ok")
	assert_eq(second.treasure_id, TREASURE_ID, "treasure regenerated for another monkey")


func test_bench_treasure_blocks_unique_grant() -> void:
	var state = _state()
	var player = state.get_player("player")
	player.set_bench_piece(0, "monkey_king", 1, {}, [], 0, {}, TREASURE_ID)
	assert_eq(player.bench_treasure(0), TREASURE_ID, "bench stores treasure")
	var monkey = _add_monkey(state, Vector2i(3, 0))
	var result: Dictionary = CloudRulesScript.apply(
		state, monkey.battle_unit_id, Vector2i(3, 7), _ability(), BattleRNGScript.new(1),
		_treasures()
	)
	assert_true(bool(result.get("ok", false)), "cloud ok")
	assert_eq(monkey.treasure_id, "", "treasure on bench counts as existing")


func test_chance_zero_does_not_equip() -> void:
	var state = _state()
	var monkey = _add_monkey(state, Vector2i(3, 0))
	var result: Dictionary = CloudRulesScript.apply(
		state, monkey.battle_unit_id, Vector2i(3, 7), _ability(0.0),
		BattleRNGScript.new(1), _treasures()
	)
	assert_true(bool(result.get("ok", false)), "cloud ok")
	assert_eq(monkey.treasure_id, "", "chance 0 never equips")
	assert_eq(monkey.enhancements.size(), 1, "enhancement still granted")
	assert_false(bool(result.get("treasure_equipped", false)), "not equipped")


## 真实数据 chance=0.2：固定种子下命中/未命中各一例，且同种子可复现（2026-12-27）。
func test_real_cloud_data_chance_02_hit_and_miss_are_deterministic() -> void:
	var db = load("res://autoload/config_db.gd").new()
	assert_true(db.load_all(), "ConfigDB loads")
	var cloud: Dictionary = db.get_ability(CLOUD_ID)
	var grants: Array = cloud.get("treasure_grants", [])
	assert_eq(grants.size(), 1, "real cloud has one treasure grant")
	var chance := float((grants[0] as Dictionary).get("chance", 0.0))
	assert_almost_eq(chance, 0.2, 0.0001, "real treasure chance is 20%")

	# seed 5：强化抽取 randf 后，宝器概率 roll ≈ 0.047 < 0.2 → 命中。
	var hit_state = _state()
	var hit_monkey = _add_monkey(hit_state, Vector2i(3, 0), 1, "player", "p_hit")
	var hit: Dictionary = CloudRulesScript.apply(
		hit_state, hit_monkey.battle_unit_id, Vector2i(3, 7), cloud,
		BattleRNGScript.new(5), db.treasures, db.abilities
	)
	assert_true(bool(hit.get("ok", false)), "hit cloud ok")
	assert_eq(hit_monkey.treasure_id, TREASURE_ID, "seed 5 equips treasure at 20%")
	assert_eq(str(hit.get("treasure_id", "")), TREASURE_ID, "hit result carries treasure")
	assert_true(bool(hit.get("treasure_equipped", false)), "hit result equipped flag")
	assert_eq(hit_monkey.enhancements.size(), 1, "hit still grants one enhancement")

	# seed 1：宝器概率 roll ≈ 0.243 >= 0.2 → 未命中；仍照常获得强化且不占唯一宝器名额。
	var miss_state = _state()
	var miss_monkey = _add_monkey(miss_state, Vector2i(3, 0), 1, "player", "p_miss")
	var miss: Dictionary = CloudRulesScript.apply(
		miss_state, miss_monkey.battle_unit_id, Vector2i(3, 7), cloud,
		BattleRNGScript.new(1), db.treasures, db.abilities
	)
	assert_true(bool(miss.get("ok", false)), "miss cloud ok")
	assert_eq(miss_monkey.treasure_id, "", "seed 1 does not equip treasure at 20%")
	assert_eq(str(miss.get("treasure_id", "")), "", "miss result has no treasure")
	assert_false(bool(miss.get("treasure_equipped", true)), "miss equipped flag false")
	assert_eq(miss_monkey.enhancements.size(), 1, "miss still grants one enhancement")
	assert_false(TreasureRulesScript.treasure_exists_on_field(miss_state, TREASURE_ID),
		"miss leaves unique treasure slot open")

	# 同种子可复现：重开同样局面再次命中。
	var repeat_state = _state()
	var repeat_monkey = _add_monkey(repeat_state, Vector2i(3, 0), 1, "player", "p_hit_repeat")
	var repeat: Dictionary = CloudRulesScript.apply(
		repeat_state, repeat_monkey.battle_unit_id, Vector2i(3, 7), cloud,
		BattleRNGScript.new(5), db.treasures, db.abilities
	)
	assert_true(bool(repeat.get("ok", false)), "repeat cloud ok")
	assert_eq(repeat_monkey.treasure_id, TREASURE_ID, "same seed reproduces hit")
	db.free()


func test_bench_deploy_and_merge_preserve_treasure() -> void:
	var state = _state()
	var player = state.get_player("player")
	player.set_bench_piece(0, "monkey_king", 2, {}, [], 0, {}, TREASURE_ID)
	var deployed: Dictionary = DeploymentRulesScript.deploy_from_bench(
		state, "player", 0, Vector2i(4, 6),
		{"monkey_king": _monkey_def()}, {}, {CLOUD_ID: _ability()}
	)
	assert_true(bool(deployed.get("ok", false)), "deploy ok")
	var unit = state.find_unit(str(deployed.get("unit_id", "")))
	assert_true(unit != null, "deployed unit exists")
	if unit != null:
		assert_eq(unit.treasure_id, TREASURE_ID, "deployed piece keeps treasure")
	assert_eq(player.bench_treasure(0), "", "bench slot cleared")

	var merge_state = _state()
	var a = _add_monkey(merge_state, Vector2i(3, 6), 1, "player", "p_a")
	var _b = _add_monkey(merge_state, Vector2i(4, 6), 1, "player", "p_b")
	var _c = _add_monkey(merge_state, Vector2i(5, 6), 1, "player", "p_c")
	a.equip_treasure(TREASURE_ID)
	var merged: Dictionary = MergeRulesScript.try_merge(
		merge_state, "player", "monkey_king", 1, {"monkey_king": _monkey_def()}
	)
	assert_true(bool(merged.get("ok", false)), "merge ok")
	assert_true((merged.get("merges", []) as Array).size() == 1, "one merge happened")
	var mp = merge_state.get_player("player")
	assert_eq(mp.bench_piece(4), "monkey_king", "merged monkey on bench")
	assert_eq(mp.bench_treasure(4), TREASURE_ID, "treasure preserved through merge")
	# 放回棋盘也保留。
	var placed: Dictionary = DeploymentRulesScript.deploy_from_bench(
		merge_state, "player", 4, Vector2i(3, 6),
		{"monkey_king": _monkey_def()}, {}, {}
	)
	assert_true(bool(placed.get("ok", false)), "redeploy merged monkey")
	var merged_unit = merge_state.find_unit(str(placed.get("unit_id", "")))
	if merged_unit != null:
		assert_eq(merged_unit.treasure_id, TREASURE_ID, "merged unit keeps treasure on board")


func test_sell_with_treasure_removes_treasure_and_no_extra_gold() -> void:
	var state = _state()
	var monkey = _add_monkey(state, Vector2i(3, 0))
	monkey.equip_treasure(TREASURE_ID)
	var player = state.get_player("player")
	player.gold = 5
	var result: Dictionary = SellRulesScript.sell_unit(
		state, "player", monkey.battle_unit_id, {"monkey_king": _monkey_def()}, 1
	)
	assert_true(bool(result.get("ok", false)), "sell ok")
	assert_eq(int(player.gold), 6, "fixed 1 gold, treasure gives nothing extra")
	assert_false(TreasureRulesScript.treasure_exists_on_field(state, TREASURE_ID),
		"treasure gone with sold unit")


func test_transform_suspends_treasure_and_does_not_copy_target_treasure() -> void:
	var state = _state()
	var monkey = _add_monkey(state, Vector2i(3, 6), 1, "player", "p_m")
	monkey.equip_treasure(TREASURE_ID)
	var target = _add_monkey(state, Vector2i(4, 6), 1, "player", "p_other")
	assert_true(TreasureRulesScript.treasure_exists_on_field(state, TREASURE_ID), "treasure on field")
	var profile: Dictionary = TreasureRulesScript.effective_attack(monkey, _treasures())
	assert_eq(int(profile.get("rng", 0)), 2, "equipped monkey effective rng 2")
	assert_true(bool(profile.get("ignore_taunt", false)), "attack ignores taunt")
	assert_eq(str(profile.get("damage_type", "")), "true", "true-damage visual flag")
	monkey.add_timed_effect("transform", "player", 1, {"base_snapshot": monkey.snapshot_form()})
	assert_true(monkey.is_transformed(), "transformed")
	assert_eq(monkey.treasure_id, TREASURE_ID, "treasure still recorded on original unit")
	assert_eq(monkey.active_treasure_id(), "", "treasure suspended while transformed")
	assert_eq(int(TreasureRulesScript.effective_attack(monkey, _treasures()).get("rng", 0)), 1,
		"treasure range bonus suspended while transformed")
	assert_true(TreasureRulesScript.treasure_exists_on_field(state, TREASURE_ID),
		"suspended treasure still occupies unique slot")
	assert_false(monkey.snapshot_form().has("treasure_id"), "form snapshot excludes treasure")
	monkey.apply_form_snapshot(target.snapshot_form())
	assert_eq(monkey.treasure_id, TREASURE_ID, "target treasure not copied over own treasure")
	monkey.remove_timed_effects("transform")
	assert_eq(monkey.active_treasure_id(), TREASURE_ID, "treasure active again after transform")
	assert_eq(int(TreasureRulesScript.effective_attack(monkey, _treasures()).get("rng", 0)), 2,
		"treasure range bonus restored after transform")


func test_attack_damage_type_true_and_suspended_by_transform() -> void:
	var state = _state()
	var monkey = _add_monkey(state, Vector2i(3, 6), 1, "player", "p_dmg_type")
	assert_eq(TreasureRulesScript.attack_damage_type(monkey, _treasures()), "physical",
		"no treasure defaults to physical")
	assert_false(TreasureRulesScript.attack_has_true_damage(monkey, _treasures()),
		"no treasure has no true damage")
	monkey.equip_treasure(TREASURE_ID)
	assert_eq(TreasureRulesScript.attack_damage_type(monkey, _treasures()), "true",
		"equipped dinghai deals true damage")
	assert_true(TreasureRulesScript.attack_has_true_damage(monkey, _treasures()),
		"equipped dinghai has true damage")
	monkey.add_timed_effect("transform", "player", 1, {"base_snapshot": monkey.snapshot_form()})
	assert_eq(TreasureRulesScript.attack_damage_type(monkey, _treasures()), "physical",
		"true damage suspended while transformed")
	assert_false(TreasureRulesScript.attack_has_true_damage(monkey, _treasures()),
		"transform suspends true damage")
	monkey.remove_timed_effects("transform")
	assert_eq(TreasureRulesScript.attack_damage_type(monkey, _treasures()), "true",
		"true damage restored after transform")
	# 英雄不可装备宝器，即使强制写入也不获得宝器普攻修正。
	var hero = state.get_hero("player")
	hero.equip_treasure(TREASURE_ID)
	assert_eq(TreasureRulesScript.attack_damage_type(hero, _treasures()), "physical",
		"hero attacks never gain treasure true damage")
	assert_false(TreasureRulesScript.attack_has_true_damage(hero, _treasures()),
		"hero true-damage flag stays false")


func test_hero_cannot_equip_treasure() -> void:
	var state = _state()
	var hero = state.get_hero("player")
	assert_false(TreasureRulesScript.can_equip(state, hero, TREASURE_ID, _treasures()),
		"heroes have no treasure slot")
	assert_false(TreasureRulesScript.can_equip(state, hero, TREASURE_ID, {}),
		"unknown treasure rejected")


func test_config_db_loads_treasure_and_cloud_pool_changed() -> void:
	var db = load("res://autoload/config_db.gd").new()
	var ok: bool = db.load_all()
	assert_true(ok, "ConfigDB loads with treasures dir")
	var treasure: Dictionary = db.get_treasure(TREASURE_ID)
	assert_eq(str(treasure.get("type", "")), "treasure", "treasure type")
	assert_true(bool(treasure.get("unique", false)), "treasure is unique")
	var effects: Array = treasure.get("effects", [])
	assert_eq(effects.size(), 1, "treasure has one effect")
	assert_eq(str((effects[0] as Dictionary).get("type", "")), "attack_modifier", "attack modifier")
	assert_eq(int((effects[0] as Dictionary).get("range_bonus", 0)), 1, "range bonus 1")
	assert_true(bool((effects[0] as Dictionary).get("ignore_taunt", false)), "ignore taunt")
	assert_eq(str((effects[0] as Dictionary).get("damage_type", "")), "true", "damage type true")
	var cloud: Dictionary = db.get_ability(CLOUD_ID)
	var grants: Array = cloud.get("treasure_grants", [])
	assert_eq(grants.size(), 1, "cloud has one treasure grant")
	assert_eq(str((grants[0] as Dictionary).get("treasure_id", "")), TREASURE_ID, "grant treasure id")
	assert_almost_eq(float((grants[0] as Dictionary).get("chance", 0.0)), 0.2, 0.0001,
		"treasure chance is 20% (2026-12-27 user-confirmed value)")
	var pool2: Array = cloud.get("enhancement_pools", {}).get("2", [])
	assert_eq(pool2.size(), 3, "2-star pool has three entries after huadi")
	assert_true(pool2.has("monkey_enhance_huadi"), "huadi is the third 2-star enhancement")
	assert_true(pool2.has("monkey_enhance_santou"), "santou stays in 2-star pool")
	assert_true(pool2.has("monkey_enhance_dingshen"), "dingshen stays in 2-star pool")
	assert_false(pool2.has("monkey_enhance_ruyi"), "ruyi removed from 2-star pool")
	assert_eq(str((treasure.get("visual", {}) as Dictionary).get("attack_fx", "")),
		"dinghai_strike", "treasure visual carries attack_fx")
	var deathrattle: Dictionary = treasure.get("deathrattle", {})
	assert_eq(str(deathrattle.get("type", "")), "ground_treasure", "deathrattle type")
	assert_eq(int(deathrattle.get("max_retained_enhancements", 0)), 3,
		"deathrattle retains up to 3 enhancements")
	db.free()


func test_attack_fx_id_follows_active_treasure_and_suspends_on_transform() -> void:
	var db = load("res://autoload/config_db.gd").new()
	assert_true(db.load_all(), "ConfigDB loads")
	var state = _state()
	var monkey = _add_monkey(state, Vector2i(3, 6), 1, "player", "p_fx")
	assert_eq(TreasureRulesScript.attack_fx_id(monkey, db.treasures), "",
		"no treasure -> no attack fx")
	monkey.equip_treasure(TREASURE_ID)
	assert_eq(TreasureRulesScript.attack_fx_id(monkey, db.treasures), "dinghai_strike",
		"equipped treasure resolves attack_fx")
	assert_eq(TreasureRulesScript.attack_fx_for_treasure(TREASURE_ID, {}), "",
		"unknown treasure table -> empty")
	var visual_only: Dictionary = {
		"t": {"visual": {"attack_fx": "dinghai_strike"}},
	}
	assert_eq(TreasureRulesScript.attack_fx_for_treasure("t", visual_only), "dinghai_strike",
		"fallback by treasure id works for client inference")
	monkey.add_timed_effect("transform", "player", 1, {"base_snapshot": monkey.snapshot_form()})
	assert_eq(TreasureRulesScript.attack_fx_id(monkey, db.treasures), "",
		"attack fx suspended while transformed")
	monkey.remove_timed_effects("transform")
	assert_eq(TreasureRulesScript.attack_fx_id(monkey, db.treasures), "dinghai_strike",
		"attack fx restored after transform ends")
	db.free()


func test_deathrattle_keeps_up_to_three_owned_enhancements_and_drops_on_cell() -> void:
	var state = _state()
	var monkey = _add_monkey(state, Vector2i(3, 3), 1, "player", "p_drop")
	monkey.equip_treasure(TREASURE_ID)
	monkey.set_enhancements(["e1", "e2", "e3", "e4"])
	monkey.take_damage(999)
	var abilities: Dictionary = _enhancement_abilities(["e1", "e2", "e3", "e4"])
	MatchFlowScript.resolve_deaths(state, abilities, _treasures(), BattleRNGScript.new(7))
	assert_eq(state.get_player("player").get_unit("p_drop"), null, "dead monkey removed")
	assert_true(state.board.is_occupied(Vector2i(3, 3)), "ground treasure occupies cell")
	assert_eq(state.board.unit_at(Vector2i(3, 3)), "", "ground treasure is not a unit")
	var ground: Dictionary = state.board.ground_treasure_at(Vector2i(3, 3))
	assert_eq(str(ground.get("treasure_id", "")), TREASURE_ID, "dinghai dropped on death cell")
	var kept: Array = ground.get("enhancements", [])
	assert_eq(kept.size(), 3, "at most three enhancements retained")
	for value in kept:
		assert_true(["e1", "e2", "e3", "e4"].has(str(value)), "retained from dead monkey")
		assert_true(monkey.enhancements.has(str(value)), "retained is owned")
	var unique: Array = kept.duplicate()
	assert_eq(unique.size(), 3, "no duplicate retained enhancements")
	assert_true(TreasureRulesScript.treasure_exists_on_field(state, TREASURE_ID),
		"ground treasure still occupies unique slot")
	# 其他棋子不能走到宝器格；猴哥可以走上去并拾取。
	var plain = _add_unit(state, "player_plain", Vector2i(3, 4), 2)
	assert_false(MovementRulesScript.reachable_cells(state.board, plain).has(Vector2i(3, 3)),
		"non-monkey cannot enter ground treasure cell")
	assert_false(MovementRulesScript.move_unit(state.board, plain, Vector2i(3, 3)),
		"non-monkey move rejected")
	var picker = _add_unit(state, "player_picker", Vector2i(4, 3), 2, "monkey", "orthogonal")
	picker.add_enhancement(str(kept[0]))
	var before_count: int = picker.enhancements.size()
	assert_true(MovementRulesScript.reachable_cells(state.board, picker).has(Vector2i(3, 3)),
		"monkey can enter ground treasure cell")
	assert_true(MovementRulesScript.move_unit(
		state.board, picker, Vector2i(3, 3), abilities
	), "monkey picks up by moving onto cell")
	assert_eq(picker.pos, Vector2i(3, 3), "picker moved onto cell")
	assert_eq(picker.treasure_id, TREASURE_ID, "picker equips treasure")
	assert_true(state.board.ground_treasure_at(Vector2i(3, 3)).is_empty(),
		"ground treasure removed after pickup")
	assert_eq(picker.enhancements.size(), before_count + 2, "duplicate retained skill skipped")
	for value in kept:
		assert_true(picker.has_enhancement(str(value)), "picker owns retained enhancement")
	assert_eq(state.board.unit_at(Vector2i(3, 3)), "player_picker", "picker now occupies cell")


func test_deathrattle_with_three_or_fewer_keeps_all() -> void:
	var state = _state()
	var monkey = _add_monkey(state, Vector2i(3, 3), 1, "player", "p_drop2")
	monkey.equip_treasure(TREASURE_ID)
	monkey.set_enhancements(["e1", "e2"])
	monkey.take_damage(999)
	MatchFlowScript.resolve_deaths(
		state, _enhancement_abilities(["e1", "e2"]), _treasures(), BattleRNGScript.new(1)
	)
	var ground: Dictionary = state.board.ground_treasure_at(Vector2i(3, 3))
	assert_eq((ground.get("enhancements", []) as Array).size(), 2, "all two kept")
	assert_true((ground.get("enhancements", []) as Array).has("e1"), "e1 kept")
	assert_true((ground.get("enhancements", []) as Array).has("e2"), "e2 kept")


func test_deathrattle_excludes_cloud_even_if_listed() -> void:
	var state = _state()
	var monkey = _add_monkey(state, Vector2i(3, 3), 1, "player", "p_drop3")
	monkey.equip_treasure(TREASURE_ID)
	monkey.set_enhancements([CLOUD_ID, "e1"])
	monkey.take_damage(999)
	var abilities: Dictionary = _enhancement_abilities(["e1"])
	abilities[CLOUD_ID] = _ability()
	MatchFlowScript.resolve_deaths(state, abilities, _treasures(), BattleRNGScript.new(1))
	var ground: Dictionary = state.board.ground_treasure_at(Vector2i(3, 3))
	var kept: Array = ground.get("enhancements", [])
	assert_eq(kept.size(), 1, "cloud not retained")
	assert_eq(str(kept[0]), "e1", "real enhancement retained")


func test_deathrattle_during_transform_uses_original_monkey_enhancements() -> void:
	var state = _state()
	var monkey = _add_monkey(state, Vector2i(3, 3), 1, "player", "p_tdrop")
	monkey.equip_treasure(TREASURE_ID)
	monkey.set_enhancements(["e1", "e2"])
	var target_unit = _add_unit(state, "p_target", Vector2i(4, 3), 1, "blade", "orthogonal")
	target_unit.set_enhancements(["e9"])
	monkey.add_timed_effect("transform", "player", 2, {"base_snapshot": monkey.snapshot_form()})
	monkey.apply_form_snapshot(target_unit.snapshot_form())
	monkey.hp = 0
	var abilities: Dictionary = _enhancement_abilities(["e1", "e2", "e9"])
	abilities[CLOUD_ID] = _ability()
	MatchFlowScript.resolve_deaths(state, abilities, _treasures(), BattleRNGScript.new(3))
	var ground: Dictionary = state.board.ground_treasure_at(Vector2i(3, 3))
	assert_eq(str(ground.get("treasure_id", "")), TREASURE_ID,
		"transformed monkey still drops treasure")
	var kept: Array = ground.get("enhancements", [])
	assert_eq(kept.size(), 2, "retains original monkey enhancements")
	assert_true(kept.has("e1") and kept.has("e2"), "original skills kept")
	assert_false(kept.has("e9"), "copied target enhancement not retained")


func test_cloud_can_land_on_ground_treasure_and_pick_it_up() -> void:
	var state = _state()
	var ground_cell := Vector2i(3, 6)
	assert_true(state.board.place_ground_treasure(TREASURE_ID, ground_cell, ["e1", "e2"]),
		"place ground treasure")
	var monkey = _add_monkey(state, Vector2i(3, 0), 1, "player", "p_cloud_pick")
	var abilities: Dictionary = _enhancement_abilities(["e1", "e2", "e3"])
	abilities[CLOUD_ID] = _ability()
	assert_true(CloudRulesScript.target_cells(state, monkey, _ability()).has(ground_cell),
		"cloud target list includes ground treasure cell for monkey")
	var result: Dictionary = CloudRulesScript.apply(
		state, monkey.battle_unit_id, ground_cell, _ability(), BattleRNGScript.new(5),
		_treasures(), abilities
	)
	assert_true(bool(result.get("ok", false)), "cloud pickup ok")
	assert_eq(monkey.pos, ground_cell, "landed on ground treasure cell")
	assert_eq(monkey.treasure_id, TREASURE_ID, "picked up and equipped treasure")
	assert_true(monkey.has_enhancement("e1") and monkey.has_enhancement("e2"),
		"inherited stored enhancements")
	assert_eq(monkey.enhancements.size(), 3, "still draws one cloud enhancement (plus 2 inherited)")
	assert_true(bool(result.get("treasure_equipped", false)), "result reports equipped")
	assert_true(bool(result.get("treasure_picked_up", false)), "result reports picked up")
	assert_eq(str(result.get("treasure_id", "")), TREASURE_ID, "result treasure id")
	assert_true(state.board.ground_treasure_at(ground_cell).is_empty(),
		"ground treasure cleared after cloud pickup")


func _add_unit(state, unit_id: String, pos: Vector2i, mov: int, tag := "", pattern := "orthogonal"):
	var player = state.get_player("player")
	var unit = BattleUnitScript.new()
	var tags: Array = [tag] if tag != "" else []
	unit.setup_from_data(unit_id, "ink_blade", {
		"id": "ink_blade",
		"rarity": 1,
		"tags": tags,
		"move_pattern": pattern,
		"stats": {"hp": 10, "atk": 3, "mov": mov, "rng": 1},
	}, "player", pos, 1)
	assert_true(state.board.place(unit.battle_unit_id, pos), "place unit")
	player.add_unit(unit)
	return unit
