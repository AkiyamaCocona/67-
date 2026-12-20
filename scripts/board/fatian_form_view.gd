extends Control

## 法天象地整块法相视图（2026-12-19 定稿 decisions/0039 §11）：
## - 一整块跨 3×3 的法相（不是 9 个小猴），外部图 fatian.png cover 铺九宫（缺图回退猴哥
##   现有 token/full，由 PieceArtAssets.fatian_texture 提供）；
## - 切换动画 2.4s 四段 + 变回 0.9s 反向；进程驱动（advance / _process，不依赖 Tween）；
##   符文/雷纹/金光点路径预计算（性能预算：金光点 ≤24 / 符文 ≤12 / 云雷 ≤8 / 墨浪 ≤2）；
## - 中心格 HP/ATK / 状态印章 / 关键词印章由独立徽记层（FatianBadgeView）绘制，
##   本视图只画整块法相与动画特效；180° 只翻格位、图案文字不旋转。
## - 落定后常驻呼吸光已去掉（decisions/0040）：第 4 段一次性 ramp + 四角云纹保留在 cast/revert
##   动画内，active 只画静态法相，不再逐帧 sin / queue_redraw。
## 纯表现：不读规则、不改状态、不拦截输入。

const ART := preload("res://scripts/art/fatian_art.gd")
const PIECE_ART_ASSETS := preload("res://scripts/art/piece_art_assets.gd")

const CAST_TIME := 2.40
const REVERT_TIME := 0.90
const P1_END := 0.45
const P2_END := 1.05
const P3_END := 1.75
## 极轻震 ≤2px（只在第 3 段涟漪隆起时）。
const SHAKE_MAX := 2.0

## hidden / cast / active / revert / done
var phase := "hidden"
var elapsed := 0.0
var visible_form := true

var _cells: Array[Rect2] = []
var _center_index := 0
var _texture: Texture2D = null
var _font: Font = null
var _hp := 0
var _atk := 0
var _base_hp := -1
var _base_atk := -1

var _rune_points: PackedVector2Array = PackedVector2Array()
var _thunder_points: Array = []
var _flash_points: PackedVector2Array = PackedVector2Array()

## 中心徽记层 / 3×3 外边框：法相是整块大图 + 两个独立视图叠加而成的。
## 变回 1×1（phase=done）时必须一起隐藏，否则边框/HP/ATK/关键词印章残留（用户 2026-12-20 反馈）。
var _badge = null
var _frame = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	set_process(false)


## cells 为 9 个格在本层坐标系下的矩形（中心格在 center_index）；视图铺满其包围盒。
func configure(
	cells: Array, center_index: int, texture: Texture2D, font: Font,
	hp: int, atk: int, base_hp := -1, base_atk := -1
) -> void:
	var box := Rect2()
	for i in cells.size():
		var r: Rect2 = cells[i]
		if i == 0:
			box = r
		else:
			box = box.merge(r)
	position = box.position
	size = box.size
	_cells = []
	for r in cells:
		var rect: Rect2 = r
		_cells.append(Rect2(rect.position - box.position, rect.size))
	_center_index = clampi(center_index, 0, maxi(0, cells.size() - 1))
	_texture = texture
	_font = font
	_hp = hp
	_atk = atk
	_base_hp = base_hp
	_base_atk = base_atk
	_precompute_paths()
	queue_redraw()


## 绑定同单位的徽记层与外边框（_revert 落定时一并隐藏，_cast 时一并恢复）。
func bind_overlays(badge, frame) -> void:
	_badge = badge
	_frame = frame


## 与整块法相同显隐，避免变回后边框/HP/ATK/关键词仍覆盖 1×1 普通棋子。
func _set_overlays_visible(value: bool) -> void:
	if is_instance_valid(_badge):
		_badge.visible = value
		if not value:
			_badge.queue_redraw()
	if is_instance_valid(_frame):
		_frame.visible = value
		# 边框在 active 态会逐帧呼吸；隐藏时一并停帧，恢复显隐时由其 _draw 重新决定。
		if not value:
			_frame.set_process(false)
		else:
			_frame.queue_redraw()


## 配置纹理（状态同步时贴图可能晚到）。
func set_texture(texture: Texture2D) -> void:
	_texture = texture
	queue_redraw()


## 状态同步刷新中心徽记数值（不打断动画）。
func set_stats(hp: int, atk: int, base_hp := -1, base_atk := -1) -> void:
	_hp = hp
	_atk = atk
	_base_hp = base_hp
	_base_atk = base_atk
	queue_redraw()


