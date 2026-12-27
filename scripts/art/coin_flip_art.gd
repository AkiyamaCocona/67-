extends RefCounted

## 铜钱抛掷的程序绘制：正面「正」/ 反面「反」，中央方孔、描金外环；
## 落地后叠一枚大字与倍率提示（如「×3」「÷3」）。纯表现层，无外部图片。
## 只读公开事件里的 result / multiplier_num / multiplier_den，不判定规则、不预测。
## 180° 视角只改格位：铜钱与文字都在棋盘本地坐标正向绘制，不随视角旋转。
## 朱砂大字「正 面 / 反 面」保持 #a64230；倍率字按倍率方向着色（×N 暖金 #f2c659 /
## ÷N 冷灰 #9fb0ab）+ 深墨描边（不按正/反分色、不按星级分档）。

const HEADS_GLYPH := "正"
const TAILS_GLYPH := "反"
const HEADS_LABEL := "正 面"
const TAILS_LABEL := "反 面"

const COPPER := Color("#b0843f")
const COPPER_LIGHT := Color("#d9b56b")
const COPPER_DARK := Color("#7a5526")
const GOLD := Color("#c8a45e")
const IVORY := Color("#f3ecd7")
const INK := Color("#242b24")
const SEAL := Color("#a64230")
## 倍率配色（方案 A「蛋裂金 / 石凝灰」）：放大态金、缩小态冷灰。
const GROW_TINT := Color("#f2c659")
const SHRINK_TINT := Color("#9fb0ab")

## FX 层（0.62 同帧起 0.15s 单程淡出，全部 ≤ 1.2 格）：
## 放大态外沿短脉冲金光 半径 0.98→1.10 格 + 6 粒金屑外飞；缩小态冷灰墨弧内收 1.20→1.06 格、
## α 0.5→0 + 4 粒灰屑下沉 0.12r 淡出（不做爆散/闪白/飞溅）。
const GROW_PULSE_START_CELLS := 0.98
const GROW_PULSE_END_CELLS := 1.10
const GROW_PULSE_ALPHA := 0.60
const GROW_FLECK_COUNT := 6
const GROW_FLECK_START_CELLS := 0.40
const GROW_FLECK_END_CELLS := 0.56
const SHRINK_ARC_START_CELLS := 1.20
const SHRINK_ARC_END_CELLS := 1.06
const SHRINK_ARC_ALPHA := 0.5
const SHRINK_FLECK_COUNT := 4
const SHRINK_FLECK_SINK_RATIO := 0.12
## 令牌徽记半径 / 令牌边长（与 piece_art.draw_board_token 的 r=s*0.285 同口径）。
const EMBLEM_RADIUS_RATIO := 0.285

static var _coin_font: SystemFont


## 仿宋字库（与定身术巨字 / 朱印同一族），单元测试无字体环境可回退。
static func coin_font() -> SystemFont:
	if _coin_font == null:
		var font := SystemFont.new()
		font.font_names = PackedStringArray([
			"FangSong", "仿宋", "STKaiti", "KaiTi", "Microsoft YaHei", "SimSun",
		])
		font.font_weight = 700
		_coin_font = font
	return _coin_font


static func is_heads(result: String) -> bool:
	return result == "heads"


## result -> 正面/反面大字。
static func glyph_for(result: String) -> String:
	return HEADS_GLYPH if is_heads(result) else TAILS_GLYPH


static func label_for(result: String) -> String:
	return HEADS_LABEL if is_heads(result) else TAILS_LABEL


## 倍率提示：den=1 显示「×N」、num=1 显示「÷N」；num/den 都 >1 时「×N/M」。
## num/den<=0 或 1/1 时返回空串（不显示无效倍率）。
static func multiplier_text(num: int, den: int) -> String:
	if num <= 0 or den <= 0:
		return ""
	if num == 1 and den == 1:
		return ""
	if den == 1:
		return "×%d" % num
	if num == 1:
		return "÷%d" % den
	return "×%d/%d" % [num, den]


## 倍率方向 → 字色：num>den 暖金 GROW_TINT；num<den 冷灰 SHRINK_TINT；1:1 / 非法回落 GOLD。
static func mult_color(num: int, den: int) -> Color:
	if num <= 0 or den <= 0 or num == den:
		return GOLD
	return GROW_TINT if num > den else SHRINK_TINT


