extends RefCounted

## 技能栏：右键英雄 / 带技能的普通棋子打开，外部点击按左/右键规则关闭。
## 由 main.gd 持有；菜单节点与回合流程仍挂在 main 上。

const StealthRulesScript := preload("res://core/rules/stealth_rules.gd")
const HuoyanRulesScript := preload("res://core/rules/huoyan_rules.gd")
const QishierRulesScript := preload("res://core/rules/qishier_rules.gd")
const ProtectionShieldRulesScript := preload("res://core/rules/protection_shield_rules.gd")
const ImmobilizeRulesScript := preload("res://core/rules/immobilize_rules.gd")
const EnhancementRulesScript := preload("res://core/rules/enhancement_rules.gd")
const ActionRulesScript := preload("res://core/rules/action_rules.gd")
const FatianRulesScript := preload("res://core/rules/fatian_rules.gd")
const AnjianWallRulesScript := preload("res://core/rules/anjian_wall_rules.gd")
const SHENWAI_HELPER := preload("res://scripts/ui/shenwai_skill_helper.gd")
const SHENWAI_ART := preload("res://scripts/art/shenwai_art.gd")
const WALL_HELPER := preload("res://scripts/ui/wall_skill_helper.gd")
const XIAOXUE_HELPER := preload("res://scripts/ui/xiaoxue_skill_helper.gd")
const SUMMON_HELPER := preload("res://scripts/ui/summon_unit_skill_helper.gd")
const HEAL_HELPER := preload("res://scripts/ui/heal_unit_skill_helper.gd")
const ZHEYU_HELPER := preload("res://scripts/ui/zheyu_skill_helper.gd")
const FreezeRulesScript := preload("res://core/rules/freeze_rules.gd")
const MENU_TEXT := preload("res://scripts/ui/skill_menu_error_text.gd")

var _m = null


## main 是 main.gd 实例。
func setup(main) -> void:
	_m = main


## 技能栏是临时上下文面板：只有「面板内部」的点击属于它。
## 左键外部：关闭后让原操作继续；右键外部：关闭并吃掉这次右键。
## 右键技能主人格：没开时打开；开着时同一主人关闭，另一主人切换。
func handle_input(event: InputEvent) -> void:
	if _m._skill_targeting_active() or _m._cloud_targeting_active():
		return
	if not (event is InputEventMouseButton):
		return
	var button := event as InputEventMouseButton
	if not button.pressed:
		return
	var is_left := button.button_index == MOUSE_BUTTON_LEFT
	var is_right := button.button_index == MOUSE_BUTTON_RIGHT
	if not is_left and not is_right:
		return

	var showing: bool = _any_menu_showing()
	var actor := skill_owner_at_global(button.position)

	if showing:
		if _contains_any_menu_point(button.position):
			return
		var same_actor := is_same_skill_actor(actor)
		close_menu()
		if is_right:
			# 右键是「关闭」手势：只关闭，不把这次右键再传给宝箱/棋盘等。
			if not actor.is_empty() and not same_actor:
				open_menu(actor)
			_m.get_viewport().set_input_as_handled()
		# 左键不标记 handled：技能栏先收起，原本的移动/购买/拖拽等继续执行。
		return

	if not is_right:
		return
	# 攻击瞄准/拖拽/出售拖拽优先用右键取消，不抢它们的输入。
	if is_instance_valid(_m._attack_gesture) and _m._attack_gesture.is_aiming():
		return
	if is_instance_valid(_m._drag_layer) and _m._drag_layer.dragging:
		return
	if is_instance_valid(_m._sell_shovel) and _m._sell_shovel.is_dragging():
		return

	if not actor.is_empty() and open_menu(actor):
		_m.get_viewport().set_input_as_handled()


func _any_menu_showing() -> bool:
	if is_instance_valid(_m._skill_menu) and _m._skill_menu.is_showing():
		return true
	if is_instance_valid(_m._treasure_menu) and _m._treasure_menu.is_showing():
		return true
	if is_instance_valid(_m._sandbox_stat_menu) and _m._sandbox_stat_menu.is_showing():
		return true
	return false


func _contains_any_menu_point(point: Vector2) -> bool:
	if is_instance_valid(_m._skill_menu) and _m._skill_menu.is_showing() \
		and _m._skill_menu.contains_global_point(point):
		return true
	if is_instance_valid(_m._treasure_menu) and _m._treasure_menu.is_showing() \
		and _m._treasure_menu.contains_global_point(point):
		return true
	if is_instance_valid(_m._sandbox_stat_menu) and _m._sandbox_stat_menu.is_showing() \
		and _m._sandbox_stat_menu.contains_global_point(point):
		return true
	return false


## 单机沙盒状态（只有沙盒才启用「沙盒调整」面板；联机/热座无此入口）。
func _is_sandbox_state(state) -> bool:
	return _m._sandbox_mode and state != null and state.is_sandbox()