func play_cast() -> float:
	phase = "cast"
	elapsed = 0.0
	visible = true
	visible_form = true
	# 同单位再次展开时复用视图：恢复边框/徽记层显隐（上次变回已隐藏）。
	_set_overlays_visible(true)
	_precompute_paths()
	_refresh_process()
	queue_redraw()
	return CAST_TIME


func play_revert() -> float:
	phase = "revert"
	elapsed = 0.0
	visible = true
	visible_form = true
	_refresh_process()
	queue_redraw()
	return REVERT_TIME


func is_animating() -> bool:
	return phase == "cast" or phase == "revert"


func _process(delta: float) -> void:
	advance(delta)


## 逐帧推进（公开供测试/外部驱动）。
func advance(delta: float) -> void:
	if phase == "cast":
		elapsed += delta
		if elapsed >= CAST_TIME:
			elapsed = CAST_TIME
			phase = "active"
	elif phase == "revert":
		elapsed += delta
		if elapsed >= REVERT_TIME:
			elapsed = REVERT_TIME
			phase = "done"
			visible = false
			# 变回落定：边框/HP/ATK/关键词印章是独立视图，必须同整块法相一起隐藏，
			# 否则变回 1×1 后仍覆盖普通棋子（用户 2026-12-20 反馈）。
			_set_overlays_visible(false)
	# active 为静态落定态：不推进时间、不逐帧呼吸（0040）；仅保留 transition 的 queue_redraw。
	_refresh_process()
	queue_redraw()


func _refresh_process() -> void:
	set_process(phase == "cast" or phase == "revert")


func _precompute_paths() -> void:
	# 符文 ≤12：内圈 8 格各 1 点 + 中心 4 点（中心格本身不重复计入）。
	var s := minf(size.x, size.y)
	_rune_points = PackedVector2Array()
	var center_rect := Rect2(size.x / 3.0, size.y / 3.0, size.x / 3.0, size.y / 3.0)
	for cell in _cells:
		if cell.get_center().is_equal_approx(center_rect.get_center()):
			continue
		_rune_points.append(cell.get_center())
	var center := center_rect.get_center()
	for i in range(4):
		var a := TAU * float(i) / 4.0
		_rune_points.append(center + Vector2(cos(a), sin(a)) * s * 0.12)
	# 云雷 ≤8：四条对角雷线，每条 2 点（外→内），合计 8 点，符合定稿 §10/§11 预算。
	_thunder_points = []
	for i in range(4):
		var a := TAU * float(i) / 4.0 + PI * 0.25
		var dir := Vector2(cos(a), sin(a))
		var pts := PackedVector2Array()
		pts.append(center + dir * s * 0.62)
		pts.append(center + dir * s * 0.30 + Vector2(-dir.y, dir.x) * s * 0.06)
		_thunder_points.append(pts)
	# 金光点 ≤24：中心向外均匀 24 束。
	_flash_points = PackedVector2Array()
	for i in range(24):
		var a := TAU * float(i) / 24.0
		_flash_points.append(center + Vector2(cos(a), sin(a)) * s * 0.30)


func _draw() -> void:
	if not visible_form or _cells.is_empty() or size.x <= 4.0:
		return
	var t := elapsed
	var shake := Vector2.ZERO
	# 第 3 段涟漪：极轻震 ≤2px，按 sin 归零不累积位移。
	if phase == "cast" and t >= P2_END and t < P3_END:
		var k := (t - P2_END) / maxf(0.01, P3_END - P2_END)
		shake.y = sin(k * TAU * 3.0) * SHAKE_MAX * sin(PI * k)
	elif phase == "revert" and t >= REVERT_TIME * 0.55:
		var k := (t - REVERT_TIME * 0.55) / maxf(0.01, REVERT_TIME * 0.45)
		shake.y = sin(k * TAU * 3.0) * SHAKE_MAX * sin(PI * k)
	draw_set_transform(shake)

	if phase == "hidden" or phase == "done":
		draw_set_transform(Vector2.ZERO)
		return

	var form_rect := Rect2(Vector2.ZERO, size)
	var alpha := 1.0
	var image_scale := 1.0
	if phase == "cast":
		var params: Array = _cast_params(t)
		alpha = float(params[0])
		image_scale = float(params[1])
	elif phase == "revert":
		var params: Array = _revert_params(t)
		alpha = float(params[0])
		image_scale = float(params[1])
	_draw_form(form_rect, alpha, image_scale, t)
	draw_set_transform(Vector2.ZERO)


