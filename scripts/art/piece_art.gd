extends RefCounted

## 棋子矢量美术：同一枚棋子在棋盘上用「令牌」样式，在商店里用「宽幅卡」样式。
## 只负责画，不读配置、不碰规则、不处理输入。所有尺寸按传入 rect 等比缩放。
##
## 每枚棋子由 data/pieces/*.json 的 visual.motif 选择徽记：
## blade / orb / brush / jade_sword / dragon / monkey / root。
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
const ART_ASSETS := preload("res://scripts/art/piece_art_assets.gd")
const ART_CLIP := preload("res://scripts/art/piece_art_clip.gd")
const MARKS := preload("res://scripts/art/piece_art_marks.gd")
const STAR_BADGE := preload("res://scripts/art/piece_star_badge.gd")
const ACTIVE_GLOW := preload("res://scripts/art/active_glow.gd")
const KEYWORD_STAMPS := preload("res://scripts/art/keyword_stamps.gd")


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


## 棋盘令牌：近整格方形漆牌 + 状态描边 + 徽记 + 星级点。
## opts: active(bool), sick(bool), first_strike(bool), ghost(bool), enemy(bool),
##       stealth(bool), keywords(Dictionary id→层数), font(Font)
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
	if art_visible:
		_draw_subject(
			canvas, center, r, s, art_clip, maxf(0.0, float(radius) - border), piece, pal, art_texture
		)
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
			rect.position + Vector2(s * 0.815, s * 0.185),
			s * 0.135,
			pal
		)

	# 关键词印章：画在烟雾与状态标记之上，任何盘面都保持可读。
	KEYWORD_STAMPS.draw(canvas, rect, s, opts.get("keywords", {}), pal)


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


## 商店宽卡：横向构图——左侧徽记圆牌、中间墨扫、右侧留白给名称与价格。
## 只画背景装饰；名称/费用文字仍由货位标签叠在上面。
static func draw_shop_banner(
	canvas: CanvasItem,
	rect: Rect2,
	piece: Dictionary,
	faction_color: Color,
	ui := 1.0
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

	if bg_texture != null:
		# 整卡背景图：铺满宽卡底层，圆牌/名称/价格/金线仍在上层；按圆角裁切并保留描金外框。
		canvas.draw_style_box(_box(pal["paper"], radius), rect)
		_draw_rounded_cover(canvas, bg_texture, rect, float(radius))
		canvas.draw_style_box(
			_box(Color(0.0, 0.0, 0.0, 0.0), radius, Color(pal["gold"], 0.55), border_w),
			rect
		)
	else:
		canvas.draw_style_box(
			_box(Color(pal["paper"], 0.86), radius, Color(pal["gold"], 0.34), border_w),
			rect
		)
		# 右侧淡墨底：宽卡比棋盘令牌更疏朗。
		canvas.draw_rect(
			Rect2(rect.position + Vector2(w * 0.30, 0.0), Vector2(w * 0.70, h)),
			Color(pal["face"], 0.05)
		)

	var medallion := rect.position + Vector2(h * 0.56, h * 0.5)
	var r := h * 0.34
	canvas.draw_circle(medallion, r * 1.16, Color(pal["face"], 0.10))
	canvas.draw_circle(medallion, r, pal["face"])
	if head_texture != null:
		# 商店圆牌头像：头部特写按圆形裁切铺满圆牌内侧，外圈描金保留在上层。
		_draw_circle_cover(canvas, head_texture, medallion, r * 0.86)
		canvas.draw_arc(medallion, r, 0.0, TAU, 40, pal["gold"], maxf(1.0, h * 0.045), true)
		canvas.draw_arc(
			medallion, r * 0.86, 0.0, TAU, 32,
			Color(pal["gold_light"], 0.60), maxf(1.0, h * 0.016), true
		)
	else:
		canvas.draw_arc(medallion, r, 0.0, TAU, 40, pal["gold"], maxf(1.0, h * 0.045), true)
		canvas.draw_arc(
			medallion, r * 0.84, 0.0, TAU, 32,
			Color(pal["gold_light"], 0.60), maxf(1.0, h * 0.016), true
		)
		_draw_emblem(canvas, medallion, r * 0.72, _motif(piece), pal, 1.0)

	# 从圆牌向右扫出的两笔墨痕。
	var sweep_y := rect.position.y + h * 0.5
	for i in range(2):
		var offset := float(i) * h * 0.20
		canvas.draw_arc(
			medallion + Vector2(h * 0.30, -h * 0.10 + offset),
			h * 0.72,
			PI * 1.62, PI * 1.98,
			20,
			Color(pal["rim"], 0.10 - float(i) * 0.03),
			maxf(1.0, h * 0.10), true
		)
	canvas.draw_line(
		Vector2(rect.position.x + h * 1.24, rect.position.y + h * 0.16),
		Vector2(rect.position.x + h * 1.24, rect.position.y + h * 0.84),
		Color(pal["gold"], 0.36), maxf(1.0, ui), true
	)

	# 右下角星级点；5 星多一道金环暗示。
	MARKS.draw_rarity(
		canvas,
		Vector2(rect.position.x + h * 0.56, rect.position.y + h * 0.89),
		h * 0.82,
		pal
	)
	if int(pal["rarity"]) >= 5:
		canvas.draw_arc(
			medallion, r * 1.05, PI * 1.10, PI * 1.90, 24,
			Color(pal["seal"], 0.85), maxf(1.0, h * 0.03), true
		)
	MARKS.draw_corner_flourish(canvas, rect.grow(-h * 0.10), h * 1.4, pal, false)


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


## 商店圆牌头像：按 cover 裁切进圆形（圆形外接正方形内铺满，四角被圆裁掉）。
static func _draw_circle_cover(
	canvas: CanvasItem, texture: Texture2D, center: Vector2, radius: float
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
		uvs.append(Vector2(
			(point.x - origin.x) / draw_size.x,
			(point.y - origin.y) / draw_size.y
		))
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
	texture: Texture2D
) -> void:
	if texture == null:
		_draw_emblem(canvas, center, r, _motif(piece), pal, 1.0)
		return
	var tex_size := texture.get_size()
	if tex_size.x <= 0.0 or tex_size.y <= 0.0:
		_draw_emblem(canvas, center, r, _motif(piece), pal, 1.0)
		return
	var box := s * TOKEN_ART_RATIO
	var fit := minf(box / tex_size.x, box / tex_size.y)
	var draw_size := tex_size * fit
	var dst := Rect2(center - draw_size * 0.5, draw_size)
	var clipped := ART_CLIP.clip_texture_rect(dst, clip_rect, clip_radius)
	var points: PackedVector2Array = clipped["points"]
	if points.size() >= 3:
		canvas.draw_colored_polygon(points, Color.WHITE, clipped["uvs"], texture)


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


static func _draw_emblem(canvas: CanvasItem, center: Vector2, r: float, motif: String, pal: Dictionary, detail: float) -> void:
	EMBLEMS.draw(canvas, center, r, motif, pal)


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
