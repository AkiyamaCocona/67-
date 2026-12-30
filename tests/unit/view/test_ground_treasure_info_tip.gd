extends TestCase

## 地面宝器（定海神针亡语掉落）悬停介绍栏单测（纯文本/布局/显隐；不加载主场景）：
## - 名称/描述读 data + zh_CN 本地化（回退 id / 中文定稿）；
## - 类别「中立地面宝器」、保留强化列表（空显示「无」）、拾取说明；
## - 落点在宝器格朝画面中心一侧（左半屏向右、右半屏向左）且夹在屏幕安全边距内；
## - 显示/离开 80ms 收起；纯被动层（MOUSE_FILTER_IGNORE / HOVER_HINT 层级）。

const Tip := preload("res://scripts/ui/ground_treasure_info_tip.gd")
const Wiring := preload("res://scripts/main_ground_treasure_info.gd")
const UiLayers := preload("res://scripts/ui/ui_layers.gd")

const TREASURE := {
	"name_key": "treasure.dinghai_shenzhen.name",
	"description_key": "treasure.dinghai_shenzhen.desc",
}


func _entry(enhancements: Array = []) -> Dictionary:
	return {"treasure_id": "dinghai_shenzhen", "enhancements": enhancements}


func test_build_info_shows_name_desc_enhancements_and_note() -> void:
	var previous := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	var info: Dictionary = Tip.build_info(
		_entry(["monkey_enhance_yinshen", "monkey_enhance_huoyan"]),
		TREASURE,
		["隐身法", "火眼金睛"]
	)
	assert_eq(str(info.get("title", "")), "定海神针", "title comes from zh_CN treasure.dinghai_shenzhen.name")
	assert_eq(str(info.get("treasure_id", "")), "dinghai_shenzhen", "treasure id kept")
	assert_eq(str(info.get("kind", "")), "中立地面宝器", "kind from zh_CN ground_treasure.kind")
	var desc := str(info.get("desc", ""))
	assert_true(desc.contains("攻击范围+1"), "desc from zh_CN treasure.dinghai_shenzhen.desc")
	assert_true(desc.contains("无视嘲讽"), "desc keeps taunt ignore clause")
	assert_eq(str(info.get("enhancements_text", "")), "保留强化：隐身法、火眼金睛",
		"retained enhancement names listed")
	var note := str(info.get("note", ""))
	assert_true(note.contains("猴哥") and note.contains("拾取"), "note explains Monkey King pickup")
	TranslationServer.set_locale(previous)


func test_empty_enhancements_show_none_and_duplicates_are_removed() -> void:
	var previous := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	var empty: Dictionary = Tip.build_info(_entry(), TREASURE, [])
	assert_eq(str(empty.get("enhancements_text", "")), "保留强化：无",
		"no retained enhancements shows 无")
	var dup: Dictionary = Tip.build_info(
		_entry(["a", "a"]), TREASURE, ["隐身法", "隐身法", "  ", ""]
	)
	assert_eq(str(dup.get("enhancements_text", "")), "保留强化：隐身法",
		"duplicate and blank names collapse to one")
	TranslationServer.set_locale(previous)


func test_missing_translation_and_data_fall_back_safely() -> void:
	var bare: Dictionary = Tip.build_info(_entry(), {}, ["foo"])
	assert_eq(str(bare.get("title", "")), "dinghai_shenzhen", "missing treasure data falls back to id")
	assert_eq(str(bare.get("desc", "")), "", "missing treasure data has empty desc")
	assert_true(str(bare.get("enhancements_text", "")).contains("foo"),
		"enhancement names are still shown when translation is missing")
	assert_eq(Tip._translated_or("no.such.key", Tip.KIND_FALLBACK), Tip.KIND_FALLBACK,
		"untranslated key falls back to Chinese fallback text")
	assert_eq(Tip.resolve_enhancements_label(Tip.ENH_LABEL_KEY, "A"), "保留强化：A",
		"raw key template falls back to Chinese")
	assert_eq(Tip.resolve_enhancements_label("", "A"), "保留强化：A",
		"empty template falls back to Chinese")
	assert_eq(Tip.localized_name({"name_key": "no.such.key"}, "fallback_id"), "fallback_id",
		"missing name translation falls back to id")
	assert_eq(Tip.resolve_enhancements_label("强化：%s", "A、B"), "强化：A、B",
		"translated template with %s is used")
	assert_eq(Tip.resolve_enhancements_label("no placeholder", "A"), "保留强化：A",
		"template without %s falls back to Chinese")


