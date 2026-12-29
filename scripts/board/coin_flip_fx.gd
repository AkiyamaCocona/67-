extends Control

## 铜钱抛掷一次性表现节点（纯视图）：1.350s、不可跳过；与攻击/技能共用同一表现队列。
## 时间轴（D1–D8 + 结果文字醒目化，总时长 1.35s；其余时间点全不动）：
##   P0 0–0.35 上抛·起势：铜钱自掷骰方令牌边缘朝目标起飞（board.unit_edge_point），匀速转到 (H−1)π
##     （heads H=4 → 3π；tails H=5 → 4π；两结果面/宽度采样一致、不提前泄露）；
##   P1 0.35–0.62 落地翻面：匀速转到 Hπ（0.485 过边立·侧壁渐显；0.62 全宽且为结果面）；
##   P2 0.62 同帧：结果组（避让摆放的半透明宣纸小牌 + 单行倍率字）0.62–0.66 淡入、0.66–1.26 全显 0.60s、
##     1.26–1.35 淡出；0.62–0.70 pop 0.90→1.05、0.70–0.82→1.00，0.62–0.72 自下 +0.045w 上浮归 0；
##     FX 层外沿脉冲 / 碎屑（0.15s 单程淡出，半径均 ≤1.2 格）；令牌形变 0.62–0.72 ease-out 0→1 峰值；
##   P3 0.72–1.00 收势：morph_t 0.72–0.94 cubic InOut 回 0（0.94 完全复原）、0.88–1.00 铜钱/FX 淡出到 0；
##   P4 1.00–1.35 结果尾段：铜钱/FX 已透明，结果组保持全显到 1.26、1.26–1.35 淡出，1.35 释放。
## 令牌形变（方案 A「蛋裂金 / 石凝灰」）：只改掷骰方卵神令牌内部徽记像素（由 PieceView 按 motif 分发），
## 不动语义边框 / Control 变换；FX 层脉冲只画在本节点（z 高于棋子），非常驻呼吸、不晃屏/不闪白。
## FX 层参数单一来源在 coin_flip_art.gd：grow 金环 0.98→1.10 格 + 6 金屑；shrink 冷灰墨弧 1.20→1.06 格 + 4 灰屑。
## 数据全部来自公开事件（result / multiplier_num / multiplier_den），不读规则、不改状态、不预测。
## 180° 只改目标格子位置，铜钱、文字、裂纹全部正向、不随视角旋转。

const ART := preload("res://scripts/art/coin_flip_art.gd")
const RESULT := preload("res://scripts/art/coin_flip_result_art.gd")
const PLACEMENT := preload("res://scripts/art/coin_flip_result_placement.gd")

## 总时长 1.35s（用户拍板全显 +50%）：结果组全显保持到 1.26（0.66 起满 0.60s）后 0.09s 淡出。
const DURATION := 1.35
const TOSS_END := 0.35
const LAND_END := 0.62
const PEAK_END := 0.72
## 形变完全复原时刻（0.94 后 morph_t=0，原徽记复原）。
const MORPH_RESTORE_END := 0.94
## 铜钱与 FX 淡出区间（0.88 → 1.00，语义不变；与结果组 alpha 解耦）。
const FADE_START := 0.88
const FADE_END := 1.0
## 结果组独立时间轴：0–0.62 恒 0；0.62–0.66 淡入；0.66–1.26 恒 1（全显 0.60s）；1.26–1.35 淡出。
const RESULT_FADE_IN_START := 0.62
const RESULT_FADE_IN_END := 0.66
const RESULT_HOLD_END := 1.26

## morph_t 时间轴（D6 M2-甲）：0–0.62 恒 0；0.62–0.72 ease-out 0→1 峰值；0.72–0.94 cubic InOut 1→0。
const MORPH_PEAK_T := 1.0

## FX 层脉冲 / 碎屑：0.62 同帧起 0.15s 单程淡出。
const FX_START := LAND_END
const FX_SPAN := 0.15
## 放大态外沿短脉冲金光 / 缩小态冷灰墨弧与碎屑参数：单一来源在 coin_flip_art.gd（此处别名供读取）。
const GROW_PULSE_START_CELLS := ART.GROW_PULSE_START_CELLS
const GROW_PULSE_END_CELLS := ART.GROW_PULSE_END_CELLS
const GROW_PULSE_ALPHA := ART.GROW_PULSE_ALPHA
const GROW_FLECK_COUNT := ART.GROW_FLECK_COUNT
const GROW_FLECK_START_CELLS := ART.GROW_FLECK_START_CELLS
const GROW_FLECK_END_CELLS := ART.GROW_FLECK_END_CELLS
const SHRINK_ARC_START_CELLS := ART.SHRINK_ARC_START_CELLS
const SHRINK_ARC_END_CELLS := ART.SHRINK_ARC_END_CELLS
const SHRINK_ARC_ALPHA := ART.SHRINK_ARC_ALPHA
const SHRINK_FLECK_COUNT := ART.SHRINK_FLECK_COUNT
const SHRINK_FLECK_SINK_RATIO := ART.SHRINK_FLECK_SINK_RATIO
const EMBLEM_RADIUS_RATIO := ART.EMBLEM_RADIUS_RATIO

