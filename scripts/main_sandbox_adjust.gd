extends RefCounted

## 单机沙盒「沙盒调整」面板接线：右键棋盘棋子 / 英雄 → 面板显示当前 atk / hp，
## 步进 / 内联输入 / 重置全部经 LocalTurnFlow.sandbox_adjust_stat / sandbox_reset_stats
## → 核心 SandboxStatRules 权威校验与 clamp；视图不直接改状态。
## 只单机沙盒（state.is_sandbox()）可用；不改联机命令 / 快照 / 隐藏信息。

const SandboxStatRulesScript := preload("res://core/rules/sandbox_stat_rules.gd")

var _m = null


## main 是 main.gd 实例。
func setup(main) -> void:
	_m = main


## 沙盒内任意棋盘存活棋子 / 英雄（含分身、双方、非当前方）的调整上下文；否则 {}。
func menu_context(state, actor: Dictionary) -> Dictionary:
	if not _m._sandbox_mode or state == null or not state.is_sandbox():
		return {}
	if not is_instance_valid(_m._board):
		return {}
	var side := str(actor.get("side", ""))
	var unit_id := str(actor.get("unit_id", ""))
	var unit = state.find_unit(unit_id)
	if unit == null or not unit.is_alive() or str(unit.side) != side:
		return {}
	var player = state.get_player(side)
	if player == null or not player.board_units().has(unit):
		return {}
	if str(state.board.unit_at(unit.pos)) != str(unit.battle_unit_id):
		return {}
	var kind := str(actor.get("kind", "piece"))
	var anchor := Rect2()
	var title := ""
	if bool(unit.is_hero) or kind == "hero":
		anchor = _m._board.cell_global_rect(_m._board.hero_cell(side))
		title = _m._skill_entries.hero_display_name(unit) \
			if _m._skill_entries != null else ""
	else:
		var cells: Array = state.board.footprint_of(str(unit.get("battle_unit_id")))
		if not cells.is_empty():
			anchor = _m._board.footprint_global_rect(cells)
		if anchor.size.x <= 0.0 or anchor.size.y <= 0.0:
			anchor = _m._board.cell_global_rect(unit.pos)
		var piece: Dictionary = {}
		if _m._skill_entries != null:
			piece = _m._skill_entries.piece_data(str(unit.def_id))
		if piece.is_empty():
			var config = _m.get_node_or_null("/root/ConfigDB")
			if config != null:
				piece = config.get_piece(str(unit.def_id))
		title = _m._piece_display_name(piece, str(unit.def_id))
	return {
		"kind": kind,
		"side": side,
		"unit_id": unit_id,
		"title": title,
		"anchor": anchor,
		"atk": int(unit.atk),
		"hp": int(unit.hp),
		"max_hp": int(unit.max_hp),
	}


## 步进按钮：按 delta 走核心调整路径（含 clamp），成功后状态同步刷新面板与徽记。
func on_adjust_requested(stat: String, delta: int) -> void:
	var result := _adjust(stat, delta)
	if not bool(result.get("ok", false)):
		_m._show_toast(error_text(str(result.get("error_code", ""))))
	_m._sync_all()


## 内联输入：输入目标是 atk 或 max_hp，按 target - 当前 折算 delta 走同一核心路径。
func on_value_chosen(stat: String, target: int) -> void:
	var state = _m._current_match_state()
	var unit = state.find_unit(str(_m._skill_unit_id)) if state != null else null
	if unit == null:
		_m._show_toast(error_text(SandboxStatRulesScript.ERR_INVALID_TARGET))
		_m._sync_all()
		return
	var current := int(unit.atk) if stat == SandboxStatRulesScript.STAT_ATK \
		else int(unit.max_hp)
	on_adjust_requested(stat, target - current)


## 重置按钮：回当前星级基准并回满血。
func on_reset_requested() -> void:
	var result := _reset()
	if not bool(result.get("ok", false)):
		_m._show_toast(error_text(str(result.get("error_code", ""))))
	_m._sync_all()


