extends SceneTree

## Headless check: 新棋子「保安」+ 通用关键词「反击」表现层 + 主场景接入（2026-12-28）。
## 覆盖：
## - 数据/徽记/印章：motif guard（墨盾+短棍）、counterattack 单字「反」（≠ 荆棘「棘」）、
##   顺序在 damage_cut 与 first_strike 之间、无上标数值；
## - S4-7：真实离屏 Control._draw 内直接调用 Emblems.draw("guard")（guard 矢量徽记保留作缺图回退；
##   真实 bao_an 已有 4 张外部插画，PieceArt.draw_board_token 命中图片令牌分支 + 「反」印章）；
## - 介绍框自动出「反击」+ 描述（traits + ConfigDB 词条，不硬编码棋子 id）；
## - 棋盘令牌 keywords 含 counterattack；普攻保安 → 公开 counterattack_events 1 条 12 字段、
##   反击表现入队（kind=counterattack，全锁：can_place_now=false / 棋盘锁 / HUD 禁用，设置例外）；
## - 被反击打死的攻击者视图先锁后播、队列空闲后移除；保安 HP 下降；攻击者 HP 归零；
## - 第二击（目涅减伤 → 反击 1 点，目标存活）seq 累积为 2、新事件入队不重播；
## - 重赛/新局 seq 回退清计数；reset 静默清空。
## 用法：godot --headless --path . -s tests/integration/main_counterattack_check.gd

const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const Emblems = preload("res://scripts/art/piece_emblems.gd")
const Stamps = preload("res://scripts/art/keyword_stamps.gd")
const PieceInfoBuilder = preload("res://scripts/ui/piece_info_builder.gd")
const PieceArt = preload("res://scripts/art/piece_art.gd")

const SCREEN := Vector2(1600, 1000)
const BAO_ID := "e_bao_counter_check"
const BAO_CELL := Vector2i(3, 4)
const PROBE_ID := "p_probe_counter_check"
const PROBE_CELL := Vector2i(3, 5)
const MU_ID := "p_mu_counter_check"
const MU_CELL := Vector2i(2, 4)


## S4-7：真实 CanvasItem 画布上的 guard 徽记绘制探针。
## 在引擎真实 `_draw()` 回调内直接调用 `Emblems.draw(..., "guard", ...)`（guard 矢量徽记保留作
## 缺图回退，由这里直接覆盖）与 `PieceArt.draw_board_token(...)`（真实 bao_an 已有 4 图，走图片
## 令牌分支画 token.png + 「反」印章）；headless 无真实帧缓冲，
## 以「_draw 被引擎调用 + Emblems.draw 完整返回（未早退/未崩）+ 调色板键齐全」为绘制证据，
## 若绘制内部任何脚本错误都会被 integration runner 的 SCRIPT ERROR 扫描判失败。
class GuardDrawProbe extends Control:
	const P_EMBLEMS := preload("res://scripts/art/piece_emblems.gd")
	const P_PIECE_ART := preload("res://scripts/art/piece_art.gd")

	var piece: Dictionary = {}
	var draws := 0
	var finished := false
	var palette_ok := false

	func _draw() -> void:
		draws += 1
		var pal: Dictionary = P_PIECE_ART.palette(piece, Color("#3f493f"))
		palette_ok = pal.has("ink") and pal.has("gold") and pal.has("seal") \
			and pal.has("accent") and pal.has("paper_deep")
		# 真实调用 guard 徽记（未知 motif 同场回落 blade，验证不崩）。
		P_EMBLEMS.draw(self, Vector2(80.0, 88.0), 48.0, "guard", pal)
		P_EMBLEMS.draw(self, Vector2(80.0, 88.0), 48.0, "__unknown_motif__", pal)
		# 统一绘制入口：真实 bao_an 令牌走图片令牌分支（token.png + 「反」关键词印章；guard 矢量仅缺图回退）。
		P_PIECE_ART.draw_board_token(
			self, Rect2(160.0, 20.0, 100.0, 100.0), piece, Color("#3f493f"),
			{"keywords": {"counterattack": 1}}
		)
		finished = true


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
	var flow = main._local_turn_flow
	var board = main._board
	var state = flow.director.state
	var config = main.get_node_or_null("/root/ConfigDB")
	if state == null or config == null:
		_fail("missing state / ConfigDB")
		return
	if str(state.active_side) != "player":
		_fail("player should start the turn")
		return
	if not _check_data_and_emblem(config):
		return
	if not await _check_guard_emblem_real_draw(host, config):
		return
	var bao = _add_unit(main, config, "enemy", BAO_ID, "bao_an", BAO_CELL)
	var probe = _add_unit(main, config, "player", PROBE_ID, "huge_root", PROBE_CELL)
	if bao == null or probe == null:
		return
	if int(bao.hp) != 12 or int(bao.atk) != 2 or int(probe.hp) != 2:
		_fail("unexpected probe stats: bao %d/%d probe %d" % [int(bao.hp), int(bao.atk), int(probe.hp)])
		return
	if not await _check_intro_and_token(main, board, config, state):
		return
	if not await _check_first_counterattack(main, board, state):
		return
	if not await _check_second_counterattack(main, board, config, state):
		return
	await _check_rematch_and_reset(main, flow, board)
	print("main counterattack check: OK")
	quit(0)