## 右键位置的主人：英雄优先，其次是带技能或已装备宝器的当前方普通棋子。
## 单机沙盒内放宽为任意棋盘存活棋子 / 英雄（双方、包括分身、已行动 / 召唤失调），
## 技能栏/宝器栏是否同时打开仍由 open_menu 按原资格判断。
func skill_owner_at_global(global_pos: Vector2) -> Dictionary:
	if not is_instance_valid(_m._board):
		return {}
	var cell: Vector2i = _m._board.cell_at_global(global_pos)
	if cell == Vector2i(-1, -1):
		return {}
	for side in ["player", "enemy"]:
		if _m._board.hero_cell(side) == cell \
			and is_instance_valid(_m._board.unit_view("%s_hero" % side)):
			return {"kind": "hero", "side": side, "unit_id": "%s_hero" % side}

	var state = _m._current_match_state()
	if state == null or state.board == null:
		return {}
	var unit_id := str(state.board.unit_at(cell))
	if unit_id == "":
		return {}
	var unit = state.find_unit(unit_id)
	if unit == null or unit.is_hero or not unit.is_alive():
		return {}
	if _is_sandbox_state(state):
		return {"kind": "piece", "side": str(unit.side), "unit_id": unit_id}
	# 身外化身分身不可被玩家操控：右键不开技能栏（介绍框仍可悬停）。
	if SHENWAI_ART.is_clone(unit):
		return {}
	if str(unit.side) != str(state.active_side) or str(unit.side) != _m._display_side():
		return {}
	var has_skill: bool = not _m._skill_entries.piece_skill_entries(unit).is_empty()
	var has_treasure: bool = not _m._treasure_entries.treasure_entry(unit).is_empty()
	if not has_skill and not has_treasure:
		return {}
	return {"kind": "piece", "side": str(unit.side), "unit_id": unit_id}


func is_same_skill_actor(actor: Dictionary) -> bool:
	if actor.is_empty():
		return false
	return str(actor.get("kind", "")) == _m._skill_actor_kind \
		and str(actor.get("unit_id", "")) == _m._skill_unit_id


## 打开菜单只做 UI 校验，不扣金币、不消耗行动、不改任何状态。
## 单机沙盒：任意棋盘棋子 / 英雄都可开「沙盒调整」面板；若同时满足原技能栏 / 宝器栏
## 资格（当前方 & display 侧 & 有技能或宝器），则并进同一块右键上下文（同开同关）。
func open_menu(actor: Dictionary) -> bool:
	if _m._settings.is_open():
		return false
	# 战斗表现期间全锁：不允许再开技能栏（关闭不受影响）。
	if _m._combat_visuals != null and _m._combat_visuals.is_busy():
		return false
	var state = _m._current_match_state()
	if not _can_open_state(state):
		return false
	var side := str(actor.get("side", ""))
	var player = state.get_player(side)
	if player == null:
		return false
	var contexts := _resolve_open_contexts(state, side, actor)
	if contexts.is_empty():
		return false
	_prepare_open()
	_store_open_actor(actor, state)
	_show_open_contexts(contexts, player)
	set_context_panel_open(true)
	return true


func _can_open_state(state) -> bool:
	if state == null or state.is_match_over():
		return false
	if state.phase != _m.MatchFlowScript.PHASE_TURN_ACTIONS:
		return false
	if state.is_pending_merge() or state.is_pending_chest():
		return false
	return true


## 解析本次右键可开的上下文：非沙盒只有技能栏 / 宝器栏；沙盒额外有调整面板。
func _resolve_open_contexts(state, side: String, actor: Dictionary) -> Dictionary:
	var can_skill: bool = str(state.active_side) == side \
		and _m._display_side() == side \
		and _m.ActionGateRulesScript.check(
			state, side, _m.ActionGateRulesScript.CMD_INTERACT
		) == ""
	var context := {}
	var sandbox_context := {}
	if _is_sandbox_state(state):
		sandbox_context = _m._sandbox_adjust.menu_context(state, actor)
		if can_skill and has_skill_context(state, side, actor):
			context = menu_context(state, side, actor)
	elif can_skill:
		context = menu_context(state, side, actor)
	if context.is_empty() and sandbox_context.is_empty():
		return {}
	return {"skill": context, "sandbox": sandbox_context}


func _prepare_open() -> void:
	_m._clear_board_selection()
	_m._cancel_attack_gesture()
	_m._cancel_cloud_targeting()
	_m._hide_piece_info()
	_m._hide_wall_info(true)
	_m._hide_ground_treasure_info(true)
	if is_instance_valid(_m._drag_layer) and _m._drag_layer.dragging:
		_m._drag_layer.cancel()
	if is_instance_valid(_m._sell_shovel) and _m._sell_shovel.is_dragging():
		_m._sell_shovel.cancel()


func _store_open_actor(actor: Dictionary, state) -> void:
	_m._skill_side = str(actor.get("side", ""))
	_m._skill_actor_kind = str(actor.get("kind", ""))
	_m._skill_unit_id = str(actor.get("unit_id", ""))
	_m._skill_active_side = str(state.active_side)


