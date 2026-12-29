extends RefCounted

## 棋子矢量美术：同一枚棋子在棋盘上用「令牌」样式，在商店里用「宽幅卡」样式。
## 只负责画，不读配置、不碰规则、不处理输入。所有尺寸按传入 rect 等比缩放。
##
## 每枚棋子由 data/pieces/*.json 的 visual.motif 选择徽记：
## blade / orb / brush / ink_eye / guard / penguin / kidney / jade_sword / dragon / monkey / root / egg_stone。
## 稀有度 1–5 会额外画出星点，4 星以上加角饰，5 星加描金外环。

const INK := Color("#242b24")
const PAPER := Color("#f3ecd7")
const PAPER_DEEP := Color("#e3d6b8")
const GOLD := Color("#c8a45e")
const GOLD_LIGHT := Color("#ead39a")
const SEAL := Color("#a64230")
const BONE := Color("#e6ecd9")
## 视角相关边框：敌方暗红、本回合可行动绿色、先攻可行动荧光绿；其余沿用金色。
const BORDER_ENEMY := Color("#b2382b")
const BORDER_ACTIVE := Color("#57b568")
## 先攻当回合可行动：荧光绿（略压暗，避免过亮），与普通可行动绿色区分。
const BORDER_FIRST_STRIKE := Color("#2bbf0f")
## 中央外部插画的显示边长（相对令牌边长 s）：放大到 1.7 铺满描边以内区域，
## 超出圆角内框的部分裁剪不显示；图片令牌不画内圈细金线与底纹，
## 顶部星级/沙漏、底部稀有度星点与四角血攻徽记仍盖在最上层。
const TOKEN_ART_RATIO := 1.70
## 外部插画中心相对令牌视图中心的竖直偏移（单位：令牌边长 s）。
const TOKEN_ART_Y_SHIFT := -0.015

## 商店宽卡圆牌几何（全部相对卡高 h）。2026-12-17 最终：圆牌直径 = 1.24 倍卡高，
## 半径 0.62h（中心 0.68h → 0.82h 不变）；卡高保持 83ui 不变，
## 圆牌含描金环外缘 0.62 + 0.008 = 0.628h，纵向上探出卡片上下边约 0.128h（83ui 卡约 10.624ui）；
## 相邻两卡行距 13ui：上下两行圆牌纵向越卡交叠约 8.25ui，但相邻格（第 1/3/5 格圆牌在左、
## 第 2/4 格圆牌镜像到右）水平错开，实际水平净距远大于圆牌直径，不会相撞；同侧隔行（相差 2 行）
## 圆牌纵向中心距 192ui 远大于圆牌外径约 104.25ui，也不相碰（详见 ShopLayout 与测试）。
## 圆牌含描金环左缘距卡边 0.192h、月牙轮廓左缘距卡边 0.142h。
## 头像特写圆半径 r×0.90=0.558h 随圆牌放大（略微探出卡边但完整显示、不裁切）。
## 描金环 0.016h、内圈 0.008h、光晕钳制在环外缘以内；所有金线/装饰锚点都从这里派生。
const SHOP_MEDALLION_X := 0.82
const SHOP_MEDALLION_R := 0.62
const SHOP_MEDALLION_HALO := 1.08
## 头像填充半径 / 圆牌半径（旧 0.86 → 0.90）。
## 头像特写放大/焦点是棋子单独配置（visual.shop_head_zoom / shop_head_focus），全局无默认放大。
const SHOP_HEAD_FILL := 0.90
## 外圈描金宽度 / 卡高（旧 0.045 → 0.024 → 0.018 → 0.016）。
const SHOP_RING_WIDTH := 0.016
## 内圈细金线宽度 / 卡高（旧 0.016 → 0.009 → 0.008）。
const SHOP_RING_INNER_WIDTH := 0.008
## 竖向分隔金线与月牙轮廓（圆环外缘 + 月牙留白）之间的留白 / 卡高。
## 0.82 + 0.628 + 0.05 + 0.06 = 1.558h，分隔线落在右月牙凹弧与右侧文字列 1.63h 之间
## （轮廓到分隔线 0.06h、分隔线到文字列 0.072h），不落进月牙到圆牌的间隔区。
const SHOP_DIVIDER_GAP := 0.06
## 5 星朱砂弧半径倍数（圆牌贴近卡片上下边后改画在描金环内侧带，避免溢出卡片）。
const SHOP_ARC_RADIUS := 0.94
## 月牙边框轮廓与圆环外缘之间的留白 / 卡高（2026-12-17 圆牌放大到 1.15h 后由 0.06 → 0.05
## 微调，给左侧月牙留出可见宽度；间隔区填商店栏底色，不画分隔线、朱砂弧或其他装饰）。
const SHOP_CRESCENT_GAP := 0.05
## 右侧文字起点 / 卡高（2026-12-17 圆牌放大到直径 1.24h / 半径 0.62h、圆心 0.82h 后，
## 轮廓半径 0.678h、分隔线随圆心移到 1.558h；文字列保持 1.63h，与轮廓/分隔线间距略增；
## 右内边距 43ui、价格牌边距 3ui、价格牌上限 36ui 不变，封顶 4.0h 卡文字盒宽约 1.85h，
## 1366×768 保底 11px 副题（约 95px）仍完整落在约 118px 文字盒内；
## 与 shop_slot_view.TEXT_X_RATIO 保持一致）。
const SHOP_TEXT_X := 1.63

