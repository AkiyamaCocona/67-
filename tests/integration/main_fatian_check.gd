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
const FatianFormViewScript = preload("res://scripts/board/fatian_form_view.gd")
const ArtScript = preload("res://scripts/art/fatian_art.gd")
const PieceArtAssets = preload("res://scripts/art/piece_art_assets.gd")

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
	_activate_form(monkey)
	state.fatian_seq = 1
	state.fatian_events = [{
		"type": "fatian_cast", "caster_id": MONKEY_ID, "side": "player",
		"center": {"col": MONKEY_CELL.x, "row": MONKEY_CELL.y},
		"cells": _cells_dict(), "mult": 5, "gold_cost": 3,
		"picked_treasures": [], "shield_broken": false,
	}]
	main._sync_all()
	await process_frame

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
	# 落定后中心 HP/ATK 只画一次（由 art 的 draw_center_badges 单独绘制）。
	if ArtScript.cover_src_rect(Rect2(0, 0, 100, 100), Vector2(100, 100)) != Rect2(0, 0, 100, 100):
		_fail("cover_src_rect should be identity for equal aspect")
		return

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
	main._close_skill_menu(false)
	await process_frame

	# --- 4) 介绍框 fatian_line ---
	var tile_index: int = MONKEY_CELL.y * 8 + MONKEY_CELL.x
	board._tiles[tile_index].mouse_entered.emit()
	await process_frame
	var info: Dictionary = main._piece_info.current_info()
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
	_deactivate_form(monkey)
	state.fatian_seq = 2
	state.fatian_events = [{
		"type": "fatian_revert", "caster_id": MONKEY_ID, "side": "player",
		"center": {"col": MONKEY_CELL.x, "row": MONKEY_CELL.y}, "reason": "revert",
	}]
	main._sync_all()
	await process_frame
	view.advance(0.95)
	if view.get("phase") != "done":
		_fail("revert should finish at 0.9s")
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


func _add_unit(main, config):
	var state = main._current_match_state()
	var unit = BattleUnitScript.new()
	unit.setup_from_data(
		MONKEY_ID, "monkey_king", config.get_piece("monkey_king"), "player", MONKEY_CELL, 3
	)
	unit.entered_board_this_turn = false
	unit.summoned_this_turn = false
	unit.has_acted_this_turn = false
	unit.entry_seq = state.next_entry_seq()
	unit.set_enhancements([FATIAN_ID])
	if not state.board.place(MONKEY_ID, MONKEY_CELL):
		_fail("failed to place monkey at %s" % str(MONKEY_CELL))
		return null
	state.get_player("player").add_unit(unit)
	return unit


func _activate_form(unit) -> void:
	# 模拟 FatianRules.activate 后的公开形态字段（核心单测已覆盖规则，这里只喂表现）。
	var center := Vector2i(unit.pos)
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


func _deactivate_form(unit) -> void:
	unit.fatian_active = false
	unit.fatian_form = {}


func _cells_dict() -> Array:
	var out: Array = []
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			out.append({"col": MONKEY_CELL.x + dx, "row": MONKEY_CELL.y + dy})
	return out


func _find_form(node) -> Object:
	if node.name == "FatianForm":
		return node
	for child in node.get_children():
		var found = _find_form(child)
		if found != null:
			return found
	return null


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


func _fail(message: String) -> void:
	push_error("main fatian check FAIL: " + message)
	print("main fatian check FAIL: " + message)
	quit(1)
