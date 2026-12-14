extends RefCounted

## 棋子视图的完整绘制入口：令牌或商店宽卡 + 生命/攻击徽记 + 受击/增益反馈。
## 由 piece_view.gd 的 _draw() 调用；具体图形在 piece_art.gd。

const ART := preload("res://scripts/art/piece_art.gd")
const HP_BADGE := preload("res://scripts/art/hp_badge.gd")
const ATK_BADGE := preload("res://scripts/art/atk_badge.gd")
const HIT_FEEDBACK := preload("res://scripts/art/hit_feedback.gd")
const BUFF_FEEDBACK := preload("res://scripts/art/buff_feedback.gd")

static var _badge_font_resource: SystemFont


## banner 为 true 时画商店宽卡；只读 view 的显示字段，不改状态。
static func draw(view: Control, banner: bool) -> void:
	if view.piece.is_empty() or view.size.x < 2.0 or view.size.y < 2.0:
		return
	var rect := Rect2(Vector2.ZERO, view.size)
	if banner:
		ART.draw_shop_banner(view, rect, view.piece, view.faction_color, 1.0)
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
			"font": badge_font(),
			"anim_time": view._anim_time,
		})
		HIT_FEEDBACK.draw(view, view.size, view.hit_flash, view._hit_intensity)
		if view._buff_time >= 0.0:
			BUFF_FEEDBACK.draw(view, view.size, view._buff_time, view._buff_intensity)
	if not banner and view.badges_visible:
		HP_BADGE.draw(view, view.size, view.hp, view.max_hp, badge_font(), view.base_hp)
		if view.atk_known:
			ATK_BADGE.draw(view, view.size, view.atk, badge_font(), view.base_atk)


## 生命/攻击徽记共用的字体（懒加载缓存）。
static func badge_font() -> SystemFont:
	if _badge_font_resource == null:
		_badge_font_resource = HP_BADGE.make_font()
	return _badge_font_resource