func _adjust(stat: String, delta: int) -> Dictionary:
	if _m._online or not is_instance_valid(_m._local_turn_flow):
		return {"ok": false, "error_code": SandboxStatRulesScript.ERR_NOT_SANDBOX}
	return _m._local_turn_flow.sandbox_adjust_stat(
		str(_m._skill_unit_id), stat, delta
	)


func _reset() -> Dictionary:
	if _m._online or not is_instance_valid(_m._local_turn_flow):
		return {"ok": false, "error_code": SandboxStatRulesScript.ERR_NOT_SANDBOX}
	return _m._local_turn_flow.sandbox_reset_stats(str(_m._skill_unit_id))


## 窗口缩放时重新定位；目标失效则收起。
func reposition_for_screen(screen: Vector2, ui: float) -> void:
	if not is_instance_valid(_m._sandbox_stat_menu) \
		or not _m._sandbox_stat_menu.is_showing():
		return
	var state = _m._current_match_state()
	var actor := {
		"kind": _m._skill_actor_kind,
		"side": _m._skill_side,
		"unit_id": _m._skill_unit_id,
	}
	var ctx: Dictionary = menu_context(state, actor) if state != null else {}
	if ctx.is_empty():
		_m._sandbox_stat_menu.hide_menu(false)
		return
	var column := Rect2()
	var has_column := false
	if is_instance_valid(_m._skill_menu) and _m._skill_menu.is_showing():
		column = _m._skill_menu.panel_global_rect()
		has_column = true
	elif is_instance_valid(_m._treasure_menu) and _m._treasure_menu.is_showing():
		column = _m._treasure_menu.panel_global_rect()
		has_column = true
	_m._sandbox_stat_menu.reposition(
		ctx["anchor"], column, has_column, screen, ui
	)


## 同开的技能栏 / 宝器栏里优先取技能栏矩形作为沙盒调整面板的堆叠列。
## 取面板动画前已落定的 home 位置，避免入场位移动画期间算歪同左缘。
func column_rect(skill_showing: bool, skill_rect: Rect2) -> Dictionary:
	if skill_showing:
		var rect := _settled_rect(_m._skill_menu, skill_rect, "_panel_view")
		return {"rect": rect, "has": true}
	if is_instance_valid(_m._treasure_menu) and _m._treasure_menu.is_showing():
		var t_rect := _settled_rect(
			_m._treasure_menu, _m._treasure_menu.panel_global_rect(), "_panel"
		)
		return {"rect": t_rect, "has": true}
	return {"rect": Rect2(), "has": false}


func _settled_rect(menu, fallback: Rect2, panel_field: String) -> Rect2:
	if menu == null or fallback.size.x <= 0.0:
		return fallback
	var panel = menu.get(panel_field)
	if panel == null:
		return fallback
	var home = panel.get("_home")
	if home is Vector2:
		return Rect2(home, fallback.size)
	return fallback


## 单机沙盒上下文同步（由 main_skill_menu.sync_menu 委托）：
## 允许面板挂在非当前方棋子 / 英雄上；换手即关；战斗表现期间关闭；
## 沙盒调整面板刷新当前值；技能栏 / 宝器栏仍按原资格刷新。
func sync_context(menu) -> void:
	if _m._combat_visuals != null and _m._combat_visuals.is_busy():
		menu.close_menu(false)
		return
	var state = _m._current_match_state()
	if state == null or str(state.active_side) != _m._skill_active_side:
		menu.close_menu(false)
		return
	var unit = state.find_unit(_m._skill_unit_id)
	var player = state.get_player(_m._skill_side)
	if unit == null or not unit.is_alive() or player == null:
		menu.close_menu(false)
		return
	var actor := {
		"kind": _m._skill_actor_kind,
		"side": _m._skill_side,
		"unit_id": _m._skill_unit_id,
	}
	var sandbox_ctx: Dictionary = menu_context(state, actor)
	if sandbox_ctx.is_empty():
		menu.close_menu(false)
		return
	var skill_ctx := {}
	var can_skill: bool = str(state.active_side) == _m._skill_side \
		and _m._display_side() == _m._skill_side \
		and _m.ActionGateRulesScript.check(
			state, _m._skill_side, _m.ActionGateRulesScript.CMD_INTERACT
		) == ""
	if can_skill and menu.has_skill_context(state, _m._skill_side, actor):
		skill_ctx = menu.menu_context(state, _m._skill_side, actor)
	_refresh_context(menu, player, sandbox_ctx, skill_ctx)


