extends TestCase

## 哲宇三分球统一篮架表现单测：空心入网六段 / 入网帧统一出伤害数字 / 抑制普通红弹、
## 打铁同框弹飞（FNV-1a 确定性种子）、「打 铁」移位 + 纸白描边与加倍停留、
## estimate / 全锁覆盖、180° 只翻格位正立、客机确定性回放。
## 纯表现层；与客机 zheyu_presentation 共用同一套篮球 FX
## （duration 由 FX.duration_for(hit) 单一来源派生）。

const FX := preload("res://scripts/board/three_point_fx.gd")
const HoopArt := preload("res://scripts/board/three_point_hoop_art.gd")
const SealArt := preload("res://scripts/board/three_point_seal_art.gd")
const Presentation := preload("res://scripts/match/three_point_presentation.gd")


class FakeBoard extends RefCounted:
	var fx_count := 0
	var flipped := false
	var center_cells: Array = []
	var rect_cells: Array = []
	var unit_cell_ids: Array = []
	var holds: Array = []
	var dying: Array = []
	var last_fx = null

	func add_fx(node) -> void:
		fx_count += 1
		last_fx = node

	func hold_unit(unit_id: String) -> void:
		holds.append(unit_id)

	func mark_hero_dying(unit_id: String) -> bool:
		dying.append(unit_id)
		return true

	func unit_cell(unit_id: String) -> Vector2i:
		unit_cell_ids.append(unit_id)
		return Vector2i(3, 6 if not flipped else 1)

	func cell_global_center(cell: Vector2i) -> Vector2:
		center_cells.append(cell)
		return Vector2(float(cell.x) * 72.0 + 36.0, float(cell.y) * 72.0 + 36.0)

	func cell_global_rect(cell: Vector2i) -> Rect2:
		rect_cells.append(cell)
		return Rect2(float(cell.x) * 72.0, float(cell.y) * 72.0, 72.0, 72.0)

	func unit_edge_point(_unit_id: String, direction: Vector2) -> Vector2:
		return Vector2(300.0, 500.0) + direction.normalized() * 24.0

	func unit_global_center(_unit_id: String) -> Vector2:
		return Vector2(300.0, 500.0)


class FakeMain extends RefCounted:
	var _board = null


class OutlineProbe extends FX:
	var draws := 0

	func _draw() -> void:
		draws += 1
		super._draw()


## CanvasItem 绘制调用探针（鸭子类型传给 SealArt.draw，避开覆写原生方法签名限制）。
class DrawSpy extends RefCounted:
	var outline_calls: Array = []
	var fill_calls: Array = []

	func draw_string_outline(font, pos, text, alignment, width, font_size, outline_size, color, \
			rotation_mode = 0, direction = 0, orientation = 0, justify_mult = 0.0) -> void:
		outline_calls.append({
			"text": text, "pos": pos, "size": font_size,
			"outline_size": outline_size, "color": color, "font": font,
		})

	func draw_string(font, pos, text, alignment, width, font_size, color, \
			rotation_mode = 0, direction = 0, orientation = 0, justify_mult = 0.0) -> void:
		fill_calls.append({"text": text, "pos": pos, "size": font_size, "color": color, "font": font})


func _shot_event(seq_type := "three_point_shot", hit := true, cell := {"col": 5, "row": 2}) -> Dictionary:
	return {
		"type": seq_type, "caster_id": "p_zheyu_1", "target_id": "e_unit_1",
		"cell": cell, "target_cell": cell, "hit": hit, "chance": 40.0,
		"roll": 12.0 if hit else 88.0, "multiplier": 1.0,
		"buffed": false, "chase": false, "damage": 4 if hit else 0,
		"hp_lost": 4 if hit else 0, "target_hp": 8, "dodged": false,
		"immune": false, "frozen_turns": 0,
	}


func _cast_event() -> Dictionary:
	var event := _shot_event("three_point_cast", false)
	event["buffed"] = true
	event["damage"] = 3
	return event


func _state_with(events: Array, seq: int) -> Dictionary:
	return {"three_point_seq": seq, "three_point_events": events}


func _presentation_with(present, board, autoplay := true) -> Array:
	var fake := FakeMain.new()
	fake._board = board
	var enqueued: Array = []
	present.setup(fake, func(kind: String, play: Callable, estimate: float) -> void:
		enqueued.append([kind, play, estimate])
		if autoplay:
			play.call()
	)
	return enqueued


