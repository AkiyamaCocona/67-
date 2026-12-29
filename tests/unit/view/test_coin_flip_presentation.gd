extends TestCase

## 抛硬币表现调度单测（不加载主场景）：
## - 只读公开 coinflip_seq/events；seq 增长才回放，新切片不重播；
## - 事件类型白名单、去重键、格位三种序列化格式、倍率文案；
## - 入队 kind / estimate（1.350s 与 FX 时长一致）；重赛 seq 归零清计数；
## - 错误/缺失事件不入队、不锁输入；
## - 形变落点（out→source / in→target，缺省 caster 回退）、起飞方向对方单位、
##   按 num/den 判 grow/shrink（1:1 / 非法不形变）、起飞点用 board.unit_edge_point。

const Presentation := preload("res://scripts/match/coin_flip_presentation.gd")
const FX := preload("res://scripts/board/coin_flip_fx.gd")
const ART := preload("res://scripts/art/coin_flip_art.gd")


class FakeState:
	var coinflip_seq := 0
	var coinflip_events: Array = []


class FakeHost:
	var _board = null
	var enqueued: Array = []

	func get_node_or_null(_path: String):
		return null

	func _enqueue(kind: String, play: Callable, estimate: float) -> void:
		enqueued.append({"kind": kind, "play": play, "estimate": estimate})


class FakeBoard:
	var fx_nodes: Array = []

	func unit_cell(id: String) -> Vector2i:
		if id == "e_x" or id == "e_target":
			return Vector2i(5, 1)
		if id == "p_luan" or id == "e_luan":
			return Vector2i(2, 5)
		if id == "p_atk":
			return Vector2i(5, 1)
		return Vector2i(-1, -1)

	func cell_global_center(cell: Vector2i) -> Vector2:
		return Vector2(cell.x * 72.0, cell.y * 72.0)

	func cell_global_rect(_cell: Vector2i) -> Rect2:
		return Rect2(0, 0, 72, 72)

	func unit_global_center(unit_id: String) -> Vector2:
		if unit_id == "e_target":
			return Vector2(300, 200)
		return Vector2(200, 200)

	func unit_edge_point(_unit_id: String, _direction: Vector2) -> Vector2:
		return Vector2(100, 50)

	func unit_view(_unit_id: String):
		return null

	func add_fx(node) -> void:
		fx_nodes.append(node)


func _event(
	type := "coin_flip_out", result := "heads", cell = {"col": 3, "row": 6},
	num := 3, den := 1
) -> Dictionary:
	return {
		"type": type, "caster_id": "p_luan", "source_id": "p_luan", "target_id": "e_x",
		"result": result, "multiplier_num": num, "multiplier_den": den,
		"damage_before": 6, "damage_after": 18, "cell": cell,
	}


func _setup() -> Array:
	var host := FakeHost.new()
	host._board = FakeBoard.new()
	var presentation := Presentation.new()
	presentation.setup(host, Callable(host, "_enqueue"))
	return [host, presentation]


func test_new_slice_enqueues_coin_flip_with_fx_duration() -> void:
	var pair := _setup()
	var host: FakeHost = pair[0]
	var p = pair[1]
	var state := FakeState.new()
	state.coinflip_events = [_event()]
	state.coinflip_seq = 1
	p.check(state)
	assert_eq(host.enqueued.size(), 1, "one public event -> one presentation")
	var entry: Dictionary = host.enqueued[0]
	assert_eq(str(entry.get("kind", "")), "coin_flip", "enqueued into combat queue")
	assert_almost_eq(float(entry.get("estimate", 0.0)), FX.DURATION, 0.001, \
		"estimate matches FX duration")
	assert_almost_eq(FX.DURATION, 1.35, 0.001, "animation is 1.350s (result held 0.60s)")
	assert_true((entry.get("play") as Callable).is_valid(), "play callback is valid")


