extends Control

## 英雄到技能面板的金色连接线：呼吸光 + 小菱形端点。
## 只做绘制；几何与 reveal 由 HeroSkillMenu 传入。

const GOLD := Color("#b8975d")

var _hero_rect := Rect2()
var _panel_rect := Rect2()
var _side := "right"
var _reveal := 0.0
var _ui := 1.0
var _anim_time := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_geometry(hero_rect: Rect2, panel_rect: Rect2, side: String, ui: float) -> void:
	_hero_rect = hero_rect
	_panel_rect = panel_rect
	_side = side
	_ui = maxf(0.5, ui)
	queue_redraw()


func set_reveal(value: float) -> void:
	_reveal = clampf(value, 0.0, 1.0)
	queue_redraw()


func set_time(value: float) -> void:
	_anim_time = value
	if _reveal > 0.001:
		queue_redraw()


func _draw() -> void:
	if _reveal <= 0.001:
		return
	var right := _side == "right"
	var hero_center := _hero_rect.get_center()
	var hero_edge := Vector2(
		_hero_rect.end.x if right else _hero_rect.position.x,
		hero_center.y
	)
	var panel_edge := Vector2(
		_panel_rect.position.x if right else _panel_rect.end.x,
		_panel_rect.get_center().y
	)
	var end := hero_edge.lerp(panel_edge, _reveal)
	var breath := 0.5 + 0.5 * sin(_anim_time * 2.6)
	var alpha := (0.48 + breath * 0.16) * _reveal
	var line_w := maxf(1.0, 1.35 * _ui)

	draw_line(
		hero_edge,
		end,
		Color(GOLD.r, GOLD.g, GOLD.b, 0.12 * _reveal),
		maxf(4.0, 5.0 * _ui),
		true
	)
	draw_line(
		hero_edge,
		end,
		Color(GOLD.r, GOLD.g, GOLD.b, alpha),
		line_w,
		true
	)

	var glow_r := maxf(3.0, 5.0 * _ui)
	draw_circle(hero_edge, glow_r, Color(GOLD.r, GOLD.g, GOLD.b, 0.10 * _reveal))
	draw_arc(
		hero_edge,
		glow_r * 1.15,
		0.0,
		TAU,
		18,
		Color(GOLD.r, GOLD.g, GOLD.b, 0.42 * _reveal),
		maxf(1.0, 1.0 * _ui),
		true
	)

	var d := maxf(2.0, 3.2 * _ui)
	var diamond := PackedVector2Array([
		end + Vector2(0.0, -d),
		end + Vector2(d, 0.0),
		end + Vector2(0.0, d),
		end + Vector2(-d, 0.0),
	])
	draw_colored_polygon(diamond, Color(GOLD.r, GOLD.g, GOLD.b, 0.90 * _reveal))
