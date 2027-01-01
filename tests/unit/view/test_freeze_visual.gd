extends TestCase

## 通用冻结（Q13 B）表现层单测：冰蓝霜框 / 小「冻」印与定身术并存、独立角标不改关键词印章、
## 公开 freeze_seq/events 驱动入队与去重、units[].frozen_turns 同步。

const FreezeRulesScript := preload("res://core/rules/freeze_rules.gd")
const FreezeArt := preload("res://scripts/art/freeze_art.gd")
const FreezeFx := preload("res://scripts/board/freeze_fx.gd")
const Presentation := preload("res://scripts/match/freeze_presentation.gd")
const PieceView := preload("res://scripts/art/piece_view.gd")
const HeroPieceView := preload("res://scripts/board/hero_piece_view.gd")
const MatchStateScript := preload("res://core/model/match_state.gd")
const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")


class FakeBoard extends RefCounted:
	var frozen_map: Dictionary = {}
	var fx_count := 0
	var clear_calls := 0

	func sync_frozen_units(units) -> void:
		frozen_map.clear()
		for unit in units:
			if unit == null:
				continue
			var turns := FreezeRulesScript.frozen_turns(unit)
			if turns > 0:
				frozen_map[str(unit.battle_unit_id)] = turns

	func clear_freeze_state() -> void:
		clear_calls += 1
		frozen_map.clear()

	func unit_cell(_unit_id: String) -> Vector2i:
		return Vector2i(3, 6)

	func cell_global_center(cell: Vector2i) -> Vector2:
		return Vector2(float(cell.x) * 72.0 + 36.0, float(cell.y) * 72.0 + 36.0)

	func cell_global_rect(cell: Vector2i) -> Rect2:
		return Rect2(float(cell.x) * 72.0, float(cell.y) * 72.0, 72.0, 72.0)

	func add_fx(_node) -> void:
		fx_count += 1


class FakeMain extends RefCounted:
	var _board = null


func _state():
	var hero_def := {
		"is_hero": true, "rarity": 0, "attack_pattern": "any", "move_pattern": "any",
		"stats": {"hp": 30, "atk": 1, "mov": 1, "rng": 1},
	}
	var state = MatchStateScript.new()
	assert_true(state.setup(
		{
			"first_side": "player", "max_rounds": 30,
			"heroes": {"player": "h_p", "enemy": "h_e"},
			"star_scaling": {"hp": [1.0, 2.0, 4.0], "atk": [1.0, 2.0, 4.0]},
		},
		{"h_p": hero_def, "h_e": hero_def},
		{
			"cols": 8, "rows": 8,
			"deployment": {"player": {"rows": [6, 7]}, "enemy": {"rows": [0, 1]}},
			"hero_start": {"player": {"col": 0, "row": 7}, "enemy": {"col": 7, "row": 0}},
		}
	), "state setup")
	MatchFlowScript.start_match(state)
	return state


func _freeze_event(kind := "freeze_applied", turns := 2) -> Dictionary:
	return {
		"type": kind, "caster_id": "p_zheyu_1", "unit_id": "p_zheyu_1",
		"side": "player", "owner_side": "player", "reason": "three_point_kill",
		"remaining_turns": turns, "cell": {"col": 3, "row": 6}, "effect_id": 1,
	}


func test_frozen_views_coexist_with_immobilize_and_keep_keyword_stamps() -> void:
	var piece = PieceView.new()
	assert_eq(piece.immobilize_draw_plan(), ["full"], "normal path unchanged")
	piece.set_immobilized(true)
	assert_eq(piece.immobilize_draw_plan(), ["base", "frame", "keywords", "foreground"], "immobilize split path")
	piece.set_frozen(true, 2)
	assert_true(piece.frozen and piece.frozen_turns == 2, "piece view tracks frozen turns")
	assert_eq(piece.immobilize_draw_plan(), ["base", "frame", "keywords", "foreground"], "frozen coexists with immobilize path")
	piece.set_frozen(false, 0)
	assert_false(piece.frozen, "piece frost clears")
	assert_eq(piece.immobilize_draw_plan(), ["base", "frame", "keywords", "foreground"], "immobilize remains")
	piece.free()
	var hero = HeroPieceView.new()
	hero.set_immobilized(true)
	hero.set_frozen(true, 1)
	assert_true(hero.frozen, "hero view tracks frozen")
	assert_eq(hero.immobilize_draw_plan(), ["base", "ring", "foreground"], "hero frost coexists with immobilize ring")
	hero.free()
	assert_eq(FreezeFx.DURATION, 0.50, "one-shot freeze duration shared with client presentation")
	assert_eq(FreezeFx.Z_INDEX, 9, "freeze FX above other TileEffects")
	assert_eq(FreezeFx.FROST, Color("#7cb9d4"), "ice-blue frost palette")


func test_freeze_events_enqueue_apply_only_and_sync_public_turns() -> void:
	var state = _state()
	var unit = BattleUnitScript.new()
	unit.setup_from_data("p_zheyu_1", "zhe_yu", {}, "player", Vector2i(3, 6), 1)
	state.get_player("player").add_unit(unit)
	FreezeRulesScript.apply(state, unit, 2, "three_point_kill", "p_zheyu_1")
	var board := FakeBoard.new()
	var fake := FakeMain.new()
	fake._board = board
	var enqueued: Array = []
	var present := Presentation.new()
	present.setup(fake, func(kind: String, play: Callable, estimate: float) -> void:
		enqueued.append([kind, estimate])
		play.call()
	)
	var events: Array = FreezeRulesScript.recorded_events(state)
	var snapshot := {
		"freeze_seq": FreezeRulesScript.recorded_seq(state),
		"freeze_events": events,
		"units": state.get_units(),
	}
	present.check(snapshot)
	assert_eq(board.frozen_map.get("p_zheyu_1", 0), 2, "public frozen_turns synced to board")
	assert_eq(enqueued.size(), 1, "freeze_applied enqueues one ice-shard FX")
	assert_eq(str(enqueued[0][0]), "freeze", "queue kind")
	assert_almost_eq(float(enqueued[0][1]), FreezeFx.DURATION, 0.001, "estimate matches FX duration")
	assert_eq(board.fx_count, 1, "one freeze FX created")
	present.check(snapshot)
	assert_eq(enqueued.size(), 1, "full snapshot replay deduplicated")
	present.check({"freeze_seq": 0, "freeze_events": [], "units": []})
	assert_eq(board.clear_calls, 1, "seq rollback clears frost state")
	assert_eq(board.frozen_map.size(), 0, "frost state cleared")
	# 客机 zheyu_presentation 负责一次性 FX：本处只同步常驻霜框，不双播。
	present.set_enqueue_fx(false)
	var fresh_events: Array = FreezeRulesScript.recorded_events(state)
	present.check({
		"freeze_seq": FreezeRulesScript.recorded_seq(state),
		"freeze_events": fresh_events,
		"units": state.get_units(),
	})
	assert_eq(board.fx_count, 1, "client bookkeeping does not double-enqueue FX")
	assert_eq(board.frozen_map.get("p_zheyu_1", 0), 2, "client still syncs persistent frost")
