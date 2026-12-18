extends TestCase

## 定身术纯表现单测（不加载主场景）：
## - 赭金黄框的呼吸区间/令牌框几何/墨绳单弧端点；
## - 普通棋子黄框优先于绿框/红框/先攻荧光绿，不遮挡徽记，解除 0.25s 淡出；
## - 英雄环形黄辉光状态机；
## - board.sync_units 从公开 immobilized_turns 驱动黄框，到期只发一次解除事件；
## - 介绍框 immobilize_line 组装与布局文本区。

const ImmobilizeArt := preload("res://scripts/art/immobilize_art.gd")
const PieceViewScript := preload("res://scripts/art/piece_view.gd")
const HeroViewScript := preload("res://scripts/board/hero_piece_view.gd")
const BoardScript := preload("res://scripts/board.gd")
const FxScript := preload("res://scripts/board/immobilize_fx.gd")
const InfoBuilder := preload("res://scripts/ui/piece_info_builder.gd")
const InfoLayout := preload("res://scripts/ui/piece_info_layout.gd")
const ImmobilizeRulesScript := preload("res://core/rules/immobilize_rules.gd")

const GOLD_HEX := "#c8a13a"


class FakeUnit extends RefCounted:
	var battle_unit_id := "u1"
	var side := "player"
	var pos := Vector2i(1, 1)
	var is_hero := false
	var effects: Array = []

	func has_timed_effect(kind: String) -> bool:
		for effect in effects:
			if str(effect.get("kind", "")) == kind:
				return true
		return false

	func get_timed_effect(kind: String):
		for effect in effects:
			if str(effect.get("kind", "")) == kind:
				return effect
		return {}


class FakeUnitLayer extends RefCounted:
	var unit_views: Dictionary = {}
	var cells: Dictionary = {}
	var synced := 0

	func setup(_board) -> void:
		pass

	func sync_units(_units: Array, _star_scaling: Dictionary = {}) -> void:
		synced += 1

	func unit_view(unit_id: String):
		return unit_views.get(unit_id, null)

	func unit_cell(unit_id: String) -> Vector2i:
		return cells.get(unit_id, Vector2i(-1, -1))


func _immobilized_unit(turns: int) -> FakeUnit:
	var unit := FakeUnit.new()
	if turns > 0:
		unit.effects.append({
			"kind": ImmobilizeRulesScript.EFFECT_KIND,
			"remaining_turns": turns,
			"owner_side": "player",
			"payload": {},
		})
	return unit


func test_breath_range_plaque_geometry_and_rope_endpoints() -> void:
	var values: Array = []
	for i in 21:
		values.append(ImmobilizeArt.breath(float(i) * 0.1))
	var lo := 1.0
	var hi := 0.0
	for value in values:
		lo = minf(lo, float(value))
		hi = maxf(hi, float(value))
	assert_true(lo >= ImmobilizeArt.BREATH_MIN - 0.001, "breath min 0.92")
	assert_true(hi <= ImmobilizeArt.BREATH_MAX + 0.001, "breath max 1.0")
	assert_true(ImmobilizeArt.BREATH_PERIOD == 2.0, "2s breathing period")
	assert_eq(ImmobilizeArt.GOLD, Color(GOLD_HEX), "ochre gold frame color")
	assert_eq(
		ImmobilizeArt.plaque_rect(Vector2(100, 100)),
		Rect2(Vector2(2, 2), Vector2(96, 96)),
		"frame matches token plaque geometry"
	)
	var from := Vector2(10, 20)
	var to := Vector2(180, 90)
	assert_true(ImmobilizeArt.rope_point(from, to, 0.0).is_equal_approx(from), "rope starts at caster")
	assert_true(ImmobilizeArt.rope_point(from, to, 1.0).is_equal_approx(to), "rope ends at target")
	var mid := ImmobilizeArt.rope_point(from, to, 0.5)
	assert_true(mid.distance_to((from + to) * 0.5) > 1.0, "rope is a single arced curve")
	assert_true(
		absf(ImmobilizeArt.CAST_DURATION - 1.15) < 0.001
			and absf(
				ImmobilizeArt.CAST_DURATION - ImmobilizeArt.SEAL_TIME \
					- ImmobilizeArt.ROPE_TIME - ImmobilizeArt.DESCENT_TIME \
					- ImmobilizeArt.IMPACT_TIME
			) < 0.001,
		"cast lasts about 1.15s with 0.15/0.30/0.55/0.15 timeline"
	)
	assert_eq(ImmobilizeArt.EXPIRE_DURATION, 0.25, "expire fades in 0.25s")


