extends SceneTree

## Headless check: 贝宁（beining）/ 犀玉（xiyu）主场景接线
## （纯表现层 + 既有 use_ability / end_turn 流程；快照 format 34 新增公开顶层
## `summon_seq` / `summon_events[]`（8 字段）与 `pending_merge_queue[]`；
## 无新命令（复用 `use_ability` 空 target）/ 无新 signal / 无隐藏信息；客机不本地执行规则）。
## 覆盖：
## - shell / rhino_jade 矢量徽记：无外部 4 图（缺图回退矢量），真实 Control._draw 探针直接
##   调用 Emblems.draw + PieceArt.draw_board_token；
## - 技能栏：贝宁「唤犀」按星级价签主动行（1★ 3 / 2★ 2 / 3★ 1 金；可用 / 已行动 / 右侧格不可用 /
##   不在友方区域 / 金币不足 / 棋盘上限已满），犀玉「玉润」不可点击被动行（无价签、无「未接入」、
##   短标「被动 · 回合结束」）；
## - 介绍框：贝宁 / 犀玉悬停 skill_title = 唤犀 / 玉润 + 描述非空、无 passive_line 重复；
## - 经 UI 点击「唤犀」：1★ 扣 3 金（2★ 2 / 3★ 1 金按星级扣费）+ 消耗行动 + 在紧邻右侧格召唤 1★ 犀玉
##   （entered/summoned + 沙漏），`summon_seq/events` 公开事件 + 入队 kind="summon" / estimate 0.4 +
##   idempotent + FX 可播放；另验证 2★/3★ 技能栏价签 2 / 1 金与按星级扣费；
## - 失败态（右侧格被占 / 不在友方区域 / 金币不足 / 棋盘上限已满）不扣金不耗行动并弹 toast；
## - 3 只犀玉召唤触发三合（备战席有空 → 2★ 在备战席；出售得 1 金）；
## - 三合 pending 队列：head + pending_merge_queue 排队；放置 head 后自动显示下一个 pending；
## - 180° 翻转：召唤 FX 用 board.cell_global_center 的翻转后屏幕坐标；
## - 回合结束「玉润」：相邻友方普通棋子 max_hp/hp +1、永久累加（两只叠加）、英雄 / 敌方 / 远处不加；
##   棋盘视图 HP 刷新并触发绿字基准与增益反馈（_buff_time）；
## - reset 清空 summon_presentation 游标。
## 用法：godot --headless --path . -s tests/integration/main_beining_xiyu_check.gd

const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const Emblems := preload("res://scripts/art/piece_emblems.gd")
const PieceArt := preload("res://scripts/art/piece_art.gd")
const PieceArtAssets := preload("res://scripts/art/piece_art_assets.gd")
const SummonHelper := preload("res://scripts/ui/summon_unit_skill_helper.gd")
const HpAuraHelper := preload("res://scripts/ui/hp_aura_skill_helper.gd")
const SummonFx := preload("res://scripts/board/summon_fx.gd")

const SCREEN := Vector2(1600, 1000)
const BEINING_ABILITY := "beining_huanxi"
const XIYU_ABILITY := "xiyu_yurun"

const BN_A := "p_bn_a"
const BN_B := "p_bn_b"
const BN_C := "p_bn_c"
const BN_CAP := "p_bn_cap"
const BN_FLIP := "p_bn_flip"
const X1_ID := "p_xiyu_1"
const X2_ID := "p_xiyu_2"
const X3_ID := "p_xiyu_3"
const ALLY_ID := "p_ally"
const ALLY_DIAG_ID := "p_ally_diag"
const FAR_ID := "p_far"
const ENEMY_NEAR_ID := "e_near"
const BLOCKER_ID := "p_blocker"
const BN_BLOCKED := "p_bn_blocked"
const BN_OUT := "p_bn_out"

var _main = null
var _flow = null
var _board = null
var _state = null
var _config = null
var _visuals = null
var _recording = null
var _real_queue = null


class EmblemDrawProbe extends Control:
	var beining: Dictionary = {}
	var xiyu: Dictionary = {}
	var faction_color := Color("#3f493f")
	var draws := 0
	var finished := false

	func _draw() -> void:
		var emblems = load("res://scripts/art/piece_emblems.gd")
		var piece_art = load("res://scripts/art/piece_art.gd")
		var pal_bn: Dictionary = piece_art.palette(beining, faction_color)
		var pal_xy: Dictionary = piece_art.palette(xiyu, faction_color)
		emblems.draw(self, Vector2(50, 50), 40.0, "shell", pal_bn)
		emblems.draw(self, Vector2(150, 50), 40.0, "rhino_jade", pal_xy)
		piece_art.draw_board_token(
			self, Rect2(210, 6, 88, 88), beining, faction_color,
			{"star": 1, "keywords": {}}
		)
		piece_art.draw_board_token(
			self, Rect2(306, 6, 88, 88), xiyu, faction_color,
			{"star": 1, "keywords": {}}
		)
		draws += 1
		finished = true


class RecordingQueue extends RefCounted:
	var entries: Array = []

	func enqueue(kind: String, play: Callable, estimate := 1.0) -> void:
		entries.append({"kind": kind, "play": play, "estimate": estimate})

	func entries_of(kind: String) -> Array:
		var out: Array = []
		for entry in entries:
			if str(entry.get("kind", "")) == kind:
				out.append(entry)
		return out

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
	_real_queue = _visuals._queue
	_recording = RecordingQueue.new()
	_visuals._queue = _recording

	if not await _check_art_and_helpers(host):
		return
	if not await _check_board_ui_and_entries():
		return
	if not await _check_cast_via_ui():
		return
	if not await _check_failed_casts():
		return
	if not await _check_star_scaled_gold_cost():
		return
	if not await _check_merge_three_xiyu():
		return
	if not await _check_pending_merge_queue():
		return
	if not await _check_flip_and_summon_fx():
		return
	if not await _check_hp_aura_turn_end():
		return
	if not _check_reset():
		return
	print("main beining xiyu check: OK")
	quit(0)


