extends RefCounted

## 玉牌的绘制层：悬停光晕、投影、浮雕侧边与顶面分缝。
## 由 jade_tile.gd 调用；只画，不读节点状态、不碰规则。


static func draw(
	canvas: CanvasItem,
	view_size: Vector2,
	press_scale: float,
	hover_amount: float,
	selected_amount: float,
	side_color: Color
) -> void:
	if view_size.x < 4.0:
		return

	var w := view_size.x
	# Match the ColorRect's centred scaling so every drawn layer tracks the face.
	var face_rect := Rect2((view_size - view_size * press_scale) * 0.5, view_size * press_scale)
	var radius := maxi(4, int(w * 0.075))

	var elevation := clampf(hover_amount + selected_amount * 0.42, 0.0, 1.0)

	# Warm halo that follows the enlarged face.
	var glow := maxf(hover_amount, selected_amount * 0.58)
	if glow > 0.01:
		var halo := Color(1.0, 0.795, 0.430, 0.060 * glow)
		canvas.draw_style_box(_make_box(halo, radius + 4), face_rect.grow(7.0 + hover_amount * 2.5))
		var inner_halo := Color(1.0, 0.865, 0.540, 0.115 * glow)
		canvas.draw_style_box(_make_box(inner_halo, radius + 2), face_rect.grow(2.2))

	# Cast shadow.  The face stays in its slot, so the shadow carries the sense
	# of height: it slides away from the light at a 45° down-right angle,
	# spreads wider and softens as the tile rises.
	var cast := 2.0 + elevation * 8.0
	var core_alpha := 0.285 * (1.0 - elevation * 0.30)
	for i in range(5):
		var grow := float(i) * (1.9 + elevation * 1.5)
		var alpha := (core_alpha / (1.0 + float(i) * 1.15)) * (0.85 + elevation * 0.28)
		var shadow_rect := Rect2(face_rect.position + Vector2(cast, cast), face_rect.size - Vector2(2.0, 2.0)).grow(grow)
		canvas.draw_style_box(_make_box(Color(0.006, 0.012, 0.009, alpha), radius + i), shadow_rect)

	# Extruded jade side, kept proportional to the scaled face.
	var side_rect := Rect2(face_rect.position + Vector2(1.5, 2.0), face_rect.size - Vector2(3.0, 3.0))
	canvas.draw_style_box(_make_box(side_color, radius), side_rect)
	canvas.draw_style_box(_make_box(side_color.darkened(0.22), radius), Rect2(face_rect.position + Vector2(2.0, 3.4), face_rect.size - Vector2(4.0, 4.4)))

	# A slim warm line under the face separates the polished top from the side.
	canvas.draw_style_box(_make_box(Color(0.71, 0.57, 0.31, 0.18), radius), Rect2(face_rect.position + Vector2(1.0, 0.5), face_rect.size - Vector2(2.0, 2.0)))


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
