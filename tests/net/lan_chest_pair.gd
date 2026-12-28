extends Node

## 局域网宝箱奖励双进程验证：
##   host：关闭回合开始自动刷新（确定性夹具），给客机（enemy）备战席放 1 枚 2★ 玉灵，然后结束回合。
##   client：把 2★ 部署到棋盘 → 获得宝箱 → 右键打开 → 1 选 1 → 宝箱格变成所选 1★ rarity2 棋子。
## 候选断言按集合/包含关系（不再硬编码 choices[0]=="jade_spirit" 或固定顺序）：
##   - 候选 ⊆ 当前 rarity2 商店池（动态自 ConfigDB）、互不重复、数量 1–3；
##   - 与份数权重语义一致：候选恰为 rarity2 池中 remaining>0 的最多 3 枚；
##     开箱每个候选占 1 份、选中份保持占用并计入 shop_owned、未选份退回池；
##   - 客机选 choices[0]，房主与客机都只断言「奖励 == 所选项（1★）」。
## 打印 LAN_CHEST_OK。

const DEFAULT_PORT := 27019
const TIMEOUT := 40.0
const FLOW_SCRIPT := preload("res://scripts/match/online_turn_flow.gd")

var _role := "host"
var _elapsed := 0.0
var _since_start := 0.0
var _step := 0
var _done := false
var _flow = null
# 房主侧确定性夹具/池账：rarity2 池 id 集合、开箱前份数账、候选与所选项。
var _host_rarity2_ids: Array = []
var _host_pool_before: Dictionary = {}
var _host_choices: Array = []
var _host_expected_choice := ""
# 客机侧所选候选（choices[0]）。
var _client_chosen_piece := ""


func _ready() -> void:
	_role = _read_arg("--role", "host")
	var port := int(_read_arg("--port", str(DEFAULT_PORT)))
	var delay := float(_read_arg("--delay", "1.0"))
	NetSession.match_started.connect(_on_match_started)
	NetSession.net_error.connect(_on_net_error)
	NetSession.peer_left.connect(_on_peer_left)

	if _role == "host":
		var result: Dictionary = NetSession.host_lan(port, "宝箱奖励联机测试")
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "host failed")))
			return
		print("LAN_CHEST_HOST_READY port=%d" % port)
	else:
		await get_tree().create_timer(delay).timeout
		var result: Dictionary = NetSession.join_lan("127.0.0.1", port)
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "client failed")))
			return
		print("LAN_CHEST_CLIENT_JOINED")


func _process(delta: float) -> void:
	if _done:
		return
	_elapsed += delta
	if _elapsed > TIMEOUT:
		_fail("timeout at step %d" % _step)
		return
	if _flow == null or _flow.director == null or _flow.director.state == null:
		return
	_since_start += delta
	if _role == "host":
		_host_tick()
	else:
		_client_tick()


func _host_tick() -> void:
	var state = _flow.director.state
	if _step == 0:
		if _since_start < 1.0:
			return
		# 确定性夹具：关闭回合开始自动刷新（不重抽商店/不额外占池），固定商店等级与池账。
		_flow.director.shop_pool["auto_refresh_on_turn_start"] = false
		var enemy = state.get_player("enemy")
		enemy.gold = 100
		enemy.shop_level = 1
		enemy.shop_locked = false
		enemy.ensure_bench()
		for i in enemy.bench.size():
			enemy.set_bench_piece(i, "")
		enemy.set_bench_piece(0, "jade_spirit", 2)
		_host_rarity2_ids = _rarity2_pool_ids()
		if _host_rarity2_ids.is_empty():
			_fail("ConfigDB has no rarity2 shop-eligible pieces")
			return
		_host_pool_before = {}
		for piece_id in _host_rarity2_ids:
			_host_pool_before[piece_id] = int(state.shop_pool.remaining.get(piece_id, 0))
		_flow._broadcast_snapshot()
		print("LAN_CHEST_HOST_SEEDED rarity2=%s" % str(_host_rarity2_ids))
		_flow._on_end_turn_pressed()
		_step = 1
		return

	if _step == 1:
		if state.active_side != "enemy" or state.is_pending_merge():
			return
		var enemy = state.get_player("enemy")
		if not enemy.bench_is_chest(0):
			return
		if enemy.bench_chest_rarity(0) != 2:
			_fail("host chest rarity is %d instead of 2" % enemy.bench_chest_rarity(0))
			return
		_step = 2
		return

	if _step == 2:
		var opening = state.get_player("enemy")
		if state.is_pending_chest():
			var choices: Array = opening.bench_chest_choices(0)
			if choices.is_empty():
				return
			if not _host_validate_choices(choices):
				return
			_host_choices = choices.duplicate()
			_host_expected_choice = str(choices[0])
			_step = 3
			return
		# 客机可能很快选完；已经变成所选 rarity2 奖励也直接进入最终校验。
		if not opening.bench_is_chest(0) \
			and _host_rarity2_ids.has(str(opening.bench_piece(0))):
			_host_expected_choice = str(opening.bench_piece(0))
			_step = 3
		return

	if _step == 3:
		if state.is_pending_chest():
			return
		var reward = state.get_player("enemy")
		if reward.bench_is_chest(0):
			return
		var piece_id := str(reward.bench_piece(0))
		if not _host_rarity2_ids.has(piece_id) or int(reward.bench_star(0)) != 1:
			_fail("host reward is not a 1-star rarity2 piece: %s star=%d" % [
				piece_id, int(reward.bench_star(0))
			])
			return
		if _host_expected_choice != "" and piece_id != _host_expected_choice:
			_fail("host reward %s != selected choice %s" % [piece_id, _host_expected_choice])
			return
		if not _host_validate_pool_after_choose(piece_id):
			return
		_ok(state)


