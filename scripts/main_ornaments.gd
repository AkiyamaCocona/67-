extends RefCounted

## 主界面装饰构建：右侧背景书法块占位（2026-12-17 已删除全部文字/印章/金线菱形装饰，
## 只保留空占位维持原布局与右侧留白）、右侧竖排名与底部「ESC 设置 + 齿轮」提示行。
## 由 main.gd 的 _ready() 调用；只建显示节点。

var _m = null


## main 是 main.gd 实例；所有节点都挂在它身上。
func setup(main) -> void:
	_m = main


func build_left() -> void:
	# 背景书法块占位：正文/印章/诗句/金线菱形已全部删除（留白给背景宣纸纹理），
	# 仍保留 Calligraphy 节点与位置/可见性计算，保证棋盘、商店、右侧留白布局不变。
	_m._left_group = Control.new()
	_m._left_group.name = "Calligraphy"
	_m._left_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_m._left_group.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_m._left_group.modulate = Color(1, 1, 1, 0)
	_m.add_child(_m._left_group)


func build_right() -> void:
	_m._right_group = Control.new()
	_m._right_group.name = "SideNamesGroup"
	_m._right_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_m._right_group.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_m._right_group.modulate = Color(1, 1, 1, 0)
	_m._right_group.z_index = _m.UiLayers.RIGHT_COLUMN
	_m.add_child(_m._right_group)

	_m._side_names = _m.SIDE_NAMES_SCRIPT.new()
	_m._side_names.name = "SideNames"
	_m._side_names.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_m._side_names.setup(_m._kai_font)
	_m._right_group.add_child(_m._side_names)


func build_hint() -> void:
	_m._hint_group = Control.new()
	_m._hint_group.name = "SettingsHint"
	_m._hint_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_m._hint_group.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_m._hint_group.modulate = Color(1, 1, 1, 0)
	_m.add_child(_m._hint_group)

	_m._hint = _m._make_chinese_label(
		"G 仓 库 · E S C 设 置" if _m._sandbox_mode else "E S C   设 置",
		12,
		Color(_m.INK.r, _m.INK.g, _m.INK.b, 0.46)
	)
	_m._hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_m._hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_m._hint_group.add_child(_m._hint)

	_m._gear_button = _m.GEAR_ICON_SCRIPT.new()
	_m._gear_button.name = "SettingsGear"
	_m._gear_button.tooltip_text = "设置（ESC）"
	_m._gear_button.pressed.connect(_m._open_settings)
	_m._hint_group.add_child(_m._gear_button)
