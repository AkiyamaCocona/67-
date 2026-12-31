extends SceneTree

## Headless check: 峰哥（feng_ge）+ 被动「援盾」（feng_ge_yundun）主场景接线
## （纯表现层 + 公开事件驱动；快照 format 36 顶层 divine_shield_seq / divine_shield_events，
## 无新命令 / 无新同步 signal / 无隐藏信息；客机按公开事件回放，不本地判定规则）。
## 覆盖：
## - peak 矢量徽记真实 Control._draw 探针（Emblems.draw + PieceArt.draw_board_token）；
## - 无外部 4 图，4 槽缺图回退矢量，启动缺图提醒含 feng_ge；
## - 技能栏「援盾」不可点击被动行（「被动 · 友方破盾」、无价签、无「未接入」、点击零副作用）；
## - 介绍框「圣盾」词条行 +「援盾」描述，不重复 passive_line；
## - divine_shield_echo 公开事件驱动轻金盾纹（TileEffects 层 z 7、不锁输入、不入表现队列、
##   新切片不重播、seq 回退 reset、180° 只翻格位不改绘制）；
## - format 36 快照捕获/校验/apply 兼容与客机镜像游标同步。
## 用法：godot --headless --path . -s tests/integration/main_feng_ge_check.gd

const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const StarRulesScript := preload("res://core/rules/star_rules.gd")
const Emblems := preload("res://scripts/art/piece_emblems.gd")
const PieceArt := preload("res://scripts/art/piece_art.gd")
const PieceArtAssets := preload("res://scripts/art/piece_art_assets.gd")
const EchoFx := preload("res://scripts/board/divine_shield_echo_fx.gd")
const EchoHelper := preload("res://scripts/ui/divine_shield_echo_skill_helper.gd")
const MatchSnapshot := preload("res://core/net/match_snapshot.gd")
const SnapshotFormat := preload("res://core/net/match_snapshot_format.gd")

const SCREEN := Vector2(1600, 1000)
const FENG_ID := "p_feng_1"
const ALLY_ID := "p_ally_1"
const FENG_CELL := Vector2i(3, 6)
const ALLY_CELL := Vector2i(4, 6)
const ABILITY_ID := "feng_ge_yundun"

var _main = null
var _flow = null
var _board = null
var _state = null
var _config = null


class PeakDrawProbe extends Control:
	var feng_ge: Dictionary = {}
	var faction_color := Color("#3f493f")
	var draws := 0
	var finished := false

	func _draw() -> void:
		var emblems = load("res://scripts/art/piece_emblems.gd")
		var piece_art = load("res://scripts/art/piece_art.gd")
		var pal: Dictionary = piece_art.palette(feng_ge, faction_color)
		emblems.draw(self, Vector2(60, 60), 48.0, "peak", pal)
		piece_art.draw_board_token(
			self, Rect2(140, 8, 100, 100), feng_ge, faction_color,
			{"star": 1, "keywords": {"divine_shield": 1}}
		)
		draws += 1
		finished = true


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
	if not await _check_peak_emblem_real_draw(host):
		return
	if not await _check_units_and_ui():
		return
	if not await _check_echo_events_and_fx():
		return
	if not await _check_format36_snapshot():
		return
	print("main feng ge check: OK")
	quit(0)


# --- setup helpers ----------------------------------------------------------

func _add_unit(side: String, unit_id: String, piece_id: String, cell: Vector2i):
	var piece: Dictionary = _config.get_piece(piece_id)
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, piece_id, piece, side, cell, 1)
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


func _echo_event(cell: Dictionary = {"col": 4, "row": 6}, index := 1) -> Dictionary:
	return {
		"type": "divine_shield_echo",
		"caster_id": FENG_ID if index == 1 else ALLY_ID,
		"caster_side": "player",
		"broken_unit_id": "player_hero",
		"broken_side": "player",
		"broken_cell": {"col": 0, "row": 7},
		"caster_cell": cell,
		"ability_id": ABILITY_ID,
	}


func _echo_fx_count() -> int:
	if not is_instance_valid(_board._fx_layer):
		return -1
	var count := 0
	for child in _board._fx_layer.get_children():
		if child is EchoFx:
			count += 1
	return count


# --- checks -----------------------------------------------------------------