func _client_tick() -> void:
	var state = _flow.director.state
	if _step == 0:
		if state.active_side != "enemy" or state.is_pending_merge():
			return
		var own = state.get_player("enemy")
		if own == null or own.bench_piece(0) != "jade_spirit" or own.bench_star(0) != 2:
			return
		if not _flow.request_deploy_piece(0, Vector2i(0, 1)):
			_fail("client deploy command rejected locally")
			return
		print("LAN_CHEST_CLIENT_DEPLOYED")
		_step = 1
		return

	if _step == 1:
		if _flow.is_pending():
			return
		var own = state.get_player("enemy")
		if own == null or not own.bench_is_chest(0):
			return
		if own.bench_chest_rarity(0) != 2:
			_fail("client chest rarity is %d instead of 2" % own.bench_chest_rarity(0))
			return
		if not _flow.request_open_chest(0):
			_fail("client open_chest command rejected locally")
			return
		print("LAN_CHEST_CLIENT_OPEN")
		_step = 2
		return

	if _step == 2:
		if _flow.is_pending() or not state.is_pending_chest():
			return
		var own = state.get_player("enemy")
		var choices: Array = own.bench_chest_choices(0)
		if choices.is_empty():
			_fail("client sees no chest choices")
			return
		if not _client_validate_choices(choices):
			return
		_client_chosen_piece = str(choices[0])
		if not _flow.request_choose_chest_reward(0, 0):
			_fail("client choose_chest_reward command rejected locally")
			return
		print("LAN_CHEST_CLIENT_CHOOSE choice=%s all=%s" % [_client_chosen_piece, str(choices)])
		_step = 3
		return

	if _step == 3:
		if _flow.is_pending() or state.is_pending_chest():
			return
		var own = state.get_player("enemy")
		if own.bench_is_chest(0):
			_fail("client chest was not replaced by reward")
			return
		var piece_id := str(own.bench_piece(0))
		if int(own.bench_star(0)) != 1 or piece_id != _client_chosen_piece:
			_fail("client reward mismatch: got %s star=%d expected %s star=1" % [
				piece_id, int(own.bench_star(0)), _client_chosen_piece
			])
			return
		_ok(state)


## 当前 rarity2 商店池（动态自 ConfigDB，与 ChestRules.roll_choices 口径一致：
## 非英雄、shop_eligible、rarity==2；排序保证确定性）。
func _rarity2_pool_ids() -> Array:
	var ids: Array = []
	var config = get_node_or_null("/root/ConfigDB")
	if config == null:
		return ids
	for piece_id in config.pieces:
		var piece: Dictionary = config.pieces[piece_id]
		if typeof(piece) != TYPE_DICTIONARY or bool(piece.get("is_hero", false)):
			continue
		var flags: Dictionary = piece.get("flags", {})
		if not bool(flags.get("shop_eligible", true)):
			continue
		if int(piece.get("rarity", 0)) != 2:
			continue
		ids.append(str(piece_id))
	ids.sort()
	return ids