func test_basketball_fx_constants_and_public_cell_parsing() -> void:
	var present := Presentation.new()
	assert_eq(FX.Z_INDEX, 8, "FX sits inside TileEffects layer")
	assert_almost_eq(FX.RAISE_END, 0.18, 0.0001, "hoop rise phase")
	assert_almost_eq(FX.NET_ENTRY, 0.55, 0.0001, "shared high-arc landing frame")
	assert_almost_eq(FX.NET_EXIT, 0.72, 0.0001, "swish net exit frame")
	assert_almost_eq(FX.RIPPLE_END, 0.98, 0.0001, "net rebound and ripple end")
	assert_almost_eq(FX.BALL_OUT_END, 1.25, 0.0001, "ball exit fade end")
	assert_almost_eq(FX.DURATION, 1.50, 0.0001, "swish total 1.50s")
	assert_almost_eq(FX.HIT_ARC_LIFT, 1.25, 0.0001, "raised three-point arc lift")
	assert_almost_eq(FX.MISS_SEAL_DURATION, 0.6048, 0.0001, "2x original 0.3024s bounce segment")
	assert_almost_eq(FX.MISS_DURATION, FX.duration_for(false), 0.0001, "miss duration covers seal linger")
	assert_almost_eq(FX.DURATION, FX.duration_for(true), 0.0001, "swish duration from single source")
	assert_lt(FX.MISS_DURATION, FX.DURATION, "miss branch shorter than swish branch")
	assert_eq(present._public_cell({"col": 5, "row": 2}), Vector2i(5, 2), "dict cell")
	assert_eq(present._public_cell([3, 6]), Vector2i(3, 6), "array cell")
	assert_eq(present._public_cell(Vector2i(1, 1)), Vector2i(1, 1), "Vector2i cell")
	assert_eq(present._public_cell(null), Vector2i(-1, -1), "missing cell sentinel")


func test_unified_hoop_geometry_and_swish_six_phases() -> void:
	var to := Vector2(400.0, 300.0)
	var cell := 72.0
	var rim := HoopArt.rim_center(to, cell)
	assert_lt(rim.y, to.y - cell * 0.25, "rim stands above target cell center")
	var board := HoopArt.backboard_rect(to, cell)
	assert_lt(board.position.y + board.size.y, rim.y, "backboard above the rim")
	assert_gt(HoopArt.raise_offset(0.0, cell), 0.0, "hoop starts lower during rise")
	assert_almost_eq(HoopArt.raise_offset(1.0, cell), 0.0, 0.001, "hoop settles upright")
	assert_almost_eq(HoopArt.net_spread(0.5, -1.0), 0.12, 0.0001, "net spreads +/-0.12 cell at mid-entry")
	assert_almost_eq(HoopArt.net_spread(-1.0, 0.0), 0.0, 0.0001, "rebound starts from rest")
	assert_lt(absf(HoopArt.net_spread(-1.0, 0.8)), 0.02, "net rebound damps out")
	assert_le(maxf(0.0, HoopArt.rim_bounce(0.25, cell)), cell * 0.03, "rim bounce is 1-2px, not screen shake")
	var fx = FX.new()
	var peak := fx._arc_point(0.5, rim)
	assert_lt(peak.y, to.y - cell * FX.HIT_ARC_LIFT, "three-point arc lifts about 1.25 cell")
	fx.free()


func test_shot_events_enqueue_once_dedup_and_hit_impact() -> void:
	var present := Presentation.new()
	var board := FakeBoard.new()
	var enqueued: Array = []
	var fake := FakeMain.new()
	fake._board = board
	present.setup(fake, func(kind: String, play: Callable, estimate: float) -> void:
		enqueued.append([kind, estimate, play.call()])
	)
	var state := _state_with([_cast_event(), _shot_event()], 2)
	present.check(state)
	assert_eq(enqueued.size(), 1, "cast does not enqueue; only shot animation enqueued")
	assert_eq(str(enqueued[0][0]), "three_point", "queue kind")
	assert_almost_eq(float(enqueued[0][1]), FX.DURATION, 0.001, "estimate matches swish FX duration")
	assert_almost_eq(float(enqueued[0][2]), FX.DURATION, 0.001, "played swish FX matches estimate")
	assert_eq(board.fx_count, 1, "one unified hoop FX created on play")
	assert_eq(board.holds, ["e_unit_1"], "hit shot holds target view before impact frame")
	assert_true(board.dying.is_empty(), "non-lethal shot does not mark hero dying")
	present.check(state)
	assert_eq(enqueued.size(), 1, "full snapshot replay is deduplicated")
	# seq 回退（重赛/新局）清计数，下一局正常播放。
	present.check(_state_with([], 0))
	present.check(state)
	assert_eq(enqueued.size(), 2, "seq rollback resets presentation cursor")


