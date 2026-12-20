extends RefCounted

## 身外化身表现纯函数与程序绘制（2026-12-20）。
## - 分身识别只读公开字段 units[].shenwai_caster_id，不硬编码棋子 id；
## - 令牌右上小朱印「分」+ 略淡墨色描边，纯程序绘制，不进状态印章容器；
## - 召唤 / 移动 / 消散 FX 的几何与绘制，路径点数固定、不随帧数增长；
## - 180° 只由棋盘把逻辑格映射到屏幕格，本文件不旋转任何图案 / 文字。

const SUMMON_DURATION := 0.90
const MOVE_DURATION := 0.30
const DISPEL_DURATION := 0.25
const ATTACK_DURATION := 0.40

## 表现队列 estimate（比实际动画略长，超时由队列 TIMEOUT_PAD 兜底）。
const SUMMON_ESTIMATE := 1.00
const MOVE_ESTIMATE := 0.40
const DISPEL_ESTIMATE := 0.35
const ATTACK_ESTIMATE := 0.50

const INK := Color("#3f493f")
const VERMILION := Color("#a64230")
const GOLD := Color("#c8a45e")
const PAPER := Color("#f0e4c8")

const LIGHT_POINTS := 16
const SEAL_TEXT := "分"


## 是否分身：只读公开 shenwai_caster_id（施法猴哥 unit_id），空串即普通单位。
static func is_clone(unit) -> bool:
	return caster_id_of(unit) != ""


## 是否属于指定施法者的分身。
static func is_clone_of(unit, caster_id: String) -> bool:
	if caster_id == "":
		return false
	return caster_id_of(unit) == caster_id


static func caster_id_of(unit) -> String:
	if unit == null:
		return ""
	var raw: Variant = unit.get("shenwai_caster_id")
	if typeof(raw) == TYPE_STRING:
		return raw
	return ""


## 某方棋盘上仍存活的分身数（共享契约：分身并入 units[]）。
static func side_clone_count(state, side: String) -> int:
	if state == null or not state.has_method("get_units"):
		return 0
	var count := 0
	for unit in state.get_units():
		if unit == null or str(unit.side) != side:
			continue
		if is_clone(unit) and bool(unit.is_alive()):
			count += 1
	return count


## 分身令牌右上小朱印矩形：与左上「变」印镜像，避开召唤失调沙漏（分身无沙漏）。
static func seal_rect(rect: Rect2) -> Rect2:
	var s := minf(rect.size.x, rect.size.y)
	var pad := s * 0.075
	var w := maxf(16.0, s * 0.22)
	var h := maxf(12.0, s * 0.20)
	return Rect2(
		rect.position + Vector2(rect.size.x - pad - w, pad), Vector2(w, h)
	)


## 令牌「分」印 + 淡墨描边：调用方负责只在 TOKEN 模式、分身单位上调用。
static func draw_token_seal(canvas: Control, rect: Rect2, font: Font) -> void:
	var s := minf(rect.size.x, rect.size.y)
	if s < 6.0:
		return
	_draw_soft_border(canvas, rect, s)
	_draw_seal(canvas, rect, font, s)


static func _draw_soft_border(canvas: Control, rect: Rect2, s: float) -> void:
	# 比猴哥本体略淡的墨色描边：沿令牌内框一笔细线，不遮徽记 / HP / ATK。
	var inset := maxf(1.0, s * 0.03)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	box.border_color = Color(INK.r, INK.g, INK.b, 0.30)
	var w := maxi(1, int(round(s * 0.012)))
	box.border_width_left = w
	box.border_width_top = w
	box.border_width_right = w
	box.border_width_bottom = w
	var r := maxi(2, int(round(s * 0.10)))
	box.corner_radius_top_left = r
	box.corner_radius_top_right = r
	box.corner_radius_bottom_left = r
	box.corner_radius_bottom_right = r
	canvas.draw_style_box(box, rect.grow(-inset))


