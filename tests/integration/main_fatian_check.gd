extends SceneTree

## Headless check: 猴哥 3★ 强化「法天象地」表现层 + 主场景接入（2026-12-19）。
## 覆盖：
## - 技能栏同一按钮随形态切「释放(3金)」/「变回(0金)」，绝不显示「未接入」；
## - 整块法相视图跨 3×3、fatian.png 整块大图、中心 HP/ATK 只画一次、中心令牌不再重复画；
## - 绿格半透明金色描边（不填充）、40 格红框准星只做显示；
## - 切换动画 2.4s 四段 / 变回 0.9s 反向，进程驱动（不依赖 Tween），入表现队列并锁输入；
## - 介绍框 fatian_line；不做「法」状态印章；重赛 reset 静默清理。
## 用法：godot --headless --path . -s tests/integration/main_fatian_check.gd

const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const FatianDataScript = preload("res://core/rules/fatian_rules_data.gd")
const FatianRulesScript = preload("res://core/rules/fatian_rules.gd")
const FatianFormViewScript = preload("res://scripts/board/fatian_form_view.gd")
const ArtScript = preload("res://scripts/art/fatian_art.gd")
const BadgeArtScript = preload("res://scripts/art/fatian_badge_art.gd")
const FrameArtScript = preload("res://scripts/art/fatian_frame_art.gd")
const KeywordsScript = preload("res://scripts/art/keyword_stamps.gd")
const ActiveGlowScript = preload("res://scripts/art/active_glow.gd")
const PieceArtAssets = preload("res://scripts/art/piece_art_assets.gd")
const StarRulesScript = preload("res://core/rules/star_rules.gd")
## 敌方攻击法天象地按悬停 footprint 格判定（用户 2026-12-20 拍板）。
const AttackGestureScript = preload("res://scripts/match/attack_gesture.gd")

const ENEMY_AIM_ID := "enemy_aim_attacker"

