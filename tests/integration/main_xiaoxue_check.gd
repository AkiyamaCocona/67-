extends SceneTree

## Headless check: 小雪（xiaoxue）+ 关键词「闪避」+ 3★ 限定技能「雪中迷途」主场景接线
## （2026-12-29；纯表现层 + 现有命令 use_ability，无新命令/快照字段/signal/隐藏信息）。
## 覆盖：
## - penguin 徽记：外部 4 图已入库（draw_board_token 走图片令牌分支），penguin 矢量徽记保留作
##   缺图回退、由真实 Control._draw 内直接 Emblems.draw("penguin") 覆盖；
## - 1★/2★/3★ 部署属性 mov/rng 覆盖、2★ 闪避 30 词条/印章数据、1★ 无；
## - 技能栏：1★/2★ 只有被动行（无价签/不可点/无未接入），3★ 多 4 金「雪中迷途」；
## - 3★ 主动点击自施放（本地 use_ability ""）→ 扣 4 金/耗行动/limited_used/confusion_cast/
##   confusion_turns=1/敌方英雄「迷」印显示；再次打开菜单显示「限定技已用」并拒绝点击（零副作用）；
## - limited_used 经备战席部署保留；
## - 误打准星先于攻击入队（记录队列 kind 顺序 + 实际目标纠偏 + 幂等）；
## - 敌方回合：迷途重定向先入队（confusion_redirect → attack）+ 实际目标纠偏；
## - 闪避：真实攻击伤害 0、HP 不变、入队 attack → dodge，闪避字 FX 可播；
## - 敌方回合结束：confusion_expired 入队 0.3s、迷印清除、confusion_turns 归零；
## - 180° 翻转：表现只用 board 的格心/单位中心（用翻转后的屏幕坐标校验）；reset 清空。
## 用法：godot --headless --path . -s tests/integration/main_xiaoxue_check.gd

const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const BattleRNGScript := preload("res://core/rng/battle_rng.gd")
const KeywordRulesScript := preload("res://core/rules/keyword_rules.gd")
const LimitedSkillRulesScript := preload("res://core/rules/limited_skill_rules.gd")
const TargetConfusionRulesScript := preload("res://core/rules/target_confusion_rules.gd")
const StarRulesScript := preload("res://core/rules/star_rules.gd")
const Emblems := preload("res://scripts/art/piece_emblems.gd")
const PieceArt := preload("res://scripts/art/piece_art.gd")
const PieceArtAssets := preload("res://scripts/art/piece_art_assets.gd")

const SCREEN := Vector2(1600, 1000)
const X1_ID := "x_x1"
const X2_ID := "x_x2"
const X3_ID := "x_x3"
const X_ATK_ID := "x_atk"
const X_BENCH_DEPLOYED := "x_bench3"
const P_CHOSEN_ID := "p_chosen"
const E_ATK_ID := "e_atk"
const E_ATK2_ID := "e_atk2"
const E_CHOSEN_ID := "e_chosen"
const E_OTHER_ID := "e_other"
const X1_CELL := Vector2i(1, 5)
const X2_CELL := Vector2i(2, 5)
const X3_CELL := Vector2i(3, 5)
const X_ATK_CELL := Vector2i(3, 4)
const P_CHOSEN_CELL := Vector2i(4, 4)
const E_ATK_CELL := Vector2i(4, 2)
const E_ATK2_CELL := Vector2i(2, 3)
const E_CHOSEN_CELL := Vector2i(3, 2)
const E_OTHER_CELL := Vector2i(5, 2)
const BENCH_DEPLOY_CELL := Vector2i(6, 6)
const PASSIVE_ID := "xiaoxue_wudawuzhuang"
const CONFUSION_ID := "xiaoxue_xuezhongmitu"

var _main = null
var _flow = null
var _board = null
var _state = null
var _config = null
var _visuals = null
var _recording = null
var _real_queue = null


class PenguinDrawProbe extends Control:
	var piece: Dictionary = {}
	var faction_color := Color("#3f493f")
	var draws := 0
	var finished := false

	func _draw() -> void:
		var emblems = load("res://scripts/art/piece_emblems.gd")
		var piece_art = load("res://scripts/art/piece_art.gd")
		var pal: Dictionary = piece_art.palette(piece, faction_color)
		emblems.draw(self, Vector2(70, 70), 48.0, "penguin", pal)
		piece_art.draw_board_token(
			self, Rect2(150, 10, 100, 100), piece, faction_color,
			{"star": 2, "keywords": {"dodge": 30}}
		)
		draws += 1
		finished = true