func test_piece_view_gold_frame_overrides_green_red_and_first_strike() -> void:
	var view := PieceViewScript.new()
	view.size = Vector2(100, 100)
	view.setup({}, Color("#3f493f"), "u1")
	view.set_active(true)
	view.set_enemy(true)
	view.set_first_strike_ready(true)
	view.set_immobilized(true)
	assert_true(view.immobilized, "immobilized state set")
	assert_eq(view.immobilize_fade, 1.0, "frame fully visible")
	assert_true(view.active and view.enemy and view.first_strike_ready,
		"border flags stay intact for input/other systems while frame overrides visuals")
	view._process(0.5)
	assert_true(view._immobilize_time > 0.4, "breathing clock advances while immobilized")
	view.set_enemy(false)
	view.set_immobilized(false)
	assert_false(view.immobilized, "hard clear when no fade in progress")
	assert_eq(view.immobilize_fade, 0.0, "no leftover frame")

	view.set_immobilized(true)
	view.play_immobilize_clear(0.25)
	assert_false(view.immobilized, "clear starts immediately")
	view._process(0.125)
	assert_true(view.immobilize_fade > 0.3 and view.immobilize_fade < 0.7,
		"frame fades halfway through 0.25s")
	view._process(0.2)
	assert_eq(view.immobilize_fade, 0.0, "frame fully cleared")
	view.free()


func test_hero_view_uses_single_ring_glow() -> void:
	var hero := HeroViewScript.new()
	hero.size = Vector2(100, 100)
	hero.setup("player", "ink", Color("#3f493f"))
	hero.set_active(true)
	hero.set_enemy(true)
	hero.set_immobilized(true)
	assert_true(hero.active and hero.enemy and hero.immobilized, "hero flags preserved")
	hero._process(0.4)
	assert_true(hero._immobilize_time > 0.3, "hero ring breathing advances")
	hero.play_immobilize_clear(0.25)
	hero._process(0.2)
	assert_true(hero.immobilize_fade < 0.4, "hero ring fades out")
	hero.free()


func test_set_active_false_keeps_immobilize_process_alive() -> void:
	# reviewer #7: 非行动方被定身时 set_active(false) 不能关掉黄框呼吸/解除淡出。
	var view := PieceViewScript.new()
	view.size = Vector2(100, 100)
	view.setup({}, Color("#3f493f"), "u1")
	view.set_active(true)
	view.set_immobilized(true)
	view.set_active(false)
	assert_true(view.should_process(), "piece keeps processing while immobilized, even when inactive")
	assert_false(view.active, "piece is still not actionable")
	view.play_immobilize_clear(0.25)
	view.set_active(false)
	view.set_highlighted(false)
	assert_true(view.should_process(), "piece keeps processing during 0.25s clear fade")
	view.free()

	var hero := HeroViewScript.new()
	hero.size = Vector2(100, 100)
	hero.setup("player", "ink", Color("#3f493f"))
	hero.set_active(true)
	hero.set_immobilized(true)
	hero.set_active(false)
	assert_true(hero.should_process(), "hero keeps processing while immobilized, even when inactive")
	hero.play_immobilize_clear(0.25)
	hero.set_active(false)
	hero.set_highlighted(false)
	assert_true(hero.should_process(), "hero keeps processing during 0.25s clear fade")
	hero.free()


func test_immobilize_frame_is_below_keywords_and_stat_badges() -> void:
	# reviewer 新要求：黄框/锁链盖住印章与 HP/ATK 是 bug；前景层必须在框之上。
	var view := PieceViewScript.new()
	view.size = Vector2(100, 100)
	view.setup({}, Color("#3f493f"), "u1")
	assert_eq(view.immobilize_draw_plan(), ["full"], "normal path keeps the single full draw")
	view.set_immobilized(true)
	assert_eq(
		view.immobilize_draw_plan(),
		["base", "frame", "keywords", "foreground"],
		"immobilized: frame drawn before keywords and HP/ATK foreground"
	)
	view.play_immobilize_clear(0.25)
	assert_eq(
		view.immobilize_draw_plan(),
		["base", "frame", "keywords", "foreground"],
		"clear fade keeps the same z-order until it finishes"
	)
	view.reset_immobilize()
	assert_eq(view.immobilize_draw_plan(), ["full"], "after reset returns to normal order")
	view.free()

	var hero := HeroViewScript.new()
	hero.size = Vector2(100, 100)
	hero.setup("player", "ink", Color("#3f493f"))
	assert_eq(hero.immobilize_draw_plan(), ["full"], "hero normal path unchanged")
	hero.set_immobilized(true)
	assert_eq(
		hero.immobilize_draw_plan(),
		["base", "ring", "foreground"],
		"hero HP/rank badges drawn after the immobilize ring"
	)
	hero.reset_immobilize()
	assert_eq(hero.immobilize_draw_plan(), ["full"], "hero reset returns to normal order")
	hero.free()


