extends Node

## 局域网回归：客机「商店 → 备战席」拖拽胖子的命令编码与权威同步（format 37 / protocol 4）。
## 复现线上 bug：online_turn_requests._encode_place_target 曾调用 _f._is_number(index)，
## 而 _f 是 OnlineTurnFlow(Control)，无该方法 → 客机拖任意棋子到备战席报
## "Invalid call. Nonexistent function '_is_number' in base 'Control (online_turn_flow.gd)'"
## 并中断 buy_piece 命令发送。
##
## 运行：
##   godot --headless --path . res://tests/net/lan_shop_bench_drag_pair.tscn -- --role=host
##   godot --headless --path . res://tests/net/lan_shop_bench_drag_pair.tscn -- --role=client --delay=0.8
##
## 流程：
##   1) 房主夹具把双方商店 0 号格固定为 1★ pang_zi，并在敌方 (5,1) 放 1★ 胖子；广播快照。
##   2) 房主 end_turn → 敌方回合 1 开始：敌方胖子自伤 6→3、金 100→101、temp 1（seq=1）。
##   3) 客机在自己的回合走真实 OnlineTurnFlow.request_buy_piece(0, {"kind":"bench","index":0})
##      （与「商店拖胖子到备战席」同一入口）；房主权威执行 buy_piece 并广播。
##   4) 双方核对客机备战席 0 = pang_zi、金 98、format=37、商店私有格不串味、无脚本错误。
##   5) 房主 end_turn → 玩家回合 2 → 客机 end_turn → 敌方回合 2 胖子自伤致死仍发临时金（seq=2）。

const DEFAULT_PORT := 27052
const TIMEOUT := 60.0
const FLOW_SCRIPT := preload("res://scripts/match/online_turn_flow.gd")
const BOARD_SCRIPT := preload("res://scripts/board.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const SnapshotFormatScript := preload("res://core/net/match_snapshot_format.gd")
const StarRulesScript := preload("res://core/rules/star_rules.gd")

const PIECE_PANG_ZI := "pang_zi"
const E_PZ_ID := "e_pz"
const E_PZ_CELL := Vector2i(5, 1)
const PANG_ZI_BASE_HP := 6
const HP_COST_1 := 3
const GOLD_GAIN_1 := 1
const INITIAL_GOLD := 100
const PIECE_COST := 3

var _role := "host"
var _elapsed := 0.0
var _since_start := 0.0
var _done := false
var _assertions_done := false
var _flow = null
var _board = null

var _host_stage := 0
var _host_stage_wait := 0.0
var _host_finish_wait := 0.0

var _client_snapshot_count := 0
var _client_sent_buy := false
var _client_saw_bench := false
var _client_saw_death_gold := false
var _client_finish_wait := 0.0


func _ready() -> void:
	_role = _read_arg("--role", "host")
	var port := int(_read_arg("--port", str(DEFAULT_PORT)))
	var delay := float(_read_arg("--delay", "1.0"))
	NetSession.match_started.connect(_on_match_started)
	NetSession.net_error.connect(_on_net_error)
	NetSession.peer_left.connect(_on_peer_left)
	if _role != "host":
		NetSession.match_snapshot_received.connect(_on_snapshot_received)

	if _role == "host":
		var result: Dictionary = NetSession.host_lan(port, "商店备战席拖拽回归房")
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "host failed")))
			return
		print("LAN_SHOPBENCH_HOST_READY port=%d" % port)
	else:
		await get_tree().create_timer(delay).timeout
		var result: Dictionary = NetSession.join_lan("127.0.0.1", port)
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "client failed")))
			return
		print("LAN_SHOPBENCH_CLIENT_JOINED")


func _process(delta: float) -> void:
	if _done:
		return
	_elapsed += delta
	if _elapsed > TIMEOUT:
		_fail("timeout at role=%s host_stage=%d" % [_role, _host_stage])
		return
	if _flow == null or _flow.director == null or _flow.director.state == null:
		return
	_since_start += delta
	if _role == "host":
		_host_tick(delta)
	else:
		_client_tick(delta)