class RecordingQueue extends RefCounted:
	var entries: Array = []

	func enqueue(kind: String, play: Callable, estimate := 1.0) -> void:
		entries.append({"kind": kind, "play": play, "estimate": estimate})

	func kinds() -> Array:
		var out: Array = []
		for entry in entries:
			out.append(str(entry.get("kind", "")))
		return out

	func is_busy() -> bool:
		return false

	func remaining_estimate() -> float:
		var total := 0.0
		for entry in entries:
			total += float(entry.get("estimate", 0.0))
		return total

	func clear() -> void:
		entries.clear()


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	var host := Control.new()
	host.size = SCREEN
	root.add_child(host)
	_main = load("res://scripts/main.gd").new()
	_main.size = SCREEN
	host.add_child(_main)
	await process_frame
	await process_frame
	if not is_instance_valid(_main._local_turn_flow) or not is_instance_valid(_main._board):
		_fail("main did not build local turn flow / board")
		return
	_flow = _main._local_turn_flow
	_board = _main._board
	_state = _flow.director.state
	_config = _main.get_node_or_null("/root/ConfigDB")
	if _state == null or _config == null:
		_fail("missing state / ConfigDB")
		return
	TranslationServer.set_locale("zh_CN")
	_visuals = _main._combat_visuals
	if _visuals == null:
		_fail("main missing _combat_visuals")
		return
	if not _main.has_method("check_xiaoxue_before_events"):
		_fail("main must expose check_xiaoxue_before_events(state) for net snapshot precheck")
		return
	_real_queue = _visuals._queue
	_recording = RecordingQueue.new()
	_visuals._queue = _recording

	if not await _check_penguin_emblem_real_draw(host):
		return
	if not _check_units_stats_and_entries():
		return
	await _main._sync_all()
	await process_frame
	if not await _check_board_views_and_entries():
		return
	if not await _check_cast_via_skill_menu():
		return
	if not await _check_limited_used_bench_deploy():
		return
	if not await _check_misdirect_attack_order():
		return
	# 玩家回合结束 → 敌方回合（迷途在敌方下一个完整回合生效）。
	_flow.director.end_turn()
	await process_frame
	if str(_state.active_side) != "enemy":
		_fail("turn should pass to enemy")
		return
	if not await _check_confusion_redirect_attack():
		return
	if not await _check_dodge_attack():
		return
	if not await _check_confusion_expired_on_enemy_turn_end():
		return
	if not await _check_flip_and_reset():
		return
	print("main xiaoxue check: OK")
	quit(0)


# --- setup helpers ----------------------------------------------------------

func _add_unit(side: String, unit_id: String, piece_id: String, cell: Vector2i, star: int):
	var piece: Dictionary = _config.get_piece(piece_id)
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, piece_id, piece, side, cell, star)
	StarRulesScript.apply_to_unit(unit, piece, _state.star_scaling)
	unit.entered_board_this_turn = false
	unit.summoned_this_turn = false
	unit.has_acted_this_turn = false
	unit.entry_seq = _state.next_entry_seq()
	if not _state.board.place(unit_id, cell):
		_fail("failed to place %s at %s" % [unit_id, str(cell)])
		return null
	_state.get_player(side).add_unit(unit)
	return unit


func _find_entry(entries: Array, entry_id: String) -> Dictionary:
	for entry in entries:
		if typeof(entry) == TYPE_DICTIONARY and str(entry.get("id", "")) == entry_id:
			return entry
	return {}


func _find_seed(trigger_prob: float, want_trigger: bool) -> int:
	for seed in range(1, 600):
		var rng = BattleRNGScript.new(seed)
		var hit: bool = rng.randf() < trigger_prob
		if hit == want_trigger:
			return seed
	return 1


