extends Node

## 局域网隐身法双进程验证：
##   godot --headless --path . res://tests/net/lan_stealth_pair.tscn -- --role=host
##   godot --headless --path . res://tests/net/lan_stealth_pair.tscn -- --role=client --delay=1.0
## 期望：房主给一只猴哥装上隐身法 → use_enhancement → 扣 1 金、消耗行动、隐身 3 完整回合；
##       客机收到快照并看到隐身状态；换到客机回合后，客机伪造一条越权 use_enhancement
##       → 房主拒绝并回快照，金币/隐身剩余不变。打印 LAN_STEALTH_OK。

const DEFAULT_PORT := 27029
const TIMEOUT := 30.0
const FLOW_SCRIPT := preload("res://scripts/match/online_turn_flow.gd")
const BOARD_SCRIPT := preload("res://scripts/board.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")

const MONKEY_ID := "player_monkey_king_stealth"
const CELL := Vector2i(3, 5)
const STEALTH_ID := "monkey_enhance_yinshen"

var _role := "host"
var _elapsed := 0.0
var _since_start := 0.0
var _done := false
var _starting := false
var _flow = null
var _board = null

var _host_setup := false
var _host_cast := false
var _host_ended := false
var _host_finish_wait := 0.0
var _client_saw_setup := false
var _client_saw_cast := false
var _client_forged := false
var _client_forged_wait := 0.0
var _client_gold_at_forge := -1
var _client_stealth_at_forge := -1


func _ready() -> void:
	_role = _read_arg("--role", "host")
	var port := int(_read_arg("--port", str(DEFAULT_PORT)))
	var delay := float(_read_arg("--delay", "1.0"))
	NetSession.match_started.connect(_on_match_started)
	NetSession.net_error.connect(_on_net_error)
	NetSession.peer_left.connect(_on_peer_left)

	if _role == "host":
		var result: Dictionary = NetSession.host_lan(port, "隐身法测试房")
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "host failed")))
			return
		print("LAN_STEALTH_HOST_READY port=%d" % port)
	else:
		await get_tree().create_timer(delay).timeout
		var result: Dictionary = NetSession.join_lan("127.0.0.1", port)
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "client failed")))
			return
		print("LAN_STEALTH_CLIENT_JOINED")


func _process(delta: float) -> void:
	if _done:
		return
	_elapsed += delta
	if _elapsed > TIMEOUT:
		_fail("timeout")
		return
	if _flow == null or _flow.director == null or _flow.director.state == null:
		return
	_since_start += delta
	var state = _flow.director.state
	if _role == "host":
		_host_tick(state, delta)
	else:
		_client_tick(state, delta)


func _host_tick(state, delta: float) -> void:
	if not _host_setup and _since_start > 1.2:
		_host_setup = true
		_add_monkey(state, CELL)
		_flow._broadcast_snapshot()
		_flow._refresh()
		print("LAN_STEALTH_HOST_SETUP pos=%s gold=%d" % [
			str(state.find_unit(MONKEY_ID).pos),
			state.get_player("player").gold,
		])
		return

	if _host_setup and not _host_cast and _since_start > 2.0:
		_host_cast = true
		if state.active_side != "player":
			_fail("host expected player turn, got %s" % state.active_side)
			return
		var gold_before: int = state.get_player("player").gold
		var monkey = state.find_unit(MONKEY_ID)
		if not _flow.request_use_enhancement(MONKEY_ID, STEALTH_ID):
			_fail("host request_use_enhancement failed")
			return
		if monkey == null or not monkey.is_stealthed():
			_fail("host monkey should be stealthed")
			return
		if monkey.active_stealth_turns() != 3:
			_fail("stealth should be 3 full turns, got %d" % monkey.active_stealth_turns())
			return
		if not monkey.has_acted_this_turn:
			_fail("隐身法 should consume the turn action")
			return
		if int(state.get_player("player").gold) != gold_before - 1:
			_fail("隐身法 should cost 1 gold")
			return
		print("LAN_STEALTH_HOST_CAST stealth=%d gold=%d" % [
			monkey.active_stealth_turns(), state.get_player("player").gold,
		])
		return

	if _host_cast and not _host_ended and _since_start > 3.0:
		_host_ended = true
		_flow._sync.on_end_turn_pressed()
		print("LAN_STEALTH_HOST_END_TURN")
		return

	if _host_ended and state.active_side == "enemy":
		_host_finish_wait += delta
		if _host_finish_wait > 2.5:
			_ok(state, "host")


