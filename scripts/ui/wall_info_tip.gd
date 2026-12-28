extends Control

## 安检墙悬停介绍栏（用户硬性要求；纯被动本机提示层）：
## - 悬停棋盘墙任意一格（含敌方回合 / 非当前方 / 瞄准中）显示：
##   标题「安检墙」+ 归属（己方/敌方）、血量「当前 hp / max_hp」（受损红色强调）、
##   动态每格生命「每格 N 点生命」（按墙自身 max_hp / cells.size 计算：2★ 30 / 3★ 60）、
##   说明 wall.anjian.desc（含「只能被敌方普通攻击伤害 / 技能不能选墙 / 己方无法攻击」三句）；
## - 出现在墙朝画面中心一侧，不遮墙 HP 数字与棋子；180° 视角按显示格坐标自动贴合；
## - MOUSE_FILTER_IGNORE 不拦点击/瞄准/拖动；离开约 80ms 收起；拖拽/选点聚焦/宝箱/设置/结算时让位；
## - 层级取 UiLayers.HOVER_HINT（3620，与介绍框同区，低于技能栏/宝箱/toast/设置）。

const UiLayers := preload("res://scripts/ui/ui_layers.gd")
const DECOR := preload("res://scripts/ui/piece_info_decor.gd")
const ShopStyle := preload("res://scripts/shop/shop_style.gd")
const WallArt := preload("res://scripts/art/wall_art.gd")

const HIDE_DELAY := 0.08
const TITLE_KEY := "wall.anjian.name"
const DESC_KEY := "wall.anjian.desc"
const TITLE_FALLBACK := "安检墙"
const PER_CELL_KEY := "wall.anjian.per_cell"
const PER_CELL_FALLBACK := "每格 %d 点生命"
## 翻译缺失回退：与 spec §9.1.2 定稿一致（三句硬性说明 + 共用血池；每格血量改用动态行）。
const DESC_FALLBACK := "只能被敌方普通攻击伤害；技能不能选墙，己方无法攻击。阻挡对手移动；己方棋子可以穿过但不能停留。整面墙共用一个血池。"
const MARGIN := 10.0
const GAP := 10.0
const MAX_WIDTH := 420.0
const MIN_WIDTH := 240.0
const BASE_WIDTH := 320.0

var _font: Font
var _info: Dictionary = {}
var _layout: Dictionary = {}
var _shown := false
var _hide_timer := -1.0

func setup(font: Font) -> void:
	_font = font
	name = "WallInfoTip"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	z_index = UiLayers.HOVER_HINT
	visible = false
	set_process(false)

static func title_text() -> String:
	var translated := str(TranslationServer.translate(TITLE_KEY))
	if translated == "" or translated == TITLE_KEY:
		return TITLE_FALLBACK
	return translated

## 翻译缺失（空串 / 返回原始 key）时回退中文定稿，绝不丢三句硬性说明。
static func resolve_desc(translated: String) -> String:
	if translated == "" or translated == DESC_KEY:
		return DESC_FALLBACK
	return translated

static func desc_text() -> String:
	return resolve_desc(str(TranslationServer.translate(DESC_KEY)))

static func hp_text(hp: int, max_hp: int) -> String:
	return "%d / %d" % [maxi(0, hp), maxi(0, max_hp)]

## 归属标签：按棋盘视角（单机固定 player / 联机 local_side）显示己方 / 敌方。
static func owner_text(owner_side: String, view_side: String) -> String:
	if owner_side == "":
		return ""
	return "己方" if owner_side == view_side else "敌方"

## 归属文字颜色：敌方朱红（与红框一致），己方沿用原墨色。
static func owner_color(owner_label: String) -> Color:
	if owner_label == "敌方":
		return WallArt.FRAME_ENEMY
	return ShopStyle.ink(0.58)

## 动态每格生命文案：优先翻译 wall.anjian.per_cell（含 %d）；缺失/返回 key/缺占位时回退中文。
static func per_cell_text_for(per_cell: int, template := "") -> String:
	if per_cell <= 0:
		return ""
	var text_template := template
	if text_template == "":
		text_template = str(TranslationServer.translate(PER_CELL_KEY))
	if text_template == "" or text_template == PER_CELL_KEY or text_template.find("%d") < 0:
		text_template = PER_CELL_FALLBACK
	return text_template % per_cell

## 纯文本数据组装（不建节点、不读规则；供悬停与单测）。
## per_cell 由墙自身 max_hp / cells.size() 计算（受损后仍显示每格满值；无 cells 省略该行）。
static func build_info(wall_info: Dictionary, owner_label := "") -> Dictionary:
	var hp := maxi(0, int(wall_info.get("hp", 0)))
	var max_hp := maxi(0, int(wall_info.get("max_hp", 0)))
	var raw_cells = wall_info.get("cells", [])
	var cell_count := (raw_cells as Array).size() if typeof(raw_cells) == TYPE_ARRAY else 0
	var per_cell := int(floor(float(max_hp) / float(cell_count))) \
		if cell_count > 0 and max_hp > 0 else 0
	return {
		"wall_id": str(wall_info.get("wall_id", "")),
		"title": title_text(),
		"owner": owner_label,
		"owner_color": owner_color(owner_label),
		"hp": hp,
		"max_hp": max_hp,
		"hp_text": hp_text(hp, max_hp),
		"hurt": max_hp > 0 and hp < max_hp,
		"hp_color": WallArt.hp_color(hp, max_hp),
		"per_cell": per_cell,
		"per_cell_text": per_cell_text_for(per_cell),
		"desc": desc_text(),
	}