func _host_tick(delta: float) -> void:
	var state = _flow.director.state
	_host_stage_wait += delta
	if _host_stage == 0 and _since_start > 1.0:
		_host_setup(state)
		_host_stage = 1
		_host_stage_wait = 0.0
		return
	if _host_stage == 1 and str(state.active_side) == "enemy" \
		and int(state.turn_start_seq) == 1:
		_host_set_shop(state)
		_host_stage = 2
		_host_stage_wait = 0.0
		return
	if _host_stage == 2 and str(state.active_side) == "enemy" \
		and int(state.turn_start_seq) == 1 and state.get_player("enemy").bench_piece(0) == PIECE_PANG_ZI:
		var enemy = state.get_player("enemy")
		if int(enemy.gold) != INITIAL_GOLD + GOLD_GAIN_1 - PIECE_COST:
			_fail("host enemy gold mismatch after shop->bench buy: %d" % int(enemy.gold))
			return
		print("LAN_SHOPBENCH_HOST_SAW_BUY gold=%d bench0=%s" % [
			int(enemy.gold), enemy.bench_piece(0)
		])
		_host_stage = 3
		_host_stage_wait = 0.0
		return
	if _host_stage == 3 and str(state.active_side) == "player" and int(state.round) == 2:
		var enemy = state.get_player("enemy")
		if int(enemy.gold) != INITIAL_GOLD + GOLD_GAIN_1 - PIECE_COST - GOLD_GAIN_1 \
			or int(enemy.temp_turn_gold) != 0:
			_fail("host enemy temp gold not cleared on client end_turn: gold=%d temp=%d" % [
				int(enemy.gold), int(enemy.temp_turn_gold)
			])
			return
		_flow._on_end_turn_pressed()
		_host_stage = 4
		_host_stage_wait = 0.0
		return
	if _host_stage == 4 and str(state.active_side) == "enemy" \
		and int(state.round) == 2 and int(state.turn_start_seq) == 2:
		var enemy = state.get_player("enemy")
		if state.find_unit(E_PZ_ID) != null:
			_fail("host enemy pang_zi should die from turn-start self damage")
			return
		if int(enemy.gold) != INITIAL_GOLD + GOLD_GAIN_1 \
			or int(enemy.temp_turn_gold) != GOLD_GAIN_1:
			_fail("host enemy death-still-grants-gold mismatch: gold=%d temp=%d" % [
				int(enemy.gold), int(enemy.temp_turn_gold)
			])
			return
		print("LAN_SHOPBENCH_HOST_TURN_START_DEATH_STILL_GOLD seq=2 gold=%d temp=%d" % [
			int(enemy.gold), int(enemy.temp_turn_gold)
		])
		_host_stage = 5
		_host_finish_wait = 0.0
		return
	if _host_stage == 5:
		_host_finish_wait += delta
		if _host_finish_wait > 0.6:
			_ok("host")


func _host_setup(state) -> void:
	if int(SnapshotFormatScript.FORMAT_VERSION) != 37:
		_fail("expected snapshot format 37, got %d" % int(SnapshotFormatScript.FORMAT_VERSION))
		return
	if str(state.active_side) != "player" or int(state.round) != 1:
		_fail("host setup expected player round 1")
		return
	var config = get_node_or_null("/root/ConfigDB")
	if config == null:
		_fail("ConfigDB missing")
		return
	var pz_data: Dictionary = config.get_piece(PIECE_PANG_ZI)
	if pz_data.is_empty():
		_fail("ConfigDB missing pang_zi")
		return
	_add_unit(state, pz_data)
	_broadcast()
	print("LAN_SHOPBENCH_HOST_SETUP format=37 e_pz_hp=%d" % PANG_ZI_BASE_HP)
	_flow._on_end_turn_pressed()


## 敌方回合开始自动刷新商店之后，夹具固定客机 0 号货位为 pang_zi（与拖商店→备战席一致）。
func _host_set_shop(state) -> void:
	var enemy = state.get_player("enemy")
	enemy.ensure_shop_slots(5)
	enemy.shop_slots[0] = {"piece_id": PIECE_PANG_ZI, "star": 1}
	_broadcast()
	print("LAN_SHOPBENCH_HOST_SHOP_READY format=37 shop0=%s" % PIECE_PANG_ZI)


