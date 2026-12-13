extends Control

## 宝箱表现层：
## 1) 2★/3★ 落盘后，在备战席原格播放宝箱生成的金色墨环/爆点/「宝 箱」文字；
## 2) 开箱选牌后，把奖励棋子从选择卡中心沿弧线飞到宝箱格，落点再爆一圈金光。
## 只做表现，不参与规则；坐标都是全局坐标，内部转本地。

const PIECE_VIEW_SCRIPT := preload("res://scripts/art/piece_view.gd")
const GOLD := Color("#d8b465")
const GOLD_LIGHT := Color("#f2dda0")
const INK := Color("#242b24")
const UiLayers := preload("res://scripts/ui/ui_layers.gd")

var _bursts: Array = []
var _flights: Array = []
var _font: SystemFont


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = UiLayers.CHEST_ANIMATION
	_font = SystemFont.new()
	_font.font_names = PackedStringArray([
		"KaiTi", "STKaiti", "楷体", "Microsoft YaHei UI", "Microsoft YaHei"
	])
	_font.font_weight = 700
	_font.allow_system_fallback = true
	set_process(true)


## 宝箱在备战席原地生成。
func play_spawn(global_center: Vector2, token_size: float, rarity: int) -> void:
	var local := _to_local(global_center)
	_bursts.append({
		"center": local,
		"age": 0.0,
		"life": 0.82,
		"size": maxf(28.0, token_size),
		"color": GOLD,
		"text": "宝 箱",
		"sub": "稀 有 度 %s" % _rarity_text(int(rarity)),
		"text_offset": 0.0,
	})
	queue_redraw()


## 奖励棋子从卡片中心飞到宝箱格；落地后回调（main 用它刷新备战席）。
func play_fly(
	piece: Dictionary,
	color: Color,
	from_global: Vector2,
	to_global: Vector2,
	from_size: float,
	to_size: float,
	star: int,
	hp: int,
	atk: int,
	on_done: Callable
) -> void:
	var from := _to_local(from_global)
	var to := _to_local(to_global)
	var start_size := maxf(28.0, from_size)
	var end_size := maxf(24.0, to_size)

	var ghost = PIECE_VIEW_SCRIPT.new()
	ghost.name = "ChestRewardFly"
	ghost.setup(piece, color, "", PIECE_VIEW_SCRIPT.Mode.TOKEN)
	ghost.set_star(clampi(int(star), 1, 3))
	if hp >= 0:
		ghost.set_hp(int(hp), int(hp))
	if atk >= 0:
		ghost.set_atk(int(atk))
	ghost.set_interactive(false)
	ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ghost.size = Vector2(start_size, start_size)
	ghost.pivot_offset = ghost.size * 0.5
	ghost.position = from - ghost.size * 0.5
	add_child(ghost)

	var delta := to - from
	var normal := Vector2(-delta.y, delta.x).normalized()
	if normal == Vector2.ZERO:
		normal = Vector2.UP
	var bulge := clampf(delta.length() * 0.18, 26.0, 96.0)
	var control := from.lerp(to, 0.52) + normal * bulge
	var flight := {
		"ghost": ghost,
		"from": from,
		"control": control,
		"to": to,
		"t": 0.0,
		"age": 0.0,
		"life": 0.56,
		"color": color,
		"on_done": on_done,
		"start_size": start_size,
		"end_size": end_size,
	}
	_flights.append(flight)

	var tween := create_tween()
	tween.tween_method(
		func(t: float) -> void: _set_flight_progress(flight, t),
		0.0, 1.0, float(flight["life"])
	).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.parallel().tween_property(
		ghost, "scale", Vector2(end_size / start_size, end_size / start_size),
		float(flight["life"])
	)
	tween.parallel().tween_property(ghost, "rotation", 0.10, float(flight["life"])) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_callback(func() -> void: _finish_flight(flight))
	queue_redraw()


func _set_flight_progress(flight: Dictionary, t: float) -> void:
	var ghost = flight.get("ghost")
	if not is_instance_valid(ghost):
		return
	var from: Vector2 = flight["from"]
	var control: Vector2 = flight["control"]
	var to: Vector2 = flight["to"]
	var a := from.lerp(control, t)
	var b := control.lerp(to, t)
	var pos := a.lerp(b, t)
	ghost.position = pos - ghost.size * 0.5
	flight["t"] = t
	flight["age"] = t * float(flight["life"])
	queue_redraw()


func _finish_flight(flight: Dictionary) -> void:
	var ghost = flight.get("ghost")
	var to: Vector2 = flight.get("to", Vector2.ZERO)
	var color: Color = flight.get("color", GOLD)
	if is_instance_valid(ghost):
		ghost.queue_free()
	_flights.erase(flight)
	_bursts.append({
		"center": to,
		"age": 0.0,
		"life": 0.62,
		"size": float(flight.get("end_size", 60.0)),
		"color": color,
		"text": "获 得",
		"sub": "",
		"text_offset": 0.0,
	})
	var done: Callable = flight.get("on_done", Callable())
	if done.is_valid():
		done.call()
	queue_redraw()


