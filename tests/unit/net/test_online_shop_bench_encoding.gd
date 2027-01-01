extends "res://tests/test_case.gd"

## 回归：客机「商店 → 备战席」拖拽命令编码（online_turn_requests._encode_place_target）。
## 大文件拆分（29d2bba）后 _is_number 只留在 online_command_parsers.gd 静态方法里，
## 但 _encode_place_target 仍调用 _f._is_number(index)；_f 是 OnlineTurnFlow(Control)，
## 没有该方法，导致客机拖任意棋子（如 pang_zi）到备战席时报
## "Invalid call. Nonexistent function '_is_number' in base 'Control (online_turn_flow.gd)'"
## 并中断命令发送。这里用真实 OnlineTurnFlow(Control) + 真实 online_turn_requests.gd
## 复现该路径并锁死编码结果、非法落点零副作用与房主权威路径不回归。

const FLOW_SCRIPT := preload("res://scripts/match/online_turn_flow.gd")
const REQUESTS_SCRIPT := preload("res://scripts/match/online_turn_requests.gd")
const MatchFlowScript := preload("res://core/rules/match_flow.gd")


class StubState extends RefCounted:
	var phase: String = MatchFlowScript.PHASE_TURN_ACTIONS
	var active_side: String = "enemy"

	func is_match_over() -> bool:
		return false

	func is_pending_merge() -> bool:
		return false

	func is_pending_chest() -> bool:
		return false


class StubDirector extends RefCounted:
	var state = StubState.new()
	var buy_calls: Array = []

	func buy_piece(slot_index: int, target: Dictionary) -> Dictionary:
		buy_calls.append({"slot": slot_index, "target": target.duplicate(true)})
		return {"ok": true}


class StubHud extends RefCounted:
	var enabled := true
	var status := ""

	func set_enabled(value: bool) -> void:
		enabled = value

	func set_status(text: String) -> void:
		status = text


class StubNet extends RefCounted:
	var commands: Array = []

	func send_match_command(command: String, payload: Dictionary = {}) -> bool:
		commands.append({"command": command, "payload": payload.duplicate(true)})
		return true


func _make_flow() -> Dictionary:
	var flow = FLOW_SCRIPT.new()
	flow._host = false
	flow._pending = false
	flow._local_side = "enemy"
	flow.director = StubDirector.new()
	flow.hud = StubHud.new()
	var net = StubNet.new()
	flow._net = net
	flow._requests = REQUESTS_SCRIPT.new()
	flow._requests.setup(flow)
	return {"flow": flow, "net": net}


func test_client_buy_pang_zi_to_bench_sends_buy_piece_command() -> void:
	var ctx := _make_flow()
	var flow = ctx["flow"]
	var net: StubNet = ctx["net"]
	var ok: bool = flow.request_buy_piece(0, {"kind": "bench", "index": 0})
	assert_true(ok, "client shop->bench request should succeed")
	assert_eq(net.commands.size(), 1, "client should send exactly one command")
	if net.commands.size() == 1:
		assert_eq(str(net.commands[0]["command"]), "buy_piece", "command name")
		assert_eq(net.commands[0]["payload"], {
			"kind": "bench", "index": 0, "slot": 0,
		}, "buy_piece payload for bench target")
	assert_true(flow.is_pending(), "client should be pending after sending command")
	assert_false(flow.hud.enabled, "client hud should be locked while pending")


func test_client_buy_to_bench_rejects_non_numeric_index_without_side_effects() -> void:
	for bad in [null, "0", Vector2i(0, 0), {}, []]:
		var ctx := _make_flow()
		var flow = ctx["flow"]
		var net: StubNet = ctx["net"]
		assert_false(
			flow.request_buy_piece(2, {"kind": "bench", "index": bad}),
			"non-numeric bench index %s must be rejected" % str(bad)
		)
		assert_eq(net.commands.size(), 0, "rejected index must not send command")
		assert_false(flow.is_pending(), "rejected index must not lock hud")


func test_client_buy_to_bench_accepts_float_index_as_int() -> void:
	var ctx := _make_flow()
	var flow = ctx["flow"]
	var net: StubNet = ctx["net"]
	assert_true(flow.request_buy_piece(1, {"kind": "bench", "index": 3.0}))
	assert_eq(net.commands.size(), 1)
	if net.commands.size() == 1:
		assert_eq(net.commands[0]["payload"], {
			"kind": "bench", "index": 3, "slot": 1,
		}, "float index should be encoded as int")


func test_client_buy_to_board_still_encodes_col_row() -> void:
	var ctx := _make_flow()
	var flow = ctx["flow"]
	var net: StubNet = ctx["net"]
	assert_true(flow.request_buy_piece(0, {"kind": "board", "cell": Vector2i(1, 0)}))
	assert_eq(net.commands.size(), 1)
	if net.commands.size() == 1:
		assert_eq(net.commands[0]["payload"], {
			"kind": "board", "col": 1, "row": 0, "slot": 0,
		}, "buy_piece payload for board target")
