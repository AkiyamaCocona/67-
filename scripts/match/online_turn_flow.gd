extends Control

## 联机回合接线：房主执行 MatchFlow / MovementRules / ShopRules / AttackRules，
## 客机只发命令并应用快照。房主广播完整单位 + 玩家公开状态快照。

## 客机收到快照后，请求本地播放一次攻击动画（不参与规则）。
## target_cell = 房主公开攻击事件里玩家点的 footprint 格（Vector2i）；
## 哨兵 Vector2i(-1,-1) = 旧快照无事件 / 未指定 → 按单位中心格回退旧行为。
## 新注入的 damage/ranged/... 由 HP 差反推；格信息只从公开事件读取，不本地猜。
signal attack_visual_requested(
	attacker_id: String,
	target_id: String,
	damage: int,
	ranged: bool,
	huoyan_bonus: int,
	attack_fx: String,
	true_damage: bool,
	target_cell: Vector2i
)
## 客机收到新快照时，如果房主发生了三合，请求本地播放一次合成动画。
signal merge_visual_requested(events: Array)
## 客机收到新快照时，如果房主释放了主动技能，请求本地播放一次技能表现。
signal skill_visual_requested(events: Array)
## 客机收到新快照时，如果房主释放了筋斗云，请求本地播放腾云移动。
signal cloud_visual_requested(events: Array)
## 客机收到新快照时，如果房主释放了火眼金睛，请求本地播放金光/显形。
signal huoyan_visual_requested(events: Array)
## 客机收到新快照时，如果房主的七十二变到期，请求本地播放变回动画。
signal transform_visual_requested(events: Array)
## 客机收到新快照时，如果房主施放或结束了保护罩（画地为牢），请求本地播放护罩表现。
## 事件与 state.shield_events 一致：shield_cast / shield_ended（公开信息）。
signal shield_visual_requested(events: Array)
## 客机收到新快照时，如果房主施放/到期/清除了定身术（猴哥 2★），请求本地播放
## 结印 → 墨绳 → 黄框/朱印「定」→ 到期解除表现（事件与 state.immobilize_events 一致）。
signal immobilize_visual_requested(events: Array)
## 客机收到新快照时，如果房主释放 / 变回 / 移动法天象地（猴哥 3★），请求本地按公开事件
## 回放九宫占位切换 / 形态动画 / 整片移动表现（事件与 state.fatian_events 一致：
## fatian_cast / fatian_revert / fatian_move，全是公开信息，无隐藏信息）。
## 客机只按公开事件回放，不本地执行规则、不预测、不回滚；护罩破裂由 shield_visual_requested 单独回放。
signal fatian_visual_requested(events: Array)
## 客机收到新快照时，如果房主召唤 / 自动移动 / 自动攻击 / 消散了身外化身（猴哥 3★），
## 请求本地按公开事件回放（与快照 shenwai_events[] 一致：shenwai_summon / shenwai_move /
## shenwai_attack / shenwai_dispel，全公开、无隐藏信息）。客机只按事件回放，不本地执行规则、
## 不掷骰 / 不预测 / 不回滚；180° 只翻显示格位、不旋转图案文字。
signal shenwai_visual_requested(events: Array)
## 卵神抛硬币（format 29）不设表现信号：online_turn_snapshot 在应用快照后、事件分发前
## 预入队抛币（先抛币、后分身攻击），随后 main_state_sync.sync_all() →
## main_combat_visuals.check_coinflip() → coin_flip_presentation.check(state) 按 seq 去重幂等、
## 不重播；全量遍历 + 索引/内容去重实现「新切片回放不重播」，与攻击共用队列；
## 客机只读公开 coinflip_seq/events，不本地掷骰 / 不预测 / 不回滚。
## 客机收到新快照时，房主在伤害管线里结算的公开荆棘事件逐条到达（format 24）。
## 事件与 state.thorns_events[] 一致：{source_id,target_id,value,damage,jingang_halved,
## blocked,hp_lost,cell:{col,row}}；含 3★ 金刚不坏减半标记，全是公开信息。
## 客机只按公开事件回放表现，不本地计算减半、不预测、不回滚。
signal thorns_visual_requested(event: Dictionary)
## 重赛意愿变化，main 用它刷新结算层按钮/状态。
signal rematch_status_changed(status: Dictionary)
## 新局已经开始（房主重建完成 / 客机收到 start），main 隐藏结算层并同步。
signal rematch_started()