func _add_unit(state, pz_data: Dictionary) -> void:
	var unit = BattleUnitScript.new()
	unit.setup_from_data(E_PZ_ID, PIECE_PANG_ZI, pz_data, "enemy", E_PZ_CELL, 1)
	StarRulesScript.apply_to_unit(unit, pz_data)
	unit.entry_seq = state.next_entry_seq()
	unit.entered_board_this_turn = false
	unit.summoned_this_turn = false
	unit.has_acted_this_turn = false
	state.get_player("enemy").add_unit(unit)
	if not state.board.place(E_PZ_ID, E_PZ_CELL):
		_fail("host could not place enemy pang_zi at %s" % str(E_PZ_CELL))


func _client_tick(delta: float) -> void:
	var state = _flow.director.state
	var own = state.get_player("enemy")
	if not _client_sent_buy:
		if str(state.active_side) != "enemy" or int(state.turn_start_seq) != 1:
			return
		if str(_slot_piece(own, 0)) != PIECE_PANG_ZI or _flow.is_pending():
			return
		# 与「商店拖胖子到备战席」完全一致的客机命令入口。
		if not _flow.request_buy_piece(0, {"kind": "bench", "index": 0}):
			_fail("client shop->bench buy_piece request rejected")
			return
		_client_sent_buy = true
		print("LAN_SHOPBENCH_CLIENT_SENT_BUY slot=0 piece=%s kind=bench index=0" % PIECE_PANG_ZI)
		return
	if not _client_saw_bench:
		if _flow.is_pending():
			return
		if own.bench_piece(0) != PIECE_PANG_ZI:
			return
		if int(own.gold) != INITIAL_GOLD + GOLD_GAIN_1 - PIECE_COST:
			_fail("client gold after buy mismatch: %d" % int(own.gold))
			return
		_client_saw_bench = true
		print("LAN_SHOPBENCH_CLIENT_SAW_BENCH gold=%d temp=%d" % [
			int(own.gold), int(own.temp_turn_gold)
		])
		_flow._on_end_turn_pressed()
		return
	if not _client_saw_death_gold:
		if int(state.turn_start_seq) != 2:
			return
		if int(own.temp_turn_gold) != GOLD_GAIN_1 or own.bench_piece(0) != PIECE_PANG_ZI:
			return
		_client_saw_death_gold = true
		print("LAN_SHOPBENCH_CLIENT_SAW_DEATH_GOLD seq=2 gold=%d temp=%d snapshots=%d" % [
			int(own.gold), int(own.temp_turn_gold), _client_snapshot_count
		])
		return
	_client_finish_wait += delta
	if _client_finish_wait > 0.3:
		_ok("client")


func _slot_piece(player, index: int) -> String:
	if player == null or index < 0 or index >= player.shop_slots.size():
		return ""
	var slot = player.shop_slots[index]
	if typeof(slot) != TYPE_DICTIONARY:
		return ""
	return str(slot.get("piece_id", ""))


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
	print("LAN_SHOPBENCH_READY role=%s local_side=%s" % [_role, str(NetSession.local_side)])


func _on_snapshot_received(snapshot: Dictionary) -> void:
	_client_snapshot_count += 1
	if int(snapshot.get("format", 0)) != 37:
		_fail("client snapshot format should be 36")
		return
	var players: Dictionary = snapshot.get("players", {})
	if (players.get("player", {}) as Dictionary).has("shop_slots"):
		_fail("client snapshot leaked opponent private shop_slots")
		return
	if not (players.get("enemy", {}) as Dictionary).has("shop_slots"):
		_fail("client snapshot missing own shop_slots")


func _broadcast() -> void:
	_flow._broadcast_snapshot()
	_flow._refresh()


func _ok(role: String) -> void:
	if _done:
		return
	_done = true
	_assertions_done = true
	print("LAN_SHOPBENCH_OK role=%s format=37 bench0=%s snapshots=%d" % [
		role, PIECE_PANG_ZI, _client_snapshot_count
	])
	await get_tree().create_timer(0.4).timeout
	NetSession.leave_session()
	get_tree().quit(0)


func _on_net_error(_code: int, message: String) -> void:
	if not _assertions_done:
		_fail(message)


func _on_peer_left(reason: String) -> void:
	if not _assertions_done:
		_fail(reason)


func _fail(message: String) -> void:
	if _done:
		return
	_done = true
	printerr("LAN_SHOPBENCH_FAIL role=%s: %s" % [_role, message])
	NetSession.leave_session()
	get_tree().quit(1)


func _read_arg(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(key + "="):
			return arg.substr(key.length() + 1)
	return fallback
