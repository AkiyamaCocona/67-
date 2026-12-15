extends SceneTree

## Headless check: 对局结束结算层 + 单机重赛。
## 用法：godot --headless --path . -s tests/integration/main_result_check.gd

const MATCH_RESULT_TEXT := preload("res://scripts/ui/match_result_text.gd")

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

	if not is_instance_valid(main._local_turn_flow):
		_fail("main did not build local turn flow")
		return
	if not is_instance_valid(main._result_view):
		_fail("main did not build result view")
		return
	if main._result_view.is_showing():
		_fail("result view must start hidden")
		return

	var flow = main._local_turn_flow
	var old_state = flow.director.state
	var old_seed := int(old_state.shop_pool_seed)
	old_state.winner = "player"
	old_state.phase = "MATCH_END"
	old_state.hero_dead["enemy"] = true
	old_state.get_hero("enemy").hp = 0
	main._sync_all()
	if main._result_view.is_showing():
		_fail("result view must wait briefly before appearing")
		return
	await create_timer(0.75).timeout
	if not main._result_view.is_showing():
		_fail("hero death should show the result view")
		return
	if main._result_view._title.text.find("墨") < 0:
		_fail("local player win should show ink court title, got '%s'" % main._result_view._title.text)
		return
	if main._result_view._subtitle.text != "英雄陨落":
		_fail("unexpected result subtitle '%s'" % main._result_view._subtitle.text)
		return
	if main._result_view._seal_label.text != "胜":
		_fail("win should stamp a 胜 seal, got '%s'" % main._result_view._seal_label.text)
		return
	if main._result_view._watermark.text != "胜":
		_fail("win should use a 胜 watermark")
		return
	if main._result_view._side_text.text.replace("\n", "").find("已分") < 0:
		_fail("win should show 胜负已分 side text")
		return

	main._result_flow.on_rematch_pressed()
	await process_frame

	var new_state = flow.director.state
	if new_state == old_state:
		_fail("rematch should build a new MatchState")
		return
	if new_state.round != 1 or new_state.active_side != "player":
		_fail("new match should start at round 1 player")
		return
	if str(new_state.winner) != "" or new_state.is_match_over():
		_fail("new match must not be over")
		return
	if int(new_state.shop_pool_seed) == old_seed:
		_fail("rematch should use a new seed")
		return
	if new_state.get_hero("enemy").hp != 30 or not new_state.get_hero("enemy").is_alive():
		_fail("new match should restore enemy hero hp")
		return
	if new_state.get_units().size() != 2:
		_fail("new match should only contain the two heroes, got %d" % new_state.get_units().size())
		return
	if not main._local_turn_flow.director.actionable_unit_ids().is_empty():
		# 英雄本身可行动；这里只确认没有旧普通棋子残留。
		pass
	if main._result_view.is_showing():
		_fail("result view should hide after rematch")
		return

	# 平局结算层
	new_state.winner = "draw"
	new_state.phase = "MATCH_END"
	new_state.round = new_state.max_rounds
	main._sync_all()
	if main._result_view.is_showing():
		_fail("draw result should also wait briefly")
		return
	await create_timer(0.75).timeout
	if not main._result_view.is_showing():
		_fail("draw should show the result view")
		return
	if main._result_view._title.text.find("平") < 0:
		_fail("draw should show draw title, got '%s'" % main._result_view._title.text)
		return
	if main._result_view._subtitle.text != "三十回合已尽":
		_fail("draw at max rounds should explain the round limit")
		return
	if main._result_view._seal_label.text != "和":
		_fail("draw should stamp a 和 seal, got '%s'" % main._result_view._seal_label.text)
		return
	if main._result_view._side_text.text.replace("\n", "").find("未分") < 0:
		_fail("draw should show 胜负未分 side text")
		return

	# 联机视角文案：客机 local_side=enemy。
	if MATCH_RESULT_TEXT.title("enemy", true, "enemy") != "你 胜 利":
		_fail("online client win should read 你胜利")
		return
	if MATCH_RESULT_TEXT.title("player", true, "enemy") != "你 败 北":
		_fail("online client loss should read 你败北")
		return
	if MATCH_RESULT_TEXT.mark("draw", true, "enemy") != "和":
		_fail("online draw should stamp 和")
		return

	# 小屏/超宽屏：立轴与按钮不能出屏。
	for screen in [Vector2(1366, 768), Vector2(1920, 1080), Vector2(2560, 1440)]:
		main.size = screen
		main._layout()
		await process_frame
		var scroll = main._result_view._scroll
		var scroll_rect := Rect2(scroll.position, scroll.size)
		if scroll_rect.position.x < 0.0 or scroll_rect.position.y < 0.0 \
			or scroll_rect.end.x > screen.x or scroll_rect.end.y > screen.y:
			_fail("result scroll leaves the screen at %s" % str(screen))
			return
		var rematch_rect := Rect2(
			main._result_view._rematch_button.position,
			main._result_view._rematch_button.size
		)
		if rematch_rect.end.x > scroll.size.x or rematch_rect.end.y > scroll.size.y:
			_fail("rematch button leaves the scroll at %s" % str(screen))
			return

	print("main result check: OK")
	quit(0)


func _fail(message: String) -> void:
	printerr("main result check FAIL: " + message)
	quit(1)
