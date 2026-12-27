extends TestCase

## 商店宽卡整卡背景（shop_bg.png）文字区自适应宣纸渐隐（2026-12-27，纯几何/表现测试）：
## 参数/颜色常量、渐入/文字带/渐出位移、圆角裁剪、镜像、无背景图不画、货位实测文字带
## （短/长/空文字、多 ui、镜像格、宝箱候选卡）。不涉及规则，也不依赖完整场景树。

const PieceArt := preload("res://scripts/art/piece_art.gd")
const PieceArtAssets := preload("res://scripts/art/piece_art_assets.gd")
const ART_CLIP := preload("res://scripts/art/piece_art_clip.gd")
const Scrim := preload("res://scripts/art/piece_art_shop_scrim.gd")
const ShopSlot := preload("res://scripts/shop/shop_slot_view.gd")
const ShopStyle := preload("res://scripts/shop/shop_style.gd")
const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")

const CARD_H := 83.0
const CARD_SIZE := Vector2(330.74, 83.0)


func _luan_piece() -> Dictionary:
	return {"id": "luan_shen", "faction": "juan_wang", "rarity": 3}


func _monkey_piece() -> Dictionary:
	return {"id": "monkey_king", "faction": "zoo", "rarity": 1}


func _contour_u(h: float) -> float:
	var metrics: Dictionary = PieceArt.shop_banner_metrics(h)
	return (metrics["center"] as Vector2).x + float(metrics["crescent_radius"])


func _make_slot(
	index: int,
	mirrored: bool,
	rect_size: Vector2,
	ui: float,
	piece: Dictionary,
	display_name: String,
	subtitle: String
):
	var slot = ShopSlot.new()
	slot.setup(index, LobbyTheme.make_fang_song_font())
	slot.set_banner_mirror(mirrored)
	slot.set_piece_full(display_name, subtitle, "3 金", "货", piece, Color("#3f493f"))
	slot.layout_for(rect_size, ui)
	return slot


func test_scrim_constants_color_and_fallback_sync() -> void:
	assert_almost_eq(Scrim.MAX_ALPHA, 0.88, 0.0001, "scrim max alpha is 0.88")
	assert_almost_eq(Scrim.RAMP_IN, 0.50, 0.0001, "ramp-in band is 0.50h")
	assert_almost_eq(Scrim.FADE_OUT, 0.35, 0.0001, "fade-out band is 0.35h")
	assert_almost_eq(Scrim.BAND_PAD, 0.10, 0.0001, "text band padding is 0.10h")
	var color: Color = Scrim.scrim_color()
	assert_true(color.is_equal_approx(ShopStyle.PANEL_BG), "scrim color uses ShopStyle.PANEL_BG")
	assert_ge(color.a, 0.999, "base color opaque; per-vertex alpha carries the fade")
	assert_almost_eq(
		Scrim.TEXT_X_FALLBACK,
		PieceArt.SHOP_TEXT_X,
		0.0001,
		"fallback text column stays in sync with banner metrics"
	)
	assert_almost_eq(
		Scrim.TEXT_X_FALLBACK,
		ShopSlot.TEXT_X_RATIO,
		0.0001,
		"fallback text column stays in sync with shop slot"
	)