# --- setup helpers ----------------------------------------------------------

func _add_unit(side: String, unit_id: String, piece_id: String, cell: Vector2i, star := 1):
	var piece: Dictionary = _config.get_piece(piece_id)
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, piece_id, piece, side, cell, star)
	unit.entered_board_this_turn = false
	unit.summoned_this_turn = false
	unit.has_acted_this_turn = false
	unit.entry_seq = _state.next_entry_seq()
	if not _state.board.place(unit_id, cell):
		_fail("failed to place %s at %s" % [unit_id, str(cell)])
		return null
	_state.get_player(side).add_unit(unit)
	return unit


func _reset_board() -> void:
	for side in ["player", "enemy"]:
		var player = _state.get_player(side)
		player.ensure_bench()
		for unit_id in player.units.keys():
			var unit = player.units[unit_id]
			if unit == null or bool(unit.is_hero):
				continue
			if _state.board.unit_at(unit.pos) == str(unit_id):
				_state.board.remove_at(unit.pos)
			player.remove_unit(str(unit_id))
		for i in player.bench.size():
			player.set_bench_piece(i, "")
	_state.pending_merge = {}
	_state.pending_merge_queue.clear()
	_main._sync_all()
	await process_frame


func _find_entry(entries: Array, entry_id: String) -> Dictionary:
	for entry in entries:
		if typeof(entry) == TYPE_DICTIONARY and str(entry.get("id", "")) == entry_id:
			return entry
	return {}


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


func _hover_info(cell: Vector2i) -> Dictionary:
	_main._close_skill_menu(false)
	_main._sync_all()
	await process_frame
	_board._tiles[cell.y * 8 + cell.x].mouse_entered.emit()
	await process_frame
	var result: Dictionary = {}
	if _main._piece_info.is_showing():
		result = _main._piece_info.current_info().duplicate(true)
	_board._tiles[cell.y * 8 + cell.x].mouse_exited.emit()
	return result


func _find_fx_child(node_name: String):
	if not is_instance_valid(_board._fx_layer):
		return null
	for child in _board._fx_layer.get_children():
		if is_instance_valid(child) and child.name == node_name:
			return child
	return null


func _wait_until(predicate: Callable, timeout := 2.0) -> bool:
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < int(timeout * 1000.0):
		if bool(predicate.call()):
			return true
		await process_frame
	return bool(predicate.call())


func _begin_recording() -> void:
	_recording.entries.clear()
	_visuals._queue = _recording


# --- checks -----------------------------------------------------------------

func _check_art_and_helpers(host) -> bool:
	var beining: Dictionary = _config.get_piece("beining")
	var xiyu: Dictionary = _config.get_piece("xiyu")
	if beining.is_empty() or xiyu.is_empty():
		_fail("beining / xiyu data missing from ConfigDB")
		return false
	if Emblems.motif_for(beining) != "shell" or Emblems.motif_for(xiyu) != "rhino_jade":
		_fail("motifs should resolve to shell / rhino_jade")
		return false
	PieceArtAssets.clear_cache()
	for pair in [[beining, "beining"], [xiyu, "xiyu"]]:
		var piece: Dictionary = pair[0]
		var missing: Array = PieceArtAssets.missing_slots(piece)
		if missing != ["head", "shop_bg", "token", "full"]:
			_fail("%s should fall back to vector on all four slots, got %s" % [
				str(pair[1]), str(missing)
			])
			return false
		if PieceArtAssets.token_texture(piece) != null:
			_fail("%s token texture should be null (no external PNG)" % str(pair[1]))
			return false
	var probe := EmblemDrawProbe.new()
	probe.beining = beining
	probe.xiyu = xiyu
	probe.position = Vector2(8, 8)
	probe.size = Vector2(420, 110)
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
		_fail("shell / rhino_jade emblem real _draw probe did not run")
		return false
	var huanxi: Dictionary = _config.get_ability(BEINING_ABILITY)
	var yurun: Dictionary = _config.get_ability(XIYU_ABILITY)
	if not SummonHelper.is_summon_ability(huanxi) or not HpAuraHelper.is_hp_aura_passive(yurun):
		_fail("helpers must detect 唤犀 / 玉润 from effect data")
		return false
	if SummonHelper.description(huanxi).find("3 金") < 0 \
			or HpAuraHelper.description(yurun).find("生命上限") < 0:
		_fail("zh_CN descriptions should load for 唤犀 / 玉润")
		return false
	return true


