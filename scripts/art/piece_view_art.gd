extends RefCounted

## 棋子视图的完整绘制入口：令牌或商店宽卡 + 生命/攻击徽记 + 受击/增益反馈。
## 由 piece_view.gd 的 _draw() 调用；具体图形在 piece_art.gd。

const ART := preload("res://scripts/art/piece_art.gd")
const HP_BADGE := preload("res://scripts/art/hp_badge.gd")
const ATK_BADGE := preload("res://scripts/art/atk_badge.gd")
const HIT_FEEDBACK := preload("res://scripts/art/hit_feedback.gd")
const BUFF_FEEDBACK := preload("res://scripts/art/buff_feedback.gd")
const KEYWORD_STAMPS := preload("res://scripts/art/keyword_stamps.gd")
const STATUS_SEAL_VIEW := preload("res://scripts/art/status_seal_view.gd")
const SHENWAI_ART := preload("res://scripts/art/shenwai_art.gd")

static var _badge_font_resource: SystemFont


## 完整绘制（普通 / 未定身路径）：底图含关键词印章 → 受击/增益 → HP/ATK → 变身印。
## 顺序与拆分前完全一致。
static func draw(view: Control, banner: bool) -> void:
	draw_base(view, banner, true)
	draw_foreground(view, banner)


## 底图层：商店宽卡或棋盘令牌。draw_keywords=false 时把关键词印章留到前景层
## （定身黄框要在令牌底图之上、印章/徽记之下）。
static func draw_base(view: Control, banner: bool, draw_keywords := true) -> void:
	if view.piece.is_empty() or view.size.x < 2.0 or view.size.y < 2.0:
		return
	var rect := Rect2(Vector2.ZERO, view.size)
	if banner:
		ART.draw_shop_banner(
			view, rect, view.piece, view.faction_color, 1.0,
			view.banner_mirrored, view.banner_text_band
		)
	else:
		ART.draw_board_token(view, rect, view.piece, view.faction_color, {
			"active": view.active or view.highlighted,
			"sick": view.sick,
			"first_strike": view.first_strike_ready,
			"ghost": view.ghost,
			"enemy": view.enemy,
			"star": view.star,
			"stealth": view.stealth,
			"keywords": view.keywords,
			"draw_keywords": draw_keywords,
			"show_rarity": view.show_rarity,
			"font": badge_font(),
			"anim_time": view._anim_time,
			"art_visible": view.token_art_visible,
			"coin_flip_morph": view.coin_flip_morph_opts(),
		})


## 状态印章容器（定「定」/ 金刚不坏「金」）：黄框之上、关键词菱形之下。
## 只在令牌模式绘制；英雄与商店宽卡不画。
static func draw_status_seals(view: Control) -> void:
	if view.piece.is_empty() or view.size.x < 2.0 or view.size.y < 2.0:
		return
	var keys: Array = STATUS_SEAL_VIEW.resolved_keys(
		view.immobilized or view._immobilize_clear_left > 0.0,
		view.jingang,
		view.status_seal_order
	)
	if keys.is_empty():
		return
	STATUS_SEAL_VIEW.draw(
		view, view.size, keys, badge_font(), view.immobilize_fade,
		view.jingang_flash_progress()
	)


## 关键词印章单独绘制：定身状态下放在黄框之上，保证菱形朱印与汉字可读。
static func draw_keywords(view: Control) -> void:
	if view.piece.is_empty() or view.size.x < 2.0 or view.size.y < 2.0:
		return
	var rect := Rect2(Vector2.ZERO, view.size)
	var s := minf(rect.size.x, rect.size.y)
	var pal: Dictionary = ART.palette(view.piece, view.faction_color)
	KEYWORD_STAMPS.draw(view, rect, s, view.keywords, pal, view.sick)


## 前景层：受击/增益反馈 → HP/ATK 徽记 → 七十二变朱印，均压在定身黄框之上。
static func draw_foreground(view: Control, banner: bool) -> void:
	if view.piece.is_empty() or view.size.x < 2.0 or view.size.y < 2.0:
		return
	var rect := Rect2(Vector2.ZERO, view.size)
	if not banner:
		HIT_FEEDBACK.draw(view, view.size, view.hit_flash, view._hit_intensity)
		if view._buff_time >= 0.0:
			BUFF_FEEDBACK.draw(view, view.size, view._buff_time, view._buff_intensity)
	if not banner and view.badges_visible:
		HP_BADGE.draw(view, view.size, view.hp, view.max_hp, badge_font(), view.base_hp)
		if view.atk_known:
			ATK_BADGE.draw(view, view.size, view.atk, badge_font(), view.base_atk)
	if not banner and view.transform:
		_draw_transform_seal(view, rect, view.transform_turns, badge_font())
	# 身外化身分身：右上朱印「分」+ 淡墨描边，压在最上层；不进状态印章容器。
	if not banner and view.shenwai:
		SHENWAI_ART.draw_token_seal(view, rect, badge_font())


## 七十二变朱印：左上角朱砂小印「变 N」+ 淡金描边，压在最上层保持可读。
static func _draw_transform_seal(
	canvas: Control, rect: Rect2, turns: int, font: Font
) -> void:
	var s := minf(rect.size.x, rect.size.y)
	if s < 6.0:
		return
	var pad := s * 0.075
	var h := maxf(12.0, s * 0.235)
	var w := maxf(20.0, s * 0.30)
	var seal := Rect2(rect.position + Vector2(pad, pad), Vector2(w, h))
	canvas.draw_style_box(_seal_box(s), seal)
	var text := "变 %d" % maxi(1, turns)
	var fs := maxi(8, int(round(s * 0.145)))
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var baseline := seal.position.y + seal.size.y * 0.5 \
		+ (font.get_ascent(fs) - font.get_descent(fs)) * 0.5
	canvas.draw_string(
		font,
		Vector2(seal.position.x + (seal.size.x - tw) * 0.5, baseline),
		text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("#f0e4c8")
	)


static func _seal_box(s: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color("#a64230")
	box.border_color = Color("#d9a441")
	box.border_width_left = maxi(1, int(round(s * 0.012)))
	box.border_width_top = maxi(1, int(round(s * 0.012)))
	box.border_width_right = maxi(1, int(round(s * 0.012)))
	box.border_width_bottom = maxi(1, int(round(s * 0.012)))
	var r := maxi(2, int(round(s * 0.035)))
	box.corner_radius_top_left = r
	box.corner_radius_top_right = r
	box.corner_radius_bottom_left = r
	box.corner_radius_bottom_right = r
	return box


## 生命/攻击徽记共用的字体（懒加载缓存）。
static func badge_font() -> SystemFont:
	if _badge_font_resource == null:
		_badge_font_resource = HP_BADGE.make_font()
	return _badge_font_resource