## 隐身烟雾：全部是相对令牌边长的比例，静态绘制，不使用随机数。
## 整体浓度倍数：只调这里即可整体加浓/减淡（1.0 = 初始浓度）。
const STEALTH_DENSITY := 1.8
## 磨砂奶雾：整面只留很淡的一层底雾 + 沿边框由外向内递减的加浓带（烟集中在边缘）。
const STEALTH_FROST_FILL := 0.020
## 边框烟带在底雾色上再压暗的比例：越大越深，只影响贴边烟带，不影响内部云层。
const STEALTH_FROST_BAND_DARKEN := 0.35
const STEALTH_FROST_BANDS := [
	{"width": 0.26, "alpha": 0.035},
	{"width": 0.169, "alpha": 0.045},
	{"width": 0.091, "alpha": 0.055},
]
## 云斑团簇：静态细云，用黄金角螺旋铺在外圈（只绕边缘，不铺满整面）。
const STEALTH_CLOUD_COUNT := 8
const STEALTH_GOLDEN_ANGLE := 2.399963
## 四角云斑：每个圆角内侧 2 团；offset 相对中心，radius/alpha 与螺旋云斑同口径。
const STEALTH_CORNER_CLOUDS := [
	{"offset": Vector2(-0.30, -0.27), "radius": 0.125, "alpha": 0.080},
	{"offset": Vector2(-0.25, -0.33), "radius": 0.100, "alpha": 0.070},
	{"offset": Vector2(0.30, -0.27), "radius": 0.125, "alpha": 0.080},
	{"offset": Vector2(0.25, -0.33), "radius": 0.100, "alpha": 0.070},
	{"offset": Vector2(-0.30, 0.27), "radius": 0.125, "alpha": 0.080},
	{"offset": Vector2(-0.25, 0.33), "radius": 0.100, "alpha": 0.070},
	{"offset": Vector2(0.30, 0.27), "radius": 0.125, "alpha": 0.080},
	{"offset": Vector2(0.25, 0.33), "radius": 0.100, "alpha": 0.070},
]
## 四边云斑：每条边中点两侧各 1 团，填角与角之间的淡区。
const STEALTH_EDGE_CLOUDS := [
	{"offset": Vector2(-0.14, -0.33), "radius": 0.105, "alpha": 0.075},
	{"offset": Vector2(0.14, -0.33), "radius": 0.095, "alpha": 0.068},
	{"offset": Vector2(-0.14, 0.33), "radius": 0.095, "alpha": 0.068},
	{"offset": Vector2(0.14, 0.33), "radius": 0.105, "alpha": 0.075},
	{"offset": Vector2(-0.33, -0.14), "radius": 0.095, "alpha": 0.068},
	{"offset": Vector2(-0.33, 0.14), "radius": 0.105, "alpha": 0.075},
	{"offset": Vector2(0.33, -0.14), "radius": 0.105, "alpha": 0.075},
	{"offset": Vector2(0.33, 0.14), "radius": 0.095, "alpha": 0.068},
]
## 四边正中云斑：补 12 / 3 / 6 / 9 点钟方向的正中，避免边中点发空。
const STEALTH_MIDPOINT_CLOUDS := [
	{"offset": Vector2(0.0, -0.33), "radius": 0.105, "alpha": 0.072},
	{"offset": Vector2(0.33, 0.0), "radius": 0.105, "alpha": 0.072},
	{"offset": Vector2(0.0, 0.33), "radius": 0.105, "alpha": 0.072},
	{"offset": Vector2(-0.33, 0.0), "radius": 0.105, "alpha": 0.072},
]
## 烟带：三次贝塞尔四点 p0→c1/c2→p3；width 头宽、alpha 头透明度、dark 浓墨芯。沿边卷曲。
const STEALTH_WISPS := [
	{
		"p0": Vector2(-0.30, -0.18), "c1": Vector2(-0.10, -0.34),
		"c2": Vector2(0.14, -0.35), "p3": Vector2(0.30, -0.20),
		"width": 0.066, "alpha": 0.15, "dark": false,
	},
	{
		"p0": Vector2(0.28, 0.18), "c1": Vector2(0.18, 0.30),
		"c2": Vector2(-0.06, 0.34), "p3": Vector2(-0.28, 0.22),
		"width": 0.050, "alpha": 0.11, "dark": false,
	},
	{
		"p0": Vector2(-0.32, 0.10), "c1": Vector2(-0.30, 0.20),
		"c2": Vector2(-0.20, 0.28), "p3": Vector2(-0.08, 0.32),
		"width": 0.042, "alpha": 0.17, "dark": true,
	},
]

const EMBLEMS := preload("res://scripts/art/piece_emblems.gd")
const EGG_OVERLAY := preload("res://scripts/art/piece_emblem_egg_stone_overlay.gd")
const ART_ASSETS := preload("res://scripts/art/piece_art_assets.gd")
const ART_CLIP := preload("res://scripts/art/piece_art_clip.gd")
const MARKS := preload("res://scripts/art/piece_art_marks.gd")
const STAR_BADGE := preload("res://scripts/art/piece_star_badge.gd")
const ACTIVE_GLOW := preload("res://scripts/art/active_glow.gd")
const KEYWORD_STAMPS := preload("res://scripts/art/keyword_stamps.gd")
const SHOP_FRAME := preload("res://scripts/art/piece_art_shop_frame.gd")
const SHOP_SCRIM := preload("res://scripts/art/piece_art_shop_scrim.gd")
const SHOP_STYLE := preload("res://scripts/shop/shop_style.gd")


static func palette(piece: Dictionary, faction_color: Color) -> Dictionary:
	var rarity := int(piece.get("rarity", 1))
	var theme := str(piece.get("visual", {}).get("theme", "ink"))
	var base := faction_color
	var face := base.darkened(0.52)
	var rim := base.lightened(0.10)
	var accent := Color("#cfd6c4")
	if theme == "jade":
		face = base.darkened(0.38)
		rim = base.lightened(0.24)
		accent = Color("#bfe3d4")
	if theme == "wukong":
		# 黑 / 金 / 红：黑面、朱红边、金色纹样。
		face = base.darkened(0.68)
		rim = Color("#8f2f22")
		accent = Color("#d9a441")
	if theme == "earth":
		# 土黄 + 墨：土色底、墨绿阴影。
		face = base.darkened(0.42)
		rim = base.lightened(0.16)
		accent = Color("#d9b56b")
	if rarity >= 5:
		face = face.darkened(0.10)
		rim = rim.lightened(0.06)
		accent = Color("#f0e2b8")
	return {
		"face": face,
		"rim": rim,
		"accent": accent,
		"gold": GOLD,
		"gold_light": GOLD_LIGHT,
		"ink": INK,
		"paper": PAPER,
		"paper_deep": PAPER_DEEP,
		"seal": SEAL,
		"rarity": rarity,
		"theme": theme,
	}