## 按解析结果打开技能栏 / 宝器栏，并在沙盒把调整面板叠到同一列（同左缘，上/下）。
func _show_open_contexts(contexts: Dictionary, player) -> void:
	var context: Dictionary = contexts.get("skill", {})
	var sandbox_context: Dictionary = contexts.get("sandbox", {})
	var skills: Array = context.get("skills", [])
	var treasure: Dictionary = context.get("treasure", {})
	var anchor: Rect2 = context.get("anchor", Rect2())
	var skill_showing := false
	var skill_rect := Rect2()
	if not skills.is_empty():
		_m._skill_menu.show_for(
			anchor, str(context["title"]), skills,
			int(player.gold), bool(context["can_act"]),
			_m.size, _m._skill_ui()
		)
		skill_showing = _m._skill_menu.is_showing()
		if skill_showing:
			skill_rect = _m._skill_menu.panel_global_rect()
	if not treasure.is_empty() and is_instance_valid(_m._treasure_menu):
		_m._treasure_menu.show_for(
			treasure, anchor, skill_rect, skill_showing, _m.size, _m._skill_ui()
		)
	if not sandbox_context.is_empty() and is_instance_valid(_m._sandbox_stat_menu):
		var column: Dictionary = _m._sandbox_adjust.column_rect(skill_showing, skill_rect)
		_m._sandbox_stat_menu.show_for(
			sandbox_context["anchor"], column["rect"], bool(column["has"]),
			str(sandbox_context["title"]),
			int(sandbox_context["atk"]), int(sandbox_context["hp"]),
			int(sandbox_context["max_hp"]),
			_m.size, _m._skill_ui()
		)


## 该主人当前是否有可显示的技能栏内容（英雄技能 / 棋子技能 / 宝器）。
## 沙盒里用于避免无技能英雄触发「该英雄尚无技能」toast，只开调整面板。
func has_skill_context(state, side: String, actor: Dictionary) -> bool:
	if str(actor.get("kind", "")) == "hero":
		return not _m._skill_entries.hero_skill_entries(side).is_empty()
	var unit = state.find_unit(str(actor.get("unit_id", "")))
	if unit == null or not unit.is_alive():
		return false
	if not _m._skill_entries.piece_skill_entries(unit).is_empty():
		return true
	return _m._treasure_entries != null \
		and not _m._treasure_entries.treasure_entry(unit).is_empty()


## 技能主的技能行/标题/锚点/可行动状态；空字典表示这个主人没有可开的技能栏。
func menu_context(state, side: String, actor: Dictionary) -> Dictionary:
	var kind := str(actor.get("kind", ""))
	var unit_id := str(actor.get("unit_id", ""))
	var unit = state.find_unit(unit_id)
	if unit == null or not unit.is_alive() or not is_instance_valid(_m._board):
		return {}
	var skills: Array = []
	var treasure: Dictionary = {}
	var title := ""
	var can_act := true
	var anchor := Rect2()
	if kind == "hero":
		skills = _m._skill_entries.hero_skill_entries(side)
		if skills.is_empty():
			_m._show_toast("该 英 雄 尚 无 技 能")
			return {}
		title = _m._skill_entries.hero_display_name(unit)
		can_act = _m._skill_entries.hero_actionable_now(side)
		anchor = _m._board.cell_global_rect(_m._board.hero_cell(side))
	else:
		skills = _m._skill_entries.piece_skill_entries(unit)
		treasure = _m._treasure_entries.treasure_entry(unit) if _m._treasure_entries != null else {}
		if skills.is_empty() and treasure.is_empty():
			return {}
		title = _m._piece_display_name(
			_m._skill_entries.piece_data(str(unit.def_id)), str(unit.def_id)
		)
		# 多格单位（法天象地 3×3 等）按 footprint 包围盒定位技能栏 / 宝器栏，
		# 不再从中心单格展开压住大图；取不到 footprint 时回退原 unit.pos 单格。
		var cells: Array = state.board.footprint_of(str(unit.get("battle_unit_id")))
		if not cells.is_empty():
			anchor = _m._board.footprint_global_rect(cells)
		if anchor.size.x <= 0.0 or anchor.size.y <= 0.0:
			anchor = _m._board.cell_global_rect(unit.pos)
	return {
		"kind": kind,
		"unit_id": unit_id,
		"skills": skills,
		"treasure": treasure,
		"title": title,
		"can_act": can_act,
		"anchor": anchor,
	}


func close_menu(animate := true) -> void:
	if is_instance_valid(_m._skill_menu) and _m._skill_menu.is_showing():
		_m._skill_menu.hide_menu(animate)
	if is_instance_valid(_m._treasure_menu) and _m._treasure_menu.is_showing():
		_m._treasure_menu.hide_menu(animate)
	if is_instance_valid(_m._sandbox_stat_menu) and _m._sandbox_stat_menu.is_showing():
		_m._sandbox_stat_menu.hide_menu(animate)
	_m._skill_side = ""
	_m._skill_actor_kind = ""
	_m._skill_unit_id = ""
	_m._skill_active_side = ""
	set_context_panel_open(false)


