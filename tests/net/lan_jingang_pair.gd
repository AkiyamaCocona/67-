extends Node

## 局域网 3★ 猴哥被动「金刚不坏」双进程协议验收（format 24）：
##   godot --headless --path . res://tests/net/lan_jingang_pair.tscn -- --role=host
##   godot --headless --path . res://tests/net/lan_jingang_pair.tscn -- --role=client --delay=1.0
## 期望：无新命令（被动，获取复用 use_cloud，本脚本直接构造等价状态），房主在伤害管线内权威减半：
##   1) 普通棋子普攻 3★ 金刚不坏猴哥 → 房主/客机 HP 一致，客机飘字为减半后数值；
##   2) 持定海神针的真伤普攻打金刚不坏 → 同样减半，客机真伤/砸击标记随快照反推；
##   3) 目标带反伤 + 攻击方带金刚不坏 → 房主产出公开 thorns_events[]（jingang_halved=true、
##      damage=减半后），客机按 seq 逐条分发 on_client_thorns_visual(event)（金印亮字表现入口）；
##   4) 风怒两次反伤（两次攻击各自广播）→ 两条事件、客机累计两次分发不漏播；
##   5) format 24 公开字段到达客机：顶层 thorns_seq/thorns_events、units[].status_seal_order
##      与 units[].enhancements，无隐藏信息；旧快照缺字段不报错（缺省兼容由 online_turn_snapshot 保证）。
## 打印 LAN_JINGANG_OK。

const DEFAULT_PORT := 27037
const TIMEOUT := 60.0
const FLOW_SCRIPT := preload("res://scripts/match/online_turn_flow.gd")
const BOARD_SCRIPT := preload("res://scripts/board.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const KeywordRulesScript := preload("res://core/rules/keyword_rules.gd")
const StatusSealRulesScript := preload("res://core/rules/status_seal_rules.gd")
const CombatVisualsScript := preload("res://scripts/main_combat_visuals.gd")

const JINGANG_ID := "monkey_enhance_jingang"
const TREASURE_ID := "dinghai_shenzhen"

const E_JINGANG := "enemy_jingang"
const P_BLADE := "player_blade_plain"
const P_TRUE := "player_blade_true"
const P_JINGANG := "player_jingang"
const E_THORNS := "enemy_thorns"
const P_WIND := "player_jingang_wind"
const E_THORNS_WIND := "enemy_thorns_wind"

const CELL_E_JINGANG := Vector2i(2, 1)
const CELL_P_BLADE := Vector2i(2, 2)
const CELL_P_TRUE := Vector2i(3, 2)
const CELL_P_JINGANG := Vector2i(6, 5)
const CELL_E_THORNS := Vector2i(6, 4)
const CELL_P_WIND := Vector2i(0, 5)
const CELL_E_THORNS_WIND := Vector2i(0, 4)

const HP_JINGANG := 40      # 偶数：减半取整口径不影响断言
const HP_THORNS := 90
const ATK_BLADE := 12       # 数据默认，减半后 6
const ATK_MONKEY := 4       # 测试直接设置，减半后 2、反伤 2→1
const THORNS := 2

## coder-ui 表现入口替身：验证「每条公开事件逐条调用」，不依赖完整 main 场景。
class ThornsSpy:
	var events: Array = []
	func on_client_thorns_visual(event: Dictionary) -> void:
		events.append(event.duplicate(true))


## main_combat_visuals 只需要 _m.get(...) 两个公开字段；最小替身即可跑客机分发链路。
class FakeMain extends Node:
	var _jingang_visuals = null
	var _rematch_in_progress := false


var _role := "host"
var _elapsed := 0.0
var _since_start := 0.0
var _done := false
var _starting := false
var _flow = null
var _board = null

# 房主阶段
var _host_setup := false
var _host_plain := false
var _host_true := false
var _host_thorns := false
var _host_wind_first := false
var _host_wind_second := false
var _wind_seq_base := -1
var _host_ended := false
var _host_finish_wait := 0.0

# 客机阶段
var _client_saw_setup := false
var _client_saw_plain := false
var _client_saw_true := false
var _client_saw_thorns := false
var _client_saw_wind := false
var _client_saw_format24 := false
var _client_saw_seal := false
var _client_seq04 := -1
var _client_signal_events: Array = []
var _client_attack_visuals: Array = []
var _thorns_spy = null
var _visuals = null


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
		var result: Dictionary = NetSession.host_lan(port, "金刚不坏测试房")
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "host failed")))
			return
		print("LAN_JINGANG_HOST_READY port=%d" % port)
	else:
		await get_tree().create_timer(delay).timeout
		var result: Dictionary = NetSession.join_lan("127.0.0.1", port)
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "client failed")))
			return
		print("LAN_JINGANG_CLIENT_JOINED")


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
		_client_tick(state)