## 数据 + 徽记 + 印章：motif guard、counterattack 单字「反」且不压荆棘「棘」、顺序与无数值。
func _check_data_and_emblem(config) -> bool:
	var piece: Dictionary = config.get_piece("bao_an")
	if piece.is_empty():
		_fail("bao_an piece data missing")
		return false
	if Emblems.motif_for(piece) != "guard":
		_fail("bao_an must resolve to the guard motif, got '%s'" % Emblems.motif_for(piece))
		return false
	if piece.get("traits", []) != ["counterattack"]:
		_fail("bao_an traits must be [counterattack]")
		return false
	if str(Stamps.GLYPHS.get("counterattack", "")) != "反":
		_fail("counterattack glyph must be 反, got '%s'" % str(Stamps.GLYPHS.get("counterattack", "")))
		return false
	if str(Stamps.GLYPHS.get("thorns", "")) != "棘":
		_fail("thorns glyph must be 棘, got '%s'" % str(Stamps.GLYPHS.get("thorns", "")))
		return false
	if str(Stamps.GLYPHS.get("counterattack", "")) == str(Stamps.GLYPHS.get("thorns", "")):
		_fail("counterattack must not reuse the thorns glyph 棘")
		return false
	var cut_at := Stamps.ORDER.find("damage_cut")
	var counter_at := Stamps.ORDER.find("counterattack")
	var first_at := Stamps.ORDER.find("first_strike")
	if counter_at != cut_at + 1 or first_at != counter_at + 1:
		_fail("counterattack must sit between damage_cut and first_strike: %s" % str(Stamps.ORDER))
		return false
	if Stamps.shows_value("counterattack", 2):
		_fail("counterattack carries no numeric superscript")
		return false
	return true


## S4-7：`Emblems.draw(..., "guard", ...)` 真实画布调用（不是只断言 motif 字符串 / 源码文本）；
## 真实 bao_an 令牌已走图片分支，guard 矢量徽记保留作缺图回退，由本探针的直接调用覆盖。
func _check_guard_emblem_real_draw(host, config) -> bool:
	var piece: Dictionary = config.get_piece("bao_an")
	var probe := GuardDrawProbe.new()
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
	var palette_ok := probe.palette_ok
	host.remove_child(probe)
	probe.queue_free()
	if draws < 1:
		_fail("guard emblem probe _draw never ran on a real canvas")
		return false
	if not finished:
		_fail("Emblems.draw(guard) / draw_board_token did not finish inside a real _draw")
		return false
	if not palette_ok:
		_fail("piece_art palette keys missing for guard emblem draw")
		return false
	return true


## 介绍框（traits → 词条行 + 描述）+ 棋盘令牌 keywords 含 counterattack。
func _check_intro_and_token(main, board, config, state) -> bool:
	var info: Dictionary = PieceInfoBuilder.resolve(
		config, state, {"kind": "board", "unit_id": BAO_ID}, "player"
	)
	var rows: Array = info.get("trait_rows", [])
	if rows.size() != 1 or str(rows[0].get("name", "")) != "反击":
		_fail("piece info trait_rows must show 反击: %s" % str(rows))
		return false
	var desc := str(rows[0].get("desc", ""))
	if desc.find("受到伤害后") < 0 or desc.find("伤害来源") < 0:
		_fail("piece info counterattack description mismatch: '%s'" % desc)
		return false
	var view = board.unit_view(BAO_ID)
	if view == null or int(view.keywords.get("counterattack", 0)) <= 0:
		_fail("board token view must carry the counterattack keyword for the 反 seal")
		return false
	# 悬停真实棋盘格 → 介绍框显示（不硬编码棋子 id）。
	var tile = board._tiles[BAO_CELL.y * 8 + BAO_CELL.x]
	tile.mouse_entered.emit()
	await process_frame
	if not main._piece_info.is_showing():
		_fail("hovering bao_an cell should show the piece info panel")
		return false
	var shown: Dictionary = main._piece_info.current_info()
	var shown_rows: Array = shown.get("trait_rows", [])
	if shown_rows.is_empty() or str(shown_rows[0].get("name", "")) != "反击":
		_fail("hovered piece info must show 反击 trait row")
		return false
	tile.mouse_exited.emit()
	main._hide_piece_info()
	await process_frame
	return true


