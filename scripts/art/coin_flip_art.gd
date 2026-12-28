extends RefCounted

## 铜钱抛掷的程序绘制：正面「卵阳」（正放方孔 + 阳文圆珠）/ 反面「石阴」（菱形孔 + 断环
## + 残石缺口 + 碎三角 + 裂纹），两面美术区分在 coin_flip_face_art.gd（方案 A，纯程序绘制，无外部图片）；
## 翻面（D1–D3）：face_at/squash_for 由 spin 推出（不水平镜像），heads 4 半圈 / tails 5 半圈；
## 侧壁在 coin_flip_rim_art.gd。本文件保留调度 / 轨迹 / 落地大字与倍率提示 / FX 脉冲。
## 只读公开事件里的 result / multiplier_num / multiplier_den，不判定规则、不预测。
## 180° 视角只改格位：铜钱与文字都在棋盘本地坐标正向绘制，不随视角旋转。
## 朱砂大字「正 面 / 反 面」保持 #a64230；倍率字按倍率方向着色（×N 暖金 #f2c659 /
## ÷N 冷灰 #9fb0ab）+ 深墨描边（不按正/反分色、不按星级分档）。

const FACE := preload("res://scripts/art/coin_flip_face_art.gd")
const RIM := preload("res://scripts/art/coin_flip_rim_art.gd")

const HEADS_GLYPH := "正"
const TAILS_GLYPH := "反"
const HEADS_LABEL := "正 面"
const TAILS_LABEL := "反 面"

const COPPER := FACE.COPPER
const COPPER_LIGHT := FACE.COPPER_LIGHT
const COPPER_DARK := FACE.COPPER_DARK
const COPPER_TAILS := FACE.COPPER_TAILS
const GOLD := FACE.GOLD
const IVORY := FACE.IVORY
const INK := FACE.INK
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
## 铜钱半径 = 瓷砖宽 × 0.38（原 0.34 → 放大；直径 0.76 格 ≤ 0.8 格上限，留边不越 1 格）。
const COIN_RADIUS_RATIO := 0.38
## 起飞起点半径比例（相对落地半径；原 0.24/0.34）。
const COIN_LAUNCH_RATIO := 0.70
## 铜钱本地时间点（绝对秒；总时长 1.15s 下仍保持这些时刻不变）。
const TOSS_END := 0.35
const LAND_END := 0.62
## 翻面（D1–D3）：cos(spin)≥0 → heads 否则 tails；横向压扁 abs(cos)（下限 0.14，不镜像）。
const FLIP_HALF_TURNS_HEADS := 4
const FLIP_HALF_TURNS_TAILS := 5
const COIN_MIN_SQUASH := 0.14
## squash 低于该值时跳过面内「正 / 反」小字（避免压瘪的字一闪）。
const GLYPH_HIDE_SQUASH := 0.35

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


## 翻面半圈数（D2）：heads 4（2.0 圈）/ tails 5（2.5 圈）。
static func flip_half_turns(result: String) -> int:
	return FLIP_HALF_TURNS_HEADS if is_heads(result) else FLIP_HALF_TURNS_TAILS


## 翻面角 θ（D2/D3，绝对秒、匀速）：P0 0–0.35 从 0 到 (H−1)π；P1 0.35–0.62 到 Hπ；≥0.62 恒 Hπ。
## H = flip_half_turns(result)：0.35 全宽且为非结果面；0.485 过边立；0.62 全宽且为结果面。
static func spin_angle(time: float, result: String) -> float:
	var h := float(flip_half_turns(result))
	var h0 := h - 1.0
	if time <= 0.0:
		return 0.0
	if time < TOSS_END:
		return h0 * PI * (time / TOSS_END)
	if time < LAND_END:
		return h0 * PI + PI * ((time - TOSS_END) / (LAND_END - TOSS_END))
	return h * PI


## 角度 → 可见面（D1）：cos(spin) ≥ 0 为正面，否则反面。
static func face_at(spin: float) -> String:
	return "heads" if cos(spin) >= 0.0 else "tails"


## 角度 → 横向压扁（D1）：abs(cos(spin)) 夹在 [COIN_MIN_SQUASH, 1.0]；不水平镜像。
static func squash_for(spin: float) -> float:
	return clampf(absf(cos(spin)), COIN_MIN_SQUASH, 1.0)


## squash 足够大才画铜钱内小字（< GLYPH_HIDE_SQUASH 跳过，避免压瘪的字一闪）。
static func glyph_visible(squash: float) -> bool:
	return squash >= GLYPH_HIDE_SQUASH