func test_layout_places_panel_toward_screen_center() -> void:
	var previous := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	var font := SystemFont.new()
	var info: Dictionary = Tip.build_info(
		_entry(["a"]), TREASURE, ["隐身法"]
	)
	var screen := Vector2(1600, 1000)
	var left_anchor := Rect2(40, 420, 110, 110)
	var left_layout: Dictionary = Tip.compute_layout(font, info, left_anchor, screen, 1.0)
	var left_rect: Rect2 = left_layout["rect"]
	assert_eq(str(left_layout.get("side", "")), "right", "treasure on left half opens to the right")
	assert_ge(left_rect.position.x, left_anchor.end.x, "panel sits to the right of the treasure")
	assert_ge(left_rect.position.x, 0.0, "panel stays on screen (left)")
	assert_le(left_rect.end.x, screen.x, "panel stays on screen (right)")
	assert_ge(left_rect.position.y, 0.0, "panel stays on screen (top)")
	assert_le(left_rect.end.y, screen.y, "panel stays on screen (bottom)")
	var right_anchor := Rect2(screen.x - 150, 420, 110, 110)
	var right_layout: Dictionary = Tip.compute_layout(font, info, right_anchor, screen, 1.0)
	var right_rect: Rect2 = right_layout["rect"]
	assert_eq(str(right_layout.get("side", "")), "left", "treasure on right half opens to the left")
	assert_le(right_rect.end.x, right_anchor.position.x, "panel sits to the left of the treasure")
	assert_le(right_rect.end.x, screen.x, "panel stays on screen")
	assert_le(right_rect.end.y, screen.y, "panel stays on screen")
	assert_gt(float(left_layout["box"].y), 0.0, "panel has measured height")
	assert_gt(float(left_layout.get("divider_y", 0.0)), float(left_layout.get("title_y", 0.0)),
		"divider sits below the title")
	assert_gt(float(left_layout.get("desc_top", 0.0)), float(left_layout.get("divider_y", 0.0)),
		"desc sits below the divider")
	assert_gt(float(left_layout.get("enh_top", 0.0)), float(left_layout.get("desc_top", 0.0)),
		"enhancements line sits below desc")
	assert_gt(float(left_layout.get("note_top", 0.0)), float(left_layout.get("enh_top", 0.0)),
		"note sits below enhancements")
	assert_eq(str(left_layout.get("enhancements_text", "")), "保留强化：隐身法",
		"layout carries the enhancements line")
	# 省略增强/说明行时面板更矮。
	var no_enh: Dictionary = Tip.build_info(_entry(), TREASURE, [])
	no_enh["enhancements_text"] = ""
	no_enh["note"] = ""
	var bare_layout: Dictionary = Tip.compute_layout(font, no_enh, left_anchor, screen, 1.0)
	assert_gt(float(left_layout["box"].y), float(bare_layout["box"].y),
		"enhancement and note lines add height")
	TranslationServer.set_locale(previous)