func _check_peak_emblem_real_draw(host) -> bool:
	var piece: Dictionary = _config.get_piece("feng_ge")
	if piece.is_empty() or Emblems.motif_for(piece) != "peak":
		_fail("feng_ge data should resolve to peak motif: %s" % str(Emblems.motif_for(piece)))
		return false
	PieceArtAssets.clear_cache()
	var missing: Array = PieceArtAssets.missing_slots(piece)
	if missing != ["head", "shop_bg", "token", "full"]:
		_fail("feng_ge should fall back all four slots to vector: %s" % str(missing))
		return false
	var report := PieceArtAssets.missing_report({str(piece["id"]): piece})
	if report.size() != 1 or str(report[0]["id"]) != "feng_ge":
		_fail("missing-art report should include feng_ge")
		return false
	var probe := PeakDrawProbe.new()
	probe.feng_ge = piece
	probe.position = Vector2(8, 8)
	probe.size = Vector2(280, 140)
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
		_fail("peak emblem real _draw probe did not run (draws=%d finished=%s)" % [draws, str(finished)])
		return false
	return true


func _check_units_and_ui() -> bool:
	var feng = _add_unit("player", FENG_ID, "feng_ge", FENG_CELL)
	var ally = _add_unit("player", ALLY_ID, "pang_zi", ALLY_CELL)
	if feng == null or ally == null:
		return false
	await _main._sync_all()
	await process_frame
	var view = _board.unit_view(FENG_ID)
	if not is_instance_valid(view):
		_fail("board unit view missing for feng_ge")
		return false
	if str(view.piece.get("visual", {}).get("motif", "")) != "peak":
		_fail("board feng_ge view should carry the peak motif")
		return false
	var entries: Array = _main._skill_entries.piece_skill_entries(feng)
	var entry := _find_entry(entries, ABILITY_ID)
	if entry.is_empty() or str(entry.get("kind", "")) != "passive" \
			or not bool(entry.get("passive", false)) \
			or int(entry.get("cost", -1)) != 0 \
			or bool(entry.get("available", true)) \
			or str(entry.get("detail", "")) != EchoHelper.DETAIL_TEXT \
			or str(entry.get("name", "")) != "援盾" \
			or str(entry.get("desc", "")).contains("未接入"):
		_fail("passive entry malformed: %s" % str(entry))
		return false
	_right_click(_board.cell_global_rect(FENG_CELL).get_center())
	await process_frame
	if not _main._skill_menu.is_showing():
		_fail("right-clicking feng_ge should open its skill menu")
		return false
	var passive_idx := _row_index_by_name("援盾")
	if passive_idx < 0:
		_fail("skill menu should show the 援盾 passive row")
		return false
	var row = _main._skill_menu._rows[passive_idx]
	if not bool(row.passive) or int(_main._skill_menu.skill_cost_at(passive_idx)) != 0:
		_fail("援盾 row must be non-clickable with no gold cost")
		return false
	if str(row.detail) != "被动 · 友方破盾" or str(row.detail).contains("未接入"):
		_fail("援盾 row detail mismatch: '%s'" % str(row.detail))
		return false
	var gold_before := int(_state.get_player("player").gold)
	_main._skill_menu.press_skill(passive_idx)
	await process_frame
	if int(_state.get_player("player").gold) != gold_before:
		_fail("clicking the passive row must have zero side effects")
		return false
	var info: Dictionary = await _hover_info(FENG_CELL)
	if str(info.get("name", "")) != "峰哥" or str(info.get("skill_title", "")) != "援盾":
		_fail("intro box should show 峰哥 / 援盾: %s" % str(info))
		return false
	var skill_desc := str(info.get("skill_desc", ""))
	if not skill_desc.contains("失去圣盾") or not skill_desc.contains("获得圣盾"):
		_fail("intro box skill desc should describe 援盾: '%s'" % skill_desc)
		return false
	var trait_names: Array = []
	for trait_row in info.get("trait_rows", []):
		trait_names.append(str((trait_row as Dictionary).get("name", "")))
	if not trait_names.has("圣盾"):
		_fail("intro box should show 圣盾 trait row: %s" % str(trait_names))
		return false
	if str(info.get("passive_line", "")) != "":
		_fail("intro box must not duplicate the passive in passive_line")
		return false
	return true