## 铜钱位置 / 自转 / 半径 / 辉光（time 为绝对秒，与 1.15s 总时长解耦）：
## 位置 P0 0–0.35 上抛 → P1 0.35–0.62 落定（squash=1）→ 余下保持；spin 见 spin_angle，face 见 face_at。
static func coin_state(
	time: float, center: Vector2, from: Vector2, has_from: bool, cell: float, result := "heads"
) -> Dictionary:
	var spin := spin_angle(time, result)
	var offset := Vector2.ZERO
	var radius := cell * COIN_RADIUS_RATIO
	var glow := 0.0
	if time < TOSS_END:
		var k := time / TOSS_END
		var start: Vector2 = from if has_from else center + Vector2(0.0, cell * 0.9)
		offset = (start - center) * (1.0 - ease_out(k)) + Vector2(0.0, -cell * 0.55 * sin(PI * k))
		radius = lerpf(cell * COIN_RADIUS_RATIO * COIN_LAUNCH_RATIO, cell * COIN_RADIUS_RATIO, k)
	elif time < LAND_END:
		var k := (time - TOSS_END) / (LAND_END - TOSS_END)
		offset = Vector2(0.0, -cell * 0.10 * (1.0 - ease_out(k)))
		glow = ease_out(k) * 0.7
	else:
		glow = 0.7 * (1.0 - clampf((time - LAND_END) / (1.0 - LAND_END), 0.0, 1.0)) + 0.3
	return {"spin": spin, "face": face_at(spin), "offset": offset, "radius": radius, "glow": glow}


static func ease_out(k: float) -> float:
	var value := clampf(k, 0.0, 1.0)
	return 1.0 - (1.0 - value) * (1.0 - value)


## 放大态 FX 层：外沿短脉冲金光 + 6 粒金屑外飞（k 0..1 单程淡出；alpha 为整体淡出）。
static func draw_grow_pulse(
	canvas: CanvasItem, center: Vector2, cell: float, k: float, alpha := 1.0
) -> void:
	var eased := ease_out(k)
	var a := alpha
	var ring_r := cell * lerpf(GROW_PULSE_START_CELLS, GROW_PULSE_END_CELLS, eased)
	canvas.draw_arc(
		center, ring_r, 0.0, TAU, 48, Color(GROW_TINT, GROW_PULSE_ALPHA * (1.0 - k) * a),
		maxf(2.0, cell * 0.05), true
	)
	for i in range(GROW_FLECK_COUNT):
		var angle := TAU * float(i) / float(GROW_FLECK_COUNT) + 0.35
		var dir := Vector2(cos(angle), sin(angle))
		var dist := cell * lerpf(GROW_FLECK_START_CELLS, GROW_FLECK_END_CELLS, eased)
		var pos := center + dir * dist
		var size := maxf(1.0, cell * 0.035 * (1.0 - 0.35 * k))
		canvas.draw_circle(pos, size, Color(GROW_TINT, (1.0 - k) * 0.95 * a))
		canvas.draw_circle(pos, size * 0.45, Color(GROW_TINT.lightened(0.35), (1.0 - k) * a))


## 缩小态 FX 层：冷灰墨弧内收（两段留缺口）+ 4 粒灰屑下沉 0.12r 淡出。
static func draw_shrink_pulse(
	canvas: CanvasItem, center: Vector2, cell: float, k: float, alpha := 1.0
) -> void:
	var eased := ease_out(k)
	var a := alpha
	var arc_r := cell * lerpf(SHRINK_ARC_START_CELLS, SHRINK_ARC_END_CELLS, eased)
	var width := maxf(2.0, cell * 0.045)
	var color := Color(SHRINK_TINT, SHRINK_ARC_ALPHA * (1.0 - k) * a)
	canvas.draw_arc(center, arc_r, PI * 0.08, PI * 0.92, 30, color, width, true)
	canvas.draw_arc(center, arc_r, PI * 1.08, PI * 1.92, 30, color, width, true)
	var sink := cell * EMBLEM_RADIUS_RATIO * SHRINK_FLECK_SINK_RATIO * eased
	for i in range(SHRINK_FLECK_COUNT):
		var angle := TAU * float(i) / float(SHRINK_FLECK_COUNT) + PI * 0.25
		var base := center + Vector2(cos(angle), sin(angle)) * cell * 0.40
		canvas.draw_circle(
			base + Vector2(0.0, sink), maxf(1.0, cell * 0.030),
			Color(SHRINK_TINT, 0.55 * (1.0 - k) * a)
		)


## 画一枚铜钱：center 中心、r 半径；spin 为翻面角（弧度，面/按压/字全部由 spin 推出，不再收 result）。
## 绘制顺序：辉光 → 压扁的面纹（不镜像）→ 侧壁（最上层，squash 进入 0.45..0.20 时渐显）。
static func draw_coin(
	canvas: CanvasItem,
	center: Vector2,
	r: float,
	spin: float,
	glow := 0.0,
	font: Font = null,
	alpha := 1.0
) -> void:
	if r < 4.0 or alpha <= 0.001:
		return
	var face_result := face_at(spin)
	var squash := squash_for(spin)
	canvas.draw_circle(
		center, r * 1.28, Color(GOLD.r, GOLD.g, GOLD.b, (0.08 + glow * 0.30) * alpha)
	)
	# 铜钱本体：绕自身中心横向压缩模拟翻面（不镜像；落地 squash=1 时字形正向）。
	# 注意不能用 Transform2D().translated(center).scaled(...)：scaled() 会把原点也乘上 squash，
	# 导致翻面中铜钱横向漂移（必须显式以 center 为原点、只缩放 x 轴基向量）。
	canvas.draw_set_transform_matrix(Transform2D(Vector2(squash, 0.0), Vector2(0.0, 1.0), center))
	var glyph := glyph_for(face_result) if glyph_visible(squash) else ""
	FACE.draw_face(canvas, r, is_heads(face_result), glyph, font, alpha)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
	RIM.draw_rim(canvas, center, r, squash, alpha)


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