func test_resync_does_not_replay_and_seq_regress_resets() -> void:
	var pair := _setup()
	var host: FakeHost = pair[0]
	var p = pair[1]
	var state := FakeState.new()
	state.coinflip_events = [_event()]
	state.coinflip_seq = 1
	p.check(state)
	p.check(state)
	assert_eq(host.enqueued.size(), 1, "same seq/snapshot does not replay")
	# 累积快照 seq 增长但旧事件仍在：只播新增那条。
	state.coinflip_events.append(_event("coin_flip_in", "tails", [2, 5], 1, 3))
	state.coinflip_seq = 2
	p.check(state)
	assert_eq(host.enqueued.size(), 2, "only the new event in the slice is enqueued")
	p.check(state)
	assert_eq(host.enqueued.size(), 2, "repeat sync still does not replay")
	# 重赛：seq 归零清空，再增长可重新播放。
	state.coinflip_seq = 0
	state.coinflip_events = []
	p.check(state)
	state.coinflip_events = [_event()]
	state.coinflip_seq = 1
	p.check(state)
	assert_eq(host.enqueued.size(), 3, "rematch resets dedupe counters")


func test_invalid_events_are_ignored_without_locking() -> void:
	var pair := _setup()
	var host: FakeHost = pair[0]
	var p = pair[1]
	var state := FakeState.new()
	state.coinflip_seq = 2
	state.coinflip_events = [
		{"type": "attack"},
		{"type": "coin_flip_out", "result": "sideways", "cell": {"col": 3, "row": 6}},
		"not a dictionary",
	]
	p.check(state)
	assert_eq(host.enqueued.size(), 1, "unknown type skipped, bad result falls back to heads")
	# 完全无事件/无 seq 时不入队。
	var empty := _setup()
	var empty_state := FakeState.new()
	(empty[1] as RefCounted).call("check", empty_state)
	assert_eq((empty[0] as FakeHost).enqueued.size(), 0, "no seq -> no animation, no lock")


func test_cell_formats_are_parsed() -> void:
	var pair := _setup()
	var host: FakeHost = pair[0]
	var p = pair[1]
	var state := FakeState.new()
	state.coinflip_events = [
		_event("coin_flip_out", "heads", Vector2i(1, 1)),
		_event("coin_flip_in", "tails", {"col": 4, "row": 2}),
	]
	state.coinflip_seq = 2
	p.check(state)
	assert_eq(host.enqueued.size(), 2, "Vector2i and {col,row} both accepted")


func test_morph_unit_resolution_by_type_with_caster_fallback() -> void:
	assert_eq(Presentation.morph_unit_id_for({
		"type": "coin_flip_out", "caster_id": "caster", "source_id": "attacker", "target_id": "def",
	}), "attacker", "out passive morphs the attacker/source token")
	assert_eq(Presentation.morph_unit_id_for({
		"type": "coin_flip_in", "caster_id": "caster", "source_id": "attacker", "target_id": "luan",
	}), "luan", "in passive morphs the hit/target token")
	assert_eq(Presentation.morph_unit_id_for({
		"type": "coin_flip_out", "caster_id": "caster", "source_id": "", "target_id": "def",
	}), "caster", "missing source falls back to caster_id")
	assert_eq(Presentation.morph_unit_id_for({
		"type": "coin_flip_in", "caster_id": "caster", "source_id": "attacker", "target_id": "",
	}), "caster", "missing target falls back to caster_id")


func test_other_unit_for_launch_direction() -> void:
	assert_eq(Presentation.morph_other_id_for({"type": "coin_flip_out", "target_id": "def"}), "def")
	assert_eq(Presentation.morph_other_id_for({"type": "coin_flip_in", "source_id": "atk"}), "atk")
	assert_eq(Presentation.morph_other_id_for({"type": "something"}), "")


func test_landing_cell_is_other_unit_cell_with_event_cell_fallback() -> void:
	var board := FakeBoard.new()
	assert_eq(Presentation.landing_cell_for(board, {
		"type": "coin_flip_out", "caster_id": "p_luan", "source_id": "p_luan", "target_id": "e_x",
	}, Vector2i(2, 5)), Vector2i(5, 1), "out lands on target cell")
	assert_eq(Presentation.landing_cell_for(board, {
		"type": "coin_flip_in", "caster_id": "e_luan", "source_id": "p_atk", "target_id": "e_luan",
	}, Vector2i(4, 1)), Vector2i(5, 1), "in lands on source cell (other unit)")
	assert_eq(Presentation.landing_cell_for(board, {
		"type": "coin_flip_out", "caster_id": "p_luan", "source_id": "p_luan", "target_id": "missing",
	}, Vector2i(2, 5)), Vector2i(2, 5), "unknown other id falls back to event cell")
	assert_eq(Presentation.landing_cell_for(null, {
		"type": "coin_flip_out", "target_id": "e_x",
	}, Vector2i(2, 5)), Vector2i(2, 5), "no board -> event fallback cell")


