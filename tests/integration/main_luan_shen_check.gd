extends SceneTree

## Headless 主场景检查：卵神 `luan_shen` 表现层。
## 覆盖：
## - motif egg_stone 走专属水墨蛋+灰岩（商店/棋盘/介绍框共用同一 motif 分发）；
## - 技能栏两被动行（不可点击、无价签、不显示「未接入」），召唤失调不影响显示；
## - 介绍框 passive_line 显示两被动文本；
## - 公开 coinflip_events 到达 → 铜钱动画入队、输入全锁（棋盘/商店/HUD），设置/ESC 例外；
## - 令牌形变（P0–P3 时间轴）：0.62–0.72 形变至峰（0.72 morph_t=1.0）、0.94 复原、不动 Control 变换 / 语义边框；
## - 180° 只翻格位、铜钱/文字/裂纹不旋转；队列空闲自动恢复；reset 静默清空（含形变复原）。
## 用法：godot --headless --path . -s tests/integration/main_luan_shen_check.gd

const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const Emblems = preload("res://scripts/art/piece_emblems.gd")
const PieceArt = preload("res://scripts/art/piece_art.gd")
const PieceArtAssets = preload("res://scripts/art/piece_art_assets.gd")
const CoinHelper = preload("res://scripts/ui/coin_flip_skill_helper.gd")
const CoinFlipFx = preload("res://scripts/board/coin_flip_fx.gd")

const SCREEN := Vector2(1600, 1000)
const LUAN_ID := "p_luan_shen_check"
const LUAN_CELL := Vector2i(2, 5)

## 模拟权威快照的公开字段（coder-net 尚未落地 MatchState 字段时也能独立验证表现层）。
class FakeCoinState extends RefCounted:
	var coinflip_seq := 0
	var coinflip_events: Array = []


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
	var board = main._board
	var config = main.get_node_or_null("/root/ConfigDB")
	if config == null:
		_fail("missing ConfigDB")
		return
	var state = main._current_match_state()
	if state == null:
		_fail("missing match state")
		return

	if not await _check_motif_and_ui(main, board, config, state):
		return
	if not await _check_coinflip_and_morph(main, board):
		return
	await _check_shrink_reset_and_flip(main, board)

	print("main luan shen check: OK")
	quit(0)


## 1) motif 分发 + 技能栏被动行 + 介绍框 passive_line。
func _check_motif_and_ui(main, board, config, state) -> bool:
	var piece: Dictionary = config.get_piece("luan_shen")
	if piece.is_empty():
		_fail("luan_shen piece data missing")
		return false
	if Emblems.motif_for(piece) != "egg_stone":
		_fail("egg_stone motif must resolve to the dedicated emblem")
		return false
	if not Emblems.supports_coin_flip_morph("egg_stone"):
		_fail("egg_stone must opt into coin flip morph by motif")
		return false
	# 外部插画 4 槽位已落位：有图路径（token.png 存在）也必须带形变叠加（不能静默丢失）。
	PieceArtAssets.clear_cache()
	if not PieceArtAssets.missing_slots(piece).is_empty():
		_fail("luan_shen four art slots must be complete: %s" % str(PieceArtAssets.missing_slots(piece)))
		return false
	if PieceArtAssets.token_texture(piece) == null or PieceArtAssets.shop_head_texture(piece) == null \
			or PieceArtAssets.shop_bg_texture(piece) == null or PieceArtAssets.full_texture(piece) == null:
		_fail("luan_shen head/token/shop_bg/full textures must load")
		return false
	var unit = _add_unit(main, config, state, LUAN_CELL)
	if unit == null:
		return false
	_right_click(main, board.cell_global_rect(LUAN_CELL).get_center())
	await process_frame
	if not main._skill_menu.is_showing():
		_fail("right-clicking luan_shen should open its skill menu")
		return false
	var out_idx := _name_index(main, "以石击卵？")
	var in_idx := _name_index(main, "以卵击石？")
	if out_idx < 0 or in_idx < 0:
		_fail("skill menu must show both passives")
		return false
	for idx in [out_idx, in_idx]:
		var row = main._skill_menu._rows[idx]
		var skill: Dictionary = main._skill_menu._skills[idx]
		if not bool(row.passive) or bool(skill.get("available", true)):
			_fail("passive row must be non-clickable")
			return false
		if int(main._skill_menu.skill_cost_at(idx)) != 0:
			_fail("passive row must have no gold cost")
			return false
		if str(row.detail) != CoinHelper.DETAIL_TEXT:
			_fail("passive row detail should be 被动 · 抛硬币, got '%s'" % str(row.detail))
			return false
		if str(row.detail).contains("未接入"):
			_fail("passive row must never show 未接入")
			return false
	# 召唤失调（新上阵）不影响被动行显示：仅为表现，不判规则。
	unit.entered_board_this_turn = true
	main._close_skill_menu(false)
	main._sync_all()
	await process_frame
	_right_click(main, board.cell_global_rect(LUAN_CELL).get_center())
	await process_frame
	if _name_index(main, "以石击卵？") < 0 or _name_index(main, "以卵击石？") < 0:
		_fail("passive rows must survive summoning sickness")
		return false
	main._close_skill_menu(false)
	var info := await _hover_info(main, board, LUAN_CELL)
	var passive_line := str(info.get("passive_line", ""))
	if passive_line.find("以石击卵？") < 0 or passive_line.find("以卵击石？") < 0:
		_fail("piece info passive_line must list both passives: '%s'" % passive_line)
		return false
	return true


