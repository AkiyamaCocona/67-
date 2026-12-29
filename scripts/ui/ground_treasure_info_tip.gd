extends Control

## 地面宝器（定海神针亡语掉落）悬停介绍栏（纯被动本机提示层）：
## - 悬停棋盘上的地面宝器格显示：宝器名称、类别「中立地面宝器」、宝器描述、
##   当前保留的强化名称（来自公开 ground_treasures[].enhancements，为空显示「无」）、
##   一行拾取说明；
## - 出现在宝器格朝画面中心一侧，不遮宝器立绘；180° 视角按显示格坐标自动贴合、不旋转文字；
## - MOUSE_FILTER_IGNORE 不拦点击/瞄准/拖动；离开约 80ms 收起；
##   拖拽/选点聚焦/技能栏/宝器栏/宝箱/设置/结算时让位；
## - 层级取 UiLayers.HOVER_HINT（3620，与棋子/墙介绍框同区，低于技能栏/宝箱/toast/设置）。
## - 纯表现层：只读公开状态与本地化文本；无新命令 / 快照字段 / 隐藏信息。

const UiLayers := preload("res://scripts/ui/ui_layers.gd")
const DECOR := preload("res://scripts/ui/piece_info_decor.gd")
const ShopStyle := preload("res://scripts/shop/shop_style.gd")

const HIDE_DELAY := 0.08
const KIND_KEY := "ground_treasure.kind"
const KIND_FALLBACK := "中立地面宝器"
const ENH_LABEL_KEY := "ground_treasure.enhancements_label"
const ENH_LABEL_FALLBACK := "保留强化：%s"
const ENH_EMPTY_KEY := "ground_treasure.enhancements_empty"
const ENH_EMPTY_FALLBACK := "无"
const NOTE_KEY := "ground_treasure.note"
const NOTE_FALLBACK := "猴哥走到该格即可拾取，并继承保留的强化。"
const MARGIN := 10.0
const GAP := 10.0
const MAX_WIDTH := 440.0
const MIN_WIDTH := 260.0
const BASE_WIDTH := 340.0

var _font: Font
var _info: Dictionary = {}
var _layout: Dictionary = {}
var _shown := false
var _hide_timer := -1.0

func setup(font: Font) -> void:
	_font = font
	name = "GroundTreasureInfoTip"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	z_index = UiLayers.HOVER_HINT
	visible = false
	set_process(false)

static func _translated_or(key: String, fallback: String) -> String:
	var translated := str(TranslationServer.translate(key))
	if translated == "" or translated == key:
		return fallback
	return translated

static func kind_text() -> String:
	return _translated_or(KIND_KEY, KIND_FALLBACK)

static func note_text() -> String:
	return _translated_or(NOTE_KEY, NOTE_FALLBACK)

static func empty_enhancements_text() -> String:
	return _translated_or(ENH_EMPTY_KEY, ENH_EMPTY_FALLBACK)

static func localized_name(entry: Dictionary, fallback_id: String) -> String:
	var key := str(entry.get("name_key", ""))
	if key != "":
		var translated := str(TranslationServer.translate(key))
		if translated != "" and translated != key:
			return translated
	return fallback_id

static func localized_desc(entry: Dictionary) -> String:
	var key := str(entry.get("description_key", ""))
	if key == "":
		return ""
	var translated := str(TranslationServer.translate(key))
	return translated if translated != key else ""

## 强化列表模板（含 %s）：翻译缺失 / 返回 key / 缺占位时回退中文。
static func resolve_enhancements_label(template: String, names_text: String) -> String:
	var t := template
	if t == "" or t == ENH_LABEL_KEY or t.find("%s") < 0:
		t = ENH_LABEL_FALLBACK
	return t.replace("%s", names_text)

static func enhancements_text_for(names: Array) -> String:
	var parts: Array = []
	for value in names:
		var name := str(value).strip_edges()
		if name != "" and not parts.has(name):
			parts.append(name)
	var joined := ""
	for part in parts:
		if joined != "":
			joined += "、"
		joined += str(part)
	if joined == "":
		joined = empty_enhancements_text()
	return resolve_enhancements_label(str(TranslationServer.translate(ENH_LABEL_KEY)), joined)

