extends Node

## 局域网英雄攻击双进程验证：
##   godot --headless --path . res://tests/net/lan_attack_pair.tscn -- --role=host
##   godot --headless --path . res://tests/net/lan_attack_pair.tscn -- --role=client --delay=1.0
## 期望：房主把双方英雄摆到相邻格 → 攻击敌方英雄 → 客机收到 HP 快照；
##       定海神针猴哥普攻带减伤关键词的目涅 → 真伤 3（而非减伤后 1）与砸击/白字标记同步；
##       攻击者被反伤打死并从快照移除 → 客机仍能从快照前公开信息反推真伤/砸击表现；
##       风怒猴哥带定海神针连续两次普攻 → 客机两击都推断（第二击 acted 已为 true）且均带真伤/砸击；
##       换到客机回合后，客机发 attack_unit 命令 → 房主执行并广播。
## 打印 LAN_ATTACK_OK。

const DEFAULT_PORT := 27017
const TIMEOUT := 30.0
const FLOW_SCRIPT := preload("res://scripts/match/online_turn_flow.gd")
const BOARD_SCRIPT := preload("res://scripts/board.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const KeywordRulesScript := preload("res://core/rules/keyword_rules.gd")
const TREASURE_ID := "dinghai_shenzhen"

var _role := "host"
var _elapsed := 0.0
var _since_start := 0.0
var _done := false
var _starting := false
var _flow = null
var _board = null

var _host_setup := false
var _host_attacked := false
var _host_normal_attacked := false
var _host_true_attacked := false
var _host_thorns_attacked := false
var _host_wind_first_attacked := false
var _host_wind_second_attacked := false
var _host_ended := false
var _host_finish_wait := 0.0
var _client_saw_setup := false
var _client_attacked := false
var _client_normal_attacked := false
var _client_attack_visuals := 0
var _client_visual_events: Array = []


func _ready() -> void:
	_role = _read_arg("--role", "host")
	var port := int(_read_arg("--port", str(DEFAULT_PORT)))
	var delay := float(_read_arg("--delay", "1.0"))
	NetSession.match_started.connect(_on_match_started)
	NetSession.net_error.connect(_on_net_error)
	NetSession.peer_left.connect(_on_peer_left)

	if _role == "host":
		var result: Dictionary = NetSession.host_lan(port, "英雄攻击测试房")
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "host failed")))
			return
		print("LAN_ATTACK_HOST_READY port=%d" % port)
	else:
		await get_tree().create_timer(delay).timeout
		var result: Dictionary = NetSession.join_lan("127.0.0.1", port)
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "client failed")))
			return
		print("LAN_ATTACK_CLIENT_JOINED")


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