func _check_echo_events_and_fx() -> bool:
	_state.divine_shield_events = []
	_state.divine_shield_seq = 0
	_main._combat_visuals.reset()
	_main._sync_all()
	await process_frame
	if _echo_fx_count() != 0:
		_fail("no echo fx before events")
		return false
	_state.divine_shield_events = [_echo_event()]
	_state.divine_shield_seq = 1
	_main._sync_all()
	await process_frame
	if _echo_fx_count() != 1:
		_fail("one echo event should spawn one light shield fx, got %d" % _echo_fx_count())
		return false
	if _main._combat_visuals.is_busy():
		_fail("echo fx must not lock input / enter the combat presentation queue")
		return false
	_main._sync_all()
	await process_frame
	if _echo_fx_count() != 1:
		_fail("re-syncing the same cumulative events must not replay echo fx")
		return false
	_state.divine_shield_events = [_echo_event(), _echo_event({"col": 5, "row": 6}, 2)]
	_state.divine_shield_seq = 2
	_main._sync_all()
	await process_frame
	if _echo_fx_count() != 2:
		_fail("only the new slice should spawn one additional fx, got %d" % _echo_fx_count())
		return false
	# 180° 只翻格位不改绘制：视角切换后格心映射变化，FX 跟随格心、不旋转「盾」字。
	_board.set_view_side("enemy")
	var echo_cell := Vector2i(5, 6)
	var expected_local: Vector2 = _board._fx_layer.get_global_transform().affine_inverse() \
		* _board.cell_global_center(echo_cell)
	var last_fx = _board._fx_layer.get_children()[-1]
	if not (last_fx is EchoFx) or (last_fx._center - expected_local).length() > 0.5:
		_fail("echo fx should follow flipped cell center without rotating its drawing")
		return false
	_board.set_view_side("player")
	# seq 回退（重赛 / 新局）清游标后重放。
	_state.divine_shield_events = []
	_state.divine_shield_seq = 0
	_main._sync_all()
	await process_frame
	_state.divine_shield_events = [_echo_event()]
	_state.divine_shield_seq = 1
	_main._sync_all()
	await process_frame
	if _echo_fx_count() != 3:
		_fail("seq rollback should reset echo cursor, got %d" % _echo_fx_count())
		return false
	return true


func _check_format36_snapshot() -> bool:
	var snapshot: Dictionary = MatchSnapshot.capture(_state, "player")
	if int(snapshot.get("format", 0)) != SnapshotFormat.FORMAT_VERSION:
		_fail("snapshot format mismatch: %s" % str(snapshot.get("format", 0)))
		return false
	if not MatchSnapshot.is_valid(snapshot):
		_fail("format 36 snapshot must pass validation")
		return false
	var events: Array = snapshot.get("divine_shield_events", [])
	if int(snapshot.get("divine_shield_seq", -1)) != events.size() \
			or events.size() != int(_state.divine_shield_seq):
		_fail("snapshot divine_shield_seq must equal events size and state seq")
		return false
	if not events.is_empty() and str((events[0] as Dictionary).get("type", "")) != "divine_shield_echo":
		_fail("snapshot divine_shield_events type mismatch")
		return false
	# 客机应用快照后本表现层按公开状态同步，不新增信号 / 不本地判定规则。
	var mirror = load("res://core/model/match_state.gd").new()
	mirror.setup(
		{
			"first_side": "player",
			"max_rounds": 30,
			"heroes": {"player": "h_p", "enemy": "h_e"},
			"star_scaling": {"hp": [1.0, 2.0, 4.0], "atk": [1.0, 2.0, 4.0]},
		},
		_config.heroes,
		_config.get_board("standard_8x8")
	)
	if not MatchSnapshot.apply(snapshot, mirror):
		_fail("format 36 snapshot apply failed")
		return false
	if int(mirror.divine_shield_seq) != int(_state.divine_shield_seq):
		_fail("mirror divine_shield_seq differs from host")
		return false
	# 客机新进程游标：只读镜像公开事件回放一次轻金盾纹（不本地判定规则）。
	var client_visuals = load("res://scripts/main_combat_visuals.gd").new()
	client_visuals.setup(_main)
	client_visuals.check_divine_shield_echo(mirror)
	await process_frame
	if _echo_fx_count() != 4:
		_fail("client mirror replaying public events should show echo fx, got %d" % _echo_fx_count())
		return false
	if client_visuals.is_busy():
		_fail("client echo replay must not lock input")
		return false
	return true


func _fail(message: String) -> void:
	push_error("main feng ge check FAIL: " + message)
	print("main feng ge check FAIL: " + message)
	quit(1)