## 纯文本数据组装（不建节点、不读规则；供悬停与单测）。
## entry: 公开 ground_treasures[] 条目 {treasure_id, enhancements}；
## treasure_data: data/treasures/<id>.json；enhancement_names: 已本地化的强化名称列表。
static func build_info(
	entry: Dictionary, treasure_data: Dictionary, enhancement_names: Array
) -> Dictionary:
	var treasure_id := str(entry.get("treasure_id", ""))
	var treasure: Dictionary = treasure_data if typeof(treasure_data) == TYPE_DICTIONARY else {}
	var names: Array = []
	if typeof(enhancement_names) == TYPE_ARRAY:
		for value in enhancement_names:
			var name := str(value).strip_edges()
			if name != "" and not names.has(name):
				names.append(name)
	return {
		"treasure_id": treasure_id,
		"title": localized_name(treasure, treasure_id),
		"kind": kind_text(),
		"desc": localized_desc(treasure),
		"enhancements": names,
		"enhancements_text": enhancements_text_for(names),
		"note": note_text(),
	}

## 纯几何：在宝器格朝画面中心一侧展开，放不下自动翻边并夹在屏幕安全边距内。
static func compute_layout(
	font: Font, info: Dictionary, anchor_global: Rect2, screen: Vector2, ui: float
) -> Dictionary:
	var s := clampf(ui, 0.72, 2.2)
	var margin := MARGIN * s
	var gap := GAP * s
	var max_w := maxf(MIN_WIDTH, screen.x - margin * 2.0)
	var width := clampf(BASE_WIDTH * s, MIN_WIDTH, minf(MAX_WIDTH, max_w))
	var metrics := _measure(font, info, width, s)
	var box: Vector2 = metrics["box"]
	var placement := _place(anchor_global, box, screen, margin, gap)
	placement["box"] = box
	placement["scale"] = s
	placement.merge(metrics, true)
	return placement

static func _text_height(font: Font, text: String, inner_w: float, size: int, s: float) -> float:
	if text == "":
		return 0.0
	var measured := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, inner_w, size).y
	return maxf(float(size) + 2.0 * s, measured)


## 面板内容高度与各行基线（纯测量）。
static func _measure(font: Font, info: Dictionary, width: float, s: float) -> Dictionary:
	var pad := 14.0 * s
	var inner_w := maxf(1.0, width - pad * 2.0)
	var title_size := maxi(14, int(round(19.0 * s)))
	var body_size := maxi(11, int(round(13.0 * s)))
	var meta_size := maxi(10, int(round(12.0 * s)))
	var desc := str(info.get("desc", ""))
	var desc_h := _text_height(font, desc, inner_w, body_size, s)
	var enh_text := str(info.get("enhancements_text", ""))
	var enh_h := _text_height(font, enh_text, inner_w, body_size, s)
	var note := str(info.get("note", ""))
	var note_h := _text_height(font, note, inner_w, meta_size, s)
	var title_y := pad + font.get_ascent(title_size)
	var divider_y := pad + float(title_size) + 8.0 * s
	var cursor := divider_y + 10.0 * s
	var desc_top := cursor
	if desc != "":
		cursor += desc_h + 6.0 * s
	var enh_top := cursor if enh_text != "" else 0.0
	if enh_text != "":
		cursor += enh_h + 6.0 * s
	var note_top := cursor if note != "" else 0.0
	if note != "":
		cursor += note_h
	return {
		"box": Vector2(width, cursor + pad),
		"pad": pad, "inner_w": inner_w,
		"title_size": title_size, "body_size": body_size, "meta_size": meta_size,
		"title_y": title_y, "divider_y": divider_y,
		"desc_top": desc_top, "desc_h": desc_h,
		"enh_top": enh_top, "enh_h": enh_h,
		"enhancements_text": enh_text,
		"note_top": note_top, "note_h": note_h, "note_text": note,
	}

## 框落点：优先放在宝器格朝画面中心一侧，放不下翻边并夹在屏幕边距内。
static func _place(
	anchor_global: Rect2, box: Vector2, screen: Vector2, margin: float, gap: float
) -> Dictionary:
	var center := anchor_global.get_center()
	var side := "right" if center.x <= screen.x * 0.5 else "left"
	var x := anchor_global.end.x + gap if side == "right" else anchor_global.position.x - gap - box.x
	if side == "right" and x + box.x > screen.x - margin:
		side = "left"
		x = anchor_global.position.x - gap - box.x
	elif side == "left" and x < margin:
		side = "right"
		x = anchor_global.end.x + gap
	x = clampf(x, margin, maxf(margin, screen.x - box.x - margin))
	var y := clampf(
		center.y - box.y * 0.5, margin, maxf(margin, screen.y - box.y - margin)
	)
	return {"rect": Rect2(Vector2(x, y), box), "side": side}