func test_scrim_profile_normal_mirror_and_wide_gap() -> void:
	var rect := Rect2(Vector2.ZERO, CARD_SIZE)
	var h := CARD_H
	var contour := _contour_u(h)
	assert_almost_eq(contour / h, 1.498, 0.01, "contour outer edge sits at 1.498h")
	var pad := h * Scrim.BAND_PAD
	var text_x := h * ShopSlot.TEXT_X_RATIO
	var band := Vector2(text_x - pad, text_x + 60.0 + pad)
	var prof: Dictionary = Scrim.profile(rect, contour, band, false)
	assert_almost_eq(float(prof["u_ramp_end"]), band.x, 0.01, "ramp reaches max alpha at text band left")
	assert_almost_eq(float(prof["ramp_in"]), Scrim.RAMP_IN * h, 0.001, "ramp keeps full 0.50h next to the medallion")
	assert_almost_eq(
		float(prof["u_ramp_start"]),
		band.x - Scrim.RAMP_IN * h,
		0.001,
		"ramp starts 0.50h before text band (hidden behind medallion)"
	)
	assert_lt(float(prof["u_ramp_start"]), contour, "ramp start hides behind medallion while text stays fully covered")
	assert_almost_eq(float(prof["u_band_start"]), band.x, 0.001, "band start matches measured text band")
	assert_almost_eq(float(prof["u_band_end"]), band.y, 0.001, "band end matches measured text band")
	assert_almost_eq(float(prof["fade_out"]), Scrim.FADE_OUT * h, 0.001, "fade-out is 0.35h")
	assert_almost_eq(
		float(prof["u_fade_end"]),
		band.y + Scrim.FADE_OUT * h,
		0.001,
		"fade ends 0.35h after text band"
	)
	var rs := float(prof["u_ramp_start"])
	var re := float(prof["u_ramp_end"])
	assert_almost_eq(Scrim.alpha_u(rs, prof), 0.0, 0.0001, "alpha 0 at ramp start")
	assert_almost_eq(Scrim.alpha_u((rs + re) * 0.5, prof), 0.44, 0.001, "ramp midpoint is half of max alpha")
	assert_almost_eq(Scrim.alpha_u(band.x, prof), 0.88, 0.0001, "alpha 0.88 at band start")
	assert_almost_eq(Scrim.alpha_u((band.x + band.y) * 0.5, prof), 0.88, 0.0001, "alpha 0.88 inside text band")
	assert_almost_eq(Scrim.alpha_u(band.y, prof), 0.88, 0.0001, "alpha 0.88 at band end")
	assert_almost_eq(
		Scrim.alpha_u(band.y + Scrim.FADE_OUT * h * 0.5, prof),
		0.44,
		0.001,
		"fade midpoint is half of max alpha"
	)
	assert_almost_eq(Scrim.alpha_u(band.y + Scrim.FADE_OUT * h, prof), 0.0, 0.0001, "alpha 0 at fade end")
	assert_almost_eq(
		Scrim.alpha_u(band.y + Scrim.FADE_OUT * h + 5.0, prof),
		0.0,
		0.0001,
		"alpha 0 past fade end"
	)
	assert_almost_eq(
		Scrim.alpha_at_x(0.82 * h, rect.size.x, prof, false),
		0.0,
		0.0001,
		"medallion center alpha 0"
	)

	# 镜像格：文字带换算到同一 u 区间，落在卡片左侧文字处；圆牌中心仍 alpha 0。
	var mirrored_band := Vector2(
		rect.size.x - text_x - 60.0 - pad,
		rect.size.x - text_x + pad
	)
	var mprof: Dictionary = Scrim.profile(rect, contour, mirrored_band, true)
	assert_almost_eq(float(mprof["u_band_start"]), text_x - pad, 0.001, "mirrored band maps to same u start")
	assert_almost_eq(float(mprof["u_band_end"]), text_x + 60.0 + pad, 0.001, "mirrored band maps to same u end")
	assert_almost_eq(
		Scrim.alpha_at_x(rect.size.x - text_x - 10.0, rect.size.x, mprof, true),
		0.88,
		0.0001,
		"mirrored text area covered at max alpha"
	)
	assert_almost_eq(
		Scrim.alpha_at_x(rect.size.x - 0.82 * h, rect.size.x, mprof, true),
		0.0,
		0.0001,
		"mirrored medallion center alpha 0"
	)

	# 宽间隔兜底布局：文字带离圆牌足够远时，渐入带完整 0.50h、从轮廓外缘 alpha 0 起。
	var far_band := Vector2(contour + 0.8 * h, contour + 1.2 * h)
	var fprof: Dictionary = Scrim.profile(rect, contour, far_band, false)
	assert_almost_eq(float(fprof["u_ramp_start"]), contour, 0.001, "wide gap ramp starts at contour outer edge")
	assert_almost_eq(float(fprof["ramp_in"]), Scrim.RAMP_IN * h, 0.001, "wide gap keeps full 0.50h ramp")
	assert_almost_eq(Scrim.alpha_u(contour, fprof), 0.0, 0.0001, "wide gap alpha 0 at contour edge")
	assert_almost_eq(
		Scrim.alpha_u(contour + Scrim.RAMP_IN * h, fprof),
		0.88,
		0.0001,
		"wide gap reaches max alpha after 0.50h"
	)


