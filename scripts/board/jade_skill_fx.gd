extends Control

## 玉鸣表现：玉磬起鸣 → 音刃弧光 → 玉璧/朱印 → 恰好击杀「玉碎」回流 +1。
## 纯视图：不读规则、不改状态；全局坐标传入，内部转本地。

const ART := preload("res://scripts/art/jade_skill_art.gd")

const CHARGE_TIME := 0.55
const FLIGHT_TIME := 0.34
const IMPACT_TIME := 0.42
const HONOR_TIME := 0.60
const COIN_TIME := 0.30

const JADE_LIGHT := Color("#e4ead6")
const JADE := Color("#6d9a80")
const JADE_DEEP := Color("#2f4a3a")
const GOLD := Color("#c8a45e")
const GOLD_LIGHT := Color("#f2dda0")

var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _ctrl := Vector2.ZERO
var _chime := Vector2.ZERO
var _cell := 64.0
var _damage := 0
var _honorable := false
var _bonus_after := 0
var _bonus_delta := 0
var _target_hp := -1
var _time := 0.0
var _board = null
var _target_id := ""
var _impact_done := false
var _font: Font


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = 5
	_font = SystemFont.new()
	_font.font_names = PackedStringArray(["KaiTi", "STKaiti", "Microsoft YaHei"])


func play(
	board,
	from_global: Vector2,
	to_global: Vector2,
	cell_size: float,
	target_id: String,
	damage: int,
	honorable: bool,
	bonus_after: int,
	bonus_delta: int,
	target_hp := -1
) -> void:
	_board = board
	_target_id = target_id
	_damage = maxi(0, damage)
	_honorable = honorable
	_bonus_after = maxi(0, bonus_after)
	_bonus_delta = maxi(0, bonus_delta)
	_target_hp = target_hp
	_cell = maxf(28.0, cell_size)
	var inv := get_global_transform().affine_inverse()
	_from = inv * from_global
	_to = inv * to_global
	var chord := _to - _from
	var normal := Vector2(-chord.y, chord.x)
	if normal.length() > 0.001:
		normal = normal.normalized()
	_ctrl = (_from + _to) * 0.5 + normal * clampf(chord.length() * 0.18, 8.0, 44.0)
	var dir := chord.normalized() if chord.length() > 0.001 else Vector2.UP
	_chime = _from + Vector2(-dir.y, dir.x) * _cell * 0.52 - dir * _cell * 0.12
	_time = 0.0
	set_process(true)
	queue_redraw()


func duration() -> float:
	return CHARGE_TIME + FLIGHT_TIME + IMPACT_TIME + (HONOR_TIME if _honorable else 0.0)


func _process(delta: float) -> void:
	_time += delta
	var impact_at := CHARGE_TIME + FLIGHT_TIME
	if not _impact_done and _time >= impact_at:
		_impact_done = true
		_on_impact()
	if _time >= duration():
		queue_free()
		return
	queue_redraw()


func _on_impact() -> void:
	if _board == null:
		return
	# 救命毫毛致命拦截：本次伤害被抹掉，命中帧不出伤害数字、不红闪。
	# 与 board_combat_fx._on_skill_impact 同一守卫；只读公开抑制标记，不改规则。
	var rescued: bool = _board.has_method("is_haomao_suppressed") \
		and _board.is_haomao_suppressed(_target_id)
	# HP 徽记照常写满血（玉鸣的 target_hp 为拦截后的满血），不受抑制影响。
	# 金刚不坏命中帧：金印先亮、0.12s 后落数值包；与 board_combat_fx 同一 helper。
	var settle := func() -> void:
		if _target_hp >= 0:
			_board.apply_unit_hp(_target_id, _target_hp)
		if not rescued:
			var intensity: float = _board.hit_intensity(_target_id, _damage, _honorable)
			_board.play_unit_hit(_target_id, _damage, _honorable)
			_board.spawn_damage_number_at(
				get_global_transform() * _to, _damage, _cell * 1.05,
				intensity, JADE_LIGHT, Color(0.28, 0.21, 0.10, 0.95)
			)
		_board.release_unit(_target_id)
	if not rescued and _board.has_method("jingang_hit_delayed") \
		and _board.jingang_hit_delayed(_target_id, _damage, []) \
		and _board.has_method("run_jingang_impact"):
		_board.run_jingang_impact(_target_id, _damage, [], settle)
	else:
		settle.call()


