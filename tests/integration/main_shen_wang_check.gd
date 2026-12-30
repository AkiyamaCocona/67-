extends SceneTree

## Headless check: 肾王（shen_wang）主场景接线（2026-12-29；纯表现层 + 既有 end_turn 流程，
## 无新命令 / 快照字段 / signal / 隐藏信息）。
## 覆盖：
## - 外部 4 图已入库（2026-12-30）：`missing_slots` 空、head/shop_bg/token/full 纹理非 null、
##   `showcase_texture` 优先 full.png；真实棋盘令牌走图片令牌分支，`kidney` 矢量徽记由探针内
##   直接 `Emblems.draw("kidney")` 覆盖（缺图回退保留）；
## - 1★ 达标肾王（攻 6）+ 1★ 不达标肾王（攻 1）并排上盘；
## - 介绍框 skill_title=「补肾」+ 描述（6/18）非空、无重复 passive_line；
## - 技能栏被动行「补肾」：不可点击、无价签、短标「被动 · 回合结束」、无「未接入」；
##   点击零副作用；
## - 回合结束：达标肾王所属方 `gold_cap_bonus` +1，不达标肾王不叠加；
##   金币牌上限从 100 → 101（读 `_gold_purse._cap_label` / `_value`），下回合发放 101；
##   再一回合累计 102，敌方不受影响；
## - 金币上限总封顶 999：bonus 999 时金币牌显示 `999 / 999`（进度线非方孔钱），
##   回合开始发放按 `min(基础 + bonus, 999)` 封顶（bonus 998 + 达标肾王 +1 → 999 → 发放 999）。
## 用法：godot --headless --path . -s tests/integration/main_shen_wang_check.gd

const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const StarRulesScript := preload("res://core/rules/star_rules.gd")
const EconomyRulesScript := preload("res://core/rules/economy_rules.gd")
const Emblems := preload("res://scripts/art/piece_emblems.gd")
const PieceArt := preload("res://scripts/art/piece_art.gd")
const PieceArtAssets := preload("res://scripts/art/piece_art_assets.gd")
const GoldCapHelper := preload("res://scripts/ui/gold_cap_skill_helper.gd")

const SCREEN := Vector2(1600, 1000)
const SW_OK_ID := "p_shen_ok"
const SW_LOW_ID := "p_shen_low"
const SW_OK_CELL := Vector2i(1, 5)
const SW_LOW_CELL := Vector2i(2, 5)
const PASSIVE_ID := "shen_wang_gold_cap"

var _main = null
var _flow = null
var _board = null
var _state = null
var _config = null


class KidneyDrawProbe extends Control:
	var piece: Dictionary = {}
	var faction_color := Color("#3f493f")
	var draws := 0
	var finished := false

	func _draw() -> void:
		var emblems = load("res://scripts/art/piece_emblems.gd")
		var piece_art = load("res://scripts/art/piece_art.gd")
		var pal: Dictionary = piece_art.palette(piece, faction_color)
		emblems.draw(self, Vector2(70, 70), 48.0, "kidney", pal)
		piece_art.draw_board_token(
			self, Rect2(150, 10, 100, 100), piece, faction_color,
			{"star": 2, "keywords": {}}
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
	if not is_instance_valid(_main._gold_purse):
		_fail("main missing gold purse")
		return
	if not await _check_kidney_emblem_real_draw(host):
		return
	if not await _check_units_and_ui():
		return
	if not await _check_turn_end_bonus_and_gold_purse():
		return
	print("main shen wang check: OK")
	quit(0)


# --- setup helpers ----------------------------------------------------------

func _add_unit(side: String, unit_id: String, cell: Vector2i, star: int, bonuses: Dictionary = {}):
	var piece: Dictionary = _config.get_piece("shen_wang")
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, "shen_wang", piece, side, cell, star)
	unit.bonuses = bonuses.duplicate(true)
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


func _purse_text() -> String:
	return "%s %s" % [str(_main._gold_purse._value.text), str(_main._gold_purse._cap_label.text)]


# --- checks -----------------------------------------------------------------