## 是否绘制令牌底部稀有度菱形点（5 枚）：缺省 true（棋盘/备战席/拖拽影子/三合/宝箱候选），
## 仅介绍框预览传 show_rarity=false 关闭；不改 4★ 角饰 / 5★ 外环等其余装饰。
static func draw_rarity_pips(opts: Dictionary) -> bool:
	return bool(opts.get("show_rarity", true))


## 棋盘令牌：近整格方形漆牌 + 状态描边 + 徽记 + 星级点。
## opts: active(bool), sick(bool), first_strike(bool), ghost(bool), enemy(bool),
##       stealth(bool), keywords(Dictionary id→层数), font(Font), draw_keywords(bool, 缺省 true),
##       show_rarity(bool, 缺省 true；false 时不画底部稀有度菱形点，介绍框预览用)
## 描边颜色优先级：敌方暗红 > 可行动（先攻荧光绿 / 普通绿色）> 常态金色。
## 先攻不再画右上小旗：词条已由「先」字关键词印章表示，只保留荧光绿描边。
static func draw_board_token(
	canvas: CanvasItem,
	rect: Rect2,
	piece: Dictionary,
	faction_color: Color,
	opts := {}
) -> void:
	var pal := palette(piece, faction_color)
	# 可选令牌底色覆盖（如白底让外部插画与底色融为一体）；只影响棋盘/备战席令牌，不改商店宽卡。
	pal["face"] = ART_ASSETS.token_bg_color(piece, pal["face"])
	var s := minf(rect.size.x, rect.size.y)
	if s < 6.0:
		return
	var active := bool(opts.get("active", false))
	var sick := bool(opts.get("sick", false))
	var first_strike := bool(opts.get("first_strike", false))
	var ghost := bool(opts.get("ghost", false))
	var enemy := bool(opts.get("enemy", false))
	var star := clampi(int(opts.get("star", 1)), 1, 3)
	var stealth := bool(opts.get("stealth", false))
	var anim_time := float(opts.get("anim_time", 0.0))
	var art_visible := bool(opts.get("art_visible", true))
	## 关键词印章可由调用方延后绘制（定身黄框需要先盖令牌底图、再让印章/徽记压在框上）。
	var draw_keywords := bool(opts.get("draw_keywords", true))

	var plaque := Rect2(rect.position + Vector2.ONE * s * 0.02, Vector2(s * 0.96, s * 0.96))
	var radius := maxi(3, int(s * 0.145))
	var border := maxf(1.0, s * 0.045)
	var active_border := BORDER_FIRST_STRIKE if first_strike else BORDER_ACTIVE
	var border_color := BORDER_ENEMY if enemy else (active_border if active else Color(pal["gold"]))

	# 可行动棋子：边框颜色保持不变，额外叠一层持续呼吸的光晕。
	if active and not ghost:
		ACTIVE_GLOW.draw_aura(canvas, plaque, float(radius), border, anim_time, border_color)

	if not ghost:
		for i in range(3, 0, -1):
			var grow := s * 0.012 * float(i)
			var shadow := Rect2(
				plaque.position + Vector2(grow * 0.45, s * 0.020 + grow * 0.35),
				plaque.size + Vector2(grow, grow)
			)
			canvas.draw_style_box(
				_box(Color(0.01, 0.015, 0.012, 0.16 - float(i) * 0.035), radius + i),
				shadow
			)

	var art_texture := ART_ASSETS.token_texture(piece)
	canvas.draw_style_box(_box(pal["face"], radius, border_color, int(round(border))), plaque)
	# 外部插画令牌只保留外框与状态标记：去掉内圈细金线与底纹，给小尺寸画面留干净背景；矢量徽记保持原样。
	if art_texture == null:
		canvas.draw_style_box(
			_box(Color(0, 0, 0, 0), radius - 2, Color(border_color, 0.42), maxi(1, int(s * 0.012))),
			plaque.grow(-s * 0.075)
		)
	if active and not ghost:
		ACTIVE_GLOW.draw_frame_fx(canvas, plaque, float(radius), border, anim_time, border_color)

	var center := rect.position + rect.size * 0.5 + Vector2(0.0, s * TOKEN_ART_Y_SHIFT)
	var r := s * 0.285

	if art_texture == null:
		# 底纹：两笔淡墨 + 一枚淡环，让小尺寸也有层次。
		canvas.draw_circle(center + Vector2(-r * 0.45, r * 0.30), r * 1.15, Color(pal["rim"], 0.055))
		canvas.draw_circle(center + Vector2(r * 0.55, -r * 0.25), r * 0.95, Color(pal["rim"], 0.045))
		canvas.draw_arc(
			center, r * 1.42, PI * 1.06, PI * 1.94, 24,
			Color(pal["gold"], 0.20 if not active else 0.40), maxf(1.0, s * 0.010), true
		)

	var art_clip := Rect2(plaque.position + Vector2.ONE * border, plaque.size - Vector2.ONE * border * 2.0)
	var morph := coin_flip_morph_options(piece, opts.get("coin_flip_morph", {}))
	if art_visible:
		_draw_subject(
			canvas, center, r, s, art_clip, maxf(0.0, float(radius) - border),
			piece, pal, art_texture, morph
		)
	if draw_rarity_pips(opts):
		MARKS.draw_rarity(canvas, rect.position + Vector2(s * 0.5, s * 0.845), s, pal)
	if star >= 2:
		STAR_BADGE.draw(canvas, rect, s, pal, star)
	if star >= 3:
		canvas.draw_arc(
			center, s * 0.455, 0.0, TAU, 48,
			Color(pal["gold_light"], 0.62), maxf(1.2, s * 0.014), true
		)

	if int(pal["rarity"]) >= 4:
		MARKS.draw_corner_flourish(canvas, plaque.grow(-s * 0.115), s, pal, not active)
	if int(pal["rarity"]) >= 5:
		canvas.draw_arc(
			center, r * 1.62, 0.0, TAU, 48,
			Color(pal["gold_light"], 0.55), maxf(1.0, s * 0.012), true
		)
		canvas.draw_circle(
			rect.position + Vector2(s * 0.185, s * 0.185), s * 0.055,
			Color(pal["seal"], 0.92)
		)
		canvas.draw_arc(
			rect.position + Vector2(s * 0.185, s * 0.185), s * 0.055,
			0.0, TAU, 20, Color(pal["gold_light"], 0.85), maxf(1.0, s * 0.010), true
		)

	# 隐身烟雾：星级/稀有度压在烟下；召唤失调/先攻等状态标记仍保持最上层可读。
	if stealth:
		_draw_stealth_smoke(canvas, rect, s, pal)
		# 边框重描在烟之上：金/绿/红状态色不被烟雾糊掉。
		canvas.draw_style_box(
			_box(Color(0, 0, 0, 0), radius, border_color, int(round(border))), plaque
		)

	if sick:
		MARKS.draw_hourglass(
			canvas,
			MARKS.hourglass_center(rect, s),
			s * MARKS.HOURGLASS_RADIUS,
			pal
		)

	# 关键词印章：画在烟雾与状态标记之上，任何盘面都保持可读。
	# 沙漏开启时印章模块改用 4 印上限（省略号占右列第 1 格），右列单印避开沙漏。
	if draw_keywords:
		KEYWORD_STAMPS.draw(canvas, rect, s, opts.get("keywords", {}), pal, opts.get("sick", false))