## 主动面板开合时切换「沙盒仓库整体封锁」；状态以菜单实际可见性为准，
## 覆盖 hide_menu 的各条直接收起路径。开合切换式，无每帧轮询。
func set_context_panel_open(open: bool) -> void:
	if _m._sandbox_wiring != null:
		_m._sandbox_wiring.set_context_panel_open(open)


## 键盘/外部浮层用：技能栏或宝器栏开着则关闭并返回 true。
func dismiss_menu(animate := true) -> bool:
	if not _any_menu_showing():
		return false
	close_menu(animate)
	return true


## 每次状态同步后校正菜单：换手、宝箱/三合、结算、主人移动/死亡都跟随。
func sync_menu() -> void:
	if not _any_menu_showing():
		return
	var state = _m._current_match_state()
	if not _sync_state_ok(state):
		close_menu(false)
		return
	if _is_sandbox_state(state):
		_m._sandbox_adjust.sync_context(self)
		return
	var unit = state.find_unit(_m._skill_unit_id)
	var player = state.get_player(_m._skill_side)
	if unit == null or not unit.is_alive() or player == null \
		or str(state.active_side) != _m._skill_side or _m._display_side() != _m._skill_side:
		close_menu(false)
		return
	var context := _non_sandbox_context(unit)
	if context.is_empty():
		close_menu(false)
		return
	_refresh_regular_menus(context, int(player.gold))
	set_context_panel_open(_any_menu_showing())


func _sync_state_ok(state) -> bool:
	if state == null or state.is_match_over() or _m._settings.is_open():
		return false
	if state.is_pending_merge() or state.is_pending_chest():
		return false
	return state.phase == _m.MatchFlowScript.PHASE_TURN_ACTIONS


## 非沙盒（热座 / 联机）技能栏 / 宝器栏内容与锚点；空字典表示没有可显示的菜单。
func _non_sandbox_context(unit) -> Dictionary:
	var skills: Array = []
	var treasure: Dictionary = {}
	if _m._skill_actor_kind == "piece":
		skills = _m._skill_entries.piece_skill_entries(unit)
		treasure = _m._treasure_entries.treasure_entry(unit) if _m._treasure_entries != null else {}
		if skills.is_empty() and treasure.is_empty():
			return {}
	else:
		skills = _m._skill_entries.hero_skill_entries(_m._skill_side)
		if skills.is_empty():
			return {}
	return {
		"skills": skills,
		"treasure": treasure,
		"anchor": _m._skill_entries.actor_global_rect(unit),
	}


func _refresh_regular_menus(context: Dictionary, gold: int) -> void:
	var skills: Array = context["skills"]
	var treasure: Dictionary = context["treasure"]
	var anchor: Rect2 = context["anchor"]
	var treasure_showing: bool = is_instance_valid(_m._treasure_menu) \
		and _m._treasure_menu.is_showing()
	# 技能栏内容变化（如强化被移除/变身）时按需关闭或刷新。
	if is_instance_valid(_m._skill_menu) and _m._skill_menu.is_showing():
		if skills.is_empty():
			_m._skill_menu.hide_menu(false)
		else:
			var can_act: bool = _m._skill_entries.hero_actionable_now(_m._skill_side) \
				if _m._skill_actor_kind == "hero" else true
			_m._skill_menu.reposition(anchor, _m.size, _m._skill_ui())
			_m._skill_menu.update_context(gold, can_act)
	# 宝器栏跟随：宝器被卸下/变化（含变身挂起状态）时刷新或关闭。
	if treasure_showing:
		if treasure.is_empty():
			_m._treasure_menu.hide_menu(false)
		else:
			var skill_showing: bool = is_instance_valid(_m._skill_menu) and _m._skill_menu.is_showing()
			var skill_rect: Rect2 = _m._skill_menu.panel_global_rect() if skill_showing else Rect2()
			_m._treasure_menu.reposition(
				treasure, anchor, skill_rect, skill_showing, _m.size, _m._skill_ui()
			)


## 瞄准中若回合/待处理状态/设置变化，立即退出，避免对着过期目标释放。
func sync_targeting() -> void:
	if not _m._skill_targeting_active():
		return
	var state = _m._current_match_state()
	if state == null or _m._settings.is_open() or state.is_match_over() \
		or state.is_pending_merge() or state.is_pending_chest() \
		or state.phase != _m.MatchFlowScript.PHASE_TURN_ACTIONS:
		_m._cancel_skill_targeting()


## 点击技能按钮：重新做一次权威校验。
func on_chosen(skill_id: String) -> void:
	activate(skill_id, false)


## 按住技能按钮超过阈值：同一套校验，但沿用手上这次左键按压直接拉箭。
func on_held(skill_id: String) -> void:
	activate(skill_id, true)


