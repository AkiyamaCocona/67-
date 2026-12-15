extends RefCounted

## 主界面布局：棋盘、商店、备战席、金币牌、铲子、书法块、提示行与各浮层。
## 由 main.gd 的 _layout() 转发；只摆位置，不读规则状态。

var _m = null


## main 是 main.gd 实例；所有控件都借用它的引用。
func setup(main) -> void:
	_m = main


func layout() -> void:
	if not is_instance_valid(_m._board):
		return
	var s: Vector2 = _m.size
	if s.x < 2.0 or s.y < 2.0:
		return

	# The board is height-led and hugs the left edge of the screen; the
	# calligraphy column moves to its right, and the small seal mark is pinned
	# to the far right.  The bare variant has no border band, so it can claim
	# more of the canvas.
	var style_cfg: Dictionary = _m.BOARD_STYLES[_m._style_index]
	var board_size := clampf(
		minf(s.x * float(style_cfg["width"]), s.y * float(style_cfg["height"])),
		360.0,
		4000.0
	)
	# Left gap matches the top/bottom gaps so the board sits flush in the
	# corner instead of floating with a wider margin on the left.
	var board_y := (s.y - board_size) * 0.5 - s.y * 0.002
	var board_x := maxf(board_y, 0.0)
	_m._board.size = Vector2(board_size, board_size)
	_m._board.position = Vector2(board_x, board_y)
	_m._board.pivot_offset = _m._board.size * 0.5

	# Scale the peripheral art direction together with the board.  This keeps
	# the composition identical at 900p, 1080p, 1440p and 4K instead of making
	# the calligraphy look smaller as the display grows.
	var ui = clampf(board_size / _m.REFERENCE_BOARD_SIZE, 0.72, 2.8)

	_m._title_char_a.position = Vector2(0, 0) * ui
	_m._title_char_a.size = Vector2(86, 82) * ui
	_m._set_label_size(_m._title_char_a, 66, ui)

	_m._title_char_b.position = Vector2(0, 65) * ui
	_m._title_char_b.size = Vector2(86, 82) * ui
	_m._set_label_size(_m._title_char_b, 66, ui)

	_m._title_rule.position = Vector2(6, 151) * ui
	_m._title_rule.size = Vector2(132 * ui, maxf(1.0, ui))
	_m._title_rule_dot.position = Vector2(139, 147) * ui
	_m._title_rule_dot.size = Vector2(8, 8) * ui

	_m._subtitle.position = Vector2(4, 163) * ui
	_m._subtitle.size = Vector2(220, 28) * ui
	_m._set_label_size(_m._subtitle, 18, ui)

	_m._seal_panel.position = Vector2(4, 207) * ui
	_m._seal_panel.size = Vector2(43, 43) * ui
	_m._seal_panel.pivot_offset = _m._seal_panel.size * 0.5
	_m._set_label_size(_m._seal_label, 25, ui)

	_m._poem.position = Vector2(74, 207) * ui
	_m._poem.size = Vector2(28, 150) * ui
	_m._set_label_size(_m._poem, 17, ui)
	_m._poem.add_theme_constant_override("line_spacing", maxi(1, int(round(7.0 * ui))))

	# 商店放在棋盘右侧、书法左侧；书法块整体移到最右侧。
	var board_right := board_x + board_size
	var free_space := s.x - board_right
	var shop_gap := clampf(free_space * 0.08, 24.0, 90.0)
	var shop_x := board_right + shop_gap
	var shop_rect: Rect2 = _m.ShopLayoutScript.metrics_for(s, shop_x)["panel"]
	if is_instance_valid(_m._shop):
		_m._shop.layout_for(s, shop_x)
		shop_rect = _m._shop.panel_rect()
		layout_bench(s, board_size, shop_rect, ui)
		if is_instance_valid(_m._warehouse):
			_m._warehouse.layout_for(shop_rect, ui)
		if is_instance_valid(_m._warehouse_tab):
			var tab_size: float = 30.0 * ui
			_m._warehouse_tab.position = Vector2(
				shop_rect.position.x - tab_size * 0.5,
				shop_rect.position.y + 150.0 * ui
			)
			_m._warehouse_tab.size = Vector2(tab_size, tab_size)
			_m._warehouse_tab.add_theme_font_size_override(
				"font_size", maxi(12, int(round(15.0 * ui)))
			)

	var calligraphy_x := shop_rect.end.x + maxf(18.0 * ui, 16.0)
	var calligraphy_w: float = s.x - 28.0 * ui - calligraphy_x
	_m._left_group.visible = calligraphy_w > 120.0 * ui
	if _m._left_group.visible:
		# 商店面板向上延伸到接近画面顶部；书法块仍停在原来的顶线，
		# 避免「玉弈」标题顶到右上角的「结束回合」按钮。
		_m._left_group.position = Vector2(
			calligraphy_x,
			68.0 * _m.ShopLayoutScript.ui_for(s)
		)

	# 双方竖排名字：敌人贴棋盘上边，己方放在棋盘底部两行内。
	var narrow_gap := shop_rect.position.x - board_right
	_m._right_group.visible = narrow_gap > 34.0 * ui
	if _m._right_group.visible:
		var grid: Dictionary = _m.BOARD_SCRIPT.tile_metrics(_m._style_index, board_size)
		var bottom_band_top := float(grid["pad"]) \
			+ float(grid["cell"]) * 6.0 \
			+ float(grid["gap"]) * 0.5
		_m._right_group.position = Vector2(board_right + 8.0 * ui, board_y)
		_m._side_names.layout_for(
			Vector2(maxf(1.0, narrow_gap - 12.0 * ui), board_size),
			ui,
			bottom_band_top
		)

	# 「ESC 设置 + 齿轮」放在「结束回合」按钮下方，和 HUD 共用同一套缩放。
	var hud_metrics: Dictionary = _m.TURN_HUD_SCRIPT.metrics_for(s)
	var hud_ui: float = hud_metrics["ui"]
	var hint_row: Rect2 = hud_metrics["hint_row"]
	var gear_size := 18.0 * hud_ui
	var gear_gap := 8.0 * hud_ui
	_m._hint.position = hint_row.position
	_m._hint.size = Vector2(
		maxf(1.0, hint_row.size.x - gear_size - gear_gap), hint_row.size.y
	)
	_m._set_label_size(_m._hint, 12, hud_ui)
	_m._gear_button.position = Vector2(
		hint_row.position.x + hint_row.size.x - gear_size,
		hint_row.position.y + (hint_row.size.y - gear_size) * 0.5
	)
	_m._gear_button.size = Vector2(gear_size, gear_size)
	_m._gear_button.queue_redraw()

	if is_instance_valid(_m._local_turn_flow):
		_m._local_turn_flow.layout_for(s)

	if is_instance_valid(_m._online_turn_flow):
		_m._online_turn_flow.layout_for(s)

	if is_instance_valid(_m._online_status):
		_m._online_status.layout_for(s)

	if is_instance_valid(_m._result_view):
		_m._result_view.layout_for(s)

	if is_instance_valid(_m._skill_menu) and _m._skill_menu.is_showing():
		var state = _m._current_match_state()
		var actor = state.find_unit(_m._skill_unit_id) if state != null else null
		_m._skill_menu.reposition(_m._skill_actor_global_rect(actor), s, ui)

	if is_instance_valid(_m._treasure_menu) and _m._treasure_menu.is_showing():
		var state = _m._current_match_state()
		var actor = state.find_unit(_m._skill_unit_id) if state != null else null
		var treasure: Dictionary = {}
		if actor != null and _m._treasure_entries != null:
			treasure = _m._treasure_entries.treasure_entry(actor)
		if treasure.is_empty():
			_m._treasure_menu.hide_menu(false)
		else:
			var skill_showing: bool = is_instance_valid(_m._skill_menu) \
				and _m._skill_menu.is_showing()
			var skill_rect: Rect2 = _m._skill_menu.panel_global_rect() \
				if skill_showing else Rect2()
			_m._treasure_menu.reposition(
				treasure, _m._skill_actor_global_rect(actor), skill_rect, skill_showing, s, ui
			)

	if is_instance_valid(_m._chest_reward):
		_m._chest_reward.layout_for(s, ui)

	if _m._piece_info_wiring.has_source():
		_m._piece_info_wiring.refresh()

	_m._settings.layout_for(_m.size)


