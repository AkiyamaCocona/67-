extends Button

## 齿轮图标按钮：纯矢量绘制，不依赖字体图标或贴图。
## 只负责显示与转发点击；打开设置由外部连接 pressed 信号。

const INK := Color("#3f493f")
const GOLD := Color("#b8975d")

var _hovered := false


func _ready() -> void:
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	flat = true
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)


func _on_mouse_entered() -> void:
	_hovered = true
	queue_redraw()


func _on_mouse_exited() -> void:
	_hovered = false
	queue_redraw()


func _draw() -> void:
	var extent := minf(size.x, size.y)
	if extent < 4.0:
		return

	var center := size * 0.5
	var radius := extent * 0.46
	var line_w := clampf(extent * 0.075, 1.0, 2.6)
	var color := GOLD.darkened(0.16) if _hovered else Color(INK.r, INK.g, INK.b, 0.62)

	# 8 个齿：外圈每 6 段画 3 段，形成齿与齿槽。
	var points := PackedVector2Array()
	var segments := 48
	for i in segments:
		var angle := TAU * float(i) / float(segments) - PI * 0.5
		var tooth := (i % 6) < 3
		var r := radius if tooth else radius * 0.74
		points.append(center + Vector2(cos(angle), sin(angle)) * r)
	points.append(points[0])
	draw_polyline(points, color, line_w, true)
	draw_arc(center, radius * 0.34, 0.0, TAU, 24, color, line_w, true)