const DIRECTOR_SCRIPT := preload("res://scripts/match/match_director.gd")
const HUD_SCRIPT := preload("res://scripts/match/turn_hud.gd")
const MOVE_CONTROLLER_SCRIPT := preload("res://scripts/match/move_controller.gd")
const SNAPSHOT_SCRIPT := preload("res://core/net/match_snapshot.gd")
const REQUESTS_SCRIPT := preload("res://scripts/match/online_turn_requests.gd")
const PARSERS := preload("res://scripts/match/online_command_parsers.gd")
const HOST_COMMANDS_SCRIPT := preload("res://scripts/match/online_turn_host_commands.gd")
const REMATCH_FLOW_SCRIPT := preload("res://scripts/match/online_turn_rematch.gd")
const SNAPSHOT_APPLY_SCRIPT := preload("res://scripts/match/online_turn_snapshot.gd")
const SYNC_SCRIPT := preload("res://scripts/match/online_turn_sync.gd")
const MOVE_WIRING_SCRIPT := preload("res://scripts/match/online_move_wiring.gd")
const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const TargetingRulesScript := preload("res://core/rules/targeting_rules.gd")
const ActionGateRulesScript := preload("res://core/rules/action_gate_rules.gd")

const RESERVED_WIDTH := 166.0
const COMMAND_END_TURN := "end_turn"
const COMMAND_MOVE_UNIT := "move_unit"
const COMMAND_UPGRADE_SHOP := "upgrade_shop"
const COMMAND_REFRESH_SHOP := "refresh_shop"
const COMMAND_SET_SHOP_LOCK := "set_shop_lock"
const COMMAND_BUY_PIECE := "buy_piece"
const COMMAND_DEPLOY_PIECE := "deploy_piece"
const COMMAND_MOVE_BENCH := "move_bench"
const COMMAND_SWAP_BENCH := "swap_bench"
const COMMAND_SELL_UNIT := "sell_unit"
const COMMAND_SELL_BENCH := "sell_bench"
const COMMAND_ATTACK_UNIT := "attack_unit"
const COMMAND_ATTACK_WALL := "attack_wall"
const COMMAND_USE_ABILITY := "use_ability"
const COMMAND_USE_CLOUD := "use_cloud"
const COMMAND_USE_ENHANCEMENT := "use_enhancement"
const COMMAND_PLACE_MERGED_PIECE := "place_merged_piece"
const COMMAND_OPEN_CHEST := "open_chest"
const COMMAND_CHOOSE_CHEST_REWARD := "choose_chest_reward"
const COMMAND_UNLOCK_BENCH := "unlock_bench_slot"

var director = null
var hud = null
## 客机最近一次反推攻击里「保护罩免疫伤害」的单位 id（在 attack_visual_requested 前写入）。
var last_client_attack_immune_units: Array = []
var _board: Control = null
var _net = null
var _host := false
var _local_side := ""
var _was_local_turn := false
var _pending := false
var _move_controller = null
var _move_wiring = null
var _sync = null
var _requests = null
var _host_commands = null
var _rematch_flow = null
var _snapshot_apply = null
var _suppress_rematch_visual := false


func setup(board: Control) -> bool:
	_board = board
	_net = get_node_or_null("/root/NetSession")
	if _net == null:
		return false
	_host = bool(_net.is_host())
	_local_side = str(_net.local_side)

	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_move_wiring = MOVE_WIRING_SCRIPT.new()
	_move_wiring.setup(self)
	if is_instance_valid(_board):
		_board.unit_pressed.connect(_move_wiring.select)
		_board.move_target_pressed.connect(_move_wiring.commit)
		_board.selection_cancelled.connect(_move_wiring.on_selection_cancelled)

	director = DIRECTOR_SCRIPT.new()
	director.name = "MatchDirector"
	add_child(director)
	var seed_value := int(_net.match_seed) if _host else 0
	if not director.setup(seed_value, _host, "standard", str(_net.active_economy_id)):
		director.queue_free()
		director = null
		return false

	_requests = REQUESTS_SCRIPT.new()
	_requests.setup(self)

	_move_controller = MOVE_CONTROLLER_SCRIPT.new()
	_move_controller.setup(
		_board,
		director.state,
		Callable(_move_wiring, "can_move"),
		Callable(_move_wiring, "commit_move"),
		director.abilities
	)

	hud = HUD_SCRIPT.new()
	hud.name = "TurnHud"
	add_child(hud)
	hud.set_local_side(_local_side)
	_sync = SYNC_SCRIPT.new()
	_sync.setup(self)
	hud.end_turn_pressed.connect(_sync.on_end_turn_pressed)

	_rematch_flow = REMATCH_FLOW_SCRIPT.new()
	_rematch_flow.setup(self)
	_net.rematch_message_received.connect(_rematch_flow.on_rematch_message)

	if _host:
		_host_commands = HOST_COMMANDS_SCRIPT.new()
		_host_commands.setup(self)
		_net.match_command_received.connect(_host_commands.on_command_received)
		director.turn_started.connect(_on_host_turn_started)
		director.match_ended.connect(_on_host_match_ended)
		_broadcast_snapshot()
	else:
		_snapshot_apply = SNAPSHOT_APPLY_SCRIPT.new()
		_snapshot_apply.setup(self)
		_net.match_snapshot_received.connect(_snapshot_apply.on_snapshot_received)
		var cached: Dictionary = _net.last_match_snapshot
		if not cached.is_empty():
			SNAPSHOT_SCRIPT.apply(cached, director.state)

	_refresh(true)
	return true


