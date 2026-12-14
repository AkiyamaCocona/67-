extends SceneTree

## Headless check: 关键词印章的数据已接到 main.tscn 的棋盘/备战席令牌视图。
## 只验证视图字段；印章几何由 test_keyword_stamps 覆盖。
## 用法：godot --headless --path . -s tests/integration/main_keyword_stamp_check.gd

const SCREEN := Vector2(1600, 1000)
const KeywordRulesScript := preload("res://core/rules/keyword_rules.gd")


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

	# 棋盘令牌：买下一枚并给它圣盾 + 反伤 2。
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

	print("main keyword stamp check: OK")
	quit(0)


func _fail(message: String) -> void:
	printerr("FAIL: %s" % message)
	quit(1)
