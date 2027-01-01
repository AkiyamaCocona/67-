extends RefCounted

## 状态同步：把权威 MatchState 刷到金币、商店、备战席、棋盘、提示与各浮层（只读状态、写视图）。

const ShopRulesScript := preload("res://core/rules/shop_rules.gd")
const EconomyRulesScript := preload("res://core/rules/economy_rules.gd")
const StarRulesScript := preload("res://core/rules/star_rules.gd")
const MergeRulesScript := preload("res://core/rules/merge_rules.gd")
const KeywordRulesScript := preload("res://core/rules/keyword_rules.gd")
const STATUS_SEAL_VIEW := preload("res://scripts/art/status_seal_view.gd")
const SHOP_VIEW := preload("res://scripts/match/state_sync_shop_view.gd")

var _m = null


## main 是 main.gd 实例。
func setup(main) -> void:
	_m = main


func sync_all() -> void:
	# 左键按 footprint 命中（法天象地九宫任一格）+ 安检墙格：注入公开解析器驱动悬停介绍栏。
	if is_instance_valid(_m._board):
		_m._board.set_unit_resolver(Callable(self, "unit_at_cell"))
		# 墙解析器为新增可选注入；旧测试假棋盘未实现时安全跳过。
		if _m._board.has_method("set_wall_resolver"):
			_m._board.set_wall_resolver(Callable(self, "wall_at_cell"))
		# 地面宝器解析器（公开状态，供棋盘悬停识别）；旧测试假棋盘安全跳过。
		if _m._board.has_method("set_ground_treasure_resolver"):
			_m._board.set_ground_treasure_resolver(Callable(self, "ground_treasure_at_cell"))
	if is_instance_valid(_m._warehouse):
		_m._warehouse.set_interactive(_m._can_place_now())
	# 胖子「减肥」：公开 turn_start_seq/events 到达即入队扣血 + 临时金币飘字（须早于 sync_gold）。
	if _m._combat_visuals != null and _m._combat_visuals.has_method("check_turn_start"):
		_m._combat_visuals.check_turn_start(current_match_state())
	# 救命毫毛：公开 haomao_events 到达即入队回放救回动画（本地/房主/客机同一路径）。
	if _m._combat_visuals != null:
		_m._combat_visuals.check_haomao(current_match_state())
	# 卵神抛硬币：公开 coinflip_seq/events 到达即入队铜钱动画并立即全锁（客机按切片回放，不本地掷骰）。
	if _m._combat_visuals != null:
		_m._combat_visuals.check_coinflip(current_match_state())
	# 法天象地：公开 fatian_seq/events 与 units[].fatian 对账整块法相（本地/房主/客机同一路径）。
	if _m._fatian_visuals != null:
		_m._fatian_visuals.sync(current_match_state())
	# 身外化身：公开 shenwai_seq/events 与 units[].shenwai_caster_id 对账（seq 幂等）。
	if _m._shenwai_visuals != null:
		_m._shenwai_visuals.sync(current_match_state())
	# 反击：公开 counterattack_seq/events 到达即入队普攻命中表现；必须排在 sync_board_units 之前
	# 先锁住被反击者/反击者视图，并排在原攻击/分身攻击之后。G1：上方 check_coinflip 先调用，
	# 嵌套反击触发的卵神抛硬币排在原攻击/反击之前（§24 已登记，房主客机同序）。
	if _m._combat_visuals != null:
		_m._combat_visuals.check_counterattack(current_match_state())
	# 贝宁「唤犀」：公开 summon_seq/events 到达即入队目标格召唤表现（本地/房主/客机同一路径；早于棋盘同步）。
	if _m._combat_visuals != null and _m._combat_visuals.has_method("check_summon"):
		_m._combat_visuals.check_summon(current_match_state())
	# 小雪：公开 confusion/misdirect/dodge 事件切片 + 迷途「迷」印状态（本地/房主/客机同一路径；早于棋盘同步）。
	if _m._combat_visuals != null and _m._combat_visuals.has_method("check_xiaoxue"):
		_m._combat_visuals.check_xiaoxue(current_match_state())
	# 奶茶妹「续杯」：公开 heal_seq/events 到达即入队治疗光环 / 绿色 +N（早于棋盘同步）。
	if _m._combat_visuals != null and _m._combat_visuals.has_method("check_heal"):
		_m._combat_visuals.check_heal(current_match_state())
	# 峰哥「援盾」：公开 divine_shield_seq/events 驱动轻金盾纹（不锁输入，早于棋盘同步）。
	if _m._combat_visuals != null and _m._combat_visuals.has_method("check_divine_shield_echo"):
		_m._combat_visuals.check_divine_shield_echo(current_match_state())
	# 哲宇「三分出手」：公开 three_point_seq/events 驱动篮球飞行 / 打铁（早于棋盘同步）。
	if _m._combat_visuals != null and _m._combat_visuals.has_method("check_three_point"):
		_m._combat_visuals.check_three_point(current_match_state())
	# 通用冻结（Q13 B）：公开 freeze_seq/events + units[].frozen_turns 驱动冰蓝霜框（早于棋盘同步）。
	if _m._combat_visuals != null and _m._combat_visuals.has_method("check_freeze"):
		_m._combat_visuals.check_freeze(current_match_state())
	# 安检墙：公开 walls / wall_events 切片回放（生成/受击/摧毁与输入锁由 wall_presentation 管理）。
	var wall_presentation = _m.get("_wall_presentation")
	if wall_presentation != null:
		wall_presentation.sync(current_match_state())
	sync_gold()
	sync_shop_from_state()
	sync_bench_from_state()
	sync_board_units()
	if _m.get("_shield_visuals") != null:
		_m._shield_visuals.sync(_m._current_match_state())
	sync_hero_stars()
	sync_pending_merge()
	_m._sync_chest_overlay()
	_m._sync_skill_menu()
	_m._sync_skill_targeting()
	_m._sync_cloud_targeting()
	_m._sync_sell_shovel()
	_m._sync_result_view()
	_m._refresh_piece_info()
	if _m.has_method("_refresh_wall_info"):
		_m._refresh_wall_info()
	if _m.has_method("_refresh_ground_treasure_info"):
		_m._refresh_ground_treasure_info()
	if is_instance_valid(_m._local_turn_flow):
		_m._local_turn_flow.refresh_action_state()
	elif is_instance_valid(_m._online_turn_flow):
		_m._online_turn_flow.refresh_action_state()
	# 战斗表现期间全锁：HUD 最后再压一次，队列空闲时会重新 _sync_all() 恢复。
	if _m._combat_visuals != null and _m._combat_visuals.is_busy():
		var hud = _m._current_hud()
		if is_instance_valid(hud):
			hud.set_enabled(false)