## 回归（2026-12-30）：悬停中地面宝器被拾取（格子转而被单位占据、条目消失）时，
## 悬停结束必须立即收起介绍栏，不能因 80ms 延迟/漏发结束事件永久停留。
func test_hover_end_hides_immediately_when_treasure_is_gone() -> void:
	var tip := FakeTip.new()
	var board := FakeGroundBoard.new()
	var state := FakeState.new()
	state.board = board
	var main := FakeMain.new()
	main._ground_treasure_info_tip = tip
	main.state = state
	var wiring = Wiring.new()
	wiring.setup(main)
	wiring._cell = Vector2i(5, 6)
	# 鼠标离开、宝器仍在原地：保留 ~80ms 收起缓冲。
	board.entries = {Vector2i(5, 6): {"treasure_id": "dinghai_shenzhen", "enhancements": []}}
	wiring.on_treasure_hover_ended(Vector2i(5, 6))
	assert_eq(tip.last_delay, Tip.HIDE_DELAY, "leaving a still-present treasure keeps the 80ms hide delay")
	assert_eq(wiring._cell, Vector2i(-1, -1), "hovered cell is cleared on hover end")
	# 拾取后同步移除（条目为空）：立即收起，不留残影。
	tip.last_delay = -1.0
	wiring._cell = Vector2i(5, 6)
	board.entries = {}
	wiring.on_treasure_hover_ended(Vector2i(5, 6))
	assert_eq(tip.last_delay, 0.0, "pickup removal hides the tip immediately")
	# 非来源格的结束事件不打断当前悬停。
	tip.last_delay = -1.0
	wiring._cell = Vector2i(5, 6)
	wiring.on_treasure_hover_ended(Vector2i(1, 1))
	assert_eq(tip.last_delay, -1.0, "unrelated hover-end cell is ignored")
	assert_eq(wiring._cell, Vector2i(5, 6), "unrelated hover-end keeps current cell")


func test_show_and_hide_with_delay_and_layers() -> void:
	var previous := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	var tip = Tip.new()
	tip.setup(SystemFont.new())
	assert_eq(tip.mouse_filter, Control.MOUSE_FILTER_IGNORE, "tip never blocks clicks")
	assert_eq(tip.z_index, UiLayers.HOVER_HINT, "tip uses passive hover hint layer")
	assert_gt(UiLayers.HOVER_HINT, UiLayers.SELL_SHOVEL, "hover hint sits above sell shovel/drag")
	assert_lt(UiLayers.HOVER_HINT, UiLayers.CHEST_OVERLAY, "hover hint stays below chest overlay")
	assert_lt(UiLayers.HOVER_HINT, UiLayers.TOAST, "hover hint stays below toast")
	assert_lt(UiLayers.HOVER_HINT, UiLayers.SETTINGS, "hover hint stays below settings")
	assert_false(tip.is_showing(), "hidden initially")
	var info: Dictionary = Tip.build_info(_entry(["a"]), TREASURE, ["隐身法"])
	tip.show_info(info, Rect2(100, 200, 110, 110), Vector2(1600, 1000), 1.0)
	assert_true(tip.is_showing(), "shown after show_info")
	assert_true(tip.visible, "node visible")
	assert_eq(tip.rotation, 0.0, "tip text is never rotated")
	assert_eq(tip.scale, Vector2.ONE, "tip is not scaled on show")
	assert_eq(str(tip.current_info().get("title", "")), "定海神针", "current info carries title")
	tip.hide_info()
	assert_true(tip.is_showing(), "hide is delayed ~80ms")
	tip.advance(Tip.HIDE_DELAY * 0.5)
	assert_true(tip.is_showing(), "still visible before the 80ms timer")
	tip.advance(Tip.HIDE_DELAY * 0.6)
	assert_false(tip.is_showing(), "hidden after the ~80ms delay")
	assert_false(tip.visible, "node hidden")
	# 立即收起路径（进入选点聚焦/技能栏/拖拽/清场等让位）。
	tip.show_info(info, Rect2(100, 200, 110, 110), Vector2(1600, 1000), 1.0)
	tip.hide_info(0.0)
	assert_false(tip.is_showing(), "immediate hide works")
	tip.free()
	TranslationServer.set_locale(previous)


class FakeTip extends RefCounted:
	var last_delay := -1.0

	func hide_info(delay := 0.08) -> void:
		last_delay = delay


class FakeGroundBoard extends RefCounted:
	var entries: Dictionary = {}

	func ground_treasure_at(cell: Vector2i) -> Dictionary:
		return entries.get(cell, {})


class FakeState extends RefCounted:
	var board = FakeGroundBoard.new()


class FakeMain extends RefCounted:
	var _ground_treasure_info_tip = null
	var state = null

	func _current_match_state():
		return state