# ---------------------------------------------------------------------------
# 房主：构造权威状态，攻击由 MatchDirector/AttackRules 结算（含减半）
# ---------------------------------------------------------------------------

func _host_tick(state, delta: float) -> void:
	if not _host_setup and _since_start > 1.2:
		_host_setup = true
		_add_units(state)
		_broadcast()
		print("LAN_JINGANG_HOST_SETUP hp=%d" % HP_JINGANG)
		return

	if _host_setup and not _host_plain and _since_start > 2.0:
		_host_plain = true
		if not _flow.request_attack_unit(P_BLADE, E_JINGANG):
			_fail("host plain attack request failed")
			return
		_assert_hp(state.find_unit(E_JINGANG), "jingang defender", HP_JINGANG - ATK_BLADE / 2)
		print("LAN_JINGANG_HOST_PLAIN hp=%d" % state.find_unit(E_JINGANG).hp)
		return

	if _host_plain and not _host_true and _since_start > 2.5:
		_host_true = true
		if not _flow.request_attack_unit(P_TRUE, E_JINGANG):
			_fail("host true-damage attack request failed")
			return
		_assert_hp(state.find_unit(E_JINGANG), "jingang defender", HP_JINGANG - ATK_BLADE)
		print("LAN_JINGANG_HOST_TRUE hp=%d" % state.find_unit(E_JINGANG).hp)
		return

	if _host_true and not _host_thorns and _since_start > 3.0:
		_host_thorns = true
		_host_check_thorns(state, P_JINGANG, E_THORNS)
		return

	if _host_thorns and not _host_wind_first and _since_start > 3.6:
		_host_wind_first = true
		_wind_seq_base = _state_thorns_seq(state)
		if not _flow.request_attack_unit(P_WIND, E_THORNS_WIND):
			_fail("host windfury first attack request failed")
			return
		_assert_thorns_batch(state, _wind_seq_base + 1, 1, E_THORNS_WIND, P_WIND)
		_assert_hp(state.find_unit(P_WIND), "wind attacker", HP_JINGANG - THORNS / 2)
		return

	if _host_wind_first and not _host_wind_second and _since_start > 3.9:
		_host_wind_second = true
		if not _flow.request_attack_unit(P_WIND, E_THORNS_WIND):
			_fail("host windfury second attack request failed")
			return
		_assert_thorns_batch(state, _wind_seq_base + 2, 1, E_THORNS_WIND, P_WIND)
		_assert_hp(state.find_unit(P_WIND), "wind attacker", HP_JINGANG - THORNS)
		_assert_hp(state.find_unit(E_THORNS_WIND), "wind target", HP_THORNS - 2 * ATK_MONKEY)
		print("LAN_JINGANG_HOST_WIND seq=%d->%d two broadcasts" % [
			_wind_seq_base + 1, _wind_seq_base + 2
		])
		return

	if _host_wind_second and not _host_ended and _since_start > 4.2:
		_host_ended = true
		_flow._on_end_turn_pressed()
		print("LAN_JINGANG_HOST_END_TURN")
		return

	if _host_ended and state.active_side == "enemy":
		_host_finish_wait += delta
		if _host_finish_wait > 1.0:
			_ok(state, "host")


func _host_check_thorns(state, attacker_id: String, target_id: String) -> void:
	var seq_before := _state_thorns_seq(state)
	if not _flow.request_attack_unit(attacker_id, target_id):
		_fail("host thorns attack request failed")
		return
	var attacker = state.find_unit(attacker_id)
	var target = state.find_unit(target_id)
	_assert_hp(attacker, "attacker", HP_JINGANG - THORNS / 2)
	_assert_hp(target, "thorns target", HP_THORNS - ATK_MONKEY)
	# thorns_event: source_id = 反伤来源（被攻击者），target_id = 反伤承受者（攻击者）。
	_assert_thorns_batch(state, seq_before + 1, 1, target_id, attacker_id)