## 逻辑格上的公开单位（供棋盘左键 footprint 命中；只读，不执行规则）。
func unit_at_cell(cell: Vector2i):
	var state = current_match_state()
	if state == null or state.board == null:
		return null
	return state.find_unit(str(state.board.unit_at(cell)))


## 逻辑格上的公开墙 id（供棋盘墙格悬停识别；无墙返回空串；只读公开状态）。
func wall_at_cell(cell: Vector2i) -> String:
	var state = current_match_state()
	if state == null or state.board == null:
		return ""
	return str(state.board.wall_at(cell))


## 逻辑格上的公开地面宝器条目（供棋盘宝器格悬停识别；无宝器返回空字典；只读公开状态）。
func ground_treasure_at_cell(cell: Vector2i) -> Dictionary:
	var state = current_match_state()
	if state == null or state.board == null:
		return {}
	return state.board.ground_treasure_at(cell)


## 单机/热座看当前行动方；联机始终看 local_side。
func display_side() -> String:
	if _m._online and _m._net != null:
		return str(_m._net.local_side)
	var state = current_match_state()
	if state == null:
		return "player"
	return str(state.active_side)


func sync_gold() -> void:
	if not is_instance_valid(_m._gold_purse):
		return
	var state = null
	if is_instance_valid(_m._local_turn_flow) and _m._local_turn_flow.director != null:
		state = _m._local_turn_flow.director.state
	elif is_instance_valid(_m._online_turn_flow) and _m._online_turn_flow.director != null:
		state = _m._online_turn_flow.director.state
	if state == null:
		return

	var side := display_side()
	var player = state.get_player(side)
	if player == null:
		return

	# 金币上限 = 基础上限 + 玩家永久上限加成（肾王被动 gold_cap_bonus；公开状态）。
	var cap = EconomyRulesScript.gold_cap_for_player(_m._economy, player)
	_m._gold_purse.set_gold(int(player.gold), cap)