func _check_board_ui_and_entries() -> bool:
	await _reset_board()
	_state.get_player("player").gold = 50
	var bn = _add_unit("player", BN_A, "beining", Vector2i(0, 6))
	var xy = _add_unit("player", X1_ID, "xiyu", Vector2i(1, 7))
	if bn == null or xy == null:
		return false
	_main._sync_all()
	await process_frame
	var bn_view = _board.unit_view(BN_A)
	var xy_view = _board.unit_view(X1_ID)
	if not is_instance_valid(bn_view) or not is_instance_valid(xy_view):
		_fail("board views missing for beining / xiyu")
		return false
	if str(bn_view.piece.get("visual", {}).get("motif", "")) != "shell" \
			or str(xy_view.piece.get("visual", {}).get("motif", "")) != "rhino_jade":
		_fail("board views should carry shell / rhino_jade motifs")
		return false
	if PieceArtAssets.token_texture(bn_view.piece) != null \
			or PieceArtAssets.token_texture(xy_view.piece) != null:
		_fail("beining / xiyu board tokens must use the vector fallback branch")
		return false
	# 技能栏条目。
	var bn_entries: Array = _main._skill_entries.piece_skill_entries(bn)
	var bn_entry := _find_entry(bn_entries, BEINING_ABILITY)
	if bn_entry.is_empty() or str(bn_entry.get("kind", "")) != "summon" \
			or int(bn_entry.get("cost", -1)) != 3 \
			or not bool(bn_entry.get("available", false)) \
			or str(bn_entry.get("detail", "x")) != "" \
			or str(bn_entry.get("name", "")) != "唤犀" \
			or str(bn_entry.get("desc", "")).contains("未接入"):
		_fail("唤犀 entry malformed: %s" % str(bn_entry))
		return false
	var xy_entries: Array = _main._skill_entries.piece_skill_entries(xy)
	if xy_entries.size() != 1:
		_fail("xiyu should expose only the passive row, got %s" % str(xy_entries))
		return false
	var xy_entry: Dictionary = xy_entries[0]
	if str(xy_entry.get("id", "")) != XIYU_ABILITY \
			or str(xy_entry.get("kind", "")) != "passive" \
			or not bool(xy_entry.get("passive", false)) \
			or int(xy_entry.get("cost", -1)) != 0 \
			or bool(xy_entry.get("available", true)) \
			or str(xy_entry.get("detail", "")) != "被动 · 回合结束" \
			or str(xy_entry.get("name", "")) != "玉润" \
			or str(xy_entry.get("desc", "")).contains("未接入") \
			or str(xy_entry.get("desc", "")).find("生命上限") < 0:
		_fail("玉润 passive entry malformed: %s" % str(xy_entry))
		return false
	# 贝宁技能栏：唤犀按当前星级价签（1★ 3 / 2★ 2 / 3★ 1 金）。
	_right_click(_board.cell_global_rect(Vector2i(0, 6)).get_center())
	await process_frame
	if not _main._skill_menu.is_showing():
		_fail("right-clicking beining should open its skill menu")
		return false
	var bn_idx := _row_index_by_name("唤犀")
	if bn_idx < 0 or _main._skill_menu.skill_cost_at(bn_idx) != 3 \
			or bool(_main._skill_menu._rows[bn_idx].passive):
		_fail("唤犀 row should be an active 3-gold row")
		return false
	_main._close_skill_menu(false)
	await process_frame
	# 犀玉技能栏：玉润被动行，点击零副作用。
	_right_click(_board.cell_global_rect(Vector2i(1, 7)).get_center())
	await process_frame
	if not _main._skill_menu.is_showing():
		_fail("right-clicking xiyu should open its skill menu")
		return false
	var xy_idx := _row_index_by_name("玉润")
	if xy_idx < 0:
		_fail("xiyu skill menu should show the 玉润 row")
		return false
	var xy_row = _main._skill_menu._rows[xy_idx]
	if not bool(xy_row.passive) or _main._skill_menu.skill_cost_at(xy_idx) != 0 \
			or str(xy_row.detail) != "被动 · 回合结束" \
			or str(xy_row.detail).contains("未接入"):
		_fail("玉润 row must be passive with no cost: %s / %s" % [
			str(xy_row.detail), str(xy_row.passive)
		])
		return false
	_main._skill_menu.press_skill(xy_idx)
	await create_timer(0.30).timeout
	await process_frame
	if int(_state.get_player("player").gold) != 50 or bool(xy.has_acted_this_turn) \
			or _state.summon_seq != 0:
		_fail("clicking the 玉润 passive row must have zero side effects")
		return false
	_main._close_skill_menu(false)
	await process_frame
	# 介绍框。
	var bn_info: Dictionary = await _hover_info(Vector2i(0, 6))
	if str(bn_info.get("name", "")) != "贝宁" or str(bn_info.get("skill_title", "")) != "唤犀":
		_fail("beining intro box should show 贝宁 / 唤犀: %s" % str(bn_info))
		return false
	var bn_desc := str(bn_info.get("skill_desc", ""))
	if bn_desc.find("3 金") < 0 or bn_desc.find("犀玉") < 0 or bn_desc == "暂无" \
			or str(bn_info.get("passive_line", "")) != "":
		_fail("beining intro desc malformed: '%s'" % bn_desc)
		return false
	var xy_info: Dictionary = await _hover_info(Vector2i(1, 7))
	if str(xy_info.get("name", "")) != "犀玉" or str(xy_info.get("skill_title", "")) != "玉润":
		_fail("xiyu intro box should show 犀玉 / 玉润: %s" % str(xy_info))
		return false
	var xy_desc := str(xy_info.get("skill_desc", ""))
	if xy_desc.find("生命上限") < 0 or xy_desc == "暂无" \
			or str(xy_info.get("passive_line", "")) != "":
		_fail("xiyu intro desc malformed: '%s'" % xy_desc)
		return false
	await process_frame
	return true