func activate(skill_id: String, carry_press: bool) -> void:
	var side = _m._skill_side
	var actor_kind = _m._skill_actor_kind
	var unit_id = _m._skill_unit_id
	if not is_instance_valid(_m._skill_menu) or not _m._skill_menu.is_showing():
		return
	var entry = _m._skill_entries.entry_by_id(skill_id)
	close_menu()
	if entry.is_empty():
		return

	var state = _m._current_match_state()
	if state == null or state.is_match_over() or side == "":
		return
	var unit = state.find_unit(unit_id)
	if unit == null or not unit.is_alive():
		return
	var player = state.get_player(side)
	if player == null:
		return
	# Q13 B：冻结中英雄与普通棋子同禁全部行动（含免费技能与英雄技能）。
	if FreezeRulesScript.is_frozen(unit):
		_m._show_toast(ZHEYU_HELPER.FROZEN_DETAIL)
		return

	if actor_kind == "piece":
		activate_piece_skill(unit, entry, carry_press)
		return

	if not _m._skill_entries.hero_actionable_now(side):
		_m._show_toast("该 英 雄 本 回 合 已 行 动")
		return
	var cost := int(entry.get("cost", 0))
	if int(player.gold) < cost:
		_m._show_toast("金 币 不 足")
		return

	# 扣金/行动/伤害都由核心在释放时处理；这里只进入选目标。
	_m._begin_skill_targeting(unit_id, skill_id, carry_press)


## 普通棋子技能：筋斗云选格；火眼金睛选敌方目标；隐身法直接施放。
func activate_piece_skill(unit, entry: Dictionary, carry_press: bool) -> void:
	match str(entry.get("kind", "")):
		"passive":
			# 三头六臂等纯被动：不可点击释放，不做任何操作、不提示「未接入」。
			return
		"cloud":
			var config = _m.get_node_or_null("/root/ConfigDB")
			var ability: Dictionary = config.get_ability(str(entry.get("id", ""))) \
				if config != null else {}
			var code: String = _m.CloudRulesScript.check(
				_m._current_match_state(), unit, ability
			)
			if code != "":
				_m._show_toast(_m._cloud_error_text(code))
				return
			_m._begin_cloud_targeting(str(unit.battle_unit_id), str(entry.get("id", "")))
		"huoyan":
			var config = _m.get_node_or_null("/root/ConfigDB")
			var ability: Dictionary = config.get_ability(str(entry.get("id", ""))) \
				if config != null else {}
			var state = _m._current_match_state()
			var code: String = HuoyanRulesScript.check_caster(state, unit, ability)
			if code == "" and not HuoyanRulesScript.can_use(state, unit, ability):
				code = HuoyanRulesScript.ERR_NO_TARGET
			if code != "":
				_m._show_toast(_m._huoyan_error_text(code))
				return
			_m._begin_skill_targeting(
				str(unit.battle_unit_id), str(entry.get("id", "")), carry_press
			)
		"qishier":
			var config = _m.get_node_or_null("/root/ConfigDB")
			var ability: Dictionary = config.get_ability(str(entry.get("id", ""))) \
				if config != null else {}
			var state = _m._current_match_state()
			var qishier_code: String = QishierRulesScript.check(state, unit, ability)
			if qishier_code == "" and not QishierRulesScript.can_use(state, unit, ability):
				qishier_code = QishierRulesScript.ERR_NO_TARGET
			if qishier_code != "":
				if qishier_code == QishierRulesScript.ERR_CANNOT_ACT and _quota_skill_spent(unit):
					_m._show_toast("本 回 合 已 用 过 主 动 技 能")
				else:
					_m._show_toast(_m._qishier_error_text(qishier_code))
				return
			_m._begin_skill_targeting(
				str(unit.battle_unit_id), str(entry.get("id", "")), carry_press
			)
		"shield":
			var config = _m.get_node_or_null("/root/ConfigDB")
			var ability: Dictionary = config.get_ability(str(entry.get("id", ""))) \
				if config != null else {}
			var state = _m._current_match_state()
			var shield_code: String = ProtectionShieldRulesScript.check(state, unit, ability)
			if shield_code == "" \
				and ProtectionShieldRulesScript.targets(state, unit, ability).is_empty():
				shield_code = ProtectionShieldRulesScript.ERR_NO_TARGET
			if shield_code != "":
				if shield_code == ProtectionShieldRulesScript.ERR_CANNOT_ACT \
					and _quota_skill_spent(unit):
					_m._show_toast("本 回 合 已 用 过 主 动 技 能")
				else:
					_m._show_toast(_shield_error_text(shield_code, state, unit))
				return
			_m._begin_skill_targeting(
				str(unit.battle_unit_id), str(entry.get("id", "")), carry_press
			)
		"immobilize":
			var config = _m.get_node_or_null("/root/ConfigDB")
			var ability: Dictionary = config.get_ability(str(entry.get("id", ""))) \
				if config != null else {}
			var state = _m._current_match_state()
			var immobilize_code: String = ImmobilizeRulesScript.check(state, unit, ability)
			if immobilize_code == "" and not ImmobilizeRulesScript.can_use(state, unit, ability):
				immobilize_code = ImmobilizeRulesScript.ERR_NO_TARGET
			if immobilize_code != "":
				if immobilize_code == ImmobilizeRulesScript.ERR_CANNOT_ACT \
					and _quota_skill_spent(unit):
					_m._show_toast("本 回 合 已 用 过 主 动 技 能")
				else:
					_m._show_toast(_immobilize_error_text(immobilize_code))
				return
			_m._begin_skill_targeting(
				str(unit.battle_unit_id), str(entry.get("id", "")), carry_press
			)
		"wall":
			# 安检（2★/3★ 保安）：先做核心同口径预检；可放则进入空格选点（聚焦层 + 1×3/1×2/1×1 预览）。
			var config = _m.get_node_or_null("/root/ConfigDB")
			var ability: Dictionary = config.get_ability(str(entry.get("id", ""))) \
				if config != null else {}
			var state = _m._current_match_state()
			var wall_code: String = AnjianWallRulesScript.can_cast_any(state, unit, ability)
			if wall_code != "":
				if wall_code == AnjianWallRulesScript.ERR_CANNOT_ACT and _quota_skill_spent(unit):
					_m._show_toast("本 回 合 已 用 过 主 动 技 能")
				else:
					_m._show_toast(WALL_HELPER.error_text(wall_code))
				return
			_m._begin_skill_targeting(
				str(unit.battle_unit_id), str(entry.get("id", "")), carry_press
			)
		HEAL_HELPER.KIND_HEAL:
			# 奶茶妹「续杯」：0 金免费主动、不占行动；先按 core HealUnitRules 同口径预检，
			# 通过后进入友方目标瞄准（聚焦暖金框），失败只弹 toast 零副作用。
			var config = _m.get_node_or_null("/root/ConfigDB")
			var ability: Dictionary = (config.get_ability(str(entry.get("id", ""))) \
				if config != null else {}).duplicate()
			if str(ability.get("id", "")) == "":
				ability["id"] = str(entry.get("id", ""))
			var state = _m._current_match_state()
			var heal_code: String = HEAL_HELPER.check(state, unit, ability)
			if heal_code != "":
				_m._show_toast(HEAL_HELPER.error_text(heal_code, unit))
				_m._sync_all()
				return
			_m._begin_skill_targeting(
				str(unit.battle_unit_id), str(entry.get("id", "")), carry_press
			)
		"transform":
			_m._show_toast("变 身 中 · 剩 %d 回 合" % int(unit.transform_remaining_turns()))
		XIAOXUE_HELPER.KIND_CONFUSION:
			_cast_confusion(unit, entry)
		SUMMON_HELPER.KIND_SUMMON:
			_cast_summon(unit, entry)
		ZHEYU_HELPER.KIND_ACTIVE:
			_cast_zheyu(unit, entry)
		"fatian":
			_cast_fatian(unit, entry)
		"shenwai":
			_cast_shenwai(unit, entry)
		"enhancement":
			_cast_enhancement(unit, entry)
		_:
			pass