## 隐身烟雾：磨砂奶雾 + 云斑 + 细烟带 + 留白高光。只做表现，不读规则。
static func _draw_stealth_smoke(
	canvas: CanvasItem,
	rect: Rect2,
	s: float,
	pal: Dictionary
) -> void:
	var center := rect.position + rect.size * 0.5
	# 烟色跟随面底色：深底用浅烟、浅底用深烟，保证任何盘面都有对比。
	var smoke := stealth_smoke_color(pal["face"])
	var smoke_light := smoke.lightened(0.20)
	_draw_stealth_frost(canvas, rect, s, smoke)
	_draw_stealth_clouds(canvas, center, s, smoke)
	for spec in STEALTH_WISPS:
		_draw_stealth_wisp(canvas, center, s, spec, smoke)
	_draw_stealth_highlight(canvas, center, s, smoke_light)


## 隐身烟色：面底色偏深时往宣纸色提，偏浅时往墨色压。
static func stealth_smoke_color(face: Color) -> Color:
	if face.get_luminance() < 0.30:
		return face.lerp(PAPER, 0.78)
	return face.lerp(INK, 0.70)


## 磨砂奶雾：整面只铺一层很淡的底雾，再沿边框由外向内叠加浓带（越贴边框越浓）。
static func _draw_stealth_frost(
	canvas: CanvasItem,
	rect: Rect2,
	s: float,
	smoke: Color
) -> void:
	var plaque := Rect2(rect.position + Vector2.ONE * s * 0.02, Vector2(s * 0.96, s * 0.96))
	var inner := plaque.grow(-maxf(1.0, s * 0.045))
	var corner := maxi(3, int(s * 0.125))
	canvas.draw_style_box(
		_box(Color(smoke, STEALTH_FROST_FILL * STEALTH_DENSITY), corner),
		inner
	)
	var band_tone := smoke.darkened(STEALTH_FROST_BAND_DARKEN)
	for spec in STEALTH_FROST_BANDS:
		var width := float(spec["width"]) * s
		var path := _rounded_rect_points(
			inner.grow(-width * 0.5), maxf(1.0, float(corner) - width * 0.5)
		)
		canvas.draw_polyline(
			path, Color(band_tone, float(spec["alpha"]) * STEALTH_DENSITY), width, true
		)


## 圆角矩形闭合路径；用于沿边框铺烟雾加浓带。
static func _rounded_rect_points(
	rect: Rect2,
	radius: float,
	segments := 6
) -> PackedVector2Array:
	var r := clampf(radius, 0.0, minf(rect.size.x, rect.size.y) * 0.5)
	var corners := [
		[Vector2(rect.end.x - r, rect.position.y + r), -PI * 0.5],
		[Vector2(rect.end.x - r, rect.end.y - r), 0.0],
		[Vector2(rect.position.x + r, rect.end.y - r), PI * 0.5],
		[Vector2(rect.position.x + r, rect.position.y + r), PI],
	]
	var points := PackedVector2Array()
	for corner in corners:
		for i in range(segments + 1):
			var angle: float = corner[1] + PI * 0.5 * float(i) / float(segments)
			points.append(corner[0] + Vector2(cos(angle), sin(angle)) * r)
	points.append(points[0])
	return points


## 云斑团簇：静态细云，每团 4 个错位圆；外圈黄金角螺旋 + 四角/四边补团。
static func _draw_stealth_clouds(
	canvas: CanvasItem,
	center: Vector2,
	s: float,
	smoke: Color
) -> void:
	for i in range(STEALTH_CLOUD_COUNT):
		_draw_cloud_cluster(canvas, center, s, stealth_cloud_at(i), smoke)
	for spec in STEALTH_CORNER_CLOUDS:
		_draw_cloud_cluster(canvas, center, s, spec, smoke)
	for spec in STEALTH_EDGE_CLOUDS:
		_draw_cloud_cluster(canvas, center, s, spec, smoke)
	for spec in STEALTH_MIDPOINT_CLOUDS:
		_draw_cloud_cluster(canvas, center, s, spec, smoke)