const SCREEN := Vector2(1600, 1000)
const FATIAN_ID := "monkey_enhance_fatiang"
const MONKEY_ID := "player_monkey_fatian_check"
const MONKEY_CELL := Vector2i(3, 5)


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
	var state = main._local_turn_flow.director.state
	var config = main.get_node_or_null("/root/ConfigDB")
	if state == null or config == null:
		_fail("missing state / ConfigDB")
		return

	# 外部图 fatian.png 已入库，能加载；缺图回退到 showcase 不为空。
	var piece: Dictionary = config.get_piece("monkey_king")
	if PieceArtAssets.fatian_texture(piece) == null:
		_fail("fatian.png should load (fallback to monkey token/full)")
		return

	var monkey = _add_unit(main, config)
	if monkey == null:
		return

	# --- 1) 技能栏：非形态「释放 3 金」，无「未接入」 ---
	_right_click(main, board.cell_global_rect(MONKEY_CELL).get_center())
	await process_frame
	if not main._skill_menu.is_showing():
		_fail("right-clicking monkey should open its skill menu")
		return
	var idx := _skill_index(main, FATIAN_ID)
	if idx < 0:
		_fail("skill menu should contain the fatian row")
		return
	if int(main._skill_menu.skill_cost_at(idx)) != 3:
		_fail("fatian cast should cost 3 gold")
		return
	var detail_before := str(main._skill_menu._skills[idx].get("detail", ""))
	if detail_before != "释放 3 金" or detail_before.contains("未接入"):
		_fail("fatian detail should read 释放 3 金 and never 未接入, got '%s'" % detail_before)
		return
	main._close_skill_menu(false)
	await process_frame

	# --- 2) 施加形态（模拟核心 apply 后的公开状态），驱动同步 ---
	_activate_form(monkey, state)
	state.fatian_seq = 1
	state.fatian_events = [{
		"type": "fatian_cast", "caster_id": MONKEY_ID, "side": "player",
		"center": {"col": MONKEY_CELL.x, "row": MONKEY_CELL.y},
		"cells": _cells_dict(), "mult": 5, "gold_cost": 3,
		"picked_treasures": [], "shield_broken": false,
	}]
	main._sync_all()
	await process_frame

	# 展开期：cast 走表现队列 → 队列 busy、棋盘锁、can_place_now 为 false（A8 全锁）。
	if not main._combat_visuals.is_busy():
		_fail("cast should enter the presentation queue")
		return
	if not board.is_locked() or main._can_place_now():
		_fail("cast presentation should lock board and can_place_now")
		return

	# 整块法相视图在专门层里，跨 3×3。
	var layer = board.get("_fatian_layer")
	if not is_instance_valid(layer):
		_fail("board should have a FatianLayer")
		return
	var form = _find_form(layer)
	if not is_instance_valid(form):
		_fail("fatian form view should be created for the active unit")
		return
	if form.get("phase") != "cast":
		_fail("fatian cast animation should start in cast phase")
		return
	if int(form.get("_cells").size()) != 9:
		_fail("fatian form should cover 9 cells")
		return
	# 中心令牌不再重复绘制。
	var center_view = board.unit_view(MONKEY_ID)
	if not is_instance_valid(center_view) or bool(center_view.get("fatian_form")) != true:
		_fail("center token view should suppress drawing under the fatian form")
		return

	# 绿格/攻击格只做显示：金描边层存在且无输入拦截；高亮层不填充。
	var highlight = board.get("_fatian_highlight")
	if not is_instance_valid(highlight) or int(highlight.get("mouse_filter")) != Control.MOUSE_FILTER_IGNORE:
		_fail("fatian highlight layer must be passive (ignore mouse)")
		return
	if not board.has_method("cell_local_rect"):
		_fail("board should expose cell_local_rect for 3x3 assembly")
		return

	# 切换动画：进程驱动，推算落定帧；不依赖 Tween（无活跃 Tween 也能推进）。
	var view: Object = form
	view.advance(1.3)
	if view.get("phase") != "cast":
		_fail("cast should still be running at 1.3s")
		return
	view.advance(1.2)
	if view.get("phase") != "active":
		_fail("cast should settle to active at 2.4s")
		return
	# 落定帧：队列空闲后自动解锁输入，can_place_now 恢复 true；形态保持 active、不双播。
	await _wait_until(func() -> bool: return not main._combat_visuals.is_busy(), 3.5)
	if main._combat_visuals.is_busy() or board.is_locked() or not main._can_place_now():
		_fail("input lock should clear after the cast presentation settles")
		return
	if view.get("phase") != "active":
		_fail("form should stay settled active after queue drains, got '%s'" % str(view.get("phase")))
		return
	# 落定后中心 HP/ATK 只画一次（由独立徽记层绘制）。
	if ArtScript.cover_src_rect(Rect2(0, 0, 100, 100), Vector2(100, 100)) != Rect2(0, 0, 100, 100):
		_fail("cover_src_rect should be identity for equal aspect")
		return

	# --- 2b) decisions/0040 表现：中心徽记层、无持续呼吸、绿格层级提到大图之上 ---
	var badge = _find_badge(layer)
	if not is_instance_valid(badge):
		_fail("fatian badge layer should exist for the active unit")
		return
	if int(badge.get("_hp")) != 60 or int(badge.get("_atk")) != 60:
		_fail("center badge should show amplified 60/60, got %s/%s" % [
			str(badge.get("_hp")), str(badge.get("_atk"))
		])
		return
	if (badge.get("_status_keys") as Array).is_empty():
		_fail("center status seal layer should be present (jingang)")
		return
	if not (badge.get("_keywords") as Dictionary).has("first_strike"):
		_fail("center keyword stamp layer should be present")
		return
	# 第三轮表现：max_hp 透传、两枚角标走默认徽记脚本（专属子节点）、视图 1.3× 等比。
	if int(badge.get("_max_hp")) != 60:
		_fail("center badge should receive amplified max_hp 60, got %s" % str(badge.get("_max_hp")))
		return
	var hp_corner = badge.get("_hp_corner")
	var atk_corner = badge.get("_atk_corner")
	if not is_instance_valid(hp_corner) or not is_instance_valid(atk_corner):
		_fail("HP/ATK corner badges should be dedicated child canvases")
		return
	if str(hp_corner.get("kind")) != "hp" or str(atk_corner.get("kind")) != "atk":
		_fail("corner badges must route to default hp_badge / atk_badge draw scripts")
		return
	if int(hp_corner.get("max_value")) != 60 or int(hp_corner.get("value")) != 60:
		_fail("HP corner should read full 60/60 (full-white), got %s/%s" % [
			str(hp_corner.get("value")), str(hp_corner.get("max_value"))
		])
		return
	if not is_equal_approx(float(BadgeArtScript.BADGE_SCALE), 1.3):
		_fail("badge scale must be 1.3 (upper bound)")
		return
	if view.get("_breath") != null or bool(view.is_processing()):
		_fail("settled fatian must not keep per-frame breathing")
		return
	if not (int(highlight.get("z_index")) > int(view.get("z_index"))
		and int(badge.get("z_index")) > int(highlight.get("z_index"))):
		_fail("z order must be form < highlight < badges, got %d/%d/%d" % [
			int(view.get("z_index")), int(highlight.get("z_index")), int(badge.get("z_index"))
		])
		return

	# --- 2b2) 2026-12-20 第二轮表现：去「法」字 / 徽记外框角 / 关键词左上 / 3×3 外框 ---
	if (ArtScript as GDScript).get_source_code().contains("draw_fa_glyph") \
		or (FatianFormViewScript as GDScript).get_source_code().contains("draw_fa_glyph"):
		_fail("program-drawn 「法」 glyph must be removed")
		return
	var cell_size: float = float(badge.size.x) / 3.0
	var box := Rect2(Vector2.ZERO, badge.size)
	var centers: Dictionary = BadgeArtScript.badge_centers(box, cell_size)
	var atk_c: Vector2 = centers["atk"]
	var hp_c: Vector2 = centers["hp"]
	if not (atk_c.x < cell_size and atk_c.y > cell_size * 2.0
		and hp_c.x > cell_size * 2.0 and hp_c.y > cell_size * 2.0):
		_fail("ATK/HP badges must sit at whole 3x3 outer bottom-left/right corners, atk=%s hp=%s" % [
			str(atk_c), str(hp_c)
		])
		return
	var kw_origin: Vector2 = BadgeArtScript.keyword_origin(box, cell_size)
	if not (kw_origin.x < cell_size and kw_origin.y < cell_size):
		_fail("keyword stamps must start at 3x3 top-left corner")
		return
	var kw_centers: Array = KeywordsScript.column_centers(kw_origin, cell_size, 4)
	var pitch_y: float = (kw_centers[1] as Vector2).y - (kw_centers[0] as Vector2).y
	for i in range(kw_centers.size()):
		if not is_equal_approx((kw_centers[i] as Vector2).x, kw_origin.x) \
			or (i > 0 and not is_equal_approx(
				(kw_centers[i] as Vector2).y - (kw_centers[i - 1] as Vector2).y, pitch_y)):
			_fail("keyword stamps must stack vertically at equal pitch")
			return
	var center_rect: Rect2 = (badge.get("_cells") as Array)[int(badge.get("_center_index"))]
	if not center_rect.has_point(BadgeArtScript.status_seal_anchor(center_rect, cell_size)):
		_fail("status seals must stay in the center cell")
		return
	var frame = _find_frame(layer)
	if not is_instance_valid(frame):
		_fail("3x3 footprint frame view should exist")
		return
	if int(frame.get("mouse_filter")) != Control.MOUSE_FILTER_IGNORE:
		_fail("fatian frame layer must ignore mouse")
		return
	if not is_equal_approx(float(frame.get("rotation")), 0.0) \
		or not is_equal_approx((frame.get("scale") as Vector2).x, 1.0) \
		or not is_equal_approx((frame.get("scale") as Vector2).y, 1.0):
		_fail("3x3 frame must not rotate/flip its drawing on 180-degree view")
		return
	if not (int(frame.get("z_index")) > int(view.get("z_index"))
		and int(frame.get("z_index")) < int(badge.get("z_index"))):
		_fail("frame z must sit between form and badges")
		return
	await process_frame
	if str(frame.get("_state")) != "active":
		_fail("own actionable fatian frame should color green/active, got '%s'" % str(frame.get("_state")))
		return
	var token_view = board.unit_view(MONKEY_ID)
	token_view.set_enemy(true)
	if str(frame.call("_resolve_state")) != "enemy":
		_fail("enemy fatian frame should color red")
		return
	token_view.set_enemy(false)
	token_view.set_active(false)
	token_view.set_highlighted(false)
	if str(frame.call("_resolve_state")) != "gold":
		_fail("non-actionable own fatian frame should color gold")
		return
	main._sync_all()
	await process_frame
	var green: Color = FrameArtScript.frame_color("active", 0.0)
	var red: Color = FrameArtScript.frame_color("enemy", 0.0)
	var gold: Color = FrameArtScript.frame_color("gold", 0.0)
	if not (green.g > green.r and red.r > red.g and gold.r > gold.b):
		_fail("frame colors must map active/enemy/idle to green/red/gold")
		return
	if not (is_equal_approx(float(FrameArtScript.MOVE_FILL_ALPHA), 0.0)
		and is_equal_approx(float(FrameArtScript.MOVE_CORNER_LEN), 0.12)
		and is_equal_approx(FrameArtScript.move_breathe(0.0), 0.92)
		and not is_equal_approx(FrameArtScript.MOVE_BREATH_PERIOD, ActiveGlowScript.AURA_PERIOD)
		and FrameArtScript.move_breathe(FrameArtScript.MOVE_BREATH_PERIOD * 0.5)
			> FrameArtScript.move_breathe(0.0)):
		_fail("landing cells must be unfilled with simplified corner/breath distinct from piece frame")
		return
	# 落点格存在时才逐帧呼吸，清空后停帧（不空耗、不碰输入锁）。
	# 传 owner = 形态单位：特殊样式生效，才驱动呼吸。
	board.set_move_targets([MONKEY_CELL], MONKEY_ID)
	await process_frame
	if not highlight.is_processing():
		_fail("landing cells should drive breathing process")
		return
	board.clear_move_targets()
	await process_frame
	if highlight.is_processing():
		_fail("no landing cells should stop per-frame breathing")
		return

	# --- 2b3) 门控回归（2026-12-21）：己方有法天象地 + 选普通棋子，不叠特殊样式 ---
	# 形态单位仍是当前可操作方（_fatian_active_id == MONKEY_ID），用普通棋子 owner 设落点：
	# 普通 jade_tile 绿格照常亮（_move_targets 非空），但特殊层不画（_landing_drawn==0）。
	board.set_move_targets([MONKEY_CELL], "p_plain_check")
	await process_frame
	if (board.get("_move_targets") as Dictionary).is_empty():
		_fail("normal piece move targets should still light the plain jade tiles")
		return
	if int(highlight.get("_landing_drawn")) != 0:
		_fail("normal piece must NOT overlay fatian landing style, got %d"
			% int(highlight.get("_landing_drawn")))
		return
	board.clear_move_targets()
	await process_frame
	# owner == 形态单位才叠特殊样式。
	board.set_move_targets([MONKEY_CELL], MONKEY_ID)
	await process_frame
	if int(highlight.get("_landing_drawn")) == 0:
		_fail("fatian caster's own move targets must draw the fatian landing style")
		return
	board.clear_move_targets()
	await process_frame
	# 红色攻击格同性质：普通棋子瞄准不叠特殊红格，形态单位瞄准才叠。
	board.set_attack_range_cells([MONKEY_CELL], "p_plain_check")
	await process_frame
	if int(highlight.get("_attack_drawn")) != 0:
		_fail("normal piece must NOT overlay fatian attack style, got %d"
			% int(highlight.get("_attack_drawn")))
		return
	board.clear_attack_range_cells()
	await process_frame
	board.set_attack_range_cells([MONKEY_CELL], MONKEY_ID)
	await process_frame
	if int(highlight.get("_attack_drawn")) == 0:
		_fail("fatian caster's own attack range must draw the fatian attack style")
		return
	board.clear_attack_range_cells()
	await process_frame
	if str(board.get("_move_target_owner_id")) != "" or str(board.get("_attack_range_owner_id")) != "":
		_fail("clearing targets must also clear their owners")
		return

	# --- 2c) 左键点非中心 8 格也选中整体单位 + 释放当回合移动 toast ---
	var pressed: Array = []
	board.unit_pressed.connect(func(uid: String) -> void: pressed.append(uid))
	main._toast.text = ""
	# 释放已耗本回合行动（真实 cast 走 mark_action_skill_used）；当回合移动应被拒并弹 toast。
	monkey.has_acted_this_turn = true
	for delta in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1),
		Vector2i(-1, 0), Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)]:
		var ring_cell: Vector2i = MONKEY_CELL + (delta as Vector2i)
		var ring_index: int = ring_cell.y * 8 + ring_cell.x
		board._tiles[ring_index].clicked.emit(ring_index)
	if pressed.size() != 8:
		_fail("all 8 non-center footprint cells should select the whole unit, got %d" % pressed.size())
		return
	if not _compact(main._toast.text).contains("本回合已行动"):
		_fail("moving on cast turn should toast 本回合已行动, got '%s'" % main._toast.text)
		return
	# 下一段只验技能栏文案，恢复行动标记避免按钮显示「已行动」。
	monkey.has_acted_this_turn = false
	main._sync_all()
	await process_frame

	# --- 2e) 敌方 rng=1 攻击法天象地：只有悬停的 footprint 格在射程内才亮准星/可打 ---
	# 用独立手势实例，只接自己的断言 lambda，避免真提交攻击污染后续编排。
	if _add_enemy_attacker(main, config) == null:
		return
	state.active_side = "enemy"
	main._sync_all()
	await process_frame
	var aim_gesture = AttackGestureScript.new()
	host.add_child(aim_gesture)
	var aim_arrow := AimArrow.new()
	aim_gesture.setup(board, state, aim_arrow, func() -> bool: return true, func() -> void: pass, {})
	var requests: Array = []
	aim_gesture.attack_requested.connect(
		func(aid: String, tid: String, cell: Vector2i) -> void: requests.append([aid, tid, cell])
	)
	var edge_cell := Vector2i(MONKEY_CELL.x, MONKEY_CELL.y - 1)  # 九宫上沿，距攻击者 1
	var edge_global: Vector2 = board.cell_global_center(edge_cell)
	aim_gesture._candidate_id = ENEMY_AIM_ID
	aim_gesture._aiming = true
	aim_gesture._update_aim(edge_global)
	if not aim_arrow.last_valid or not aim_arrow.last_center.is_equal_approx(edge_global):
		_fail("hovering an in-range footprint cell must show reticle at that exact cell")
		return
	if not aim_gesture.finish_aim_at(edge_global):
		_fail("release on in-range footprint cell must submit attack")
		return
	if requests.size() != 1 or requests[0][2] != edge_cell:
		_fail("target_cell must be preserved from click, got %s" % str(requests))
		return
	# 同一单位中心格距攻击者 2（rng=1 射程外）：别的格在射程内也不亮准星、不提交、不吸附。
	aim_gesture._candidate_id = ENEMY_AIM_ID
	aim_gesture._aiming = true
	aim_gesture._update_aim(board.cell_global_center(MONKEY_CELL))
	if aim_arrow.last_valid:
		_fail("hovering out-of-range center cell must not show reticle")
		return
	if aim_gesture.finish_aim_at(board.cell_global_center(MONKEY_CELL)):
		_fail("out-of-range cell must not submit attack")
		return
	if requests.size() != 1:
		_fail("no extra attack request should come from an out-of-range cell")
		return
	aim_gesture.free()
	aim_arrow.free()
	state.active_side = "player"
	monkey.has_acted_this_turn = false
	main._sync_all()
	await process_frame

	# --- 2d) 本地 move_unit 成功后：九宫 footprint / 整块法相视图立刻到新位，不等结束回合 ---
	# 回归用：对手端（客机按快照 on_client_visual）早已实时；这里覆盖操作方本地增量刷新漏调。
	var visuals = main._fatian_visuals
	var desc_before: Dictionary = visuals._views.get(MONKEY_ID, {})
	var center_before: Vector2i = desc_before.get("center", Vector2i(-1, -1))
	var pos_before: Vector2 = form.position
	var valid: Array = FatianRulesScript.move_cells(state, monkey)
	if valid.is_empty():
		_fail("no valid fatian move cell in test setup")
		return
	var target_center: Vector2i = valid[0]
	# 走真实本地提交链路：MatchDirector.move_unit → unit_moved → fatian_visuals.on_unit_moved。
	if not bool(main._local_turn_flow._move._commit_move(MONKEY_ID, target_center)):
		_fail("local fatian move via _commit_move should succeed")
		return
	await process_frame
	var desc_after: Dictionary = visuals._views.get(MONKEY_ID, {})
	var center_after: Vector2i = desc_after.get("center", Vector2i(-2, -2))
	if center_before == Vector2i(-1, -1) or center_after != target_center:
		_fail("fatian footprint center must move immediately after local move, got %s" % str(center_after))
		return
	if form.position.is_equal_approx(pos_before):
		_fail("fatian form view must reposition immediately after local move (still at old pos)")
		return
	if not _check_footprint_at(state, target_center):
		_fail("board footprint must relocate to the new center after local move")
		return
	if str(monkey.fatian_form.get("center", Vector2i(-3, -3))) != str(target_center):
		_fail("fatian form center in state must be the new cell")
		return
	# 移动只刷新位置，不重播 cast/revert：phase 保持 active，I1 输入锁/队列不回归。
	if str(form.get("phase")) != "active":
		_fail("fatian move must not replay cast, phase should stay active, got '%s'" % str(form.get("phase")))
		return
	if main._combat_visuals.is_busy() or board.is_locked():
		_fail("fatian move must not lock input / enter presentation queue")
		return
	# 移动消耗行动；恢复标记让后续技能栏文案段按形态显示（与规则无关，仅测试编排）。
	monkey.has_acted_this_turn = false
	monkey.moved_this_turn = false
	main._sync_all()
	await process_frame

	# --- 3) 形态中技能栏「变回 0 金」 ---
	_right_click(main, board.cell_global_rect(MONKEY_CELL).get_center())
	await process_frame
	idx = _skill_index(main, FATIAN_ID)
	if idx < 0:
		_fail("fatian row missing while in form")
		return
	if int(main._skill_menu.skill_cost_at(idx)) != 0:
		_fail("fatian revert should cost 0 gold")
		return
	var detail_active := str(main._skill_menu._skills[idx].get("detail", ""))
	if detail_active != "变回 0 金" or detail_active.contains("未接入"):
		_fail("fatian detail should read 变回 0 金 while in form, got '%s'" % detail_active)
		return
	# 技能栏 / 宝器栏锚点按 3×3 footprint 包围盒，不再从中心单格展开压住大图。
	var fp_cells: Array = state.board.footprint_of(MONKEY_ID)
	if fp_cells.size() != 9:
		_fail("fatian unit should hold a 9-cell footprint")
		return
	var fp_box: Rect2 = board.footprint_global_rect(fp_cells)
	var actor_rect: Rect2 = main._skill_entries.actor_global_rect(monkey)
	if not actor_rect.is_equal_approx(fp_box):
		_fail("skill anchor must use the whole footprint box, got %s vs %s" % [
			str(actor_rect), str(fp_box)
		])
		return
	var menu_rect: Rect2 = main._skill_menu.panel_global_rect()
	if menu_rect.intersects(fp_box):
		_fail("skill menu panel must not overlap the 3x3 footprint")
		return
	main._close_skill_menu(false)
	await process_frame

	# --- 4) 介绍框 fatian_line ---
	var tile_index: int = MONKEY_CELL.y * 8 + MONKEY_CELL.x
	board._tiles[tile_index].mouse_entered.emit()
	await process_frame
	var info: Dictionary = main._piece_info.current_info()
	# 介绍框锚点同样按 3×3 footprint 包围盒（纯视图坐标映射，不压住大图）。
	var info_anchor: Rect2 = main._piece_info_wiring.call("_anchor")
	var fp_box_info: Rect2 = board.footprint_global_rect(state.board.footprint_of(MONKEY_ID))
	if not info_anchor.is_equal_approx(fp_box_info):
		_fail("piece info anchor must use footprint box, got %s vs %s" % [
			str(info_anchor), str(fp_box_info)
		])
		return
	if str(info.get("fatian_line", "")) == "":
		_fail("piece info should show fatian_line while in form")
		return
	var layout_info: Dictionary = main._piece_info.get("_layout")
	if not str(layout_info.get("passive_text", "")).contains("法天象地"):
		_fail("fatian_line should be folded into rendered passive text (got '%s'; fatian_line='%s')" % [
			str(layout_info.get("passive_text", "")), str(info.get("fatian_line", ""))
		])
		return
	board._tiles[tile_index].mouse_exited.emit()
	main._hide_piece_info()

	# --- 5) 变回 0.9s 反向 ---
	_deactivate_form(monkey, state)
	state.fatian_seq = int(state.fatian_seq) + 1
	state.fatian_events = [{
		"type": "fatian_revert", "caster_id": MONKEY_ID, "side": "player",
		"center": {"col": MONKEY_CELL.x, "row": MONKEY_CELL.y}, "reason": "revert",
	}]
	main._sync_all()
	await process_frame
	# 变回仍走同一队列（本次改动未破坏 revert 入队）；队列忙时锁输入。
	if not main._combat_visuals.is_busy():
		_fail("revert should still enter the presentation queue")
		return
	view.advance(0.95)
	if view.get("phase") != "done":
		_fail("revert should finish at 0.9s")
		return
	# 变回 1×1 后：整块法相 + 3×3 边框 + 中心 HP/ATK/关键词徽记必须一起消失
	# （用户 2026-12-20 反馈：边框/攻击力生命值/关键词残留）。
	var badge_after = _find_badge(layer)
	var frame_after = _find_frame(layer)
	if is_instance_valid(view) and bool(view.get("visible")):
		_fail("fatian form must be hidden after revert")
		return
	if is_instance_valid(badge_after) and bool(badge_after.get("visible")):
		_fail("center HP/ATK/keyword badges must be hidden after revert")
		return
	if is_instance_valid(frame_after) and bool(frame_after.get("visible")):
		_fail("3x3 footprint frame must be hidden after revert")
		return
	if str(board.get("_fatian_active_id")) != "":
		_fail("revert must clear fatian active id (green/attack cells would linger)")
		return
	# 对账后三视图应立即回收，不再等下一轮 sync。
	main._sync_all()
	await process_frame
	if not main._fatian_visuals._views.is_empty():
		_fail("fatian views must be reclaimed on the sync after revert settles")
		return
	if is_instance_valid(form) or is_instance_valid(badge_after) or is_instance_valid(frame_after):
		_fail("fatian form/badge/frame nodes must be freed after revert settles")
		return

	# --- 6) reset 静默清理 ---
	main._combat_visuals.reset()
	await process_frame
	if is_instance_valid(form):
		_fail("reset should free fatian form view")
		return
	if str(board.get("_fatian_active_id")) != "":
		_fail("reset should clear fatian active id")
		return

	print("main fatian check: OK")
	quit(0)


