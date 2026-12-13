extends Control

## 备战席交换动画：两枚占用物沿相反方向的弧线交错飞行，落点各爆一圈淡金墨环。
##
## 只做表现，不参与规则。main 在交换成功后调用 play(info, on_done)；
## 动画期间用一个透明挡板吞掉鼠标，避免 0.32 秒内连点。

signal finished

const PIECE_VIEW_SCRIPT := preload("res://scripts/art/piece_view.gd")
const CHEST_VIEW_SCRIPT := preload("res://scripts/art/chest_view.gd")
const GOLD := Color("#d8b465")
const GOLD_LIGHT := Color("#f2dda0")
const FLIGHT_TIME := 0.26
const TOTAL_TIME := 0.32
const RING_LIFE := 0.20
const TILT := 0.08
const UiLayers := preload("res://scripts/ui/ui_layers.gd")

var _blocker: Control
var _rings: Array = []
var _playing := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = UiLayers.BENCH_SWAP
	_blocker = Control.new()
	_blocker.name = "SwapBlock"
	_blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	_blocker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_blocker.visible = false
	add_child(_blocker)
	set_process(true)


func is_playing() -> bool:
	return _playing


## info = {from, to, token_size, visual_a, visual_b}；成功开始返回 true。
func play(info: Dictionary, on_done: Callable = Callable()) -> bool:
	if _playing:
		return false
	var from: Vector2 = info.get("from", Vector2.ZERO)
	var to: Vector2 = info.get("to", Vector2.ZERO)
	var token_size := maxf(28.0, float(info.get("token_size", 72.0)))
	var ghost_a = _make_ghost(info.get("visual_a", {}), token_size)
	var ghost_b = _make_ghost(info.get("visual_b", {}), token_size)
	if ghost_a == null or ghost_b == null:
		return false

	ghost_a.position = from - ghost_a.size * 0.5
	ghost_b.position = to - ghost_b.size * 0.5
	add_child(ghost_a)
	add_child(ghost_b)
	_blocker.visible = true
	_playing = true

	var delta := to - from
	var normal := Vector2(-delta.y, delta.x).normalized()
	if normal == Vector2.ZERO:
		normal = Vector2.UP
	var bulge := clampf(delta.length() * 0.18, 18.0, 54.0)
	var mid := from.lerp(to, 0.5)
	var control_a := mid + normal * bulge
	var control_b := mid - normal * bulge

	var tween := create_tween()
	tween.tween_method(
		func(t: float) -> void: _set_arc(ghost_a, from, control_a, to, t, TILT),
		0.0, 1.0, FLIGHT_TIME
	).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.parallel().tween_method(
		func(t: float) -> void: _set_arc(ghost_b, to, control_b, from, t, -TILT),
		0.0, 1.0, FLIGHT_TIME
	).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.tween_callback(func() -> void: _spawn_rings(from, to, token_size))
	tween.tween_interval(TOTAL_TIME - FLIGHT_TIME)
	tween.tween_callback(func() -> void: _finish([ghost_a, ghost_b], on_done))
	return true


func _make_ghost(visual: Dictionary, token_size: float) -> Control:
	var size := Vector2(token_size, token_size)
	if str(visual.get("kind", "piece")) == "chest":
		var chest = CHEST_VIEW_SCRIPT.new()
		chest.name = "SwapChestGhost"
		chest.set_rarity(int(visual.get("rarity", 1)))
		chest.size = size
		chest.pivot_offset = size * 0.5
		chest.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return chest

	var piece: Dictionary = visual.get("piece", {})
	if typeof(piece) != TYPE_DICTIONARY or piece.is_empty():
		return null
	var ghost = PIECE_VIEW_SCRIPT.new()
	ghost.name = "SwapPieceGhost"
	ghost.setup(
		piece,
		visual.get("color", Color("#3f493f")),
		"",
		PIECE_VIEW_SCRIPT.Mode.TOKEN
	)
	ghost.set_star(int(visual.get("star", 1)))
	if visual.has("base_hp") or visual.has("base_atk"):
		ghost.set_stat_baseline(
			int(visual.get("base_hp", -1)), int(visual.get("base_atk", -1))
		)
	var hp := int(visual.get("hp", -1))
	if hp >= 0:
		ghost.set_hp(hp, hp)
	var atk := int(visual.get("atk", -1))
	if atk >= 0:
		ghost.set_atk(atk)
	ghost.set_interactive(false)
	ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ghost.size = size
	ghost.pivot_offset = size * 0.5
	return ghost


func _set_arc(
	ghost: Control,
	start: Vector2,
	control: Vector2,
	end: Vector2,
	t: float,
	tilt: float
) -> void:
	if not is_instance_valid(ghost):
		return
	var a := start.lerp(control, t)
	var b := control.lerp(end, t)
	ghost.position = a.lerp(b, t) - ghost.size * 0.5
	var wave := sin(t * PI)
	var dip := 1.0 - 0.06 * wave
	ghost.scale = Vector2(dip, dip)
	ghost.rotation = tilt * wave


func _spawn_rings(from: Vector2, to: Vector2, token_size: float) -> void:
	_rings.append({
		"center": from,
		"age": 0.0,
		"life": RING_LIFE,
		"size": maxf(28.0, token_size),
	})
	_rings.append({
		"center": to,
		"age": 0.0,
		"life": RING_LIFE,
		"size": maxf(28.0, token_size),
	})
	queue_redraw()


func _finish(ghosts: Array, on_done: Callable) -> void:
	for ghost in ghosts:
		if is_instance_valid(ghost):
			ghost.queue_free()
	_blocker.visible = false
	_playing = false
	finished.emit()
	if on_done.is_valid():
		on_done.call()


func _process(delta: float) -> void:
	if _rings.is_empty():
		return
	for ring in _rings:
		ring["age"] = float(ring.get("age", 0.0)) + delta
	var index := _rings.size() - 1
	while index >= 0:
		if float(_rings[index].get("age", 0.0)) >= float(_rings[index].get("life", RING_LIFE)):
			_rings.remove_at(index)
		index -= 1
	queue_redraw()


func _draw() -> void:
	for ring in _rings:
		var age := float(ring.get("age", 0.0))
		var life := maxf(0.01, float(ring.get("life", RING_LIFE)))
		var k := clampf(age / life, 0.0, 1.0)
		var center: Vector2 = ring.get("center", Vector2.ZERO)
		var size := maxf(20.0, float(ring.get("size", 60.0)))
		var alpha := 1.0 - k
		var radius := size * (0.20 + 0.62 * k)
		draw_arc(
			center, radius, 0.0, TAU, 40,
			Color(GOLD.r, GOLD.g, GOLD.b, alpha * 0.54),
			maxf(1.0, 2.4 * (1.0 - k) + 1.0), true
		)
		draw_arc(
			center, radius * 0.74, 0.0, TAU, 32,
			Color(GOLD_LIGHT.r, GOLD_LIGHT.g, GOLD_LIGHT.b, alpha * 0.30),
			maxf(1.0, 1.4 * (1.0 - k) + 0.6), true
		)