## 单团云斑：一枚主圆 + 三个错位小圆；spec 口径同 stealth_cloud_at()。
static func _draw_cloud_cluster(
	canvas: CanvasItem,
	center: Vector2,
	s: float,
	spec: Dictionary,
	smoke: Color
) -> void:
	var blob := center + (spec["offset"] as Vector2) * s
	var radius := float(spec["radius"]) * s
	var alpha := float(spec["alpha"]) * STEALTH_DENSITY
	canvas.draw_circle(blob, radius, Color(smoke, alpha))
	canvas.draw_circle(
		blob + Vector2(-0.55, 0.28) * radius, radius * 0.66, Color(smoke, alpha * 0.7)
	)
	canvas.draw_circle(
		blob + Vector2(0.50, -0.20) * radius, radius * 0.60, Color(smoke, alpha * 0.6)
	)
	canvas.draw_circle(
		blob + Vector2(0.10, 0.50) * radius, radius * 0.50, Color(smoke, alpha * 0.5)
	)


## 第 index 团云斑的静态参数（相对令牌中心，单位 s）；只铺外圈，公开给测试检查不越界。
static func stealth_cloud_at(index: int) -> Dictionary:
	var i := float(index)
	var angle := i * STEALTH_GOLDEN_ANGLE + 0.7
	var ring := sqrt((i + 0.5) / float(STEALTH_CLOUD_COUNT))
	var radius := 0.10 + 0.05 * (0.5 + 0.5 * sin(i * 1.3 + 0.4))
	var reach := lerpf(0.24, 0.40 - radius, ring)
	return {
		"offset": Vector2(cos(angle), sin(angle)) * reach,
		"radius": radius,
		"alpha": 0.075 + 0.020 * (0.5 + 0.5 * sin(i * 2.1 + 1.2)),
	}


## 沿采样点铺锥形烟带：头粗尾细、头浓尾淡，并在烟头补两枚柔化圆。
static func _draw_tapered_stroke(
	canvas: CanvasItem,
	points: PackedVector2Array,
	head_width: float,
	head_alpha: float,
	color: Color
) -> void:
	var steps := points.size() - 1
	if steps < 1:
		return
	var prev := points[0]
	for i in range(1, points.size()):
		var t := float(i) / float(steps)
		var prev_t := float(i - 1) / float(steps)
		var point := points[i]
		var delta := point - prev
		if delta.length_squared() > 0.000001:
			var dir := delta.normalized()
			var normal := Vector2(-dir.y, dir.x)
			var w_prev := stealth_wisp_width(head_width, prev_t)
			var w_now := stealth_wisp_width(head_width, t)
			var alpha := stealth_wisp_alpha(head_alpha, t)
			canvas.draw_colored_polygon(PackedVector2Array([
				prev - normal * w_prev,
				point - normal * w_now,
				point + normal * w_now,
				prev + normal * w_prev,
			]), Color(color, alpha))
		prev = point
	canvas.draw_circle(points[0], head_width * 0.9, Color(color, head_alpha * 0.30))
	canvas.draw_circle(points[0], head_width * 0.55, Color(color, head_alpha * 0.35))


## 单条烟带：沿贝塞尔曲线铺锥形烟带，头宽/头透明度向尾部衰减。
static func _draw_stealth_wisp(
	canvas: CanvasItem,
	center: Vector2,
	s: float,
	spec: Dictionary,
	smoke: Color
) -> void:
	var p0: Vector2 = spec["p0"]
	var c1: Vector2 = spec["c1"]
	var c2: Vector2 = spec["c2"]
	var p3: Vector2 = spec["p3"]
	var head_width := float(spec["width"]) * s
	var head_alpha := float(spec["alpha"]) * STEALTH_DENSITY
	var tone: Color = smoke.darkened(0.55) if bool(spec.get("dark", false)) else smoke
	var steps := 12
	var path := PackedVector2Array()
	for i in range(steps + 1):
		path.append(center + stealth_curve_point(p0, c1, c2, p3, float(i) / float(steps)))
	_draw_tapered_stroke(canvas, path, head_width, head_alpha, tone)


## 留白高光：上缘一道很淡的弧形笔触，贴边给烟雾一点体积。
static func _draw_stealth_highlight(
	canvas: CanvasItem,
	center: Vector2,
	s: float,
	smoke: Color
) -> void:
	var origin := center + Vector2(s * 0.02, -s * 0.08)
	canvas.draw_arc(
		origin,
		s * 0.34,
		PI * 1.05,
		PI * 1.45,
		18,
		Color(smoke.lightened(0.20), 0.14),
		maxf(1.0, s * 0.012),
		true
	)


## 烟带三次贝塞尔取点；公开给测试读取。
static func stealth_curve_point(
	p0: Vector2, c1: Vector2, c2: Vector2, p3: Vector2, t: float
) -> Vector2:
	var k := clampf(t, 0.0, 1.0)
	var u := 1.0 - k
	return u * u * u * p0 + 3.0 * u * u * k * c1 + 3.0 * u * k * k * c2 + k * k * k * p3


## 烟带半宽：t=0 为头宽，t=1 收到 0。
static func stealth_wisp_width(head_width: float, t: float) -> float:
	return head_width * pow(maxf(0.0, 1.0 - clampf(t, 0.0, 1.0)), 0.25)


## 烟带透明度：比宽度衰减更快，尾部自然淡出。
static func stealth_wisp_alpha(head_alpha: float, t: float) -> float:
	return head_alpha * pow(maxf(0.0, 1.0 - clampf(t, 0.0, 1.0)), 0.45)


## 商店宽卡圆牌/金线几何（相对卡高 h，原点为卡片左上角）：
## 圆牌中心与半径、描金环宽、外缘半径、竖向分隔金线 x、月牙轮廓半径。
## 金线全部从这里派生，避免放大圆牌后错位；圆牌含描金环外缘始终收在卡片高度内。
## 2026-12-17 删行后卡高保持 83ui 不变（只增加货位行距），
## 圆牌/月牙/环带等仍按卡高比例缩放。
static func shop_banner_metrics(h: float) -> Dictionary:
	var r := h * SHOP_MEDALLION_R
	# 描金环宽不再受卡片半高限制：圆牌直径 1.15h 时圆环外缘刻意越卡 0.083h
	# （仍在 17ui 行距内），只保留 1px 最小线宽。
	var ring_w := maxf(1.0, h * SHOP_RING_WIDTH)
	var ring_outer := r + ring_w * 0.5
	var center := Vector2(h * SHOP_MEDALLION_X, h * 0.5)
	var crescent_gap := h * SHOP_CRESCENT_GAP
	var crescent_radius := ring_outer + crescent_gap
	return {
		"center": center,
		"radius": r,
		"ring_width": ring_w,
		"ring_outer": ring_outer,
		# 光晕钳制在描金环外缘以内，不进入月牙到圆牌的留白间隔区。
		"halo_radius": minf(r * SHOP_MEDALLION_HALO, ring_outer),
		"inner_width": maxf(1.0, h * SHOP_RING_INNER_WIDTH),
		"crescent_gap": crescent_gap,
		"crescent_radius": crescent_radius,
		"divider_x": center.x + crescent_radius + h * SHOP_DIVIDER_GAP,
		"arc_radius": r * SHOP_ARC_RADIUS,
		"arc_width": maxf(1.0, h * 0.03),
		"text_x": h * SHOP_TEXT_X,
	}