## 返回 [alpha, image_scale]；按 4 段推进（0–0.45 / 0.45–1.05 / 1.05–1.75 / 1.75–2.40）。
func _cast_params(t: float) -> Array:
	if t < P1_END:
		return [0.30 + 0.20 * (t / P1_END), 0.60]
	if t < P2_END:
		var k := (t - P1_END) / (P2_END - P1_END)
		return [lerpf(0.0, 0.55, k) if k < 0.5 else lerpf(0.55, 0.35, (k - 0.5) * 2.0),
			lerpf(0.60, 1.15, k)]
	if t < P3_END:
		var k := (t - P2_END) / (P3_END - P2_END)
		return [lerpf(0.35, 0.85, k), lerpf(1.15, 1.0, k)]
	var k := clampf((t - P3_END) / (CAST_TIME - P3_END), 0.0, 1.0)
	return [lerpf(0.85, 1.0, k), 1.0]


func _revert_params(t: float) -> Array:
	var k := clampf(t / REVERT_TIME, 0.0, 1.0)
	return [1.0 - k, lerpf(1.0, 0.60, k)]


## 四段实际绘制：符文/墨浪 → 法相虚影+经文云雷 → 金砖莲台 → 爆闪+描金云纹+一次性 ramp。
## 不绘制任何「法」字（2026-12-20 第二轮用户确认删除程序绘制的字）。
func _draw_form(form_rect: Rect2, alpha: float, scale: float, t: float) -> void:
	if phase == "cast" or phase == "revert":
		_draw_phase_runes(t, alpha)
	var scaled := form_rect
	if not is_equal_approx(scale, 1.0):
		var center := form_rect.get_center()
		scaled.size = form_rect.size * scale
		scaled.position = center - scaled.size * 0.5
	ART.draw_form_image(self, scaled, _texture, alpha)
	if phase == "cast" or phase == "revert":
		_draw_phase_fx(t, alpha, form_rect)
	# 第 4 段一次性 ramp + 四角云纹在 _draw_phase_fx(t>=P3_END) 内；落定 active 不再常驻呼吸。
	# 不再绘制「法」字（fatian.png 自身不含，第二轮按用户要求删掉程序绘制）。
	# HP/ATK + 状态印章 + 关键词印章由独立徽记层绘制（层级：法相大图 < 绿格 < 徽记层）。


func _draw_phase_runes(t: float, alpha: float) -> void:
	if t < P1_END:
		for i in range(_cells.size()):
			var start := 0.045 * float(i)
			var p := clampf((t - start) / maxf(0.01, P1_END - start), 0.0, 1.0)
			ART.draw_rune(self, _cells[i], p, alpha)
		ART.draw_ink_wave(self, Rect2(Vector2.ZERO, size), t / P1_END, alpha)
	elif phase == "revert":
		for cell in _cells:
			ART.draw_rune(self, cell, 1.0 - clampf(t / REVERT_TIME, 0.0, 1.0), alpha)


func _draw_phase_fx(t: float, alpha: float, form_rect: Rect2) -> void:
	if t >= P1_END and t < P2_END:
		for pts in _thunder_points:
			ART.draw_thunder(self, pts, (t - P1_END) / (P2_END - P1_END), alpha)
	elif t >= P2_END and t < P3_END:
		for i in range(_cells.size()):
			var start := P2_END + 0.05 * float(i)
			var p := clampf((t - start) / maxf(0.01, P3_END - start), 0.0, 1.0)
			ART.draw_lotus_brick(self, _cells[i], p, alpha)
		ART.draw_ink_wave(self, form_rect, 0.35, alpha)
		ART.draw_ink_wave(self, form_rect.grow(-size.x * 0.06), 0.7, alpha)
	elif t >= P3_END or phase == "revert":
		var k := clampf((t - P3_END) / maxf(0.01, CAST_TIME - P3_END), 0.0, 1.0)
		if phase == "revert":
			k = clampf(t / REVERT_TIME, 0.0, 1.0)
		ART.draw_halo(self, form_rect, k, alpha)
		ART.draw_corner_clouds(self, form_rect, alpha)
		if t < P3_END + 0.08 or phase == "revert":
			ART.draw_flash(self, form_rect, k, _flash_points, alpha)