## 敌方 rng=1 攻击者：放在法天象地九宫上沿之外一格，(3,4) 在射程内、中心 (3,5) 不在。
func _add_enemy_attacker(main, config):
	var state = main._current_match_state()
	var unit = BattleUnitScript.new()
	unit.setup_from_data(
		ENEMY_AIM_ID, "ink_blade", config.get_piece("ink_blade"), "enemy",
		Vector2i(MONKEY_CELL.x, MONKEY_CELL.y - 2), 1
	)
	unit.entry_seq = state.next_entry_seq()
	unit.entered_board_this_turn = false
	unit.summoned_this_turn = false
	unit.has_acted_this_turn = false
	state.get_player("enemy").add_unit(unit)
	if not state.board.place(ENEMY_AIM_ID, unit.pos):
		_fail("failed to place enemy aiming attacker at %s" % str(unit.pos))
		return null
	return unit


class AimArrow extends Control:
	var last_valid := false
	var last_center := Vector2.ZERO

	func begin(_from: Vector2, _edge: Callable = Callable()) -> void:
		pass

	func set_aim(_to: Vector2, valid: bool, center := Vector2.ZERO, _rect := Rect2()) -> void:
		last_valid = valid
		last_center = center

	func stop() -> void:
		pass


func _add_unit(main, config):
	var state = main._current_match_state()
	var unit = BattleUnitScript.new()
	unit.setup_from_data(
		MONKEY_ID, "monkey_king", config.get_piece("monkey_king"), "player", MONKEY_CELL, 3
	)
	# 3★ 面板 12（星规则口径），形态 ×5 后中心徽记应显示 60。
	var base: Dictionary = StarRulesScript.base_stats_for(config.get_piece("monkey_king"), 3)
	unit.max_hp = int(base.get("hp", 3))
	unit.hp = unit.max_hp
	unit.atk = int(base.get("atk", 3))
	unit.entered_board_this_turn = false
	unit.summoned_this_turn = false
	unit.has_acted_this_turn = false
	unit.entry_seq = state.next_entry_seq()
	unit.set_enhancements([FATIAN_ID, "monkey_enhance_jingang"])
	unit.keyword_stacks["first_strike"] = 1
	unit.status_seal_order["jin"] = 1
	if not state.board.place(MONKEY_ID, MONKEY_CELL):
		_fail("failed to place monkey at %s" % str(MONKEY_CELL))
		return null
	state.get_player("player").add_unit(unit)
	return unit