func _host_tick(state, delta: float) -> void:
	if not _host_setup and _since_start > 1.2:
		_host_setup = true
		_move_hero(state, "player", Vector2i(3, 3))
		_move_hero(state, "enemy", Vector2i(4, 4))
		_add_piece(state, "player", "p_blade", "ink_blade", Vector2i(3, 4))
		_add_piece(state, "enemy", "e_blade", "ink_blade", Vector2i(2, 3))
		var monkey = _add_piece(state, "player", "p_monkey", "monkey_king", Vector2i(5, 5))
		var thorns_monkey = _add_piece(
			state, "player", "p_monkey_thorns", "monkey_king", Vector2i(6, 5)
		)
		_add_piece(state, "enemy", "e_munie", "mu_nie", Vector2i(5, 4))
		var thorns_munie = _add_piece(
			state, "enemy", "e_munie_thorns", "mu_nie", Vector2i(6, 4)
		)
		var wind_monkey = _add_piece(
			state, "player", "p_monkey_wind", "monkey_king", Vector2i(0, 5)
		)
		_add_piece(state, "enemy", "e_munie_wind", "mu_nie", Vector2i(0, 4))
		if monkey != null:
			monkey.equip_treasure(TREASURE_ID)
		if thorns_monkey != null:
			thorns_monkey.equip_treasure(TREASURE_ID)
			thorns_monkey.hp = 1
		if thorns_munie != null:
			KeywordRulesScript.add_keyword(thorns_munie, "thorns", 2)
		if wind_monkey != null:
			wind_monkey.equip_treasure(TREASURE_ID)
			KeywordRulesScript.add_keyword(wind_monkey, "windfury", 1)
		state.get_player("player").shop_level = 2
		_flow._broadcast_snapshot()
		_flow._refresh()
		print("LAN_ATTACK_HOST_SETUP player=%s enemy=%s" % [
			str(state.get_hero("player").pos), str(state.get_hero("enemy").pos)
		])
		return

	if _host_setup and not _host_attacked and _since_start > 2.0:
		_host_attacked = true
		if state.active_side != "player":
			_fail("host expected player turn, got %s" % state.active_side)
			return
		if not _flow.request_attack_unit("player_hero", "enemy_hero"):
			_fail("host request_attack_unit failed")
			return
		if state.get_hero("enemy").hp != 28:
			_fail("host attack should deal 2 damage, enemy hp=%d" % state.get_hero("enemy").hp)
			return
		print("LAN_ATTACK_HOST_ATTACKED enemy_hp=%d" % state.get_hero("enemy").hp)
		return

	if _host_attacked and not _host_normal_attacked and _since_start > 2.4:
		_host_normal_attacked = true
		if not _flow.request_attack_unit("p_blade", "enemy_hero"):
			_fail("host normal→hero request_attack_unit failed")
			return
		if state.get_hero("enemy").hp != 27:
			_fail("host normal→hero should deal rarity damage")
			return
		print("LAN_ATTACK_HOST_NORMAL_ATTACKED enemy_hp=%d" % state.get_hero("enemy").hp)
		return

	if _host_normal_attacked and not _host_true_attacked and _since_start > 2.8:
		_host_true_attacked = true
		if not _flow.request_attack_unit("p_monkey", "e_munie"):
			_fail("host true-damage attack request failed")
			return
		var mu = state.find_unit("e_munie")
		# 目涅 1★ 9 HP、减伤 2：真伤应打满 ATK 3 → 6（不减伤则为 8）。
		if mu == null or mu.hp != 6:
			_fail("host true damage should leave mu_nie at 6 hp (9 - ATK 3), got %s"
				% ("missing" if mu == null else str(mu.hp)))
			return
		print("LAN_ATTACK_HOST_TRUE_ATTACKED mu_hp=%d" % mu.hp)
		return

	if _host_true_attacked and not _host_thorns_attacked and _since_start > 3.2:
		_host_thorns_attacked = true
		if not _flow.request_attack_unit("p_monkey_thorns", "e_munie_thorns"):
			_fail("host thorns-death attack request failed")
			return
		if state.find_unit("p_monkey_thorns") != null:
			_fail("host expected low-hp attacker to die from thorns in the same batch")
			return
		var mu = state.find_unit("e_munie_thorns")
		if mu == null or mu.hp != 6:
			_fail("host thorns target should still take full ATK 3 (hp 6), got %s"
				% ("missing" if mu == null else str(mu.hp)))
			return
		print("LAN_ATTACK_HOST_THORNS_ATTACKED mu_hp=%d attacker_removed=true" % mu.hp)
		return

	if _host_thorns_attacked and not _host_wind_first_attacked and _since_start > 3.6:
		_host_wind_first_attacked = true
		if not _flow.request_attack_unit("p_monkey_wind", "e_munie_wind"):
			_fail("host windfury first attack request failed")
			return
		var mu = state.find_unit("e_munie_wind")
		var wind_monkey = state.find_unit("p_monkey_wind")
		if mu == null or mu.hp != 6:
			_fail("host windfury first hit should leave mu_nie at 6 hp, got %s"
				% ("missing" if mu == null else str(mu.hp)))
			return
		if wind_monkey == null or wind_monkey.attacks_made_this_turn != 1 \
			or not wind_monkey.has_acted_this_turn:
			_fail("host windfury first hit should record attacks_made=1 and acted=true")
			return
		print("LAN_ATTACK_HOST_WIND_FIRST mu_hp=%d attacks_made=%d" % [
			mu.hp, wind_monkey.attacks_made_this_turn
		])
		return

	if _host_wind_first_attacked and not _host_wind_second_attacked \
		and _since_start > 4.0:
		_host_wind_second_attacked = true
		if not _flow.request_attack_unit("p_monkey_wind", "e_munie_wind"):
			_fail("host windfury second attack request failed")
			return
		var mu = state.find_unit("e_munie_wind")
		var wind_monkey = state.find_unit("p_monkey_wind")
		if mu == null or mu.hp != 3:
			_fail("host windfury second hit should leave mu_nie at 3 hp, got %s"
				% ("missing" if mu == null else str(mu.hp)))
			return
		if wind_monkey == null or wind_monkey.attacks_made_this_turn != 2:
			_fail("host windfury second hit should record attacks_made=2")
			return
		print("LAN_ATTACK_HOST_WIND_SECOND mu_hp=%d attacks_made=%d" % [
			mu.hp, wind_monkey.attacks_made_this_turn
		])
		return

	if _host_wind_second_attacked and not _host_ended and _since_start > 4.4:
		_host_ended = true
		_flow._on_end_turn_pressed()
		print("LAN_ATTACK_HOST_END_TURN")
		return

	if _host_ended and state.active_side == "enemy" and _attack_state_complete(state):
		_host_finish_wait += delta
		if _host_finish_wait > 1.0:
			_ok(state, "host")