## 集合断言：候选 ⊆ rarity2 池、互不重复、数量 1–3（不硬编码顺序与单一候选）。
func _client_validate_choices(choices: Array) -> bool:
	var pool_ids := _rarity2_pool_ids()
	if pool_ids.is_empty():
		_fail("client ConfigDB has no rarity2 shop-eligible pieces")
		return false
	if choices.size() < 1 or choices.size() > 3:
		_fail("client chest choices count %d out of range 1..3" % choices.size())
		return false
	var seen: Dictionary = {}
	for raw in choices:
		var piece_id := str(raw)
		if not pool_ids.has(piece_id):
			_fail("unexpected chest choice %s (allowed rarity2 set %s)" % [piece_id, str(pool_ids)])
			return false
		if seen.has(piece_id):
			_fail("duplicate chest choice %s" % piece_id)
			return false
		seen[piece_id] = true
	return true


## 房主侧集合 + 份数权重语义校验（pending 期间）：候选必须正是 rarity2 池中
## remaining>0 的最多 3 枚；每个候选占 1 份池，未入选项份数不变。
func _host_validate_choices(choices: Array) -> bool:
	if choices.size() < 1 or choices.size() > 3:
		_fail("host chest choices count %d out of range 1..3" % choices.size())
		return false
	var seen: Dictionary = {}
	for raw in choices:
		var piece_id := str(raw)
		if not _host_rarity2_ids.has(piece_id):
			_fail("host unexpected chest choice %s (rarity2 set %s)" % [piece_id, str(_host_rarity2_ids)])
			return false
		if seen.has(piece_id):
			_fail("host duplicate chest choice %s" % piece_id)
			return false
		seen[piece_id] = true
	var available: Array = []
	for piece_id in _host_rarity2_ids:
		if int(_host_pool_before.get(piece_id, 0)) > 0:
			available.append(piece_id)
	if choices.size() != mini(3, available.size()):
		_fail("host chest choices count %d != min(3, available %d)" % [
			choices.size(), available.size()
		])
		return false
	for piece_id in choices:
		if not available.has(str(piece_id)):
			_fail("host chest choice %s was not available in rarity2 pool" % str(piece_id))
			return false
	var pool = _flow.director.state.shop_pool
	for piece_id in _host_rarity2_ids:
		var before := int(_host_pool_before.get(piece_id, 0))
		var now := int(pool.remaining.get(piece_id, 0))
		var expected := before - 1 if seen.has(piece_id) else before
		if now != expected:
			_fail("host pool remaining %s=%d expected %d while pending" % [
				piece_id, now, expected
			])
			return false
	return true


## 房主侧选后池账：选中份保持占用（before - 1）、未选份退回（before）。
func _host_validate_pool_after_choose(selected: String) -> bool:
	var pool = _flow.director.state.shop_pool
	for piece_id in _host_rarity2_ids:
		var before := int(_host_pool_before.get(piece_id, 0))
		var now := int(pool.remaining.get(piece_id, 0))
		var expected := before - 1 if piece_id == selected else before
		if now != expected:
			_fail("host pool remaining %s=%d expected %d after choose %s" % [
				piece_id, now, expected, selected
			])
			return false
	return true


func _on_match_started(_info: Dictionary) -> void:
	if _flow != null:
		return
	_since_start = 0.0
	_flow = FLOW_SCRIPT.new()
	_flow.name = "OnlineTurnFlow"
	add_child(_flow)
	if not _flow.setup(null):
		_fail("online turn flow setup failed")
		return
	print("LAN_CHEST_READY role=%s local_side=%s" % [_role, str(NetSession.local_side)])


func _ok(state) -> void:
	if _done:
		return
	_done = true
	print("LAN_CHEST_OK role=%s active=%s" % [_role, str(state.active_side)])
	await get_tree().create_timer(0.5).timeout
	NetSession.leave_session()
	get_tree().quit(0)


func _on_net_error(_code: int, message: String) -> void:
	if not _done:
		_fail(message)


func _on_peer_left(reason: String) -> void:
	if _done:
		return
	_fail(reason)


func _fail(message: String) -> void:
	if _done:
		return
	_done = true
	printerr("LAN_CHEST_FAIL role=%s step=%d: %s" % [_role, _step, message])
	NetSession.leave_session()
	get_tree().quit(1)


func _read_arg(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(key + "="):
			return arg.substr(key.length() + 1)
	return fallback
