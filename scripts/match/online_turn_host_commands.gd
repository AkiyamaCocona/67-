extends RefCounted

## 房主端：客机命令的分发与执行；非法/过期命令用最新快照把客机拉回权威状态。
## 由 online_turn_flow.gd 持有，直接接 NetSession.match_command_received。

const PARSERS := preload("res://scripts/match/online_command_parsers.gd")
## 分身识别只走公开绑定字段（shenwai_caster_id），不按 def_id 硬编码；与核心 is_clone 同口径。
const ShenwaiRulesScript := preload("res://core/rules/shenwai_rules.gd")

var _f = null


## flow 是 online_turn_flow.gd 实例。
func setup(flow) -> void:
	_f = flow


func on_command_received(side: String, command: String, payload: Dictionary) -> void:
	if not _f._host or _f.director == null or _f.director.state == null:
		return
	var state = _f.director.state
	if side != state.active_side or state.is_match_over():
		resync_client()
		return

	if state.is_pending_merge():
		if command != _f.COMMAND_PLACE_MERGED_PIECE or side != state.pending_merge_side():
			resync_client()
			return
		var place_payload: Dictionary = PARSERS.parse_place_merged(payload)
		if place_payload.is_empty():
			resync_client()
			return
		var place_result: Dictionary = _f.director.place_merged_piece(side, place_payload["cell"])
		if not bool(place_result.get("ok", false)):
			resync_client()
			return
		_f._clear_selection()
		_f._broadcast_snapshot()
		_f._refresh()
		return

	# 宝箱强制选择期间：只接受“选奖励”；重新打开同一宝箱只回快照。
	if state.is_pending_chest():
		if command == _f.COMMAND_CHOOSE_CHEST_REWARD:
			var chest_pick: Dictionary = PARSERS.parse_choose_chest(payload)
			if chest_pick.is_empty() \
				or state.pending_chest_side() != side \
				or int(chest_pick["index"]) != state.pending_chest_index():
				resync_client()
				return
			var chest_result: Dictionary = _f.director.choose_chest_reward(
				int(chest_pick["index"]), int(chest_pick["choice"])
			)
			if not bool(chest_result.get("ok", false)):
				resync_client()
				return
			_f._clear_selection()
			_f._broadcast_snapshot()
			_f._refresh()
			return
		if command == _f.COMMAND_OPEN_CHEST:
			var reopen: Dictionary = PARSERS.parse_open_chest(payload)
			if not reopen.is_empty() and int(reopen["index"]) == state.pending_chest_index():
				_f._broadcast_snapshot()
				_f._refresh()
				return
		resync_client()
		return

	if command == _f.COMMAND_END_TURN:
		_f.director.end_turn()
		return

	if command == _f.COMMAND_OPEN_CHEST:
		var open_payload: Dictionary = PARSERS.parse_open_chest(payload)
		if open_payload.is_empty():
			resync_client()
			return
		var open_result: Dictionary = _f.director.open_chest(int(open_payload["index"]))
		if not bool(open_result.get("ok", false)):
			resync_client()
			return
		_f._clear_selection()
		_f._broadcast_snapshot()
		_f._refresh()
		return

	if command == _f.COMMAND_CHOOSE_CHEST_REWARD:
		# 没有 pending_chest 时选奖励一律拒绝。
		resync_client()
		return

	if command == _f.COMMAND_MOVE_UNIT:
		var parsed: Dictionary = PARSERS.parse_move(payload)
		if parsed.is_empty():
			resync_client()
			return
		# 身外化身是不可操控的自动单位：任何经命令通道的 move_unit 一律拒绝，
		# 防止伪造命令把分身当普通棋子移动（读公开 shenwai_caster_id 判 is_clone，不硬编码 id）。
		var moving_unit = state.find_unit(str(parsed["unit_id"]))
		if ShenwaiRulesScript.is_clone(moving_unit):
			resync_client()
			return
		var result: Dictionary = _f.director.move_unit(str(parsed["unit_id"]), parsed["cell"])
		if not result.ok:
			resync_client()
			return
		_f._clear_selection()
		_f._broadcast_snapshot()
		_f._refresh()
		return

	if command == _f.COMMAND_UNLOCK_BENCH:
		var bench_payload: Dictionary = PARSERS.parse_unlock_bench(payload)
		if bench_payload.is_empty():
			resync_client()
			return
		var bench_result: Dictionary = _f.director.unlock_bench_slot(int(bench_payload["index"]))
		if not bool(bench_result.get("ok", false)):
			resync_client()
			return
		_f._broadcast_snapshot()
		_f._refresh()
		return

	if command == _f.COMMAND_UPGRADE_SHOP:
		var upgrade_result: Dictionary = _f.director.upgrade_shop()
		if not upgrade_result.ok:
			resync_client()
			return
		_f._broadcast_snapshot()
		_f._refresh()
		return

	if command == _f.COMMAND_REFRESH_SHOP:
		var refresh_result: Dictionary = _f.director.refresh_shop()
		if not refresh_result.ok:
			resync_client()
			return
		_f._broadcast_snapshot()
		_f._refresh()
		return

	if command == _f.COMMAND_SET_SHOP_LOCK:
		var locked_value = payload.get("locked", null)
		if typeof(locked_value) != TYPE_BOOL:
			resync_client()
			return
		var lock_result: Dictionary = _f.director.set_shop_lock(side, bool(locked_value))
		if not lock_result.ok:
			resync_client()
			return
		_f._broadcast_snapshot()
		_f._refresh()
		return

	if command == _f.COMMAND_BUY_PIECE:
		var buy_payload: Dictionary = PARSERS.parse_buy(payload)
		if buy_payload.is_empty():
			resync_client()
			return
		var buy_result: Dictionary = _f.director.buy_piece(
			int(buy_payload["slot"]), buy_payload["target"]
		)
		if not buy_result.ok:
			resync_client()
			return
		_f._clear_selection()
		_f._broadcast_snapshot()
		_f._refresh()
		return

	if command == _f.COMMAND_DEPLOY_PIECE:
		var deploy_payload: Dictionary = PARSERS.parse_deploy(payload)
		if deploy_payload.is_empty():
			resync_client()
			return
		var deploy_result: Dictionary = _f.director.deploy_from_bench(
			int(deploy_payload["bench"]), deploy_payload["cell"]
		)
		if not deploy_result.ok:
			resync_client()
			return
		_f._clear_selection()
		_f._broadcast_snapshot()
		_f._refresh()
		return

	if command == _f.COMMAND_MOVE_BENCH:
		var bench_move_payload: Dictionary = PARSERS.parse_move_bench(payload)
		if bench_move_payload.is_empty():
			resync_client()
			return
		var bench_move_result: Dictionary = _f.director.move_bench(
			int(bench_move_payload["from"]), int(bench_move_payload["to"])
		)
		if not bool(bench_move_result.get("ok", false)):
			resync_client()
			return
		_f._clear_selection()
		_f._broadcast_snapshot()
		_f._refresh()
		return

	if command == _f.COMMAND_SWAP_BENCH:
		var bench_swap_payload: Dictionary = PARSERS.parse_move_bench(payload)
		if bench_swap_payload.is_empty():
			resync_client()
			return
		var bench_swap_result: Dictionary = _f.director.swap_bench(
			int(bench_swap_payload["from"]), int(bench_swap_payload["to"])
		)
		if not bool(bench_swap_result.get("ok", false)):
			resync_client()
			return
		_f._clear_selection()
		_f._broadcast_snapshot()
		_f._refresh()
		return

	if command == _f.COMMAND_SELL_UNIT:
		var sell_payload: Dictionary = PARSERS.parse_sell_unit(payload)
		if sell_payload.is_empty():
			resync_client()
			return
		var sell_result: Dictionary = _f.director.sell_unit(str(sell_payload["unit_id"]))
		if not bool(sell_result.get("ok", false)):
			resync_client()
			return
		_f._clear_selection()
		_f._broadcast_snapshot()
		_f._refresh()
		return

	if command == _f.COMMAND_SELL_BENCH:
		var sell_bench_payload: Dictionary = PARSERS.parse_sell_bench(payload)
		if sell_bench_payload.is_empty():
			resync_client()
			return
		var sell_bench_result: Dictionary = _f.director.sell_bench(int(sell_bench_payload["index"]))
		if not bool(sell_bench_result.get("ok", false)):
			resync_client()
			return
		_f._clear_selection()
		_f._broadcast_snapshot()
		_f._refresh()
		return

	if command == _f.COMMAND_USE_ABILITY:
		var ability_payload: Dictionary = PARSERS.parse_ability(payload)
		if ability_payload.is_empty():
			resync_client()
			return
		# 身外化身是不可操控的自动单位：分身施放技能（含安检）一律拒绝（读公开
		# shenwai_caster_id 判 is_clone，不硬编码 id），不落到 director，回权威快照。
		if ShenwaiRulesScript.is_clone(state.find_unit(str(ability_payload["caster"]))):
			resync_client()
			return
		var ability_cell: Vector2i = ability_payload.get("target_cell", Vector2i(-1, -1))
		var ability_result: Dictionary = _f.director.use_ability(
			str(ability_payload["caster"]),
			str(ability_payload["ability"]),
			str(ability_payload["target"]),
			ability_cell
		)
		if not bool(ability_result.get("ok", false)):
			resync_client()
			return
		_f._clear_selection()
		_f._broadcast_snapshot()
		_f._refresh()
		# 房主本地主场景状态驱动表现（含治疗光环 / 绿字 / HP 视图）：_refresh() 只同步 HUD /
		# 棋盘格 / 护罩，不跑 _sync_all()；这里补一次 owner 的 _sync_all()，避免房主端表现
		# 延迟到下一次 _sync_all（可能串到下一回合同批）。presenter 按 seq / 索引幂等去重，
		# 不会重播；LAN headless / 单测替身无 owner 或 owner 无 _sync_all（非 Node）时安全跳过。
		if _f is Node:
			var owner_node = _f.get_parent()
			if owner_node != null and owner_node.has_method("_sync_all"):
				owner_node._sync_all()
		return

	if command == _f.COMMAND_USE_CLOUD:
		var cloud_payload: Dictionary = PARSERS.parse_cloud(payload)
		if cloud_payload.is_empty():
			resync_client()
			return
		var cloud_result: Dictionary = _f.director.use_cloud(
			str(cloud_payload["caster"]), cloud_payload["cell"]
		)
		if not bool(cloud_result.get("ok", false)):
			resync_client()
			return
		_f._clear_selection()
		_f._broadcast_snapshot()
		_f._refresh()
		return

	if command == _f.COMMAND_USE_ENHANCEMENT:
		var enhancement_payload: Dictionary = PARSERS.parse_enhancement(payload)
		if enhancement_payload.is_empty():
			resync_client()
			return
		var enhancement_result: Dictionary = _f.director.use_enhancement(
			str(enhancement_payload["caster"]),
			str(enhancement_payload["enhancement"]),
			str(enhancement_payload.get("target", ""))
		)
		if not bool(enhancement_result.get("ok", false)):
			resync_client()
			return
		_f._clear_selection()
		_f._broadcast_snapshot()
		_f._refresh()
		return

	if command == _f.COMMAND_ATTACK_UNIT:
		var attack_payload: Dictionary = PARSERS.parse_attack(payload)
		if attack_payload.is_empty():
			resync_client()
			return
		# target_cell 透传给房主 AttackRules 校验：目标 footprint 内 / 射程内才合法；
		# 缺字段时 parse_attack 回退哨兵 → 房主按单位中心格走旧行为。
		var target_cell: Vector2i = attack_payload.get("target_cell", Vector2i(-1, -1))
		var attack_result: Dictionary = _f.director.attack_unit(
			str(attack_payload["attacker"]), str(attack_payload["target"]), target_cell
		)
		if not bool(attack_result.get("ok", false)):
			resync_client()
			return
		_f._clear_selection()
		_f._broadcast_snapshot()
		_f._refresh()
		return

	if command == _f.COMMAND_ATTACK_WALL:
		var wall_payload: Dictionary = PARSERS.parse_attack_wall(payload)
		if wall_payload.is_empty():
			resync_client()
			return
		# 分身不可经命令通道攻击安检墙（同 move_unit 的 clone 守卫；读公开
		# shenwai_caster_id 判 is_clone，不硬编码 id），不落到 director，回权威快照。
		if ShenwaiRulesScript.is_clone(state.find_unit(str(wall_payload["attacker"]))):
			resync_client()
			return
		# target_cell 透传给房主 core：缺省哨兵回退墙中间格；按格判射程 / 己方墙不可攻击。
		var wall_cell: Vector2i = wall_payload.get("target_cell", Vector2i(-1, -1))
		var wall_result: Dictionary = _f.director.attack_wall(
			str(wall_payload["attacker"]), str(wall_payload["wall"]), wall_cell
		)
		if not bool(wall_result.get("ok", false)):
			resync_client()
			return
		_f._clear_selection()
		_f._broadcast_snapshot()
		_f._refresh()
		return

	resync_client()


## 任何人拒绝命令后：用最新权威快照把客机拉回正确状态。
func resync_client() -> void:
	if _f._net != null and _f.director != null and _f.director.state != null:
		_f._broadcast_snapshot()
