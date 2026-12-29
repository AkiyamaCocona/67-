extends RefCounted

## 沙盒调整面板的布局落点叶子：把 sandbox_stat_menu_layout.metrics 的结果
## 应用到面板节点子控件与字号；并记录当前值格相对矩形（内联输入框用）。

const StatRules := preload("res://core/rules/sandbox_stat_rules.gd")
const LAYOUT := preload("res://scripts/sandbox/sandbox_stat_menu_layout.gd")


static func apply(panel, metrics: Dictionary) -> void:
	var panel_rect: Rect2 = metrics["panel"]
	panel._ui = float(metrics["ui"])
	panel.position = panel_rect.position
	panel.size = panel_rect.size
	var side_name := str(metrics["side"])
	if side_name in ["above", "below"]:
		panel.pivot_offset = Vector2(panel_rect.size.x * 0.5, panel_rect.size.y * 0.5)
	elif side_name == "right":
		panel.pivot_offset = Vector2(0.0, panel_rect.size.y * 0.5)
	else:
		panel.pivot_offset = Vector2(panel_rect.size.x, panel_rect.size.y * 0.5)
	_place(panel._paper, metrics["paper"], panel_rect)
	_place(panel._inner, metrics["inner"], panel_rect)
	_place(panel._seal, metrics["seal"], panel_rect)
	panel._seal.pivot_offset = panel._seal.size * 0.5
	panel._seal_label.add_theme_font_size_override(
		"font_size", maxi(9, int(round(15.0 * panel._ui)))
	)
	_place_with_font(panel._title, metrics["title"], panel_rect, 17.0, panel._ui)
	_place(panel._rule, metrics["rule"], panel_rect)
	_place_with_font(panel._atk_label, metrics["label_atk"], panel_rect, 13.0, panel._ui)
	_place_with_font(panel._hp_label, metrics["label_hp"], panel_rect, 13.0, panel._ui)
	_place_row(
		panel, metrics["slots_atk"], panel_rect, panel._atk_steps, panel._atk_value,
		StatRules.STAT_ATK
	)
	_place_row(
		panel, metrics["slots_hp"], panel_rect, panel._hp_steps, panel._hp_value,
		StatRules.STAT_HP
	)
	_place_with_font(panel._reset_button, metrics["reset"], panel_rect, 13.0, panel._ui)
	_place_with_font(panel._footer, metrics["footer"], panel_rect, 10.0, panel._ui)
	panel._edit.add_theme_font_size_override(
		"font_size", maxi(11, int(round(15.0 * panel._ui)))
	)
	if panel._editing_stat != "":
		panel.place_edit(panel._editing_stat)


static func _place(node: Control, rect: Rect2, panel_rect: Rect2) -> void:
	node.position = rect.position - panel_rect.position
	node.size = rect.size


static func _place_with_font(
	node: Control, rect: Rect2, panel_rect: Rect2, base_size: float, ui: float
) -> void:
	_place(node, rect, panel_rect)
	if node is Label or node is Button:
		node.add_theme_font_size_override(
			"font_size", maxi(8, int(round(base_size * ui)))
		)


static func _place_row(
	panel, slots: Array, panel_rect: Rect2, steps: Array, value_button: Button,
	stat: String
) -> void:
	var step_i := 0
	for i in slots.size():
		var rect: Rect2 = slots[i]
		if i == LAYOUT.VALUE_SLOT_INDEX:
			panel._slots_rel[stat] = Rect2(
				rect.position - panel_rect.position, rect.size
			)
			_place(value_button, rect, panel_rect)
			value_button.add_theme_font_size_override(
				"font_size", maxi(11, int(round(15.0 * panel._ui)))
			)
			continue
		if step_i < steps.size():
			var button = steps[step_i]
			_place(button, rect, panel_rect)
			button.add_theme_font_size_override(
				"font_size", maxi(10, int(round(14.0 * panel._ui)))
			)
		step_i += 1
