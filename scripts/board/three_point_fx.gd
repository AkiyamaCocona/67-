extends Control

## 哲宇「三分出手」统一篮架表现（纯程序 Control._draw，无外部图 / 新 shader / 音效 / 晃屏 / 闪白）：
## 命中「空心入网」与打铁共用同一套篮板 + 支架 + 篮筐 + 垂网框架：
## 0–0.18s 立架；0.18–0.55s 高抛三分弧（抬升 1.25 格）；
## 命中 0.55–0.72s 垂直穿网（球缩 1.0→0.82 + 网外扩 + 「唰」速线 + 入网帧统一出受击红闪 / 伤害数字 / HP 解锁），
## 0.72–0.98s 网阻尼回弹 + 金涟漪 + 筐轻弹 + 朱砂空心圆印，0.98–1.25s 球出网小弹淡出，1.25–1.50s 篮架收束；
## 打铁 0.55s 撞筐弹飞（既有反射 + 重力抛物线 + FNV-1a 确定性偏转）+ 墨涟漪 +
## 「打 铁」朱砂字纸白描边、移至目标格上方外侧留白、停留翻倍（≈0.6048s），正立不旋转。
## 挂 board 的 TileEffects 层（z 1000 内 z_index = 8）；180° 只翻格位坐标，篮板 / 网 / 文字不旋转。

const HoopArt := preload("res://scripts/board/three_point_hoop_art.gd")
const SealArt := preload("res://scripts/board/three_point_seal_art.gd")

## 共用前段与空心入网六段时间轴（绝对秒）。
const RAISE_END := 0.18
const NET_ENTRY := 0.55
const NET_EXIT := 0.72
const RIPPLE_END := 0.98
const BALL_OUT_END := 1.25
const DURATION := 1.50
const HIT_ARC_LIFT := 1.25
## 打铁：弹飞物理仍按 0.72s 基准中的 0.55–0.72 段；「打 铁」字停留为原 0.3024s 弹飞段的 2 倍。
const BASE_PHYSICS_DURATION := 0.72
const MISS_IMPACT := NET_ENTRY
const MISS_SEAL_DURATION := 0.6048
const MISS_HOOP_FADE_END := NET_ENTRY + 0.45
const MISS_DURATION := NET_ENTRY + MISS_SEAL_DURATION
const MISS_SEAL_TEXT := SealArt.TEXT
const MISS_SEAL_FONT_SCALE := SealArt.FONT_SCALE
const MISS_SEAL_ALPHA := SealArt.ALPHA
const MISS_SEAL_OUTLINE := SealArt.OUTLINE
const Z_INDEX := 8
const BALL := Color("#c86a2c")
const BALL_LINE := Color("#4a2b16")
const GOLD := Color("#c9a45f")
const SEAL := Color("#a64230")
const INK := Color("#2b2b2b")
## 弹飞参数以格宽为单位：反射后上扬再受重力下落；偏转 ±MISS_DEFLECTION 弧度。
const MISS_DEFLECTION := 0.34
const MISS_SPEED := 3.2
const MISS_GRAVITY := 7.5
const MISS_SPIN := TAU * 1.35
const TRAIL_SAMPLES := 10

var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _cell := 64.0
var _time := 0.0
var _active := false
var _hit := false
var _bounce_seed := 0
var _on_impact := Callable()
var _impact_done := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = Z_INDEX
	set_process(false)


func play(board, from_global: Vector2, to_global: Vector2, cell_size: float, \
		hit: bool, visual_seed: int = 0, on_impact: Callable = Callable()) -> void:
	var inv := get_global_transform().affine_inverse()
	_from = inv * from_global
	_to = inv * to_global
	_cell = maxf(24.0, cell_size)
	_time = 0.0
	_active = true
	_hit = hit
	_bounce_seed = visual_seed
	_on_impact = on_impact
	_impact_done = false
	name = "ThreePointFX"
	if is_inside_tree():
		set_process(true)
		queue_redraw()


## 空心入网 1.50s；打铁延长至「打 铁」字淡出（≈1.1548s），与入队 estimate / 全锁同源。
static func duration_for(hit: bool) -> float:
	return DURATION if hit else MISS_DURATION


static func miss_seal_duration() -> float:
	return MISS_SEAL_DURATION


static func miss_seal_alpha(progress: float) -> float:
	return (1.0 - clampf(progress, 0.0, 1.0)) * MISS_SEAL_ALPHA


func duration() -> float:
	return duration_for(_hit)


func cancel_play() -> void:
	_active = false
	_on_impact = Callable()
	if is_inside_tree():
		set_process(false)
		queue_free()