## 小雪 3★ 限定主动「雪中迷途」：无目标自施放（不进入选目标手势）。
## 核心 TargetConfusionRules 权威校验/扣金/耗行动/限定已用；失败零副作用只弹 toast。
## 本地/房主经 use_ability("", 哨兵)；联机客机只发命令，不本地扣金。
func _cast_confusion(unit, entry: Dictionary) -> void:
	var state = _m._current_match_state()
	var config = _m.get_node_or_null("/root/ConfigDB")
	var ability_id := str(entry.get("id", ""))
	var ability: Dictionary = (config.get_ability(ability_id) if config != null else {}).duplicate()
	if str(ability.get("id", "")) == "":
		ability["id"] = ability_id
	var code: String = XIAOXUE_HELPER.check(state, unit, ability)
	if code != "":
		_m._show_toast(XIAOXUE_HELPER.error_text(code, unit))
		return
	var unit_id := str(unit.battle_unit_id)
	if _m._online:
		if is_instance_valid(_m._online_turn_flow) \
			and not _m._online_turn_flow.request_use_ability(
				unit_id, ability_id, "", Vector2i(-1, -1)
			):
			_m._show_toast(XIAOXUE_HELPER.TOAST_FALLBACK)
		else:
			_m._sync_all()
		return
	if is_instance_valid(_m._local_turn_flow):
		var result: Dictionary = _m._local_turn_flow.use_ability(unit_id, ability_id, "")
		if not bool(result.get("ok", false)):
			_m._show_toast(XIAOXUE_HELPER.error_text(str(result.get("error_code", "")), unit))
		_m._sync_all()


