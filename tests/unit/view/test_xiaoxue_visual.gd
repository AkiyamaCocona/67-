extends TestCase

## 小雪（xiaoxue）表现层单测（不加载主场景）：
## - penguin 徽记：数据 motif / 模块加载 / 纯几何辅助（外部 4 图已入库、矢量 penguin 保留作缺图回退；
##   真实画布绘制在 main_xiaoxue_check 探针验证）；
## - 误打准星 / 闪避 / 雪中迷途 三个表现控制器：公开事件按数组长度切片、幂等、reset、
##   kind / estimate、事件字段/格子格式解析、缺视图跳过、持续「迷」印状态对账；
## - 180°：只用 board 提供的屏幕坐标（测试断言控制器不自行翻转坐标）。

const Emblems := preload("res://scripts/art/piece_emblems.gd")
const Penguin := preload("res://scripts/art/piece_emblem_penguin.gd")
const PieceArtAssets := preload("res://scripts/art/piece_art_assets.gd")
const Misdirect := preload("res://scripts/match/misdirect_presentation.gd")
const Dodge := preload("res://scripts/match/dodge_presentation.gd")
const Confusion := preload("res://scripts/match/confusion_presentation.gd")
const CrosshairFx := preload("res://scripts/board/misdirect_crosshair_fx.gd")
const DodgeFx := preload("res://scripts/board/dodge_fx.gd")
const ConfusionFx := preload("res://scripts/board/confusion_fx.gd")


func _json(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}


class FakeUnit extends RefCounted:
	var battle_unit_id := ""
	var side := ""
	var pos := Vector2i.ZERO
	var alive := true

	func is_alive() -> bool:
		return alive


class FakeState extends RefCounted:
	var misdirect_events: Array = []
	var dodge_events: Array = []
	var confusion_events: Array = []
	var units: Array = []
	var heroes: Dictionary = {}

	func units_by_entry() -> Array:
		return units

	func find_unit(unit_id: String):
		for unit in units:
			if unit != null and str(unit.battle_unit_id) == unit_id:
				return unit
		return null

	func get_hero(side: String):
		return heroes.get(side, null)


class FakeHero extends RefCounted:
	var effect: Dictionary = {}

	func get_timed_effect(_kind: String) -> Dictionary:
		return effect


class FakeBoard extends RefCounted:
	var centers := {}
	var cells := {}
	var hero_cells := {"player": Vector2i(0, 7), "enemy": Vector2i(7, 0)}
	var fx_nodes: Array = []

	func unit_global_center(unit_id: String) -> Vector2:
		return centers.get(unit_id, Vector2.ZERO)

	func unit_cell(unit_id: String) -> Vector2i:
		return cells.get(unit_id, Vector2i(-1, -1))

	func cell_global_center(cell: Vector2i) -> Vector2:
		return Vector2(cell.x * 72.0 + 36.0, cell.y * 72.0 + 36.0)

	func cell_global_rect(cell: Vector2i) -> Rect2:
		return Rect2(Vector2(cell.x * 72.0, cell.y * 72.0), Vector2(72, 72))

	func hero_cell(side: String) -> Vector2i:
		return hero_cells.get(side, Vector2i(-1, -1))

	func add_fx(node) -> void:
		fx_nodes.append(node)


class FakeHost extends RefCounted:
	var _board = null
	var state = null
	var enqueued: Array = []

	func _current_match_state():
		return state

	func _enqueue(kind: String, play: Callable, estimate: float) -> void:
		enqueued.append({"kind": kind, "play": play, "estimate": estimate})


# --- penguin emblem ---------------------------------------------------------

