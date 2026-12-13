extends Control

## 三合一待放置提示层。
## 合成后如果备战席满，玩家必须先在己方两行选一个空格；本层负责拦截输入、
## 显示提示条并把点击位置映射成棋盘格。规则校验仍在 MergeRules/房主。

signal cell_chosen(cell: Vector2i)

const INK := Color("#242b24")
const PAPER := Color("#f3ecd7")
const GOLD := Color("#c8a45e")
const UiLayers := preload("res://scripts/ui/ui_layers.gd")

var _banner: Panel
var _label: Label
var _allowed: Dictionary = {}
var _cell_at: Callable


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = UiLayers.MERGE_PROMPT
	visible = false
	resized.connect(_layout)
	_build()


func _build() -> void:
	if _banner != null:
		return
	_banner = Panel.new()
	_banner.name = "MergeBanner"
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(PAPER.r, PAPER.g, PAPER.b, 0.96)
	style.border_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.92)
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.corner_radius_top_left = 3
	style.corner_radius_top_right = 3
	style.corner_radius_bottom_left = 3
	style.corner_radius_bottom_right = 3
	style.shadow_color = Color(0.02, 0.03, 0.02, 0.35)
	style.shadow_size = 8
	_banner.add_theme_stylebox_override("panel", style)
	add_child(_banner)

	_label = Label.new()
	_label.name = "MergeLabel"
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["KaiTi", "STKaiti", "楷体", "Microsoft YaHei UI", "Microsoft YaHei"])
	font.font_weight = 500
	font.allow_system_fallback = true
	_label.add_theme_font_override("font", font)
	_label.add_theme_font_size_override("font_size", 18)
	_label.add_theme_color_override("font_color", INK)
	_banner.add_child(_label)


func set_visible_prompt(value: bool) -> void:
	if _banner == null:
		_build()
	if not value:
		visible = false
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_allowed.clear()
		return
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_layout()
	move_to_front()


func show_prompt(
	piece_name: String,
	star: int,
	cells: Array,
	cell_at: Callable
) -> void:
	if _banner == null:
		_build()
	_allowed.clear()
	for cell in cells:
		if typeof(cell) == TYPE_VECTOR2I:
			_allowed[cell] = true
	_cell_at = cell_at
	_label.text = "合 成 %d 星 · %s\n请 在 己 方 两 行 选 择 空 格" % [maxi(2, star), piece_name]
	set_visible_prompt(true)


func _layout() -> void:
	if _banner == null:
		return
	var width := minf(520.0, maxf(300.0, size.x - 80.0))
	var height := 86.0
	_banner.size = Vector2(width, height)
	_banner.position = Vector2((size.x - width) * 0.5, 24.0)
	_label.position = Vector2(12.0, 6.0)
	_label.size = Vector2(width - 24.0, height - 12.0)
	_label.add_theme_font_size_override("font_size", maxi(13, int(round(minf(20.0, size.x / 70.0)))))


func _gui_input(event: InputEvent) -> void:
	if not visible:
		return
	if not (event is InputEventMouseButton) or event.button_index != MOUSE_BUTTON_LEFT:
		return
	var button := event as InputEventMouseButton
	if not button.pressed:
		return
	if not _cell_at.is_valid():
		return
	var cell: Vector2i = _cell_at.call(button.position)
	if _allowed.has(cell):
		cell_chosen.emit(cell)
		accept_event()