func _process(delta: float) -> void:
	if not _active:
		return
	_time += delta
	# 入网 / 撞筐帧统一落受击与数值，和篮筐入网时刻同源；幂等只触发一次。
	if not _impact_done and _time >= NET_ENTRY:
		_impact_done = true
		if _on_impact.is_valid():
			_on_impact.call()
	if _time >= duration():
		_active = false
		set_process(false)
		queue_free()
		return
	queue_redraw()


## 由公开 shot 事件确定性派生弹飞视觉种子（FNV-1a；仅表现层，不进核心 / 快照 / 命令）。
## 格位与数值先归一化，使房主本地事件与客机 format 37 快照事件得到同一弹飞方向。
static func bounce_seed(event: Dictionary) -> int:
	var parts: Array[String] = [
		str(event.get("caster_id", "")), str(event.get("target_id", "")),
		_cell_code(event.get("cell")), _cell_code(event.get("target_cell")),
		str(int(roundf(float(event.get("roll", 0.0)) * 1000.0))),
		str(int(roundf(float(event.get("chance", 0.0)) * 1000.0))),
		str(bool(event.get("buffed", false))), str(bool(event.get("hit", false))),
	]
	var text := "|".join(parts)
	var hash := 2166136261
	for i in text.length():
		hash ^= text.unicode_at(i)
		hash = (hash * 16777619) & 0xFFFFFFFF
	return hash


static func _cell_code(raw) -> String:
	if typeof(raw) == TYPE_VECTOR2I:
		var cell: Vector2i = raw
		return "%d,%d" % [cell.x, cell.y]
	if raw is Array and (raw as Array).size() >= 2:
		return "%d,%d" % [int(raw[0]), int(raw[1])]
	if typeof(raw) == TYPE_DICTIONARY:
		return "%d,%d" % [int(raw.get("col", -1)), int(raw.get("row", -1))]
	return "-1,-1"


## 撞筐反射方向：水平分量沿入射弧线反向、竖直分量上扬，再叠加确定性偏转。
static func bounce_direction(from_global: Vector2, to_global: Vector2, \
		visual_seed: int) -> Vector2:
	var incoming: Vector2 = (to_global - from_global).normalized()
	var reflected := Vector2(-incoming.x * 0.85, -0.78).normalized()
	var unit := float(visual_seed & 0xFFFF) / 65535.0
	var jitter := (unit - 0.5) * 2.0 * MISS_DEFLECTION
	var approach_sign := 1.0 if incoming.x >= 0.0 else -1.0
	return reflected.rotated(approach_sign * jitter)


static func bounce_offset(dir: Vector2, cell_size: float, impact: float) -> Vector2:
	var t := clampf(impact, 0.0, 1.0)
	return dir * (cell_size * MISS_SPEED * t) \
		+ Vector2(0.0, cell_size * MISS_GRAVITY * 0.5 * t * t)


static func bounce_alpha(impact: float) -> float:
	return pow(clampf(1.0 - impact, 0.0, 1.0), 1.2)


func _hoop_alpha(t: float) -> float:
	var fade_in := clampf(t / RAISE_END, 0.0, 1.0)
	if _hit:
		return fade_in * (1.0 - clampf((t - BALL_OUT_END) / (DURATION - BALL_OUT_END), 0.0, 1.0))
	return fade_in * (1.0 - clampf((t - NET_ENTRY) / (MISS_HOOP_FADE_END - NET_ENTRY), 0.0, 1.0))


func _draw() -> void:
	if not _active:
		return
	var t := _time
	var alpha := _hoop_alpha(t)
	var lift := HoopArt.raise_offset(t / RAISE_END, _cell) if t < RAISE_END else 0.0
	var through := (t - NET_ENTRY) / (NET_EXIT - NET_ENTRY) if _hit and t >= NET_ENTRY and t < NET_EXIT else -1.0
	var rebound := (t - NET_EXIT) / (RIPPLE_END - NET_EXIT) if _hit and t >= NET_EXIT else -1.0
	var spread := HoopArt.net_spread(through, rebound)
	if not _hit and t >= NET_ENTRY:
		spread = HoopArt.net_spread(-1.0, (t - NET_ENTRY) / (MISS_HOOP_FADE_END - NET_ENTRY)) * 0.30
	var bounce_y := HoopArt.rim_bounce(rebound, _cell) if rebound >= 0.0 else 0.0
	var rim := HoopArt.rim_center(_to, _cell) + Vector2(0.0, lift + bounce_y)
	HoopArt.draw_back(self, _to, _cell, alpha, lift, spread, bounce_y)
	_draw_ball(t, rim, through, rebound)
	HoopArt.draw_front(self, _to, _cell, alpha, lift, spread, bounce_y)
	if _hit:
		HoopArt.draw_swish_accents(self, _to, _cell, through, rebound, alpha)
	elif t >= NET_ENTRY:
		var miss_progress := (t - NET_ENTRY) / (BASE_PHYSICS_DURATION - NET_ENTRY)
		HoopArt.draw_miss_ripple(self, _to, _cell, miss_progress, alpha)
		_draw_miss_seal(clampf((t - NET_ENTRY) / MISS_SEAL_DURATION, 0.0, 1.0))