## MatchState.get 只有一个参数（Object.get 无默认值），旧快照缺字段返回 null → 0。
func _state_thorns_seq(state) -> int:
	var raw = state.get("thorns_seq")
	return int(raw) if raw != null else 0


func _assert_hp(unit, label: String, expected: int) -> void:
	if unit == null or int(unit.hp) != expected:
		_fail("host %s hp: expected %d, got %s" % [
			label, expected, "missing" if unit == null else str(unit.hp)
		])


func _assert_thorns_batch(state, seq: int, size: int, source_id: String, target_id: String) -> void:
	if _state_thorns_seq(state) != seq:
		_fail("host thorns_seq: expected %d, got %d" % [seq, _state_thorns_seq(state)])
		return
	var events = state.get("thorns_events")
	if typeof(events) != TYPE_ARRAY or (events as Array).size() != size:
		_fail("host thorns_events size: expected %d" % size)
		return
	for event in events:
		var data: Dictionary = event
		if str(data.get("source_id", "")) != source_id \
			or str(data.get("target_id", "")) != target_id \
			or not bool(data.get("jingang_halved", false)) \
			or int(data.get("damage", -1)) != THORNS / 2 \
			or int(data.get("value", -1)) != THORNS \
			or not (data.get("cell", null) is Dictionary):
			_fail("host thorns event shape mismatch: %s" % str(data))
			return


func _add_units(state) -> void:
	var config = get_node_or_null("/root/ConfigDB")
	if config == null:
		_fail("ConfigDB missing for jingang setup")
		return
	_add_piece(state, config, "enemy", E_JINGANG, "monkey_king", CELL_E_JINGANG, 3, HP_JINGANG)
	_add_piece(state, config, "player", P_BLADE, "ink_blade", CELL_P_BLADE, 1, 70)
	var p_true = _add_piece(state, config, "player", P_TRUE, "ink_blade", CELL_P_TRUE, 1, 70)
	if p_true != null:
		p_true.equip_treasure(TREASURE_ID)
	var p_jingang = _add_piece(
		state, config, "player", P_JINGANG, "monkey_king", CELL_P_JINGANG, 3, HP_JINGANG
	)
	if p_jingang != null:
		p_jingang.atk = ATK_MONKEY
	var e_thorns = _add_piece(state, config, "enemy", E_THORNS, "ink_blade", CELL_E_THORNS, 1, HP_THORNS)
	if e_thorns != null:
		KeywordRulesScript.add_keyword(e_thorns, "thorns", THORNS)
	var p_wind = _add_piece(state, config, "player", P_WIND, "monkey_king", CELL_P_WIND, 3, HP_JINGANG)
	if p_wind != null:
		p_wind.atk = ATK_MONKEY
		KeywordRulesScript.add_keyword(p_wind, "windfury", 1)
	var e_wind = _add_piece(
		state, config, "enemy", E_THORNS_WIND, "ink_blade", CELL_E_THORNS_WIND, 1, HP_THORNS
	)
	if e_wind != null:
		KeywordRulesScript.add_keyword(e_wind, "thorns", THORNS)


func _add_piece(state, config, side: String, unit_id: String, piece_id: String, \
	cell: Vector2i, star: int, hp: int):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, piece_id, config.get_piece(piece_id), side, cell, star)
	unit.entry_seq = state.next_entry_seq()
	unit.entered_board_this_turn = false
	unit.summoned_this_turn = false
	unit.hp = hp
	unit.max_hp = hp
	if unit_id == E_JINGANG or unit_id == P_JINGANG or unit_id == P_WIND:
		unit.set_enhancements([JINGANG_ID])
		# 与筋斗云获得金刚不坏等价：登记公开状态印章容器（format 24）。
		StatusSealRulesScript.register_for_enhancement(unit, config.get_ability(JINGANG_ID))
	state.get_player(side).add_unit(unit)
	state.board.place(unit_id, cell)
	return unit


func _broadcast() -> void:
	_flow._broadcast_snapshot()
	_flow._refresh()


# ---------------------------------------------------------------------------
# 客机：只读公开快照 + 公开事件回放（不本地结算减半、不发伪造改状态命令）
# ---------------------------------------------------------------------------

