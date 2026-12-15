extends SceneTree

## Headless check: main.tscn 右侧商店 UI 框架已接入。
## 用法：godot --headless --path . -s tests/integration/main_shop_check.gd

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

	var hud = main._local_turn_flow.hud
	var panel_rect := Rect2(panel.position, panel.size)
	var button_rect := Rect2(hud._button.position, hud._button.size)
	if panel_rect.intersects(button_rect):
		_fail("shop overlaps the end-turn button: shop=%s button=%s" % [
			str(panel_rect), str(button_rect),
		])
		return

	if not (panel.position.x > 1000.0 and panel.position.x + panel.size.x < 1600.0):
		_fail("shop is not between the board and the calligraphy: rect=%s" % str(panel_rect))
		return

	var board_right: float = main._board.position.x + main._board.size.x
	if panel.position.x <= board_right:
		_fail("shop overlaps the board")
		return

	if main._left_group.position.x <= panel.position.x + panel.size.x:
		_fail("calligraphy should be to the right of the shop")
		return

	if main._left_group.position.x + 80.0 >= 1600.0:
		_fail("calligraphy is pushed off the right edge")
		return

	if shop._slots.size() != 5:
		_fail("expected 5 shop slots, got %d" % shop._slots.size())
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

	print("main shop check: OK")
	quit(0)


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
