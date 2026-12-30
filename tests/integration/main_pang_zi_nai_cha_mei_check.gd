extends SceneTree

## Headless check: 胖子（pang_zi）/ 奶茶妹（nai_cha_mei）主场景接线
## （纯表现层 + 既有 use_ability / end_turn 流程；快照 format 35 新增公开顶层
## `turn_start_seq` / `turn_start_events[]`（13 字段）与 `heal_seq` / `heal_events[]`（11 字段）；
## 无新命令（复用 use_ability / end_turn）/ 无新 signal / 无隐藏信息；客机不本地执行规则）。
## 覆盖：
## - chubby / milk_tea 矢量徽记：无外部 4 图（缺图回退矢量），真实 Control._draw 探针直接
##   调用 Emblems.draw + PieceArt.draw_board_token；
## - 技能栏：胖子「减肥」不可点击被动行（无价签、短标「被动 · 回合开始」、按星描述、无「未接入」），
##   奶茶妹「续杯」0 金主动行；介绍框：嘲讽词条、按星技能描述、胖子 ≤50% 有效移动 3 显示；
## - 经 UI 施放续杯：选目标聚焦（友方暖金框 / 提示「请选择一个友方目标」）、1★ 治疗友方非英雄 +5
##   （HP 变化、heal_events 11 字段、free_ability_used、不消耗行动、0 金）、用后禁用/置灰/短标
##   「本回合已用」+ toast、再次点击零副作用；1★ 点英雄被拒（toast「需选择非英雄棋子」、零副作用）；
##   2★ 英雄 +2；3★ 非英雄回满；满血施放 healed==0 仍计已用、0.25s 轻反馈不出数字；
## - 表现：heal 入队 kind/estimate、HealFX / HealNumber 挂载与 180° 翻转坐标、输入锁 + 队列空闲解锁；
## - 胖子回合开始 `end_turn` 切换：扣血 + 临时金币（金币牌不再显示「临时 +N」、turn_start_events、
##   temp_turn_gold）、记录队列 kind="turn_start" / estimate 0.6、真实队列锁与解锁、扣血致死仍得金币且
##   单位移除、回合结束后临时金币清零；
## - reset 清空 turn_start / heal 表现游标。
## 用法：godot --headless --path . -s tests/integration/main_pang_zi_nai_cha_mei_check.gd

const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const Emblems := preload("res://scripts/art/piece_emblems.gd")
const PieceArt := preload("res://scripts/art/piece_art.gd")
const PieceArtAssets := preload("res://scripts/art/piece_art_assets.gd")
const PangZiHelper := preload("res://scripts/ui/pang_zi_skill_helper.gd")
const HealHelper := preload("res://scripts/ui/heal_unit_skill_helper.gd")
const HealUnitRulesScript := preload("res://core/rules/heal_unit_rules.gd")
const EconomyRulesScript := preload("res://core/rules/economy_rules.gd")

const SCREEN := Vector2(1600, 1000)
const PANG_ABILITY := "pang_zi_jianfei"
const HEAL_ABILITY := "nai_cha_mei_xubei"
const NCM_CELL := Vector2i(1, 6)
const NCM_HERO_CELL := Vector2i(1, 6)
const ALLY_CELL := Vector2i(2, 6)
const PANG_CELL := Vector2i(4, 6)
const PANGS_CELL := Vector2i(4, 6)
const ENEMY_PANG_CELL := Vector2i(1, 1)
const ENEMY_PANG_DIE_CELL := Vector2i(2, 1)
const ENEMY_PANG_LOCK_CELL := Vector2i(3, 1)

var _main = null
var _flow = null
var _board = null
var _state = null
var _config = null
var _visuals = null
var _recording = null
var _real_queue = null