func layout_for(screen_size: Vector2) -> void:
	if is_instance_valid(hud):
		hud.layout_for(screen_size)


func _refresh(announce := true) -> void:
	_sync.refresh(announce)


# ---------------------------------------------------------------------------
# 操作请求（实现见 online_turn_requests.gd）
# ---------------------------------------------------------------------------

func request_unlock_bench_slot(index: int) -> bool:
	return _requests.request_unlock_bench_slot(index)


func request_upgrade_shop() -> bool:
	return _requests.request_upgrade_shop()


func request_refresh_shop() -> bool:
	return _requests.request_refresh_shop()


func request_set_shop_lock(locked: bool) -> bool:
	return _requests.request_set_shop_lock(locked)


func request_buy_piece(slot_index: int, target: Dictionary) -> bool:
	return _requests.request_buy_piece(slot_index, target)


func request_deploy_piece(bench_index: int, cell: Vector2i) -> bool:
	return _requests.request_deploy_piece(bench_index, cell)


func request_move_bench(from_index: int, to_index: int) -> bool:
	return _requests.request_move_bench(from_index, to_index)


func request_swap_bench(from_index: int, to_index: int) -> bool:
	return _requests.request_swap_bench(from_index, to_index)


func request_sell_unit(unit_id: String) -> bool:
	return _requests.request_sell_unit(unit_id)


func request_sell_bench(bench_index: int) -> bool:
	return _requests.request_sell_bench(bench_index)


func request_place_merged_piece(cell: Vector2i) -> bool:
	return _requests.request_place_merged_piece(cell)


func request_open_chest(index: int) -> bool:
	return _requests.request_open_chest(index)


func request_choose_chest_reward(index: int, choice_index: int) -> bool:
	return _requests.request_choose_chest_reward(index, choice_index)


func request_attack_unit(
	attacker_id: String, target_id: String, target_cell := Vector2i(-1, -1)
) -> bool:
	return _requests.request_attack_unit(attacker_id, target_id, target_cell)


func request_attack_wall(
	attacker_id: String, wall_id: String, target_cell := Vector2i(-1, -1)
) -> bool:
	return _requests.request_attack_wall(attacker_id, wall_id, target_cell)


func request_use_ability(
	caster_id: String, ability_id: String, target_id: String,
	target_cell := Vector2i(-1, -1)
) -> bool:
	return _requests.request_use_ability(caster_id, ability_id, target_id, target_cell)


func request_use_cloud(caster_id: String, cell: Vector2i) -> bool:
	return _requests.request_use_cloud(caster_id, cell)


func request_use_enhancement(
	unit_id: String, enhancement_id: String, target_id := ""
) -> bool:
	return _requests.request_use_enhancement(unit_id, enhancement_id, target_id)


# ---------------------------------------------------------------------------
# Generic movement
# ---------------------------------------------------------------------------

func _clear_selection() -> void:
	if _move_controller != null:
		_move_controller.clear()
	elif is_instance_valid(_board):
		_board.clear_move_targets()


func clear_selection() -> void:
	_clear_selection()


func is_pending() -> bool:
	return _pending


## 统一入口检查：连接状态 + 操作守卫矩阵（回合/阶段/pending/命令级例外）。
## 只做提前拦截；房主执行时仍由 MatchDirector 最终校验。
func _can_request(command: String, arg := -1) -> bool:
	if _pending or director == null or director.state == null:
		return false
	return ActionGateRulesScript.check(director.state, _local_side, command, arg) == ""


## 供 main 在宝箱飞行动画结束后恢复 HUD。
func refresh_hud() -> void:
	_sync.refresh_hud()


## 兼容旧测试/外部调用：结束回合按钮的同一入口。
func _on_end_turn_pressed() -> void:
	_sync.on_end_turn_pressed()


# ---------------------------------------------------------------------------
# Rematch / return
# ---------------------------------------------------------------------------

func request_rematch() -> bool:
	return _rematch_flow.request_rematch()


# ---------------------------------------------------------------------------
# Host: client commands
# ---------------------------------------------------------------------------

## 供 main 在状态同步后统一刷新“现在能做什么”（A7 总开关）。
func refresh_action_state() -> void:
	_sync.refresh_action_state()


func _on_host_turn_started(_side: String, _round: int) -> void:
	_clear_selection()
	_broadcast_snapshot()
	_refresh()


func _on_host_match_ended(_winner: String) -> void:
	_clear_selection()
	_broadcast_snapshot()
	_refresh()


## 房主按接收方裁剪私有商店格；客机只拿自己的 5 格。
func _broadcast_snapshot() -> void:
	if not _host or _net == null or director == null or director.state == null:
		return
	var viewer := str(_net.remote_side)
	if viewer == "":
		# 阵营未知时不发货位，避免把双方商店泄露给客机。
		_net.broadcast_match_snapshot(SNAPSHOT_SCRIPT.capture(director.state, "__none__"))
		return
	_net.send_match_snapshot_to(viewer, SNAPSHOT_SCRIPT.capture(director.state, viewer))


