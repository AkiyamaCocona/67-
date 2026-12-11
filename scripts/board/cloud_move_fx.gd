extends Control

## 筋斗云腾云轨迹：沿移动弧线留下水墨云团与金色微光。
## 纯表现，不参与规则；由 board.play_cloud_move() 创建并自动销毁。

const IVORY := Color("#efe6cf")
const GOLD := Color("#c7a25c")
const INK := Color("#3a4038")

var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _cell_size := Vector2(64.0, 64.0)
var _duration := 0.46
var _elapsed := 0.0
var _active := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	set_process(false)


func play(
	from_local: Vector2,
	to_local: Vector2,
	cell_size: Vector2,
	duration: float
) -> void:
	_from = from_local
	_to = to_local
	_cell_size = cell_size
	_duration = maxf(0.1, duration)
	_elapsed = 0.0
	_active = true
	z_index = 4
	set_process(true)
	queue_redraw()


func _process(delta: float) -> void:
	if not _active:
		return
	_elapsed += delta
	if _elapsed >= _duration + 0.18:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	if not _active:
		return
	var life := clampf(_elapsed / _duration, 0.0, 1.0)
	var fade := 1.0
	if _elapsed > _duration:
		fade = clampf(1.0 - (_elapsed - _duration) / 0.18, 0.0, 1.0)
	if fade <= 0.0:
		return

	var distance := _from.distance_to(_to)
	var lift := maxf(18.0, _cell_size.y * 0.42)
	var control := (_from + _to) * 0.5 + Vector2(0.0, -lift)
	var puff_radius := maxf(9.0, _cell_size.x * 0.20)
	var head := clampf(life * 1.15, 0.0, 1.0)
	var tail := maxf(0.0, head - 0.62)

	# 云尾：越靠后越淡，云头最亮。
	for i in range(9):
		var offset := float(i) / 8.0
		var u := lerpf(tail, head, offset)
		var point := _bezier(_from, control, _to, u)
		var strength := (0.20 + 0.55 * offset) * fade
		var radius := puff_radius * (0.55 + 0.55 * offset)
		draw_circle(point, radius * 1.18, Color(INK.r, INK.g, INK.b, 0.10 * strength))
		draw_circle(point, radius, Color(IVORY.r, IVORY.g, IVORY.b, 0.40 * strength))
		draw_circle(
			point + Vector2(-radius * 0.28, -radius * 0.20),
			radius * 0.55,
			Color(1.0, 0.98, 0.90, 0.46 * strength)
		)
		draw_arc(
			point, radius, 0.0, TAU, 18,
			Color(GOLD.r, GOLD.g, GOLD.b, 0.30 * strength), 1.2, true
		)

	# 金色微光：沿轨迹稀疏点缀，强调「不是传送」。
	for i in range(6):
		var u := fmod(head + float(i) * 0.13, 1.0)
		var point := _bezier(_from, control, _to, u)
		var alpha := (0.55 - 0.06 * i) * fade
		draw_circle(point, 1.8, Color(1.0, 0.90, 0.60, alpha))

	# 起落点各一圈淡金云环。
	if distance > 1.0:
		draw_arc(_from, puff_radius * 0.7, 0.0, TAU, 22,
			Color(GOLD.r, GOLD.g, GOLD.b, 0.24 * (1.0 - life) * fade), 1.4, true)
		draw_arc(_to, puff_radius * 0.8, 0.0, TAU, 22,
			Color(GOLD.r, GOLD.g, GOLD.b, 0.30 * life * fade), 1.4, true)


func _bezier(a: Vector2, control: Vector2, b: Vector2, t: float) -> Vector2:
	var inv := 1.0 - t
	return a * inv * inv + control * 2.0 * inv * t + b * t * t