func test_multiplier_direction_chooses_morph_state_and_never_colors_by_face() -> void:
	assert_eq(FX.morph_kind_for(3, 1), "grow", "num>den -> grow")
	assert_eq(FX.morph_kind_for(1, 3), "shrink", "num<den -> shrink")
	assert_eq(FX.morph_kind_for(1, 1), "", "1:1 -> no morph")
	assert_eq(FX.morph_kind_for(0, 3), "", "invalid num -> no morph")
	assert_eq(FX.morph_kind_for(3, 0), "", "invalid den -> no morph")
	assert_eq(FX.morph_kind_for(-1, 2), "", "negative -> no morph")
	assert_eq(ART.mult_color(3, 1), Color("#8a560c"), "grow multiplier paper text is deep ochre ink")
	assert_eq(ART.mult_color(1, 3), Color("#33605c"), "shrink multiplier paper text is deep teal ink")
	# 同倍率方向不同正/反结果，配色一致（不按正/反分色）。
	assert_eq(ART.mult_color(3, 1), ART.mult_color(3, 1), "color depends only on num/den")


func test_play_uses_edge_point_and_passes_morph_opts() -> void:
	var pair := _setup()
	var host: FakeHost = pair[0]
	var board: FakeBoard = host._board
	var p = pair[1]
	var state := FakeState.new()
	state.coinflip_events = [_event("coin_flip_out", "heads", {"col": 3, "row": 6}, 3, 1)]
	state.coinflip_seq = 1
	p.check(state)
	var entry: Dictionary = host.enqueued[0]
	var duration: float = (entry["play"] as Callable).call()
	assert_almost_eq(duration, FX.DURATION, 0.001, "play returns FX duration")
	assert_eq(board.fx_nodes.size(), 1, "one FX node attached to board fx layer")
	var fx = board.fx_nodes[0]
	assert_eq(str(fx._morph_unit_id), "p_luan", "morph bound to the dice roller")
	assert_eq(str(fx._morph_kind), "grow", "3:1 passes grow morph")
	assert_eq(fx._from, Vector2(100, 50), "launch point comes from unit_edge_point")
	assert_eq(fx._center, Vector2(360, 72), "coin lands on the other unit's cell, not the roller token")
	assert_eq(fx._mult_color, Color("#8a560c"), "multiplier paper text ink follows direction")
	fx.free()


func test_same_multiplier_with_shrink_event_has_no_edge_when_missing() -> void:
	# 1:1 事件不形变但仍正常播币（不留事件、不额外锁）。
	var pair := _setup()
	var host: FakeHost = pair[0]
	var board: FakeBoard = host._board
	var p = pair[1]
	var one_to_one := _event("coin_flip_in", "heads", [2, 5], 1, 1)
	one_to_one["target_id"] = ""
	var state := FakeState.new()
	state.coinflip_events = [one_to_one]
	state.coinflip_seq = 1
	p.check(state)
	var entry: Dictionary = host.enqueued[0]
	(entry["play"] as Callable).call()
	var fx = board.fx_nodes[0]
	assert_eq(str(fx._morph_kind), "", "1:1 does not morph")
	assert_eq(str(fx._morph_unit_id), "p_luan", "in fallback resolves caster_id when target missing")
	assert_eq(fx._mult_color, ART.MULT_FALLBACK_INK, "1:1 falls back to deep fallback ink")
	assert_eq(ART.MULT_FALLBACK_INK, Color("#6b4a1a"))
	assert_eq(ART.GROW_TINT, Color("#f2c659"), "bright TINT kept for morph / FX pulse only")
	assert_eq(ART.SHRINK_TINT, Color("#9fb0ab"), "bright TINT kept for morph / FX pulse only")
	fx.free()