func _check_kidney_emblem_real_draw(host) -> bool:
	var piece: Dictionary = _config.get_piece("shen_wang")
	if piece.is_empty() or Emblems.motif_for(piece) != "kidney":
		_fail("shen_wang data should resolve to kidney motif: %s" % str(Emblems.motif_for(piece)))
		return false
	PieceArtAssets.clear_cache()
	var missing: Array = PieceArtAssets.missing_slots(piece)
	if missing != []:
		_fail("shen_wang external 4-slot art should be installed, got missing=%s" % str(missing))
		return false
	var full_tex = PieceArtAssets.full_texture(piece)
	if PieceArtAssets.token_texture(piece) == null \
			or PieceArtAssets.shop_head_texture(piece) == null \
			or PieceArtAssets.shop_bg_texture(piece) == null \
			or full_tex == null:
		_fail("shen_wang external 4 textures must load (head/shop_bg/token/full)")
		return false
	if PieceArtAssets.showcase_texture(piece) != full_tex:
		_fail("shen_wang showcase texture should prefer dedicated full.png")
		return false
	# 真肾王令牌现走图片令牌分支；kidney 矢量徽记仍由下方探针内直接 Emblems.draw(..., "kidney", ...) 覆盖。
	var probe := KidneyDrawProbe.new()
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
		_fail("kidney emblem real _draw probe did not run (draws=%d finished=%s)" % [draws, str(finished)])
		return false
	return true


func _check_units_and_ui() -> bool:
	# 1★ 达标肾王：基础攻 1 + 永久加成 5 = 攻 6（阈值 6）；1★ 不达标肾王：基础攻 1。
	var ok_unit = _add_unit("player", SW_OK_ID, SW_OK_CELL, 1, {"atk": 5})
	var low_unit = _add_unit("player", SW_LOW_ID, SW_LOW_CELL, 1)
	if ok_unit == null or low_unit == null:
		return false
	if int(ok_unit.atk) != 6 or int(low_unit.atk) != 1:
		_fail("setup atk mismatch: ok=%d low=%d" % [int(ok_unit.atk), int(low_unit.atk)])
		return false
	await _main._sync_all()
	await process_frame
	var view = _board.unit_view(SW_OK_ID)
	if not is_instance_valid(view):
		_fail("board unit view missing for shen_wang")
		return false
	if str(view.piece.get("visual", {}).get("motif", "")) != "kidney":
		_fail("board shen_wang view should carry the kidney motif")
		return false
	if PieceArtAssets.token_texture(view.piece) == null:
		_fail("board shen_wang view should use image token branch (token.png present)")
		return false
	# 技能栏被动行（整条链：核心识别 → 条目 → 菜单行）。
	var entries: Array = _main._skill_entries.piece_skill_entries(ok_unit)
	var entry := _find_entry(entries, PASSIVE_ID)
	if entry.is_empty() or str(entry.get("kind", "")) != "passive" \
			or not bool(entry.get("passive", false)) \
			or int(entry.get("cost", -1)) != 0 \
			or bool(entry.get("available", true)) \
			or str(entry.get("detail", "")) != GoldCapHelper.DETAIL_TEXT \
			or str(entry.get("name", "")) != "补肾" \
			or str(entry.get("desc", "")).contains("未接入"):
		_fail("passive entry malformed: %s" % str(entry))
		return false
	_right_click(_board.cell_global_rect(SW_OK_CELL).get_center())
	await process_frame
	if not _main._skill_menu.is_showing():
		_fail("right-clicking shen_wang should open its skill menu")
		return false
	var passive_idx := _row_index_by_name("补肾")
	if passive_idx < 0:
		_fail("skill menu should show the 补肾 passive row")
		return false
	var row = _main._skill_menu._rows[passive_idx]
	if not bool(row.passive) or int(_main._skill_menu.skill_cost_at(passive_idx)) != 0:
		_fail("补肾 row must be non-clickable with no gold cost")
		return false
	if str(row.detail) != "被动 · 回合结束" or str(row.detail).contains("未接入"):
		_fail("补肾 row detail mismatch: '%s'" % str(row.detail))
		return false
	var gold_before := int(_state.get_player("player").gold)
	_main._skill_menu.press_skill(passive_idx)
	await create_timer(0.30).timeout
	await process_frame
	if int(_state.get_player("player").gold) != gold_before \
			or int(_state.get_player("player").gold_cap_bonus) != 0:
		_fail("clicking the passive row must have zero side effects")
		return false
	# 介绍框：技能区显示补肾 + 描述；不重复写 passive_line。
	var info: Dictionary = await _hover_info(SW_OK_CELL)
	if str(info.get("name", "")) != "肾王" or str(info.get("skill_title", "")) != "补肾":
		_fail("intro box should show 肾王 / 补肾: %s" % str(info))
		return false
	var skill_desc := str(info.get("skill_desc", ""))
	if not skill_desc.contains("6") or not skill_desc.contains("18") or skill_desc == "暂无":
		_fail("intro box skill desc should carry thresholds 6/18: '%s'" % skill_desc)
		return false
	if str(info.get("passive_line", "")) != "":
		_fail("intro box must not duplicate the passive in passive_line: '%s'" % str(info.get("passive_line", "")))
		return false
	await process_frame
	return true