func _right_click(position: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = true
	event.position = position
	event.global_position = position
	_main._input(event)


func _wait_until(predicate: Callable, timeout := 2.0) -> bool:
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < int(timeout * 1000.0):
		if bool(predicate.call()):
			return true
		await process_frame
	return bool(predicate.call())


func _row_index_by_name(skill_name: String) -> int:
	if not is_instance_valid(_main._skill_menu):
		return -1
	for i in _main._skill_menu._rows.size():
		if str(_main._skill_menu._rows[i].skill_name) == skill_name:
			return i
	return -1


func _begin_recording() -> void:
	_recording.entries.clear()
	_visuals._queue = _recording


func _restore_real_queue() -> void:
	_recording.entries.clear()
	_visuals._queue = _real_queue


# --- checks -----------------------------------------------------------------

func _check_penguin_emblem_real_draw(host) -> bool:
	var piece: Dictionary = _config.get_piece("xiaoxue")
	if piece.is_empty() or Emblems.motif_for(piece) != "penguin":
		_fail("xiaoxue data should resolve to penguin motif")
		return false
	PieceArtAssets.clear_cache()
	if not PieceArtAssets.missing_slots(piece).is_empty() or PieceArtAssets.token_texture(piece) == null:
		_fail("xiaoxue four art slots must be installed and token.png loadable")
		return false
	# 真实 xiaoxue 令牌走图片令牌分支；penguin 矢量徽记仅作缺图回退，由探针里的
	# 直接 Emblems.draw(..., "penguin", pal) 覆盖（不是空壳断言）。
	var probe := PenguinDrawProbe.new()
	probe.piece = piece
	probe.position = Vector2(8, 8)
	probe.size = Vector2(280, 200)
	probe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.add_child(probe)
	probe.queue_redraw()
	await process_frame
	await process_frame
	var draws := probe.draws
	var finished := probe.finished
	host.remove_child(probe)
	probe.queue_free()
	if draws < 1 or not finished:
		_fail("penguin emblem real _draw probe did not run (draws=%d finished=%s)" % [draws, str(finished)])
		return false
	return true


func _check_units_stats_and_entries() -> bool:
	var x1 = _add_unit("player", X1_ID, "xiaoxue", X1_CELL, 1)
	var x2 = _add_unit("player", X2_ID, "xiaoxue", X2_CELL, 2)
	var x3 = _add_unit("player", X3_ID, "xiaoxue", X3_CELL, 3)
	var x_atk = _add_unit("player", X_ATK_ID, "xiaoxue", X_ATK_CELL, 1)
	var p_chosen = _add_unit("player", P_CHOSEN_ID, "ink_blade", P_CHOSEN_CELL, 1)
	var e_atk = _add_unit("enemy", E_ATK_ID, "bao_an", E_ATK_CELL, 1)
	var e_atk2 = _add_unit("enemy", E_ATK2_ID, "bao_an", E_ATK2_CELL, 1)
	var e_chosen = _add_unit("enemy", E_CHOSEN_ID, "ink_blade", E_CHOSEN_CELL, 1)
	var e_other = _add_unit("enemy", E_OTHER_ID, "mu_nie", E_OTHER_CELL, 1)
	if x1 == null or x2 == null or x3 == null or x_atk == null or p_chosen == null \
		or e_atk == null or e_atk2 == null or e_chosen == null or e_other == null:
		return false
	_state.get_player("player").gold = 50
	# 探测/承伤单位加厚血量，避免误打/重定向打死后续步骤需要的单位。
	for unit in [p_chosen, e_atk, e_atk2, e_chosen, e_other]:
		unit.max_hp = 200
		unit.hp = 200
	# 1★/2★/3★ 属性：1★ 16/12/2/2；2★ 32/24/3/2（移动覆盖）；3★ 64/48/3/3（射程覆盖）。
	var expected := [
		[x1, 16, 12, 2, 2],
		[x2, 32, 24, 3, 2],
		[x3, 64, 48, 3, 3],
	]
	for row in expected:
		var unit = row[0]
		if int(unit.hp) != int(row[1]) or int(unit.atk) != int(row[2]) \
			or int(unit.mov) != int(row[3]) or int(unit.rng) != int(row[4]):
			_fail("star stats mismatch for %s: hp=%d atk=%d mov=%d rng=%d expected %s" % [
				str(unit.battle_unit_id), int(unit.hp), int(unit.atk),
				int(unit.mov), int(unit.rng), str(row)
			])
			return false
	# 2★ 闪避 30；1★ 无闪避；3★ 仍 30。
	if KeywordRulesScript.has_dodge(x1) or KeywordRulesScript.dodge_chance(x1) != 0:
		_fail("1★ xiaoxue must not have dodge")
		return false
	for unit in [x2, x3]:
		if not KeywordRulesScript.has_dodge(unit) or KeywordRulesScript.dodge_chance(unit) != 30:
			_fail("%s should have dodge 30, got %d" % [str(unit.battle_unit_id), KeywordRulesScript.dodge_chance(unit)])
			return false
	# 技能栏条目：1★/2★ 只有被动；3★ 被动 + 4 金主动。
	var e1: Array = _main._skill_entries.piece_skill_entries(x1)
	var e2: Array = _main._skill_entries.piece_skill_entries(x2)
	var e3: Array = _main._skill_entries.piece_skill_entries(x3)
	if _find_entry(e1, CONFUSION_ID).size() > 0 or _find_entry(e2, CONFUSION_ID).size() > 0:
		_fail("1★/2★ xiaoxue must not show 雪中迷途")
		return false
	var passive1 := _find_entry(e1, PASSIVE_ID)
	if passive1.is_empty() or not bool(passive1.get("passive", false)) \
		or int(passive1.get("cost", -1)) != 0 \
		or str(passive1.get("desc", "")).contains("未接入"):
		_fail("passive 误打误撞 row must be present/non-clickable/no price/no 未接入: %s" % str(passive1))
		return false
	var active3 := _find_entry(e3, CONFUSION_ID)
	if active3.is_empty() or int(active3.get("cost", -1)) != 4 \
		or not bool(active3.get("available", false)):
		_fail("3★ xiaoxue should expose 4-gold 雪中迷途: %s" % str(active3))
		return false
	return true


func _check_board_views_and_entries() -> bool:
	var v1 = _board.unit_view(X1_ID)
	var v2 = _board.unit_view(X2_ID)
	var v3 = _board.unit_view(X3_ID)
	if not is_instance_valid(v1) or not is_instance_valid(v2) or not is_instance_valid(v3):
		_fail("board unit views missing")
		return false
	if int(v1.keywords.get("dodge", 0)) != 0:
		_fail("1★ board token must not carry dodge: %s" % str(v1.keywords))
		return false
	for view in [v2, v3]:
		if int(view.keywords.get("dodge", 0)) != 30:
			_fail("2★/3★ board token should carry dodge 30: %s" % str(view.keywords))
			return false
	# 1★/2★ 打开技能栏只看到被动行；3★ 看到被动 + 主动。
	for side_test in [[X1_ID, X1_CELL, 1], [X2_ID, X2_CELL, 1]]:
		_right_click(_board.cell_global_rect(side_test[1]).get_center())
		await process_frame
		if not _main._skill_menu.is_showing():
			_fail("%s should open its skill menu (passive row)" % str(side_test[0]))
			return false
		if _row_index_by_name("误打误撞") < 0 or _row_index_by_name("雪中迷途") >= 0:
			_fail("1★/2★ xiaoxue menu should show only 误打误撞")
			return false
		_main._close_skill_menu(false)
	return true


func _check_cast_via_skill_menu() -> bool:
	_right_click(_board.cell_global_rect(X3_CELL).get_center())
	await process_frame
	if not _main._skill_menu.is_showing():
		_fail("right-clicking 3★ xiaoxue should open the skill menu")
		return false
	var passive_idx := _row_index_by_name("误打误撞")
	var active_idx := _row_index_by_name("雪中迷途")
	if passive_idx < 0 or active_idx < 0:
		_fail("3★ skill menu should contain 误打误撞 and 雪中迷途 rows")
		return false
	if _main._skill_menu.skill_cost_at(active_idx) != 4:
		_fail("雪中迷途 row should cost 4 gold, got %d" % _main._skill_menu.skill_cost_at(active_idx))
		return false
	# 点击被动行：不做任何操作、不扣金、不耗行动。
	_main._skill_menu.press_skill(passive_idx)
	await create_timer(0.30).timeout
	await process_frame
	var unit3 = _state.find_unit(X3_ID)
	if bool(unit3.has_acted_this_turn) or int(_state.get_player("player").gold) != 50:
		_fail("clicking passive row must have zero effect")
		return false
	if _state.confusion_events.size() != 0:
		_fail("clicking passive row must not cast 雪中迷途")
		return false
	# 重新打开并点击主动行：自施放（无选目标手势）。
	if not _main._skill_menu.is_showing():
		_right_click(_board.cell_global_rect(X3_CELL).get_center())
		await process_frame
		passive_idx = _row_index_by_name("误打误撞")
		active_idx = _row_index_by_name("雪中迷途")
	if active_idx < 0:
		_fail("雪中迷途 row missing before cast")
		return false
	_main._skill_menu.press_skill(active_idx)
	await create_timer(0.32).timeout
	await process_frame
	if _main._skill_targeting_active():
		_fail("雪中迷途 must self-cast without entering targeting")
		return false
	if not await _wait_until(func() -> bool: return not _visuals.is_busy(), 3.0):
		_fail("confusion cast presentation did not finish in time")
		return false
	if int(_state.get_player("player").gold) != 46:
		_fail("雪中迷途 should cost 4 gold (50 -> 46), got %d" % int(_state.get_player("player").gold))
		return false
	if not bool(unit3.has_acted_this_turn):
		_fail("雪中迷途 should consume the caster action")
		return false
	if not LimitedSkillRulesScript.is_used(unit3, CONFUSION_ID):
		_fail("雪中迷途 should record limited_used on the caster")
		return false
	if _state.confusion_events.size() != 1 or str(_state.confusion_events[0].get("type", "")) != "confusion_cast":
		_fail("expected one confusion_cast event, got %s" % str(_state.confusion_events))
		return false
	if TargetConfusionRulesScript.confusion_turns(_state, "enemy") != 1:
		_fail("enemy hero should carry target_confusion for 1 turn")
		return false
	var view = _visuals._xiaoxue_visuals._confusion_presentation.status_view()
	if view == null or not view.has_mark("enemy"):
		_fail("enemy hero should show the 迷 mark after cast")
		return false
	var hero_rect: Rect2 = _board.cell_global_rect(_board.hero_cell("enemy"))
	if not hero_rect.has_point(view.mark_global_center("enemy")):
		_fail("迷 mark should sit inside the enemy hero cell")
		return false
	# 3★ 主动已用：菜单行显示「限定技已用」、不可用；再次点击只弹 toast、零副作用。
	_right_click(_board.cell_global_rect(X3_CELL).get_center())
	await process_frame
	if not _main._skill_menu.is_showing():
		_fail("skill menu should reopen after cast")
		return false
	var used_idx := _row_index_by_name("雪中迷途")
	var entry_after: Dictionary = _find_entry(
		_main._skill_entries.piece_skill_entries(unit3), CONFUSION_ID
	)
	if entry_after.is_empty() or bool(entry_after.get("available", true)) \
		or str(entry_after.get("detail", "")) != "限定技已用":
		_fail("used 雪中迷途 entry should show 限定技已用 and be unavailable: %s" % str(entry_after))
		return false
	_main._skill_menu.press_skill(used_idx)
	await create_timer(0.32).timeout
	await process_frame
	if int(_state.get_player("player").gold) != 46 \
		or _state.confusion_events.size() != 1:
		_fail("clicking used 雪中迷途 must have zero side effects")
		return false
	if is_instance_valid(_main._toast) and str(_main._toast.text) != "限 定 技 已 用":
		_fail("used 雪中迷途 toast should read 限 定 技 已 用, got '%s'" % str(_main._toast.text))
		return false
	return true


func _check_limited_used_bench_deploy() -> bool:
	var player = _state.get_player("player")
	player.set_bench_piece(
		0, "xiaoxue", 3, {}, [], 0, {}, "", "", 0, {}, false, [CONFUSION_ID]
	)
	_main._sync_all()
	await process_frame
	var deployed: Dictionary = _flow.deploy_from_bench(0, BENCH_DEPLOY_CELL)
	if not bool(deployed.get("ok", false)):
		_fail("deploy_from_bench failed for limited-used xiaoxue: %s" % str(deployed))
		return false
	await _main._sync_all()
	await process_frame
	var unit_id := str(_state.board.unit_at(BENCH_DEPLOY_CELL))
	var unit = _state.find_unit(unit_id)
	if unit == null or not LimitedSkillRulesScript.is_used(unit, CONFUSION_ID):
		_fail("limited_used should survive bench -> board deploy")
		return false
	var entry: Dictionary = _find_entry(
		_main._skill_entries.piece_skill_entries(unit), CONFUSION_ID
	)
	if entry.is_empty() or str(entry.get("detail", "")) != "限定技已用":
		_fail("deployed limited-used xiaoxue should show 限定技已用: %s" % str(entry))
		return false
	return true


func _check_misdirect_attack_order() -> bool:
	_begin_recording()
	_state.set_meta("mis_target_rng", BattleRNGScript.new(_find_seed(0.5, true)))
	var before: int = _state.misdirect_events.size()
	var result: Dictionary = _flow.attack_unit(X_ATK_ID, E_CHOSEN_ID)
	if not bool(result.get("ok", false)) or not bool(result.get("misdirected", false)):
		_fail("misdirect attack should trigger: %s" % str(result))
		return false
	if _state.misdirect_events.size() != before + 1:
		_fail("expected one new misdirect_attack event")
		return false
	var event: Dictionary = _state.misdirect_events[before]
	var actual_id := str(event.get("actual_target_id", ""))
	if actual_id == E_CHOSEN_ID or actual_id == "":
		_fail("misdirect actual target must differ from chosen: %s" % str(event))
		return false
	if str(event.get("chosen_target_id", "")) != E_CHOSEN_ID:
		_fail("misdirect event chosen_target_id mismatch: %s" % str(event))
		return false
	if str(result.get("target_id", "")) != actual_id:
		_fail("result target_id should be the actual target")
		return false
	# 误打准星必须在本次攻击之前入队；实际目标可能带反击（如保安）而追加 counterattack，属合法后续。
	var kinds: Array = _recording.kinds()
	if kinds.size() < 2 or str(kinds[0]) != "misdirect" or str(kinds[1]) != "attack":
		_fail("misdirect crosshair must enqueue before attack, got %s" % str(kinds))
		return false
	if absf(float(_recording.entries[0].get("estimate", 0.0)) - 0.9) > 0.001:
		_fail("misdirect estimate should be 0.9s")
		return false
	var queued_after_attack: int = _recording.entries.size()
	# 攻击表现按实际目标锁定/瞄准（hold 实际目标，而非原选定目标）。
	if _board._held_units.has(E_CHOSEN_ID):
		_fail("attack presentation must not hold the chosen target for a misdirected attack (actual=%s held=%s kinds=%s counter=%s)" % [
			actual_id, str(_board._held_units.keys()), str(_recording.kinds()), str(_state.counterattack_events)
		])
		return false
	if not _board._held_units.has(actual_id):
		_fail("attack presentation should hold the actual target %s (held=%s)" % [
			actual_id, str(_board._held_units.keys())
		])
		return false
	# 幂等：再次 check / check_xiaoxue_before_events 不重复入队。
	_main.check_xiaoxue_before_events(_state)
	_visuals.check_xiaoxue(_state)
	if _recording.entries.size() != queued_after_attack:
		_fail("repeated xiaoxue checks must be idempotent, got %s" % str(_recording.kinds()))
		return false
	# 准星 FX 可播放并挂到棋盘特效层。
	var duration: float = (_recording.entries[0]["play"] as Callable).call()
	if duration <= 0.0 or _find_fx_child("MisdirectCrosshairFX") == null:
		_fail("misdirect crosshair FX did not play on the board")
		return false
	_board.clear_unit_holds()
	_board.clear_attack_fx()
	await process_frame
	return true


func _check_confusion_redirect_attack() -> bool:
	_begin_recording()
	_state.set_meta("mis_target_rng", BattleRNGScript.new(_find_seed(0.5, true)))
	_state.set_meta("dodge_rng", BattleRNGScript.new(_find_seed(0.30, false)))
	var ev_before: int = _state.confusion_events.size()
	var dodge_before: int = _state.dodge_events.size()
	var result: Dictionary = _flow.attack_unit(E_ATK_ID, P_CHOSEN_ID)
	if not bool(result.get("ok", false)):
		_fail("enemy attack failed: %s" % str(result))
		return false
	if _state.confusion_events.size() != ev_before + 1:
		_fail("expected one new confusion_redirect event")
		return false
	var event: Dictionary = _state.confusion_events[ev_before]
	if str(event.get("type", "")) != "confusion_redirect" \
		or str(event.get("action", "")) != "attack" \
		or str(event.get("chosen_target_id", "")) != P_CHOSEN_ID:
		_fail("unexpected confusion_redirect event: %s" % str(event))
		return false
	var actual_id := str(event.get("actual_target_id", ""))
	if actual_id == P_CHOSEN_ID or actual_id == "":
		_fail("confusion actual target must differ from chosen: %s" % str(event))
		return false
	if str(result.get("target_id", "")) != actual_id:
		_fail("result target_id should match redirect actual target")
		return false
	if _state.dodge_events.size() != dodge_before:
		_fail("non-trigger dodge seed should not dodge the redirected attack")
		return false
	if _recording.kinds() != ["confusion_redirect", "attack"]:
		_fail("redirect crosshair must enqueue before the redirected attack, got %s" % str(_recording.kinds()))
		return false
	if absf(float(_recording.entries[0].get("estimate", 0.0)) - 0.6) > 0.001:
		_fail("redirect estimate should be 0.6s")
		return false
	if not _board._held_units.has(actual_id) or _board._held_units.has(P_CHOSEN_ID):
		_fail("redirected attack should hold/aim the actual target %s" % actual_id)
		return false
	_main.check_xiaoxue_before_events(_state)
	if _recording.kinds() != ["confusion_redirect", "attack"]:
		_fail("redirect check should be idempotent")
		return false
	var duration: float = (_recording.entries[0]["play"] as Callable).call()
	if duration <= 0.0 or _find_fx_child("ConfusionRedirectFX") == null:
		_fail("confusion redirect FX did not play on the board")
		return false
	_board.clear_unit_holds()
	_board.clear_attack_fx()
	await process_frame
	return true


func _check_dodge_attack() -> bool:
	_begin_recording()
	_state.set_meta("mis_target_rng", BattleRNGScript.new(_find_seed(0.5, false)))
	_state.set_meta("dodge_rng", BattleRNGScript.new(_find_seed(0.30, true)))
	var x2 = _state.find_unit(X2_ID)
	var hp_before := int(x2.hp)
	var ev_before: int = _state.confusion_events.size()
	var dodge_before: int = _state.dodge_events.size()
	var result: Dictionary = _flow.attack_unit(E_ATK2_ID, X2_ID)
	if not bool(result.get("ok", false)):
		_fail("dodge attack failed: %s" % str(result))
		return false
	if not bool(result.get("dodged", false)) or int(result.get("damage", -1)) != 0:
		_fail("dodge should negate all damage: %s" % str(result))
		return false
	if _state.confusion_events.size() != ev_before:
		_fail("non-trigger mis_target seed should not redirect the dodge attack")
		return false
	if int(x2.hp) != hp_before:
		_fail("dodged target HP must not change (%d -> %d)" % [hp_before, int(x2.hp)])
		return false
	if _state.dodge_events.size() != dodge_before + 1:
		_fail("expected one new dodge event")
		return false
	var event: Dictionary = _state.dodge_events[dodge_before]
	if str(event.get("type", "")) != "dodge" or str(event.get("unit_id", "")) != X2_ID \
		or str(event.get("source_id", "")) != E_ATK2_ID \
		or str(event.get("source_kind", "")) != "attack":
		_fail("unexpected dodge event: %s" % str(event))
		return false
	if _recording.kinds() != ["attack", "dodge"]:
		_fail("dodge float should enqueue after the attack, got %s" % str(_recording.kinds()))
		return false
	if absf(float(_recording.entries[1].get("estimate", 0.0)) - 0.5) > 0.001:
		_fail("dodge estimate should be 0.5s")
		return false
	_main.check_xiaoxue_before_events(_state)
	if _recording.kinds() != ["attack", "dodge"]:
		_fail("dodge check should be idempotent")
		return false
	var duration: float = (_recording.entries[1]["play"] as Callable).call()
	if duration <= 0.0 or _find_fx_child("DodgeFX") == null:
		_fail("dodge FX did not play on the board")
		return false
	_board.clear_unit_holds()
	_board.clear_attack_fx()
	await process_frame
	return true


func _check_confusion_expired_on_enemy_turn_end() -> bool:
	var view = _visuals._xiaoxue_visuals._confusion_presentation.status_view()
	if view == null or not view.has_mark("enemy"):
		_fail("enemy hero 迷 mark should still show during the enemy turn (turns=%d view=%s sides=%s hero_eff=%s)" % [
			TargetConfusionRulesScript.confusion_turns(_state, "enemy"),
			str(view != null), str(view.marked_sides() if view != null else []),
			str(_state.get_hero("enemy").timed_effects),
		])
		return false
	_begin_recording()
	var before: int = _state.confusion_events.size()
	_flow.director.end_turn()
	await process_frame
	if str(_state.active_side) != "player":
		_fail("turn should return to player after enemy end")
		return false
	if _state.confusion_events.size() != before + 1 \
		or str(_state.confusion_events[before].get("type", "")) != "confusion_expired":
		_fail("enemy turn end should append confusion_expired: %s" % str(_state.confusion_events))
		return false
	if TargetConfusionRulesScript.confusion_turns(_state, "enemy") != 0:
		_fail("confusion_turns should be 0 after the enemy's full turn ends")
		return false
	if view.has_mark("enemy"):
		_fail("迷 mark should clear after expiry")
		return false
	if not _recording.kinds().has("confusion_expired"):
		_fail("confusion_expired should enqueue a 0.3s fade, got %s" % str(_recording.kinds()))
		return false
	for entry in _recording.entries:
		if str(entry.get("kind", "")) == "confusion_expired" \
			and absf(float(entry.get("estimate", 0.0)) - 0.3) > 0.001:
			_fail("confusion_expired estimate should be 0.3s")
			return false
	return true


func _check_flip_and_reset() -> bool:
	# 180°：表现使用 board 提供的屏幕坐标（翻转后格心/单位中心自动换位），不旋转文字/贴图。
	_recording.entries.clear()
	_board.set_board_flip(true)
	await process_frame
	await process_frame
	var flipped_unit_center: Vector2 = _board.unit_global_center(X2_ID)
	var flipped_cell_center: Vector2 = _board.cell_global_center(X2_CELL)
	if flipped_unit_center == Vector2.ZERO or flipped_cell_center == Vector2.ZERO:
		_fail("flipped board should still resolve cell/unit centers")
		return false
	_state.dodge_events.append({
		"type": "dodge", "unit_id": X2_ID, "source_id": "",
		"source_kind": "attack", "cell": X2_CELL,
	})
	_visuals.check_xiaoxue(_state)
	if _recording.kinds() != ["dodge"]:
		_fail("flipped board synthetic dodge should enqueue once, got %s" % str(_recording.kinds()))
		return false
	(_recording.entries[0]["play"] as Callable).call()
	var fx = _find_fx_child("DodgeFX")
	if fx == null:
		_fail("dodge FX should be added on the flipped board")
		return false
	var expected_center: Vector2 = fx.get_global_transform().affine_inverse() * flipped_unit_center
	if fx._center.distance_to(expected_center) > 0.5:
		_fail("dodge FX should use the flipped unit center: %s vs %s" % [str(fx._center), str(expected_center)])
		return false
	_board.clear_attack_fx()
	_board.set_board_flip(false)
	await process_frame
	await process_frame
	# reset：清空三个控制器游标与持续标记，并恢复真实队列。
	_visuals.reset()
	_restore_real_queue()
	var xue_ctl = _visuals._xiaoxue_visuals
	for p in [xue_ctl._misdirect_presentation, xue_ctl._dodge_presentation,
			xue_ctl._confusion_presentation]:
		if p == null or int(p._consumed) != 0:
			_fail("reset should clear xiaoxue presentation cursors")
			return false
	var view = xue_ctl._confusion_presentation.status_view()
	if view != null and not view.marked_sides().is_empty():
		_fail("reset should clear confusion marks")
		return false
	_main.check_xiaoxue_before_events(null)
	return true


func _find_fx_child(node_name: String):
	if not is_instance_valid(_board._fx_layer):
		return null
	for child in _board._fx_layer.get_children():
		if is_instance_valid(child) and child.name == node_name:
			return child
	return null


func _fail(message: String) -> void:
	push_error("main xiaoxue check FAIL: " + message)
	print("main xiaoxue check FAIL: " + message)
	quit(1)
