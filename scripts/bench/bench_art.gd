extends RefCounted

## 备战席的绘制层：与棋盘一致的「浮起漆板」外阴影。
## 由 bench_view.gd 调用；只画，不读对局状态。


static func draw(view: Control) -> void:
	if view.size.x < 8.0:
		return
	# 与棋盘同样的「浮起漆板」外阴影：近边深、向外快速衰减。
	# 以备战席长边为基准，保证在默认分辨率下与左侧棋盘的阴影范围观感一致。
	# 阴影会向商店方向延伸，但商店 z_index 更高，会盖在阴影之上。
	var s := maxf(view.size.x, view.size.y)
	var base := Rect2(Vector2.ZERO, view.size)
	var radius := maxi(2, int(s * 0.032))
	var layers := 9
	for i in range(layers - 1, -1, -1):
		var grow := float(i) * s * 0.0055 + s * 0.0035
		var falloff := 1.0 - float(i) / float(layers)
		var alpha := 0.075 * falloff * falloff
		var rect := base.grow(grow)
		rect.position.y += s * 0.004 + grow * 0.15
		view.draw_style_box(
			_make_box(Color(0.012, 0.018, 0.013, alpha), radius + i * 2),
			rect
		)


static func _make_box(color: Color, radius: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.corner_radius_top_left = radius
	box.corner_radius_top_right = radius
	box.corner_radius_bottom_left = radius
	box.corner_radius_bottom_right = radius
	box.anti_aliasing = true
	box.anti_aliasing_size = 1.0
	return box
