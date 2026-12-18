extends SceneTree

## Headless check: main.tscn 右侧商店 UI 框架已接入；面板向右加宽到「结束回合」按钮左侧并留间距，
## 1366×768 / 1600×1000 / 1920×1080 下都不压按钮/金币牌/备战席。
## 用法：godot --headless --path . -s tests/integration/main_shop_check.gd

const ShopLayout := preload("res://scripts/shop/shop_layout.gd")
const ShopSlotScript := preload("res://scripts/shop/shop_slot_view.gd")
const ShopLockIcon := preload("res://scripts/art/shop_lock_icon.gd")
const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	var host := Control.new()
	host.size = Vector2(1600, 1000)
	root.add_child(host)

	var main = load("res://scripts/main.gd").new()
	main.size = Vector2(1600, 1000)
	host.add_child(main)
	await process_frame
	await process_frame

	if not is_instance_valid(main._shop):
		_fail("main did not build the shop view")
		return

	var shop = main._shop
	var panel: Panel = shop._panel
	if not is_instance_valid(panel):
		_fail("shop panel is missing")
		return
	if not _check_fang_song_fonts(main):
		return

	var hud = main._local_turn_flow.hud
	var panel_rect := Rect2(panel.position, panel.size)
	var button_rect := Rect2(hud._button.position, hud._button.size)
	if panel_rect.intersects(button_rect):
		_fail("shop overlaps the end-turn button: shop=%s button=%s" % [
			str(panel_rect), str(button_rect),
		])
		return

	if not (panel.position.x > 1000.0 and panel.position.x + panel.size.x < 1600.0):
		_fail("shop is not between the board and the right column: rect=%s" % str(panel_rect))
		return

	var board_right: float = main._board.position.x + main._board.size.x
	if panel.position.x <= board_right:
		_fail("shop overlaps the board")
		return

	# 面板向右加宽：右缘停在「结束回合」按钮左侧 END_TURN_GAP*ui，留白协调且不压按钮。
	var shop_ui: float = shop._ui
	var expected_right := button_rect.position.x - ShopLayout.END_TURN_GAP * shop_ui
	if absf(panel_rect.end.x - expected_right) > 0.51:
		_fail("shop right edge should stop %sui before the end-turn button: %.2f vs %.2f" % [
			str(ShopLayout.END_TURN_GAP), panel_rect.end.x, expected_right,
		])
		return
	if panel_rect.end.x > button_rect.position.x - 8.0 * shop_ui:
		_fail("shop leaves too little gap before the end-turn button")
		return
	if panel_rect.size.x <= ShopLayout.PANEL_WIDTH * shop_ui + 1.0:
		_fail("shop should expand right beyond the old 320ui width: %.2f" % panel_rect.size.x)
		return
	if panel_rect.size.x > ShopLayout.PANEL_MAX_WIDTH * shop_ui + 0.01:
		_fail("shop width exceeds PANEL_MAX_WIDTH: %.2f > %.2f" % [
			panel_rect.size.x, ShopLayout.PANEL_MAX_WIDTH * shop_ui,
		])
		return
	var card_ratio := (panel_rect.size.x - 32.0 * shop_ui) / (ShopLayout.SLOT_HEIGHT * shop_ui)
	if card_ratio < 3.8 or card_ratio > 4.2:
		_fail("card width/height ratio should stay around 4h at 1600x1000: %.3f" % card_ratio)
		return

	if main._left_group.get_child_count() != 0:
		_fail("calligraphy block should be an empty placeholder after text removal")
		return
	if main._left_group.visible:
		if main._left_group.position.x <= panel_rect.end.x:
			_fail("visible calligraphy placeholder should sit to the right of the shop")
			return
		if main._left_group.position.x + 80.0 >= 1600.0:
			_fail("calligraphy is pushed off the right edge")
			return
	if main.get("_title_char_a") != null or main.get("_subtitle") != null \
		or main.get("_poem") != null or main.get("_seal_panel") != null \
		or main.get("_title_rule") != null or main.get("_title_rule_dot") != null:
		_fail("calligraphy text/seal/rule nodes should be removed")
		return
	if not is_instance_valid(main._hint) or not main._hint.text.contains("设 置"):
		_fail("ESC settings hint should remain")
		return
	if not is_instance_valid(main._gear_button) or not main._gear_button.is_visible_in_tree():
		_fail("settings gear button should remain visible")
		return

	if shop._slots.size() != 5:
		_fail("expected 5 shop slots, got %d" % shop._slots.size())
		return

	# 2026-12-17: 行距定为 13ui（卡片矩形保留可见间隙），纵向重新分配：
	# 控件行回 52ui（底 120ui）、首格 145.5ui、卡高 83ui、底部 25.5ui
	# （145.5 + 5×83 + 4×13 + 25.5 = 638；首格圆牌距控件底 14.88ui，末格圆牌距面板底 14.88ui，留白对称）。
	var shop_texts := _collect_label_texts(panel)
	if shop_texts.has("按 住 拖 到 友 方 区 域"):
		_fail("shop footer drag hint should be removed")
		return
	if shop_texts.has("私 店 · 奇 货 可 居"):
		_fail("shop subtitle row should be removed")
		return
	var ui_scale: float = shop._ui
	if shop._header.size.y > 50.0 * ui_scale + 0.01:
		_fail("shop header should be compact after subtitle/rule removal: %s" % str(shop._header.size))
		return
	if absf(shop._slots[0].position.y - ShopLayout.SLOTS_TOP * ui_scale) > 0.5:
		_fail("first slot should sit at %sui: %s vs %s" % [
			str(ShopLayout.SLOTS_TOP), str(shop._slots[0].position.y), str(ShopLayout.SLOTS_TOP * ui_scale),
		])
		return
	for i in shop._slots.size():
		var slot = shop._slots[i]
		if absf(slot.size.y - 83.0 * ui_scale) > 0.5:
			_fail("slot %d height should stay at 83ui: %s vs %s" % [
				i, str(slot.size.y), str(83.0 * ui_scale),
			])
			return
		if absf(slot.size.x - (panel.size.x - 32.0 * ui_scale)) > 0.5:
			_fail("slot %d width should follow the widened panel: %s vs %s" % [
				i, str(slot.size.x), str(panel.size.x - 32.0 * ui_scale),
			])
			return
		# 加宽后文字列仍留在圆牌/月牙与价格牌之间，不压价格牌也不溢出卡片。
		var name_left: float = slot._name_label.position.x
		var name_right: float = name_left + slot._name_label.size.x
		var seal_left: float = slot._cost_seal.position.x
		var seal_right: float = seal_left + slot._cost_seal.size.x
		if name_right > seal_left + 0.01 and name_left < seal_right - 0.01:
			_fail("slot %d text box overlaps the price seal: text=[%s,%s] seal=[%s,%s]" % [
				i, str(name_left), str(name_right), str(seal_left), str(seal_right),
			])
			return
		# 有棋子时：圆牌圆心 0.82h、文字列 1.63h；镜像第 2/4 格文字盒右缘 w - 1.63h，文字盒宽仍充足。
		if slot._art.visible:
			var expected_text_x: float = slot.size.y * ShopSlotScript.TEXT_X_RATIO
			if i in [1, 3]:
				if absf(name_right - (slot.size.x - expected_text_x)) > 0.51:
					_fail("mirrored slot %d text box right edge mismatch: %.2f vs %.2f" % [
						i, name_right, slot.size.x - expected_text_x,
					])
					return
			elif absf(name_left - expected_text_x) > 0.51:
				_fail("slot %d text column should start at 1.63h: %.2f vs %.2f" % [
					i, name_left, expected_text_x,
				])
				return
			if slot._name_label.size.x < 95.0:
				_fail("slot %d text box too narrow after medallion shift: %.2f" % [
					i, slot._name_label.size.x,
				])
				return
		if i > 0:
			var prev = shop._slots[i - 1]
			var gap: float = slot.position.y - (prev.position.y + prev.size.y)
			if absf(gap - ShopLayout.SLOT_ROW_GAP * ui_scale) > 0.5:
				_fail("slot gap %d should be %sui: %s vs %s" % [
					i, str(ShopLayout.SLOT_ROW_GAP), str(gap), str(ShopLayout.SLOT_ROW_GAP * ui_scale),
				])
				return
	var last_slot = shop._slots[shop._slots.size() - 1]
	var slots_bottom: float = last_slot.position.y + last_slot.size.y
	if slots_bottom > panel.size.y - ShopLayout.SLOT_BOTTOM_MARGIN * ui_scale + 0.5:
		_fail("shop slots overflow panel bottom padding: %s vs %s" % [
			str(slots_bottom), str(panel.size.y - ShopLayout.SLOT_BOTTOM_MARGIN * ui_scale),
		])
		return
	if absf(slots_bottom - (panel.size.y - ShopLayout.SLOT_BOTTOM_MARGIN * ui_scale)) > 0.5:
		_fail("slot stack should end at panel bottom margin: %s vs %s" % [
			str(slots_bottom), str(panel.size.y - ShopLayout.SLOT_BOTTOM_MARGIN * ui_scale),
		])
		return
	# 1.24h 圆牌（外缘 0.628h，越卡 0.128h≈10.624ui）与 13ui 行距：
	# 相邻行圆牌纵向越叠（中心行距 96ui < 外径 104.25ui，约叠 8.25ui）但一左一右水平错开；同侧隔行纵向相隔 192ui。
	var overhang_ui: float = 0.128 * ShopLayout.SLOT_HEIGHT
	var outer_diameter_ui: float = 2.0 * 0.628 * ShopLayout.SLOT_HEIGHT
	var row_pitch_ui: float = ShopLayout.SLOT_HEIGHT + ShopLayout.SLOT_ROW_GAP
	if row_pitch_ui <= 0.0:
		_fail("slot row pitch must be positive")
		return
	if slots_bottom + overhang_ui * ui_scale > ShopLayout.PANEL_HEIGHT * ui_scale + 0.01:
		_fail("last medallion outer edge exceeds panel bottom: %.2f vs %.2f" % [
			slots_bottom + overhang_ui * ui_scale, ShopLayout.PANEL_HEIGHT * ui_scale,
		])
		return
	var controls_bottom_ui: float = ShopLayout.CONTROLS_TOP \
		+ ShopLayout.CONTROLS_ROW_HEIGHT * 2.0 \
		+ ShopLayout.CONTROLS_ROW_GAP
	var first_ring_top: float = ShopLayout.SLOTS_TOP - overhang_ui
	if first_ring_top < controls_bottom_ui + 10.0:
		_fail("first medallion should clear controls bottom with margin: top=%.2f controls_bottom=%.2f" % [
			first_ring_top, controls_bottom_ui,
		])
		return
	if row_pitch_ui >= outer_diameter_ui:
		_fail("adjacent-row medallions should remain allowed to overlap vertically (pitch=%.2f outer=%.2f)" % [
			row_pitch_ui, outer_diameter_ui,
		])
		return
	if row_pitch_ui * 2.0 <= outer_diameter_ui:
		_fail("same-side rows two apart must clear vertically: %.2f vs %.2f" % [
			row_pitch_ui * 2.0, outer_diameter_ui,
		])
		return
	var probe_slot = shop._slots[0]
	var horiz_center_dist: float = probe_slot.size.x - 2.0 * 0.82 * probe_slot.size.y
	if horiz_center_dist <= outer_diameter_ui / ShopLayout.SLOT_HEIGHT * probe_slot.size.y:
		_fail("alternating-row medallions should stay horizontally separated: %.2f" % horiz_center_dist)
		return

	if absf(shop._level_caption.position.y - shop._upgrade_button.position.y) > 0.5:
		_fail("star level display and upgrade button should share one row")
		return
	var level_right: float = shop._level_value.position.x + shop._level_value.size.x
	if shop._upgrade_button.position.x <= level_right:
		_fail("upgrade button should sit to the right of the star level display")
		return
	if shop._upgrade_button.size.x <= 0.0:
		_fail("upgrade button should keep a positive width")
		return

	var state = main._local_turn_flow.director.state
	var player = state.get_player("player")
	if player.shop_slots.size() != 5:
		_fail("expected 5 populated shop slots after turn start, got %d" % player.shop_slots.size())
		return
	var config = root.get_node_or_null("ConfigDB")
	var rarity1_ids: Array = []
	for piece_id in state.shop_pool.initial:
		var piece: Dictionary = config.get_piece(str(piece_id)) if config != null else {}
		if int(piece.get("rarity", 0)) == 1:
			rarity1_ids.append(str(piece_id))
	if rarity1_ids.is_empty():
		_fail("shop pool should contain at least one rarity 1 piece")
		return
	for slot in player.shop_slots:
		if typeof(slot) != TYPE_DICTIONARY \
			or not rarity1_ids.has(str(slot.get("piece_id", ""))):
			_fail("level 1 shop should only contain rarity 1 pieces: %s (allowed %s)" % [
				str(slot), str(rarity1_ids)
			])
			return
	var pool_error := _pool_error(state, rarity1_ids)
	if pool_error != "":
		_fail("initial shop pool mismatch: " + pool_error)
		return
	if shop._slots[0]._disc_label.text != "一":
		_fail("shop slot should show rarity mark, got %s" % shop._slots[0]._disc_label.text)
		return
	if shop._slots[0]._name_label.text == "" or shop._slots[0]._name_label.text == "虚 位" or shop._slots[0]._name_label.text == "ink_blade":
		_fail("shop slot should show localized piece name, got %s" % shop._slots[0]._name_label.text)
		return

	var gold_before_refresh: int = player.gold
	main._shop_actions.on_refresh_requested()
	if player.gold != gold_before_refresh - 1:
		_fail("manual refresh should cost 1 gold: %d -> %d" % [gold_before_refresh, player.gold])
		return
	pool_error = _pool_error(state, rarity1_ids)
	if pool_error != "":
		_fail("manual refresh should return then reserve five copies: " + pool_error)
		return

	shop._on_lock_pressed()
	if not player.shop_locked:
		_fail("lock button should set player.shop_locked")
		return
	gold_before_refresh = player.gold
	main._shop_actions.on_refresh_requested()
	if player.shop_locked:
		_fail("manual refresh should clear lock")
		return
	if player.gold != gold_before_refresh - 1:
		_fail("second manual refresh should also cost 1 gold")
		return

	if shop._level != 1:
		_fail("expected shop level 1, got %d" % shop._level)
		return

	if shop._refresh_cost_value != 1:
		_fail("expected refresh cost 1 from standard_pool, got %d" % shop._refresh_cost_value)
		return

	if shop._upgrade_cost_value != 6:
		_fail("expected upgrade cost 6 from standard_pool level 1, got %d" % shop._upgrade_cost_value)
		return

	shop._on_lock_pressed()
	if not shop._locked or shop._lock_button.text != "已 锁 定":
		_fail("lock button did not toggle to locked state")
		return

	shop._on_lock_pressed()
	if shop._locked or shop._lock_button.text != "锁 定":
		_fail("lock button did not toggle back")
		return

	# 再次上锁，验证回合开始保留锁定格并自动解锁。
	shop._on_lock_pressed()
	if not player.shop_locked:
		_fail("third lock press should lock the shop")
		return
	var locked_slots: Array = player.shop_slots.duplicate(true)

	var gold_before: int = player.gold
	shop._on_upgrade_pressed()
	if player.shop_level != 2:
		_fail("upgrade did not increase shop level: %d" % player.shop_level)
		return
	if player.gold != gold_before - 6:
		_fail("upgrade did not spend 6 gold: %d -> %d" % [gold_before, player.gold])
		return
	if shop._level != 2 or shop._upgrade_cost_value != 10:
		_fail("shop UI did not update after upgrade: level=%d cost=%d" % [
			shop._level, shop._upgrade_cost_value,
		])
		return
	if main._gold_purse._value.text != str(player.gold):
		_fail("gold purse did not follow upgrade gold")
		return
	if not shop._upgrade_button.disabled:
		_fail("upgrade button should be disabled for 1s after upgrading")
		return
	if not shop._refresh_button.disabled:
		_fail("refresh button should be disabled for 0.5s after refreshing")
		return

	await create_timer(1.1).timeout
	if shop._upgrade_button.disabled:
		_fail("upgrade button did not re-enable after 1s")
		return
	if shop._refresh_button.disabled:
		_fail("refresh button did not re-enable after 1s")
		return

	main._local_turn_flow.director.end_turn()
	if player.shop_upgrade_discount != 1:
		_fail("player turn end should reduce current upgrade price by 1")
		return
	main._local_turn_flow.director.end_turn()
	if shop._level != 2 or shop._upgrade_cost_value != 9:
		_fail("discounted price did not show after player turn: level=%d cost=%d" % [
			shop._level, shop._upgrade_cost_value,
		])
		return
	if player.shop_locked:
		_fail("turn start should auto-unlock the shop")
		return
	if player.shop_slots != locked_slots:
		_fail("locked shop should keep its slots: %s vs %s" % [
			str(player.shop_slots), str(locked_slots)
		])
		return
	pool_error = _pool_error(state, rarity1_ids)
	if pool_error != "":
		_fail("locked shop should keep its copies reserved: " + pool_error)
		return

	player.shop_level = 5
	player.shop_upgrade_discount = 0
	main._sync_shop_from_state()
	if not shop._upgrade_maxed or not shop._upgrade_button.disabled:
		_fail("max-level shop should disable the upgrade button")
		return
	if shop._upgrade_cost.text != "满 级":
		_fail("max-level shop should show 满 级, got %s" % shop._upgrade_cost.text)
		return

	# 小屏/大屏：面板右缘都停在「结束回合」按钮左侧留白处，卡高 83ui、5 格排满、金币牌/备战席不重叠。
	for target in [Vector2(1366, 768), Vector2(1920, 1080)]:
		host.size = target
		main.size = target
		await process_frame
		await process_frame
		if not _check_screen_layout(main, target):
			return

	print("main shop check: OK")
	quit(0)