func _draw() -> void:
	var t := _time
	_draw_gather(t)
	if t >= CHARGE_TIME:
		_draw_flight(t)
	var impact_at := CHARGE_TIME + FLIGHT_TIME
	if t >= impact_at:
		_draw_impact(t - impact_at)
	if _honorable and t >= impact_at + IMPACT_TIME:
		_draw_honor(t - impact_at - IMPACT_TIME)
	_draw_chime(t)


## 玉磬只画一次：起手出现、飞行中略暗、荣誉击杀后带金裂。
func _draw_chime(t: float) -> void:
	var impact_at := CHARGE_TIME + FLIGHT_TIME
	var alpha := clampf(t / 0.14, 0.0, 1.0)
	if t >= CHARGE_TIME and t < impact_at:
		alpha *= 1.0 - (t - CHARGE_TIME) / FLIGHT_TIME * 0.35
	elif t >= impact_at:
		alpha *= 1.0 - clampf((t - impact_at) / duration(), 0.0, 1.0) * 0.45
	var crack := 0.0
	if _honorable and t >= impact_at + IMPACT_TIME:
		crack = clampf((t - impact_at - IMPACT_TIME) / HONOR_TIME, 0.0, 1.0)
	var swing := sin(t * 16.0) * 0.10 * maxf(0.0, 1.0 - t / 0.45)
	ART.draw_chime(self, _chime, _cell * 0.52, alpha, swing, crack)


func _draw_gather(t: float) -> void:
	var appear := clampf(t / 0.14, 0.0, 1.0)
	var gather := clampf(t / CHARGE_TIME, 0.0, 1.0)

	# 三枚金币旋入玉磬，代替金币牌飞行动画。
	for i in 3:
		var p := clampf(t / COIN_TIME, 0.0, 1.0)
		if p >= 1.0:
			continue
		var angle := TAU * float(i) / 3.0 + p * 4.2
		var radius := _cell * lerpf(0.85, 0.10, p)
		ART.draw_coin(
			self, _chime + Vector2(cos(angle), sin(angle)) * radius,
			_cell * 0.075, (1.0 - p) * appear
		)

	# 墨雾内收。
	for i in 3:
		var angle := TAU * float(i) / 3.0 + 0.7
		var radius := _cell * lerpf(0.9, 0.25, gather)
		draw_circle(
			_chime + Vector2(cos(angle), sin(angle)) * radius,
			_cell * 0.06 * (1.0 - gather),
			Color(JADE_DEEP.r, JADE_DEEP.g, JADE_DEEP.b, 0.10 * (1.0 - gather))
		)

	var text_alpha := clampf((t - 0.10) / 0.12, 0.0, 1.0) \
		* clampf((0.52 - t) / 0.12, 0.0, 1.0)
	if text_alpha > 0.0:
		ART.draw_vertical_text(
			self, _font, _chime + Vector2(_cell * 0.55, -_cell * 0.20), "玉鸣",
			_cell * 0.20, Color(GOLD_LIGHT.r, GOLD_LIGHT.g, GOLD_LIGHT.b, 0.9 * text_alpha)
		)


func _draw_flight(t: float) -> void:
	var u := clampf((t - CHARGE_TIME) / FLIGHT_TIME, 0.0, 1.0)
	var eased := 1.0 - pow(1.0 - u, 3.0)
	var fade := 1.0 - u * 0.35
	var head := eased
	var tail := maxf(0.0, head - 0.42)
	ART.draw_wave(self, _from, _ctrl, _to, head, tail, _cell * 0.085, fade)
	ART.draw_wave(
		self, _from, _ctrl, _to,
		maxf(0.0, head - 0.10), maxf(0.0, head - 0.34), _cell * 0.035, fade * 0.35
	)

	# 金粉：固定相位，不引入随机。
	for i in 6:
		var f := clampf(head - 0.03 * float(i), 0.0, 1.0)
		var point := ART.bezier(_from, _ctrl, _to, f)
		var dir := ART.tangent(_from, _ctrl, _to, f)
		var normal := Vector2(-dir.y, dir.x)
		var offset := normal * sin(float(i) * 2.4) * _cell * 0.10
		draw_circle(
			point + offset, maxf(0.7, _cell * 0.012),
			Color(GOLD_LIGHT.r, GOLD_LIGHT.g, GOLD_LIGHT.b, fade * 0.65)
		)