func test_scrim_polygons_cover_text_side_and_clip_to_card_corners() -> void:
	var rect := Rect2(Vector2(20.0, 30.0), CARD_SIZE)
	var h := CARD_H
	var radius := float(maxi(2, int(h * 0.16)))
	var band := Vector2(h * 1.53, h * 2.35)
	var prof: Dictionary = Scrim.profile(rect, _contour_u(h), band, false)
	var polys: Array = Scrim.scrim_polygons(rect, radius, prof, false)
	assert_eq(polys.size(), 3, "scrim splits into ramp / plateau / fade strips")
	var clip := ART_CLIP.rounded_rect_points(rect, radius, 6)
	var max_alpha_seen := 0.0
	var min_alpha_seen := 1.0
	var base_color: Color = Scrim.scrim_color()
	for raw in polys:
		var poly: Dictionary = raw
		var pts: PackedVector2Array = poly["points"]
		var cols: PackedColorArray = poly["colors"]
		assert_eq(cols.size(), pts.size(), "color per polygon vertex")
		assert_ge(pts.size(), 3, "polygon has area")
		var has_top := false
		var has_bottom := false
		for i in pts.size():
			var p := pts[i]
			assert_ge(p.x, rect.position.x - 0.05, "scrim stays inside card left edge")
			assert_le(p.x, rect.end.x + 0.05, "scrim stays inside card right edge")
			assert_ge(p.y, rect.position.y - 0.05, "scrim stays inside card top edge")
			assert_le(p.y, rect.end.y + 0.05, "scrim stays inside card bottom edge")
			assert_true(
				_point_in_polygon(p, clip) or _distance_to_polygon(p, clip) <= 0.05,
				"scrim clipped to rounded card shape"
			)
			if absf(p.y - rect.position.y) <= 0.05:
				has_top = true
			if absf(p.y - rect.end.y) <= 0.05:
				has_bottom = true
			var c := cols[i]
			assert_almost_eq(c.r, base_color.r, 0.0001, "vertex red uses panel bg")
			assert_almost_eq(c.g, base_color.g, 0.0001, "vertex green uses panel bg")
			assert_almost_eq(c.b, base_color.b, 0.0001, "vertex blue uses panel bg")
			assert_le(c.a, Scrim.MAX_ALPHA + 0.0001, "vertex alpha never exceeds 0.88")
			max_alpha_seen = maxf(max_alpha_seen, c.a)
			min_alpha_seen = minf(min_alpha_seen, c.a)
		assert_true(has_top and has_bottom, "every strip spans full card height")
	assert_almost_eq(max_alpha_seen, Scrim.MAX_ALPHA, 0.0001, "scrim reaches 0.88 over the text band")
	assert_almost_eq(min_alpha_seen, 0.0, 0.0001, "ramp/fade vertices reach alpha 0")
	assert_false(
		_inside_any_scrim(rect.position + Vector2(0.5, 0.5), polys),
		"rounded corner is clipped out of the scrim"
	)
	assert_true(
		_inside_any_scrim(rect.position + Vector2(band.x + 4.0, h * 0.5), polys),
		"text area is covered by the scrim polygon"
	)
	assert_true(
		_inside_any_scrim(rect.position + Vector2((band.x + band.y) * 0.5, h * 0.5), polys),
		"text band middle is covered"
	)
	assert_false(
		_inside_any_scrim(rect.position + Vector2(band.y + Scrim.FADE_OUT * h + 2.0, h * 0.5), polys),
		"area beyond fade-out stays uncovered"
	)
	assert_false(
		_inside_any_scrim(rect.position + Vector2(0.82 * h, h * 0.5), polys),
		"medallion center is not covered"
	)