func _check_turn_end_bonus_and_gold_purse() -> bool:
	var player = _state.get_player("player")
	var enemy = _state.get_player("enemy")
	player.gold = 100
	player.gold_cap_bonus = 0
	enemy.gold_cap_bonus = 0
	_main._sync_gold()
	await process_frame
	if _purse_text() != "100 / 100":
		_fail("initial gold purse should read 100 / 100, got '%s'" % _purse_text())
		return false
	# 第一轮：玩家回合结束 → 只有达标肾王触发 (+1)。
	var ended: Dictionary = _flow.director.end_turn()
	await process_frame
	if not bool(ended.get("ok", false)) or str(_state.active_side) != "enemy":
		_fail("player end_turn failed: %s active=%s" % [str(ended), str(_state.active_side)])
		return false
	if int(player.gold_cap_bonus) != 1:
		_fail("qualified shen_wang should raise gold_cap_bonus by 1 (non-qualified excluded), got %d" % int(player.gold_cap_bonus))
		return false
	if int(enemy.gold_cap_bonus) != 0:
		_fail("enemy gold_cap_bonus must stay 0, got %d" % int(enemy.gold_cap_bonus))
		return false
	if EconomyRulesScript.gold_cap_for_player(_main._economy, player) != 101:
		_fail("player cap should be 101 after bonus +1")
		return false
	# 敌方回合结束 → 回到玩家回合：回合开始按上限 101 发放金币。
	ended = _flow.director.end_turn()
	await process_frame
	if str(_state.active_side) != "player":
		_fail("turn should return to player after enemy end_turn")
		return false
	if int(player.gold) != 101:
		_fail("next player turn should grant 101 gold with bonus +1, got %d" % int(player.gold))
		return false
	if _purse_text() != "101 / 101":
		_fail("gold purse should read 101 / 101 after turn start, got '%s'" % _purse_text())
		return false
	if bool(_main._gold_purse._uses_pips):
		_fail("cap 101 should use the progress bar, not pips")
		return false
	# 当前金币 100、上限 101：金币牌显示 100 / 101（上限计入 bonus）。
	player.gold = 100
	_main._sync_gold()
	await process_frame
	if _purse_text() != "100 / 101":
		_fail("gold purse should read 100 / 101 with bonus +1, got '%s'" % _purse_text())
		return false
	# 第二轮：玩家回合结束 → 达标肾王再 +1（累计 2）；不达标肾王仍不加。
	ended = _flow.director.end_turn()
	await process_frame
	if int(player.gold_cap_bonus) != 2:
		_fail("second turn end should accumulate to 2, got %d" % int(player.gold_cap_bonus))
		return false
	ended = _flow.director.end_turn()
	await process_frame
	if str(_state.active_side) != "player" or int(player.gold) != 102:
		_fail("third player turn should grant 102 gold, got %d (active=%s)" % [
			int(player.gold), str(_state.active_side)
		])
		return false
	if _purse_text() != "102 / 102":
		_fail("gold purse should read 102 / 102 after cumulative bonus, got '%s'" % _purse_text())
		return false
	# 金币上限总封顶 999：展示与发放都不超过 999。
	player.gold_cap_bonus = 999
	player.gold = 999
	_main._sync_gold()
	await process_frame
	if EconomyRulesScript.gold_cap_for_player(_main._economy, player) != 999:
		_fail("gold cap should clamp to 999 for bonus 999")
		return false
	if _purse_text() != "999 / 999":
		_fail("gold purse should read 999 / 999 at cap, got '%s'" % _purse_text())
		return false
	if bool(_main._gold_purse._uses_pips):
		_fail("cap 999 should use the progress bar, not pips")
		return false
	# bonus 998 + 达标肾王（+1）→ 999；下回合开始发放封顶 999 而非 1098。
	player.gold_cap_bonus = 998
	player.gold = 0
	_main._sync_gold()
	await process_frame
	ended = _flow.director.end_turn()
	await process_frame
	if not bool(ended.get("ok", false)):
		_fail("cap check player end_turn failed: %s" % str(ended))
		return false
	if int(player.gold_cap_bonus) != 999:
		_fail("bonus 998 + qualified shen_wang should clamp to 999, got %d" % int(player.gold_cap_bonus))
		return false
	ended = _flow.director.end_turn()
	await process_frame
	if str(_state.active_side) != "player" or int(player.gold) != 999:
		_fail("turn start with bonus 999 should grant 999, got gold=%d active=%s" % [
			int(player.gold), str(_state.active_side)
		])
		return false
	if _purse_text() != "999 / 999":
		_fail("gold purse should read 999 / 999 after clamped turn start, got '%s'" % _purse_text())
		return false
	return true


func _fail(message: String) -> void:
	push_error("main shen wang check FAIL: " + message)
	print("main shen wang check FAIL: " + message)
	quit(1)