class EmblemDrawProbe extends Control:
	var pang_zi: Dictionary = {}
	var nai_cha_mei: Dictionary = {}
	var faction_color := Color("#3f493f")
	var draws := 0
	var finished := false

	func _draw() -> void:
		var emblems = load("res://scripts/art/piece_emblems.gd")
		var piece_art = load("res://scripts/art/piece_art.gd")
		var pal_pz: Dictionary = piece_art.palette(pang_zi, faction_color)
		var pal_ncm: Dictionary = piece_art.palette(nai_cha_mei, faction_color)
		emblems.draw(self, Vector2(50, 50), 40.0, "chubby", pal_pz)
		emblems.draw(self, Vector2(150, 50), 40.0, "milk_tea", pal_ncm)
		piece_art.draw_board_token(
			self, Rect2(210, 6, 88, 88), pang_zi, faction_color,
			{"star": 1, "keywords": {}}
		)
		piece_art.draw_board_token(
			self, Rect2(306, 6, 88, 88), nai_cha_mei, faction_color,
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
	if not await _check_board_entries_and_info():
		return
	if not await _check_pang_zi_effective_mov_info():
		return
	if not await _check_heal_cast_and_disabled():
		return
	if not await _check_heal_rejections_and_stars():
		return
	if not await _check_heal_full_hp_feedback():
		return
	if not await _check_heal_lock_and_flip():
		return
	if not await _check_turn_start_temp_gold():
		return
	if not await _check_turn_start_died_and_clear():
		return
	if not await _check_turn_start_lock_serial():
		return
	if not _check_reset():
		return
	print("main pang zi nai cha mei check: OK")
	quit(0)


# --- setup helpers ----------------------------------------------------------

func _add_unit(
	side: String, unit_id: String, piece_id: String, cell: Vector2i, star := 1
):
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
		player.temp_turn_gold = 0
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
	await process_frame
	return result


func _stat_row_value(info: Dictionary, label: String) -> String:
	for row in info.get("stat_rows", []):
		if typeof(row) == TYPE_DICTIONARY and str(row.get("label", "")) == label:
			return str(row.get("value", ""))
	return ""


func _has_trait_row(info: Dictionary, trait_name: String) -> bool:
	for row in info.get("trait_rows", []):
		if typeof(row) == TYPE_DICTIONARY and str(row.get("name", "")) == trait_name:
			return true
	return false


func _purse_has_temp_text(node: Node) -> bool:
	for child in node.get_children():
		if child is Label and str((child as Label).text).contains("临时"):
			return true
		if _purse_has_temp_text(child):
			return true
	return false


func _compact(text: String) -> String:
	return text.replace(" ", "").replace("　", "")


func _find_fx_child(node_name: String):
	if not is_instance_valid(_board._fx_layer):
		return null
	for child in _board._fx_layer.get_children():
		if is_instance_valid(child) and child.name == node_name:
			return child
	return null


func _fx_children_named(node_name: String) -> Array:
	var out: Array = []
	if not is_instance_valid(_board._fx_layer):
		return out
	for child in _board._fx_layer.get_children():
		if is_instance_valid(child) and child.name == node_name:
			out.append(child)
	return out


func _clear_fx_names(names: Array) -> void:
	if not is_instance_valid(_board._fx_layer):
		return
	for child in _board._fx_layer.get_children():
		if not is_instance_valid(child):
			continue
		if names.has(child.name):
			if child.has_method("cancel_play"):
				child.cancel_play()
			else:
				child.queue_free()
	await process_frame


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


func _open_piece_menu(cell: Vector2i) -> bool:
	_right_click(_board.cell_global_rect(cell).get_center())
	await process_frame
	return _main._skill_menu.is_showing()


## 从技能栏点行进入选目标（续杯）。
func _press_row_and_enter_targeting(cell: Vector2i, row_name: String) -> bool:
	if not await _open_piece_menu(cell):
		_fail("%s skill menu did not open" % row_name)
		return false
	var idx := _row_index_by_name(row_name)
	if idx < 0:
		_fail("%s row missing" % row_name)
		return false
	_main._skill_menu.press_skill(idx)
	await create_timer(0.32).timeout
	await process_frame
	if not _main._skill_targeting_active():
		_fail("%s should enter friendly targeting" % row_name)
		return false
	return true


# --- checks -----------------------------------------------------------------

func _check_art_and_helpers(host) -> bool:
	var pang_zi: Dictionary = _config.get_piece("pang_zi")
	var nai_cha_mei: Dictionary = _config.get_piece("nai_cha_mei")
	if pang_zi.is_empty() or nai_cha_mei.is_empty():
		_fail("pang_zi / nai_cha_mei data missing from ConfigDB")
		return false
	if Emblems.motif_for(pang_zi) != "chubby" or Emblems.motif_for(nai_cha_mei) != "milk_tea":
		_fail("motifs should resolve to chubby / milk_tea")
		return false
	PieceArtAssets.clear_cache()
	for pair in [[pang_zi, "pang_zi"], [nai_cha_mei, "nai_cha_mei"]]:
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
	probe.pang_zi = pang_zi
	probe.nai_cha_mei = nai_cha_mei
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
		_fail("chubby / milk_tea emblem real _draw probe did not run")
		return false
	var jianfei: Dictionary = _config.get_ability(PANG_ABILITY)
	var xubei: Dictionary = _config.get_ability(HEAL_ABILITY)
	if not PangZiHelper.is_pang_zi_passive(jianfei) or not HealHelper.is_heal_ability(xubei):
		_fail("helpers must detect 减肥 / 续杯 from effect data")
		return false
	if PangZiHelper.description(jianfei, 1).find("临时金币") < 0 \
			or HealHelper.description(xubei, 1).find("5 点") < 0:
		_fail("zh_CN descriptions should load for 减肥 / 续杯")
		return false
	return true


func _check_board_entries_and_info() -> bool:
	await _reset_board()
	var pang = _add_unit("player", "p_pang", "pang_zi", PANG_CELL)
	var ncm = _add_unit("player", "p_ncm", "nai_cha_mei", NCM_CELL)
	var ally = _add_unit("player", "p_ally", "ink_blade", ALLY_CELL)
	if pang == null or ncm == null or ally == null:
		return false
	_main._sync_all()
	await process_frame
	var pang_view = _board.unit_view("p_pang")
	var ncm_view = _board.unit_view("p_ncm")
	if not is_instance_valid(pang_view) or not is_instance_valid(ncm_view):
		_fail("board views missing for pang_zi / nai_cha_mei")
		return false
	if str(pang_view.piece.get("visual", {}).get("motif", "")) != "chubby" \
			or str(ncm_view.piece.get("visual", {}).get("motif", "")) != "milk_tea":
		_fail("board views should carry chubby / milk_tea motifs")
		return false
	if PieceArtAssets.token_texture(pang_view.piece) != null \
			or PieceArtAssets.token_texture(ncm_view.piece) != null:
		_fail("new pieces must use the vector fallback branch")
		return false
	# 技能栏条目（数据）。
	var pang_entries: Array = _main._skill_entries.piece_skill_entries(pang)
	if pang_entries.size() != 1:
		_fail("pang_zi should expose only the passive row, got %s" % str(pang_entries))
		return false
	var p_entry: Dictionary = pang_entries[0]
	if str(p_entry.get("id", "")) != PANG_ABILITY \
			or str(p_entry.get("kind", "")) != "passive" \
			or not bool(p_entry.get("passive", false)) \
			or int(p_entry.get("cost", -1)) != 0 \
			or bool(p_entry.get("available", true)) \
			or str(p_entry.get("detail", "")) != "被动 · 回合开始" \
			or str(p_entry.get("name", "")) != "减肥" \
			or str(p_entry.get("desc", "")).contains("未接入"):
		_fail("减肥 passive entry malformed: %s" % str(p_entry))
		return false
	var heal_entry := _find_entry(_main._skill_entries.piece_skill_entries(ncm), HEAL_ABILITY)
	if heal_entry.is_empty() or str(heal_entry.get("kind", "")) != "heal" \
			or int(heal_entry.get("cost", -1)) != 0 \
			or not bool(heal_entry.get("available", false)) \
			or str(heal_entry.get("detail", "x")) != "" \
			or str(heal_entry.get("name", "")) != "续杯":
		_fail("续杯 entry malformed: %s" % str(heal_entry))
		return false
	# 技能栏 UI：胖子被动行不可点击、零副作用；奶茶妹 0 金行。
	if not await _open_piece_menu(PANG_CELL):
		_fail("right-clicking pang_zi should open its skill menu")
		return false
	var p_idx := _row_index_by_name("减肥")
	if p_idx < 0:
		_fail("pang_zi skill menu should show the 减肥 row")
		return false
	var p_row = _main._skill_menu._rows[p_idx]
	if not bool(p_row.passive) or _main._skill_menu.skill_cost_at(p_idx) != 0 \
			or str(p_row.detail) != "被动 · 回合开始" or str(p_row.detail).contains("未接入"):
		_fail("减肥 row must be passive with no cost: %s / %s" % [str(p_row.detail), str(p_row.passive)])
		return false
	var before_gold := int(_state.get_player("player").gold)
	_main._skill_menu.press_skill(p_idx)
	await create_timer(0.30).timeout
	await process_frame
	if int(_state.get_player("player").gold) != before_gold \
			or int(_state.turn_start_seq) != 0 or int(_state.heal_seq) != 0 \
			or _main._skill_targeting_active():
		_fail("clicking the 减肥 passive row must have zero side effects")
		return false
	_main._close_skill_menu(false)
	await process_frame
	if not await _open_piece_menu(NCM_CELL):
		_fail("right-clicking nai_cha_mei should open its skill menu")
		return false
	var h_idx := _row_index_by_name("续杯")
	if h_idx < 0 or bool(_main._skill_menu._rows[h_idx].passive) \
			or _main._skill_menu.skill_cost_at(h_idx) != 0:
		_fail("续杯 row should be an active 0-gold row")
		return false
	_main._close_skill_menu(false)
	await process_frame
	# 介绍框。
	var pang_info: Dictionary = await _hover_info(PANG_CELL)
	if str(pang_info.get("name", "")) != "胖子" or str(pang_info.get("skill_title", "")) != "减肥":
		_fail("pang_zi intro box should show 胖子 / 减肥: %s" % str(pang_info))
		return false
	var pang_desc := str(pang_info.get("skill_desc", ""))
	if pang_desc.find("临时金币") < 0 or pang_desc.find("3 点") < 0 or pang_desc == "暂无" \
			or str(pang_info.get("passive_line", "")) != "":
		_fail("pang_zi intro desc malformed: '%s'" % pang_desc)
		return false
	if not _has_trait_row(pang_info, "嘲讽"):
		_fail("pang_zi intro box should show the 嘲讽 trait row")
		return false
	if _stat_row_value(pang_info, "移动") != "1":
		_fail("full HP pang_zi intro box should show 移动 1")
		return false
	var ncm_info: Dictionary = await _hover_info(NCM_CELL)
	if str(ncm_info.get("name", "")) != "奶茶妹" or str(ncm_info.get("skill_title", "")) != "续杯":
		_fail("nai_cha_mei intro box should show 奶茶妹 / 续杯: %s" % str(ncm_info))
		return false
	var ncm_desc := str(ncm_info.get("skill_desc", ""))
	if ncm_desc.find("5 点") < 0 or ncm_desc == "暂无" \
			or str(ncm_info.get("passive_line", "")) != "":
		_fail("nai_cha_mei intro desc malformed: '%s'" % ncm_desc)
		return false
	await process_frame
	return true


func _check_pang_zi_effective_mov_info() -> bool:
	var pang = _state.find_unit("p_pang")
	if pang == null:
		_fail("missing p_pang for effective move check")
		return false
	pang.hp = 3
	_main._sync_all()
	await process_frame
	var info: Dictionary = await _hover_info(PANG_CELL)
	if int(info.get("mov", -1)) != 3 or _stat_row_value(info, "移动") != "3":
		_fail("half HP pang_zi intro box should show effective 移动 3: mov=%s row=%s" % [
			str(info.get("mov", "")), _stat_row_value(info, "移动")
		])
		return false
	if int(pang.mov) != 1:
		_fail("base unit.mov must stay 1 (override is dynamic)")
		return false
	return true


func _check_heal_cast_and_disabled() -> bool:
	await _reset_board()
	var player = _state.get_player("player")
	var gold_before := int(player.gold)
	var ncm = _add_unit("player", "p_ncm", "nai_cha_mei", NCM_CELL)
	var ally = _add_unit("player", "p_ally", "ink_blade", ALLY_CELL)
	if ncm == null or ally == null:
		return false
	var ally_max := int(ally.max_hp)
	ally.hp = maxi(1, ally_max - 7)
	_main._sync_all()
	await process_frame
	_begin_recording()
	if not await _press_row_and_enter_targeting(NCM_CELL, "续杯"):
		return false
	var gesture = _main._skill_target_gesture
	if str(gesture._prompt_text) != "请选择一个友方目标" or str(gesture._focus_kind) != "ally":
		_fail("续杯 should use the ally focus / prompt, got %s / %s" % [
			str(gesture._prompt_text), str(gesture._focus_kind)
		])
		return false
	var hero_cell: Vector2i = _state.get_hero("player").pos
	if gesture._targets.has(hero_cell):
		_fail("1★ 续杯 must not include the hero cell in targets")
		return false
	if not gesture._targets.has(ALLY_CELL) or not gesture._targets.has(NCM_CELL):
		_fail("1★ 续杯 targets should include friendly pieces and self")
		return false
	var ally_center: Vector2 = _board.cell_global_center(ALLY_CELL)
	gesture.press_at(ally_center)
	if not gesture.release_at(ally_center):
		_fail("releasing on a damaged ally should cast 续杯")
		return false
	await process_frame
	await process_frame
	if int(ally.hp) != ally_max - 7 + 5:
		_fail("1★ 续杯 should heal 5 (max %d -> hp %d)" % [ally_max, int(ally.hp)])
		return false
	if int(_state.heal_seq) != 1 or _state.heal_events.size() != 1:
		_fail("expected one public heal event, got seq=%d events=%s" % [
			int(_state.heal_seq), str(_state.heal_events)
		])
		return false
	var event: Dictionary = _state.heal_events[0]
	if str(event.get("type", "")) != "heal_unit" \
			or str(event.get("caster_id", "")) != "p_ncm" \
			or str(event.get("ability_id", "")) != HEAL_ABILITY \
			or str(event.get("target_id", "")) != "p_ally" \
			or int(event.get("star", 0)) != 1 \
			or int(event.get("healed", 0)) != 5 \
			or bool(event.get("target_is_hero", true)) \
			or typeof(event.get("target_cell", null)) != TYPE_DICTIONARY \
			or int(event["target_cell"].get("col", -1)) != ALLY_CELL.x \
			or int(event["target_cell"].get("row", -1)) != ALLY_CELL.y \
			or event.size() != 11:
		_fail("heal event fields malformed: %s" % str(event))
		return false
	if not ncm.has_free_ability_used(HEAL_ABILITY):
		_fail("续杯 should mark free_ability_used_this_turn")
		return false
	if bool(ncm.has_acted_this_turn) or bool(ncm.moved_this_turn):
		_fail("续杯 must not consume the caster action")
		return false
	if int(player.gold) != gold_before:
		_fail("续杯 costs 0 gold")
		return false
	var heal_entries: Array = _recording.entries_of("heal")
	if heal_entries.size() != 1:
		_fail("expected one queued heal presentation, got kinds=%s" % str(_recording.kinds()))
		return false
	var queued: Dictionary = heal_entries[0]
	if absf(float(queued.get("estimate", 0.0)) - 0.55) > 0.001:
		_fail("heal presentation estimate should be 0.55s")
		return false
	var duration: float = (queued.get("play") as Callable).call()
	if absf(duration - 0.55) > 0.001:
		_fail("heal play duration mismatch: %f" % duration)
		return false
	await process_frame
	var healfx = _find_fx_child("HealFX")
	var heal_number = _find_fx_child("HealNumber")
	if healfx == null or heal_number == null:
		_fail("heal cast should attach HealFX and HealNumber labels")
		return false
	if str(heal_number.text) != "+5":
		_fail("heal number should read +5, got '%s'" % str(heal_number.text))
		return false
	var expected_center: Vector2 = healfx.get_global_transform().affine_inverse() \
		* _board.cell_global_center(ALLY_CELL)
	if healfx._center.distance_to(expected_center) > 0.5:
		_fail("HealFX center mismatch: %s vs %s" % [str(healfx._center), str(expected_center)])
		return false
	await _clear_fx_names(["HealFX", "HealNumber"])
	# 重复 sync 不重播。
	_main._sync_all()
	await process_frame
	if _recording.entries_of("heal").size() != 1:
		_fail("repeated sync must not replay the heal presentation")
		return false
	# 用后：菜单置灰 + 「本回合已用」；再次点击只弹 toast、零副作用。
	var used_entry := _find_entry(_main._skill_entries.piece_skill_entries(ncm), HEAL_ABILITY)
	if used_entry.is_empty() or bool(used_entry.get("available", true)) \
			or not bool(used_entry.get("dimmed", false)) \
			or str(used_entry.get("detail", "")) != "本回合已用":
		_fail("used heal entry should be dimmed / 本回合已用: %s" % str(used_entry))
		return false
	if not await _open_piece_menu(NCM_CELL):
		_fail("nai_cha_mei menu should still open after casting")
		return false
	var idx := _row_index_by_name("续杯")
	if idx < 0 or not bool(_main._skill_menu._rows[idx].dimmed) \
			or str(_main._skill_menu._rows[idx].detail) != "本回合已用":
		_fail("used 续杯 row should be dimmed with detail 本回合已用")
		return false
	var seq_before := int(_state.heal_seq)
	_main._skill_menu.press_skill(idx)
	await create_timer(0.32).timeout
	await process_frame
	if _main._skill_targeting_active() or int(_state.heal_seq) != seq_before:
		_fail("pressing the used 续杯 row must not enter targeting or cast")
		return false
	if is_instance_valid(_main._toast) and _compact(str(_main._toast.text)) != "本回合已用":
		_fail("used heal toast mismatch: '%s'" % str(_main._toast.text))
		return false
	return true


func _check_heal_rejections_and_stars() -> bool:
	# 1★ 点英雄：目标表不含英雄；松手给出明确拒绝 toast、零副作用。
	await _reset_board()
	var ncm = _add_unit("player", "p_ncm", "nai_cha_mei", NCM_CELL)
	if ncm == null:
		return false
	_main._sync_all()
	await process_frame
	if not await _press_row_and_enter_targeting(NCM_CELL, "续杯"):
		return false
	var hero = _state.get_hero("player")
	var hero_cell: Vector2i = hero.pos
	var gesture = _main._skill_target_gesture
	var before_seq := int(_state.heal_seq)
	var hero_center: Vector2 = _board.cell_global_center(hero_cell)
	gesture.press_at(hero_center)
	if gesture.release_at(hero_center):
		_fail("1★ 续杯 must not cast on the hero")
		return false
	await process_frame
	if _main._skill_targeting_active():
		_fail("blocked hero click should cancel targeting")
		return false
	if is_instance_valid(_main._toast) \
			and _compact(str(_main._toast.text)).find("需选择非英雄棋子") < 0:
		_fail("hero rejection toast mismatch: '%s'" % str(_main._toast.text))
		return false
	if int(_state.heal_seq) != before_seq or ncm.has_free_ability_used(HEAL_ABILITY) \
			or int(hero.hp) != int(hero.max_hp):
		_fail("1★ hero rejection must have zero side effects")
		return false
	# 2★：英雄可选中并恢复 2 点。
	await _reset_board()
	var ncm2 = _add_unit("player", "p_ncm2", "nai_cha_mei", NCM_HERO_CELL, 2)
	if ncm2 == null:
		return false
	hero = _state.get_hero("player")
	hero_cell = hero.pos
	hero.hp = 20
	_main._sync_all()
	await process_frame
	_begin_recording()
	if not await _press_row_and_enter_targeting(NCM_HERO_CELL, "续杯"):
		return false
	gesture = _main._skill_target_gesture
	if not gesture._targets.has(hero_cell):
		_fail("2★ 续杯 should include the friendly hero as a target")
		return false
	hero_center = _board.cell_global_center(hero_cell)
	gesture.press_at(hero_center)
	if not gesture.release_at(hero_center):
		_fail("2★ 续杯 should cast on the friendly hero")
		return false
	await process_frame
	await process_frame
	if int(hero.hp) != 22:
		_fail("2★ 续杯 should heal the hero by 2 (20 -> %d)" % int(hero.hp))
		return false
	var last_event: Dictionary = _state.heal_events[_state.heal_events.size() - 1]
	if not bool(last_event.get("target_is_hero", false)) \
			or int(last_event.get("healed", 0)) != 2 or int(last_event.get("star", 0)) != 2:
		_fail("2★ hero heal event malformed: %s" % str(last_event))
		return false
	if bool(ncm2.has_acted_this_turn) or not ncm2.has_free_ability_used(HEAL_ABILITY):
		_fail("2★ 续杯 should mark used without consuming action")
		return false
	var queued: Array = _recording.entries_of("heal")
	if queued.is_empty() or absf(float(queued[queued.size() - 1].get("estimate", 0.0)) - 0.55) > 0.001:
		_fail("2★ hero heal should enqueue a heal presentation")
		return false
	await (queued[queued.size() - 1]["play"] as Callable).call()
	await process_frame
	var number = _find_fx_child("HealNumber")
	if number == null or str(number.text) != "+2":
		_fail("2★ hero heal should show +2 number")
		return false
	await _clear_fx_names(["HealFX", "HealNumber"])
	# 3★：非英雄回满。
	await _reset_board()
	var ncm3 = _add_unit("player", "p_ncm3", "nai_cha_mei", NCM_CELL, 3)
	var ally = _add_unit("player", "p_ally", "ink_blade", ALLY_CELL)
	if ncm3 == null or ally == null:
		return false
	var ally_max := int(ally.max_hp)
	ally.hp = ally_max - 7
	_main._sync_all()
	await process_frame
	_begin_recording()
	if not await _press_row_and_enter_targeting(NCM_CELL, "续杯"):
		return false
	gesture = _main._skill_target_gesture
	var ally_center: Vector2 = _board.cell_global_center(ALLY_CELL)
	gesture.press_at(ally_center)
	if not gesture.release_at(ally_center):
		_fail("3★ 续杯 should cast on the friendly piece")
		return false
	await process_frame
	await process_frame
	if int(ally.hp) != ally_max:
		_fail("3★ 续杯 should fully heal the non-hero ally (%d/%d)" % [int(ally.hp), ally_max])
		return false
	last_event = _state.heal_events[_state.heal_events.size() - 1]
	if int(last_event.get("healed", 0)) != 7 or int(last_event.get("star", 0)) != 3:
		_fail("3★ full heal event malformed: %s" % str(last_event))
		return false
	return true


func _check_heal_full_hp_feedback() -> bool:
	await _reset_board()
	var ncm = _add_unit("player", "p_ncm", "nai_cha_mei", NCM_CELL)
	var ally = _add_unit("player", "p_ally", "ink_blade", ALLY_CELL)
	if ncm == null or ally == null:
		return false
	_main._sync_all()
	await process_frame
	_begin_recording()
	var seq_before := int(_state.heal_seq)
	if not await _press_row_and_enter_targeting(NCM_CELL, "续杯"):
		return false
	var gesture = _main._skill_target_gesture
	var ally_center: Vector2 = _board.cell_global_center(ALLY_CELL)
	gesture.press_at(ally_center)
	if not gesture.release_at(ally_center):
		_fail("full HP ally should still be a legal 续杯 target")
		return false
	await process_frame
	await process_frame
	if int(_state.heal_seq) != seq_before + 1:
		_fail("full HP cast should record one heal event")
		return false
	var last_event: Dictionary = _state.heal_events[_state.heal_events.size() - 1]
	if str(last_event.get("type", "")) != "heal_unit" or int(last_event.get("healed", -1)) != 0:
		_fail("full HP cast should still succeed with healed=0: %s" % str(last_event))
		return false
	if not ncm.has_free_ability_used(HEAL_ABILITY):
		_fail("full HP cast still marks free_ability_used")
		return false
	var queued: Array = _recording.entries_of("heal")
	if queued.is_empty():
		_fail("full HP cast should still enqueue a short heal presentation")
		return false
	var entry: Dictionary = queued[queued.size() - 1]
	if absf(float(entry.get("estimate", 0.0)) - 0.25) > 0.001:
		_fail("full HP heal estimate should be 0.25s, got %f" % float(entry.get("estimate", 0.0)))
		return false
	var duration: float = (entry["play"] as Callable).call()
	if absf(duration - 0.25) > 0.001:
		_fail("full HP heal play duration should be 0.25s, got %f" % duration)
		return false
	await process_frame
	if _find_fx_child("HealFX") == null:
		_fail("full HP cast should still show the short light ring")
		return false
	if _find_fx_child("HealNumber") != null:
		_fail("full HP cast must not show a +N number")
		return false
	await _clear_fx_names(["HealFX", "HealNumber"])
	return true


func _check_heal_lock_and_flip() -> bool:
	await _reset_board()
	var ncm = _add_unit("player", "p_ncm", "nai_cha_mei", NCM_CELL)
	var ally = _add_unit("player", "p_ally", "ink_blade", ALLY_CELL)
	if ncm == null or ally == null:
		return false
	ally.hp = maxi(1, int(ally.max_hp) - 4)
	_main._sync_all()
	await process_frame
	_board.set_board_flip(true)
	_visuals._queue = _real_queue
	_recording.entries.clear()
	var result: Dictionary = _flow.use_ability("p_ncm", HEAL_ABILITY, "p_ally")
	if not bool(result.get("ok", false)):
		_fail("flipped heal cast failed: %s" % str(result))
		_board.set_board_flip(false)
		_visuals._queue = _recording
		return false
	_main._sync_all()
	await process_frame
	if not _visuals.is_busy() or not _board.is_locked():
		_fail("heal presentation should lock input while playing (busy=%s locked=%s)" % [
			str(_visuals.is_busy()), str(_board.is_locked())
		])
		_board.set_board_flip(false)
		_visuals._queue = _recording
		return false
	var healfx = _find_fx_child("HealFX")
	if healfx == null:
		_fail("flipped heal cast should attach HealFX")
		_board.set_board_flip(false)
		_visuals._queue = _recording
		return false
	var expected_center: Vector2 = healfx.get_global_transform().affine_inverse() \
		* _board.cell_global_center(ALLY_CELL)
	if healfx._center.distance_to(expected_center) > 0.5:
		_fail("flipped HealFX should use the flipped board center: %s vs %s" % [
			str(healfx._center), str(expected_center)
		])
		_board.set_board_flip(false)
		_visuals._queue = _recording
		return false
	if not await _wait_until(func() -> bool: return not _visuals.is_busy(), 3.0):
		_fail("heal presentation did not finish in time")
		_board.set_board_flip(false)
		_visuals._queue = _recording
		return false
	await process_frame
	if _board.is_locked():
		_fail("board should unlock when the heal presentation finishes")
		_board.set_board_flip(false)
		_visuals._queue = _recording
		return false
	_board.set_board_flip(false)
	await process_frame
	await process_frame
	_visuals._queue = _recording
	return true


func _check_turn_start_temp_gold() -> bool:
	await _reset_board()
	if str(_state.active_side) != "player":
		_fail("turn start check expects the player to be active")
		return false
	var enemy = _state.get_player("enemy")
	enemy.gold = 50
	enemy.temp_turn_gold = 0
	enemy.own_turn_index = 0
	var pang = _add_unit("enemy", "e_pang", "pang_zi", ENEMY_PANG_CELL)
	if pang == null:
		return false
	if int(pang.hp) != 6:
		_fail("enemy pang_zi should start at 6 HP, got %d" % int(pang.hp))
		return false
	_main._sync_all()
	await process_frame
	_begin_recording()
	var ended: Dictionary = _flow.director.end_turn()
	await process_frame
	if not bool(ended.get("ok", false)) or str(_state.active_side) != "enemy":
		_fail("end_turn failed or did not switch to enemy: %s" % str(ended))
		return false
	if int(pang.hp) != 3:
		_fail("enemy pang_zi should lose 3 HP at turn start (6 -> %d)" % int(pang.hp))
		return false
	if int(enemy.temp_turn_gold) != 1 or int(enemy.gold) != 101:
		_fail("enemy should gain 1 temp gold (gold=%d temp=%d)" % [
			int(enemy.gold), int(enemy.temp_turn_gold)
		])
		return false
	if int(_state.turn_start_seq) != 1 or _state.turn_start_events.size() != 1:
		_fail("expected one public turn_start event, got seq=%d events=%s" % [
			int(_state.turn_start_seq), str(_state.turn_start_events)
		])
		return false
	var event: Dictionary = _state.turn_start_events[0]
	if str(event.get("type", "")) != "self_damage_gold" \
			or str(event.get("side", "")) != "enemy" \
			or str(event.get("unit_id", "")) != "e_pang" \
			or str(event.get("ability_id", "")) != PANG_ABILITY \
			or int(event.get("star", 0)) != 1 or int(event.get("hp_cost", 0)) != 3 \
			or int(event.get("hp_before", 0)) != 6 or int(event.get("hp_after", 0)) != 3 \
			or int(event.get("gold_gain", 0)) != 1 or int(event.get("gold_after", 0)) != 101 \
			or int(event.get("temp_gold_after", 0)) != 1 \
			or typeof(event.get("cell", null)) != TYPE_DICTIONARY \
			or int(event["cell"].get("col", -1)) != ENEMY_PANG_CELL.x \
			or int(event["cell"].get("row", -1)) != ENEMY_PANG_CELL.y \
			or bool(event.get("died", true)) or event.size() != 13:
		_fail("turn_start event fields malformed: %s" % str(event))
		return false
	# 金币牌只显示当前金币 / 上限；不再显示「临时 +N」小字（temp>0 与 temp==0 呈现一致）。
	if str(_main._gold_purse._value.text) != "101":
		_fail("gold purse should show 101 including temp gold, got '%s'" % str(_main._gold_purse._value.text))
		return false
	if _purse_has_temp_text(_main._gold_purse) \
			or _main._gold_purse.has_method("set_temp_gold"):
		_fail("gold purse must not render 临时 +N anymore")
		return false
	# 记录队列：kind / estimate；播放挂载 FX 与飘字。
	var queued: Array = _recording.entries_of("turn_start")
	if queued.size() != 1:
		_fail("expected one queued turn_start presentation, got kinds=%s" % str(_recording.kinds()))
		return false
	var entry: Dictionary = queued[0]
	if absf(float(entry.get("estimate", 0.0)) - 0.60) > 0.001:
		_fail("turn_start estimate should be 0.60s")
		return false
	var duration: float = (entry["play"] as Callable).call()
	if absf(duration - 0.55) > 0.001:
		_fail("turn_start play duration mismatch: %f" % duration)
		return false
	await process_frame
	if _find_fx_child("TurnStartFx") == null:
		_fail("turn_start should attach TurnStartFx")
		return false
	var gold_label = _find_fx_child("TurnStartTempGold")
	if gold_label == null or str(gold_label.text) != "临 时 +1":
		_fail("turn_start should show 临 时 +1 popup")
		return false
	var dmg = _find_fx_child("DamageNumber")
	if dmg == null or str(dmg.text) != "-3":
		_fail("turn_start should show red -3 damage number")
		return false
	# 敌方胖子低血：棋盘视图与介绍框有效移动。
	var view = _board.unit_view("e_pang")
	if not is_instance_valid(view) or int(view.hp) != 3:
		_fail("enemy pang_zi board view should refresh to 3 HP")
		return false
	var info: Dictionary = await _hover_info(ENEMY_PANG_CELL)
	if _stat_row_value(info, "移动") != "3":
		_fail("low HP enemy pang_zi intro box should show 移动 3")
		return false
	await _clear_fx_names(["TurnStartFx", "TurnStartTempGold", "DamageNumber"])
	return true


func _check_turn_start_died_and_clear() -> bool:
	# 先让回合回到玩家手边（当前在敌方）。
	var ended: Dictionary = _flow.director.end_turn()
	await process_frame
	if not bool(ended.get("ok", false)) or str(_state.active_side) != "player":
		_fail("enemy end_turn should return the turn to player")
		return false
	var enemy = _state.get_player("enemy")
	if int(enemy.temp_turn_gold) != 0 or int(enemy.gold) != 100:
		_fail("end of enemy turn should clear temp gold (gold=%d temp=%d)" % [
			int(enemy.gold), int(enemy.temp_turn_gold)
		])
		return false
	if _purse_has_temp_text(_main._gold_purse):
		_fail("temp gold label must never render after temp gold is cleared")
		return false
	await _reset_board()
	enemy.gold = 50
	enemy.temp_turn_gold = 0
	enemy.own_turn_index = 0
	var pang = _add_unit("enemy", "e_pang_die", "pang_zi", ENEMY_PANG_DIE_CELL)
	if pang == null:
		return false
	pang.hp = 2
	_main._sync_all()
	await process_frame
	_begin_recording()
	ended = _flow.director.end_turn()
	await process_frame
	if not bool(ended.get("ok", false)) or str(_state.active_side) != "enemy":
		_fail("died-case end_turn failed: %s" % str(ended))
		return false
	if int(enemy.temp_turn_gold) != 1 or int(enemy.gold) != 101:
		_fail("pang_zi should still grant temp gold when it dies (gold=%d temp=%d)" % [
			int(enemy.gold), int(enemy.temp_turn_gold)
		])
		return false
	var events: Array = _state.turn_start_events
	if events.is_empty():
		_fail("died case should record a public turn_start event")
		return false
	var last_event: Dictionary = events[events.size() - 1]
	if str(last_event.get("unit_id", "")) != "e_pang_die" \
			or not bool(last_event.get("died", false)) \
			or int(last_event.get("hp_cost", 0)) != 3 or int(last_event.get("gold_gain", 0)) != 1:
		_fail("died turn_start event should have died=true and gold_gain=1: %s" % str(last_event))
		return false
	if _state.find_unit("e_pang_die") != null or str(_state.board.unit_at(ENEMY_PANG_DIE_CELL)) != "":
		_fail("pang_zi that died at turn start should be removed")
		return false
	var queued: Array = _recording.entries_of("turn_start")
	if queued.is_empty():
		_fail("died case should still enqueue a turn_start presentation")
		return false
	var entry: Dictionary = queued[queued.size() - 1]
	var duration: float = (entry["play"] as Callable).call()
	if duration <= 0.0:
		_fail("died turn_start play duration invalid")
		return false
	await process_frame
	var gold_label = _find_fx_child("TurnStartTempGold")
	if gold_label == null or str(gold_label.text) != "临 时 +1":
		_fail("died case must still show the temporary gold popup")
		return false
	if _purse_has_temp_text(_main._gold_purse):
		_fail("died case must not show 临时 +1 on the gold purse")
		return false
	await _clear_fx_names(["TurnStartFx", "TurnStartTempGold", "DamageNumber"])
	return true


func _check_turn_start_lock_serial() -> bool:
	# 回到玩家回合，再用真实队列验证回合开始表现串行 + 输入锁 + 解锁。
	var ended: Dictionary = _flow.director.end_turn()
	await process_frame
	if not bool(ended.get("ok", false)) or str(_state.active_side) != "player":
		_fail("turn should return to player before lock check")
		return false
	await _reset_board()
	var enemy = _state.get_player("enemy")
	enemy.gold = 50
	enemy.temp_turn_gold = 0
	var pang = _add_unit("enemy", "e_pang_lock", "pang_zi", ENEMY_PANG_LOCK_CELL)
	if pang == null:
		return false
	_main._sync_all()
	await process_frame
	_visuals._queue = _real_queue
	_recording.entries.clear()
	ended = _flow.director.end_turn()
	await process_frame
	if not bool(ended.get("ok", false)) or str(_state.active_side) != "enemy":
		_fail("lock-check end_turn failed: %s" % str(ended))
		_visuals._queue = _recording
		return false
	if not _visuals.is_busy() or not _board.is_locked():
		_fail("turn_start presentation should lock input while playing (busy=%s locked=%s)" % [
			str(_visuals.is_busy()), str(_board.is_locked())
		])
		_visuals._queue = _recording
		return false
	if _find_fx_child("TurnStartFx") == null or _find_fx_child("TurnStartTempGold") == null:
		_fail("real queue should play TurnStartFx and temp gold popup")
		_visuals._queue = _recording
		return false
	if not await _wait_until(func() -> bool: return not _visuals.is_busy(), 3.0):
		_fail("turn_start presentation did not finish in time")
		_visuals._queue = _recording
		return false
	await process_frame
	if _board.is_locked():
		_fail("board should unlock when the turn_start presentation finishes")
		_visuals._queue = _recording
		return false
	# sync 已对账：不重播。
	if _state.turn_start_events.size() > 0 and _visuals._turn_start_presentation._last_seq != int(_state.turn_start_seq):
		_fail("turn_start presentation cursor should match public seq")
		_visuals._queue = _recording
		return false
	_visuals._queue = _recording
	await _clear_fx_names(["TurnStartFx", "TurnStartTempGold", "DamageNumber"])
	return true


func _check_reset() -> bool:
	_visuals.reset()
	_visuals._queue = _real_queue
	var ts = _visuals._turn_start_presentation
	var hp = _visuals._heal_presentation
	if ts == null or hp == null:
		_fail("main_combat_visuals missing _turn_start_presentation / _heal_presentation")
		return false
	if int(ts._last_seq) != 0 or not ts._seen.is_empty():
		_fail("reset should clear turn_start presentation cursor / dedupe keys")
		return false
	if int(hp._last_seq) != 0 or not hp._seen.is_empty():
		_fail("reset should clear heal presentation cursor / dedupe keys")
		return false
	_visuals.check_turn_start(null)
	_visuals.check_heal(null)
	return true


func _fail(message: String) -> void:
	push_error("main pang zi nai cha mei check FAIL: " + message)
	print("main pang zi nai cha mei check FAIL: " + message)
	quit(1)
