extends SceneTree

## Headless check: 哲宇·炎之男（zhe_yu）+ 三分球普攻 + 通用冻结 Q13 B 主场景接线。
## 纯表现层接入（format 37 公开事件驱动；无新命令 / 无新同步 signal / 无隐藏信息；
## 客机按公开事件回放，不本地掷命中 / 不预测 / 不回滚，180° 只翻格位）。
## 覆盖：
## - basketball 矢量徽记真实 Control._draw 探针；无外部 4 图，缺图提醒含 zhe_yu（13 枚）；
## - 3★ 技能栏两条被动 + 3 金免费主动「炎之三分」（描述含「本回合的下一次普攻」）；
## - 三分命中 / 打铁公开事件驱动篮球 FX 入队、打铁跳过普通弹道、队列串行与输入锁；
## - 冻结 Q13 B：霜框 + 小「冻」印、技能栏全行灰置「已 被 冰 封」、绿框禁用、与定身黄框并存；
## - 180° 只翻格位，不旋转棋子贴图 / 文字。
## 用法：godot --headless --path . -s tests/integration/main_zheyu_check.gd

const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const StarRulesScript := preload("res://core/rules/star_rules.gd")
const Emblems := preload("res://scripts/art/piece_emblems.gd")
const PieceArt := preload("res://scripts/art/piece_art.gd")
const PieceArtAssets := preload("res://scripts/art/piece_art_assets.gd")
const ThreePointFx := preload("res://scripts/board/three_point_fx.gd")
const FreezeFx := preload("res://scripts/board/freeze_fx.gd")
const ThreePointEventsScript := preload("res://core/rules/three_point_events_rules.gd")
const FreezeRulesScript := preload("res://core/rules/freeze_rules.gd")
const ThreePointRulesScript := preload("res://core/rules/three_point_rules.gd")
const Helper := preload("res://scripts/ui/zheyu_skill_helper.gd")

const SCREEN := Vector2(1600, 1000)
const ZHE_ID := "p_zheyu_1"
const TARGET_ID := "e_target_1"
const ZHE_CELL := Vector2i(3, 6)
const TARGET_CELL := Vector2i(3, 3)

var _main = null
var _flow = null
var _board = null
var _state = null
var _config = null


class BasketballDrawProbe extends Control:
	var zhe_yu: Dictionary = {}
	var faction_color := Color("#3f493f")
	var draws := 0

	func _draw() -> void:
		var pal: Dictionary = PieceArt.palette(zhe_yu, faction_color)
		Emblems.draw(self, Vector2(60, 60), 48.0, "basketball", pal)
		PieceArt.draw_board_token(
			self, Rect2(140, 8, 100, 100), zhe_yu, faction_color,
			{"star": 3, "keywords": {}}
		)
		draws += 1


## 真实 _draw 探针：跑生产 three_point_fx._draw（统一篮架 + 空心入网 / 打铁「打 铁」），
## 再由 _miss_seal_plan 单一权威断言文案、位置、纸白描边与加倍停留透明度。
class MissSealDrawProbe extends ThreePointFx:
	var draws := 0

	func _draw() -> void:
		draws += 1
		super._draw()


class HoopDrawProbe extends ThreePointFx:
	var draws := 0
	var impact_calls := 0

	func _draw() -> void:
		draws += 1
		super._draw()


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
	if not await _check_basketball_emblem_real_draw(host):
		return
	if not await _check_units_skill_menu_and_active():
		return
	if not await _check_three_point_shot_and_miss():
		return
	if not await _check_freeze_visuals_and_gates():
		return
	if not await _check_flip_and_queue_serial():
		return
	print("main zhe yu check: OK")
	quit(0)


# --- setup helpers ----------------------------------------------------------

func _add_unit(side: String, unit_id: String, piece_id: String, cell: Vector2i, star := 1):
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