func _on_snapshot_received(snapshot: Dictionary) -> void:
	var format := int(snapshot.get("format", 0))
	if format >= 24:
		_client_saw_format24 = true
		if not snapshot.has("thorns_seq") or typeof(snapshot.get("thorns_events")) != TYPE_ARRAY:
			_fail("format 24 snapshot missing thorns_seq/thorns_events")
			return
		var raw_seq = snapshot.get("thorns_seq")
		_client_seq04 = int(raw_seq) if raw_seq != null else -1
	var units = snapshot.get("units", [])
	if typeof(units) == TYPE_ARRAY:
		for entry in units:
			if typeof(entry) != TYPE_DICTIONARY:
				continue
			var data: Dictionary = entry
			if str(data.get("id", "")) != E_JINGANG:
				continue
			var enhancements = data.get("enhancements", [])
			if typeof(enhancements) != TYPE_ARRAY or not (enhancements as Array).has(JINGANG_ID):
				_fail("client snapshot jingang unit missing public enhancement")
				return
			if format >= 24:
				var seal = data.get("status_seal_order", {})
				if typeof(seal) != TYPE_DICTIONARY or not (seal as Dictionary).has("jin"):
					_fail("format 24 unit missing public status_seal_order[jin]: %s" % str(seal))
					return
				_client_saw_seal = true


func _client_tick(state) -> void:
	var jingang = state.find_unit(E_JINGANG)
	if not _client_saw_setup and jingang != null and jingang.hp == HP_JINGANG:
		_client_saw_setup = true
		if not (jingang.enhancements as Array).has(JINGANG_ID):
			_fail("client setup mirror missing jingang enhancement")
			return
		print("LAN_JINGANG_CLIENT_SAW_SETUP format24=%s seal=%s" % [
			str(_client_saw_format24), str(_client_saw_seal)
		])

	if _client_saw_setup and not _client_saw_plain and jingang != null and jingang.hp == 34:
		_client_saw_plain = true
		if not _has_attack_visual(P_BLADE, E_JINGANG, ATK_BLADE / 2):
			_fail("client plain visual should show halved damage %d" % (ATK_BLADE / 2))
			return
		print("LAN_JINGANG_CLIENT_SAW_PLAIN hp=34 visual_damage=6")

	if _client_saw_plain and not _client_saw_true and jingang != null and jingang.hp == 28:
		_client_saw_true = true
		var visual := _find_attack_visual(P_TRUE, E_JINGANG)
		if visual.is_empty() or int(visual.get("damage", -1)) != ATK_BLADE / 2 \
			or not bool(visual.get("true_damage", false)) \
			or str(visual.get("attack_fx", "")) != "dinghai_strike":
			_fail("client true visual should show halved true damage + dinghai fx: %s" % str(visual))
			return
		print("LAN_JINGANG_CLIENT_SAW_TRUE hp=28 damage=6")

	if _client_saw_true and not _client_saw_thorns \
		and state.find_unit(P_JINGANG) != null and state.find_unit(P_JINGANG).hp == HP_JINGANG - 1:
		_client_saw_thorns = true
		if not _assert_dispatched(1, P_JINGANG, E_THORNS, CELL_P_JINGANG):
			return
		print("LAN_JINGANG_CLIENT_SAW_THORNS dispatched=1")

	if _client_saw_thorns and not _client_saw_wind \
		and state.find_unit(P_WIND) != null and state.find_unit(P_WIND).hp == HP_JINGANG - 2:
		_client_saw_wind = true
		if not _assert_dispatched(3, P_WIND, E_THORNS_WIND, CELL_P_WIND):
			return
		if not _client_saw_format24 or not _client_saw_seal:
			_fail("client never saw format 24 public thorns/status_seal_order fields")
			return
		print("LAN_JINGANG_CLIENT_SAW_WIND dispatched=3")
		_ok(state, "client")


func _has_attack_visual(attacker_id: String, target_id: String, damage: int) -> bool:
	var visual := _find_attack_visual(attacker_id, target_id)
	return not visual.is_empty() and int(visual.get("damage", -1)) == damage


func _find_attack_visual(attacker_id: String, target_id: String) -> Dictionary:
	for raw in _client_attack_visuals:
		var visual: Dictionary = raw
		if str(visual.get("attacker", "")) == attacker_id \
			and str(visual.get("target", "")) == target_id:
			return visual
	return {}


