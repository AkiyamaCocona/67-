extends Control

## 三合动画：三枚棋子沿弧线吸向目标，金色涡旋 + 爆闪 + 星级文字。
## 参考酒馆战棋三连的“聚拢 → 金光 → 合成”节奏；只做表现，不参与规则。
##
## 由 main 在状态同步后调用 play(items)；items 里的坐标是全局坐标。

const PIECE_VIEW_SCRIPT := preload("res://scripts/art/piece_view.gd")
const GOLD := Color("#d8b465")
const GOLD_LIGHT := Color("#f2dda0")
const INK := Color("#242b24")
const UiLayers := preload("res://scripts/ui/ui_layers.gd")

var _bursts: Array = []
var _flash: ColorRect
var _font: SystemFont


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = UiLayers.MERGE_ANIMATION
	_flash = ColorRect.new()
	_flash.name = "MergeFlash"
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Color(GOLD_LIGHT.r, GOLD_LIGHT.g, GOLD_LIGHT.b, 0.0)
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_flash)
	_font = SystemFont.new()
	_font.font_names = PackedStringArray(["KaiTi", "STKaiti", "楷体", "Microsoft YaHei UI", "Microsoft YaHei"])
	_font.font_weight = 700
	_font.allow_system_fallback = true
	set_process(true)


func play(items: Array) -> void:
	for item in items:
		if typeof(item) == TYPE_DICTIONARY:
			_play_item(item)


func _play_item(item: Dictionary) -> void:
	var sources: Array = item.get("sources", [])
	var target: Vector2 = _to_local(item.get("target", Vector2.ZERO))
	var piece: Dictionary = item.get("piece", {})
	var color: Color = item.get("color", Color("#3f493f"))
	var token_size := maxf(28.0, float(item.get("token_size", 72.0)))
	var source_stars: Array = item.get("source_stars", [])
	var count := maxi(1, sources.size())
	for i in sources.size():
		var source_global: Vector2 = sources[i]
		var source := _to_local(source_global)
		var ghost = PIECE_VIEW_SCRIPT.new()
		ghost.name = "MergeGhost%d" % i
		ghost.setup(piece, color, "", PIECE_VIEW_SCRIPT.Mode.TOKEN)
		ghost.set_star(int(source_stars[i]) if i < source_stars.size() else 1)
		ghost.set_ghost(true)
		ghost.set_badges_visible(false)
		ghost.set_interactive(false)
		ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ghost.size = Vector2(token_size, token_size)
		ghost.pivot_offset = ghost.size * 0.5
		ghost.position = source - ghost.size * 0.5
		add_child(ghost)

		var delta := target - source
		var normal := Vector2(-delta.y, delta.x).normalized()
		var bulge := clampf(delta.length() * 0.16, 18.0, 64.0)
		if i % 2 == 1:
			bulge = -bulge
		var mid := source.lerp(target, 0.5) + normal * bulge
		var delay := float(i) * 0.045
		var tween := create_tween()
		tween.tween_interval(delay)
		tween.tween_method(
			func(t: float) -> void: _set_quad(ghost, source, mid, target, t),
			0.0, 1.0, 0.42
		).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.parallel().tween_property(ghost, "scale", Vector2(0.52, 0.52), 0.42)
		tween.parallel().tween_property(ghost, "rotation", (0.28 if i % 2 == 0 else -0.28), 0.42)
		tween.parallel().tween_property(ghost, "modulate:a", 0.12, 0.42)
		tween.tween_callback(ghost.queue_free)

	var burst_delay := 0.42 + maxf(0.0, float(count - 1) * 0.045)
	var burst_tween := create_tween()
	burst_tween.tween_interval(burst_delay)
	burst_tween.tween_callback(func() -> void: _spawn_burst(item, target))


func _set_quad(ghost: Control, start: Vector2, control: Vector2, end: Vector2, t: float) -> void:
	var a := start.lerp(control, t)
	var b := control.lerp(end, t)
	ghost.position = a.lerp(b, t) - ghost.size * 0.5