func _client_tick(state, delta: float) -> void:
	var monkey = state.find_unit(MONKEY_ID)
	if not _client_saw_setup and monkey != null and monkey.pos == CELL \
		and monkey.has_enhancement(STEALTH_ID):
		_client_saw_setup = true
		print("LAN_STEALTH_CLIENT_SAW_SETUP")

	if _client_saw_setup and not _client_saw_cast and monkey != null \
		and monkey.is_stealthed():
		_client_saw_cast = true
		if not monkey.has_acted_this_turn:
			_fail("client should see the consumed action")
			return
		print("LAN_STEALTH_CLIENT_SAW_CAST stealth=%d" % monkey.active_stealth_turns())

	# 客机回合伪造越权隐身法命令；房主应拒绝并回快照。
	if _client_saw_cast and not _client_forged and state.active_side == "enemy":
		_client_forged = true
		_client_gold_at_forge = int(state.get_player("player").gold)
		_client_stealth_at_forge = int(monkey.active_stealth_turns())
		if not NetSession.send_match_command("use_enhancement", {
			"caster": MONKEY_ID,
			"enhancement": STEALTH_ID,
		}):
			_fail("client could not send the forged enhancement command")
			return
		print("LAN_STEALTH_CLIENT_FORGED_SENT")
		return

	if _client_forged:
		_client_forged_wait += delta
		if _client_forged_wait > 0.8:
			var after = state.find_unit(MONKEY_ID)
			if after == null:
				_fail("monkey disappeared after rejected command")
				return
			if int(state.get_player("player").gold) != _client_gold_at_forge:
				_fail("forged enhancement must not spend gold")
				return
			# 敌方回合内没有新的回合结束倒计，剩余值不应被重置或增加。
			if int(after.active_stealth_turns()) > _client_stealth_at_forge:
				_fail("forged enhancement must not refresh stealth")
				return
			_ok(state, "client")


func _on_match_started(_info: Dictionary) -> void:
	if _flow != null or _starting:
		return
	_starting = true
	call_deferred("_start_flow")


func _start_flow() -> void:
	await get_tree().process_frame
	_board = BOARD_SCRIPT.new()
	_board.size = Vector2(800, 800)
	add_child(_board)

	_flow = FLOW_SCRIPT.new()
	_flow.name = "OnlineTurnFlow"
	add_child(_flow)
	if not _flow.setup(_board):
		_fail("online turn flow setup failed")
		return
	_since_start = 0.0
	print("LAN_STEALTH_READY role=%s local_side=%s" % [_role, str(NetSession.local_side)])


func _add_monkey(state, cell: Vector2i) -> void:
	var config = get_node_or_null("/root/ConfigDB")
	if config == null:
		_fail("ConfigDB missing for monkey setup")
		return
	var unit = BattleUnitScript.new()
	unit.setup_from_data(
		MONKEY_ID, "monkey_king", config.get_piece("monkey_king"),
		"player", cell, 1
	)
	unit.entered_board_this_turn = false
	unit.summoned_this_turn = false
	unit.set_enhancements([STEALTH_ID])
	state.get_player("player").add_unit(unit)
	state.board.place(MONKEY_ID, cell)


func _ok(state, role: String) -> void:
	if _done:
		return
	_done = true
	var monkey = state.find_unit(MONKEY_ID)
	print("LAN_STEALTH_OK role=%s active=%s stealth=%d gold=%d" % [
		role,
		state.active_side,
		int(monkey.active_stealth_turns()) if monkey != null else -1,
		int(state.get_player("player").gold),
	])
	NetSession.leave_session()
	get_tree().quit(0)


func _on_net_error(_code: int, message: String) -> void:
	if not _done:
		_fail("net error: " + message)


func _on_peer_left(reason: String) -> void:
	if _done:
		return
	if _flow != null and _flow.director != null and _flow.director.state != null \
		and _stealth_state_complete(_flow.director.state):
		_ok(_flow.director.state, _role)
		return
	_fail(reason)


## 掉线兜底：只有换手之后（隐身已倒计过一次）才承认测试目标已达成。
func _stealth_state_complete(state) -> bool:
	var monkey = state.find_unit(MONKEY_ID)
	return monkey != null and monkey.is_stealthed() and monkey.has_acted_this_turn \
		and str(state.active_side) == "enemy"


func _fail(message: String) -> void:
	if _done:
		return
	_done = true
	printerr("LAN_STEALTH_FAIL role=%s: %s" % [_role, message])
	NetSession.leave_session()
	get_tree().quit(1)


func _read_arg(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(key + "="):
			return arg.substr(key.length() + 1)
	return fallback
