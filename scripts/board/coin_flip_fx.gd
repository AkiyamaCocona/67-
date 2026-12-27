extends Control

## 铜钱抛掷一次性表现节点（纯视图）：1.000s、不可跳过；与攻击/技能共用同一表现队列。
## 时间轴（P0–P3，沿用 TOSS_END=0.35 / LAND_END=0.62）：
##   P0 0–0.35 上抛·起势：铜钱自掷骰方令牌边缘朝目标起飞（board.unit_edge_point），自转 1.5 圈；
##   P1 0.35–0.62 落地翻面：再转 0.5 圈落正；正/反大字与倍率字 0.35 起淡入、0.62 全显；
##   P2 0.62–0.72 峰值定格；0.62 同帧 FX 层外沿脉冲 / 碎屑（0.15s 单程淡出，半径均 ≤1.2 格）；
##   P3 0.72–1.00 收势：morph_t 0.72–0.94 cubic InOut 回 0（0.94 完全复原）、0.88–1.00 淡出、1.00 释放。
## 令牌形变（方案 A「蛋裂金 / 石凝灰」）：只改掷骰方卵神令牌内部徽记像素（由 PieceView 按 motif 分发），
## 不动语义边框 / Control 变换；FX 层脉冲只画在本节点（z 高于棋子），非常驻呼吸、不晃屏/不闪白。
## FX 层参数单一来源在 coin_flip_art.gd：grow 金环 0.98→1.10 格 + 6 金屑；shrink 冷灰墨弧 1.20→1.06 格 + 4 灰屑。
## 数据全部来自公开事件（result / multiplier_num / multiplier_den），不读规则、不改状态、不预测。
## 180° 只改目标格子位置，铜钱、文字、裂纹全部正向、不随视角旋转。

const ART := preload("res://scripts/art/coin_flip_art.gd")

const DURATION := 1.0
const TOSS_END := 0.35
const LAND_END := 0.62
const PEAK_END := 0.72
## 形变完全复原时刻（0.94 后 morph_t=0，原徽记复原）。
const MORPH_RESTORE_END := 0.94
## 铜钱与文字淡出区间（0.88 → 1.00）。
const FADE_START := 0.88

## morph_t 时间轴取值：P0 0→0.30 ease-out；P1 0.30→0.85→1.00；P2 1.00 定格；P3 cubic InOut → 0。
const MORPH_START_T := 0.30
const MORPH_MID_T := 0.85
const MORPH_PEAK_T := 1.0
const MORPH_MID_SPLIT := 0.75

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
## 铜钱落点格心（对方单位格，局部坐标）：铜钱飞行与正/反大字围绕它。
var _center := Vector2.ZERO
## 令牌形变外沿 FX（金光脉冲 / 冷灰墨弧 / 金屑 / 灰屑）中心 = 掷骰方令牌中心（局部坐标）。
var _pulse_center := Vector2.ZERO
var _from := Vector2.ZERO
var _has_from := false
var _cell := 64.0
var _result := "heads"
var _mult := ""
var _mult_color := ART.GOLD
var _morph_unit_id := ""
var _morph_kind := ""
var _t := 0.0
var _playing := false


## 按倍率方向判态：num>den 放大态 grow；num<den 缩小态 shrink；1:1 / 非法不形变（""）。
static func morph_kind_for(num: int, den: int) -> String:
	if num <= 0 or den <= 0 or num == den:
		return ""
	return "grow" if num > den else "shrink"


## 形变时间轴：t=0 → 0；t=0.62 → 1.00 峰值（保持到 0.72）；t=0.94→1.00 → 0（完全复原）。
static func morph_t_at(time: float) -> float:
	if time <= 0.0 or time >= MORPH_RESTORE_END:
		return 0.0
	if time < TOSS_END:
		return MORPH_START_T * _ease_out(time / TOSS_END)
	if time < LAND_END:
		var k := (time - TOSS_END) / (LAND_END - TOSS_END)
		if k < MORPH_MID_SPLIT:
			return lerpf(MORPH_START_T, MORPH_MID_T, _ease_out(k / MORPH_MID_SPLIT))
		return lerpf(MORPH_MID_T, MORPH_PEAK_T, _ease_out((k - MORPH_MID_SPLIT) / (1.0 - MORPH_MID_SPLIT)))
	if time <= PEAK_END:
		return MORPH_PEAK_T
	var u := clampf((time - PEAK_END) / (MORPH_RESTORE_END - PEAK_END), 0.0, 1.0)
	return MORPH_PEAK_T * (1.0 - _cubic_in_out(u))


## 0.88–1.00 铜钱与文字淡出（1 → 0）。
static func fade_alpha(time: float) -> float:
	if time <= FADE_START:
		return 1.0
	return clampf((DURATION - time) / (DURATION - FADE_START), 0.0, 1.0)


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
## 缺省兼容旧调用（无形变 / 金色倍率）。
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
	modulate.a = fade_alpha(_t)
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
	var p := clampf(_t / DURATION, 0.0, 1.0)
	var state := ART.coin_state(p, _center, _from, _has_from, _cell)
	var face_alpha := clampf((p - TOSS_END) / (LAND_END - TOSS_END), 0.0, 1.0)
	_draw_fx_pulse()
	var font := ART.coin_font()
	var offset: Vector2 = state["offset"]
	ART.draw_coin(
		self, _center + offset, float(state["radius"]), _result,
		float(state["spin"]), float(state["glow"]), font
	)
	ART.draw_result(self, _center, _cell * 1.5, _result, _mult, face_alpha, font, _mult_color)


## 0.62 同帧 FX 层：放大态短脉冲金光 + 6 金屑外飞；缩小态冷灰墨弧内收 + 4 灰屑下沉。
static func fx_progress(time: float) -> float:
	if time < FX_START or time > FX_START + FX_SPAN:
		return -1.0
	return clampf((time - FX_START) / FX_SPAN, 0.0, 1.0)


func _draw_fx_pulse() -> void:
	var k := fx_progress(_t)
	if k < 0.0:
		return
	if _morph_kind == "grow":
		ART.draw_grow_pulse(self, _pulse_center, _cell, k)
	elif _morph_kind == "shrink":
		ART.draw_shrink_pulse(self, _pulse_center, _cell, k)