## info 来自 build_info；anchor_global 为宝器显示格位的全局矩形。
func show_info(info: Dictionary, anchor_global: Rect2, screen: Vector2, ui: float) -> void:
	if _font == null or info.is_empty():
		return
	_hide_timer = -1.0
	set_process(false)
	_info = info
	_layout = compute_layout(_font, info, anchor_global, screen, ui)
	var local_pos: Vector2 = Rect2(_layout["rect"]).position
	var parent_item := get_parent() as CanvasItem
	if parent_item != null:
		local_pos = parent_item.get_global_transform().affine_inverse() * local_pos
	_layout["rect"] = Rect2(local_pos, _layout["box"])
	position = local_pos
	size = _layout["box"]
	visible = true
	_shown = true
	queue_redraw()

func hide_info(delay := HIDE_DELAY) -> void:
	if not _shown:
		return
	if delay > 0.0:
		_hide_timer = delay
		set_process(true)
		return
	_hide_now()

func _hide_now() -> void:
	_hide_timer = -1.0
	_shown = false
	visible = false
	_info = {}
	_layout = {}
	set_process(false)
	queue_redraw()

func is_showing() -> bool:
	return _shown

func current_info() -> Dictionary:
	return _info

func current_layout() -> Dictionary:
	return _layout

func _process(delta: float) -> void:
	advance(delta)

## 逐帧推进（公开供测试/外部驱动）。
func advance(delta: float) -> void:
	if _hide_timer < 0.0:
		set_process(false)
		return
	_hide_timer -= delta
	if _hide_timer <= 0.0:
		_hide_now()

func _draw() -> void:
	if _font == null or _layout.is_empty():
		return
	var s := float(_layout.get("scale", 1.0))
	var box: Vector2 = _layout["box"]
	draw_style_box(DECOR.paper(s), Rect2(Vector2.ZERO, box))
	var pad := float(_layout.get("pad", 14.0 * s))
	var inner_w := float(_layout.get("inner_w", box.x - pad * 2.0))
	var title_size := int(_layout.get("title_size", 19))
	var body_size := int(_layout.get("body_size", 13))
	var meta_size := int(_layout.get("meta_size", 12))
	var title_y := float(_layout.get("title_y", pad + float(title_size)))
	draw_string(_font, Vector2(pad, title_y), str(_info.get("title", "")),
		HORIZONTAL_ALIGNMENT_LEFT, inner_w, title_size, ShopStyle.ink(0.92))
	var kind := str(_info.get("kind", ""))
	if kind != "":
		draw_string(_font, Vector2(pad, title_y), kind,
			HORIZONTAL_ALIGNMENT_RIGHT, inner_w, meta_size, ShopStyle.ink(0.55))
	var divider_y := float(_layout.get("divider_y", 0.0))
	draw_line(Vector2(pad, divider_y), Vector2(pad + inner_w, divider_y),
		Color(DECOR.GOLD.r, DECOR.GOLD.g, DECOR.GOLD.b, 0.55), maxf(1.0, 1.0 * s), true)
	var desc := str(_info.get("desc", ""))
	if desc != "":
		draw_multiline_string(_font, Vector2(
			pad, float(_layout.get("desc_top", 0.0)) + _font.get_ascent(body_size)),
			desc, HORIZONTAL_ALIGNMENT_LEFT, inner_w, body_size, -1, ShopStyle.ink(0.70))
	var enh_text := str(_layout.get("enhancements_text", ""))
	if enh_text != "":
		draw_multiline_string(_font, Vector2(
			pad, float(_layout.get("enh_top", 0.0)) + _font.get_ascent(body_size)),
			enh_text, HORIZONTAL_ALIGNMENT_LEFT, inner_w, body_size, -1, ShopStyle.ink(0.82))
	var note := str(_layout.get("note_text", ""))
	if note != "":
		draw_multiline_string(_font, Vector2(
			pad, float(_layout.get("note_top", 0.0)) + _font.get_ascent(meta_size)),
			note, HORIZONTAL_ALIGNMENT_LEFT, inner_w, meta_size, -1, ShopStyle.ink(0.56))