var _board = null
## 铜钱落点格心（对方单位格，局部坐标）：铜钱飞行围绕它；结果牌在其附近空位避让摆放。
var _center := Vector2.ZERO
## 令牌形变外沿 FX（金光脉冲 / 冷灰墨弧 / 金屑 / 灰屑）中心 = 掷骰方令牌中心（局部坐标）。
var _pulse_center := Vector2.ZERO
var _from := Vector2.ZERO
var _has_from := false
var _cell := 64.0
var _result := "heads"
var _mult := ""
var _mult_color := ART.MULT_FALLBACK_INK
var _morph_unit_id := ""
var _morph_kind := ""
## 结果牌避让快照（局部坐标）：play 时从棋盘公开单位视图采集一次（同一条表现队列串行，不会并发）。
var _blocked_rects: Array = []
var _board_rect := Rect2()
var _plate_rect := Rect2()
var _t := 0.0
var _playing := false


## 按倍率方向判态：num>den 放大态 grow；num<den 缩小态 shrink；1:1 / 非法不形变（""）。
static func morph_kind_for(num: int, den: int) -> String:
	if num <= 0 or den <= 0 or num == den:
		return ""
	return "grow" if num > den else "shrink"


## 形变时间轴（D6 M2-甲）：0–0.62 恒 0；0.62–0.72 ease-out 0→1.0 峰值；0.72–0.94 cubic InOut → 0（复原）。
static func morph_t_at(time: float) -> float:
	if time <= LAND_END or time >= MORPH_RESTORE_END:
		return 0.0
	if time < PEAK_END:
		var k := (time - LAND_END) / (PEAK_END - LAND_END)
		return MORPH_PEAK_T * _ease_out(k)
	var u := clampf((time - PEAK_END) / (MORPH_RESTORE_END - PEAK_END), 0.0, 1.0)
	return MORPH_PEAK_T * (1.0 - _cubic_in_out(u))


## 0.88–1.00 铜钱与 FX 淡出（1 → 0）；1.00 之后恒 0（不再随 DURATION 延长）。
static func fade_alpha(time: float) -> float:
	if time <= FADE_START:
		return 1.0
	if time >= FADE_END:
		return 0.0
	return clampf((FADE_END - time) / (FADE_END - FADE_START), 0.0, 1.0)


## 结果组（宣纸小牌 + 单行倍率字）独立 alpha：0–0.62 恒 0；0.62–0.66 线性 0→1；
## 0.66–1.26 恒 1（全显 0.60s）；1.26–1.35 线性 1→0。
static func result_alpha(time: float) -> float:
	if time <= RESULT_FADE_IN_START or time >= DURATION:
		return 0.0
	if time < RESULT_FADE_IN_END:
		return clampf(
			(time - RESULT_FADE_IN_START) / (RESULT_FADE_IN_END - RESULT_FADE_IN_START), 0.0, 1.0
		)
	if time <= RESULT_HOLD_END:
		return 1.0
	return clampf((DURATION - time) / (DURATION - RESULT_HOLD_END), 0.0, 1.0)


static func _ease_out(k: float) -> float:
	var value := clampf(k, 0.0, 1.0)
	return 1.0 - (1.0 - value) * (1.0 - value)


static func _cubic_in_out(k: float) -> float:
	var u := clampf(k, 0.0, 1.0)
	if u < 0.5:
		return 4.0 * u * u * u
	var v := -2.0 * u + 2.0
	return 1.0 - v * v * v * 0.5


func _ready() -> void:
	name = "CoinFlipFX"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = 8
	set_process(false)