func _check_cast_via_ui() -> bool:
	await _reset_board()
	var player = _state.get_player("player")
	player.gold = 50
	var bn = _add_unit("player", BN_A, "beining", Vector2i(0, 6))
	if bn == null:
		return false
	_main._sync_all()
	await process_frame
	_begin_recording()
	# 打开技能栏并点击「唤犀」自施放（无选目标手势）。
	_right_click(_board.cell_global_rect(Vector2i(0, 6)).get_center())
	await process_frame
	if not _main._skill_menu.is_showing():
		_fail("beining skill menu did not open before cast")
		return false
	var idx := _row_index_by_name("唤犀")
	if idx < 0:
		_fail("唤犀 row missing before cast")
		return false
	_main._skill_menu.press_skill(idx)
	await create_timer(0.32).timeout
	await process_frame
	if _main._skill_targeting_active():
		_fail("唤犀 must self-cast without entering targeting")
		return false
	if int(player.gold) != 47:
		_fail("唤犀 should cost 3 gold (50 -> 47), got %d" % int(player.gold))
		return false
	if not bool(bn.has_acted_this_turn):
		_fail("唤犀 should consume the caster action")
		return false
	var cell := Vector2i(1, 6)
	var summoned_id := str(_state.board.unit_at(cell))
	if summoned_id == "":
		_fail("唤犀 should summon a unit on the adjacent right cell %s" % str(cell))
		return false
	var summoned = _state.find_unit(summoned_id)
	if summoned == null or str(summoned.def_id) != "xiyu" or int(summoned.star) != 1 \
			or str(summoned.side) != "player":
		_fail("summoned unit should be 1★ player xiyu: %s" % str(summoned))
		return false
	if not bool(summoned.entered_board_this_turn) or not bool(summoned.summoned_this_turn):
		_fail("summoned xiyu should be summoning-sick (entered/summoned)")
		return false
	if int(_state.summon_seq) != 1 or _state.summon_events.size() != 1:
		_fail("expected one public summon event, got seq=%d events=%s" % [
			int(_state.summon_seq), str(_state.summon_events)
		])
		return false
	var event: Dictionary = _state.summon_events[0]
	if str(event.get("type", "")) != "summon" \
			or str(event.get("caster_id", "")) != BN_A \
			or str(event.get("ability_id", "")) != BEINING_ABILITY \
			or str(event.get("unit_id", "")) != summoned_id \
			or str(event.get("def_id", "")) != "xiyu" \
			or int(event.get("star", 0)) != 1 \
			or str(event.get("side", "")) != "player" \
			or typeof(event.get("cell", null)) != TYPE_DICTIONARY \
			or int(event["cell"].get("col", -1)) != 1 \
			or int(event["cell"].get("row", -1)) != 6 \
			or event.size() != 8:
		_fail("summon event fields malformed: %s" % str(event))
		return false
	var summon_entries: Array = _recording.entries_of("summon")
	if summon_entries.size() != 1:
		_fail("expected one queued summon presentation, got kinds=%s" % str(_recording.kinds()))
		return false
	var queued: Dictionary = summon_entries[0]
	if absf(float(queued.get("estimate", 0.0)) - 0.40) > 0.001:
		_fail("summon presentation estimate should be 0.40s")
		return false
	# 幂等：再次 sync 不重复入队。
	_main._sync_all()
	await process_frame
	if _recording.entries_of("summon").size() != 1:
		_fail("repeated sync must not replay the summon presentation")
		return false
	# 新单位棋盘视图 + 召唤失调沙漏（sick）。
	var view = _board.unit_view(summoned_id)
	if not is_instance_valid(view):
		_fail("board view missing for summoned xiyu")
		return false
	if not bool(view.sick):
		_fail("summoned xiyu board token should show the summoning-sick hourglass")
		return false
	if str(view.piece.get("visual", {}).get("motif", "")) != "rhino_jade":
		_fail("summoned xiyu view should carry rhino_jade motif")
		return false
	# 播放召唤 FX（占位队列不自动播，手动触发 play），校验时长与挂载。
	var duration: float = (queued.get("play") as Callable).call()
	if absf(duration - SummonFx.DURATION) > 0.001 or duration <= 0.0:
		_fail("summon FX duration mismatch: %f" % duration)
		return false
	await process_frame
	var fx = _find_fx_child("SummonFX")
	if fx == null:
		_fail("SummonFX should be attached to the board TileEffects layer")
		return false
	var expected_center: Vector2 = fx.get_global_transform().affine_inverse() \
		* _board.cell_global_center(cell)
	if fx._center.distance_to(expected_center) > 0.5:
		_fail("SummonFX center mismatch: %s vs %s" % [str(fx._center), str(expected_center)])
		return false
	fx.cancel_play()
	await process_frame
	# 已行动后重开菜单：唤犀行显示「已行动」并禁用；再次点击只弹 toast、零副作用。
	_right_click(_board.cell_global_rect(Vector2i(0, 6)).get_center())
	await process_frame
	if not _main._skill_menu.is_showing():
		_fail("beining skill menu should reopen after cast")
		return false
	idx = _row_index_by_name("唤犀")
	var entry_after: Dictionary = _find_entry(
		_main._skill_entries.piece_skill_entries(bn), BEINING_ABILITY
	)
	if entry_after.is_empty() or bool(entry_after.get("available", true)) \
			or str(entry_after.get("detail", "")) != "已行动":
		_fail("acted beining should show 已行动 and be unavailable: %s" % str(entry_after))
		return false
	_main._skill_menu.press_skill(idx)
	await create_timer(0.32).timeout
	await process_frame
	if int(player.gold) != 47 or int(_state.summon_seq) != 1:
		_fail("clicking the acted 唤犀 row must have zero side effects")
		return false
	if is_instance_valid(_main._toast) and str(_main._toast.text) != "该 棋 子 本 回 合 已 行 动":
		_fail("acted toast mismatch: '%s'" % str(_main._toast.text))
		return false
	return true