## 备战席贴在商店下方，两行格子垂直对齐主棋盘最下面两行。
## 若对齐后离商店过近则下移少量（“尽量对齐”），窄窗口再整体等比缩小兜底。
func layout_bench(screen: Vector2, board_size: float, shop_rect: Rect2, ui: float) -> void:
	if not is_instance_valid(_m._bench):
		return
	var bench_metrics: Dictionary = _m.BENCH_VIEW_SCRIPT.metrics_for(
		board_size, _m._style_index
	)
	var bench_size: Vector2 = bench_metrics["size"]
	var bench_pad: float = bench_metrics["pad"]
	var board_metrics: Dictionary = _m.BOARD_SCRIPT.tile_metrics(_m._style_index, board_size)
	var align_row := 6  # 8×8 棋盘的倒数第二行；行 6/7 即底部两行。
	var row_top: float = _m._board.position.y \
		+ float(board_metrics["pad"]) \
		+ float(board_metrics["cell"]) * float(align_row) \
		+ float(board_metrics["gap"]) * 0.5
	var min_gap := clampf(8.0 * ui, 6.0, 16.0)
	var origin := Vector2(
		shop_rect.position.x,
		maxf(
			row_top - bench_pad - float(board_metrics["gap"]) * 0.5,
			shop_rect.end.y + min_gap
		)
	)
	_m._bench.layout_for(origin, board_size, _m._style_index)

	var margin := clampf(20.0 * ui, 14.0, 46.0)
	var avail := Vector2(
		maxf(1.0, screen.x - margin - origin.x),
		maxf(1.0, screen.y - margin - origin.y)
	)
	var fit := minf(1.0, minf(avail.x / bench_size.x, avail.y / bench_size.y))
	_m._bench.scale = Vector2(fit, fit)
	_m._bench.pivot_offset = Vector2.ZERO

	var bench_rect := Rect2(origin, bench_size * fit)
	var gold_rect := Rect2()
	if is_instance_valid(_m._gold_purse):
		gold_rect = _m.GOLD_PURSE_LAYOUT.rect_for(shop_rect, bench_rect, screen, ui)
		_m._gold_purse.visible = gold_rect.size.x > 0.0 and gold_rect.size.y > 0.0
		if _m._gold_purse.visible:
			_m._gold_purse.layout_for(gold_rect)
	layout_sell_shovel(shop_rect, bench_rect, gold_rect, screen, ui)


func layout_sell_shovel(
	shop_rect: Rect2,
	bench_rect: Rect2,
	gold_rect: Rect2,
	screen: Vector2,
	ui: float
) -> void:
	if not is_instance_valid(_m._sell_shovel):
		return
	var rect = _m.SELL_SHOVEL_LAYOUT.rect_for(gold_rect, shop_rect, bench_rect, screen, ui)
	_m._sell_shovel.set_idle_rect(rect)
	_m._sell_shovel.set_overlay_hidden(_m._sell_shovel_blocked())