func test_xiaoxue_data_uses_penguin_motif_with_external_art() -> void:
	var piece := _json("res://data/pieces/zoo/xiaoxue.json")
	assert_false(piece.is_empty(), "xiaoxue data readable")
	assert_eq(str(piece.get("visual", {}).get("motif", "")), "penguin", "motif is penguin")
	assert_eq(str(piece.get("visual", {}).get("theme", "")), "snow", "theme is snow")
	assert_eq(Emblems.motif_for(piece), "penguin", "dispatcher resolves penguin")
	var script = load("res://scripts/art/piece_emblem_penguin.gd")
	assert_true(script != null, "penguin emblem module loads")
	assert_true((script as Script).can_instantiate(), "penguin emblem instantiates")
	var has_draw := false
	for method in (script as Script).get_script_method_list():
		if str(method.get("name", "")) == "draw":
			has_draw = true
	assert_true(has_draw, "penguin emblem exposes draw(canvas, center, r, pal)")
	# 2026-12-29：外部 4 图（head/token/full/shop_bg）已入库；motif/theme 保留，矢量 penguin 仍作缺图回退。
	PieceArtAssets.clear_cache()
	assert_eq(PieceArtAssets.missing_slots(piece), [], "four external art slots installed")
	assert_eq(
		PieceArtAssets.missing_report({"xiaoxue": piece}), [],
		"xiaoxue omitted from missing-art report"
	)
	assert_true(PieceArtAssets.token_texture(piece) != null, "token.png loads")
	assert_true(PieceArtAssets.full_texture(piece) != null, "full.png loads")
	assert_true(PieceArtAssets.shop_head_texture(piece) != null, "head.png loads")
	assert_true(PieceArtAssets.shop_bg_texture(piece) != null, "shop_bg.png loads")
	assert_eq(
		PieceArtAssets.token_bg_color(piece, Color("#3f493f")),
		Color("#f5f1e6"),
		"xiaoxue keeps the warm paper token background"
	)


func test_penguin_emblem_geometry_stays_within_the_token() -> void:
	var body: PackedVector2Array = Penguin._ellipse_points(Vector2.ZERO, 0.60 * 48.0, 0.72 * 48.0, 0.0, 30)
	assert_eq(body.size(), 30, "ellipse sampler returns the requested point count")
	var max_radius := 0.0
	for point in body:
		max_radius = maxf(max_radius, point.length())
	assert_gt(max_radius, 48.0 * 0.70, "body silhouette is large enough to read")
	assert_le(max_radius, 48.0 * 0.76, "body silhouette stays near the 1.0r token radius")
	var closed := Penguin._closed(body)
	assert_eq(closed.size(), body.size() + 1, "closed polyline repeats its first point")
	assert_eq(closed[0], closed[closed.size() - 1], "polyline closes back to the start")
	for dot in Penguin.SNOW_DOTS:
		var v: Vector2 = dot
		assert_le(v.length(), 1.06, "snow dots stay inside the emblem footprint")
	assert_eq(Penguin.SNOW_DOTS.size(), Penguin.SNOW_RADII.size(), "snow dots carry radii")


# --- misdirect presentation -------------------------------------------------

func _misdirect_event(overrides := {}) -> Dictionary:
	var event := {
		"type": "misdirect_attack",
		"attacker_id": "xue1",
		"chosen_target_id": "enemy_a",
		"chosen_cell": Vector2i(2, 2),
		"actual_target_id": "enemy_b",
		"actual_cell": Vector2i(5, 2),
		"damage": 4, "hp_lost": 4, "target_hp": 6, "ranged": true,
		"true_damage": false, "huoyan_bonus": 0, "attack_fx": "",
		"dodged": false, "immune": false,
	}
	for key in overrides:
		event[key] = overrides[key]
	return event


func _misdirect_setup() -> Array:
	var host := FakeHost.new()
	var board := FakeBoard.new()
	board.cells = {"xue1": Vector2i(4, 6), "enemy_a": Vector2i(2, 2), "enemy_b": Vector2i(5, 2)}
	board.centers = {
		"xue1": Vector2(324, 468),
		"enemy_a": Vector2(180, 180),
		"enemy_b": Vector2(396, 180),
		"enemy_c": Vector2(468, 108),
	}
	host._board = board
	var state := FakeState.new()
	host.state = state
	var p := Misdirect.new()
	p.setup(host, Callable(host, "_enqueue"))
	return [host, board, state, p]