## 贝宁主动「唤犀」：无目标自施放（不进入选目标手势）。
## 核心 SummonUnitRules 权威校验/扣金/耗行动/召唤犀玉；失败零副作用只弹 toast。
## 本地/房主经 use_ability("", 哨兵)；联机客机只发命令，不本地扣金。
func _cast_summon(unit, entry: Dictionary) -> void:
	var state = _m._current_match_state()
	var config = _m.get_node_or_null("/root/ConfigDB")
	var ability_id := str(entry.get("id", ""))
	var ability: Dictionary = (config.get_ability(ability_id) if config != null else {}).duplicate()
	if str(ability.get("id", "")) == "":
		ability["id"] = ability_id
	var code: String = SUMMON_HELPER.check(state, unit, ability)
	if code != "":
		_m._show_toast(SUMMON_HELPER.error_text(code, unit))
		return
	var unit_id := str(unit.battle_unit_id)
	if _m._online:
		if is_instance_valid(_m._online_turn_flow) \
			and not _m._online_turn_flow.request_use_ability(
				unit_id, ability_id, "", Vector2i(-1, -1)
			):
			_m._show_toast(SUMMON_HELPER.TOAST_FALLBACK)
		else:
			_m._sync_all()
		return
	if is_instance_valid(_m._local_turn_flow):
		var result: Dictionary = _m._local_turn_flow.use_ability(unit_id, ability_id, "")
		if not bool(result.get("ok", false)):
			_m._show_toast(SUMMON_HELPER.error_text(str(result.get("error_code", "")), unit))
		_m._sync_all()


## 哲宇 3★ 主动「炎之三分」：3 金免费技能、无目标自施放（不进入选目标手势）。
## 核心 ThreePointRules 权威校验/扣金/挂下一普攻覆盖与公开 cast 事件；失败零副作用只弹 toast。
func _cast_zheyu(unit, entry: Dictionary) -> void:
	var state = _m._current_match_state()
	var config = _m.get_node_or_null("/root/ConfigDB")
	var ability_id := str(entry.get("id", ""))
	var ability: Dictionary = (config.get_ability(ability_id) if config != null else {}).duplicate()
	if str(ability.get("id", "")) == "":
		ability["id"] = ability_id
	var code: String = ZHEYU_HELPER.Rules.can_cast(state, unit, ability)
	if code != "":
		_m._show_toast(ZHEYU_HELPER.error_text(code))
		return
	var unit_id := str(unit.battle_unit_id)
	if _m._online:
		if is_instance_valid(_m._online_turn_flow) \
			and not _m._online_turn_flow.request_use_ability(
				unit_id, ability_id, "", Vector2i(-1, -1)
			):
			_m._show_toast(ZHEYU_HELPER.TOAST_FALLBACK)
		else:
			_m._sync_all()
		return
	if is_instance_valid(_m._local_turn_flow):
		var result: Dictionary = _m._local_turn_flow.use_ability(unit_id, ability_id, "")
		if not bool(result.get("ok", false)):
			_m._show_toast(ZHEYU_HELPER.error_text(str(result.get("error_code", ""))))
		_m._sync_all()


## 法天象地（猴哥 3★）：同一按钮无 target，本地/房主经 use_enhancement 释放或变回。
## 合法性、扣金耗行动、公开事件全由核心 FatianRules 权威校验；这里只负责派发与错误提示。
func _cast_fatian(unit, entry: Dictionary) -> void:
	var state = _m._current_match_state()
	var config = _m.get_node_or_null("/root/ConfigDB")
	var enhancement_id := str(entry.get("id", ""))
	var ability: Dictionary = config.get_ability(enhancement_id) if config != null else {}
	var active := FatianRulesScript.is_active(unit)
	var code := ""
	if active:
		code = FatianRulesScript.check_revert(state, unit)
	else:
		code = FatianRulesScript.check(state, unit, ability)
	if code != "":
		_m._show_toast(_fatian_error_text(code))
		return
	var unit_id := str(unit.battle_unit_id)
	if _m._online:
		if is_instance_valid(_m._online_turn_flow) \
			and not _m._online_turn_flow.request_use_enhancement(unit_id, enhancement_id):
			_m._show_toast("无 法 展 开 法 相")
		else:
			_m._sync_all()
		return
	if is_instance_valid(_m._local_turn_flow):
		var result: Dictionary = _m._local_turn_flow.use_enhancement(
			unit_id, enhancement_id
		)
		if not bool(result.get("ok", false)):
			_m._show_toast(_fatian_error_text(str(result.get("error_code", ""))))
		_m._sync_all()


func _fatian_error_text(code: String) -> String:
	return MENU_TEXT.fatian_error_text(code)