## 2) 公开抛币事件 → 入队 + 全锁 + 设置例外 + 180° 不旋转 + grow 形变峰值/复原。
func _check_coinflip_and_morph(main, board) -> bool:
	var coin_state := FakeCoinState.new()
	coin_state.coinflip_events = [_event("coin_flip_out", LUAN_ID, "e_target", "heads", 3, 1)]
	coin_state.coinflip_seq = 1
	main._combat_visuals.check_coinflip(coin_state)
	await process_frame
	if not main._combat_visuals.is_busy():
		_fail("coin flip event should enter the presentation queue")
		return false
	if not board.is_locked():
		_fail("coin flip presentation must lock the board")
		return false
	if main._guards.can_place_now():
		_fail("can_place_now must be false during coin flip presentation")
		return false
	if not _has_named_child_in_layer(board, "CoinFlipFX"):
		_fail("coin flip FX should be attached to the board effects layer")
		return false
	var hud = main._current_hud()
	var end_turn_btn = hud.get("_button") if is_instance_valid(hud) else null
	if is_instance_valid(end_turn_btn) and not bool(end_turn_btn.disabled):
		_fail("HUD end-turn must be disabled during coin flip presentation")
		return false
	# 设置 / ESC 例外：表现期间仍可打开/关闭设置。
	main._open_settings()
	await process_frame
	if not main._settings.is_open():
		_fail("settings (ESC) must remain openable during coin flip lock")
		return false
	main._settings.close()
	await process_frame
	# 180° 只翻格位：铜钱节点自身不旋转（贴图/文字始终正向）。
	var fx: Node = _find_named(board, "CoinFlipFX")
	if fx == null:
		_fail("coin flip FX node missing")
		return false
	if absf(fx.rotation) > 0.001:
		_fail("coin flip FX must not rotate with the 180° view flip")
		return false
	# 形变关键时间点（纯函数直断，不依赖轮询命中窄峰）：0.62 仍 0；0.72 峰值 1.0；0.94 复原 0。
	if absf(CoinFlipFx.morph_t_at(0.62)) > 0.0001:
		_fail("morph_t at 0.62 should be 0, got %.4f" % CoinFlipFx.morph_t_at(0.62))
		return false
	if absf(CoinFlipFx.morph_t_at(0.72) - 1.0) > 0.0001:
		_fail("morph_t at 0.72 should peak at 1.0, got %.4f" % CoinFlipFx.morph_t_at(0.72))
		return false
	if absf(CoinFlipFx.morph_t_at(0.94)) > 0.0001:
		_fail("morph_t at 0.94 should be restored to 0, got %.4f" % CoinFlipFx.morph_t_at(0.94))
		return false
	var ramp_t: float = CoinFlipFx.morph_t_at(0.67)
	if ramp_t <= 0.0 or ramp_t >= 1.0:
		_fail("morph_t at 0.67 should ramp between 0 and 1, got %.4f" % ramp_t)
		return false
	var restore_t: float = CoinFlipFx.morph_t_at(0.83)
	if restore_t <= 0.0 or restore_t >= 1.0:
		_fail("morph_t at 0.83 should still ease back between 0 and 1, got %.4f" % restore_t)
		return false
	# 运行期轮询令牌视图观察实际形变（0.62–0.94 窗口内应可采到；不再要求命中 0.99 窄峰）。
	var view = board.unit_view(LUAN_ID)
	if view == null or not view.has_method("coin_flip_morph_strength"):
		_fail("board luan_shen view missing coin flip morph state")
		return false
	var scale_before: Vector2 = view.scale
	var max_t := 0.0
	var peak_kind := ""
	var peak_scale := scale_before
	var peak_opts: Dictionary = {}
	var start := Time.get_ticks_msec()
	# 单条铜钱表现 1.35s（DURATION 1.35），轮询窗口留足余量 4500ms。
	while main._combat_visuals.is_busy() and Time.get_ticks_msec() - start < 4500:
		var strength: float = float(view.coin_flip_morph_strength())
		if strength > max_t:
			max_t = strength
			peak_kind = str(view.coin_flip_morph_kind)
			peak_scale = view.scale
			peak_opts = view.coin_flip_morph_opts()
		await process_frame
	if max_t <= 0.0:
		_fail("coin flip morph should be observable during 0.62–0.94s (max=%.3f)" % max_t)
		return false
	if peak_kind != "grow":
		_fail("×3 coin flip should grow morph, got '%s'" % peak_kind)
		return false
	if peak_scale != scale_before:
		_fail("morph must not change Control.scale (hover/hit conflict)")
		return false
	# 有图路径真实有效：令牌视图使用 token.png，形变期选项经 piece_art 解析非空且 grow 不缩放图片。
	if PieceArtAssets.token_texture(view.piece) == null:
		_fail("board token view must render token.png (image path) during morph")
		return false
	var peak_resolved: Dictionary = PieceArt.coin_flip_morph_options(view.piece, peak_opts)
	if str(peak_resolved.get("kind", "")) != "grow" \
			or float(peak_resolved.get("t", 0.0)) <= 0.0:
		_fail("image token view must pass grow morph opts into piece_art while morphing")
		return false
	if absf(PieceArt.token_morph_scale_for(view.piece, peak_opts) - 1.0) > 0.001:
		_fail("grow morph must not scale the image token")
		return false
	if view.coin_flip_morph_active():
		_fail("morph must be fully restored by 0.94s / queue idle")
		return false
	await process_frame
	if board.is_locked():
		_fail("input lock should clear after coin flip presentation")
		return false
	if not main._guards.can_place_now():
		_fail("can_place_now should recover after coin flip presentation")
		return false
	return true


