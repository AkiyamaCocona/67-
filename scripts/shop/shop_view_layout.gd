extends RefCounted

## 商店面板的布局：面板矩形、纸底/金框、升级/刷新/锁定行与 5 个货位。
## 由 shop_view.gd 的 layout_for() 转发；数值来自 shop_layout.gd。

const ShopLayout := preload("res://scripts/shop/shop_layout.gd")

var _v = null


## view 是 shop_view.gd 实例；布局结果直接写在它的控件上。
func setup(view) -> void:
	_v = view


func layout_for(screen_size: Vector2, left_x := -1.0) -> void:
	if not _v._built:
		return
	var metrics := ShopLayout.metrics_for(screen_size, left_x)
	_v._ui = float(metrics["ui"])
	var panel_rect: Rect2 = metrics["panel"]
	_v._panel.position = panel_rect.position
	_v._panel.size = panel_rect.size
	_v._panel.pivot_offset = _v._panel.size * 0.5
	_layout_frame()
	_v._header.layout_for(_v._panel.size.x, _v._ui)
	_layout_controls()
	_layout_slots()


func _layout_frame() -> void:
	var inset = maxf(1.0, 1.0 * _v._ui)
	_v._paper.position = Vector2(inset, inset)
	_v._paper.size = _v._panel.size - Vector2(inset * 2.0, inset * 2.0)

	var inner_inset = 9.0 * _v._ui
	_v._inner.position = Vector2(inner_inset, inner_inset)
	_v._inner.size = _v._panel.size - Vector2(inner_inset * 2.0, inner_inset * 2.0)


func _layout_controls() -> void:
	var w = _v._panel.size.x
	var margin = 16.0 * _v._ui
	var avail: float = w - margin * 2.0
	var gap = 8.0 * _v._ui
	var row_h = 30.0 * _v._ui
	var row_y = 80.0 * _v._ui

	# 星级显示与升级按钮同一行：左侧「星级 + 菱形 + 一星」，右侧升级按钮。
	var caption_w = maxf(34.0 * _v._ui, 28.0)
	_v._level_caption.position = Vector2(margin, row_y)
	_v._level_caption.size = Vector2(caption_w, row_h)
	_v._level_caption.add_theme_font_size_override(
		"font_size", maxi(10, int(round(10.0 * _v._ui)))
	)

	var pip_size = 8.0 * _v._ui
	var pip_gap = 6.0 * _v._ui
	var pips_w = pip_size * _v._max_stars + pip_gap * (_v._max_stars - 1)
	var pip_x = margin + caption_w + 6.0 * _v._ui
	var pip_y: float = row_y + (row_h - pip_size) * 0.5
	for i in _v._level_pips.size():
		var pip: Panel = _v._level_pips[i]
		pip.position = Vector2(pip_x + i * (pip_size + pip_gap), pip_y)
		pip.size = Vector2(pip_size, pip_size)

	var value_x = pip_x + pips_w + 6.0 * _v._ui
	var value_w = maxf(34.0 * _v._ui, 30.0)
	_v._level_value.position = Vector2(value_x, row_y)
	_v._level_value.size = Vector2(value_w, row_h)
	_v._level_value.add_theme_font_size_override(
		"font_size", maxi(10, int(round(10.0 * _v._ui)))
	)

	var upgrade_x: float = value_x + value_w + gap
	_v._upgrade_button.position = Vector2(upgrade_x, row_y)
	_v._upgrade_button.size = Vector2(w - margin - upgrade_x, row_h)
	_v._upgrade_button.add_theme_font_size_override(
		"font_size", maxi(11, int(round(13.0 * _v._ui)))
	)
	_layout_button_cost(_v._upgrade_cost, _v._upgrade_button, row_h)

	var row2_y: float = row_y + row_h + gap
	var row2_h = 30.0 * _v._ui
	var refresh_w: float = avail * 0.55
	_v._refresh_button.position = Vector2(margin, row2_y)
	_v._refresh_button.size = Vector2(refresh_w, row2_h)
	_v._refresh_button.add_theme_font_size_override(
		"font_size", maxi(11, int(round(13.0 * _v._ui)))
	)
	_layout_button_cost(_v._refresh_cost, _v._refresh_button, row2_h)

	_v._lock_button.position = Vector2(margin + refresh_w + gap, row2_y)
	_v._lock_button.size = Vector2(avail - refresh_w - gap, row2_h)
	_v._lock_button.add_theme_font_size_override(
		"font_size", maxi(11, int(round(13.0 * _v._ui)))
	)


func _layout_button_cost(label: Label, button: Button, row_h: float) -> void:
	label.position = Vector2(button.size.x - 44.0 * _v._ui, 0.0)
	label.size = Vector2(34.0 * _v._ui, row_h)
	label.add_theme_font_size_override("font_size", maxi(10, int(round(10.0 * _v._ui))))


func _layout_slots() -> void:
	var w = _v._panel.size.x
	var h = _v._panel.size.y
	var margin = 16.0 * _v._ui
	var footer_h = 16.0 * _v._ui
	var footer_y: float = h - margin - footer_h
	var divider_y = 156.0 * _v._ui
	var slots_y = divider_y + 9.0 * _v._ui

	var avail_w: float = w - margin * 2.0
	var avail_h = maxf(1.0, footer_y - slots_y - 6.0 * _v._ui)
	var row_gap = 5.0 * _v._ui
	var row_h := maxf(
		1.0,
		(avail_h - row_gap * (ShopLayout.SLOT_COUNT - 1)) / float(ShopLayout.SLOT_COUNT)
	)

	for i in _v._slots.size():
		var slot: Control = _v._slots[i]
		slot.position = Vector2(margin, slots_y + i * (row_h + row_gap))
		slot.layout_for(Vector2(avail_w, row_h), _v._ui)

	_v._footer.position = Vector2(0.0, footer_y)
	_v._footer.size = Vector2(w, footer_h)
	_v._footer.add_theme_font_size_override(
		"font_size", maxi(9, int(round(10.0 * _v._ui)))
	)