func test_hit_and_miss_both_suppress_normal_attack_projectile() -> void:
	var present := Presentation.new()
	var board := FakeBoard.new()
	board.flipped = true
	var enqueued: Array = []
	_presentation_with(present, board)
	present.set_enqueue_fx(false)
	present.check(_state_with([_shot_event("three_point_shot", false)], 1))
	assert_eq(enqueued.size(), 0, "bookkeeping seam does not enqueue FX")
	assert_true(present.consume_miss("p_zheyu_1", "e_unit_1"), "miss suppresses normal attack")
	assert_false(present.consume_miss("p_zheyu_1", "e_unit_1"), "second consume finds no pending miss")
	assert_eq(board.unit_cell("p_zheyu_1"), Vector2i(3, 1), "180° flip changes only display cell")
	# 命中同样由 consume_shot 消费并抑制普通远程红弹（G7）。
	present.reset()
	present.check(_state_with([_shot_event("three_point_shot", true)], 1))
	var hit_entry := present.consume_shot("p_zheyu_1", "e_unit_1")
	assert_true(bool(hit_entry.get("hit", false)), "hit shot also suppresses normal projectile")
	assert_true(present.consume_shot("p_zheyu_1", "e_unit_1").is_empty(), "consumed once")


## 直接驱动 on_shot 并在入队回调里立即播放，返回所用 FakeBoard 供落点断言。
func _play_shot_now(event: Dictionary):
	var present := Presentation.new()
	var board := FakeBoard.new()
	var fake := FakeMain.new()
	fake._board = board
	present.setup(fake, func(_kind: String, play: Callable, _estimate: float) -> void:
		play.call()
	)
	present.on_shot(event)
	return board


func test_shot_landing_prefers_target_cell_for_hit_and_miss() -> void:
	var hit_event := _shot_event("three_point_shot", true)
	hit_event["cell"] = {"col": 1, "row": 1}
	hit_event["target_cell"] = {"col": 6, "row": 6}
	var hit_board = _play_shot_now(hit_event)
	assert_eq(hit_board.center_cells, [Vector2i(6, 6)], "hit landing uses target_cell, not caster cell")
	assert_eq(hit_board.rect_cells, [Vector2i(6, 6)], "hit impact rect uses target_cell")
	assert_true(hit_board.unit_cell_ids.is_empty(), "valid target_cell skips unit_cell fallback")
	assert_eq(hit_board.fx_count, 1, "hit creates one unified hoop FX")

	var miss_event := _shot_event("three_point_shot", false)
	miss_event["cell"] = {"col": 1, "row": 1}
	miss_event["target_cell"] = {"col": 6, "row": 6}
	var miss_board = _play_shot_now(miss_event)
	assert_eq(miss_board.center_cells, [Vector2i(6, 6)], "miss/rim-bounce landing uses target_cell")
	assert_eq(miss_board.rect_cells, [Vector2i(6, 6)], "miss impact rect uses target_cell")
	assert_true(miss_board.unit_cell_ids.is_empty(), "miss also skips unit_cell fallback")
	assert_eq(miss_board.fx_count, 1, "miss creates one unified hoop FX")


func test_shot_landing_falls_back_to_cell_then_unit_cell() -> void:
	var cell_only := _shot_event("three_point_shot", true)
	cell_only["cell"] = {"col": 1, "row": 1}
	cell_only["target_cell"] = {"col": -1, "row": -1}
	var board = _play_shot_now(cell_only)
	assert_eq(board.center_cells, [Vector2i(1, 1)], "fallback to cell when target_cell invalid")
	assert_true(board.unit_cell_ids.is_empty(), "valid cell skips unit_cell fallback")

	var no_cells := _shot_event("three_point_shot", true)
	no_cells["cell"] = {"col": -1, "row": -1}
	no_cells["target_cell"] = {"col": -1, "row": -1}
	var board2 = _play_shot_now(no_cells)
	assert_eq(board2.center_cells, [Vector2i(3, 6)], "final fallback is target unit live cell")
	assert_eq(board2.unit_cell_ids, ["e_unit_1"], "unit_cell queried with target_id")