## 3) 缩小态（÷3）形变 + 180° 翻转下不旋转 + reset 静默清空并复原形变。
func _check_shrink_reset_and_flip(main, board) -> void:
	board.set_board_flip(true)
	main._sync_all()
	await process_frame
	var shrink_state := FakeCoinState.new()
	shrink_state.coinflip_events = [_event("coin_flip_in", LUAN_ID, "e_attacker", "tails", 1, 3)]
	# 递增 seq（2）：不依赖中间 _sync_all 用真实 state seq=0 触发的隐式 reset，去掉隐性依赖。
	shrink_state.coinflip_seq = 2
	main._combat_visuals.check_coinflip(shrink_state)
	await process_frame
	var fx: Node = _find_named(board, "CoinFlipFX")
	if fx == null:
		_fail("shrink coin flip FX node missing")
		return
	if absf(fx.rotation) > 0.001:
		_fail("flipped view: coin flip FX must stay upright")
		return
	var view = board.unit_view(LUAN_ID)
	var max_t := 0.0
	var peak_kind := ""
	var peak_opts: Dictionary = {}
	var start := Time.get_ticks_msec()
	while main._combat_visuals.is_busy() and Time.get_ticks_msec() - start < 4500:
		if is_instance_valid(view) and view.has_method("coin_flip_morph_strength"):
			var strength: float = float(view.coin_flip_morph_strength())
			if strength > max_t:
				max_t = strength
				peak_kind = str(view.coin_flip_morph_kind)
				peak_opts = view.coin_flip_morph_opts()
		await process_frame
	if max_t <= 0.0 or peak_kind != "shrink":
		_fail("÷3 coin flip should shrink morph during 0.62–0.94s window (max=%.3f kind=%s)" % [
			max_t, peak_kind
		])
		return
	if is_instance_valid(view) and PieceArtAssets.token_texture(view.piece) != null:
		var peak_scale: float = PieceArt.token_morph_scale_for(view.piece, {"kind": "shrink", "t": 1.0})
		if peak_scale < 0.962 or peak_scale > 0.968:
			_fail("image token shrink morph peak should contract to ~0.965, got %.4f" % peak_scale)
			return
		var shrink_scale: float = PieceArt.token_morph_scale_for(view.piece, peak_opts)
		var sample_t := clampf(float(peak_opts.get("t", 0.0)), 0.0, 1.0)
		var expected_scale: float = 1.0 - (1.0 - peak_scale) * sample_t
		if absf(shrink_scale - expected_scale) > 0.001:
			_fail("image token shrink morph scale at sampled t=%.3f should be ~%.4f, got %.4f" % [
				sample_t, expected_scale, shrink_scale
			])
			return
	if is_instance_valid(view) and view.coin_flip_morph_active():
		_fail("shrink morph must be restored after presentation")
		return
	# 重赛/返回大厅静默清空：动画进行中 reset → FX 取消 + 形变复原 + 计数清零。
	var running := FakeCoinState.new()
	running.coinflip_events = [_event("coin_flip_out", LUAN_ID, "e_target", "tails", 1, 3)]
	# 递增 seq（3）：必须大于上一条 2 才进入新事件，不依赖隐式 reset。
	running.coinflip_seq = 3
	main._combat_visuals.check_coinflip(running)
	await process_frame
	if not main._combat_visuals.is_busy():
		_fail("second shrink event should be playing before reset")
		return
	main._combat_visuals.reset()
	await process_frame
	if _has_named_child_in_layer(board, "CoinFlipFX"):
		_fail("reset should cancel any running coin flip FX")
		return
	if is_instance_valid(view) and view.coin_flip_morph_active():
		_fail("reset must clear morph on the token view")
		return
	if main._combat_visuals.is_busy():
		_fail("reset should clear the presentation queue")
		return
	board.set_board_flip(false)


