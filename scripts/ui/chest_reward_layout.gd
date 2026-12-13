extends RefCounted

## 宝箱浮层的本地布局：面板居中、标题/提示、打开/关闭按钮与候选卡排布。
## 由 chest_reward_view.gd 的 _layout_local() 转发；不读对局状态。

var _v = null


## view 是 chest_reward_view.gd 实例；布局结果直接写在它的控件上。
func setup(view) -> void:
	_v = view


func layout_local() -> void:
	if _v._panel == null:
		return
	var screen: Vector2 = _v.size
	if screen.x < 2.0 or screen.y < 2.0:
		return
	var ui: float = _v._ui
	var panel_w := minf(screen.x * 0.84, 1180.0 * ui)
	var panel_h := minf(screen.y * 0.64, 560.0 * ui)
	_v._panel.size = Vector2(panel_w, panel_h)
	_v._panel.position = (screen - _v._panel.size) * 0.5
	_v._panel.pivot_offset = _v._panel.size * 0.5

	var pad := clampf(26.0 * ui, 14.0, 42.0)
	_v._title.position = Vector2(pad, pad * 0.55)
	_v._title.size = Vector2(panel_w - pad * 2.0, 46.0 * ui)
	_v._subtitle.position = Vector2(pad, pad * 0.55 + 44.0 * ui)
	_v._subtitle.size = Vector2(panel_w - pad * 2.0, 24.0 * ui)

	_v._hint.position = Vector2(pad, panel_h - 56.0 * ui)
	_v._hint.size = Vector2(panel_w - pad * 2.0 - 170.0 * ui, 22.0 * ui)

	# 关闭/打开按钮放在面板右侧、垂直居中；右侧留一条按钮栏，避免压住候���卡。
	var control_gutter := 150.0 * ui
	_v._close_button.size = Vector2(126.0 * ui, 42.0 * ui)
	_v._close_button.position = Vector2(
		panel_w - _v._close_button.size.x - 16.0 * ui,
		(panel_h - _v._close_button.size.y) * 0.5
	)
	_v._close_button.add_theme_font_size_override(
		"font_size", maxi(12, int(round(15.0 * ui)))
	)

	_v._open_button.size = Vector2(240.0 * ui, 56.0 * ui)
	_v._open_button.position = (Vector2(panel_w, panel_h) - _v._open_button.size) * 0.5
	_v._open_button.add_theme_font_size_override(
		"font_size", maxi(14, int(round(20.0 * ui)))
	)

	# 常驻「打开」按钮：叠在关闭按钮中心，尺寸更大、带光环。
	var close_center: Vector2 = _v._panel.position \
		+ _v._close_button.position + _v._close_button.size * 0.5
	_v._reopen_button.size = Vector2(150.0 * ui, 50.0 * ui)
	_v._reopen_button.position = close_center - _v._reopen_button.size * 0.5
	_v._reopen_button.pivot_offset = _v._reopen_button.size * 0.5
	_v._reopen_button.add_theme_font_size_override(
		"font_size", maxi(14, int(round(18.0 * ui)))
	)

	var halo_extent = maxf(_v._reopen_button.size.x, _v._reopen_button.size.y) + 44.0 * ui
	_v._reopen_halo.size = Vector2(halo_extent, halo_extent)
	_v._reopen_halo.position = _v._reopen_button.position \
		+ _v._reopen_button.size * 0.5 - _v._reopen_halo.size * 0.5

	var area_x := pad
	var area_y := pad * 0.55 + 78.0 * ui
	var area_w := panel_w - pad * 2.0 - control_gutter
	var area_h := panel_h - area_y - 74.0 * ui
	var visible_cards: Array = []
	for card in _v._cards:
		if card.visible:
			visible_cards.append(card)
	if visible_cards.is_empty():
		return

	var count := visible_cards.size()
	var gap := 14.0 * ui
	var card_w := (area_w - gap * float(count - 1)) / float(count)
	if count == 1:
		card_w = minf(card_w * 0.58, 470.0 * ui)
	var card_h := minf(area_h, card_w / 2.35)
	card_w = card_h * 2.35
	var total_w := card_w * float(count) + gap * float(count - 1)
	var start_x := area_x + (area_w - total_w) * 0.5
	var start_y := area_y + (area_h - card_h) * 0.5
	for i in count:
		var card = visible_cards[i]
		card.position = Vector2(start_x + float(i) * (card_w + gap), start_y)
		card.size = Vector2(card_w, card_h)
		card.layout_for(Vector2(card_w, card_h), ui)