## 断言 coder-ui 入口被逐条调用（风怒两条不漏播），且事件带减半标记与公开坐标。
func _assert_dispatched(expected: int, target_id: String, source_id: String, cell: Vector2i) -> bool:
	if _thorns_spy == null:
		_fail("client thorns visual spy missing")
		return false
	if _thorns_spy.events.size() != expected:
		_fail("client thorns dispatch count: expected %d, got %d"
			% [expected, _thorns_spy.events.size()])
		return false
	if _client_signal_events.size() != expected:
		_fail("client thorns signal count: expected %d, got %d"
			% [expected, _client_signal_events.size()])
		return false
	var start := 0
	if expected == 3:
		start = 1
	for i in range(start, expected):
		var event: Dictionary = _thorns_spy.events[i]
		if str(event.get("target_id", "")) != target_id \
			or str(event.get("source_id", "")) != source_id \
			or not bool(event.get("jingang_halved", false)) \
			or int(event.get("damage", -1)) != THORNS / 2:
			_fail("client dispatched thorns event mismatch at %d: %s" % [i, str(event)])
			return false
		var event_cell = event.get("cell", null)
		if typeof(event_cell) != TYPE_DICTIONARY \
			or int((event_cell as Dictionary).get("col", -1)) != cell.x \
			or int((event_cell as Dictionary).get("row", -1)) != cell.y:
			_fail("client dispatched thorns cell mismatch at %d: %s" % [i, str(event_cell)])
			return false
	return true


# ---------------------------------------------------------------------------
# 生命周期 / 接线
# ---------------------------------------------------------------------------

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
	if _role == "client":
		_flow.attack_visual_requested.connect(_on_attack_visual)
		_flow.thorns_visual_requested.connect(_on_thorns_signal)
		# 接上客机分发链路：flow 公开事件 → main_combat_visuals → coder-ui 表现入口替身。
		_thorns_spy = ThornsSpy.new()
		var fake_main := FakeMain.new()
		fake_main._jingang_visuals = _thorns_spy
		_visuals = CombatVisualsScript.new()
		_visuals._m = fake_main
		_flow.thorns_visual_requested.connect(_visuals.on_client_thorns_events)
	if not _flow.setup(_board):
		_fail("online turn flow setup failed")
		return
	_since_start = 0.0
	print("LAN_JINGANG_READY role=%s local_side=%s" % [_role, str(NetSession.local_side)])


func _on_attack_visual(
	attacker_id: String, target_id: String, damage: int, _ranged: bool, _bonus: int,
	attack_fx: String, true_damage: bool, _target_cell: Vector2i = Vector2i(-1, -1)
) -> void:
	_client_attack_visuals.append({
		"attacker": attacker_id,
		"target": target_id,
		"damage": damage,
		"attack_fx": attack_fx,
		"true_damage": true_damage,
	})


func _on_thorns_signal(event: Dictionary) -> void:
	_client_signal_events.append(event.duplicate(true))


func _ok(state, role: String) -> void:
	if _done:
		return
	_done = true
	print("LAN_JINGANG_OK role=%s active=%s seq=%d signal=%d dispatch=%d format24=%s" % [
		role, state.active_side, _client_seq04,
		_client_signal_events.size(),
		_thorns_spy.events.size() if _thorns_spy != null else 0,
		str(_client_saw_format24)
	])
	NetSession.leave_session()
	get_tree().quit(0)


func _on_net_error(_code: int, message: String) -> void:
	if not _done:
		_fail("net error: " + message)


func _on_peer_left(reason: String) -> void:
	if _done:
		return
	if _role == "host" and _flow != null and _flow.director != null \
		and _flow.director.state != null and _host_state_complete(_flow.director.state):
		_ok(_flow.director.state, "host")
		return
	_fail(reason)


## 客机先完成并退出时，房主已完成全部权威断言即可同样通过（不误判为掉线失败）。
func _host_state_complete(state) -> bool:
	var wind = state.find_unit(P_WIND)
	var wind_target = state.find_unit(E_THORNS_WIND)
	var jingang = state.find_unit(E_JINGANG)
	return _state_thorns_seq(state) == 3 \
		and wind != null and int(wind.hp) == HP_JINGANG - THORNS \
		and wind_target != null and int(wind_target.hp) == HP_THORNS - 2 * ATK_MONKEY \
		and jingang != null and int(jingang.hp) == HP_JINGANG - ATK_BLADE


func _fail(message: String) -> void:
	if _done:
		return
	_done = true
	printerr("LAN_JINGANG_FAIL role=%s: %s" % [_role, message])
	NetSession.leave_session()
	get_tree().quit(1)


func _read_arg(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(key + "="):
			return arg.substr(key.length() + 1)
	return fallback