func _event(
	type: String, caster_id: String, other_id: String, result: String, num: int, den: int
) -> Dictionary:
	var source_id := caster_id if type == "coin_flip_out" else other_id
	var target_id := other_id if type == "coin_flip_out" else caster_id
	return {
		"type": type, "caster_id": caster_id, "source_id": source_id, "target_id": target_id,
		"result": result, "multiplier_num": num, "multiplier_den": den,
		"damage_before": 6, "damage_after": 18, "cell": {"col": LUAN_CELL.x, "row": LUAN_CELL.y},
	}


func _add_unit(main, config, state, cell: Vector2i):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(
		LUAN_ID, "luan_shen", config.get_piece("luan_shen"), "player", cell, 1
	)
	unit.entry_seq = state.next_entry_seq()
	if not state.board.place(LUAN_ID, cell):
		_fail("failed to place luan_shen at %s" % str(cell))
		return null
	state.get_player("player").add_unit(unit)
	main._sync_all()
	return unit


func _name_index(main, skill_name: String) -> int:
	for i in main._skill_menu.skill_button_count():
		if main._skill_menu.skill_name_at(i) == skill_name:
			return i
	return -1


func _right_click(main, position: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = true
	event.position = position
	event.global_position = position
	main._input(event)


func _hover_info(main, board, cell: Vector2i) -> Dictionary:
	main._close_skill_menu(false)
	main._sync_all()
	await process_frame
	board._tiles[cell.y * 8 + cell.x].mouse_entered.emit()
	await process_frame
	var result: Dictionary = {}
	if main._piece_info.is_showing():
		result = main._piece_info.current_info().duplicate(true)
	board._tiles[cell.y * 8 + cell.x].mouse_exited.emit()
	return result


func _find_named(node, fragment: String) -> Node:
	if not is_instance_valid(node):
		return null
	for child in node.get_children():
		if child.name.contains(fragment):
			return child
		var found: Node = _find_named(child, fragment)
		if found != null:
			return found
	return null


func _has_named_child_in_layer(board, fragment: String) -> bool:
	var layer = board.get_node_or_null("TileEffects")
	return is_instance_valid(layer) and _find_named(layer, fragment) != null


func _fail(message: String) -> void:
	push_error("main luan shen check FAIL: " + message)
	print("main luan shen check FAIL: " + message)
	quit(1)