func _check_failed_casts() -> bool:
	# 右侧格不可用：借贝宁在 (0,6) 召唤出的 1★ 犀玉占住 (1,6) 的右侧位（新回合重置行动）。
	await _reset_board()
	var player = _state.get_player("player")
	player.gold = 10
	var _x = _add_unit("player", X1_ID, "xiyu", Vector2i(1, 6))
	var blocked_bn = _add_unit("player", BN_BLOCKED, "beining", Vector2i(0, 6))
	if blocked_bn == null:
		return false
	_main._sync_all()
	await process_frame
	_recording.clear()
	var before_seq := int(_state.summon_seq)
	_right_click(_board.cell_global_rect(Vector2i(0, 6)).get_center())
	await process_frame
	if not _main._skill_menu.is_showing():
		_fail("blocked beining menu should open")
		return false
	var idx := _row_index_by_name("唤犀")
	if _find_entry(_main._skill_entries.piece_skill_entries(blocked_bn), BEINING_ABILITY).get("detail", "") != "右侧格不可用":
		_fail("blocked right cell should show 右侧格不可用")
		return false
	_main._skill_menu.press_skill(idx)
	await create_timer(0.32).timeout
	await process_frame
	if int(player.gold) != 10 or bool(blocked_bn.has_acted_this_turn) \
			or int(_state.summon_seq) != before_seq:
		_fail("blocked 唤犀 must spend no gold / action and write no event")
		return false
	if is_instance_valid(_main._toast) and str(_main._toast.text) != "右 侧 格 不 可 用":
		_fail("blocked toast mismatch: '%s'" % str(_main._toast.text))
		return false
	# 不在己方最下两行：把贝宁放在 row 5。
	await _reset_board()
	player.gold = 10
	var out_bn = _add_unit("player", BN_OUT, "beining", Vector2i(0, 5))
	if out_bn == null:
		return false
	_main._sync_all()
	await process_frame
	before_seq = int(_state.summon_seq)
	_right_click(_board.cell_global_rect(Vector2i(0, 5)).get_center())
	await process_frame
	if not _main._skill_menu.is_showing():
		_fail("outside-zone beining menu should open")
		return false
	idx = _row_index_by_name("唤犀")
	if _find_entry(_main._skill_entries.piece_skill_entries(out_bn), BEINING_ABILITY).get("detail", "") != "需在己方最下两行":
		_fail("outside friendly zone should show 需在己方最下两行")
		return false
	_main._skill_menu.press_skill(idx)
	await create_timer(0.32).timeout
	await process_frame
	if int(player.gold) != 10 or bool(out_bn.has_acted_this_turn) \
			or int(_state.summon_seq) != before_seq:
		_fail("outside-zone 唤犀 must spend no gold / action")
		return false
	if is_instance_valid(_main._toast) and str(_main._toast.text) != "需 在 己 方 最 下 两 行":
		_fail("zone toast mismatch: '%s'" % str(_main._toast.text))
		return false
	# 金币不足：贝宁在 (0,6) 合法，金币 2 < 3。
	await _reset_board()
	player.gold = 2
	var gold_bn = _add_unit("player", BN_A, "beining", Vector2i(0, 6))
	if gold_bn == null:
		return false
	_main._sync_all()
	await process_frame
	before_seq = int(_state.summon_seq)
	_right_click(_board.cell_global_rect(Vector2i(0, 6)).get_center())
	await process_frame
	if not _main._skill_menu.is_showing():
		_fail("no-gold beining menu should open")
		return false
	idx = _row_index_by_name("唤犀")
	if _find_entry(_main._skill_entries.piece_skill_entries(gold_bn), BEINING_ABILITY).get("detail", "") != "金币不足":
		_fail("no-gold beining should show 金币不足")
		return false
	_main._skill_menu.press_skill(idx)
	await create_timer(0.32).timeout
	await process_frame
	if int(player.gold) != 2 or bool(gold_bn.has_acted_this_turn) \
			or int(_state.summon_seq) != before_seq:
		_fail("no-gold 唤犀 must spend no gold / action")
		return false
	if is_instance_valid(_main._toast) and str(_main._toast.text) != "金 币 不 足":
		_fail("no-gold toast mismatch: '%s'" % str(_main._toast.text))
		return false
	# 棋盘上限已满：初始上限 7；贝宁 + 6 枚棋子占满，右侧格仍为空。
	await _reset_board()
	player.gold = 50
	var cap_bn = _add_unit("player", BN_CAP, "beining", Vector2i(0, 6))
	if cap_bn == null:
		return false
	# 避开真实对局英雄格（player 英雄在 (3,7) 附近）；取 row 7 其余 6 个空格占满上限 7。
	var fill_cells := [
		Vector2i(0, 7), Vector2i(1, 7), Vector2i(2, 7),
		Vector2i(4, 7), Vector2i(5, 7), Vector2i(6, 7),
	]
	for i in fill_cells.size():
		if _add_unit("player", "p_fill_%d" % i, "xiyu", fill_cells[i]) == null:
			return false
	_main._sync_all()
	await process_frame
	before_seq = int(_state.summon_seq)
	_right_click(_board.cell_global_rect(Vector2i(0, 6)).get_center())
	await process_frame
	if not _main._skill_menu.is_showing():
		_fail("cap-full beining menu should open")
		return false
	idx = _row_index_by_name("唤犀")
	if _find_entry(_main._skill_entries.piece_skill_entries(cap_bn), BEINING_ABILITY).get("detail", "") != "棋盘上限已满":
		_fail("board cap full should show 棋盘上限已满")
		return false
	_main._skill_menu.press_skill(idx)
	await create_timer(0.32).timeout
	await process_frame
	if int(player.gold) != 50 or bool(cap_bn.has_acted_this_turn) \
			or int(_state.summon_seq) != before_seq:
		_fail("cap-full 唤犀 must spend no gold / action")
		return false
	if is_instance_valid(_main._toast) and str(_main._toast.text) != "棋 盘 上 限 已 满":
		_fail("cap-full toast mismatch: '%s'" % str(_main._toast.text))
		return false
	return true


