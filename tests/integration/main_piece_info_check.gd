extends SceneTree

## Headless check: 悬停商店货位/备战席/棋盘棋子 → 棋子介绍框弹出，
## 数据为当前属性且落点不遮住棋子；离开/空格/宝箱 → 收起。
## 用法：godot --headless --path . -s tests/integration/main_piece_info_check.gd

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

	if not is_instance_valid(main._piece_info):
		_fail("main did not build the piece info panel")
		return
	if main._piece_info.mouse_filter != Control.MOUSE_FILTER_IGNORE:
		_fail("piece info must be a passive layer (MOUSE_FILTER_IGNORE)")
		return
	if not is_instance_valid(main._sell_shovel) \
		or main._piece_info.z_index <= main._sell_shovel.z_index:
		_fail("piece info hover layer must render above the sell shovel")
		return

	# --- 介绍框不再绘制关键词印章：覆盖层已撤销，预览令牌 keywords 保持空 ---
	if _child_index(main._piece_info, "StampOverlay") >= 0:
		_fail("piece info must not contain a stamp overlay")
		return
	if not main._piece_info._preview_piece.keywords.is_empty():
		_fail("piece info preview must not carry keyword stamps")
		return
	# 介绍框预览令牌不绘制底部稀有度菱形点（右侧「稀有度」行已展示）；
	# 共享令牌路径（棋盘 / 备战席等）缺省仍保持 show_rarity=true。
	if main._piece_info._preview_piece.show_rarity:
		_fail("piece info preview token must not draw rarity pips")
		return

	var state = main._local_turn_flow.director.state
	var player = state.get_player("player")
	player.gold = 100
	player.shop_slots = [
		{"piece_id": "ink_blade", "star": 1},
		{"piece_id": "jade_spirit", "star": 1},
		{},
		{"piece_id": "ink_scribe", "star": 1},
		{"piece_id": "ink_dragon", "star": 1},
	]
	player.set_bench_piece(0, "ink_blade", 2, {"hp": 10})
	player.set_bench_piece(1, "jade_warden", 3, {"atk": 5})
	main._sync_all()
	await process_frame

	# 棋盘/备战席共享令牌仍绘制稀有度菱形点（不回归）。
	var bench_view = main._bench.piece_view_at(0)
	if bench_view == null or not bench_view.show_rarity:
		_fail("bench token view must keep rarity pips enabled by default")
		return
	for id in main._board._unit_views:
		var unit_view = main._board._unit_views[id]
		if not is_instance_valid(unit_view) or str(id).ends_with("_hero"):
			continue
		if not unit_view.show_rarity:
			_fail("board token view must keep rarity pips enabled by default")
			return

	# --- 商店货位 ---
	main._shop._slots[0]._hit.mouse_entered.emit()
	await process_frame
	if not main._piece_info.is_showing():
		_fail("hovering a shop slot should show the piece info")
		return
	if main._piece_info.current_key() != "shop:0":
		_fail("unexpected key: " + main._piece_info.current_key())
		return
	var info: Dictionary = main._piece_info.current_info()
	if str(info.get("name", "")) != "墨刀客":
		_fail("shop piece name should be localized, got: " + str(info.get("name", "")))
		return
	if int(info.get("rarity", 0)) != 1:
		_fail("shop piece rarity should come from data")
		return
	if str(info.get("skill_title", "")) != "隐锋":
		_fail("ink_blade passive title should be 隐锋, got: " + str(info.get("skill_title", "")))
		return
	_assert_on_screen(main, "shop hover")
	_assert_not_covering(main, main._shop.slot_global_rect(0), "shop hover")

	# 移到空格货位：等过防闪烁延迟后收起。
	main._shop._slots[1]._hit.mouse_exited.emit()
	main._shop._slots[2]._hit.mouse_entered.emit()
	await create_timer(0.2).timeout
	if main._piece_info.is_showing():
		_fail("hovering an empty shop slot should hide the info")
		return

	# --- 备战席：2★ 且带永久生命加成 ---
	main._bench._hits[0].mouse_entered.emit()
	await process_frame
	if not main._piece_info.is_showing():
		_fail("hovering a bench piece should show the piece info")
		return
	info = main._piece_info.current_info()
	if int(info.get("star", 0)) != 2:
		_fail("bench star should be 2")
		return
	if str(info.get("stat_rows")[0]["value"]) != "150":
		_fail("bench HP should be 2★ 140 + 10 bonus, got %s" % str(info.get("stat_rows")[0]["value"]))
		return
	if not (info.get("bonus_lines") as Array).has("生命 +10"):
		_fail("bench bonuses should be listed")
		return
	_assert_on_screen(main, "bench hover")
	_assert_not_covering(main, main._bench.slot_global_rect(0), "bench hover")

	# 宝箱格不出棋子介绍。
	player.set_bench_chest(2, 3)
	main._sync_all()
	main._bench._hits[0].mouse_exited.emit()
	main._bench._hits[2].mouse_entered.emit()
	await create_timer(0.2).timeout
	if main._piece_info.is_showing():
		_fail("hovering a chest slot should not show piece info")
		return

	# --- 棋盘：格子 hover 命中英雄（英雄不是可行动时也走瓷砖） ---
	var hero_cell: Vector2i = main._board.hero_cell("player")
	var tile_index: int = hero_cell.y * 8 + hero_cell.x
	main._board._tiles[tile_index].mouse_entered.emit()
	await process_frame
	if not main._piece_info.is_showing():
		_fail("hovering the hero cell should show the hero info")
		return
	info = main._piece_info.current_info()
	if not bool(info.get("is_hero", false)):
		_fail("hero hover should be marked as hero")
		return
	if str(info.get("skill_title", "")) != "墨锋":
		_fail("hero skill title should be 墨锋, got: " + str(info.get("skill_title", "")))
		return
	if str(info.get("skill_desc", "")) == "" or str(info.get("skill_desc", "")) == "暂无":
		_fail("hero skill should have a real description")
		return
	_assert_on_screen(main, "board hero hover")
	_assert_not_covering(main, main._board.cell_global_rect(hero_cell), "board hero hover")

	# 离开棋子格：延迟后收起。
	main._board._tiles[tile_index].mouse_exited.emit()
	await create_timer(0.2).timeout
	if main._piece_info.is_showing():
		_fail("leaving the piece cell should hide the info")
		return

	# --- 悬停可行动棋子本体也显示信息 ---
	var unit_id := ""
	for id in main._board._unit_views:
		var view = main._board._unit_views[id]
		if is_instance_valid(view) and view.active and not str(id).ends_with("_hero"):
			unit_id = str(id)
			break
	if unit_id == "":
		# 没有普通可行动棋子时，用英雄视图的信号路径验证。
		for id in main._board._unit_views:
			var view = main._board._unit_views[id]
			if is_instance_valid(view) and str(id).ends_with("_hero"):
				unit_id = str(id)
				break
	if unit_id != "":
		var view = main._board._unit_views[unit_id]
		view.hover_started.emit()
		await process_frame
		if not main._piece_info.is_showing():
			_fail("hovering the piece view itself should show the info")
			return
		view.hover_ended.emit()
		await create_timer(0.2).timeout

	# --- 打开技能菜单时介绍框让位 ---
	player.shop_slots = [{"piece_id": "ink_blade", "star": 1}]
	main._sync_all()
	main._shop._slots[0]._hit.mouse_entered.emit()
	await process_frame
	if not main._piece_info.is_showing():
		_fail("info should show before opening the skill menu")
		return
	main._skill_menu_wiring.open_menu({"kind": "hero", "side": "player", "unit_id": "player_hero"})
	await create_timer(0.2).timeout
	if main._piece_info.is_showing():
		_fail("the skill menu should hide the piece info")
		return
	main._close_skill_menu(false)

	# --- 锁定/空备战格不出介绍 ---
	main._bench._hits[0].mouse_entered.emit()
	await process_frame
	if not main._piece_info.is_showing():
		_fail("bench info should show again")
		return
	main._bench._hits[0].mouse_exited.emit()
	await create_timer(0.2).timeout

	# --- 猴哥（有外部大图）：预览令牌不绘制关键词印章，下方文字行仍显示关键词 ---
	player.shop_slots = [{"piece_id": "monkey_king", "star": 1}]
	main._sync_all()
	await process_frame
	main._shop._slots[0]._hit.mouse_entered.emit()
	await process_frame
	if not main._piece_info.is_showing():
		_fail("hovering monkey_king should show the piece info")
		return
	info = main._piece_info.current_info()
	if not main._piece_info._preview_full.visible:
		_fail("monkey_king should use the full image")
		return
	# 放大后：立绘舞台（大图）明显大于令牌金框，二者保持 180:120 = 1.5 比例。
	var stage_size: Vector2 = main._piece_info._preview_full.size
	var token_size: Vector2 = main._piece_info._preview_piece.size
	if stage_size.x <= token_size.x:
		_fail("enlarged art stage must be larger than the token seat")
		return
	if absf(stage_size.x / token_size.x - 1.5) > 0.02:
		_fail("art stage:token ratio should stay 1.5, got %f" % (stage_size.x / token_size.x))
		return
	# 大图 + 有词条时不复现印章：预览 PieceView 的 keywords 保持空，且无覆盖层节点。
	if not main._piece_info._preview_piece.keywords.is_empty():
		_fail("piece info preview must not carry keyword stamps even with a full image")
		return
	if _child_index(main._piece_info, "StampOverlay") >= 0:
		_fail("piece info must not contain a stamp overlay")
		return
	# 关键词改由介绍框下方文字行展示。
	_assert_trait_name(info, "先攻", "monkey_king")
	main._shop._slots[0]._hit.mouse_exited.emit()
	await create_timer(0.2).timeout

	# --- 目涅：商店 1★ / 备战席 2★ / 备战席 3★ 分别显示 减伤 2 / 4 / 6 ---
	player.shop_slots = [{"piece_id": "mu_nie", "star": 1}]
	player.set_bench_piece(4, "mu_nie", 2)
	player.set_bench_piece(5, "mu_nie", 3)
	main._sync_all()
	await process_frame

	main._shop._slots[0]._hit.mouse_entered.emit()
	await process_frame
	if not main._piece_info.is_showing():
		_fail("hovering shop mu_nie should show the piece info")
		return
	info = main._piece_info.current_info()
	if str(info.get("name", "")) != "目涅":
		_fail("mu_nie name should be localized, got: " + str(info.get("name", "")))
		return
	if int(info.get("rarity", 0)) != 2:
		_fail("mu_nie rarity should be 2")
		return
	if str(info.get("skill_title", "x")) != "":
		_fail("basic-only mu_nie should have no skill title, got: " + str(info.get("skill_title", "")))
		return
	if str(info.get("skill_desc", "")) != "暂无":
		_fail("basic-only mu_nie desc should be 暂无, got: " + str(info.get("skill_desc", "")))
		return
	_assert_trait_name(info, "减伤 2", "shop 1★ mu_nie")
	main._shop._slots[0]._hit.mouse_exited.emit()

	main._bench._hits[4].mouse_entered.emit()
	await process_frame
	if not main._piece_info.is_showing():
		_fail("hovering bench 2★ mu_nie should show the piece info")
		return
	info = main._piece_info.current_info()
	_assert_trait_name(info, "减伤 4", "bench 2★ mu_nie")
	if str(info.get("stat_rows")[0]["value"]) != "18":
		_fail("bench 2★ mu_nie HP should be 18, got %s" % str(info.get("stat_rows")[0]["value"]))
		return
	main._bench._hits[4].mouse_exited.emit()

	main._bench._hits[5].mouse_entered.emit()
	await process_frame
	if not main._piece_info.is_showing():
		_fail("hovering bench 3★ mu_nie should show the piece info")
		return
	info = main._piece_info.current_info()
	_assert_trait_name(info, "减伤 6", "bench 3★ mu_nie")
	main._bench._hits[5].mouse_exited.emit()
	await create_timer(0.2).timeout

	# --- 小雪：1★ 无闪避/只显示被动；2★ 闪避 30%；3★ 追加「雪中迷途」 ---
	player.shop_slots = [{"piece_id": "xiaoxue", "star": 1}]
	player.set_bench_piece(4, "xiaoxue", 2)
	player.set_bench_piece(5, "xiaoxue", 3)
	main._sync_all()
	await process_frame
	main._shop._slots[0]._hit.mouse_entered.emit()
	await process_frame
	if not main._piece_info.is_showing():
		_fail("hovering shop xiaoxue should show the piece info")
		return
	info = main._piece_info.current_info()
	if str(info.get("name", "")) != "小雪":
		_fail("xiaoxue name should be localized, got: " + str(info.get("name", "")))
		return
	if int(info.get("rarity", 0)) != 4:
		_fail("xiaoxue rarity should be 4")
		return
	if not (info.get("trait_rows", []) as Array).is_empty():
		_fail("shop 1★ xiaoxue should not show a dodge row")
		return
	if str(info.get("skill_title", "")) != "误打误撞":
		_fail("1★ xiaoxue skill title should be 误打误撞, got: " + str(info.get("skill_title", "")))
		return
	if not str(info.get("skill_desc", "")).contains("50%") \
		or str(info.get("skill_desc", "")).contains("雪中迷途"):
		_fail("1★ xiaoxue skill desc should only show the passive")
		return
	main._shop._slots[0]._hit.mouse_exited.emit()

	main._bench._hits[4].mouse_entered.emit()
	await process_frame
	if not main._piece_info.is_showing():
		_fail("hovering bench 2★ xiaoxue should show the piece info")
		return
	info = main._piece_info.current_info()
	_assert_trait_name(info, "闪避 30%", "bench 2★ xiaoxue")
	if str(info.get("skill_title", "")) != "误打误撞" \
		or not str(info.get("skill_desc", "")).contains("50%") \
		or str(info.get("skill_desc", "")).contains("雪中迷途"):
		_fail("2★ xiaoxue skill desc should stay passive-only")
		return
	main._bench._hits[4].mouse_exited.emit()

	main._bench._hits[5].mouse_entered.emit()
	await process_frame
	if not main._piece_info.is_showing():
		_fail("hovering bench 3★ xiaoxue should show the piece info")
		return
	info = main._piece_info.current_info()
	_assert_trait_name(info, "闪避 30%", "bench 3★ xiaoxue")
	if not str(info.get("skill_desc", "")).contains("雪中迷途") \
		or not str(info.get("skill_desc", "")).contains("4 金"):
		_fail("3★ xiaoxue skill desc should include 雪中迷途 4 金")
		return
	main._bench._hits[5].mouse_exited.emit()
	await create_timer(0.2).timeout

	print("main piece info check: OK")
	quit(0)


func _assert_trait_name(info: Dictionary, expected: String, label: String) -> void:
	var rows: Array = info.get("trait_rows", [])
	if rows.is_empty():
		_fail("%s: missing trait rows" % label)
		return
	if str(rows[0].get("name", "")) != expected:
		_fail("%s: expected trait '%s', got '%s'" % [label, expected, str(rows[0].get("name", ""))])


func _assert_on_screen(main, label: String) -> void:
	var rect: Rect2 = main._piece_info.panel_rect()
	if rect.position.x < 0.0 or rect.position.y < 0.0 \
		or rect.end.x > 1600.0 or rect.end.y > 1000.0:
		_fail("%s: panel should stay on screen: %s" % [label, str(rect)])


func _assert_not_covering(main, anchor: Rect2, label: String) -> void:
	var rect: Rect2 = main._piece_info.panel_rect()
	if rect.intersects(anchor):
		_fail("%s: panel must not cover the piece: %s vs %s" % [label, str(rect), str(anchor)])


func _child_index(parent: Node, child_name: String) -> int:
	for i in parent.get_child_count():
		if parent.get_child(i).name == child_name:
			return i
	return -1


func _fail(message: String) -> void:
	printerr("main piece info check FAIL: " + message)
	quit(1)