func _draw_ball(t: float, rim: Vector2, through: float, rebound: float) -> void:
	var radius := _cell * 0.16
	if t < NET_ENTRY:
		var p := clampf(maxf(0.0, t - RAISE_END) / (NET_ENTRY - RAISE_END), 0.0, 1.0)
		_draw_arc_trail(p, rim)
		_draw_spinning_ball(_arc_point(p, rim), radius, p * TAU * 1.2, 1.0)
	elif _hit and through >= 0.0:
		var pos := rim + Vector2(0.0, _cell * 0.34 * through)
		_draw_spinning_ball(pos, radius * lerpf(1.0, 0.82, through), TAU * 1.2 + through * 1.4, 1.0)
	elif _hit and rebound >= 0.0:
		var p := clampf((_time - NET_EXIT) / (BALL_OUT_END - NET_EXIT), 0.0, 1.0)
		var fall := _cell * (0.34 + 0.35 * p * p)
		var bump := -_cell * 0.09 * sin(clampf((p - 0.55) / 0.45, 0.0, 1.0) * PI)
		_draw_spinning_ball(rim + Vector2(0.0, fall + bump), radius * 0.82,
			TAU * 1.4 + p * 1.0, 1.0 - p * p)
	elif not _hit:
		_draw_miss_bounce(clampf((t - NET_ENTRY) / (BASE_PHYSICS_DURATION - NET_ENTRY), 0.0, 1.0), rim)


func _draw_miss_bounce(impact: float, rim: Vector2) -> void:
	var dir := _bounce_dir()
	var pos := rim + bounce_offset(dir, _cell, impact)
	var angle := (1.0 if dir.x >= 0.0 else -1.0) * MISS_SPIN * impact
	_draw_bounce_trail(impact, rim)
	_draw_spinning_ball(pos, _cell * 0.16, angle, bounce_alpha(impact))


func _bounce_dir() -> Vector2:
	return bounce_direction(_from, _to, _bounce_seed)


## 「打 铁」单一权威几何：目标格上方外侧留白 + 纸白描边，夹在棋盘可视区域内、正立不旋转。
func _miss_seal_plan(progress: float) -> Dictionary:
	return SealArt.plan(get_theme_default_font(), _to, _cell, progress, size)


func _draw_miss_seal(progress: float) -> void:
	SealArt.draw(self, _miss_seal_plan(progress), get_theme_default_font())


func _draw_arc_trail(p: float, rim: Vector2) -> void:
	var trail := PackedVector2Array()
	for i in 13:
		trail.append(_arc_point(p * float(i) / 12.0, rim))
	draw_polyline(trail, Color(GOLD.r, GOLD.g, GOLD.b, 0.35), maxf(1.0, _cell * 0.03), true)


func _draw_bounce_trail(impact: float, rim: Vector2) -> void:
	var trail := PackedVector2Array()
	var start := maxf(0.0, impact - 0.45)
	var dir := _bounce_dir()
	for i in TRAIL_SAMPLES:
		var t := lerpf(start, impact, float(i) / float(TRAIL_SAMPLES - 1))
		trail.append(rim + bounce_offset(dir, _cell, t))
	var alpha := 0.30 * bounce_alpha(impact)
	draw_polyline(trail, Color(INK.r, INK.g, INK.b, alpha), maxf(1.0, _cell * 0.025), true)


func _draw_spinning_ball(pos: Vector2, radius: float, angle: float, alpha: float) -> void:
	if alpha <= 0.01:
		return
	var fill := Color(BALL.r, BALL.g, BALL.b, alpha)
	var line := Color(BALL_LINE.r, BALL_LINE.g, BALL_LINE.b, alpha)
	draw_circle(pos, radius, fill)
	draw_arc(pos, radius, 0.0, TAU, 20, line, maxf(1.0, _cell * 0.025))
	var axis := Vector2(cos(angle), sin(angle))
	draw_line(pos - axis * radius, pos + axis * radius, line, maxf(1.0, _cell * 0.02))
	var seam := PackedVector2Array()
	for i in 9:
		var u := -1.0 + 2.0 * float(i) / 8.0
		var local := Vector2(u * radius * 0.88, sin(u * PI * 0.5) * radius * 0.42).rotated(angle)
		seam.append(pos + local)
	draw_polyline(seam, line, maxf(1.0, _cell * 0.018), false)


func _arc_point(p: float, rim: Vector2) -> Vector2:
	return _from.lerp(rim, p) + Vector2(0.0, -sin(p * PI) * _cell * HIT_ARC_LIFT)