## 唤犀金币费用按星级：2★ 价签 2 金、3★ 价签 1 金；点击召唤按星级扣费并生成 1★ 犀玉。
func _check_star_scaled_gold_cost() -> bool:
	# 2★ 贝宁：价签 2 金，扣 2 金 + 耗行动 + 生成 1★ 犀玉。
	await _reset_board()
	var player = _state.get_player("player")
	player.gold = 50
	var bn2 = _add_unit("player", BN_A, "beining", Vector2i(0, 6), 2)
	if bn2 == null:
		return false
	_main._sync_all()
	await process_frame
	_begin_recording()
	var before_seq := int(_state.summon_seq)
	_right_click(_board.cell_global_rect(Vector2i(0, 6)).get_center())
	await process_frame
	if not _main._skill_menu.is_showing():
		_fail("2★ beining skill menu should open")
		return false
	var idx := _row_index_by_name("唤犀")
	if idx < 0 or _main._skill_menu.skill_cost_at(idx) != 2:
		_fail("2★ 唤犀 row should show 2 gold, got %d" % _main._skill_menu.skill_cost_at(idx))
		return false
	_main._skill_menu.press_skill(idx)
	await create_timer(0.32).timeout
	await process_frame
	if int(player.gold) != 48:
		_fail("2★ 唤犀 should cost 2 gold (50 -> 48), got %d" % int(player.gold))
		return false
	if not bool(bn2.has_acted_this_turn):
		_fail("2★ 唤犀 should consume the caster action")
		return false
	var cell := Vector2i(1, 6)
	var summoned_id := str(_state.board.unit_at(cell))
	var summoned = _state.find_unit(summoned_id) if summoned_id != "" else null
	if summoned == null or str(summoned.def_id) != "xiyu" or int(summoned.star) != 1:
		_fail("2★ beining should still summon a 1★ xiyu: %s" % str(summoned))
		return false
	if int(_state.summon_seq) != before_seq + 1:
		_fail("2★ 唤犀 should record one public summon event")
		return false
	# 3★ 贝宁：价签 1 金，扣 1 金 + 耗行动 + 生成 1★ 犀玉。
	await _reset_board()
	player.gold = 50
	var bn3 = _add_unit("player", BN_A, "beining", Vector2i(0, 6), 3)
	if bn3 == null:
		return false
	_main._sync_all()
	await process_frame
	_begin_recording()
	before_seq = int(_state.summon_seq)
	_right_click(_board.cell_global_rect(Vector2i(0, 6)).get_center())
	await process_frame
	if not _main._skill_menu.is_showing():
		_fail("3★ beining skill menu should open")
		return false
	idx = _row_index_by_name("唤犀")
	if idx < 0 or _main._skill_menu.skill_cost_at(idx) != 1:
		_fail("3★ 唤犀 row should show 1 gold, got %d" % _main._skill_menu.skill_cost_at(idx))
		return false
	_main._skill_menu.press_skill(idx)
	await create_timer(0.32).timeout
	await process_frame
	if int(player.gold) != 49:
		_fail("3★ 唤犀 should cost 1 gold (50 -> 49), got %d" % int(player.gold))
		return false
	if not bool(bn3.has_acted_this_turn):
		_fail("3★ 唤犀 should consume the caster action")
		return false
	summoned_id = str(_state.board.unit_at(cell))
	summoned = _state.find_unit(summoned_id) if summoned_id != "" else null
	if summoned == null or str(summoned.def_id) != "xiyu" or int(summoned.star) != 1:
		_fail("3★ beining should still summon a 1★ xiyu: %s" % str(summoned))
		return false
	if int(_state.summon_seq) != before_seq + 1:
		_fail("3★ 唤犀 should record one public summon event")
		return false
	await process_frame
	return true


func _check_merge_three_xiyu() -> bool:
	await _reset_board()
	var player = _state.get_player("player")
	player.gold = 50
	_begin_recording()
	var cells := [Vector2i(0, 6), Vector2i(2, 6), Vector2i(4, 6)]
	var ids := [BN_A, BN_B, BN_C]
	for i in 3:
		if _add_unit("player", str(ids[i]), "beining", cells[i]) == null:
			return false
	_main._sync_all()
	await process_frame
	var before_seq := int(_state.summon_seq)
	for i in 3:
		var result: Dictionary = _flow.use_ability(str(ids[i]), BEINING_ABILITY, "")
		if not bool(result.get("ok", false)):
			_fail("summon #%d failed: %s" % [i + 1, str(result)])
			return false
		_main._sync_all()
		await process_frame
		if i == 0:
			if str(_state.board.unit_at(Vector2i(1, 6))) == "":
				_fail("first summon should place a xiyu at (1,6)")
				return false
		elif i == 1:
			if str(_state.board.unit_at(Vector2i(3, 6))) == "":
				_fail("second summon should place a xiyu at (3,6)")
				return false
	# 第三次召唤后：3 只 1★ 犀玉三合 → 2★ 落备战席（有空位）。
	if int(_state.summon_seq) != before_seq + 3:
		_fail("expected three new summon events, seq=%d before=%d" % [
			int(_state.summon_seq), before_seq
		])
		return false
	for c in [Vector2i(1, 6), Vector2i(3, 6), Vector2i(5, 6)]:
		if str(_state.board.unit_at(c)) != "":
			_fail("three 1★ xiyu should be consumed by merge; cell %s still occupied" % str(c))
			return false
	if int(player.gold) != 41:
		_fail("three summons should cost 9 gold (50 -> 41), got %d" % int(player.gold))
		return false
	if _state.is_pending_merge():
		_fail("merge with an empty bench slot should not enter pending_merge")
		return false
	var bench_index := -1
	for i in player.bench.size():
		if player.bench_piece(i) == "xiyu" and player.bench_star(i) == 2:
			bench_index = i
			break
	if bench_index < 0:
		_fail("2★ xiyu should be placed on the bench; bench=%s" % str(player.bench))
		return false
	if _recording.entries_of("summon").size() < 3:
		_fail("each summon should enqueue a summon presentation, got %s" % str(_recording.kinds()))
		return false
	# 等待三合动画播完，避免影响后续步骤。
	await create_timer(0.8).timeout
	await process_frame
	# 犀玉出售 1 金（UI 侧不按分身判定为 0 金）。
	if _main._sell_wiring.online_sell_gold("player_xiyu_1") != 1:
		_fail("xiyu should not be treated as a 0-gold clone")
		return false
	var sold: Dictionary = _flow.sell_bench(bench_index)
	if not bool(sold.get("ok", false)) or int(sold.get("gold", -1)) != 1:
		_fail("selling 2★ xiyu should return 1 gold, got %s" % str(sold))
		return false
	_main._sync_all()
	await process_frame
	return true