func test_scrim_polygons_mirror_to_left_text_side() -> void:
	var rect := Rect2(Vector2.ZERO, CARD_SIZE)
	var h := CARD_H
	var radius := float(maxi(2, int(h * 0.16)))
	var contour := _contour_u(h)
	var pad := h * Scrim.BAND_PAD
	var occ := 60.0
	var normal_band := Vector2(h * ShopSlot.TEXT_X_RATIO - pad, h * ShopSlot.TEXT_X_RATIO + occ + pad)
	var mirror_band := Vector2(
		CARD_SIZE.x - h * ShopSlot.TEXT_X_RATIO - occ - pad,
		CARD_SIZE.x - h * ShopSlot.TEXT_X_RATIO + pad
	)
	var nprof: Dictionary = Scrim.profile(rect, contour, normal_band, false)
	var mprof: Dictionary = Scrim.profile(rect, contour, mirror_band, true)
	var npolys: Array = Scrim.scrim_polygons(rect, radius, nprof, false)
	var mpolys: Array = Scrim.scrim_polygons(rect, radius, mprof, true)
	assert_eq(npolys.size(), mpolys.size(), "mirror keeps same strip count")
	var normal_points := _collect_points(npolys)
	var mirror_points := _collect_points(mpolys)
	for raw in npolys:
		for p in (raw["points"] as PackedVector2Array):
			var reflected := Vector2(rect.size.x - (p as Vector2).x, (p as Vector2).y)
			assert_le(_min_point_distance(reflected, mirror_points), 0.05, "mirrored scrim matches reflection")
	for raw in mpolys:
		for p in (raw["points"] as PackedVector2Array):
			var reflected := Vector2(rect.size.x - (p as Vector2).x, (p as Vector2).y)
			assert_le(_min_point_distance(reflected, normal_points), 0.05, "normal scrim has mirrored counterpart")
	var mirrored_text_center := CARD_SIZE.x - h * ShopSlot.TEXT_X_RATIO - occ * 0.5
	assert_true(
		_inside_any_scrim(Vector2(mirrored_text_center, h * 0.5), mpolys),
		"mirrored scrim covers left-side text area"
	)
	assert_almost_eq(
		Scrim.alpha_at_x(mirrored_text_center, CARD_SIZE.x, mprof, true),
		Scrim.MAX_ALPHA,
		0.0001,
		"mirrored text is covered at max alpha"
	)
	assert_false(
		_inside_any_scrim(Vector2(CARD_SIZE.x - 0.82 * h, h * 0.5), mpolys),
		"mirrored medallion center is not covered"
	)
	assert_false(
		_inside_any_scrim(Vector2(4.0, h * 0.5), mpolys),
		"mirrored scrim fades out before the card right edge"
	)


func test_scrim_profile_requires_shop_bg_texture() -> void:
	var rect := Rect2(Vector2.ZERO, CARD_SIZE)
	var band := Vector2(130.0, 210.0)
	var fake := {"id": "no_such_piece_xyz", "faction": "none", "rarity": 1}
	assert_true(PieceArtAssets.shop_bg_texture(fake) == null, "fake piece has no shop_bg texture")
	assert_true(PieceArt.shop_scrim_profile(rect, fake, false, band).is_empty(), "no shop_bg -> no scrim")
	assert_true(PieceArt.shop_scrim_profile(rect, {}, false, band).is_empty(), "empty piece -> no scrim")
	assert_true(PieceArtAssets.shop_bg_texture(_luan_piece()) != null, "luan_shen has shop_bg.png")
	assert_false(PieceArt.shop_scrim_profile(rect, _luan_piece(), false, band).is_empty(), "luan_shen gets a scrim")
	var monkey := _monkey_piece()
	assert_true(PieceArtAssets.shop_bg_texture(monkey) != null, "monkey_king has shop_bg.png")
	assert_false(PieceArt.shop_scrim_profile(rect, monkey, false, band).is_empty(), "monkey gets a scrim")
	# 旧调用不传文字带：不崩、走文字列常量兜底区。
	var legacy: Dictionary = PieceArt.shop_scrim_profile(rect, monkey)
	assert_false(legacy.is_empty(), "legacy call without text band builds fallback profile")
	var fb_band := Scrim.band_u(rect, Vector2(-1.0, -1.0), false)
	assert_almost_eq(
		fb_band.x,
		CARD_H * (PieceArt.SHOP_TEXT_X - Scrim.BAND_PAD),
		0.01,
		"fallback band starts at text column minus 0.10h"
	)
	assert_gt(fb_band.y, fb_band.x, "fallback band has positive width")
	var legacy_up: Dictionary = PieceArt.shop_scrim_profile(Rect2(Vector2.ZERO, CARD_SIZE), monkey)
	assert_false(legacy_up.is_empty(), "legacy mirror call also builds a fallback profile")