func current_match_state():
	if is_instance_valid(_m._local_turn_flow) and _m._local_turn_flow.director != null:
		return _m._local_turn_flow.director.state
	if is_instance_valid(_m._online_turn_flow) and _m._online_turn_flow.director != null:
		return _m._online_turn_flow.director.state
	return null


## 商店星级/当前升级价/可交互状态都从状态同步；视图不自己算规则。
func sync_shop_from_state() -> void:
	if not is_instance_valid(_m._shop):
		return
	var state = current_match_state()
	if state == null:
		return
	var side := display_side()
	var player = state.get_player(side)
	if player == null:
		return

	var maxed: bool = ShopRulesScript.is_max_level(player, _m._shop_pool)
	var cost = 0 if maxed else ShopRulesScript.current_upgrade_cost(player, _m._shop_pool)
	_m._shop.set_level(int(player.shop_level))
	_m._shop.set_upgrade_cost(cost, maxed)
	_m._shop.set_locked(bool(player.shop_locked))
	_m._shop.set_slots(shop_slot_entries(player))

	var can_act: bool = _m.ActionGateRulesScript.check(
		state, side, _m.ActionGateRulesScript.CMD_INTERACT
	) == ""
	if _m._combat_visuals != null and _m._combat_visuals.is_busy():
		can_act = false
	var chest_mine: bool = state.is_pending_chest() and state.pending_chest_side() == side
	if chest_mine:
		_m._shop.set_interactive(false)
		_m._shop.set_slots_hover_only(true)
	else:
		_m._shop.set_slots_hover_only(false)
		_m._shop.set_interactive(can_act)


## 把状态里的 5 格商店转成视图显示数据（条目组装在 state_sync_shop_view.gd；视图不读 ConfigDB）。
func shop_slot_entries(player) -> Array:
	return SHOP_VIEW.shop_slot_entries(_m, player)


func faction_color(piece: Dictionary) -> Color:
	return SHOP_VIEW.faction_color(_m, piece)


## 备战席：固定 8 格；空格也下发，方便视图保持位置。
func sync_bench_from_state() -> void:
	if not is_instance_valid(_m._bench):
		return
	var state = current_match_state()
	if state == null:
		return
	var player = state.get_player(display_side())
	if player == null:
		return
	player.ensure_bench()
	var config = _m.get_node_or_null("/root/ConfigDB")
	var entries: Array = []
	var pending_chest_here: bool = state.is_pending_chest() \
		and state.pending_chest_side() == display_side()
	for i in player.bench.size():
		if player.bench_is_chest(i):
			entries.append({
				"kind": "chest",
				"rarity": player.bench_chest_rarity(i),
				"opened": pending_chest_here and state.pending_chest_index() == i,
			})
			continue
		var piece_id: String = player.bench_piece(i)
		if player.is_bench_empty(i):
			entries.append({"empty": true})
			continue
		var piece: Dictionary = config.get_piece(piece_id) if config != null else {}
		var star: int = player.bench_star(i)
		var bonuses: Dictionary = player.bench_bonuses(i)
		var stats := StarRulesScript.stats_for(
			piece, star, state.star_scaling, bonuses
		)
		var base_stats := StarRulesScript.base_stats_for(
			piece, star, state.star_scaling
		)
		# 固有词条 + 备战席保存的完整关键词状态；用于令牌印章。
		var keywords: Dictionary = KeywordRulesScript.innate_keywords(piece, star)
		var stored_keywords: Dictionary = player.bench_keywords(i)
		for key in stored_keywords:
			keywords[str(key)] = int(stored_keywords[key])
		entries.append({
			"empty": false,
			"piece_id": piece_id,
			"piece": piece,
			"color": faction_color(piece),
			"star": star,
			"hp": int(stats.get("hp", 0)),
			"max_hp": int(stats.get("hp", 0)),
			"atk": int(stats.get("atk", 0)),
			"base_hp": int(base_stats.get("hp", 0)),
			"base_atk": int(base_stats.get("atk", 0)),
			"keywords": keywords,
			"jingang": player.bench_enhancements(i).has(STATUS_SEAL_VIEW.JINGANG_ID),
		})
	_m._bench.set_slots(entries)
	_m._bench.set_slot_locks(player.locked_bench_slots())


