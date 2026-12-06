extends ColorRect

## 水墨转场：progress 0 → 1 后执行回调（切换场景）。

const WIPE_SHADER := preload("res://shaders/ink_wipe.gdshader")

var _playing := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	z_index = 4090
	var material := ShaderMaterial.new()
	material.shader = WIPE_SHADER
	material.set_shader_parameter("progress", 0.0)
	self.material = material


func play(callback: Callable) -> void:
	if _playing:
		return
	_playing = true
	visible = true
	var material := self.material as ShaderMaterial
	if material != null:
		material.set_shader_parameter("progress", 0.0)
	var tween := create_tween()
	tween.tween_method(func(value: float) -> void:
		if material != null:
			material.set_shader_parameter("progress", value)
	, 0.0, 1.0, 0.34).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tween.tween_callback(callback)