func test_misdirect_enqueues_crosshair_then_is_idempotent() -> void:
	var pair := _misdirect_setup()
	var host: FakeHost = pair[0]
	var state: FakeState = pair[2]
	var p = pair[3]
	state.units = [
		FakeUnit.new(), FakeUnit.new(), FakeUnit.new(),
	]
	state.units[0].battle_unit_id = "xue1"
	state.units[0].side = "player"
	state.units[1].battle_unit_id = "enemy_a"
	state.units[1].side = "enemy"
	state.units[2].battle_unit_id = "enemy_b"
	state.units[2].side = "enemy"
	state.misdirect_events = [_misdirect_event()]
	p.check(state)
	assert_eq(host.enqueued.size(), 1, "one public event -> one crosshair presentation")
	var entry: Dictionary = host.enqueued[0]
	assert_eq(str(entry.get("kind", "")), "misdirect", "kind is misdirect")
	assert_almost_eq(float(entry.get("estimate", 0.0)), 0.9, 0.001, "estimate is 0.9s")
	assert_true((entry.get("play") as Callable).is_valid(), "play callback valid")
	p.check(state)
	assert_eq(host.enqueued.size(), 1, "repeat check does not replay")
	# 3 hops deterministic from enemy units (excluding actual target, cycling available ids).
	var hops: Array = p.hop_points(pair[1], state, "enemy", "enemy_b")
	assert_eq(hops.size(), 3, "three hops")
	assert_eq(hops[0], Vector2(180, 180), "first hop is enemy_a center")
	assert_eq(hops[1], Vector2(180, 180), "single remaining enemy cycles deterministically")
	# 数组变短（重赛 / 新局）：reset 后可重新播放。
	state.misdirect_events = []
	p.check(state)
	state.misdirect_events = [_misdirect_event({"actual_target_id": "enemy_c"})]
	p.check(state)
	assert_eq(host.enqueued.size(), 2, "array shrink resets cursor")
	p.reset()
	assert_eq(int(p._consumed), 0, "reset clears cursor")


func test_misdirect_cells_parse_all_formats_and_skip_invalid() -> void:
	assert_eq(Misdirect.public_cell(Vector2i(1, 2)), Vector2i(1, 2), "Vector2i accepted")
	assert_eq(Misdirect.public_cell([4, 6]), Vector2i(4, 6), "[col,row] accepted")
	assert_eq(Misdirect.public_cell({"col": 7, "row": 0}), Vector2i(7, 0), "{col,row} accepted")
	assert_eq(Misdirect.public_cell(null), Vector2i(-1, -1), "missing -> sentinel")
	var pair := _misdirect_setup()
	var host: FakeHost = pair[0]
	var state: FakeState = pair[2]
	var p = pair[3]
	state.misdirect_events = [
		"not a dictionary",
		{"type": "attack", "attacker_id": "xue1", "actual_target_id": "enemy_b"},
		_misdirect_event({"chosen_cell": [2, 2], "actual_cell": {"col": 5, "row": 2}}),
	]
	p.check(state)
	assert_eq(host.enqueued.size(), 1, "only valid misdirect_attack events are enqueued")
	# 全部缺格且棋盘找不到：不入队、不锁输入。
	var host2 := FakeHost.new()
	var board2 := FakeBoard.new()
	host2._board = board2
	var state2 := FakeState.new()
	host2.state = state2
	var p2 = Misdirect.new()
	p2.setup(host2, Callable(host2, "_enqueue"))
	state2.misdirect_events = [_misdirect_event({"chosen_cell": null, "actual_cell": null})]
	p2.check(state2)
	assert_eq(host2.enqueued.size(), 0, "missing cells with no board views are skipped")


func test_misdirect_crosshair_fx_timeline_and_reset() -> void:
	var fx = CrosshairFx.new()
	assert_almost_eq(fx.duration(), 0.88, 0.001, "total crosshair timeline is 0.88s")
	assert_almost_eq(CrosshairFx.ESTIMATE, 0.9, 0.001, "queue estimate 0.9s")
	assert_almost_eq(CrosshairFx.T_SHOW + CrosshairFx.T_HOPS + CrosshairFx.T_HOLD + CrosshairFx.T_FLASH, 0.88, 0.001,
		"phases add up to the total")
	assert_true(fx.has_method("cancel_play"), "cancel_play cleans reset")
	fx.free()


# --- dodge presentation -----------------------------------------------------

func _dodge_event(overrides := {}) -> Dictionary:
	var event := {
		"type": "dodge", "unit_id": "xue1", "source_id": "e_hit",
		"source_kind": "attack", "cell": Vector2i(3, 5),
	}
	for key in overrides:
		event[key] = overrides[key]
	return event