## board_global / from_global 为全局坐标，board 负责转成特效层局部坐标（含 180° 翻转后的格位）。
## opts: {"morph_unit_id": String, "morph_kind": "grow"/"shrink"/"", "num": int, "den": int}
## 缺省兼容旧调用（无形变 / 回落深版墨色倍率）。
func play(
	board,
	cell_global: Vector2,
	cell_size: float,
	result: String,
	mult: String,
	from_global := Vector2(-1.0, -1.0),
	opts := {}
) -> void:
	var inv := get_global_transform().affine_inverse()
	_board = board
	_center = inv * cell_global
	_has_from = from_global.x >= 0.0 and from_global.y >= 0.0
	if _has_from:
		_from = inv * from_global
	_cell = maxf(28.0, cell_size)
	_result = result
	_mult = mult
	var kind := str(opts.get("morph_kind", ""))
	_morph_kind = kind if kind == "grow" or kind == "shrink" else ""
	_morph_unit_id = str(opts.get("morph_unit_id", ""))
	var num := int(opts.get("num", 1))
	var den := int(opts.get("den", 1))
	_pulse_center = _center
	if _morph_unit_id != "" and is_instance_valid(_board) and _board.has_method("unit_global_center"):
		var pulse_global: Vector2 = _board.unit_global_center(_morph_unit_id)
		if pulse_global != Vector2.ZERO:
			_pulse_center = inv * pulse_global
	_mult_color = ART.mult_color(num, den)
	if opts.has("mult_color") and typeof(opts["mult_color"]) == TYPE_COLOR:
		_mult_color = opts["mult_color"]
	# 结果牌避让：采集当前所有棋子视图矩形（含 180° 翻转后的全局位置），选定不遮挡棋子的牌位。
	_blocked_rects = PLACEMENT.collect_blocked_local(_board, inv, _cell)
	_board_rect = PLACEMENT.collect_board_rect_local(_board, inv)
	_plate_rect = PLACEMENT.place_result_plate(
		_center, _cell, _blocked_rects, _board_rect
	)["rect"]
	_t = 0.0
	_playing = true
	modulate = Color(1, 1, 1, 1)
	set_process(true)
	queue_redraw()


func duration() -> float:
	return DURATION


func is_playing() -> bool:
	return _playing


## 重赛 / 返回大厅 / 清空：静默清理（先复原令牌形变再释放，不走倒计时）。
func cancel_play() -> void:
	_clear_morph()
	_playing = false
	set_process(false)
	_blocked_rects.clear()
	_plate_rect = Rect2()
	if is_inside_tree():
		queue_free()


func _process(delta: float) -> void:
	if not _playing:
		return
	_t += delta
	if _t >= DURATION:
		_t = DURATION
		_clear_morph()
		_playing = false
		set_process(false)
		queue_free()
		return
	_apply_morph()
	queue_redraw()


## 逐帧把公开事件时间轴下的形变写进掷骰方令牌视图（视图按 motif 分发绘制；t→0 即复原）。
func _apply_morph() -> void:
	if _morph_kind == "" or _morph_unit_id == "":
		return
	var view = _morph_view()
	if view == null:
		return
	var t := morph_t_at(_t)
	if t <= 0.0:
		if view.has_method("clear_morph"):
			view.clear_morph()
		return
	if view.has_method("set_coin_flip_morph"):
		view.set_coin_flip_morph(_morph_kind, t)


## 0.94 复原 / cancel_play / 播完：只清令牌形变，不影响语义边框与图案。
func _clear_morph() -> void:
	if _morph_unit_id == "":
		return
	var view = _morph_view()
	if view != null and view.has_method("clear_morph"):
		view.clear_morph()


func _morph_view():
	if _morph_unit_id == "" or not is_instance_valid(_board):
		return null
	if not _board.has_method("unit_view"):
		return null
	var view = _board.unit_view(_morph_unit_id)
	if not is_instance_valid(view):
		return null
	return view


func _draw() -> void:
	if not _playing:
		return
	var body_alpha := fade_alpha(_t)
	if body_alpha > 0.001:
		var state := ART.coin_state(_t, _center, _from, _has_from, _cell, _result)
		_draw_fx_pulse(body_alpha)
		var offset: Vector2 = state["offset"]
		ART.draw_coin(
			self, _center + offset, float(state["radius"]),
			float(state["spin"]), float(state["glow"]), ART.coin_font(), body_alpha
		)
	RESULT.draw_result(
		self, _center, _cell * 1.5, _result, _mult, result_alpha(_t), ART.coin_font(), _mult_color, _t,
		_plate_rect
	)


## 0.62 同帧 FX 层：放大态短脉冲金光 + 6 金屑外飞；缩小态冷灰墨弧内收 + 4 灰屑下沉。
static func fx_progress(time: float) -> float:
	if time < FX_START or time > FX_START + FX_SPAN:
		return -1.0
	return clampf((time - FX_START) / FX_SPAN, 0.0, 1.0)


func _draw_fx_pulse(alpha := 1.0) -> void:
	var k := fx_progress(_t)
	if k < 0.0:
		return
	if _morph_kind == "grow":
		ART.draw_grow_pulse(self, _pulse_center, _cell, k, alpha)
	elif _morph_kind == "shrink":
		ART.draw_shrink_pulse(self, _pulse_center, _cell, k, alpha)