func test_shop_slot_passes_measured_text_band_to_art() -> void:
	var slot = _make_slot(0, false, CARD_SIZE, 1.0, _luan_piece(), "卵 神", "稀有度 三 · 1 星")
	var h := CARD_H
	var pad := h * Scrim.BAND_PAD
	var text_x := h * ShopSlot.TEXT_X_RATIO
	var text_w := CARD_SIZE.x - text_x - ShopSlot.TEXT_RIGHT_PAD
	var name_fs := int(slot._name_label.get_theme_font_size("font_size"))
	var sub_fs := int(slot._sub_label.get_theme_font_size("font_size"))
	var name_w: float = slot._bold_font.get_string_size(
		"卵 神", HORIZONTAL_ALIGNMENT_LEFT, -1, name_fs
	).x
	var sub_w: float = slot._bold_font.get_string_size(
		"稀有度 三 · 1 星", HORIZONTAL_ALIGNMENT_LEFT, -1, sub_fs
	).x
	var occ := minf(maxf(name_w, sub_w), text_w)
	var band: Vector2 = slot._art.banner_text_band
	assert_almost_eq(band.x, text_x - pad, 0.01, "band left = text column - 0.10h pad")
	assert_almost_eq(band.y, text_x + occ + pad, 0.01, "band right = measured text width + 0.10h pad")
	assert_true(band.x < band.y, "band has positive width")
	var prof: Dictionary = PieceArt.shop_scrim_profile(
		Rect2(Vector2.ZERO, CARD_SIZE), _luan_piece(), false, band
	)
	assert_false(prof.is_empty(), "luan_shen slot draws scrim")
	assert_almost_eq(
		Scrim.alpha_u(float(prof["u_band_end"]), prof),
		Scrim.MAX_ALPHA,
		0.0001,
		"text band end stays at max alpha"
	)
	assert_lt(
		float(prof["u_fade_end"]),
		text_x + text_w - 1.0,
		"adaptive fade ends before the old full text box right edge"
	)

	# 换长文字（刷新/换棋子）文字带随实测宽度扩展；换回短文字收回，queue_redraw 由 band 变化触发。
	slot.set_piece_full(
		"墨 渊 龙 将 墨 渊 龙 将", "稀有度 五 · 1 星", "3 金", "货", _luan_piece(), Color("#3f493f")
	)
	var long_band: Vector2 = slot._art.banner_text_band
	assert_gt(long_band.y, band.y + 1.0, "longer clipped text pushes band right")
	var long_prof: Dictionary = PieceArt.shop_scrim_profile(
		Rect2(Vector2.ZERO, CARD_SIZE), _luan_piece(), false, long_band
	)
	assert_gt(
		float(long_prof["u_fade_end"]),
		float(prof["u_fade_end"]),
		"fade-out follows the wider measured band"
	)
	slot.set_piece_full("卵 神", "稀有度 三 · 1 星", "3 金", "货", _luan_piece(), Color("#3f493f"))
	assert_true(slot._art.banner_text_band.is_equal_approx(band), "short text restores the original band")
	slot.free()


