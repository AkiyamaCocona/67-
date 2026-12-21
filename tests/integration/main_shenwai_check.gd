extends SceneTree

## Headless check: 猴哥 3★ 第 4 强化「身外化身」主场景可玩 / 表现 / 交互（2026-12-20）。
## 覆盖：
## - 技能栏出现「身外化身 · 1 金」行，绝不显示「效果还未接入」；
## - 分身令牌「分」印、无绿框 / 不可点选 / 不进入攻击 / 右键不开技能栏；
## - 介绍框 shenwai_line（由 XXX 召唤 · 攻 N / 血 N）；
## - 公开 shenwai_summon / shenwai_move 事件入表现队列串行 + 棋盘 / 结束回合输入锁；
## - 180° 只翻格位（FX 节点不旋转）；层级取 UiLayers 常量；重赛 reset 静默清空。
## 用法：godot --headless --path . -s tests/integration/main_shenwai_check.gd

const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const StarRulesScript := preload("res://core/rules/star_rules.gd")
const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const ShenwaiArt := preload("res://scripts/art/shenwai_art.gd")
const ShenwaiFx := preload("res://scripts/match/shenwai_fx.gd")
const UiLayers := preload("res://scripts/ui/ui_layers.gd")

const SHENWAI_ID := "monkey_enhance_shenwaihuashen"
const CLONE_ID := "shenwai_clone_check_1"
const MONKEY_ID := "player_monkey_shenwai_check"
const MONKEY_CELL := Vector2i(3, 5)
const CLONE_CELL := Vector2i(2, 5)
const SCREEN := Vector2(1600, 1000)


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

	if not is_instance_valid(main._local_turn_flow) or not is_instance_valid(main._board):
		_fail("main did not build local turn flow / board")
		return
	if main._shenwai_visuals == null:
		_fail("main must hold a shenwai visuals controller")
		return
	var board = main._board
	var state = main._local_turn_flow.director.state
	var config = main.get_node_or_null("/root/ConfigDB")
	if state == null or config == null:
		_fail("missing state / ConfigDB")
		return

	var monkey = _add_monkey(main, config, state)
	if monkey == null:
		return
	var clone = _add_clone(main, config, state)
	if clone == null:
		return
	main._sync_all()
	await process_frame

	# --- 1) 技能栏：出现身外化身行、1 金、绝不「未接入」 ---
	_right_click(main, board.cell_global_rect(MONKEY_CELL).get_center())
	await process_frame
	if not main._skill_menu.is_showing():
		_fail("right-clicking monkey should open skill menu")
		return
	var idx := _skill_index(main, SHENWAI_ID)
	if idx < 0:
		_fail("skill menu must contain the shenwai row")
		return
	if int(main._skill_menu.skill_cost_at(idx)) != 1:
		_fail("shenwai must cost 1 gold")
		return
	var detail := str(main._skill_menu._skills[idx].get("detail", ""))
	if detail.contains("未接入") or detail.is_empty():
		_fail("shenwai row must never show 未接入, got '%s'" % detail)
		return
	main._close_skill_menu(false)
	await process_frame

	# --- 2) 分身令牌 / 不可操控 UI ---
	var view = board.unit_view(CLONE_ID)
	if not is_instance_valid(view):
		_fail("clone board view missing")
		return
	if not bool(view.get("shenwai")):
		_fail("clone token must carry the shenwai (分) flag")
		return
	if bool(view.get("active")) or bool(view.get("interactive")):
		_fail("clone must not be actionable / clickable")
		return
	if bool(view.get("sick")):
		_fail("clone must not show summoning-sickness hourglass (right-top seal slot)")
		return
	# 即使导演误列入可行动集合，棋盘层也必须拦下（视图层第二道防线）。
	board.set_actionable_units([CLONE_ID], [CLONE_ID])
	if bool(view.get("active")) or bool(view.get("highlighted")):
		_fail("clone must never show green / actionable border")
		return
	if not bool(view.get("hoverable")):
		_fail("clone must stay hoverable for the info panel")
		return
	var director = main._local_turn_flow.director
	if director.actionable_unit_ids().has(CLONE_ID) \
		or director.highlightable_unit_ids().has(CLONE_ID):
		_fail("clone must not enter actionable / highlightable unit ids")
		return
	if main._combat_visuals.commit_unit_attack(CLONE_ID, MONKEY_ID):
		_fail("player must not submit an attack from a clone")
		return
	# 左键点分身不选中、不显示可达格（piece_input 只认 active && interactive）。
	_left_click(main, board.cell_global_rect(CLONE_CELL).get_center())
	await process_frame
	var move_targets = board.get("_move_targets")
	if typeof(move_targets) == TYPE_DICTIONARY and not (move_targets as Dictionary).is_empty():
		_fail("clicking a clone must not reveal move targets")
		return
	# 右键分身格不开技能栏（无技能 / 无宝器 + 显式门禁）。
	_right_click(main, board.cell_global_rect(CLONE_CELL).get_center())
	await process_frame
	if main._skill_menu.is_showing():
		_fail("right-clicking a clone must not open the skill menu")
		return

	# 猴哥绿框：未行动且前提满足时亮；已行动后熄（无免费技能时）。
	main._sync_all()
	await process_frame
	var monkey_view = board.unit_view(MONKEY_ID)
	if not bool(monkey_view.get("active")):
		_fail("monkey should keep green border before acting")
		return
	monkey.has_acted_this_turn = true
	main._sync_all()
	await process_frame
	if bool(monkey_view.get("active")):
		_fail("acted monkey without free skill must lose green border")
		return
	monkey.has_acted_this_turn = false
	main._sync_all()
	await process_frame

	# --- 3) 介绍框 shenwai_line ---
	var tile_index: int = CLONE_CELL.y * 8 + CLONE_CELL.x
	board._tiles[tile_index].mouse_entered.emit()
	await process_frame
	var info: Dictionary = main._piece_info.current_info()
	var shenwai_line := str(info.get("shenwai_line", ""))
	if not shenwai_line.contains("身外化身") or not shenwai_line.contains("召唤"):
		_fail("clone info must show shenwai_line, got '%s'" % shenwai_line)
		return
	var layout_info: Dictionary = main._piece_info.get("_layout")
	if not str(layout_info.get("passive_text", "")).contains("身外化身"):
		_fail("shenwai_line must be folded into rendered passive text")
		return
	board._tiles[tile_index].mouse_exited.emit()
	main._hide_piece_info()

	# --- 4) 公开召唤事件：队列串行 + 输入锁 + FX 不旋转 ---
	state.shenwai_seq = 1
	state.shenwai_events = [{
		"type": "shenwai_summon", "caster_id": MONKEY_ID,
		"clones": [{
			"unit_id": CLONE_ID,
			"cell": {"col": CLONE_CELL.x, "row": CLONE_CELL.y},
			"atk": int(clone.atk), "max_hp": int(clone.max_hp)
		}], "count": 1,
	}]
	main._sync_all()
	await process_frame
	if not main._combat_visuals.is_busy():
		_fail("summon must enter the presentation queue")
		return
	if not board.is_locked() or main._can_place_now():
		_fail("summon presentation must lock board / can_place_now")
		return
	var cast_fx := _find_named(board, "shenwai_cast")
	if not is_instance_valid(cast_fx):
		_fail("summon FX node must be attached to board FX layer")
		return
	if not is_equal_approx(float(cast_fx.get("rotation")), 0.0) \
		or not is_equal_approx((cast_fx.get("scale") as Vector2).x, 1.0):
		_fail("shenwai FX must not rotate / flip its drawing on 180-degree view")
		return
	if int(cast_fx.get("mouse_filter")) != Control.MOUSE_FILTER_IGNORE:
		_fail("shenwai FX must ignore mouse")
	var cast_z := int(cast_fx.get("z_index"))
	if not await _wait_until(func() -> bool: return not main._combat_visuals.is_busy(), 3.5):
		_fail("summon presentation should drain")
		return
	if board.is_locked() or not main._can_place_now():
		_fail("input lock must clear after summon settles")
		return

	# --- 5) 公开移动事件：累积数组 append，只播新增 [1:2]，不重播召唤 ---
	state.shenwai_events.append({
		"type": "shenwai_move", "clone_id": CLONE_ID,
		"from": {"col": CLONE_CELL.x, "row": CLONE_CELL.y},
		"to": {"col": CLONE_CELL.x - 1, "row": CLONE_CELL.y},
	})
	state.shenwai_seq = int(state.shenwai_events.size())
	main._sync_all()
	await process_frame
	var move_fx := _find_named(board, "shenwai_move")
	if not is_instance_valid(move_fx):
		_fail("move FX node must be attached")
		return
	if is_instance_valid(_find_named(board, "shenwai_cast")):
		_fail("move event must not replay the summon FX")
	if not await _wait_until(func() -> bool: return not main._combat_visuals.is_busy(), 3.5):
		_fail("move presentation should drain")
		return

	# --- 6) 层级：FX 1000 / 介绍框 3620 / 技能栏 3630，低于宝箱 / toast / 设置 ---
	if not (UiLayers.HOVER_HINT < UiLayers.SKILL_MENU \
		and UiLayers.SKILL_MENU < UiLayers.CHEST_ANIMATION):
		_fail("UI layer constants regressed")
		return
	if not (UiLayers.SKILL_MENU < UiLayers.TOAST \
		and UiLayers.TOAST < UiLayers.SETTINGS):
		_fail("skill menu must stay below toast / settings")
		return
	if cast_z != 0:
		# FX 节点自身不写 z，层级由 board 的 TileEffects（z=1000）容器决定。
		_fail("shenwai FX must not write its own z literal")
		return
	var menu_node = main._skill_menu
	if int(menu_node.z_index) != UiLayers.SKILL_MENU:
		_fail("skill menu z must come from UiLayers")
		return
	if int(main._piece_info.z_index) != UiLayers.HOVER_HINT:
		_fail("piece info z must come from UiLayers")
		return
	# 180° 视角只翻格位：翻到 enemy 视角后分身令牌标记与 FX 都不旋转。
	board.set_view_side("enemy")
	if bool(view.get("shenwai")) != true:
		_fail("clone seal flag must survive view flip")
		return
	board.set_view_side("player")

	# --- 7) 重赛 reset：seq 与 FX 一起清空（静默） ---
	# 模拟核心重赛：累积事件数组归零（表现层 reset 只清消费游标，state 由核心复位）。
	state.shenwai_events = []
	state.shenwai_seq = 0
	main._combat_visuals.reset()
	if int(main._shenwai_visuals._last_seq) != 0 \
		or not main._shenwai_visuals._clone_cells.is_empty():
		_fail("rematch reset must clear shenwai seq / clone cells")
		return

	# --- 8) 真实本地释放链路：use_enhancement → 核心 → state 公开事件 → 表现队列 ---
	# 先收掉测试用的手工分身，否则核心按「场上已有分身」正确拒绝。
	state.board.remove_at(CLONE_CELL)
	state.get_player("player").remove_unit(CLONE_ID)
	_add_enemies(config, state)
	main._sync_all()
	await process_frame
	var result: Dictionary = main._local_turn_flow.use_enhancement(MONKEY_ID, SHENWAI_ID)
	if not bool(result.get("ok", false)):
		_fail("local shenwai cast should succeed, got %s" % str(result))
		return
	if int(state.shenwai_seq) <= 0 or (state.shenwai_events as Array).is_empty():
		_fail("cast must publish public shenwai events")
		return
	main._sync_all()
	await process_frame
	if not main._combat_visuals.is_busy():
		_fail("real cast must enter the presentation queue")
		return
	if not await _wait_until(
		func() -> bool: return is_instance_valid(_find_named(board, "shenwai_cast")), 1.0
	):
		_fail("real cast must spawn the summon FX node (events=%s)" % str(state.shenwai_events))
		return
	if not await _wait_until(func() -> bool: return not main._combat_visuals.is_busy(), 3.5):
		_fail("real cast presentation should drain")
		return
	_pass("main shenwai check OK")