## 第一击：巨大根（hp2 atk2 rng1）普攻保安 → 保安 hp10 反击 2 点击杀巨大根。
func _check_first_counterattack(main, board, state) -> bool:
	var result: Dictionary = main._local_turn_flow.director.attack_unit(PROBE_ID, BAO_ID, BAO_CELL)
	if not bool(result.get("ok", false)):
		_fail("attack on bao_an should commit: %s" % str(result.get("error_code", "")))
		return false
	if int(state.counterattack_seq) != 1 or state.counterattack_events.size() != 1:
		_fail("expected exactly one counterattack event, got seq=%d size=%d" % [
			int(state.counterattack_seq), state.counterattack_events.size()
		])
		return false
	var event: Dictionary = state.counterattack_events[0]
	var expected := {
		"type": "counterattack", "attacker_id": BAO_ID, "target_id": PROBE_ID,
		"trigger": "attack", "cell": BAO_CELL, "target_cell": PROBE_CELL,
		"damage": 2, "hp_lost": 2, "blocked": false, "target_hp": 0,
		"reflected": 0, "ranged": true,
	}
	if event.size() != 12:
		_fail("counterattack event must have exactly 12 fields, got %s" % str(event.keys()))
		return false
	for key in expected:
		if event.get(key) != expected[key]:
			_fail("event.%s expected %s got %s" % [key, str(expected[key]), str(event.get(key))])
			return false
	if int(state.find_unit(BAO_ID).hp) != 10:
		_fail("bao_an should drop to 10 HP, got %d" % int(state.find_unit(BAO_ID).hp))
		return false
	if state.find_unit(PROBE_ID) != null:
		_fail("probe slain by the counterattack should be removed from state")
		return false
	# 反击表现入队 → 全锁（含 can_place_now / 棋盘锁 / HUD 按钮），设置/ESC 例外。
	if not main._combat_visuals.is_busy():
		_fail("counterattack should enter the combat presentation queue")
		return false
	if not board.is_locked() or main._guards.can_place_now():
		_fail("counterattack presentation must lock input (can_place_now=false)")
		return false
	var hud = main._current_hud()
	var end_turn_btn = hud.get("_button") if is_instance_valid(hud) else null
	if is_instance_valid(end_turn_btn) and not bool(end_turn_btn.disabled):
		_fail("HUD end-turn must be disabled during counterattack presentation")
		return false
	# 被反击打死的攻击者视图在 sync_board_units 之前被 hold 住（命中帧前还在）。
	if not is_instance_valid(board.unit_view(PROBE_ID)):
		_fail("dead attacker view must be held until the counterattack hit frame")
		return false
	main._open_settings()
	await process_frame
	if not main._settings.is_open():
		_fail("settings (ESC) must stay openable during counterattack lock")
		return false
	main._settings.close()
	await process_frame
	var presentation = main._combat_visuals._counterattack_presentation
	if int(presentation._last_seq) != 1 or presentation._seen.size() != 1:
		_fail("presentation should consume exactly one event (last_seq=%d seen=%d)" % [
			int(presentation._last_seq), presentation._seen.size()
		])
		return false
	if not await _wait_until(func() -> bool: return not main._combat_visuals.is_busy(), 3.0):
		_fail("counterattack presentation should finish within timeout")
		return false
	await process_frame
	if board.is_locked() or not main._guards.can_place_now():
		_fail("input lock should clear after the counterattack presentation")
		return false
	if is_instance_valid(board.unit_view(PROBE_ID)):
		_fail("dead attacker view should be removed after the queue sync")
		return false
	var bao_view = board.unit_view(BAO_ID)
	if bao_view == null or int(bao_view.hp) != 10:
		_fail("bao_an view HP should sync to 10 after the queue")
		return false
	return true