func _check_pending_merge_queue() -> bool:
	await _reset_board()
	var player = _state.get_player("player")
	player.ensure_bench()
	# 填满所有已解锁备战格（锁格保持空但不可用）使三合无法落备战席。
	for i in player.bench.size():
		if not player.is_bench_locked(i):
			player.set_bench_piece(i, "xiyu", 1)
	if player.first_empty_bench_for_merge() >= 0:
		_fail("bench should be full after filling unlocked slots")
		return false
	# 构造队头 + 队列第二个待三合（star 2 与 star 3 便于区分）。
	var head := {"side": "player", "piece_id": "xiyu", "star": 2}
	var second := {"side": "player", "piece_id": "xiyu", "star": 3}
	_state.pending_merge = head.duplicate(true)
	_state.pending_merge_queue = [second.duplicate(true)]
	_main._sync_all()
	await process_frame
	if not _state.is_pending_merge():
		_fail("state should report pending merge with queued entries")
		return false
	if not is_instance_valid(_main._merge_prompt) or not _main._merge_prompt.visible:
		_fail("merge prompt should be visible for the queue head")
		return false
	var label_text := str(_main._merge_prompt._label.text)
	if label_text.find("2 星") < 0 or label_text.find("犀玉") < 0:
		_fail("merge prompt should show head (2★ 犀玉), got '%s'" % label_text)
		return false
	if not _main._merge_prompt._allowed.has(Vector2i(1, 6)):
		_fail("merge prompt should allow empty friendly cells for the head")
		return false
	# 放置队头：走 UI 回调 on_merge_cell_chosen → local place_merged_piece + sync_all。
	_main._state_sync.on_merge_cell_chosen(Vector2i(1, 6))
	await process_frame
	var placed = _state.find_unit(str(_state.board.unit_at(Vector2i(1, 6))))
	if placed == null or str(placed.def_id) != "xiyu" or int(placed.star) != 2:
		_fail("head pending merge should place a 2★ xiyu at (1,6): %s" % str(placed))
		return false
	if _state.pending_merge.get("piece_id", "") != "xiyu" \
			or int(_state.pending_merge.get("star", 0)) != 3 \
			or not _state.pending_merge_queue.is_empty():
		_fail("queue head should advance to the second pending after placing: head=%s queue=%s" % [
			str(_state.pending_merge), str(_state.pending_merge_queue)
		])
		return false
	if not _main._merge_prompt.visible:
		_fail("merge prompt should stay visible for the next queued pending")
		return false
	label_text = str(_main._merge_prompt._label.text)
	if label_text.find("3 星") < 0 or label_text.find("犀玉") < 0:
		_fail("merge prompt should refresh to the next queued pending (3★ 犀玉), got '%s'" % label_text)
		return false
	if _main._merge_prompt._allowed.has(Vector2i(1, 6)):
		_fail("placed cell (1,6) should no longer be an allowed merge target")
		return false
	if not _main._merge_prompt._allowed.has(Vector2i(2, 6)):
		_fail("remaining friendly empty cell (2,6) should still be allowed")
		return false
	# 放置第二个 pending：队列清空 → 提示隐藏。
	_main._state_sync.on_merge_cell_chosen(Vector2i(2, 6))
	await process_frame
	var placed2 = _state.find_unit(str(_state.board.unit_at(Vector2i(2, 6))))
	if placed2 == null or str(placed2.def_id) != "xiyu" or int(placed2.star) != 3:
		_fail("second pending merge should place a 3★ xiyu at (2,6): %s" % str(placed2))
		return false
	if _state.is_pending_merge() or not _state.pending_merge.is_empty() \
			or not _state.pending_merge_queue.is_empty():
		_fail("pending merge queue should be empty after placing all entries")
		return false
	if _main._merge_prompt.visible:
		_fail("merge prompt should hide after the queue is drained")
		return false
	await create_timer(0.8).timeout
	await process_frame
	return true


func _check_flip_and_summon_fx() -> bool:
	await _reset_board()
	var player = _state.get_player("player")
	player.gold = 50
	var bn = _add_unit("player", BN_FLIP, "beining", Vector2i(0, 6))
	if bn == null:
		return false
	_main._sync_all()
	await process_frame
	_begin_recording()
	_board.set_board_flip(true)
	await process_frame
	await process_frame
	var flipped_cell_center: Vector2 = _board.cell_global_center(Vector2i(1, 6))
	var result: Dictionary = _flow.use_ability(BN_FLIP, BEINING_ABILITY, "")
	if not bool(result.get("ok", false)):
		_fail("flipped summon failed: %s" % str(result))
		_board.set_board_flip(false)
		return false
	_main._sync_all()
	await process_frame
	var summon_entries: Array = _recording.entries_of("summon")
	if summon_entries.is_empty():
		_fail("flipped summon should enqueue a summon presentation")
		_board.set_board_flip(false)
		return false
	var duration: float = (summon_entries[summon_entries.size() - 1]["play"] as Callable).call()
	if duration <= 0.0:
		_fail("flipped summon FX duration invalid")
		_board.set_board_flip(false)
		return false
	await process_frame
	var fx = _find_fx_child("SummonFX")
	if fx == null:
		_fail("SummonFX missing on flipped board")
		_board.set_board_flip(false)
		return false
	var expected_center: Vector2 = fx.get_global_transform().affine_inverse() * flipped_cell_center
	if fx._center.distance_to(expected_center) > 0.5:
		_fail("flipped SummonFX should use the flipped board center: %s vs %s" % [
			str(fx._center), str(expected_center)
		])
		fx.cancel_play()
		_board.set_board_flip(false)
		return false
	fx.cancel_play()
	_board.set_board_flip(false)
	await process_frame
	await process_frame
	return true


