extends RefCounted

## 棋盘坐标标签：A–H / 1–8 的创建、配色与布局。
## 由 board.gd 持有；只读样式标志与朝向，不改棋盘状态。

const FILE_LETTERS := ["A", "B", "C", "D", "E", "F", "G", "H"]

var _labels: Array = []
var _font: SystemFont


func setup() -> void:
	_font = SystemFont.new()
	_font.font_names = PackedStringArray(
		["Georgia", "Times New Roman", "Palatino Linotype"]
	)


func build(layer: Control) -> void:
	for i in range(8):
		var letter: String = FILE_LETTERS[i]
		var top_label := _make_label(letter)
		var bottom_label := _make_label(letter)
		layer.add_child(top_label)
		layer.add_child(bottom_label)
		_labels.append([top_label, bottom_label, "letter", i])

		var rank := str(8 - i)
		var left_label := _make_label(rank)
		var right_label := _make_label(rank)
		layer.add_child(left_label)
		layer.add_child(right_label)
		_labels.append([left_label, right_label, "rank", i])


## 按样式刷新坐标颜色；mural 一套、splash 系（含净涂）一套。
func apply_style(mural: bool, splash: bool) -> void:
	var coord_color := Color(0.800, 0.675, 0.425, 0.50)
	var coord_shadow := Color(0.02, 0.03, 0.02, 0.30)
	var coord_outline := Color(0, 0, 0, 0)
	var outline_size := 0
	if mural:
		coord_color = Color(0.965, 0.900, 0.730, 0.94)
		coord_shadow = Color(0.090, 0.030, 0.018, 0.75)
		coord_outline = Color(0.110, 0.038, 0.022, 0.90)
		outline_size = 3
	elif splash:
		coord_color = Color(0.860, 0.740, 0.500, 0.82)
		coord_shadow = Color(0.050, 0.040, 0.030, 0.70)
		coord_outline = Color(0.070, 0.055, 0.040, 0.80)
		outline_size = 2
	for entry in _labels:
		var first: Label = entry[0]
		var second: Label = entry[1]
		first.add_theme_color_override("font_color", coord_color)
		second.add_theme_color_override("font_color", coord_color)
		first.add_theme_color_override("font_shadow_color", coord_shadow)
		second.add_theme_color_override("font_shadow_color", coord_shadow)
		first.add_theme_color_override("font_outline_color", coord_outline)
		second.add_theme_color_override("font_outline_color", coord_outline)
		first.add_theme_constant_override("outline_size", outline_size)
		second.add_theme_constant_override("outline_size", outline_size)


## 坐标布局；clean（净涂）时把字居中收进细边框带里。
func layout(
	s: float,
	pad: float,
	cell: float,
	font_size: int,
	clean: bool,
	orientation
) -> void:
	for entry in _labels:
		var first: Label = entry[0]
		var second: Label = entry[1]
		var kind: String = entry[2]
		var index: int = entry[3]
		var view_index := _view_coord_index(kind, index, orientation)
		first.add_theme_font_size_override("font_size", font_size)
		second.add_theme_font_size_override("font_size", font_size)
		if clean:
			# The slim frame band is too shallow for the default offsets, so
			# centre the coordinates inside it instead of hanging them beside
			# the playfield.
			var band := pad
			var band_label_h := maxf(12.0, minf(font_size + 4.0, band * 0.80))
			if kind == "letter":
				var bx := pad + view_index * cell
				first.position = Vector2(bx, (band - band_label_h) * 0.5)
				first.size = Vector2(cell, band_label_h)
				second.position = Vector2(bx, s - pad + (band - band_label_h) * 0.5)
				second.size = Vector2(cell, band_label_h)
			else:
				var by := pad + view_index * cell
				var band_w := minf(cell, band * 0.72)
				first.position = Vector2((band - band_w) * 0.5, by)
				first.size = Vector2(band_w, cell)
				second.position = Vector2(s - pad + (band - band_w) * 0.5, by)
				second.size = Vector2(band_w, cell)
			continue
		var label_w := cell
		var label_h := maxf(font_size + 4.0, 14.0)
		if kind == "letter":
			var x := pad + view_index * cell
			first.position = Vector2(x, pad - label_h - maxf(3.0, pad * 0.18))
			first.size = Vector2(cell, label_h)
			second.position = Vector2(x, s - pad + maxf(3.0, pad * 0.10))
			second.size = Vector2(cell, label_h)
		else:
			var y := pad + view_index * cell
			var rank_w := pad * 0.5
			first.position = Vector2(pad * 0.24, y)
			first.size = Vector2(rank_w, cell)
			second.position = Vector2(s - pad * 0.74, y)
			second.size = Vector2(rank_w, cell)


func _view_coord_index(kind: String, core_index: int, orientation) -> int:
	if kind == "letter":
		return orientation.to_view(Vector2i(core_index, 0)).x
	return orientation.to_view(Vector2i(0, core_index)).y


func _make_label(text_value: String) -> Label:
	var label := Label.new()
	label.text = text_value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", _font)
	label.add_theme_color_override("font_color", Color(0.800, 0.675, 0.425, 0.50))
	label.add_theme_color_override("font_shadow_color", Color(0.02, 0.03, 0.02, 0.30))
	label.add_theme_constant_override("shadow_offset_x", 0)
	label.add_theme_constant_override("shadow_offset_y", 1)
	return label