func _check_screen_layout(main, screen_size: Vector2) -> bool:
	var shop = main._shop
	var panel: Panel = shop._panel
	var panel_rect := Rect2(panel.position, panel.size)
	var hud = main._local_turn_flow.hud
	var button_rect: Rect2 = hud._button.get_global_rect()
	var ui: float = shop._ui
	if absf(ui - ShopLayout.ui_for(screen_size)) > 0.001:
		_fail("shop ui did not follow screen resize %s: %s" % [str(screen_size), str(ui)])
		return false
	# 左缘仍钉在棋盘右侧 8% 空白后；宽度 = min(到按钮前 END_TURN_GAP 的可用宽, PANEL_MAX_WIDTH*ui)，
	# 封顶后多余空档留在面板右侧与按钮之间。
	var board_right: float = main._board.position.x + main._board.size.x
	var expected_left := board_right + clampf((screen_size.x - board_right) * 0.08, 24.0, 90.0)
	if absf(panel_rect.position.x - expected_left) > 0.5:
		_fail("panel left anchor moved at %s: %.2f vs %.2f" % [
			str(screen_size), panel_rect.position.x, expected_left,
		])
		return false
	var button_edge := button_rect.position.x - ShopLayout.END_TURN_GAP * ui
	var max_w := ShopLayout.PANEL_MAX_WIDTH * ui
	var expected_w := minf(maxf(1.0, button_edge - panel_rect.position.x), max_w)
	if absf(panel_rect.size.x - expected_w) > 0.51:
		_fail("panel width should be min(available, max) at %s: %.2f vs %.2f" % [
			str(screen_size), panel_rect.size.x, expected_w,
		])
		return false
	if panel_rect.size.x > max_w + 0.01:
		_fail("panel width exceeds max at %s: %.2f > %.2f" % [
			str(screen_size), panel_rect.size.x, max_w,
		])
		return false
	if panel_rect.end.x > button_edge + 0.01:
		_fail("panel right edge crosses end-turn clearance at %s" % str(screen_size))
		return false
	var actual_gap := button_rect.position.x - panel_rect.end.x
	if actual_gap < ShopLayout.END_TURN_GAP * ui - 0.51:
		_fail("panel right edge keeps too little gap at %s: %.2f" % [
			str(screen_size), actual_gap,
		])
		return false
	if panel_rect.intersects(button_rect):
		_fail("panel overlaps end-turn button at %s" % str(screen_size))
		return false
	if panel_rect.end.x > screen_size.x or panel_rect.end.y > screen_size.y:
		_fail("panel overflows screen at %s: %s" % [str(screen_size), str(panel_rect)])
		return false
	if panel_rect.size.x <= ShopLayout.PANEL_WIDTH * ui + 1.0:
		_fail("panel did not widen at %s: %.2f" % [str(screen_size), panel_rect.size.x])
		return false
	var card_ratio := (panel_rect.size.x - 32.0 * ui) / (ShopLayout.SLOT_HEIGHT * ui)
	if card_ratio < 3.8 or card_ratio > 4.2:
		_fail("card ratio out of 3.8-4.2h at %s: %.3f" % [str(screen_size), card_ratio])
		return false
	if absf(panel_rect.position.y - ShopLayout.TOP_OFFSET * ui) > 0.5:
		_fail("panel top changed at %s" % str(screen_size))
		return false
	if absf(panel_rect.size.y - ShopLayout.PANEL_HEIGHT * ui) > 0.5:
		_fail("panel height should stay 638ui at %s: %.2f" % [str(screen_size), panel_rect.size.y])
		return false
	if shop._slots.size() != 5:
		_fail("expected 5 slots at %s" % str(screen_size))
		return false
	# 锁定按钮：金色小锁图标在「锁 定」文字右侧、文字+图标整体居中且在按钮内，不压「刷新」按钮。
	if not shop._lock_button.has_method("lock_metrics"):
		_fail("lock button should expose lock icon metrics at %s" % str(screen_size))
		return false
	var lock_metrics: Dictionary = shop._lock_button.lock_metrics()
	var lock_text_rect: Rect2 = lock_metrics["text_rect"]
	var lock_icon_rect: Rect2 = lock_metrics["icon_rect"]
	var lock_rect := Rect2(shop._lock_button.position, shop._lock_button.size)
	var refresh_rect := Rect2(shop._refresh_button.position, shop._refresh_button.size)
	var lock_icon_view_rect := Rect2(lock_rect.position + lock_icon_rect.position, lock_icon_rect.size)
	if not bool(lock_metrics["fits"]):
		_fail("lock button text + icon overflows at %s" % str(screen_size))
		return false
	if absf(float(lock_metrics["center_offset"])) > 0.51:
		_fail("lock text + icon group not centered at %s: %.2f" % [
			str(screen_size), float(lock_metrics["center_offset"]),
		])
		return false
	if lock_icon_rect.position.x <= lock_text_rect.end.x:
		_fail("lock icon should sit right of lock text at %s" % str(screen_size))
		return false
	if lock_icon_rect.position.x < -0.01 or lock_icon_rect.position.y < -0.01:
		_fail("lock icon escapes lock button top/left at %s" % str(screen_size))
		return false
	if lock_icon_rect.end.x > shop._lock_button.size.x + 0.01 \
			or lock_icon_rect.end.y > shop._lock_button.size.y + 0.01:
		_fail("lock icon escapes lock button bottom/right at %s" % str(screen_size))
		return false
	if lock_icon_view_rect.intersects(refresh_rect) or lock_rect.intersects(refresh_rect):
		_fail("lock button / icon overlaps refresh button at %s" % str(screen_size))
		return false
	var lock_icon_color: Color = ShopLockIcon.icon_color(false, false, false)
	if lock_icon_color.r <= lock_icon_color.g or lock_icon_color.g <= lock_icon_color.b:
		_fail("lock icon should stay in warm gold family at %s" % str(screen_size))
		return false
	var expected_slot_w := panel_rect.size.x - 32.0 * ui
	for i in shop._slots.size():
		var slot = shop._slots[i]
		if absf(slot.size.y - 83.0 * ui) > 0.5:
			_fail("slot %d height broke at %s: %.2f" % [i, str(screen_size), slot.size.y])
			return false
		if absf(slot.size.x - expected_slot_w) > 0.5:
			_fail("slot %d width should match widened panel at %s: %.2f vs %.2f" % [
				i, str(screen_size), slot.size.x, expected_slot_w,
			])
			return false
		if i > 0:
			var prev_slot = shop._slots[i - 1]
			var row_gap_px: float = slot.position.y - (prev_slot.position.y + prev_slot.size.y)
			if absf(row_gap_px - ShopLayout.SLOT_ROW_GAP * ui) > 0.5:
				_fail("row gap mismatch at %s slot %d: %.2f" % [str(screen_size), i, row_gap_px])
				return false
		var name_left: float = slot._name_label.position.x
		var name_right: float = name_left + slot._name_label.size.x
		var seal_left: float = slot._cost_seal.position.x
		var seal_right: float = seal_left + slot._cost_seal.size.x
		if name_right > seal_left + 0.01 and name_left < seal_right - 0.01:
			_fail("slot %d text overlaps price seal at %s" % [i, str(screen_size)])
			return false
		if slot._art.visible:
			var expected_text_x: float = slot.size.y * ShopSlotScript.TEXT_X_RATIO
			if i in [1, 3]:
				if absf(name_right - (slot.size.x - expected_text_x)) > 0.51:
					_fail("mirrored slot %d text box edge mismatch at %s" % [i, str(screen_size)])
					return false
			elif absf(name_left - expected_text_x) > 0.51:
				_fail("slot %d text column shifted wrongly at %s" % [i, str(screen_size)])
				return false
			if slot._name_label.size.x < 95.0:
				_fail("slot %d text box too narrow at %s: %.2f" % [
					i, str(screen_size), slot._name_label.size.x,
				])
				return false
	var last_slot = shop._slots[4]
	if absf(last_slot.position.y + last_slot.size.y - (panel_rect.size.y - ShopLayout.SLOT_BOTTOM_MARGIN * ui)) > 0.5:
		_fail("five slots should end at panel bottom margin at %s" % str(screen_size))
		return false
	var overhang_ui: float = 0.128 * ShopLayout.SLOT_HEIGHT
	var outer_diameter_ui: float = 2.0 * 0.628 * ShopLayout.SLOT_HEIGHT
	if last_slot.position.y + last_slot.size.y + overhang_ui * ui > panel_rect.size.y + 0.01:
		_fail("last medallion protrudes past panel bottom at %s" % str(screen_size))
		return false
	var controls_bottom_ui: float = ShopLayout.CONTROLS_TOP \
		+ ShopLayout.CONTROLS_ROW_HEIGHT * 2.0 \
		+ ShopLayout.CONTROLS_ROW_GAP
	if ShopLayout.SLOTS_TOP - overhang_ui < controls_bottom_ui + 10.0:
		_fail("first medallion clears controls bottom with margin failed at %s" % str(screen_size))
		return false
	# 相邻行圆牌：纵向越叠允许，但水平左右错开不相交；同侧隔行纵向分开。
	var probe = shop._slots[0]
	var row_pitch_px: float = (ShopLayout.SLOT_HEIGHT + ShopLayout.SLOT_ROW_GAP) * ui
	var outer_diameter_px: float = outer_diameter_ui * ui
	if row_pitch_px >= outer_diameter_px:
		_fail("adjacent rows should overlap vertically at %s" % str(screen_size))
		return false
	if row_pitch_px * 2.0 <= outer_diameter_px:
		_fail("same-side rows two apart collide at %s" % str(screen_size))
		return false
	var horiz_center_px: float = probe.size.x - 2.0 * 0.82 * probe.size.y
	if horiz_center_px <= outer_diameter_px:
		_fail("alternating-row medallions horizontally collide at %s: %.2f vs %.2f" % [
			str(screen_size), horiz_center_px, outer_diameter_px,
		])
		return false
	var bench_rect := Rect2(main._bench.position, main._bench.size * main._bench.scale)
	if bench_rect.intersects(panel_rect):
		_fail("bench overlaps widened panel at %s: bench=%s panel=%s" % [
			str(screen_size), str(bench_rect), str(panel_rect),
		])
		return false
	if main._gold_purse.visible:
		var gold_rect := Rect2(main._gold_purse.position, main._gold_purse.size)
		if gold_rect.intersects(panel_rect):
			_fail("gold purse overlaps widened panel at %s" % str(screen_size))
			return false
		if gold_rect.intersects(bench_rect):
			_fail("gold purse overlaps bench at %s" % str(screen_size))
			return false
		if gold_rect.end.x > screen_size.x or gold_rect.end.y > screen_size.y:
			_fail("gold purse overflows screen at %s" % str(screen_size))
			return false
	return true