func _client_tick(state) -> void:
	var player_hero = state.get_hero("player")
	var enemy_hero = state.get_hero("enemy")
	if not _client_saw_setup \
		and player_hero.pos == Vector2i(3, 3) \
		and enemy_hero.pos == Vector2i(4, 4) \
		and state.find_unit("p_blade") != null \
		and state.find_unit("e_blade") != null:
		_client_saw_setup = true
		if enemy_hero.hp != 30:
			_fail("client saw damage before the authoritative attack snapshot")
			return
		if _board.hero_cell("player") != Vector2i(3, 3) or _board.hero_cell("enemy") != Vector2i(4, 4):
			_fail("client board did not sync repositioned heroes")
			return
		print("LAN_ATTACK_CLIENT_SAW_SETUP")

	if _client_saw_setup and not _client_attacked and state.active_side == "enemy":
		_client_attacked = true
		if not _flow.request_attack_unit("enemy_hero", "player_hero"):
			_fail("client request_attack_unit failed")
			return
		if player_hero.hp != 30:
			_fail("client must not execute the attack locally")
			return
		print("LAN_ATTACK_CLIENT_SENT enemy_shop_level=%d" % state.get_player("enemy").shop_level)
		return

	if _client_attacked and not _client_normal_attacked \
		and not _flow.is_pending() \
		and state.active_side == "enemy":
		var e_blade = state.find_unit("e_blade")
		var p_blade = state.find_unit("p_blade")
		if e_blade != null and p_blade != null and not e_blade.has_acted_this_turn:
			_client_normal_attacked = true
			if not _flow.request_attack_unit("e_blade", "p_blade"):
				_fail("client normal request_attack_unit failed")
				return
			if p_blade.hp != 70:
				_fail("client must not execute the normal attack locally")
				return
			print("LAN_ATTACK_CLIENT_NORMAL_SENT")
			return

	if _client_attacked and _client_normal_attacked and _attack_state_complete(state):
		if _board.hero_cell("enemy") != Vector2i(4, 4) or _board.hero_cell("player") != Vector2i(3, 3):
			_fail("client board lost hero positions")
			return
		# 房主英雄/普通/真伤/反伤致死/风怒两击 + 客机英雄/普通攻击共 8 次本地动画。
		if _client_attack_visuals != 8:
			_fail("client should see exactly eight attack visuals, got %d"
				% _client_attack_visuals)
			return
		if not _assert_true_damage_visuals():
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
	if _role == "client":
		_flow.attack_visual_requested.connect(_on_attack_visual)
	if not _flow.setup(_board):
		_fail("online turn flow setup failed")
		return
	_since_start = 0.0
	print("LAN_ATTACK_READY role=%s local_side=%s" % [_role, str(NetSession.local_side)])