func test_miss_bounce_follows_reflected_gravity_arc_and_fades() -> void:
	var from := Vector2(300.0, 500.0)
	var to := Vector2(500.0, 300.0)
	var cell := 72.0
	var seed := FX.bounce_seed(_shot_event("three_point_shot", false))
	var dir := FX.bounce_direction(from, to, seed)
	assert_lt(dir.y, -0.35, "rim reflection kicks ball upward")
	assert_lt(dir.x, -0.2, "horizontal component reverses incoming approach")
	assert_almost_eq(dir.length(), 1.0, 0.0001, "reflected direction is normalized")
	var base := Vector2(-(to - from).normalized().x * 0.85, -0.78).normalized()
	assert_le(absf(base.angle_to(dir)), FX.MISS_DEFLECTION + 0.0001, "deterministic deflection in range")
	var start := to + FX.bounce_offset(dir, cell, 0.0)
	assert_almost_eq(start.distance_to(to), 0.0, 0.001, "bounce starts at rim/target cell")
	var early := to + FX.bounce_offset(dir, cell, 0.15)
	var end := to + FX.bounce_offset(dir, cell, 1.0)
	assert_lt(early.y, to.y, "ball rises right after rim contact")
	assert_gt(end.y, early.y, "gravity pulls ball downward before fade-out")
	assert_gt(absf(end.x - to.x), cell * 1.0, "ball flies clear of target cell")
	assert_almost_eq(FX.bounce_alpha(0.0), 1.0, 0.0001, "bounce starts opaque")
	assert_almost_eq(FX.bounce_alpha(1.0), 0.0, 0.0001, "bounce fades out completely")
	assert_lt(FX.bounce_alpha(0.75), FX.bounce_alpha(0.25), "bounce alpha decreases monotonically")


func test_miss_bounce_seed_deterministic_from_public_event_only() -> void:
	var event := _shot_event("three_point_shot", false)
	var present := Presentation.new()
	var board := FakeBoard.new()
	_presentation_with(present, board)
	present.on_shot(event)
	var fx = board.last_fx
	assert_eq(int(fx._bounce_seed), FX.bounce_seed(event), "FX receives public-event bounce seed")
	assert_almost_eq(float(fx.duration()), FX.duration_for(false), 0.0001, "FX duration matches queue estimate")
	assert_almost_eq(fx.rotation, 0.0, 0.0001, "180° safe: FX text/seal never rotates")
	var other := Presentation.new()
	var other_board := FakeBoard.new()
	_presentation_with(other, other_board)
	other.on_shot(event.duplicate(true))
	assert_eq(int(other_board.last_fx._bounce_seed), int(fx._bounce_seed),
		"host and client derive identical seed from the same public event")
	var from := Vector2(300.0, 500.0)
	var to := Vector2(500.0, 300.0)
	assert_almost_eq(
		FX.bounce_direction(from, to, int(fx._bounce_seed)).angle(),
		FX.bounce_direction(from, to, int(other_board.last_fx._bounce_seed)).angle(),
		0.0001, "identical public event yields identical bounce direction"
	)
	var host_event := event.duplicate(true)
	host_event["cell"] = Vector2i(5, 2)
	host_event["target_cell"] = Vector2i(5, 2)
	host_event["roll"] = 88
	host_event["chance"] = 40
	assert_eq(FX.bounce_seed(host_event), FX.bounce_seed(event),
		"host local event and client snapshot event derive identical seed")
	var array_event := event.duplicate(true)
	array_event["cell"] = [5, 2]
	array_event["target_cell"] = [5, 2]
	assert_eq(FX.bounce_seed(array_event), FX.bounce_seed(event),
		"array cell shape derives identical seed")
	var changed := event.duplicate(true)
	changed["roll"] = 5.0
	assert_ne(FX.bounce_seed(changed), FX.bounce_seed(event), "different public roll varies deflection")
	assert_le(
		absf(FX.bounce_direction(from, to, FX.bounce_seed(changed)).angle()
			- FX.bounce_direction(from, to, FX.bounce_seed(event)).angle()),
		2.0 * FX.MISS_DEFLECTION + 0.0001,
		"all seeds stay within reflected deflection range"
	)
	fx.free()
	other_board.last_fx.free()