func _process(delta: float) -> void:
	var had_any := not _bursts.is_empty() or not _flights.is_empty()
	for burst in _bursts:
		burst["age"] = float(burst.get("age", 0.0)) + delta
	for flight in _flights:
		flight["age"] = float(flight.get("age", 0.0)) + delta
	var index := _bursts.size() - 1
	while index >= 0:
		if float(_bursts[index].get("age", 0.0)) >= float(_bursts[index].get("life", 0.8)):
			_bursts.remove_at(index)
		index -= 1
	if had_any:
		queue_redraw()


func _draw() -> void:
	for flight in _flights:
		_draw_flight(flight)
	for burst in _bursts:
		_draw_burst(burst)


func _draw_flight(flight: Dictionary) -> void:
	var t := clampf(float(flight.get("t", 0.0)), 0.0, 1.0)
	if t <= 0.01:
		return
	var from: Vector2 = flight["from"]
	var control: Vector2 = flight["control"]
	var to: Vector2 = flight["to"]
	var color: Color = flight.get("color", GOLD)
	var points := PackedVector2Array()
	var steps := 14
	for i in steps + 1:
		var u := t * float(i) / float(steps)
		var a := from.lerp(control, u)
		var b := control.lerp(to, u)
		points.append(a.lerp(b, u))
	if points.size() >= 2:
		# 外层淡金 + 内层亮金，尾部渐隐
		draw_polyline(points, Color(color.r, color.g, color.b, 0.12), 9.0, true)
		draw_polyline(points, Color(GOLD_LIGHT.r, GOLD_LIGHT.g, GOLD_LIGHT.b, 0.42), 2.2, true)
	# 飞尾光点
	for i in 3:
		var u := maxf(0.0, t - 0.05 * float(i + 1))
		var a := from.lerp(control, u)
		var b := control.lerp(to, u)
		var p := a.lerp(b, u)
		draw_circle(
			p, maxf(1.2, 3.6 - float(i) * 0.8),
			Color(GOLD_LIGHT.r, GOLD_LIGHT.g, GOLD_LIGHT.b, 0.30 - float(i) * 0.08)
		)


func _draw_burst(burst: Dictionary) -> void:
	var age := float(burst.get("age", 0.0))
	var life := maxf(0.01, float(burst.get("life", 0.8)))
	var k := clampf(age / life, 0.0, 1.0)
	var center: Vector2 = burst.get("center", Vector2.ZERO)
	var size := maxf(24.0, float(burst.get("size", 60.0)))
	var color: Color = burst.get("color", GOLD)
	var alpha := 1.0 - k
	var radius := size * (0.24 + k * 0.72)
	# 金色墨环
	draw_arc(
		center, radius, 0.0, TAU, 40,
		Color(color.r, color.g, color.b, alpha * 0.62),
		maxf(1.0, 3.0 * (1.0 - k) + 1.0), true
	)
	draw_arc(
		center, radius * 0.72, 0.0, TAU, 32,
		Color(GOLD_LIGHT.r, GOLD_LIGHT.g, GOLD_LIGHT.b, alpha * 0.34),
		maxf(1.0, 1.6 * (1.0 - k) + 0.6), true
	)
	# 向外飞散的墨金点
	var dots := 7
	for i in dots:
		var angle := TAU * float(i) / float(dots) + 0.35
		var dist := size * (0.18 + k * 0.56)
		var p := center + Vector2(cos(angle), sin(angle)) * dist
		draw_circle(
			p, maxf(0.8, size * 0.025 * (1.0 - k)),
			Color(color.r, color.g, color.b, alpha * 0.55)
		)
	# 文字上浮
	var text := str(burst.get("text", ""))
	var font_size := maxi(12, int(round(size * 0.20)))
	var y := center.y - size * (0.42 + k * 0.42)
	var text_pos := Vector2(center.x - size * 1.4, y)
	if text != "":
		draw_string(
			_font, text_pos + Vector2(1.0, 2.0), text,
			HORIZONTAL_ALIGNMENT_CENTER, size * 2.8, font_size,
			Color(INK.r, INK.g, INK.b, alpha * 0.84)
		)
		draw_string(
			_font, text_pos, text,
			HORIZONTAL_ALIGNMENT_CENTER, size * 2.8, font_size,
			Color(GOLD_LIGHT.r, GOLD_LIGHT.g, GOLD_LIGHT.b, alpha * 0.96)
		)
	var sub := str(burst.get("sub", ""))
	if sub != "":
		var sub_pos := text_pos + Vector2(0.0, float(font_size) * 1.15)
		draw_string(
			_font, sub_pos + Vector2(1.0, 1.0), sub,
			HORIZONTAL_ALIGNMENT_CENTER, size * 2.8, maxi(8, font_size - 4),
			Color(INK.r, INK.g, INK.b, alpha * 0.66)
		)
		draw_string(
			_font, sub_pos, sub,
			HORIZONTAL_ALIGNMENT_CENTER, size * 2.8, maxi(8, font_size - 4),
			Color(GOLD_LIGHT.r, GOLD_LIGHT.g, GOLD_LIGHT.b, alpha * 0.72)
		)


func _to_local(global_pos: Vector2) -> Vector2:
	return get_global_transform().affine_inverse() * global_pos


func _rarity_text(rarity: int) -> String:
	var names := ["", "壹", "贰", "叁", "肆", "伍"]
	return names[clampi(rarity, 1, 5)]