func _on_attack_visual(
	attacker_id: String, target_id: String, damage: int, ranged: bool, _bonus: int,
	attack_fx: String, true_damage: bool, _target_cell: Vector2i = Vector2i(-1, -1)
) -> void:
	_client_attack_visuals += 1
	_client_visual_events.append({
		"attacker": attacker_id,
		"target": target_id,
		"damage": damage,
		"ranged": ranged,
		"attack_fx": attack_fx,
		"true_damage": true_damage,
	})
	print("LAN_ATTACK_CLIENT_VISUAL attacker=%s target=%s damage=%d ranged=%s true_damage=%s attack_fx=%s" % [
		attacker_id, target_id, damage, str(ranged), str(true_damage), attack_fx
	])


func _find_visual(attacker_id: String, target_id: String) -> Dictionary:
	for event in _client_visual_events:
		if str(event.get("attacker", "")) == attacker_id \
			and str(event.get("target", "")) == target_id:
			return event
	return {}


func _find_visuals(attacker_id: String, target_id: String) -> Array:
	var result: Array = []
	for event in _client_visual_events:
		if str(event.get("attacker", "")) == attacker_id \
			and str(event.get("target", "")) == target_id:
			result.append(event)
	return result


## 真伤表现断言：伤害 = ATK（未减伤）；活体攻击者与反伤致死攻击者都带 true_damage + 砸击。
func _assert_true_damage_visuals() -> bool:
	var true_visual := _find_visual("p_monkey", "e_munie")
	if true_visual.is_empty():
		_fail("client missing true-damage attack visual p_monkey→e_munie")
		return false
	if int(true_visual.get("damage", 0)) != 3:
		_fail("client true-damage visual should deal full ATK 3, got %d"
			% int(true_visual.get("damage", 0)))
		return false
	if not bool(true_visual.get("true_damage", false)):
		_fail("client true-damage visual should flag true_damage=true")
		return false
	if str(true_visual.get("attack_fx", "")) != "dinghai_strike":
		_fail("client true-damage visual should carry dinghai_strike, got '%s'"
			% str(true_visual.get("attack_fx", "")))
		return false
	var thorns_visual := _find_visual("p_monkey_thorns", "e_munie_thorns")
	if thorns_visual.is_empty():
		_fail("client missing thorns-death visual p_monkey_thorns→e_munie_thorns")
		return false
	if int(thorns_visual.get("damage", 0)) != 3:
		_fail("client thorns-death visual should deal full ATK 3, got %d"
			% int(thorns_visual.get("damage", 0)))
		return false
	if not bool(thorns_visual.get("true_damage", false)):
		_fail("client removed attacker should still infer true_damage=true")
		return false
	if str(thorns_visual.get("attack_fx", "")) != "dinghai_strike":
		_fail("client removed attacker should still infer dinghai_strike, got '%s'"
			% str(thorns_visual.get("attack_fx", "")))
		return false
	var wind_visuals := _find_visuals("p_monkey_wind", "e_munie_wind")
	if wind_visuals.size() != 2:
		_fail("client should record both windfury attacks (second hit leaked?), got %d"
			% wind_visuals.size())
		return false
	for index in wind_visuals.size():
		var wind_visual: Dictionary = wind_visuals[index]
		if int(wind_visual.get("damage", 0)) != 3:
			_fail("client windfury hit %d should deal full ATK 3, got %d"
				% [index + 1, int(wind_visual.get("damage", 0))])
			return false
		if not bool(wind_visual.get("true_damage", false)):
			_fail("client windfury hit %d should flag true_damage=true" % (index + 1))
			return false
		if str(wind_visual.get("attack_fx", "")) != "dinghai_strike":
			_fail("client windfury hit %d should carry dinghai_strike, got '%s'"
				% [index + 1, str(wind_visual.get("attack_fx", ""))])
			return false
	var plain_visual := _find_visual("p_blade", "enemy_hero")
	if plain_visual.is_empty():
		_fail("client missing plain attack visual p_blade→enemy_hero")
		return false
	if bool(plain_visual.get("true_damage", true)):
		_fail("client plain attack must not flag true_damage")
		return false
	if str(plain_visual.get("attack_fx", "x")) != "":
		_fail("client plain attack must not carry dinghai_strike")
		return false
	return true