func _right_click(position: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = true
	event.position = position
	event.global_position = position
	_main._input(event)


func _row_index_by_name(skill_name: String) -> int:
	if not is_instance_valid(_main._skill_menu):
		return -1
	for i in _main._skill_menu._rows.size():
		if str(_main._skill_menu._rows[i].skill_name) == skill_name:
			return i
	return -1


func _fx_count(fx_script) -> int:
	if not is_instance_valid(_board._fx_layer):
		return -1
	var count := 0
	for child in _board._fx_layer.get_children():
		if child.get_script() == fx_script:
			count += 1
	return count


func _live_three_point_fx():
	if not is_instance_valid(_board._fx_layer):
		return null
	for child in _board._fx_layer.get_children():
		if child.get_script() == ThreePointFx:
			return child
	return null


func _shot_event(hit: bool) -> Dictionary:
	return {
		"type": "three_point_shot", "caster_id": ZHE_ID, "target_id": TARGET_ID,
		"cell": {"col": ZHE_CELL.x, "row": ZHE_CELL.y},
		"target_cell": {"col": TARGET_CELL.x, "row": TARGET_CELL.y},
		"hit": hit, "chance": 90.0 if hit else 40.0, "roll": 10.0 if hit else 95.0,
		"multiplier": 3.0 if hit else 1.0, "buffed": hit, "chase": false,
		"damage": 12 if hit else 0, "hp_lost": 8 if hit else 0,
		"target_hp": 8 if hit else 16, "dodged": false, "immune": false,
		"frozen_turns": 2 if hit else 0,
	}


# --- checks -----------------------------------------------------------------

func _check_basketball_emblem_real_draw(host) -> bool:
	var piece: Dictionary = _config.get_piece("zhe_yu")
	if piece.is_empty() or Emblems.motif_for(piece) != "basketball":
		_fail("zhe_yu data should resolve to basketball motif")
		return false
	PieceArtAssets.clear_cache()
	if PieceArtAssets.missing_slots(piece) != ["head", "shop_bg", "token", "full"]:
		_fail("zhe_yu should fall back all four slots to vector")
		return false
	var report := PieceArtAssets.missing_report({"zhe_yu": piece})
	if report.size() != 1 or str(report[0]["id"]) != "zhe_yu":
		_fail("missing-art report should include zhe_yu")
		return false
	var probe := BasketballDrawProbe.new()
	probe.zhe_yu = piece
	probe.position = Vector2(8, 8)
	probe.size = Vector2(280, 140)
	probe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.add_child(probe)
	probe.queue_redraw()
	await process_frame
	await process_frame
	var draws := probe.draws
	host.remove_child(probe)
	probe.queue_free()
	if draws < 1:
		_fail("basketball emblem real _draw probe did not run")
		return false
	return true


func _check_units_skill_menu_and_active() -> bool:
	var zhe = _add_unit("player", ZHE_ID, "zhe_yu", ZHE_CELL, 3)
	var target = _add_unit("enemy", TARGET_ID, "pang_zi", TARGET_CELL, 1)
	if zhe == null or target == null:
		return false
	_main._sync_all()
	await process_frame
	var view = _board.unit_view(ZHE_ID)
	if not is_instance_valid(view) or str(view.piece.get("visual", {}).get("motif", "")) != "basketball":
		_fail("board zhe_yu view should carry the basketball motif")
		return false
	if PieceArtAssets.token_texture(view.piece) != null:
		_fail("zhe_yu should use vector token without external art")
		return false
	_right_click(_board.cell_global_rect(ZHE_CELL).get_center())
	await process_frame
	if not _main._skill_menu.is_showing():
		_fail("right-clicking zhe_yu should open its skill menu")
		return false
	var names: Array = []
	for row in _main._skill_menu._rows:
		names.append(str(row.skill_name))
	if names != ["三分出手", "落后追分", "炎之三分"]:
		_fail("3★ skill menu rows mismatch: %s" % str(names))
		return false
	var active_idx := _row_index_by_name("炎之三分")
	var active_row = _main._skill_menu._rows[active_idx]
	var active_entry: Dictionary = _main._skill_entries.entry_by_id("zheyu_yanzhisanfen")
	if int(_main._skill_menu.skill_cost_at(active_idx)) != 3 \
		or not str(active_row.detail).contains("需英雄") \
		or str(active_row.detail).contains("未接入") \
		or not str(active_entry.get("desc", "")).contains("本回合的下一次普攻"):
		_fail("3★ active row malformed: %s" % str(active_row.detail))
		return false
	# 己方英雄 ≤15 → 3★ 主动可放；扣 3 金、挂 next_shot_buff、写 cast 公开事件。
	_state.get_hero("player").hp = 12
	var gold_before := int(_state.get_player("player").gold)
	_main._sync_all()
	await process_frame
	active_entry = _main._skill_entries.entry_by_id("zheyu_yanzhisanfen")
	if not bool(active_entry.get("available", false)):
		_fail("3★ active should be enabled when own hero hp <= 15")
		return false
	_main._skill_menu.press_skill(active_idx)
	# press_skill 经 0.20s 按压反馈后才发 skill_chosen，等足够帧数让真实点击链路完成。
	for i in 24:
		await process_frame
	_main._sync_all()
	if int(_state.get_player("player").gold) != gold_before - 3 \
		or not ThreePointRulesScript.next_shot_buff(zhe):
		_fail("3★ active cast should cost 3 gold and arm next_shot_buff")
		return false
	if int(ThreePointEventsScript.recorded_seq(_state)) < 1:
		_fail("cast should be recorded in public three_point_events")
		return false
	await _drain_queue()
	return true


func _check_three_point_shot_and_miss() -> bool:
	var before_fx := _fx_count(ThreePointFx)
	var hit_event := _shot_event(true)
	ThreePointEventsScript.record_events(_state, [hit_event])
	_main._sync_all()
	await process_frame
	if _fx_count(ThreePointFx) <= before_fx:
		_fail("hit shot event should enqueue unified hoop swish FX")
		return false
	var hit_fx = _live_three_point_fx()
	if hit_fx == null or absf(float(hit_fx.duration()) - ThreePointFx.DURATION) > 0.01:
		_fail("swish FX duration should be 1.50s")
		return false
	if float(_main._combat_visuals._queue.remaining_estimate()) < ThreePointFx.DURATION - 0.01:
		_fail("input lock must cover the entire swish timeline")
		return false
	var hit_entry: Dictionary = _main._combat_visuals._three_point_presentation.consume_shot(ZHE_ID, TARGET_ID)
	if hit_entry.is_empty() or not bool(hit_entry.get("hit", false)):
		_fail("hit shot should be consumed to suppress normal red projectile")
		return false
	# 入网帧统一出受击红闪 / 伤害数字 / HP 解锁，不另播普通远程红弹（G7）。
	var waited := 0
	while is_instance_valid(hit_fx) and float(hit_fx._time) < ThreePointFx.NET_ENTRY + 0.03 and waited < 90:
		await process_frame
		waited += 1
	var damage_numbers := 0
	var projectiles := 0
	for child in _board._fx_layer.get_children():
		if child.name == "DamageNumber":
			damage_numbers += 1
		elif child.name == "AttackProjectile":
			projectiles += 1
	if damage_numbers < 1 or projectiles != 0:
		_fail("net entry should spawn damage number without normal red projectile: %d/%d" % [damage_numbers, projectiles])
		return false
	if not await _check_swish_real_draw(int(hit_fx._bounce_seed), hit_event):
		return false
	await _drain_queue()
	var miss_event := _shot_event(false)
	ThreePointEventsScript.record_events(_state, [miss_event])
	_main._sync_all()
	await process_frame
	if _fx_count(ThreePointFx) <= before_fx:
		_fail("miss shot event should enqueue rim-bounce FX on same hoop")
		return false
	var miss_fx = _live_three_point_fx()
	if miss_fx == null or int(miss_fx._bounce_seed) != ThreePointFx.bounce_seed(miss_event):
		_fail("miss FX should derive deterministic bounce seed from public event")
		return false
	if absf(float(miss_fx.duration()) - ThreePointFx.MISS_DURATION) > 0.01:
		_fail("miss FX duration should cover doubled 打 铁 seal dwell")
		return false
	if float(_main._combat_visuals._queue.remaining_estimate()) < ThreePointFx.MISS_DURATION - 0.01:
		_fail("input lock must cover the entire doubled 打 铁 seal dwell")
		return false
	if ThreePointFx.MISS_SEAL_TEXT != "打 铁":
		_fail("miss seal should read 打 铁")
		return false
	var from_center: Vector2 = _board.cell_global_center(ZHE_CELL)
	var to_center: Vector2 = _board.cell_global_center(TARGET_CELL)
	var bounce_dir := ThreePointFx.bounce_direction(from_center, to_center, int(miss_fx._bounce_seed))
	var incoming: Vector2 = (to_center - from_center).normalized()
	if bounce_dir.y >= -0.35:
		_fail("miss bounce should kick upward after rim contact")
		return false
	if absf(incoming.x) > 0.2 and bounce_dir.x * incoming.x >= 0.0:
		_fail("miss bounce should reverse incoming horizontal direction")
		return false
	var miss_entry: Dictionary = _main._combat_visuals._three_point_presentation.consume_shot(ZHE_ID, TARGET_ID)
	if miss_entry.is_empty() or bool(miss_entry.get("hit", false)):
		_fail("miss shot should suppress normal attack projectile")
		return false
	if not await _check_miss_seal_real_draw(int(miss_fx._bounce_seed)):
		return false
	await _drain_queue()
	return true


func _check_swish_real_draw(seed: int, hit_event: Dictionary) -> bool:
	var probe := HoopDrawProbe.new()
	_board._fx_layer.add_child(probe)
	var to_global: Vector2 = _board.cell_global_center(TARGET_CELL)
	probe.play(_board, _board.cell_global_center(ZHE_CELL), to_global, 72.0, true, seed,
		func() -> void: probe.impact_calls += 1)
	probe.set_process(false)
	for t in [0.10, ThreePointFx.NET_ENTRY, ThreePointFx.NET_EXIT,
			ThreePointFx.RIPPLE_END, ThreePointFx.BALL_OUT_END, 1.40]:
		probe._time = t
		probe._process(0.0)
		await process_frame
	var drawn := probe.draws >= 6
	var upright := is_equal_approx(probe.rotation, 0.0)
	_board._fx_layer.remove_child(probe)
	probe.queue_free()
	if not drawn or not upright or probe.impact_calls != 1:
		_fail("swish real _draw should cover six phases upright with one net-entry impact")
		return false
	if int(hit_event.get("damage", 0)) <= 0:
		_fail("swish check fixture should carry hit damage")
		return false
	return true


func _check_miss_seal_real_draw(seed: int) -> bool:
	var probe := MissSealDrawProbe.new()
	_board._fx_layer.add_child(probe)
	probe.play(_board, _board.cell_global_center(ZHE_CELL),
		_board.cell_global_center(TARGET_CELL), 72.0, false, seed)
	probe.set_process(false)
	# 原 0.72s 弹飞结束之后（35%）与更晚的 80% 停留帧仍应画出「打 铁」，且透明度逐步衰减。
	probe._time = ThreePointFx.NET_ENTRY + ThreePointFx.MISS_SEAL_DURATION * 0.35
	probe.queue_redraw()
	await process_frame
	await process_frame
	var base_progress := (probe._time - ThreePointFx.NET_ENTRY) / ThreePointFx.MISS_SEAL_DURATION
	var base_plan := probe._miss_seal_plan(base_progress)
	probe._time = ThreePointFx.NET_ENTRY + ThreePointFx.MISS_SEAL_DURATION * 0.8
	probe.queue_redraw()
	await process_frame
	await process_frame
	var late_plan := probe._miss_seal_plan(0.8)
	var upright := is_equal_approx(probe.rotation, 0.0)
	var drawn := probe.draws >= 2
	_board._fx_layer.remove_child(probe)
	probe.queue_free()
	if not drawn or str(base_plan["text"]) != "打 铁" or str(late_plan["text"]) != "打 铁":
		_fail("real _draw should render 打 铁 past original 0.72s end")
		return false
	if float(base_plan["alpha"]) <= 0.05 or float(late_plan["alpha"]) >= float(base_plan["alpha"]) - 0.05:
		_fail("打 铁 seal should stay visible with doubled dwell and fade out")
		return false
	var outline: Color = base_plan["outline_color"]
	var rect: Rect2 = base_plan["rect"]
	var seal_center_x := rect.get_center().x
	if not upright or absf(seal_center_x - probe._to.x) > 1.0:
		_fail("打 铁 seal must stay upright and centered on target cell")
		return false
	if int(base_plan["outline_size"]) < 2 or outline.a <= float(base_plan["alpha"]) \
		or absf(outline.r - 0.9686) > 0.02 or absf(outline.g - 0.9569) > 0.02:
		_fail("打 铁 seal should carry a crisper paper-white outline")
		return false
	var cell := 72.0
	if rect.position.y + rect.size.y >= probe._to.y - cell * 0.46 \
		or rect.position.y < 0.0 or rect.position.x < 0.0 \
		or rect.position.x + rect.size.x > probe.size.x:
		_fail("打 铁 seal should sit above target token inside the visible board")
		return false
	for sign in [-1.0, 1.0]:
		var badge_number := Rect2(probe._to.x + sign * cell * 0.392 - cell * 0.07,
			probe._to.y - cell + cell * 0.392 - cell * 0.07, cell * 0.14, cell * 0.14)
		if rect.intersects(badge_number):
			_fail("打 铁 seal should avoid neighbor HP/ATK badge digits")
			return false
	return true


func _check_freeze_visuals_and_gates() -> bool:
	var zhe = _state.find_unit(ZHE_ID)
	var event := FreezeRulesScript.apply(_state, zhe, 2, "three_point_kill", ZHE_ID)
	if event.is_empty() or FreezeRulesScript.frozen_turns(zhe) != 2:
		_fail("freeze apply should set two turns and public event")
		return false
	var fx_before := _fx_count(FreezeFx)
	_main._sync_all()
	await process_frame
	var view = _board.unit_view(ZHE_ID)
	if not is_instance_valid(view) or not view.frozen or int(view.frozen_turns) != 2:
		_fail("frozen unit view should show ice-blue frost frame")
		return false
	if _fx_count(FreezeFx) <= fx_before:
		_fail("freeze_applied should enqueue ice-shard FX")
		return false
	# 绿框 / 可行动高亮不得点亮冻结单位（Q13 B）。
	_board.set_actionable_units([ZHE_ID], [ZHE_ID])
	if view.active or view.highlighted:
		_fail("frozen unit must not be marked active or highlighted")
		return false
	# 技能栏所有行灰置「已 被 冰 封」（先等冰封 FX 出队，表现期间不允许开菜单）。
	await _drain_queue()
	_right_click(_board.cell_global_rect(ZHE_CELL).get_center())
	await process_frame
	if not _main._skill_menu.is_showing():
		_fail("frozen unit skill menu should still open (for disabled rows)")
		return false
	for row in _main._skill_menu._rows:
		if str(row.detail) != Helper.FROZEN_DETAIL or not row.dimmed:
			_fail("frozen skill row not dimmed with 已 被 冰 封: %s" % str(row.detail))
			return false
	_main._close_skill_menu(false)
	# 与定身黄框并存：两者绘制路径均保持。
	view.set_immobilized(true)
	if view.immobilize_draw_plan() != ["base", "frame", "keywords", "foreground"]:
		_fail("freeze + immobilize draw plan should keep both frame layers")
		return false
	await _drain_queue()
	return true


func _check_flip_and_queue_serial() -> bool:
	var view = _board.unit_view(ZHE_ID)
	var before_enemy := bool(view.enemy)
	_board.set_view_side("enemy")
	await process_frame
	if view.scale != Vector2.ONE or not is_equal_approx(view.rotation, 0.0):
		_fail("180° flip must not rotate token artwork or text")
		return false
	if before_enemy or not bool(view.enemy) or str(_board._units.view_side) != "enemy":
		_fail("180° flip should switch display side without rotating the token")
		return false
	_board.set_view_side("player")
	await process_frame
	if bool(view.enemy) != before_enemy:
		_fail("restoring view side should restore border flag")
		return false
	# 队列串行：两条公开事件连续到达时只播一条，输入锁保持到全部播完。
	var before_fx := _fx_count(ThreePointFx)
	ThreePointEventsScript.record_events(_state, [_shot_event(true), _shot_event(false)])
	_main._sync_all()
	if not _main._combat_visuals.is_busy() or not _board.is_locked():
		_fail("presentation queue should lock board input while busy")
		return false
	if _fx_count(ThreePointFx) != before_fx + 1:
		_fail("queue must play exactly one basketball FX at a time")
		return false
	await _drain_queue()
	if _main._combat_visuals.is_busy() or _board.is_locked():
		_fail("queue should release input lock after draining")
		return false
	return true


func _drain_queue() -> void:
	for i in 300:
		if not _main._combat_visuals.is_busy():
			return
		await process_frame


func _fail(message: String) -> void:
	printerr("main_zheyu_check FAIL: " + message)
	quit(1)
