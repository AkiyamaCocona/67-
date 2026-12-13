extends RefCounted

## 棋盘自身的绘制层：漆板接触阴影与暖色边缘反光。
## 由 board.gd 的 _draw() 调用；只画，不读对局状态。


## bare 为 true（素面盘面）时阴影就是瓷砖间的深槽，不再画漆板层。
static func draw(canvas: Control, bare: bool) -> void:
	var s := minf(canvas.size.x, canvas.size.y)
	if s < 120.0:
		return

	# Wide, soft contact shadow.  Tight enough to survive the board now filling
	# almost the entire vertical canvas, including on 16:9 displays.
	var base := Rect2(Vector2.ZERO, canvas.size)
	var radius := int(s * 0.032)
	var layers := 9
	for i in range(layers - 1, -1, -1):
		var grow := float(i) * s * 0.0035 + s * 0.0025
		var falloff := 1.0 - float(i) / float(layers)
		var alpha := 0.075 * falloff * falloff
		var rect := base.grow(grow)
		rect.position.y += s * 0.008 + grow * 0.20
		canvas.draw_style_box(
			_make_shadow_box(Color(0.012, 0.018, 0.013, alpha), radius + i * 2), rect
		)

	# The bare board has no lacquer slab, so the shadow layers above also become
	# the dark grooves between tiles.  There is nothing else to draw.
	if bare:
		return

	canvas.draw_style_box(
		_make_shadow_box(Color(0.010, 0.016, 0.012, 0.24), radius + 1),
		Rect2(Vector2(1.0, 1.0), canvas.size - Vector2(2.0, 2.0)).grow(s * 0.002)
	)

	# Warm reflected light at the very edge of the lacquer.
	canvas.draw_style_box(
		_make_shadow_box(Color(0.82, 0.67, 0.36, 0.030), radius + 5),
		base.grow(s * 0.006)
	)


static func _make_shadow_box(color: Color, radius: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.corner_radius_top_left = radius
	box.corner_radius_top_right = radius
	box.corner_radius_bottom_left = radius
	box.corner_radius_bottom_right = radius
	box.anti_aliasing = true
	box.anti_aliasing_size = 1.0
	return box