func _spawn_burst(item: Dictionary, target: Vector2) -> void:
	var recycled := bool(item.get("recycled", false))
	var pending := bool(item.get("pending", false))
	var star := int(item.get("new_star", 2))
	var color := Color("#b2382b") if recycled else GOLD
	_bursts.append({
		"center": target,
		"age": 0.0,
		"life": 0.72,
		"color": color,
		"star": star,
		"recycled": recycled,
	})
	var text := "回 收 · 返 还 份 数"
	if not recycled:
		text = "三 合 一 · %d 星" % maxi(2, star)
		if pending:
			text += " · 待 放 置"
	_spawn_text(target, text, color)
	_pop_target(item.get("target_view"))
	_flash.color = Color(GOLD_LIGHT.r, GOLD_LIGHT.g, GOLD_LIGHT.b, 0.0)
	var flash_tween := create_tween()
	flash_tween.tween_property(_flash, "color:a", 0.20, 0.06)
	flash_tween.tween_property(_flash, "color:a", 0.0, 0.34)
	queue_redraw()


func _pop_target(target_view) -> void:
	if target_view == null or not is_instance_valid(target_view):
		return
	var base_scale: Vector2 = target_view.scale
	target_view.scale = base_scale * 0.58
	var tween := create_tween()
	tween.tween_property(target_view, "scale", base_scale, 0.34) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _spawn_text(center: Vector2, text: String, color: Color) -> void:
	var label := Label.new()
	label.name = "MergeText"
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", _font)
	label.add_theme_font_size_override("font_size", 26)
	label.add_theme_color_override("font_color", GOLD_LIGHT)
	label.add_theme_color_override("font_shadow_color", Color(0.05, 0.04, 0.02, 0.90))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 2)
	label.add_theme_color_override("font_outline_color", Color(color.r, color.g, color.b, 0.85))
	label.add_theme_constant_override("outline_size", 3)
	label.size = Vector2(420.0, 44.0)
	label.position = center - label.size * 0.5 + Vector2(0.0, -48.0)
	add_child(label)
	var tween := create_tween()
	tween.tween_property(label, "position:y", label.position.y - 22.0, 0.78) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(label, "modulate:a", 0.0, 0.78) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(label.queue_free)


func _process(delta: float) -> void:
	if _bursts.is_empty():
		return
	for burst in _bursts:
		burst["age"] = float(burst.get("age", 0.0)) + delta
	_bursts = _bursts.filter(func(b): return float(b.get("age", 0.0)) < float(b.get("life", 0.72)))
	queue_redraw()


func _draw() -> void:
	for burst in _bursts:
		var center: Vector2 = burst.get("center", Vector2.ZERO)
		var age := float(burst.get("age", 0.0))
		var life := maxf(0.01, float(burst.get("life", 0.72)))
		var p := clampf(age / life, 0.0, 1.0)
		var color: Color = burst.get("color", GOLD)
		var recycled := bool(burst.get("recycled", false))
		var star := int(burst.get("star", 2))
		var fade := 1.0 - p
		# 三圈金色涡旋。
		for ring in 3:
			var radius := 16.0 + 72.0 * p + float(ring) * 13.0
			var alpha := fade * (0.66 - float(ring) * 0.13)
			draw_arc(
				center, radius, -PI * 0.5 + p * 3.0 + float(ring),
				PI * 1.4 + p * 3.0 + float(ring), 48,
				Color(color.r, color.g, color.b, alpha), 2.0, true
			)
		# 放射金光。
		var rays := 8 if recycled else 14
		for i in rays:
			var angle := TAU * float(i) / float(rays) + p * 1.2
			var inner := 12.0 + 22.0 * p
			var outer := inner + (42.0 if recycled else 64.0) * (0.7 + 0.3 * fade)
			draw_line(
				center + Vector2(cos(angle), sin(angle)) * inner,
				center + Vector2(cos(angle), sin(angle)) * outer,
				Color(color.r, color.g, color.b, fade * 0.72),
				2.4, true
			)
		# 3★ 额外外环。
		if star >= 3 and not recycled:
			draw_arc(
				center, 54.0 + 86.0 * p, 0.0, TAU, 64,
				Color(GOLD_LIGHT.r, GOLD_LIGHT.g, GOLD_LIGHT.b, fade * 0.45), 3.0, true
			)
		# 中心亮点。
		draw_circle(center, 30.0 * fade, Color(GOLD_LIGHT.r, GOLD_LIGHT.g, GOLD_LIGHT.b, fade * 0.65))


func _to_local(global_pos: Vector2) -> Vector2:
	return get_global_transform().affine_inverse() * global_pos