func _draw_impact(it: float) -> void:
	var p := clampf(it / 0.34, 0.0, 1.0)
	var eased := 1.0 - pow(1.0 - p, 3.0)
	var alpha := 1.0 - clampf(it / IMPACT_TIME, 0.0, 1.0)
	ART.draw_ink_bloom(self, _to, _cell * (0.55 + eased * 0.35), alpha)
	ART.draw_bi(self, _to, _cell * lerpf(0.24, 0.92, eased), alpha, p * 1.3)

	# 朱印：从上方落下、回弹定住。
	if it > 0.04:
		var st := clampf((it - 0.04) / 0.11, 0.0, 1.0)
		var seal_alpha := clampf((0.40 - it) / 0.12, 0.0, 1.0)
		var drop := -(1.0 - st) * _cell * 0.85
		var scale := lerpf(1.35, 1.0, st)
		ART.draw_seal(
			self, _to + Vector2(0.0, drop), _cell * 0.38 * scale, seal_alpha,
			"碎" if _honorable else "玉", _font
		)

	if p > 0.15:
		var ray_alpha := alpha * 0.55
		for i in 8:
			var angle := TAU * float(i) / 8.0 + 0.2
			var a := _to + Vector2(cos(angle), sin(angle)) * _cell * lerpf(0.35, 0.75, eased)
			var b := _to + Vector2(cos(angle), sin(angle)) * _cell * lerpf(0.45, 0.98, eased)
			draw_line(a, b, Color(GOLD.r, GOLD.g, GOLD.b, ray_alpha), 1.0, true)


func _draw_honor(ht: float) -> void:
	var q := clampf(ht / HONOR_TIME, 0.0, 1.0)
	var eased := 1.0 - pow(1.0 - q, 3.0)

	# 九枚玉片沿弧线回流到玉磬。
	for i in 9:
		var angle := TAU * float(i) / 9.0 + 0.15
		var start := _to + Vector2(cos(angle), sin(angle)) * _cell * 0.82
		var mid := (start + _chime) * 0.5 \
			+ Vector2(-sin(angle), cos(angle)) * _cell * 0.28
		ART.draw_shard(self, start, mid, _chime, eased, _cell * 0.09, 1.0 - q * 0.6)

	draw_circle(
		_chime + Vector2(_cell * 0.30, _cell * 0.10),
		maxf(1.2, _cell * 0.028),
		Color(JADE_LIGHT.r, JADE_LIGHT.g, JADE_LIGHT.b, 0.9 * (1.0 - q * 0.4))
	)

	var text_alpha := clampf(q / 0.18, 0.0, 1.0) \
		* clampf((1.0 - q) / 0.20, 0.0, 1.0)
	if text_alpha <= 0.0:
		return
	var base := _to + Vector2(0.0, -_cell * 0.75)
	ART.draw_vertical_text(
		self, _font, base, "玉碎", _cell * 0.26,
		Color(JADE_LIGHT.r, JADE_LIGHT.g, JADE_LIGHT.b, text_alpha)
	)
	draw_string(
		_font, base + Vector2(_cell * 0.22, _cell * 0.30), "伤害 +%d" % _bonus_delta,
		HORIZONTAL_ALIGNMENT_LEFT, -1, int(_cell * 0.16),
		Color(GOLD_LIGHT.r, GOLD_LIGHT.g, GOLD_LIGHT.b, text_alpha)
	)
	if _bonus_after > _bonus_delta:
		draw_string(
			_font, base + Vector2(_cell * 0.22, _cell * 0.48), "共 +%d" % _bonus_after,
			HORIZONTAL_ALIGNMENT_LEFT, -1, int(_cell * 0.12),
			Color(GOLD.r, GOLD.g, GOLD.b, text_alpha * 0.9)
		)