func _collect_label_texts(node: Node) -> Array:
	var out: Array = []
	if node is Label:
		out.append((node as Label).text)
	for child in node.get_children():
		out.append_array(_collect_label_texts(child))
	return out


func _base_system_font(font: Font) -> SystemFont:
	var current: Font = font
	if current is FontVariation:
		current = (current as FontVariation).base_font
	return current as SystemFont


func _is_fang_song(font: Font) -> bool:
	var base := _base_system_font(font)
	return base != null and base.font_names.size() > 0 and base.font_names[0] == "FangSong"


## 商店区域（面板 + 货位宽卡 + 金币牌 + 宝箱候选卡）统一仿宋轻加粗；
## 宝箱浮层外壳仍用主场景传入的楷体，不扩散到其它界面。
func _check_fang_song_fonts(main) -> bool:
	var shop = main._shop
	var shop_font := _base_system_font(shop._font)
	if shop_font == null or shop_font.font_names[0] != "FangSong":
		_fail("shop panel base font should be system FangSong: %s" % str(shop._font))
		return false
	var header_fonts: Array = [
		shop._header._title.get_theme_font("font"),
		shop._header._seal_label.get_theme_font("font"),
		shop._upgrade_button.get_theme_font("font"),
		shop._refresh_button.get_theme_font("font"),
		shop._lock_button.get_theme_font("font"),
		shop._upgrade_cost.get_theme_font("font"),
		shop._refresh_cost.get_theme_font("font"),
		shop._level_caption.get_theme_font("font"),
		shop._level_value.get_theme_font("font"),
	]
	for font in header_fonts:
		if not _is_fang_song(font):
			_fail("shop header/controls should use FangSong: %s" % str(font))
			return false
		if not (font is FontVariation) \
				or absf((font as FontVariation).variation_embolden - LobbyTheme.FANG_SONG_EMBOLDEN) > 0.0001:
			_fail("shop header/controls should share the light embolden")
			return false
	for i in shop._slots.size():
		var slot = shop._slots[i]
		for label in [slot._name_label, slot._sub_label, slot._disc_label, slot._index_label]:
			var font: Font = label.get_theme_font("font")
			if not _is_fang_song(font):
				_fail("shop slot %d label should use FangSong" % i)
				return false
			if not (font is FontVariation) or (font as FontVariation).variation_embolden <= 0.0:
				_fail("shop slot %d label should be lightly emboldened" % i)
				return false
	if not _is_fang_song(main._gold_purse._value.get_theme_font("font")) \
			or not _is_fang_song(main._gold_purse._seal_label.get_theme_font("font")) \
			or not _is_fang_song(main._gold_purse._cap_label.get_theme_font("font")):
		_fail("gold purse labels should use FangSong")
		return false
	for card in main._chest_reward._cards:
		if not _is_fang_song(card._name_label.get_theme_font("font")) \
				or not _is_fang_song(card._sub_label.get_theme_font("font")):
			_fail("chest candidate cards should use FangSong")
			return false
	var chest_title_font := _base_system_font(main._chest_reward._title.get_theme_font("font"))
	if chest_title_font == null or chest_title_font.font_names[0] != "KaiTi":
		_fail("chest overlay shell should keep the passed KaiTi font")
		return false
	return true


## 双方货位占用的份数 + 池剩余应等于初始份数（逐枚校验当前所有 1 星棋子）。
func _pool_error(state, rarity1_ids: Array) -> String:
	var reserved := {}
	for side in ["player", "enemy"]:
		var p = state.get_player(side)
		if p == null:
			continue
		for slot in p.shop_slots:
			if typeof(slot) != TYPE_DICTIONARY or slot.is_empty():
				continue
			var piece_id := str(slot.get("piece_id", ""))
			reserved[piece_id] = int(reserved.get(piece_id, 0)) + 1
	for piece_id in rarity1_ids:
		var expected := int(state.shop_pool.initial.get(piece_id, 0)) \
			- int(reserved.get(piece_id, 0))
		var actual := int(state.shop_pool.remaining.get(piece_id, -1))
		if actual != expected:
			return "%s remaining=%d expected=%d (reserved %d)" % [
				piece_id, actual, expected, int(reserved.get(piece_id, 0))
			]
	return ""


func _fail(message: String) -> void:
	printerr("main shop check FAIL: " + message)
	quit(1)