static func _draw_seal(canvas: Control, rect: Rect2, font: Font, s: float) -> void:
	var seal := seal_rect(rect)
	var box := StyleBoxFlat.new()
	box.bg_color = VERMILION
	box.border_color = GOLD
	box.border_width_left = maxi(1, int(round(s * 0.012)))
	box.border_width_top = maxi(1, int(round(s * 0.012)))
	box.border_width_right = maxi(1, int(round(s * 0.012)))
	box.border_width_bottom = maxi(1, int(round(s * 0.012)))
	var r := maxi(2, int(round(s * 0.035)))
	box.corner_radius_top_left = r
	box.corner_radius_top_right = r
	box.corner_radius_bottom_left = r
	box.corner_radius_bottom_right = r
	canvas.draw_style_box(box, seal)
	if font == null:
		return
	var fs := maxi(8, int(round(s * 0.16)))
	var tw := font.get_string_size(SEAL_TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var baseline := seal.position.y + seal.size.y * 0.5 \
		+ (font.get_ascent(fs) - font.get_descent(fs)) * 0.5
	canvas.draw_string(
		font,
		Vector2(seal.position.x + (seal.size.x - tw) * 0.5, baseline),
		SEAL_TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, PAPER
	)


## 动画归一化进度 0..1。
static func phase(t: float, duration: float) -> float:
	if duration <= 0.0:
		return 1.0
	return clampf(t / duration, 0.0, 1.0)


## 召唤金光散出路径：施法者 → 各落点，固定 LIGHT_POINTS 个金点，确定性。
static func summon_light_points(
	caster: Vector2, clones: Array, p: float
) -> Array:
	var out: Array = []
	if clones.is_empty():
		return out
	for i in LIGHT_POINTS:
		var idx := i % clones.size()
		var target: Vector2 = clones[idx]
		var frac := float(i) / float(maxi(1, LIGHT_POINTS - 1))
		var along := clampf(p * 1.6 - frac * 0.6, 0.0, 1.0)
		out.append(caster.lerp(target, along))
	return out


static func draw_summon(
	canvas: Control, t: float, caster: Vector2, clones: Array, font: Font
) -> void:
	var p := phase(t, SUMMON_DURATION)
	# 0–0.15 结印：施法者脚下双层金环。
	if p <= 0.17:
		var k := p / 0.17
		canvas.draw_arc(caster, 24.0 * (0.6 + 0.4 * k), 0.0, TAU * k, 24, GOLD, 2.0, true)
		canvas.draw_arc(caster, 15.0, 0.0, TAU, 20,
			Color(GOLD.r, GOLD.g, GOLD.b, 0.5), 1.0, true)
	# 0.15–0.60 金光散出：固定数量金点沿施法者→落点弧线。
	var points := summon_light_points(caster, clones, clampf((p - 0.15) / 0.45, 0.0, 1.0))
	for point in points:
		canvas.draw_circle(point, 2.2, Color(GOLD.r, GOLD.g, GOLD.b, 0.85))
	# 0.60–1.00 落格回弹：每个落点金环由大收小。
	var land := clampf((p - 0.60) / 0.40, 0.0, 1.0)
	if land > 0.0:
		for cell in clones:
			var r := 26.0 * (1.0 - 0.55 * land) + 4.0 * sin(land * PI)
			canvas.draw_arc(cell, r, 0.0, TAU, 24,
				Color(GOLD.r, GOLD.g, GOLD.b, 0.9 * (1.0 - land * 0.5)), 2.0, true)
	if font != null and p >= 0.60:
		var label := "分 身"
		var fs := 14
		var tw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		canvas.draw_string(
			font, caster + Vector2(-tw * 0.5, -34.0 * (1.0 - land)),
			label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
			Color(GOLD.r, GOLD.g, GOLD.b, 1.0 - land)
		)


static func draw_move(
	canvas: Control, t: float, from: Vector2, to: Vector2
) -> void:
	var p := phase(t, MOVE_DURATION)
	var ghost := from.lerp(to, p)
	var alpha := 0.55 * (1.0 - p)
	canvas.draw_circle(ghost, 11.0, Color(GOLD.r, GOLD.g, GOLD.b, alpha * 0.35))
	canvas.draw_arc(ghost, 13.0 * (1.0 - 0.3 * p), 0.0, TAU, 18,
		Color(GOLD.r, GOLD.g, GOLD.b, alpha), 1.5, true)
	if p > 0.75:
		var dust := clampf((p - 0.75) / 0.25, 0.0, 1.0)
		canvas.draw_arc(to, 6.0 + 16.0 * dust, 0.0, TAU, 16,
			Color(INK.r, INK.g, INK.b, 0.28 * (1.0 - dust)), 1.0, true)


static func draw_dispel(canvas: Control, t: float, center: Vector2) -> void:
	var p := phase(t, DISPEL_DURATION)
	for i in LIGHT_POINTS:
		var ang := TAU * float(i) / float(LIGHT_POINTS)
		var radius := 6.0 + 26.0 * p
		var point := center + Vector2(cos(ang), sin(ang)) * radius
		canvas.draw_circle(point, 1.8 + (1.0 - p) * 1.2,
			Color(GOLD.r, GOLD.g, GOLD.b, 0.8 * (1.0 - p)))
	canvas.draw_arc(center, 10.0 + 20.0 * p, 0.0, TAU, 20,
		Color(GOLD.r, GOLD.g, GOLD.b, 0.7 * (1.0 - p)), 1.5, true)