func test_swish_impact_fires_once_at_net_entry_and_does_not_fire_on_miss() -> void:
	var present := Presentation.new()
	var board := FakeBoard.new()
	var enqueued := _presentation_with(present, board)
	present.on_shot(_shot_event("three_point_shot", true))
	assert_eq(enqueued.size(), 1, "one swish FX enqueued and autoplayed")
	var hit_fx = board.last_fx
	var impacts := {"count": 0}
	hit_fx._on_impact = func() -> void: impacts["count"] = int(impacts["count"]) + 1
	for i in 10:
		hit_fx._process(0.05)
	assert_eq(int(impacts["count"]), 0, "no impact before net entry at 0.55s")
	for i in 2:
		hit_fx._process(0.05)
	assert_true(hit_fx._time >= FX.NET_ENTRY, "time has crossed net entry")
	assert_eq(int(impacts["count"]), 1, "impact fires exactly once at net entry frame")
	for i in 20:
		hit_fx._process(0.05)
	assert_eq(int(impacts["count"]), 1, "impact never repeats through swish tail")
	hit_fx.free()

	present.reset()
	present.on_shot(_shot_event("three_point_shot", false))
	var miss_fx = board.last_fx
	assert_false(miss_fx._on_impact.is_valid(), "miss carries no damage / red flash impact callback")
	for i in 20:
		miss_fx._process(0.05)
	miss_fx.free()


func test_miss_seal_text_doubled_duration_and_full_lock_coverage() -> void:
	assert_eq(FX.MISS_SEAL_TEXT, "打 铁", "miss seal uses spaced 打 铁 wording")
	assert_almost_eq(FX.MISS_SEAL_DURATION, 0.6048, 0.0001,
		"miss seal visible duration doubles from original 0.3024s bounce segment")
	assert_almost_eq(FX.MISS_DURATION, FX.NET_ENTRY + FX.miss_seal_duration(),
		0.0001, "miss FX covers rim impact plus doubled seal dwell")
	assert_almost_eq(FX.miss_seal_alpha(0.0), FX.MISS_SEAL_ALPHA, 0.0001, "seal starts at weakened alpha")
	assert_almost_eq(FX.miss_seal_alpha(1.0), 0.0, 0.0001, "seal fades out completely")
	assert_gt(FX.miss_seal_alpha(0.25), FX.miss_seal_alpha(0.75), "seal alpha decreases monotonically")

	var event := _shot_event("three_point_shot", false)
	var present := Presentation.new()
	var board := FakeBoard.new()
	var fake := FakeMain.new()
	fake._board = board
	var estimates: Array = []
	present.setup(fake, func(_kind: String, play: Callable, estimate: float) -> void:
		estimates.append(estimate)
		assert_almost_eq(float(play.call()), estimate, 0.0001, "played miss FX matches queue estimate")
	)
	present.on_shot(event)
	assert_eq(estimates.size(), 1, "one miss FX enqueued")
	assert_almost_eq(float(estimates[0]), FX.MISS_DURATION, 0.0001,
		"miss estimate matches doubled seal duration")
	var fx = board.last_fx
	assert_almost_eq(float(fx.duration()), FX.MISS_DURATION, 0.0001, "FX duration matches estimate")

	# 0.72s 原弹飞结束时「打 铁」仍可见，输入锁保持直至文字淡出。
	fx.play(null, Vector2(300.0, 500.0), Vector2(500.0, 300.0), 72.0, false, FX.bounce_seed(event))
	for i in 15:
		fx._process(0.05)
	assert_gt(fx._time, FX.NET_EXIT, "seal lingers past original 0.72s bounce end")
	assert_true(fx._active, "input lock stays active while extended seal is visible")
	for i in 10:
		fx._process(0.05)
	assert_false(fx._active, "FX releases only after doubled seal finishes")
	fx.free()