func _add_monkey(main, config, state):
	var unit := BattleUnitScript.new()
	unit.setup_from_data(
		MONKEY_ID, "monkey_king", config.get_piece("monkey_king"), "player", MONKEY_CELL, 3
	)
	unit.entered_board_this_turn = false
	unit.summoned_this_turn = false
	unit.has_acted_this_turn = false
	unit.entry_seq = state.next_entry_seq()
	unit.set_enhancements([SHENWAI_ID])
	if not state.board.place(MONKEY_ID, MONKEY_CELL):
		_fail("failed to place monkey")
		return null
	state.get_player("player").add_unit(unit)
	return unit


func _add_clone(main, config, state):
	var data: Dictionary = config.get_piece("monkey_king_clone").duplicate(true)
	if data.is_empty():
		_fail("clone piece data missing")
		return null
	# 数据里 abilities 为空会被 ConfigDB 拒绝；测试用数据补一个占位普攻不影响表现层。
	if (data.get("abilities", []) as Array).is_empty():
		data["abilities"] = ["basic_attack"]
	var unit := BattleUnitScript.new()
	unit.setup_from_data(CLONE_ID, "monkey_king_clone", data, "player", CLONE_CELL, 3)
	unit.shenwai_caster_id = MONKEY_ID
	unit.shenwai_born_turn = int(state.get_player("player").own_turn_index)
	unit.hp = 6
	unit.max_hp = 6
	unit.atk = 6
	unit.entry_seq = state.next_entry_seq()
	if not state.board.place(CLONE_ID, CLONE_CELL):
		_fail("failed to place clone")
		return null
	state.get_player("player").add_unit(unit)
	return unit