func test_shop_slot_empty_text_band_is_padded_around_anchor() -> void:
	# 有棋子（宽卡生效）但名称/副题都为空：文字占位宽 0，文字带退化为锚点两侧各 0.10h。
	var slot = _make_slot(0, false, CARD_SIZE, 1.0, _luan_piece(), "", "")
	var h := CARD_H
	var pad := h * Scrim.BAND_PAD
	var text_x := h * ShopSlot.TEXT_X_RATIO
	var band: Vector2 = slot._art.banner_text_band
	assert_almost_eq(band.x, text_x - pad, 0.01, "empty text band pins to text box left - pad")
	assert_almost_eq(band.y, text_x + pad, 0.01, "empty text band ends at text box left + pad")
	assert_almost_eq(band.y - band.x, 2.0 * pad, 0.01, "empty text band is exactly 2*0.10h")
	slot.free()


func test_shop_slot_mirrored_band_sits_on_left_text() -> void:
	var slot = _make_slot(1, true, CARD_SIZE, 1.0, _luan_piece(), "卵 神", "稀有度 三 · 1 星")
	var h := CARD_H
	var pad := h * Scrim.BAND_PAD
	var text_right := CARD_SIZE.x - h * ShopSlot.TEXT_X_RATIO
	var box_w := CARD_SIZE.x - h * ShopSlot.TEXT_X_RATIO - ShopSlot.TEXT_RIGHT_PAD
	var name_fs := int(slot._name_label.get_theme_font_size("font_size"))
	var sub_fs := int(slot._sub_label.get_theme_font_size("font_size"))
	var name_w: float = slot._bold_font.get_string_size(
		"卵 神", HORIZONTAL_ALIGNMENT_LEFT, -1, name_fs
	).x
	var sub_w: float = slot._bold_font.get_string_size(
		"稀有度 三 · 1 星", HORIZONTAL_ALIGNMENT_LEFT, -1, sub_fs
	).x
	var occ := minf(maxf(name_w, sub_w), box_w)
	var band: Vector2 = slot._art.banner_text_band
	assert_almost_eq(band.y, text_right + pad, 0.01, "mirrored band hugs text right edge + pad")
	assert_almost_eq(band.x, text_right - occ - pad, 0.01, "mirrored band starts at measured text left - pad")
	assert_true(slot._art.banner_mirrored, "mirrored slot propagates to art")
	var prof: Dictionary = PieceArt.shop_scrim_profile(
		Rect2(Vector2.ZERO, CARD_SIZE), _luan_piece(), true, band
	)
	assert_almost_eq(
		Scrim.alpha_at_x(text_right - occ * 0.5, CARD_SIZE.x, prof, true),
		Scrim.MAX_ALPHA,
		0.0001,
		"mirrored text centre covered at max alpha"
	)
	assert_almost_eq(
		Scrim.alpha_at_x(CARD_SIZE.x - 0.82 * h, CARD_SIZE.x, prof, true),
		0.0,
		0.0001,
		"mirrored medallion center alpha 0"
	)
	slot.free()


func test_scrim_band_scales_across_ui_sizes() -> void:
	var cases := [
		{"size": Vector2(254.976, 63.744), "ui": 0.768},
		{"size": CARD_SIZE, "ui": 1.0},
		{"size": Vector2(332.0 * 1.6, CARD_H * 1.6), "ui": 1.6},
		{"size": Vector2(332.0 * 2.2, CARD_H * 2.2), "ui": 2.2},
	]
	for cfg in cases:
		var rect_size: Vector2 = cfg["size"]
		var ui: float = cfg["ui"]
		var slot = _make_slot(0, false, rect_size, ui, _luan_piece(), "卵 神", "稀有度 三 · 1 星")
		var h := rect_size.y
		var pad := h * Scrim.BAND_PAD
		var text_x := h * ShopSlot.TEXT_X_RATIO
		var band: Vector2 = slot._art.banner_text_band
		assert_almost_eq(band.x, text_x - pad, 0.01, "band left follows h at ui=%s" % str(ui))
		assert_true(band.y > band.x, "band positive at ui=%s" % str(ui))
		assert_le(band.y, rect_size.x, "band stays inside card at ui=%s" % str(ui))
		var rect := Rect2(Vector2.ZERO, rect_size)
		var prof: Dictionary = PieceArt.shop_scrim_profile(rect, _luan_piece(), false, band)
		assert_false(prof.is_empty(), "profile exists at ui=%s" % str(ui))
		assert_almost_eq(float(prof["ramp_in"]), Scrim.RAMP_IN * h, 0.01, "ramp scales with h at ui=%s" % str(ui))
		assert_almost_eq(float(prof["fade_out"]), Scrim.FADE_OUT * h, 0.01, "fade scales with h at ui=%s" % str(ui))
		var radius := float(maxi(2, int(h * 0.16)))
		var polys: Array = Scrim.scrim_polygons(rect, radius, prof, false)
		assert_ge(polys.size(), 2, "strips exist at ui=%s" % str(ui))
		for raw in polys:
			for p in (raw["points"] as PackedVector2Array):
				assert_ge((p as Vector2).x, -0.05, "scrim inside left edge at ui=%s" % str(ui))
				assert_le((p as Vector2).x, rect_size.x + 0.05, "scrim inside right edge at ui=%s" % str(ui))
				assert_ge((p as Vector2).y, -0.05, "scrim inside top edge at ui=%s" % str(ui))
				assert_le((p as Vector2).y, rect_size.y + 0.05, "scrim inside bottom edge at ui=%s" % str(ui))
		slot.free()


