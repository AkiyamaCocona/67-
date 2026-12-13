extends RefCounted

## 联机重赛：双方意愿同步、房主重开新局、客机应用新种子。
## 由 online_turn_flow.gd 持有；借用它的 director / net / HUD 与 pending 状态。

const REMATCH_STATE_SCRIPT := preload("res://core/net/rematch_state.gd")
const NetUtils := preload("res://autoload/net/net_utils.gd")
const ActionGateRulesScript := preload("res://core/rules/action_gate_rules.gd")

var _f = null
var rematch = REMATCH_STATE_SCRIPT.new()
var starting := false


## flow 是 online_turn_flow.gd 实例。
func setup(flow) -> void:
	_f = flow


func request_rematch() -> bool:
	if not _f._can_request(ActionGateRulesScript.CMD_REMATCH):
		return false
	if rematch.local_want:
		return false

	rematch.request_local()
	if _f._host:
		emit_status()
		_f._net.send_rematch_status(rematch.local_want, rematch.remote_want)
		maybe_start()
		return true

	if not _f._net.send_rematch_request():
		rematch.reset()
		emit_status()
		return false
	emit_status()
	return true


func on_rematch_message(body: Dictionary) -> void:
	if _f._net == null or _f.director == null or _f.director.state == null:
		return
	var action := str(body.get("action", ""))
	if _f._host:
		if action != "request":
			return
		if not _f.director.state.is_match_over():
			return
		if rematch.remote_want:
			return
		rematch.set_remote(true)
		emit_status()
		_f._net.send_rematch_status(rematch.local_want, rematch.remote_want)
		maybe_start()
		return

	if action == "status":
		rematch.set_remote(bool(body.get("host_want", false)))
		emit_status()
	elif action == "start":
		on_client_start(int(body.get("seed", 0)))


func emit_status() -> void:
	_f.rematch_status_changed.emit({
		"local_want": rematch.local_want,
		"remote_want": rematch.remote_want,
		"both_ready": rematch.both_ready(),
	})


func maybe_start() -> void:
	if not _f._host or starting:
		return
	if not rematch.both_ready():
		return
	if _f.director == null or _f.director.state == null or not _f.director.state.is_match_over():
		return

	starting = true
	var seed_value := NetUtils.new_seed()
	if not _f.director.restart(seed_value):
		starting = false
		rematch.reset()
		emit_status()
		_f._net.send_rematch_status(false, false)
		_f.rematch_status_changed.emit({"error": "重赛失败"})
		return

	if _f._move_controller != null:
		_f._move_controller.bind_state(_f.director.state)
	_f._pending = false
	_f._was_local_turn = false
	_f._clear_selection()
	rematch.reset()
	_f._net.prepare_rematch(seed_value)
	_f._net.send_rematch_start(seed_value)
	_f._broadcast_snapshot()
	_f._refresh(true)
	starting = false
	_f.rematch_started.emit()


func on_client_start(seed_value: int) -> void:
	if seed_value == 0:
		return
	_f._net.prepare_rematch(seed_value)
	rematch.reset()
	_f._pending = false
	_f._was_local_turn = false
	_f._suppress_rematch_visual = true
	_f._clear_selection()
	if is_instance_valid(_f._board):
		_f._board.clear_move_targets()
	_f.rematch_started.emit()
