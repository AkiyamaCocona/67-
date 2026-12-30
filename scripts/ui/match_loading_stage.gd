extends RefCounted

## 加载层画面子节点：宣纸加载页 + 墨迹遮罩 ColorRect（复用 ink_wipe.gdshader）。
## 纯表现层；由 MatchLoadingOverlay 持有，可脱离场景树构建（便于 headless 单测）。

const PAGE_SCRIPT := preload("res://scripts/ui/match_loading_page.gd")
const WIPE_SHADER := preload("res://shaders/ink_wipe.gdshader")

var _page = null
var _wipe: ColorRect = null
var _wipe_material: ShaderMaterial = null
var _built := false


## 一次性构建子节点并挂到 parent（CanvasLayer）；重复调用幂等。
func build(parent: Node, layer: int) -> void:
	if _built:
		return
	_built = true
	if parent is CanvasLayer:
		(parent as CanvasLayer).layer = layer
	_page = PAGE_SCRIPT.new()
	_page.name = "LoadingPage"
	parent.add_child(_page)
	_page.call("setup")
	_page.visible = false
	_wipe = ColorRect.new()
	_wipe.name = "InkWipe"
	_wipe.mouse_filter = Control.MOUSE_FILTER_STOP
	_wipe.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_wipe_material = ShaderMaterial.new()
	_wipe_material.shader = WIPE_SHADER
	_wipe_material.set_shader_parameter("progress", 0.0)
	_wipe.material = _wipe_material
	parent.add_child(_wipe)


func is_built() -> bool:
	return _built


func page():
	return _page


func wipe() -> ColorRect:
	return _wipe


func page_visible() -> bool:
	return _page != null and bool(_page.visible)


func set_page_visible(value: bool) -> void:
	if _page != null:
		_page.visible = value


func set_progress(value: float) -> void:
	if _page != null:
		_page.set_progress(value)


func set_wipe(value: float) -> void:
	if _wipe_material != null:
		_wipe_material.set_shader_parameter("progress", clampf(value, 0.0, 1.0))


## 一轮开始前复位：隐藏页面、进度 0、墨迹透明。
func reset() -> void:
	set_progress(0.0)
	set_page_visible(false)
	set_wipe(0.0)