func test_miss_seal_relocated_above_cell_with_white_outline_and_clamped() -> void:
	assert_eq(FX.MISS_SEAL_OUTLINE, Color("#f7f4ea"), "paper-white outline on cinnabar seal")
	assert_gt(SealArt.OUTLINE_SCALE, 0.14, "outline slightly bolder than standard float text")
	var probe := OutlineProbe.new()
	var to := Vector2(400.0, 300.0)
	var cell := 72.0
	probe.play(null, Vector2(200.0, 500.0), to, cell, false, 0)
	probe.size = Vector2(800.0, 600.0)
	probe._time = FX.NET_ENTRY + FX.MISS_SEAL_DURATION * 0.2
	var plan := probe._miss_seal_plan(0.2)
	var spy := DrawSpy.new()
	SealArt.draw(spy, plan, probe.get_theme_default_font())
	assert_eq(spy.outline_calls.size(), 1, "seal art issues draw_string_outline once")
	assert_eq(str(spy.outline_calls[0]["text"]), "打 铁", "outline text matches seal wording")
	assert_eq(spy.fill_calls.size(), 1, "seal art issues cinnabar fill once")
	var outline_color: Color = plan["outline_color"]
	var fill_color: Color = spy.fill_calls[0]["color"]
	assert_almost_eq(fill_color.r, Color("#a64230").r, 0.01, "fill uses cinnabar")
	assert_gt(outline_color.a, float(plan["alpha"]), "white outline stays crisper than the fading fill")
	assert_ge(int(plan["outline_size"]), 2, "outline width readable without blurring glyphs")

	# 位置：目标格上方外侧留白，不压目标令牌，不压邻格 HP/ATK 数字中心。
	var rect: Rect2 = plan["rect"]
	assert_lt(rect.position.y + rect.size.y, to.y - cell * 0.46,
		"seal sits outside the top edge of the target token")
	assert_almost_eq(rect.get_center().x, to.x, 1.0, "seal horizontally centered on target cell")
	var badge_dx := cell * 0.392
	var badge_dy := -cell + cell * 0.392
	for sign in [-1.0, 1.0]:
		var badge_number := Rect2(to.x + sign * badge_dx - cell * 0.07,
			to.y + badge_dy - cell * 0.07, cell * 0.14, cell * 0.14)
		assert_false(rect.intersects(badge_number),
			"seal avoids neighbor HP/ATK badge digits")
	assert_almost_eq(probe.rotation, 0.0, 0.0001, "seal stays upright")

	# 目标格贴近棋盘上沿时夹在可视区域内。
	var top_probe := OutlineProbe.new()
	top_probe.play(null, Vector2(100.0, 120.0), Vector2(200.0, 6.0), cell, false, 0)
	top_probe.size = Vector2(400.0, 300.0)
	var top_rect: Rect2 = top_probe._miss_seal_plan(0.0)["rect"]
	assert_true(top_rect.position.x >= 0.0, "clamped inside left board edge")
	assert_true(top_rect.position.y >= 0.0, "clamped inside top board edge")
	assert_true(top_rect.position.x + top_rect.size.x <= top_probe.size.x, "clamped inside right board edge")
	probe.free()
	top_probe.free()


func test_miss_bounce_mirrors_with_display_flip_and_keeps_seal_upright() -> void:
	var from := Vector2(300.0, 500.0)
	var to := Vector2(500.0, 300.0)
	var cell := 72.0
	var seed := FX.bounce_seed(_shot_event("three_point_shot", false))
	var normal := FX.bounce_direction(from, to, seed)
	var flipped_from := Vector2(1600.0 - from.x, from.y)
	var flipped_to := Vector2(1600.0 - to.x, to.y)
	var flipped := FX.bounce_direction(flipped_from, flipped_to, seed)
	assert_almost_eq(flipped.x, -normal.x, 0.0001, "flipped display mirrors horizontal bounce")
	assert_almost_eq(flipped.y, normal.y, 0.0001, "flipped display keeps vertical bounce")
	var fx = FX.new()
	fx.play(null, from, to, cell, false, seed)
	fx._time = FX.NET_ENTRY + (FX.BASE_PHYSICS_DURATION - FX.NET_ENTRY) * 0.5
	assert_almost_eq(fx.rotation, 0.0, 0.0001, "miss '打 铁' seal and ball stay upright")
	assert_true(fx._active, "bounce segment remains active before duration")
	fx.free()


func test_client_deterministic_replay_from_public_event_only() -> void:
	var event := _shot_event("three_point_shot", true)
	event["target_hp"] = 0
	event["damage"] = 5
	var present := Presentation.new()
	var board := FakeBoard.new()
	_presentation_with(present, board)
	present.on_shot(event)
	assert_eq(board.holds, ["e_unit_1"], "lethal shot holds target view at enqueue")
	assert_eq(board.dying, ["e_unit_1"], "lethal shot marks hero dying before death check")
	var client_event := event.duplicate(true)
	client_event["cell"] = [5, 2]
	client_event["target_cell"] = [5, 2]
	assert_eq(FX.bounce_seed(client_event), FX.bounce_seed(event),
		"client snapshot event derives identical bounce seed")
	assert_almost_eq(FX.duration_for(bool(client_event["hit"])),
		FX.duration_for(true), 0.0001, "host and client share identical swish timeline")
	board.last_fx.free()