## 商店宽卡圆牌圆心（绝对坐标）；镜像时相对卡片右缘取 `w - SHOP_MEDALLION_X * h`（当前 0.82h），
## 圆牌半径/描金环宽/月牙间隔 0.05h/底色填充全部保持不变。
static func shop_banner_center(rect: Rect2, mirrored := false) -> Vector2:
	var metrics := shop_banner_metrics(rect.size.y)
	var center: Vector2 = metrics["center"]
	if mirrored:
		center.x = rect.size.x - center.x
	return rect.position + center


## 商店宽卡月牙边框折线（供绘制与单测复用）：[左短月牙, 右长月牙]（镜像时左右角色互换）。
static func shop_crescent_paths(
	rect: Rect2,
	corner_radius: float,
	border_w := 1.0,
	mirrored := false
) -> Array:
	var metrics := shop_banner_metrics(rect.size.y)
	var center := shop_banner_center(rect, mirrored)
	return SHOP_FRAME.crescent_paths(
		rect,
		corner_radius,
		center,
		float(metrics["ring_outer"]),
		float(metrics["crescent_gap"]),
		border_w
	)


## 月牙到圆环间隔区的填充色：直接取自商店栏（面板）底色常量，不另写色值。
static func shop_gap_fill_color() -> Color:
	return SHOP_STYLE.PANEL_BG


## 月牙到圆环间隔区的填充多边形 [左半, 右半]（供绘制与单测复用）：
## 沿圆牌外沿的同心环带，被月牙轮廓与卡片上下边截断，不含圆牌圆盘与文字列。
static func shop_gap_fill_polygons(rect: Rect2, mirrored := false) -> Array:
	var metrics := shop_banner_metrics(rect.size.y)
	var center := shop_banner_center(rect, mirrored)
	return SHOP_FRAME.gap_fill_polygons(
		rect,
		center,
		float(metrics["ring_outer"]),
		float(metrics["crescent_gap"])
	)


## 商店宽卡整卡背景（shop_bg.png）上的宣纸渐隐几何；无整卡背景图（矢量回退/空位/售罄）返回 {}。
## text_band 为货位标签实测的文字带（本地 x，含左右 0.10h 留白）；缺省（x < 0）走文字列兜底区。
static func shop_scrim_profile(
	rect: Rect2,
	piece: Dictionary,
	mirrored := false,
	text_band := Vector2(-1.0, -1.0)
) -> Dictionary:
	if ART_ASSETS.shop_bg_texture(piece) == null:
		return {}
	var metrics := shop_banner_metrics(rect.size.y)
	var contour_u := (metrics["center"] as Vector2).x + float(metrics["crescent_radius"])
	return SHOP_SCRIM.profile(rect, contour_u, text_band, mirrored)