## 铜钱位置 / 自转 / 半径 / 辉光：P0 上抛 1.5 圈 → P1 再转 0.5 圈落正（合计 2 圈，落定 squash=1）→ 余下保持。
static func coin_state(
	p: float, center: Vector2, from: Vector2, has_from: bool, cell: float
) -> Dictionary:
	var spin := 0.0
	var offset := Vector2.ZERO
	var radius := cell * 0.34
	var glow := 0.0
	if p < 0.35:
		var k := p / 0.35
		spin = k * TAU * 1.5
		var start: Vector2 = from if has_from else center + Vector2(0.0, cell * 0.9)
		offset = (start - center) * (1.0 - ease_out(k)) + Vector2(0.0, -cell * 0.55 * sin(PI * k))
		radius = lerpf(cell * 0.24, cell * 0.34, k)
	elif p < 0.62:
		var k := (p - 0.35) / (0.62 - 0.35)
		spin = TAU * 1.5 + k * PI
		offset = Vector2(0.0, -cell * 0.10 * (1.0 - ease_out(k)))
		glow = ease_out(k) * 0.7
	else:
		spin = TAU * 2.0
		glow = 0.7 * (1.0 - (p - 0.62) / (1.0 - 0.62)) + 0.3
	return {"spin": spin, "offset": offset, "radius": radius, "glow": glow}


static func ease_out(k: float) -> float:
	var value := clampf(k, 0.0, 1.0)
	return 1.0 - (1.0 - value) * (1.0 - value)


## 放大态 FX 层：外沿短脉冲金光 + 6 粒金屑外飞（k 0..1 单程淡出）。
static func draw_grow_pulse(canvas: CanvasItem, center: Vector2, cell: float, k: float) -> void:
	var eased := ease_out(k)
	var alpha := GROW_PULSE_ALPHA * (1.0 - k)
	var ring_r := cell * lerpf(GROW_PULSE_START_CELLS, GROW_PULSE_END_CELLS, eased)
	canvas.draw_arc(
		center, ring_r, 0.0, TAU, 48, Color(GROW_TINT, alpha), maxf(2.0, cell * 0.05), true
	)
	for i in range(GROW_FLECK_COUNT):
		var angle := TAU * float(i) / float(GROW_FLECK_COUNT) + 0.35
		var dir := Vector2(cos(angle), sin(angle))
		var dist := cell * lerpf(GROW_FLECK_START_CELLS, GROW_FLECK_END_CELLS, eased)
		var pos := center + dir * dist
		var size := maxf(1.0, cell * 0.035 * (1.0 - 0.35 * k))
		canvas.draw_circle(pos, size, Color(GROW_TINT, (1.0 - k) * 0.95))
		canvas.draw_circle(pos, size * 0.45, Color(GROW_TINT.lightened(0.35), 1.0 - k))


## 缩小态 FX 层：冷灰墨弧内收（两段留缺口）+ 4 粒灰屑下沉 0.12r 淡出。
static func draw_shrink_pulse(canvas: CanvasItem, center: Vector2, cell: float, k: float) -> void:
	var eased := ease_out(k)
	var alpha := SHRINK_ARC_ALPHA * (1.0 - k)
	var arc_r := cell * lerpf(SHRINK_ARC_START_CELLS, SHRINK_ARC_END_CELLS, eased)
	var width := maxf(2.0, cell * 0.045)
	canvas.draw_arc(center, arc_r, PI * 0.08, PI * 0.92, 30, Color(SHRINK_TINT, alpha), width, true)
	canvas.draw_arc(center, arc_r, PI * 1.08, PI * 1.92, 30, Color(SHRINK_TINT, alpha), width, true)
	var sink := cell * EMBLEM_RADIUS_RATIO * SHRINK_FLECK_SINK_RATIO * eased
	for i in range(SHRINK_FLECK_COUNT):
		var angle := TAU * float(i) / float(SHRINK_FLECK_COUNT) + PI * 0.25
		var base := center + Vector2(cos(angle), sin(angle)) * cell * 0.40
		canvas.draw_circle(
			base + Vector2(0.0, sink), maxf(1.0, cell * 0.030),
			Color(SHRINK_TINT, 0.55 * (1.0 - k))
		)