func sync_board_units() -> void:
	if not is_instance_valid(_m._board):
		return
	var state = current_match_state()
	if state == null:
		return
	_m._board.set_view_side(_m._board_view_side())
	_m._board.sync_units(state.get_units(), state.star_scaling)
	_m._board.sync_ground_treasures(state.board.ground_treasures())
	var director = null
	if is_instance_valid(_m._local_turn_flow) and _m._local_turn_flow.director != null:
		director = _m._local_turn_flow.director
	elif is_instance_valid(_m._online_turn_flow) and _m._online_turn_flow.director != null:
		director = _m._online_turn_flow.director
	if director != null:
		var chest_hover: bool = state.is_pending_chest() \
			and state.pending_chest_side() == display_side()
		if chest_hover:
			_m._board.set_actionable_units([])
			_m._board.set_hoverable_units(director.hoverable_unit_ids())
		else:
			_m._board.set_hoverable_units([])
			_m._board.set_actionable_units(
				director.actionable_unit_ids(), director.highlightable_unit_ids()
			)


## 英雄左上角展示星级：暂定等于英雄所属方自己的商店等级。
## 商店等级是公开信息，联机快照已包含双方 shop_level，不新增命令或隐藏信息。
func sync_hero_stars() -> void:
	if not is_instance_valid(_m._board):
		return
	var state = current_match_state()
	if state == null:
		return
	var stars: Dictionary = {}
	for side in ["player", "enemy"]:
		var player = state.get_player(side)
		if player != null:
			stars[side] = int(player.shop_level)
	_m._board.set_hero_stars(stars)


## 三合一待放置：只有当前行动方（联机为 local_side）看到提示和可选格。
func sync_pending_merge() -> void:
	if not is_instance_valid(_m._merge_prompt):
		return
	var state = current_match_state()
	if state == null or not state.is_pending_merge():
		_m._merge_prompt.set_visible_prompt(false)
		if is_instance_valid(_m._board):
			_m._board.clear_place_targets()
		return

	var pending: Dictionary = state.pending_merge
	var side := str(pending.get("side", ""))
	var local_can_place = not _m._online
	if _m._online and _m._net != null:
		local_can_place = side == str(_m._net.local_side)
	if not local_can_place:
		_m._merge_prompt.set_visible_prompt(false)
		return

	var cells: Array = MergeRulesScript.pending_cells(state, side)
	if cells.is_empty():
		_m._merge_prompt.set_visible_prompt(false)
		return

	var piece_id := str(pending.get("piece_id", ""))
	var config = _m.get_node_or_null("/root/ConfigDB")
	var piece: Dictionary = config.get_piece(piece_id) if config != null else {}
	var name = _m._piece_display_name(piece, piece_id)
	var star := int(pending.get("star", 1))
	if is_instance_valid(_m._board):
		_m._board.set_place_targets(cells)
	_m._merge_prompt.show_prompt(name, star, cells, Callable(self, "board_cell_at_global"))


func board_cell_at_global(global_pos: Vector2) -> Vector2i:
	if not is_instance_valid(_m._board):
		return Vector2i(-1, -1)
	return _m._board.cell_at_global(global_pos)


func on_merge_cell_chosen(cell: Vector2i) -> void:
	if cell == Vector2i(-1, -1):
		return
	if _m._online:
		if is_instance_valid(_m._online_turn_flow):
			if _m._online_turn_flow.request_place_merged_piece(cell):
				sync_all()
		return
	if is_instance_valid(_m._local_turn_flow):
		var result: Dictionary = _m._local_turn_flow.place_merged_piece(cell)
		if not bool(result.get("ok", false)):
			_m._show_toast(_m._error_text(str(result.get("error_code", ""))))
	sync_all()