func _activate_form(unit, state) -> void:
	# 模拟 FatianRules.activate 后的公开形态字段 + 9 格 footprint（核心单测已覆盖规则，这里只喂表现）。
	var center := Vector2i(unit.pos)
	var cells: Array[Vector2i] = []
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			cells.append(center + Vector2i(dx, dy))
	state.board.place_footprint(MONKEY_ID, cells)
	unit.fatian_form = {
		"active": true, "center": center, "mult": 5,
		"base_atk": int(unit.atk), "base_max_hp": int(unit.max_hp),
		"base_hp": int(unit.hp), "saved_quotas": {},
		"footprint_radius": 1, "attack_radius": 3, "move_radius": 1,
	}
	unit.fatian_active = true
	unit.atk = int(unit.atk) * 5
	unit.max_hp = int(unit.max_hp) * 5
	unit.hp = int(unit.hp) * 5


func _deactivate_form(unit, state) -> void:
	state.board.collapse_footprint(MONKEY_ID, Vector2i(unit.pos))
	unit.fatian_active = false
	unit.fatian_form = {}


func _cells_dict() -> Array:
	var out: Array = []
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			out.append({"col": MONKEY_CELL.x + dx, "row": MONKEY_CELL.y + dy})
	return out


## 校验棋盘 footprint 已整体平移到新中心（9 格均归该单位）。
func _check_footprint_at(state, center: Vector2i) -> bool:
	if state == null or state.board == null:
		return false
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if str(state.board.unit_at(center + Vector2i(dx, dy))) != MONKEY_ID:
				return false
	return true


func _find_form(node) -> Object:
	if node.name == "FatianForm":
		return node
	for child in node.get_children():
		var found = _find_form(child)
		if found != null:
			return found
	return null


func _find_badge(node) -> Object:
	if node.name == "FatianBadges":
		return node
	for child in node.get_children():
		var found = _find_badge(child)
		if found != null:
			return found
	return null


func _find_frame(node) -> Object:
	if node.name == "FatianFrame":
		return node
	for child in node.get_children():
		var found = _find_frame(child)
		if found != null:
			return found
	return null


func _compact(text: String) -> String:
	return text.replace(" ", "")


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


func _wait_until(predicate: Callable, timeout := 3.5) -> bool:
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < int(timeout * 1000.0):
		if bool(predicate.call()):
			return true
		await process_frame
	return bool(predicate.call())


func _fail(message: String) -> void:
	push_error("main fatian check FAIL: " + message)
	print("main fatian check FAIL: " + message)
	quit(1)