func _move_hero(state, side: String, cell: Vector2i) -> void:
	var hero = state.get_hero(side)
	state.board.remove_at(hero.pos)
	hero.pos = cell
	state.board.place(hero.battle_unit_id, cell)


func _add_piece(state, side: String, unit_id: String, piece_id: String, cell: Vector2i):
	var config = get_node_or_null("/root/ConfigDB")
	if config == null:
		_fail("ConfigDB missing for piece setup")
		return null
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, piece_id, config.get_piece(piece_id), side, cell)
	state.get_player(side).add_unit(unit)
	state.board.place(unit_id, cell)
	return unit


func _ok(state, role: String) -> void:
	if _done:
		return
	_done = true
	print("LAN_ATTACK_OK role=%s active=%s player_hp=%d enemy_hp=%d player_acted=%s enemy_acted=%s" % [
		role,
		state.active_side,
		state.get_hero("player").hp,
		state.get_hero("enemy").hp,
		str(state.get_hero("player").has_acted_this_turn),
		str(state.get_hero("enemy").has_acted_this_turn),
	])
	NetSession.leave_session()
	get_tree().quit(0)


func _on_net_error(_code: int, message: String) -> void:
	if not _done:
		_fail(message)


func _attack_state_complete(state) -> bool:
	var mu = state.find_unit("e_munie")
	var thorns_mu = state.find_unit("e_munie_thorns")
	var wind_mu = state.find_unit("e_munie_wind")
	var wind_monkey = state.find_unit("p_monkey_wind")
	return state.get_hero("enemy").hp == 27 \
		and state.get_hero("player").hp == 29 \
		and state.find_unit("e_blade") != null \
		and state.find_unit("e_blade").hp == 70 \
		and state.find_unit("p_blade") != null \
		and state.find_unit("p_blade").hp == 58 \
		and state.find_unit("p_monkey") != null \
		and state.find_unit("p_monkey").hp == 3 \
		and state.find_unit("p_monkey_thorns") == null \
		and mu != null and mu.hp == 6 \
		and thorns_mu != null and thorns_mu.hp == 6 \
		and wind_mu != null and wind_mu.hp == 3 \
		and wind_monkey != null and wind_monkey.attacks_made_this_turn == 2


func _on_peer_left(reason: String) -> void:
	if _done:
		return
	if _flow != null and _flow.director != null and _flow.director.state != null:
		var state = _flow.director.state
		if _attack_state_complete(state):
			_ok(state, _role)
			return
	_fail(reason)


func _fail(message: String) -> void:
	if _done:
		return
	_done = true
	printerr("LAN_ATTACK_FAIL role=%s: %s" % [_role, message])
	NetSession.leave_session()
	get_tree().quit(1)


func _read_arg(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(key + "="):
			return arg.substr(key.length() + 1)
	return fallback