func test_dodge_enqueues_float_once_and_resets() -> void:
	var host := FakeHost.new()
	var board := FakeBoard.new()
	board.centers = {"xue1": Vector2(252, 396)}
	board.cells = {"xue1": Vector2i(3, 5)}
	host._board = board
	var state := FakeState.new()
	host.state = state
	var p := Dodge.new()
	p.setup(host, Callable(host, "_enqueue"))
	state.dodge_events = [_dodge_event()]
	p.check(state)
	assert_eq(host.enqueued.size(), 1, "one dodge event -> one float")
	var entry: Dictionary = host.enqueued[0]
	assert_eq(str(entry.get("kind", "")), "dodge", "kind is dodge")
	assert_almost_eq(float(entry.get("estimate", 0.0)), 0.5, 0.001, "estimate is 0.5s")
	p.check(state)
	assert_eq(host.enqueued.size(), 1, "repeat sync does not replay")
	state.dodge_events.append(_dodge_event({"unit_id": "xue2", "cell": [2, 2]}))
	p.check(state)
	assert_eq(host.enqueued.size(), 2, "only new slice is enqueued")
	state.dodge_events = []
	p.check(state)
	state.dodge_events = [_dodge_event()]
	p.check(state)
	assert_eq(host.enqueued.size(), 3, "array shrink resets cursor for next match")
	# 无效事件（格缺且找不到单位）跳过。
	var host2 := FakeHost.new()
	host2._board = FakeBoard.new()
	var state2 := FakeState.new()
	host2.state = state2
	var p2 = Dodge.new()
	p2.setup(host2, Callable(host2, "_enqueue"))
	state2.dodge_events = ["bad", {"type": "dodge", "unit_id": "missing", "cell": null}]
	p2.check(state2)
	assert_eq(host2.enqueued.size(), 0, "invalid dodge events are skipped")
	assert_almost_eq(DodgeFx.DURATION, 0.5, 0.001, "dodge FX lasts 0.5s")


# --- confusion presentation -------------------------------------------------

func _cast_event(overrides := {}) -> Dictionary:
	var event := {
		"type": "confusion_cast", "caster_id": "xue3", "caster_side": "player",
		"target_side": "enemy", "cell": Vector2i(1, 6), "remaining_turns": 1,
	}
	for key in overrides:
		event[key] = overrides[key]
	return event


func _redirect_event(overrides := {}) -> Dictionary:
	var event := {
		"type": "confusion_redirect", "actor_id": "e_actor", "actor_side": "enemy",
		"action": "attack", "ability_id": "", "chosen_target_id": "p_a",
		"chosen_cell": Vector2i(2, 5), "actual_target_id": "p_b", "actual_cell": Vector2i(4, 5),
	}
	for key in overrides:
		event[key] = overrides[key]
	return event


func _expired_event(overrides := {}) -> Dictionary:
	var event := {
		"type": "confusion_expired", "target_side": "enemy",
		"owner_side": "player", "reason": "expired",
	}
	for key in overrides:
		event[key] = overrides[key]
	return event


func _confusion_setup() -> Array:
	var host := FakeHost.new()
	var board := FakeBoard.new()
	board.centers = {"xue3": Vector2(108, 468)}
	board.cells = {"xue3": Vector2i(1, 6)}
	host._board = board
	var state := FakeState.new()
	host.state = state
	var p := Confusion.new()
	p.setup(host, Callable(host, "_enqueue"))
	return [host, board, state, p]