func test_chest_candidate_card_uses_same_adaptive_scrim() -> void:
	var chest_size := Vector2(316.8, 134.8)
	var card = ShopSlot.new()
	card.setup(1, LobbyTheme.make_fang_song_font())
	card.set_piece_full("卵 神", "稀有度 三 · 1 星", "取", "宝", _luan_piece(), Color("#3f493f"))
	card.layout_for(chest_size, 1.0)
	assert_false(card._art.banner_mirrored, "chest candidate card stays non-mirrored")
	var band: Vector2 = card._art.banner_text_band
	assert_true(band.x >= 0.0 and band.y > band.x, "chest card pushes a valid measured band")
	var prof: Dictionary = PieceArt.shop_scrim_profile(
		Rect2(Vector2.ZERO, chest_size), _luan_piece(), false, band
	)
	assert_false(prof.is_empty(), "chest candidate card with shop_bg gets scrim")
	assert_almost_eq(
		Scrim.alpha_u(float(prof["u_band_start"]), prof),
		Scrim.MAX_ALPHA,
		0.0001,
		"chest text band at max alpha"
	)
	assert_le(float(prof["u_fade_end"]), chest_size.x + 0.001, "chest scrim fades out inside the card")
	card.free()


func _collect_points(polys: Array) -> Array:
	var out: Array = []
	for raw in polys:
		var poly: Dictionary = raw
		for p in (poly["points"] as PackedVector2Array):
			out.append(p)
	return out


func _min_point_distance(point: Vector2, points: Array) -> float:
	var best := INF
	for raw in points:
		var d := point.distance_to(raw as Vector2)
		if d < best:
			best = d
	return best


func _inside_any_scrim(point: Vector2, polys: Array) -> bool:
	for raw in polys:
		var poly: Dictionary = raw
		if _point_in_polygon(point, poly["points"] as PackedVector2Array):
			return true
	return false


func _distance_to_polygon(point: Vector2, polygon: PackedVector2Array) -> float:
	var best := INF
	var count := polygon.size()
	for i in range(count):
		var a := polygon[i]
		var b := polygon[(i + 1) % count]
		var ab := b - a
		var denom := ab.length_squared()
		var t := 0.0 if denom <= 0.000001 else clampf((point - a).dot(ab) / denom, 0.0, 1.0)
		best = minf(best, point.distance_to(a + ab * t))
	return best


func _point_in_polygon(point: Vector2, polygon: PackedVector2Array) -> bool:
	var inside := false
	var count := polygon.size()
	var j := count - 1
	for i in range(count):
		var a := polygon[i]
		var b := polygon[j]
		if (a.y > point.y) != (b.y > point.y):
			var cross_x := (b.x - a.x) * (point.y - a.y) / (b.y - a.y) + a.x
			if point.x < cross_x:
				inside = not inside
		j = i
	return inside
