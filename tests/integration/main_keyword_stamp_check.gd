extends SceneTree

## Headless check: 关键词印章的数据已接到 main.tscn 的棋盘/备战席令牌视图。
## 只验证视图字段；印章几何由 test_keyword_stamps 覆盖。
## 用法：godot --headless --path . -s tests/integration/main_keyword_stamp_check.gd

const SCREEN := Vector2(1600, 1000)
const KeywordRulesScript := preload("res://core/rules/keyword_rules.gd")
const StampsScript := preload("res://scripts/art/keyword_stamps.gd")


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	var host := Control.new()
	host.size = SCREEN
	root.add_child(host)

	var main = load("res://scripts/main.gd").new()
	main.size = SCREEN
	host.add_child(main)
	await process_frame
	await process_frame

	if not is_instance_valid(main._board) or not is_instance_valid(main._bench):
		_fail("main did not build board/bench")
		return

	var state = main._local_turn_flow.director.state
	var player = state.get_player("player")
	player.gold = 100
	player.shop_level = 5
	player.shop_slots = [{"piece_id": "ink_blade", "star": 1}]
	main._sync_all()
	await process_frame

	# 棋盘令牌：买下一枚并给它圣盾 + 荆棘 2。
	var cell := Vector2i(1, 7)
	main._drag_wiring.on_shop_drag_started(0)
	main._drop_wiring.on_drag_dropped(main._board.cell_global_rect(cell).get_center())
	await process_frame
	var unit_id: String = state.board.unit_at(cell)
	var unit = state.find_unit(unit_id)
	if unit == null:
		_fail("bought piece did not land on the board")
		return
	KeywordRulesScript.add_keyword(unit, "divine_shield")
	KeywordRulesScript.add_keyword(unit, "thorns", 2)
	main._sync_all()
	await process_frame
	var piece_view = main._board._unit_views.get(unit_id, null)
	if not is_instance_valid(piece_view):
		_fail("board unit view missing")
		return
	var board_keywords: Dictionary = piece_view.keywords
	if int(board_keywords.get("divine_shield", 0)) != 1:
		_fail("board token missing divine shield stamp data")
		return
	if int(board_keywords.get("thorns", 0)) != 2:
		_fail("board token missing thorns value: %s" % str(board_keywords))
		return

	# 备战席令牌：存下的关键词覆盖固有词条值，固有先攻仍然显示。
	player.set_bench_piece(
		0, "monkey_king", 1, {}, [], 0, {"divine_shield": 1, "thorns": 3}
	)
	main._sync_all()
	await process_frame
	var bench_view = main._bench.piece_view_at(0)
	if not is_instance_valid(bench_view):
		_fail("bench piece view missing")
		return
	var bench_keywords: Dictionary = bench_view.keywords
	if int(bench_keywords.get("thorns", 0)) != 3:
		_fail("bench token missing stored thorns: %s" % str(bench_keywords))
		return
	if int(bench_keywords.get("first_strike", 0)) != 1:
		_fail("bench token missing innate first strike: %s" % str(bench_keywords))
		return
	if int(bench_keywords.get("divine_shield", 0)) != 1:
		_fail("bench token missing divine shield")
		return

	# 目涅 2★ 在备战席：固有减伤按星级取 4（innate_keywords 传入 star）。
	player.set_bench_piece(4, "mu_nie", 2)
	main._sync_all()
	await process_frame
	var munie_view = main._bench.piece_view_at(4)
	if not is_instance_valid(munie_view):
		_fail("bench mu_nie view missing")
		return
	var munie_keywords: Dictionary = munie_view.keywords
	if int(munie_keywords.get("damage_cut", 0)) != 4:
		_fail("bench 2★ mu_nie should carry damage_cut 4: %s" % str(munie_keywords))
		return
	if int(munie_keywords.get("divine_shield", 0)) != 0:
		_fail("bench mu_nie should not invent other keywords: %s" % str(munie_keywords))
		return
	# 目涅 3★ 在备战席：固有减伤按星级取 6。
	player.set_bench_piece(5, "mu_nie", 3)
	main._sync_all()
	await process_frame
	var munie_three_view = main._bench.piece_view_at(5)
	if not is_instance_valid(munie_three_view):
		_fail("bench 3★ mu_nie view missing")
		return
	if int(munie_three_view.keywords.get("damage_cut", 0)) != 6:
		_fail("bench 3★ mu_nie should carry damage_cut 6: %s" % str(munie_three_view.keywords))
		return

	# 小雪 2★ 在备战席：keyword_unlocks 自动带「闪避」30 印章数据（1★ 无）。
	player.set_bench_piece(1, "xiaoxue", 2)
	main._sync_all()
	await process_frame
	var xue_two_view = main._bench.piece_view_at(1)
	if not is_instance_valid(xue_two_view):
		_fail("bench 2★ xiaoxue view missing")
		return
	if int(xue_two_view.keywords.get("dodge", 0)) != 30:
		_fail("bench 2★ xiaoxue should carry dodge 30: %s" % str(xue_two_view.keywords))
		return
	player.set_bench_piece(1, "xiaoxue", 1)
	main._sync_all()
	await process_frame
	var xue_one_view = main._bench.piece_view_at(1)
	if not is_instance_valid(xue_one_view):
		_fail("bench 1★ xiaoxue view missing")
		return
	if int(xue_one_view.keywords.get("dodge", 0)) != 0:
		_fail("bench 1★ xiaoxue must not carry dodge: %s" % str(xue_one_view.keywords))
		return
	player.set_bench_piece(1, "xiaoxue", 2)
	main._sync_all()
	await process_frame

	# 备战席拖拽影子：同样带 2★ 减伤 4。
	main._drag_wiring.on_bench_drag_started(4, "mu_nie")
	await process_frame
	var ghost = main._drag_layer._ghost
	if not is_instance_valid(ghost):
		_fail("drag ghost missing")
		return
	if int(ghost.keywords.get("damage_cut", 0)) != 4:
		_fail("bench drag ghost missing 2★ damage_cut 4: %s" % str(ghost.keywords))
		return

	# 棋盘上的目涅 1★：单位快照里的 keyword_stacks 直接驱动印章数据。
	player.shop_slots = [{"piece_id": "mu_nie", "star": 1}]
	main._sync_all()
	await process_frame
	var munie_cell := Vector2i(2, 7)
	main._drag_wiring.on_shop_drag_started(0)
	main._drop_wiring.on_drag_dropped(main._board.cell_global_rect(munie_cell).get_center())
	await process_frame
	var board_unit_id: String = state.board.unit_at(munie_cell)
	if board_unit_id == "":
		_fail("mu_nie did not land on the board")
		return
	var board_munie = main._board._unit_views.get(board_unit_id, null)
	if not is_instance_valid(board_munie):
		_fail("board mu_nie view missing")
		return
	if int(board_munie.keywords.get("damage_cut", 0)) != 2:
		_fail("board 1★ mu_nie missing damage_cut 2: %s" % str(board_munie.keywords))
		return

	# 新印章几何：菱形红框（45° + 手盖小倾斜）放大 10%、两列外移、行距按列分配；
	# 用主场景当前令牌实际尺寸校验 5 枚满列（左 3 右 2）落在令牌内、互不重叠，
	# 且汉字/上标不盖 HP/ATK 数字（红框本身可压金框线/徽记底图）。
	var token_size: float = main._piece_token_size()
	var token_rect := Rect2(Vector2.ZERO, Vector2(token_size, token_size))
	var hp_zone := Rect2(
		Vector2(token_size * 0.79, token_size * 0.79),
		Vector2(token_size * 0.21, token_size * 0.21)
	)
	var atk_zone := Rect2(
		Vector2(0.0, token_size * 0.79),
		Vector2(token_size * 0.21, token_size * 0.21)
	)
	for i in StampsScript.MAX_STAMPS:
		var diamond: Rect2 = StampsScript.stamp_rect(token_rect, token_size, i)
		if not token_rect.grow(token_size * 0.01).encloses(diamond):
			_fail("keyword diamond %d leaves the token: %s" % [i, str(diamond)])
			return
		for has_value in [false, true]:
			var glyph := StampsScript.glyph_rect(token_rect, token_size, i, has_value)
			if glyph.intersects(hp_zone) or glyph.intersects(atk_zone):
				_fail("keyword glyph %d covers HP/ATK digits" % i)
				return
		var sup := StampsScript.value_rect(token_rect, token_size, i)
		if sup.intersects(hp_zone) or sup.intersects(atk_zone):
			_fail("keyword superscript %d covers HP/ATK digits" % i)
			return
		for j in range(i + 1, StampsScript.MAX_STAMPS):
			# 新菱形对角线 0.2738s > 行距，红框允许交叠；汉字墨迹不能互压。
			if StampsScript.glyph_rect(token_rect, token_size, i, true).intersects(
				StampsScript.glyph_rect(token_rect, token_size, j, true)
			):
				_fail("keyword glyphs %d and %d overlap at token %.2f" % [i, j, token_size])
				return
	# 无沙漏右列继续上移：中心 0.27 / 0.525，令牌内、字形不互压且不碰 HP 数字区。
	if absf(StampsScript.stamp_center(token_rect, token_size, 3, false).y / token_size - 0.27) > 0.0001:
		_fail("no-hourglass right column first stamp should sit at 0.27")
		return
	if absf(StampsScript.stamp_center(token_rect, token_size, 4, false).y / token_size - 0.525) > 0.0001:
		_fail("no-hourglass right column second stamp should sit at 0.525")
		return
	if absf(
		StampsScript.stamp_angle(0) - PI * 0.25 - StampsScript.stamp_tilt(0)
	) > 0.0001:
		_fail("diamond frame should rotate 45 degrees on top of the subtle tilt")
		return
	var five_names: Array = StampsScript.visible_keywords({
		"divine_shield": 1, "taunt": 1, "windfury": 1,
		"lifesteal": 1, "thorns": 2,
	})
	if five_names != ["divine_shield", "taunt", "windfury", "lifesteal", "thorns"]:
		_fail("five keyword full-column order changed: %s" % str(five_names))
		return
	# 2026-12-29：新关键词「闪避」dodge 插在嘲讽之后（第 3 项），单字「闪」、无数值上标。
	if StampsScript.ORDER.size() != 9:
		_fail("keyword ORDER should list nine keywords, got %d" % StampsScript.ORDER.size())
		return
	if StampsScript.ORDER.find("dodge") != StampsScript.ORDER.find("taunt") + 1:
		_fail("dodge should sit right after taunt: %s" % str(StampsScript.ORDER))
		return
	if str(StampsScript.GLYPHS.get("dodge", "")) != "闪":
		_fail("dodge glyph must be 闪, got '%s'" % str(StampsScript.GLYPHS.get("dodge", "")))
		return
	if StampsScript.VALUE_KEYWORDS.has("dodge") or StampsScript.shows_value("dodge", 30):
		_fail("dodge must never draw a numeric superscript")
		return
	var dodge_names: Array = StampsScript.visible_keywords({"dodge": 30, "taunt": 1})
	if dodge_names != ["taunt", "dodge"]:
		_fail("dodge should follow taunt in the fixed order: %s" % str(dodge_names))
		return
	var side := StampsScript.STAMP_SIZE * token_size
	if StampsScript.value_anchor(side).x <= 0.0 or StampsScript.value_anchor(side).y >= 0.0:
		_fail("value superscript anchor should sit at the upper right of the glyph")
		return

	# 有召唤失调沙漏：上限 4（左 3 右 1），省略号占右列第 1 格，右单印仍避开沙漏。
	if StampsScript.max_stamps(true) != StampsScript.SICK_MAX_STAMPS:
		_fail("hourglass mode should cap at four stamps")
		return
	if StampsScript.overflow_slot(true) != 3 or StampsScript.overflow_slot(false) != 4:
		_fail("ellipsis slot should follow the hourglass mode")
		return
	var hourglass_center := Vector2(0.842, 0.158) * token_size
	var hourglass_radius := (
		token_size * 0.1215 + maxf(1.0, token_size * 0.1215 * 0.13) * 0.5
	)
	for i in StampsScript.max_stamps(true):
		var diamond: Rect2 = StampsScript.stamp_rect(token_rect, token_size, i, true)
		if not token_rect.grow(token_size * 0.01).encloses(diamond):
			_fail("sick keyword diamond %d leaves the token" % i)
			return
		var corners := StampsScript.stamp_corners(token_rect, token_size, i, true)
		var nearest := INF
		for k in corners.size():
			var a: Vector2 = corners[k]
			var b: Vector2 = corners[(k + 1) % corners.size()]
			var ab := b - a
			var denom := ab.length_squared()
			var t := clampf((hourglass_center - a).dot(ab) / denom, 0.0, 1.0)
			nearest = minf(nearest, hourglass_center.distance_to(a + ab * t))
		# 放大后的红框最多轻微蹭到沙漏描边（<0.7% 边长），按指示 sick 单印 y 保持 0.42。
		if nearest < hourglass_radius - token_size * 0.007:
			_fail("sick keyword diamond %d cuts deeply into the hourglass" % i)
			return
		var glyph := StampsScript.glyph_rect(token_rect, token_size, i, true, true)
		if glyph.intersects(hp_zone) or glyph.intersects(atk_zone):
			_fail("sick keyword glyph %d covers HP/ATK digits" % i)
			return
		for j in range(i + 1, StampsScript.max_stamps(true)):
			if StampsScript.glyph_rect(token_rect, token_size, i, true, true).intersects(
				StampsScript.glyph_rect(token_rect, token_size, j, true, true)
			):
				_fail("sick keyword glyphs %d and %d overlap" % [i, j])
				return
	var five_with_sick: Dictionary = {
		"divine_shield": 1, "taunt": 1, "windfury": 1,
		"lifesteal": 1, "thorns": 2,
	}
	if not StampsScript.has_overflow(five_with_sick, true):
		_fail("five keywords should overflow in hourglass mode")
		return
	if StampsScript.visible_keywords(five_with_sick, true).size() != 3:
		_fail("hourglass mode should show three stamps plus the ellipsis")
		return

	print("main keyword stamp check: OK")
	quit(0)


func _fail(message: String) -> void:
	printerr("FAIL: %s" % message)
	quit(1)