func _check_hp_aura_turn_end() -> bool:
	await _reset_board()
	var player = _state.get_player("player")
	if str(_state.active_side) != "player":
		_fail("hp aura check expects the player to be the active side")
		return false
	var x1 = _add_unit("player", X1_ID, "xiyu", Vector2i(1, 6))
	var x2 = _add_unit("player", X2_ID, "xiyu", Vector2i(2, 6))
	var ally = _add_unit("player", ALLY_ID, "ink_blade", Vector2i(0, 6))
	var diag = _add_unit("player", ALLY_DIAG_ID, "ink_blade", Vector2i(1, 7))
	var far = _add_unit("player", FAR_ID, "ink_blade", Vector2i(5, 6))
	var enemy_near = _add_unit("enemy", ENEMY_NEAR_ID, "ink_blade", Vector2i(1, 5))
	if x1 == null or x2 == null or ally == null or diag == null or far == null \
			or enemy_near == null:
		return false
	if _state.board.unit_at(Vector2i(5, 6)) != "" and str(_state.board.unit_at(Vector2i(5, 6))) != FAR_ID:
		_fail("unexpected unit occupying (5,6)")
		return false
	var hero_before: Dictionary = {}
	for side in ["player", "enemy"]:
		var hero = _state.get_hero(side)
		if hero != null:
			hero_before[side] = [int(hero.hp), int(hero.max_hp)]
	_main._sync_all()
	await process_frame
	var ally_max_before := int(ally.max_hp)
	var ally_hp_before := int(ally.hp)
	var diag_max_before := int(diag.max_hp)
	var x1_max_before := int(x1.max_hp)
	var x2_max_before := int(x2.max_hp)
	var far_max_before := int(far.max_hp)
	var enemy_max_before := int(enemy_near.max_hp)
	# 回合结束：两只 1★ 犀玉各自给相邻友方普通棋子（不含自身 / 英雄 / 敌方）+1 生命上限与当前生命。
	var ended: Dictionary = _flow.director.end_turn()
	await process_frame
	if not bool(ended.get("ok", false)):
		_fail("end_turn failed: %s" % str(ended))
		return false
	var aura_events: Array = []
	for item in ended.get("events", []):
		if typeof(item) == TYPE_DICTIONARY and str(item.get("type", "")) == "hp_aura_buff":
			aura_events.append(item)
	if aura_events.is_empty():
		_fail("end_turn events should include hp_aura_buff events")
		return false
	if int(ally.max_hp) != ally_max_before + 1 or int(ally.hp) != ally_hp_before + 1:
		_fail("ally at (0,6) should gain +1 max_hp/hp from the adjacent xiyu: before=%d/%d after=%d/%d" % [
			ally_max_before, ally_hp_before, int(ally.max_hp), int(ally.hp)
		])
		return false
	if int(diag.max_hp) != diag_max_before + 2:
		_fail("diagonal ally at (1,7) is adjacent to both xiyu and should gain +2, got +%d" % (
			int(diag.max_hp) - diag_max_before
		))
		return false
	if int(diag.hp) != int(diag.max_hp):
		_fail("hp gain is not healing: diag hp should equal max_hp, got %d/%d" % [
			int(diag.hp), int(diag.max_hp)
		])
		return false
	if int(ally.bonuses.get("hp", 0)) != 1:
		_fail("ally bonuses.hp should record the permanent +1, got %s" % str(ally.bonuses))
		return false
	if int(x1.max_hp) != x1_max_before + 1 or int(x2.max_hp) != x2_max_before + 1:
		_fail("each xiyu should buff the other xiyu by +1 (not itself): x1=%d x2=%d" % [
			int(x1.max_hp), int(x2.max_hp)
		])
		return false
	if int(far.max_hp) != far_max_before:
		_fail("far ally at distance 2 should not be buffed by 1★ xiyu")
		return false
	if int(enemy_near.max_hp) != enemy_max_before:
		_fail("enemy piece adjacent to xiyu must not be buffed")
		return false
	for side in ["player", "enemy"]:
		var hero = _state.get_hero(side)
		if hero != null and hero_before.has(side):
			if int(hero.hp) != int(hero_before[side][0]) or int(hero.max_hp) != int(hero_before[side][1]):
				_fail("heroes must not receive the hp aura buff")
				return false
	# 棋盘视图：属性刷新 + 绿字基准（base_hp 仍为原值，hp > base_hp）+ 增益反馈（_buff_time）。
	var ally_view = _board.unit_view(ALLY_ID)
	var diag_view = _board.unit_view(ALLY_DIAG_ID)
	if not is_instance_valid(ally_view) or not is_instance_valid(diag_view):
		_fail("board views missing after aura turn end")
		return false
	if int(ally_view.max_hp) != int(ally.max_hp) or int(ally_view.hp) != int(ally.hp):
		_fail("ally board view HP should refresh: view=%d/%d state=%d/%d" % [
			int(ally_view.hp), int(ally_view.max_hp), int(ally.hp), int(ally.max_hp)
		])
		return false
	if int(ally_view.base_hp) != ally_max_before or int(ally_view.hp) <= int(ally_view.base_hp):
		_fail("ally view should show green bonus baseline (base_hp=%d hp=%d)" % [
			int(ally_view.base_hp), int(ally_view.hp)
		])
		return false
	if float(ally_view._buff_time) < 0.0:
		_fail("ally view should trigger buff feedback (golden aura) when max_hp grows")
		return false
	if int(diag_view.max_hp) != int(diag.max_hp):
		_fail("diag board view max_hp mismatch: %d vs %d" % [
			int(diag_view.max_hp), int(diag.max_hp)
		])
		return false
	await process_frame
	return true


func _check_reset() -> bool:
	_visuals.reset()
	_visuals._queue = _real_queue
	var pres = _visuals._summon_presentation
	if pres == null:
		_fail("main_combat_visuals missing _summon_presentation")
		return false
	if int(pres._last_seq) != 0 or not pres._seen.is_empty():
		_fail("reset should clear summon presentation cursor / dedupe keys")
		return false
	_visuals.check_summon(null)
	return true


func _fail(message: String) -> void:
	push_error("main beining xiyu check FAIL: " + message)
	print("main beining xiyu check FAIL: " + message)
	quit(1)