func _add_enemies(config, state) -> void:
	# 新口径要求猴哥 48 格内 ≥5 敌；备 5 枚保证真实释放链路的前置满足。
	var cells := [
		Vector2i(3, 4), Vector2i(4, 4), Vector2i(2, 4),
		Vector2i(4, 5), Vector2i(5, 4),
	]
	var piece_ids := ["jade_spirit", "ink_blade", "ink_scribe", "jade_warden", "jade_spirit"]
	for i in cells.size():
		var unit := BattleUnitScript.new()
		var piece_id := str(piece_ids[i])
		unit.setup_from_data(
			"shenwai_enemy_%d" % i, piece_id, config.get_piece(piece_id),
			"enemy", cells[i], 1
		)
		unit.entry_seq = state.next_entry_seq()
		state.board.place(str(unit.battle_unit_id), cells[i])
		state.get_player("enemy").add_unit(unit)


func _skill_index(main, skill_id: String) -> int:
	for i in main._skill_menu.skill_button_count():
		if str(main._skill_menu._skills[i].get("id", "")) == skill_id:
			return i
	return -1


func _right_click(main, position: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = true
	event.position = position
	event.global_position = position
	main._input(event)


func _left_click(main, position: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = position
		event.global_position = position
		main._input(event)


func _find_named(node, wanted: String) -> Object:
	if str(node.name) == wanted:
		return node
	for child in node.get_children():
		var found = _find_named(child, wanted)
		if found != null:
			return found
	return null


func _wait_until(predicate: Callable, timeout := 3.5) -> bool:
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < int(timeout * 1000.0):
		if bool(predicate.call()):
			return true
		await process_frame
	return bool(predicate.call())


func _pass(message: String) -> void:
	print(message)
	quit(0)


func _fail(message: String) -> void:
	push_error("main shenwai check FAIL: " + message)
	print("main shenwai check FAIL: " + message)
	quit(1)