## 商店宽卡：横向构图——常规为左侧徽记圆牌、中间墨扫、右侧留白给名称与价格；
## 镜像（mirrored=true，用于第 2/4 格）左右翻转几何（圆牌移到右侧、文字/价格在左），
## 但头像特写与 shop_bg.png 整卡背景图不翻转，只随圆牌移位/保持原向铺底。
## 有 shop_bg.png 时在背景图之上、间隔底色/金线/圆牌之下叠一层文字区宣纸渐隐（text_band 自适应）。
## 只画背景装饰；名称/费用文字仍由货位标签叠在上面。
static func draw_shop_banner(
	canvas: CanvasItem,
	rect: Rect2,
	piece: Dictionary,
	faction_color: Color,
	ui := 1.0,
	mirrored := false,
	text_band := Vector2(-1.0, -1.0)
) -> void:
	var pal := palette(piece, faction_color)
	var w := rect.size.x
	var h := rect.size.y
	if w < 20.0 or h < 16.0:
		return
	var radius := maxi(2, int(h * 0.16))
	var bg_texture := ART_ASSETS.shop_bg_texture(piece)
	var head_texture := ART_ASSETS.shop_head_texture(piece)
	var border_w := maxi(1, int(1.0 * ui))

	var metrics := shop_banner_metrics(h)
	var medallion_center := metrics["center"] as Vector2
	if mirrored:
		medallion_center.x = w - medallion_center.x
	var crescent_radius := float(metrics["crescent_radius"])
	var crescent_left_x := medallion_center.x - crescent_radius
	var crescent_right_x := medallion_center.x + crescent_radius
	# 单层月牙描边沿用原先「底板细框 + 宽卡细框」两层叠加后的可见金线强度。
	var frame_alpha := 0.68
	if bg_texture != null:
		# 整卡背景图：铺满宽卡底层（不翻转），圆牌/名称/价格/金线仍在上层；按圆角裁切。
		canvas.draw_style_box(_box(pal["paper"], radius), rect)
		_draw_rounded_cover(canvas, bg_texture, rect, float(radius))
		# 文字区自适应宣纸渐隐：盖在背景图上、间隔底色/金线/圆牌之前，垫清名称/副题。
		var scrim := shop_scrim_profile(rect, piece, mirrored, text_band)
		if not scrim.is_empty():
			SHOP_SCRIM.draw_profile(canvas, rect, float(radius), scrim, mirrored)
	else:
		canvas.draw_style_box(_box(Color(pal["paper"], 0.86), radius), rect)
		# 淡墨底：常规在右月牙轮廓右侧、镜像时在左月牙轮廓左侧，均不穿过月牙到圆牌的间隔区。
		if mirrored:
			var wash_right := rect.position.x + minf(w * 0.70, crescent_left_x)
			canvas.draw_rect(
				Rect2(
					Vector2(rect.position.x, rect.position.y),
					Vector2(wash_right - rect.position.x, h)
				),
				Color(pal["face"], 0.05)
			)
		else:
			var wash_left := rect.position.x + maxf(w * 0.30, crescent_right_x)
			canvas.draw_rect(
				Rect2(Vector2(wash_left, rect.position.y), Vector2(rect.end.x - wash_left, h)),
				Color(pal["face"], 0.05)
			)
		frame_alpha = 0.55

	var medallion := rect.position + medallion_center
	var r := float(metrics["radius"])
	var ring_w := float(metrics["ring_width"])
	var inner_w := float(metrics["inner_width"])
	# 月牙与圆环之间填入不透明商店栏底色：在卡片底色/整卡背景图之后、月牙描边与圆牌之前，
	# 让栏位被商店底色切成「左月牙段 | 圆牌段 | 右月牙段」，带 shop_bg 时同样盖住背景图。
	SHOP_FRAME.draw_gap_fill(
		canvas,
		rect,
		medallion,
		float(metrics["ring_outer"]),
		float(metrics["crescent_gap"]),
		shop_gap_fill_color()
	)
	# 细金线圆角边框在圆牌处断开，左右两段沿圆牌外沿收成两枚月牙。
	SHOP_FRAME.draw_crescent_border(
		canvas,
		rect,
		float(radius),
		medallion,
		float(metrics["ring_outer"]),
		float(metrics["crescent_gap"]),
		Color(pal["gold"], frame_alpha),
		float(border_w)
	)
	canvas.draw_circle(medallion, float(metrics["halo_radius"]), Color(pal["face"], 0.10))
	canvas.draw_circle(medallion, r, pal["face"])
	if head_texture != null:
		# 商店圆牌头像：头部特写按圆形裁切铺满圆牌内侧，外圈描金保留在上层；镜像时不翻转。
		_draw_circle_cover(canvas, head_texture, medallion, r * SHOP_HEAD_FILL, piece)
		canvas.draw_arc(medallion, r, 0.0, TAU, 40, pal["gold"], ring_w, true)
		canvas.draw_arc(
			medallion, r * SHOP_HEAD_FILL, 0.0, TAU, 32,
			Color(pal["gold_light"], 0.60), inner_w, true
		)
	else:
		canvas.draw_arc(medallion, r, 0.0, TAU, 40, pal["gold"], ring_w, true)
		canvas.draw_arc(
			medallion, r * SHOP_HEAD_FILL, 0.0, TAU, 32,
			Color(pal["gold_light"], 0.60), inner_w, true
		)
		_draw_emblem(canvas, medallion, r * 0.77, _motif(piece), pal, 1.0)

	# 从圆牌向文字区扫出的两笔墨痕：镜像时朝左。
	for i in range(2):
		var offset := float(i) * h * 0.20
		var sweep_dx := -h * 0.30 if mirrored else h * 0.30
		var sweep_start := PI * 1.02 if mirrored else PI * 1.62
		var sweep_end := PI * 1.38 if mirrored else PI * 1.98
		canvas.draw_arc(
			medallion + Vector2(sweep_dx, -h * 0.10 + offset),
			h * 0.72,
			sweep_start, sweep_end,
			20,
			Color(pal["rim"], 0.10 - float(i) * 0.03),
			maxf(1.0, h * 0.10), true
		)
	# 竖向分隔金线锚在圆环外缘之外，镜像时移到卡片左侧（w - 1.558h）。
	var divider_local := (
		w - float(metrics["divider_x"]) if mirrored else float(metrics["divider_x"])
	)
	var divider_x := rect.position.x + divider_local
	canvas.draw_line(
		Vector2(divider_x, rect.position.y + h * 0.16),
		Vector2(divider_x, rect.position.y + h * 0.84),
		Color(pal["gold"], 0.36), maxf(1.0, ui), true
	)

	if int(pal["rarity"]) >= 5:
		canvas.draw_arc(
			medallion, float(metrics["arc_radius"]), PI * 1.10, PI * 1.90, 24,
			Color(pal["seal"], 0.85), float(metrics["arc_width"]), true
		)
	# 角饰留在价格牌一侧：常规右侧上下角，镜像时左侧上下角。
	MARKS.draw_corner_flourish(
		canvas, rect.grow(-h * 0.10), h * 1.4, pal, false, not mirrored, mirrored
	)


## 商店整卡背景：按 cover 裁切铺满圆角矩形（不拉伸变形，超出部分按卡片圆角裁掉）。
static func _draw_rounded_cover(
	canvas: CanvasItem, texture: Texture2D, rect: Rect2, radius: float
) -> void:
	var tex_size := texture.get_size()
	if tex_size.x <= 0.0 or tex_size.y <= 0.0 or rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	var fit := maxf(rect.size.x / tex_size.x, rect.size.y / tex_size.y)
	var draw_size := tex_size * fit
	var image_rect := Rect2(rect.position + (rect.size - draw_size) * 0.5, draw_size)
	var clipped := ART_CLIP.clip_texture_rect(image_rect, rect, radius)
	var points: PackedVector2Array = clipped["points"]
	if points.size() >= 3:
		canvas.draw_colored_polygon(points, Color.WHITE, clipped["uvs"], texture)