func test_confusion_events_enqueue_in_order_with_estimates() -> void:
	var pair := _confusion_setup()
	var host: FakeHost = pair[0]
	var state: FakeState = pair[2]
	var p = pair[3]
	state.confusion_events = [_cast_event(), _redirect_event(), _expired_event()]
	p.check(state)
	assert_eq(host.enqueued.size(), 3, "cast + redirect + expired all enqueued")
	assert_eq(str(host.enqueued[0]["kind"]), "confusion_cast", "cast first")
	assert_eq(str(host.enqueued[1]["kind"]), "confusion_redirect", "redirect second")
	assert_eq(str(host.enqueued[2]["kind"]), "confusion_expired", "expired third")
	assert_almost_eq(float(host.enqueued[0]["estimate"]), 0.6, 0.001, "cast estimate 0.6s")
	assert_almost_eq(float(host.enqueued[1]["estimate"]), 0.6, 0.001, "redirect estimate 0.6s")
	assert_almost_eq(float(host.enqueued[2]["estimate"]), 0.3, 0.001, "expired fade 0.3s")
	p.check(state)
	assert_eq(host.enqueued.size(), 3, "repeat check is idempotent")
	state.confusion_events.append(_redirect_event({"action": "ability", "ability_id": "hero_ink_general_skill"}))
	p.check(state)
	assert_eq(host.enqueued.size(), 4, "slice growth enqueues only the new event")
	state.confusion_events = []
	p.check(state)
	state.confusion_events = [_cast_event()]
	p.check(state)
	assert_eq(host.enqueued.size(), 5, "array shrink resets cursor for rematch")


func test_confusion_event_cells_parse_all_formats_and_skip_garbage() -> void:
	assert_eq(Confusion.public_cell(Vector2i(1, 2)), Vector2i(1, 2), "Vector2i accepted")
	assert_eq(Confusion.public_cell([4, 6]), Vector2i(4, 6), "[col,row] accepted")
	assert_eq(Confusion.public_cell({"col": 7, "row": 0}), Vector2i(7, 0), "{col,row} accepted")
	var pair := _confusion_setup()
	var host: FakeHost = pair[0]
	var state: FakeState = pair[2]
	var p = pair[3]
	state.confusion_events = [
		"not a dict",
		{"type": "confusion_mystery"},
		_redirect_event({"chosen_cell": [2, 5], "actual_cell": {"col": 4, "row": 5}}),
	]
	p.check(state)
	assert_eq(host.enqueued.size(), 1, "unknown event types are skipped")
	assert_eq(str(host.enqueued[0]["kind"]), "confusion_redirect", "valid redirect enqueued")


func test_confusion_sync_status_reads_public_turns_per_side() -> void:
	var pair := _confusion_setup()
	var board: FakeBoard = pair[1]
	var state: FakeState = pair[2]
	var p = pair[3]
	var enemy_hero := FakeHero.new()
	var player_hero := FakeHero.new()
	state.heroes = {"player": player_hero, "enemy": enemy_hero}
	enemy_hero.effect = {"remaining_turns": 1, "payload": {"chance": 0.5}}
	p.sync_status(state)
	var view = p.status_view()
	assert_true(view != null, "status view created lazily on board")
	if view != null:
		assert_true(view.has_mark("enemy"), "enemy hero gets the 迷 mark")
		assert_false(view.has_mark("player"), "player hero has no mark")
		assert_eq(view.turns_for("enemy"), 1, "turns mirror public confusion_turns")
		var center: Vector2 = view.mark_global_center("enemy")
		var rect: Rect2 = board.cell_global_rect(board.hero_cell("enemy"))
		assert_true(rect.has_point(center), "mark sits inside the enemy hero cell")
		assert_gt(center.x, rect.position.x + rect.size.x * 0.5, "mark is on the right side (clear of rank badge)")
		assert_lt(center.y, rect.position.y + rect.size.y * 0.5, "mark is on the top side (clear of HP badge)")
	enemy_hero.effect = {}
	p.sync_status(state)
	if view != null:
		assert_false(view.has_mark("enemy"), "mark clears when the effect expires")
	p.reset()
	if view != null:
		assert_false(view.has_mark("player"), "reset clears marks")
		assert_false(view.has_mark("enemy"), "reset clears the enemy mark too")
		view.free()


func test_confusion_fx_durations_and_crosshair_constant() -> void:
	assert_almost_eq(ConfusionFx.CAST_DURATION, 0.6, 0.001, "cast duration 0.6s")
	assert_almost_eq(ConfusionFx.REDIRECT_DURATION, 0.6, 0.001, "redirect duration 0.6s")
	assert_almost_eq(ConfusionFx.EXPIRE_DURATION, 0.3, 0.001, "expire duration 0.3s")
	var fx = ConfusionFx.new()
	fx.free()
	var dodge_fx = DodgeFx.new()
	assert_true(dodge_fx.has_method("cancel_play"), "dodge fx cancel_play exists")
	dodge_fx.free()