## 画一枚铜钱：center 中心、r 半径；spin 为翻面角（弧度），
## 横向压缩 abs(cos(spin)) 模拟绕竖轴翻转；glow 为落地辉光 0..1。
static func draw_coin(
	canvas: CanvasItem,
	center: Vector2,
	r: float,
	result: String,
	spin: float,
	glow := 0.0,
	font: Font = null
) -> void:
	if r < 4.0:
		return
	var face := is_heads(result)
	var squash := clampf(absf(cos(spin)), 0.14, 1.0)
	canvas.draw_circle(center, r * 1.28, Color(GOLD.r, GOLD.g, GOLD.b, 0.08 + glow * 0.30))
	# 铜钱本体：横向压缩模拟翻面；落地 squash=1 时字形正向。
	canvas.draw_set_transform_matrix(
		Transform2D().translated(center).scaled(Vector2(squash, 1.0))
	)
	canvas.draw_circle(Vector2.ZERO, r, COPPER_DARK)
	canvas.draw_circle(Vector2.ZERO, r * 0.96, COPPER)
	canvas.draw_arc(Vector2.ZERO, r * 0.96, 0.0, TAU, 36, GOLD, maxf(1.5, r * 0.10), true)
	canvas.draw_arc(Vector2.ZERO, r * 0.80, 0.0, TAU, 32, COPPER_LIGHT, maxf(1.0, r * 0.05), true)
	# 中央方孔。
	var hole := PackedVector2Array([
		Vector2(-r * 0.30, -r * 0.30), Vector2(r * 0.30, -r * 0.30),
		Vector2(r * 0.30, r * 0.30), Vector2(-r * 0.30, r * 0.30),
	])
	canvas.draw_colored_polygon(hole, INK)
	var hole_edge := PackedVector2Array(hole)
	hole_edge.append(hole[0])
	canvas.draw_polyline(hole_edge, GOLD, maxf(1.0, r * 0.045), true)
	# 面纹四字：正面实心金点，反面空心描金（翻面时可辨正反）。
	for i in range(4):
		var angle := TAU * float(i) / 4.0 + PI * 0.25
		var mark := Vector2(cos(angle), sin(angle)) * r * 0.58
		if face:
			canvas.draw_circle(mark, r * 0.085, COPPER_LIGHT)
			canvas.draw_circle(mark, r * 0.038, GOLD)
		else:
			canvas.draw_arc(
				mark, r * 0.075, 0.0, TAU, 12, COPPER_LIGHT, maxf(1.0, r * 0.028), true
			)
	if font != null and r >= 14.0:
		var size := maxf(9.0, r * 0.34)
		canvas.draw_string(
			font, Vector2(-r * 0.18, r * 0.66), glyph_for(result),
			HORIZONTAL_ALIGNMENT_LEFT, r * 0.40, size, IVORY
		)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)


## 落地大字 / 倍率字排版（纯几何，供绘制与单测）：draw_string 的 x 是文本盒**左缘**，
## 水平居中必须以 center.x 为盒中心 → text_x = center.x - width/2，文本盒 [text_x, text_x + width]。
## 返回 box（以 center.x 为水平中心的文本盒）、label_pos / mult_pos（均为左缘锚点）与字号。
static func result_text_layout(center: Vector2, width: float) -> Dictionary:
	var text_x := center.x - width * 0.5
	var label_size := maxf(12.0, width * 0.26)
	var mult_size := maxf(11.0, width * 0.20)
	return {
		"box": Rect2(text_x, center.y, width, width * 0.80),
		"text_x": text_x,
		"label_pos": Vector2(text_x, center.y + width * 0.42),
		"mult_pos": Vector2(text_x, center.y + width * 0.72),
		"label_size": label_size,
		"mult_size": mult_size,
	}


## 落地大字 + 倍率提示：center 为铜钱中心（文字组以 center.x 水平居中）；
## alpha 控制淡入淡出。正/反面朱砂大字保持 #a64230；倍率字用 mult_color（默认 GOLD）+ 深墨描边。
static func draw_result(
	canvas: CanvasItem,
	center: Vector2,
	width: float,
	result: String,
	mult: String,
	alpha: float,
	font: Font = null,
	mult_color: Color = GOLD
) -> void:
	if font == null or alpha <= 0.001 or width <= 0.0:
		return
	var a := clampf(alpha, 0.0, 1.0)
	var layout := result_text_layout(center, width)
	var seal_color := Color(SEAL.r, SEAL.g, SEAL.b, a)
	canvas.draw_string(
		font, layout["label_pos"], label_for(result),
		HORIZONTAL_ALIGNMENT_CENTER, width, float(layout["label_size"]), seal_color
	)
	if mult != "":
		var color := Color(mult_color.r, mult_color.g, mult_color.b, a)
		var fs := float(layout["mult_size"])
		var pos: Vector2 = layout["mult_pos"]
		var outline := maxi(2, int(round(fs * 0.12)))
		canvas.draw_string_outline(
			font, pos, mult, HORIZONTAL_ALIGNMENT_CENTER, width, int(round(fs)),
			outline, Color(INK, a)
		)
		canvas.draw_string(
			font, pos, mult, HORIZONTAL_ALIGNMENT_CENTER, width, fs, color
		)