func _refresh_context(
	menu, player, sandbox_ctx: Dictionary, skill_ctx: Dictionary
) -> void:
	var skills: Array = skill_ctx.get("skills", [])
	var treasure: Dictionary = skill_ctx.get("treasure", {})
	var anchor: Rect2 = skill_ctx.get("anchor", sandbox_ctx["anchor"])
	var skill_showing: bool = is_instance_valid(_m._skill_menu) and _m._skill_menu.is_showing()
	if skill_showing:
		if skills.is_empty():
			_m._skill_menu.hide_menu(false)
			skill_showing = false
		else:
			var can_act: bool = _m._skill_entries.hero_actionable_now(_m._skill_side) \
				if _m._skill_actor_kind == "hero" else true
			_m._skill_menu.reposition(anchor, _m.size, _m._skill_ui())
			_m._skill_menu.update_context(int(player.gold), can_act)
	var treasure_showing: bool = is_instance_valid(_m._treasure_menu) \
		and _m._treasure_menu.is_showing()
	if treasure_showing:
		if treasure.is_empty():
			_m._treasure_menu.hide_menu(false)
			treasure_showing = false
		else:
			var skill_rect: Rect2 = _m._skill_menu.panel_global_rect() \
				if skill_showing else Rect2()
			_m._treasure_menu.reposition(
				treasure, anchor, skill_rect, skill_showing, _m.size, _m._skill_ui()
			)
	if is_instance_valid(_m._sandbox_stat_menu) and _m._sandbox_stat_menu.is_showing():
		var skill_box: Rect2 = _m._skill_menu.panel_global_rect() if skill_showing else Rect2()
		var column := column_rect(skill_showing, skill_box)
		_m._sandbox_stat_menu.reposition(
			sandbox_ctx["anchor"], column["rect"], bool(column["has"]),
			_m.size, _m._skill_ui()
		)
		_m._sandbox_stat_menu.sync_values(
			int(sandbox_ctx["atk"]), int(sandbox_ctx["hp"]), int(sandbox_ctx["max_hp"])
		)
	if not menu._any_menu_showing():
		menu.close_menu(false)
		return
	menu.set_context_panel_open(true)


func error_text(code: String) -> String:
	match code:
		SandboxStatRulesScript.ERR_NOT_SANDBOX:
			return "只 在 沙 盒 模 式 可 用"
		SandboxStatRulesScript.ERR_PHASE:
			return "现 在 不 是 行 动 窗 口"
		SandboxStatRulesScript.ERR_PENDING_MERGE:
			return "请 先 放 置 合 成 棋 子"
		SandboxStatRulesScript.ERR_PENDING_CHEST:
			return "请 先 选 择 宝 箱 奖 励"
		SandboxStatRulesScript.ERR_INVALID_TARGET:
			return "只 能 调 整 棋 盘 上 的 棋 子"
		SandboxStatRulesScript.ERR_STAT_LOCKED:
			return "变 身 / 法 相 中 不 可 调 整"
		SandboxStatRulesScript.ERR_INVALID_STAT:
			return "无 法 调 整 该 属 性"
		_:
			return "此 时 不 能 调 整"
