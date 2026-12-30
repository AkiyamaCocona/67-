extends RefCounted

## 飘字通用叶子（纯表现）：在棋盘指定全局位置生成一枚上浮淡出的文字 Label，
## 挂到 board.add_fx（TileEffects 层，z 1000，沿用既有层级）。
## 由治疗「+N」/ 回合开始「临 时 +N」等表现复用；不读规则、不改状态、无新命令 / 快照字段 / signal。
## 180° 只由传入的棋盘格心屏幕坐标决定；不旋转文字。测试 / 无树环境安全跳过补间。

const FADE_IN := 0.06
const RISE_TIME := 0.55
const HOLD := 0.18
const FADE_OUT := 0.38


static func spawn(
	canvas,
	global_pos: Vector2,
	text: String,
	color: Color,
	outline: Color,
	base_size := 72.0,
	rise := 0.55,
	delay := 0.0,
	node_name := "FloatTextPopup"
) -> Label:
	if text == "" or canvas == null or typeof(canvas) != TYPE_OBJECT:
		return null
	if not canvas.has_method("add_fx"):
		return null
	if canvas.has_method("is_inside_tree") and not canvas.is_inside_tree():
		return null
	var label := Label.new()
	label.name = node_name
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", _font())
	label.add_theme_font_size_override("font_size", maxi(14, int(round(base_size * 0.26))))
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", outline)
	label.add_theme_constant_override("outline_size", 4)
	label.size = Vector2(maxf(96.0, base_size * 1.4), maxf(30.0, base_size * 0.40))
	var local_center: Vector2 = global_pos
	if canvas.has_method("get_global_transform"):
		local_center = canvas.get_global_transform().affine_inverse() * global_pos
	label.position = local_center - label.size * 0.5 + Vector2(0.0, -base_size * 0.15)
	label.modulate.a = 0.0
	canvas.add_fx(label)
	if not label.is_inside_tree():
		return label
	var tween := label.create_tween()
	if delay > 0.0:
		tween.tween_interval(delay)
	tween.tween_property(label, "modulate:a", 1.0, FADE_IN)
	tween.parallel().tween_property(
		label, "position:y", label.position.y - base_size * rise, RISE_TIME
	).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(label, "modulate:a", 0.0, FADE_OUT).set_delay(HOLD)
	tween.tween_callback(label.queue_free)
	return label


static func _font() -> SystemFont:
	var font := SystemFont.new()
	font.font_names = PackedStringArray([
		"KaiTi", "STKaiti", "楷体", "Microsoft YaHei UI", "Microsoft YaHei",
		"Segoe UI", "Arial",
	])
	font.font_weight = 700
	return font