## 第二击：目涅（伤害 3，减伤 2）普攻保安 → 保安 hp7 反击 1 点（减伤后），目涅 hp8 存活。
func _check_second_counterattack(main, board, config, state) -> bool:
	var mu = _add_unit(main, config, "player", MU_ID, "mu_nie", MU_CELL)
	if mu == null:
		return false
	var result: Dictionary = main._local_turn_flow.director.attack_unit(MU_ID, BAO_ID, BAO_CELL)
	if not bool(result.get("ok", false)):
		_fail("mu_nie attack on bao_an should commit: %s" % str(result.get("error_code", "")))
		return false
	if int(state.counterattack_seq) != 2 or state.counterattack_events.size() != 2:
		_fail("second attack should append one cumulative counterattack event, seq=%d size=%d" % [
			int(state.counterattack_seq), state.counterattack_events.size()
		])
		return false
	var event: Dictionary = state.counterattack_events[1]
	if str(event.get("attacker_id", "")) != BAO_ID or str(event.get("target_id", "")) != MU_ID:
		_fail("second event must point from bao_an to mu_nie: %s" % str(event))
		return false
	if int(event.get("damage", 0)) != 1 or int(event.get("hp_lost", 0)) != 1 \
			or int(event.get("target_hp", -1)) != 8:
		_fail("damage_cut should reduce the counterattack to 1 (mu_nie 9->8): %s" % str(event))
		return false
	if int(state.find_unit(BAO_ID).hp) != 7 or int(state.find_unit(MU_ID).hp) != 8:
		_fail("HP mismatch after second hit: bao %d mu %d" % [
			int(state.find_unit(BAO_ID).hp), int(state.find_unit(MU_ID).hp)
		])
		return false
	var presentation = main._combat_visuals._counterattack_presentation
	if int(presentation._last_seq) != 2 or presentation._seen.size() != 2:
		_fail("presentation must consume the new slice only (last_seq=%d seen=%d)" % [
			int(presentation._last_seq), presentation._seen.size()
		])
		return false
	if not await _wait_until(func() -> bool: return not main._combat_visuals.is_busy(), 3.0):
		_fail("second counterattack presentation should finish within timeout")
		return false
	await process_frame
	var mu_view = board.unit_view(MU_ID)
	if mu_view == null or int(mu_view.hp) != 8:
		_fail("mu_nie view should show the counterattack damage (hp 8)")
		return false
	return true


## 重赛 / 新局：seq 回退清计数、公开事件与令牌/视图复位。
func _check_rematch_and_reset(main, flow, board) -> void:
	var presentation = main._combat_visuals._counterattack_presentation
	main._combat_visuals.reset()
	if int(presentation._last_seq) != 0 or not presentation._seen.is_empty():
		_fail("combat visuals reset must clear counterattack presentation counters")
		return
	# 重新触发一局后：新状态 seq 从 0 开始 → check 回退计数，不重播旧事件。
	if not flow.restart():
		_fail("local turn flow restart should succeed")
		return
	await process_frame
	var new_state = flow.director.state
	if new_state == null:
		_fail("restart should build a new match state")
		return
	if int(new_state.counterattack_seq) != 0 or not new_state.counterattack_events.is_empty():
		_fail("new match must start with empty counterattack events")
		return
	# 手动喂一次旧 seq（模拟未调 reset 的新局首帧）：check 见 seq 回退即复位。
	presentation._last_seq = 2
	presentation._seen["stale"] = true
	main._sync_all()
	if int(presentation._last_seq) != 0 or not presentation._seen.is_empty():
		_fail("seq regress on new match must reset presentation counters")
		return
	if board.unit_view(BAO_ID) != null:
		_fail("views from the previous match should be gone after restart sync")
		return


func _add_unit(main, config, side: String, unit_id: String, piece_id: String, cell: Vector2i):
	var state = main._current_match_state()
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, piece_id, config.get_piece(piece_id), side, cell, 1)
	unit.entered_board_this_turn = false
	unit.summoned_this_turn = false
	unit.has_acted_this_turn = false
	unit.entry_seq = state.next_entry_seq()
	if not state.board.place(unit_id, cell):
		_fail("failed to place %s at %s" % [unit_id, str(cell)])
		return null
	state.get_player(side).add_unit(unit)
	main._sync_all()
	return unit


func _wait_until(predicate: Callable, timeout := 2.0) -> bool:
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < int(timeout * 1000.0):
		if bool(predicate.call()):
			return true
		await process_frame
	return bool(predicate.call())


func _fail(message: String) -> void:
	push_error("main counterattack check FAIL: " + message)
	print("main counterattack check FAIL: " + message)
	quit(1)