## 商店圆牌头像：按 cover 裁切进圆形（圆形外接正方形内铺满，四角被圆裁掉）；
## 仅当该棋子配置了 visual.shop_head_zoom / shop_head_focus 时才向焦点推进特写，其他棋子保持原 cover。
static func _draw_circle_cover(
	canvas: CanvasItem, texture: Texture2D, center: Vector2, radius: float, piece: Dictionary
) -> void:
	var tex_size := texture.get_size()
	if tex_size.x <= 0.0 or tex_size.y <= 0.0 or radius <= 0.0:
		return
	var diameter := radius * 2.0
	var fit := maxf(diameter / tex_size.x, diameter / tex_size.y)
	var draw_size := tex_size * fit
	var origin := center - draw_size * 0.5
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	var segments := 40
	for i in range(segments):
		var angle := TAU * float(i) / float(segments)
		var point := center + Vector2(cos(angle), sin(angle)) * radius
		points.append(point)
		var uv_full := Vector2(
			(point.x - origin.x) / draw_size.x,
			(point.y - origin.y) / draw_size.y
		)
		uvs.append(ART_ASSETS.shop_head_uv(piece, uv_full))
	canvas.draw_colored_polygon(points, Color.WHITE, uvs, texture)


## 中央主体（棋盘/备战席令牌）：数据带 visual.token（或回退 visual.icon）且资源存在时
## 原样绘制外部图片（不染色、不叠暗角）；否则回退原有矢量徽记。
## 图片按比例居中缩放（contain），不拉伸变形；超出令牌内框的部分按圆角矩形裁剪不显示。
static func _draw_subject(
	canvas: CanvasItem,
	center: Vector2,
	r: float,
	s: float,
	clip_rect: Rect2,
	clip_radius: float,
	piece: Dictionary,
	pal: Dictionary,
	texture: Texture2D,
	morph: Dictionary = {}
) -> void:
	if texture == null:
		_draw_emblem(canvas, center, r, _motif(piece), pal, 1.0, morph)
		return
	var tex_size := texture.get_size()
	if tex_size.x <= 0.0 or tex_size.y <= 0.0:
		_draw_emblem(canvas, center, r, _motif(piece), pal, 1.0, morph)
		return
	# 图片令牌同样支持抛硬币形变：先画令牌图（保持既有裁剪规则），再在令牌内部叠加形变层；
	# shrink 时整个徽记（图片）绕令牌中心微内收 r×(1−0.035t)，grow 保持原尺寸。
	var use_morph: bool = not morph.is_empty() and EMBLEMS.supports_coin_flip_morph(_motif(piece))
	var scale_factor := 1.0
	if use_morph:
		scale_factor = EGG_OVERLAY.token_scale(str(morph.get("kind", "")), float(morph.get("t", 0.0)))
	var box := s * TOKEN_ART_RATIO
	var fit := minf(box / tex_size.x, box / tex_size.y) * scale_factor
	var draw_size := tex_size * fit
	var dst := Rect2(center - draw_size * 0.5, draw_size)
	var clipped := ART_CLIP.clip_texture_rect(dst, clip_rect, clip_radius)
	var points: PackedVector2Array = clipped["points"]
	if points.size() >= 3:
		canvas.draw_colored_polygon(points, Color.WHITE, clipped["uvs"], texture)
		if use_morph:
			EGG_OVERLAY.draw_overlay(
				canvas, center, r, pal,
				str(morph.get("kind", "")), float(morph.get("t", 0.0))
			)


## 图片令牌在形变下的整体缩放（供拼接/单测）：无形变 / 非 egg_stone motif 恒为 1.0；
## shrink 返回 r×(1−0.035·t) 同口径（grow 为 1.0）。
static func token_morph_scale_for(piece: Dictionary, morph) -> float:
	var opts := coin_flip_morph_options(piece, morph)
	if opts.is_empty():
		return 1.0
	return EGG_OVERLAY.token_scale(str(opts.get("kind", "")), float(opts.get("t", 0.0)))


## 该棋子当前是否走「图片令牌 + 形变叠加」路径（有 token.png、motif 支持、形变有效）。
static func token_uses_morph_overlay(piece: Dictionary, morph) -> bool:
	if coin_flip_morph_options(piece, morph).is_empty():
		return false
	if not EMBLEMS.supports_coin_flip_morph(_motif(piece)):
		return false
	return ART_ASSETS.token_texture(piece) != null


## 独立徽记（拖拽影子、图鉴等复用）。
static func draw_emblem_for(
	canvas: CanvasItem,
	center: Vector2,
	radius: float,
	piece: Dictionary,
	faction_color: Color
) -> void:
	_draw_emblem(canvas, center, radius, _motif(piece), palette(piece, faction_color), 1.0)



static func _motif(piece: Dictionary) -> String:
	return EMBLEMS.motif_for(piece)


static func _draw_emblem(
	canvas: CanvasItem,
	center: Vector2,
	r: float,
	motif: String,
	pal: Dictionary,
	detail: float,
	morph: Dictionary = {}
) -> void:
	if morph.is_empty():
		EMBLEMS.draw(canvas, center, r, motif, pal)
		return
	EMBLEMS.draw_with_morph(canvas, center, r, motif, pal, morph)


## 令牌形变入参归一化：仅 motif 支持（egg_stone）且 kind 有效、t>0 时返回 {kind, t}，否则空字典。
## 按 motif 分发（不按棋子 id 硬编码）；复制体同 motif 自动适用；不动语义边框 / 控件变换。
static func coin_flip_morph_options(piece: Dictionary, morph) -> Dictionary:
	if typeof(morph) != TYPE_DICTIONARY:
		return {}
	var data: Dictionary = morph
	var kind := str(data.get("kind", ""))
	if kind != "grow" and kind != "shrink":
		return {}
	var t := clampf(float(data.get("t", 0.0)), 0.0, 1.0)
	if t <= 0.0:
		return {}
	if not EMBLEMS.supports_coin_flip_morph(_motif(piece)):
		return {}
	return {"kind": kind, "t": t}


static func _box(bg: Color, radius: int, border := Color(0, 0, 0, 0), border_width := 0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.border_width_left = border_width
	box.border_width_top = border_width
	box.border_width_right = border_width
	box.border_width_bottom = border_width
	box.corner_radius_top_left = radius
	box.corner_radius_top_right = radius
	box.corner_radius_bottom_left = radius
	box.corner_radius_bottom_right = radius
	box.anti_aliasing = true
	box.anti_aliasing_size = 1.0
	return box