## 身外化身（猴哥 3★）：无 target，核心校验后走 use_enhancement 释放。
## 与法天象地同构；失败不扣金不耗行动，绝不提示「效果还未接入」。
func _cast_shenwai(unit, entry: Dictionary) -> void:
	var state = _m._current_match_state()
	var config = _m.get_node_or_null("/root/ConfigDB")
	var enhancement_id := str(entry.get("id", ""))
	var ability: Dictionary = config.get_ability(enhancement_id) if config != null else {}
	var code := SHENWAI_HELPER.check(state, unit, ability)
	if code != "":
		if code == "ERR_CANNOT_ACT" and _quota_skill_spent(unit):
			_m._show_toast("本 回 合 已 用 过 主 动 技 能")
		else:
			_m._show_toast(_shenwai_error_text(code, state, unit))
		return
	var unit_id := str(unit.battle_unit_id)
	if _m._online:
		if is_instance_valid(_m._online_turn_flow) \
			and not _m._online_turn_flow.request_use_enhancement(unit_id, enhancement_id):
			_m._show_toast("无 法 施 放 身 外 化 身")
		else:
			_m._sync_all()
		return
	if is_instance_valid(_m._local_turn_flow):
		var result: Dictionary = _m._local_turn_flow.use_enhancement(
			unit_id, enhancement_id
		)
		if not bool(result.get("ok", false)):
			var err_code := str(result.get("error_code", ""))
			if err_code == "ERR_CANNOT_ACT" and _quota_skill_spent(unit):
				_m._show_toast("本 回 合 已 用 过 主 动 技 能")
			else:
				_m._show_toast(_shenwai_error_text(err_code, state, unit))
		_m._sync_all()


func _shenwai_error_text(code: String, state = null, unit = null) -> String:
	return SHENWAI_HELPER.detail(code, state, unit)


## 猴哥强化（隐身法）：校验后直接施放；不进入选目标。
func _cast_enhancement(unit, entry: Dictionary) -> void:
	var state = _m._current_match_state()
	var config = _m.get_node_or_null("/root/ConfigDB")
	var enhancement_id := str(entry.get("id", ""))
	var ability: Dictionary = config.get_ability(enhancement_id) if config != null else {}
	if SHENWAI_HELPER.is_shenwai_ability(ability):
		_cast_shenwai(unit, entry)
		return
	if QishierRulesScript.is_transform_ability(ability):
		_m._show_toast("变 身 中 · 不 能 再 次 释 放")
		return
	if ProtectionShieldRulesScript.is_shield_ability(ability):
		var shield_code: String = ProtectionShieldRulesScript.check(state, unit, ability)
		if shield_code == "" \
			and ProtectionShieldRulesScript.targets(state, unit, ability).is_empty():
			shield_code = ProtectionShieldRulesScript.ERR_NO_TARGET
		if shield_code != "":
			if shield_code == ProtectionShieldRulesScript.ERR_CANNOT_ACT \
				and _quota_skill_spent(unit):
				_m._show_toast("本 回 合 已 用 过 主 动 技 能")
			else:
				_m._show_toast(_shield_error_text(shield_code, state, unit))
			return
		_m._begin_skill_targeting(str(unit.battle_unit_id), enhancement_id, false)
		return
	if EnhancementRulesScript.is_action_quota_ability(ability):
		# 纯被动强化不可释放；防御性拦截，绝不提示「未接入」。
		return
	if not StealthRulesScript.has_stealth_effect(ability):
		_m._show_toast("该 强 化 效 果 还 未 接 入")
		return
	var code: String = StealthRulesScript.check(state, unit, ability)
	if code != "":
		if code == StealthRulesScript.ERR_CANNOT_ACT and _quota_skill_spent(unit):
			_m._show_toast("本 回 合 已 用 过 主 动 技 能")
		else:
			_m._show_toast(_enhancement_error_text(code))
		return
	var unit_id: String = str(unit.battle_unit_id)
	if _m._online:
		if is_instance_valid(_m._online_turn_flow) \
			and not _m._online_turn_flow.request_use_enhancement(unit_id, enhancement_id):
			_m._show_toast("无 法 使 用 隐 身 法")
		else:
			_m._sync_all()
		return
	if is_instance_valid(_m._local_turn_flow):
		var result: Dictionary = _m._local_turn_flow.use_enhancement(unit_id, enhancement_id)
		if not bool(result.get("ok", false)):
			var err_code := str(result.get("error_code", ""))
			if err_code == StealthRulesScript.ERR_CANNOT_ACT and _quota_skill_spent(unit):
				_m._show_toast("本 回 合 已 用 过 主 动 技 能")
			else:
				_m._show_toast(_enhancement_error_text(err_code))
		_m._sync_all()


## 独立额度单位（三头六臂）本回合已用掉唯一的「消耗行动技能」额度。
func _quota_skill_spent(unit) -> bool:
	return unit != null and ActionRulesScript.uses_separate_quotas(unit) \
		and bool(unit.action_skill_used_this_turn)


func _shield_error_text(code: String, state = null, unit = null) -> String:
	return MENU_TEXT.shield_error_text(code, state, unit)


func _immobilize_error_text(code: String) -> String:
	return MENU_TEXT.immobilize_error_text(code)


func _enhancement_error_text(code: String) -> String:
	return MENU_TEXT.enhancement_error_text(code)