func test_giant_glyph_descent_geometry_and_font() -> void:
	# 巨「定」：自格上方缓缓压落，轨迹单调递增、落在格心，全程只在本格内。
	var side := 100.0
	var y0 := ImmobilizeArt.giant_center_y(side, 0.0)
	var y1 := ImmobilizeArt.giant_center_y(side, 1.0)
	assert_true(y0 < 0.0, "giant glyph starts above the cell")
	assert_true(absf(y1 - side * ImmobilizeArt.GIANT_END_RATIO) < 0.001, "lands at cell centre")
	var last := y0
	for i in range(1, 21):
		var y := ImmobilizeArt.giant_center_y(side, float(i) / 20.0)
		assert_true(y >= last - 0.001, "descent is monotonic (slow-in curve)")
		last = y
	# 缓入：前半段位移小于后半段（开头慢、接近格心时略快）。
	var half := ImmobilizeArt.giant_center_y(side, 0.5)
	assert_true(
		(half - y0) < (y1 - half),
		"ease-in descent: first half moves less than second half"
	)
	assert_true(ImmobilizeArt.giant_font() != null, "giant glyph uses a shared CJK font")
	assert_eq(ImmobilizeArt.GIANT_TEXT, "定", "giant glyph is the 定 character")
	# p=1 直接返回（落地即收），不抛错。
	var canvas := Control.new()
	ImmobilizeArt.draw_descending_glyph(canvas, Vector2(100, 100), ImmobilizeArt.giant_font(), 1.0)
	canvas.free()


func test_fx_durations_and_cancel() -> void:
	var host := Control.new()
	var fx := FxScript.new()
	host.add_child(fx)
	fx.play_cast(host, Vector2(10, 10), Vector2(200, 200), 80.0)
	assert_true(absf(fx.duration() - 1.15) < 0.001, "cast duration 1.15s with giant-glyph descent")
	fx.play_expire(host, Vector2(200, 200), 80.0)
	assert_eq(fx.duration(), 0.25, "expire duration 0.25s")
	fx.cancel_play()
	host.free()


func test_board_sync_units_drives_yellow_frame_once() -> void:
	var board := BoardScript.new()
	var layer := FakeUnitLayer.new()
	board._units = layer
	var view := PieceViewScript.new()
	view.size = Vector2(80, 80)
	layer.unit_views["u1"] = view
	layer.cells["u1"] = Vector2i(4, 4)
	var ended: Array = []
	board.immobilize_state_ended.connect(
		func(unit_id: String, cell: Vector2i) -> void:
			ended.append([unit_id, cell])
	)
	board.sync_units([_immobilized_unit(1)])
	assert_true(view.immobilized, "public immobilized_turns>0 sets yellow frame")
	assert_true(ended.is_empty(), "no end event while still immobilized")
	board.sync_units([_immobilized_unit(0)])
	assert_false(view.immobilized, "expiry clears frame state")
	assert_true(view.immobilize_fade > 0.0, "expiry starts 0.25s fade")
	assert_eq(ended.size(), 1, "one end event on expiry")
	if ended.size() == 1:
		assert_eq(ended[0][1], Vector2i(4, 4), "end event carries public cell")
	board.sync_units([_immobilized_unit(0)])
	assert_eq(ended.size(), 1, "no duplicate end event on later syncs")
	board.clear_immobilize_state()
	assert_eq(view.immobilize_fade, 0.0, "reset clears fade silently")
	view.free()
	board.free()


func test_info_line_and_layout_text_region() -> void:
	var unit := _immobilized_unit(1)
	assert_eq(
		InfoBuilder.immobilize_line_for(unit),
		"定身术 · 下回合无法行动",
		"immobilize line text"
	)
	assert_eq(
		InfoBuilder.immobilize_line_for(_immobilized_unit(0)), "",
		"no line when not immobilized"
	)
	var info := {
		"is_hero": false,
		"hp": 10, "max_hp": 10, "atk": 3, "mov": 2, "rng": 1,
		"stat_rows": [], "rarity": 1, "star": 1,
		"passive_line": "三头六臂 · 被动：移动 1 次",
		"immobilize_line": "定身术 · 下回合无法行动",
	}
	var layout := InfoLayout.compute(
		SystemFont.new(), info, Rect2(Vector2.ZERO, Vector2(100, 100)),
		Vector2(1600, 1000), 1.0
	)
	assert_eq(layout.get("immobilize_text", ""), "定身术 · 下回合无法行动", "layout keeps distinct key")
	assert_true(
		str(layout.get("passive_text", "")).contains("定身术 · 下回合无法行动"),
		"immobilize line shares the rendered passive text region"
	)
	assert_true(
		float(layout["box"].y) > 0.0,
		"info box grows to fit the extra line"
	)