## 纯几何：在墙朝画面中心一侧展开，放不下自动翻边并夹在屏幕安全边距内。
static func compute_layout(
	font: Font, info: Dictionary, anchor_global: Rect2, screen: Vector2, ui: float
) -> Dictionary:
	var s := clampf(ui, 0.72, 2.2)
	var margin := MARGIN * s
	var gap := GAP * s
	var width := clampf(
		BASE_WIDTH * s, MIN_WIDTH,
		minf(MAX_WIDTH, maxf(MIN_WIDTH, screen.x - margin * 2.0))
	)
	var metrics := _measure(font, info, width, s)
	var box: Vector2 = metrics["box"]
	var placement := _place(anchor_global, box, screen, margin, gap)
	placement["box"] = box
	placement["scale"] = s
	placement.merge(metrics, true)
	return placement

## 面板内容高度与各行基线（纯测量）。
static func _measure(font: Font, info: Dictionary, width: float, s: float) -> Dictionary:
	var pad := 14.0 * s
	var inner_w := maxf(1.0, width - pad * 2.0)
	var title_size := maxi(14, int(round(19.0 * s)))
	var body_size := maxi(11, int(round(13.0 * s)))
	var meta_size := maxi(10, int(round(12.0 * s)))
	var desc := str(info.get("desc", ""))
	var desc_h := maxf(float(body_size) + 2.0 * s, font.get_multiline_string_size(
		desc, HORIZONTAL_ALIGNMENT_LEFT, inner_w, body_size
	).y)
	var title_y := pad + font.get_ascent(title_size)
	var hp_top := pad + float(title_size) + 4.0 * s
	var hp_y := hp_top + font.get_ascent(body_size)
	var cursor := hp_top + float(body_size) * 1.30
	var per_cell_text := str(info.get("per_cell_text", ""))
	var per_cell_y := 0.0
	if per_cell_text != "":
		per_cell_y = cursor + font.get_ascent(body_size)
		cursor += float(body_size) * 1.30
	var owner_y := 0.0
	if str(info.get("owner", "")) != "":
		owner_y = cursor + font.get_ascent(meta_size)
		cursor += float(meta_size) * 1.30 + 2.0 * s
	var desc_top := cursor + 8.0 * s
	return {
		"box": Vector2(width, desc_top + desc_h + pad),
		"pad": pad, "inner_w": inner_w,
		"title_size": title_size, "body_size": body_size, "meta_size": meta_size,
		"title_y": title_y, "hp_y": hp_y, "per_cell_y": per_cell_y,
		"per_cell_text": per_cell_text, "owner_y": owner_y,
		"divider_y": cursor, "desc_top": desc_top, "desc_h": desc_h,
	}

## 框落点：优先放在墙朝画面中心一侧，放不下翻边并夹在屏幕边距内。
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

## info 来自 build_info；anchor_global 为墙显示格位的全局包围盒。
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
	draw_string(
		_font, Vector2(pad, float(_layout.get("title_y", pad + title_size))),
		str(_info.get("title", "")), HORIZONTAL_ALIGNMENT_LEFT, inner_w, title_size,
		ShopStyle.ink(0.92)
	)
	var owner := str(_info.get("owner", ""))
	if owner != "":
		draw_string(
			_font, Vector2(pad, float(_layout.get("owner_y", 0.0))),
			owner, HORIZONTAL_ALIGNMENT_RIGHT, inner_w, meta_size,
			Color(_info.get("owner_color", ShopStyle.ink(0.58)))
		)
	draw_string(
		_font, Vector2(pad, float(_layout.get("hp_y", 0.0))),
		str(_info.get("hp_text", "")), HORIZONTAL_ALIGNMENT_LEFT, inner_w, body_size,
		Color(_info.get("hp_color", WallArt.HP_FULL))
	)
	var per_cell_text := str(_layout.get("per_cell_text", ""))
	if per_cell_text != "":
		draw_string(
			_font, Vector2(pad, float(_layout.get("per_cell_y", 0.0))),
			per_cell_text, HORIZONTAL_ALIGNMENT_LEFT, inner_w, body_size,
			ShopStyle.ink(0.64)
		)
	var divider_y := float(_layout.get("divider_y", 0.0))
	draw_line(
		Vector2(pad, divider_y), Vector2(pad + inner_w, divider_y),
		Color(DECOR.GOLD.r, DECOR.GOLD.g, DECOR.GOLD.b, 0.55),
		maxf(1.0, 1.0 * s), true
	)
	var desc := str(_info.get("desc", ""))
	if desc != "":
		draw_multiline_string(
			_font, Vector2(pad, float(_layout.get("desc_top", 0.0)) + _font.get_ascent(body_size)),
			desc, HORIZONTAL_ALIGNMENT_LEFT, inner_w, body_size, -1,
			ShopStyle.ink(0.66)
		)
