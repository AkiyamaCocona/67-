extends Control

## 大厅背景：宣纸水墨底 + 局部泼墨飞溅层。

const INK_BACKGROUND := preload("res://shaders/ink_background.gdshader")
const SPLASH := preload("res://shaders/lobby_splash.gdshader")


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var base := ColorRect.new()
	base.name = "InkPaper"
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	base.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var base_material := ShaderMaterial.new()
	base_material.shader = INK_BACKGROUND
	base.material = base_material
	add_child(base)

	var splash := ColorRect.new()
	splash.name = "Splash"
	splash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	splash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var splash_material := ShaderMaterial.new()
	splash_material.shader = SPLASH
	splash_material.set_shader_parameter("strength", 1.0)
	splash.material = splash_material
	add_child(splash)
