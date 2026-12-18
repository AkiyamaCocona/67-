extends Node

## 局域网三头六臂（猴哥 2★ 强化，被动）双进程验证：
##   godot --headless --path . res://tests/net/lan_santou_pair.tscn -- --role=host
##   godot --headless --path . res://tests/net/lan_santou_pair.tscn -- --role=client --delay=0.8
## 期望：
##   房主猴哥带 monkey_enhance_santou（+隐身法/画地为牢作为可选耗行动技能）同一回合内
##   依次 移动(凌空) → 普攻 → 1 个耗行动技能（隐身法），顺序任意、逐步实时校验；
##   快照 format 21 公开 units[].action_quotas / action_skill_used，客机镜像正确并可用
##   ActionRules 直接判断剩余额度；金币不足 / 第二次移动 / 第二次普攻 / 第二个耗行动技能
##   全部被房主拒绝且不改变状态/不耗额度；敌方回合非拥有者（普通墨刀客）移动后攻击被拒；
##   客机越权命令（敌方回合用房主猴哥技能/移动）被拒并回快照；
##   客机结束敌方回合后新己方回合额度重置（三头六臂仍保留，隐身 3→2）；打印 LAN_SANTOU_OK。

const DEFAULT_PORT := 27033
const TIMEOUT := 35.0
const FLOW_SCRIPT := preload("res://scripts/match/online_turn_flow.gd")
const BOARD_SCRIPT := preload("res://scripts/board.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const ActionRulesScript := preload("res://core/rules/action_rules.gd")
const EnhancementRulesScript := preload("res://core/rules/enhancement_rules.gd")
const StealthRulesScript := preload("res://core/rules/stealth_rules.gd")
const ProtectionShieldRulesScript := preload("res://core/rules/protection_shield_rules.gd")

const SANTOU_ID := "monkey_enhance_santou"
const YINSHEN_ID := "monkey_enhance_yinshen"
const HUADI_ID := "monkey_enhance_huadi"
const MONKEY_ID := "player_monkey_santou"
const ALLY_ID := "player_ally_santou"
const ENEMY_TARGET_ID := "enemy_target_santou"
const ENEMY_MOVER_ID := "enemy_mover_santou"
const MONKEY_CELL := Vector2i(2, 6)
const MONKEY_MOVE_CELL := Vector2i(2, 5)
const EXTRA_MOVE_CELL := Vector2i(2, 3)
const ALLY_CELL := Vector2i(4, 5)
const ENEMY_TARGET_CELL := Vector2i(2, 4)
const ENEMY_MOVER_CELL := Vector2i(4, 4)
const ENEMY_MOVE_CELL := Vector2i(3, 4)
const INITIAL_GOLD := 100
const TURN_START_GOLD := 100
const MONKEY_ATTACK := 3
const TARGET_HP := 20
const ALLY_HP := 20
const EXPECTED_GOLD := 99
const ALL_QUOTAS := {"move": true, "attack": true, "action_skill": true}

var _role := "host"
var _elapsed := 0.0
var _since_start := 0.0
var _done := false
var _starting := false
var _flow = null
var _board = null

var _host_setup := false
var _host_actions_done := false
var _host_ended := false
var _host_reset_seen := false
var _host_reset_wait := 0.0

var _client_saw_sync := false
var _client_move_sent := false
var _client_move_confirmed := false
var _client_attack_sent := false
var _client_attack_wait := 0.0
var _client_attack_checked := false
var _client_forged_sent := false
var _client_forged_wait := 0.0
var _client_forged_checked := false
var _client_ended := false
var _client_reset_seen := false
var _client_reset_wait := 0.0


func _ready() -> void:
	_role = _read_arg("--role", "host")
	var port := int(_read_arg("--port", str(DEFAULT_PORT)))
	var delay := float(_read_arg("--delay", "0.8"))
	NetSession.match_started.connect(_on_match_started)
	NetSession.net_error.connect(_on_net_error)
	NetSession.peer_left.connect(_on_peer_left)

	if _role == "host":
		var result: Dictionary = NetSession.host_lan(port, "三头六臂测试房")
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "host failed")))
			return
		print("LAN_SANTOU_HOST_READY port=%d" % port)
	else:
		await get_tree().create_timer(delay).timeout
		var result: Dictionary = NetSession.join_lan("127.0.0.1", port)
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "client failed")))
			return
		print("LAN_SANTOU_CLIENT_JOINED")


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
		_add_units(state)
		_flow._broadcast_snapshot()
		_flow._refresh()
		print("LAN_SANTOU_HOST_SETUP gold=%d" % int(state.get_player("player").gold))
		return

	if _host_setup and not _host_actions_done and _since_start > 2.0:
		_host_actions_done = true
		_host_actions(state)
		return

	if _host_actions_done and not _host_ended and _since_start > 3.4:
		_host_ended = true
		_flow._sync.on_end_turn_pressed()
		if state.active_side != "enemy":
			_fail("host end turn should switch to enemy, got %s" % state.active_side)
			return
		print("LAN_SANTOU_HOST_END_TURN gold=%d" % int(state.get_player("player").gold))
		return

	if _host_ended and not _host_reset_seen \
		and state.active_side == "player" and state.phase == "TURN_ACTIONS":
		var monkey = state.find_unit(MONKEY_ID)
		if monkey != null and not monkey.moved_this_turn \
			and int(monkey.attacks_made_this_turn) == 0 \
			and not monkey.action_skill_used_this_turn:
			_host_reset_seen = true
			if monkey.action_quotas != ALL_QUOTAS:
				_fail("host quotas must persist across turns: %s" % str(monkey.action_quotas))
				return
			if not ActionRulesScript.uses_separate_quotas(monkey) \
				or not ActionRulesScript.can_move(monkey) \
				or not ActionRulesScript.can_attack(monkey) \
				or not ActionRulesScript.can_use_action_skill(monkey) \
				or not ActionRulesScript.can_act(monkey):
				_fail("host new turn should restore all three quotas")
				return
			if int(monkey.active_stealth_turns()) != 2:
				_fail("host stealth should tick 3->2 on enemy turn end, got %d"
					% int(monkey.active_stealth_turns()))
				return
			if int(state.get_player("player").gold) != TURN_START_GOLD:
				_fail("host gold should reset to %d on own turn start, got %d"
					% [TURN_START_GOLD, int(state.get_player("player").gold)])
				return
			print("LAN_SANTOU_HOST_SAW_RESET quotas=%s stealth=%d" % [
				str(monkey.action_quotas), int(monkey.active_stealth_turns()),
			])
			return

	if _host_reset_seen:
		_host_reset_wait += delta
		if _host_reset_wait > 0.8:
			_ok(state, "host")


func _host_actions(state) -> void:
	if state.active_side != "player":
		_fail("host expected player turn, got %s" % state.active_side)
		return
	var player = state.get_player("player")
	var monkey = state.find_unit(MONKEY_ID)
	var target = state.find_unit(ENEMY_TARGET_ID)
	if monkey == null or target == null:
		_fail("host fixture units missing")
		return
	if int(monkey.atk) != MONKEY_ATTACK or int(target.hp) != TARGET_HP:
		_fail("host fixture stats mismatch atk=%d target_hp=%d" % [int(monkey.atk), int(target.hp)])
		return
	if not ActionRulesScript.uses_separate_quotas(monkey):
		_fail("santou fixture should enable separate quotas")
		return
	if monkey.action_quotas != ALL_QUOTAS:
		_fail("santou fixture quotas mismatch: %s" % str(monkey.action_quotas))
		return
	if not ActionRulesScript.can_move(monkey) or not ActionRulesScript.can_attack(monkey) \
		or not ActionRulesScript.can_use_action_skill(monkey):
		_fail("santou monkey should start with all three categories available")
		return

	# 失败不消耗额度：金币不足时隐身法被拒，不扣金/不耗技能额度/不隐身。
	player.gold = 0
	var poor_res: Dictionary = _flow.director.use_enhancement(MONKEY_ID, YINSHEN_ID)
	player.gold = INITIAL_GOLD
	if str(poor_res.get("error_code", "")) != StealthRulesScript.ERR_NOT_ENOUGH_GOLD:
		_fail("gold insufficient should be ERR_NOT_ENOUGH_GOLD, got %s"
			% str(poor_res.get("error_code", "")))
		return
	if monkey.has_acted_this_turn or monkey.action_skill_used_this_turn \
		or monkey.is_stealthed() or int(player.gold) != INITIAL_GOLD:
		_fail("rejected skill must not spend quota/action/gold")
		return

	# 1) 凌空移动：消耗移动额度；攻击 / 耗行动技能额度仍可用。
	if not _flow._move_wiring.commit_move(MONKEY_ID, MONKEY_MOVE_CELL):
		_fail("host santou monkey move failed")
		return
	if monkey.pos != MONKEY_MOVE_CELL or not monkey.moved_this_turn \
		or not monkey.has_acted_this_turn:
		_fail("move should record pos/moved/acted")
		return
	if ActionRulesScript.can_move(monkey) or not ActionRulesScript.can_attack(monkey) \
		or not ActionRulesScript.can_use_action_skill(monkey) \
		or not ActionRulesScript.can_act(monkey):
		_fail("after move only move quota should be spent")
		return

	# 第二次普通移动（此时攻击/技能额度仍在，属于额度超限）：被拒且位置不变。
	var extra_move: Dictionary = _flow.director.move_unit(MONKEY_ID, EXTRA_MOVE_CELL)
	if bool(extra_move.get("ok", false)):
		_fail("second move in same turn should be rejected")
		return
	if monkey.pos != MONKEY_MOVE_CELL or not monkey.moved_this_turn \
		or not ActionRulesScript.can_attack(monkey) \
		or not ActionRulesScript.can_use_action_skill(monkey):
		_fail("rejected second move must not change position or other quotas")
		return

	# 2) 普攻：消耗普攻额度；技能额度仍可用。
	var target_hp_before: int = int(target.hp)
	if not _flow.request_attack_unit(MONKEY_ID, ENEMY_TARGET_ID):
		_fail("host santou monkey attack failed")
		return
	if int(target.hp) != target_hp_before - MONKEY_ATTACK:
		_fail("attack should deal %d damage, target_hp=%d"
			% [MONKEY_ATTACK, int(target.hp)])
		return
	if int(monkey.attacks_made_this_turn) != 1:
		_fail("attack should record attacks_made=1, got %d"
			% int(monkey.attacks_made_this_turn))
		return
	if ActionRulesScript.can_attack(monkey) or not ActionRulesScript.can_use_action_skill(monkey) \
		or not ActionRulesScript.can_act(monkey):
		_fail("after attack only action skill quota should remain")
		return

	# 无风怒第二下普攻（攻击额度已用）：被拒且不扣血/不追加次数/不破隐。
	var extra_attack: Dictionary = _flow.director.attack_unit(MONKEY_ID, ENEMY_TARGET_ID)
	if bool(extra_attack.get("ok", false)):
		_fail("second attack without windfury should be rejected")
		return
	if int(target.hp) != target_hp_before - MONKEY_ATTACK \
		or int(monkey.attacks_made_this_turn) != 1 \
		or not ActionRulesScript.can_use_action_skill(monkey):
		_fail("rejected second attack must not change target or quotas")
		return

	# 3) 一个消耗行动的主动技能（隐身法 1 金）：消耗技能额度。
	if not _flow.request_use_enhancement(MONKEY_ID, YINSHEN_ID):
		_fail("host santou monkey use yinshen failed")
		return
	if not monkey.action_skill_used_this_turn or not monkey.is_stealthed() \
		or int(monkey.active_stealth_turns()) != 3:
		_fail("yinshen should spend action skill quota and start 3-turn stealth")
		return
	if int(player.gold) != EXPECTED_GOLD:
		_fail("yinshen should cost 1 gold, gold=%d" % int(player.gold))
		return
	if ActionRulesScript.can_move(monkey) or ActionRulesScript.can_attack(monkey) \
		or ActionRulesScript.can_use_action_skill(monkey) or ActionRulesScript.can_act(monkey):
		_fail("all three quotas should be spent after move+attack+skill")
		return

	# 第四个类别 / 第二个耗行动技能（画地为牢 5 金，金币足够）：被技能额度拒绝。
	var extra_skill: Dictionary = _flow.director.use_enhancement(MONKEY_ID, HUADI_ID, ALLY_ID)
	if bool(extra_skill.get("ok", false)):
		_fail("second action-consuming skill should be rejected")
		return
	if str(extra_skill.get("error_code", "")) != ProtectionShieldRulesScript.ERR_CANNOT_ACT:
		_fail("second action skill should be ERR_CANNOT_ACT, got %s"
			% str(extra_skill.get("error_code", "")))
		return
	if int(player.gold) != EXPECTED_GOLD \
		or not ProtectionShieldRulesScript.all_active_shields(state).is_empty():
		_fail("rejected second action skill must not spend gold or create shield")
		return
	print("LAN_SANTOU_HOST_ACTIONS pos=%s target_hp=%d gold=%d quotas=%s" % [
		str(monkey.pos), int(target.hp), int(player.gold), str(monkey.action_quotas),
	])


func _client_tick(state, delta: float) -> void:
	var monkey = state.find_unit(MONKEY_ID)
	var target = state.find_unit(ENEMY_TARGET_ID)

	if not _client_saw_sync and monkey != null and target != null \
		and monkey.moved_this_turn and int(monkey.attacks_made_this_turn) == 1 \
		and monkey.action_skill_used_this_turn and monkey.has_acted_this_turn \
		and monkey.is_stealthed() and int(monkey.active_stealth_turns()) == 3 \
		and int(target.hp) == TARGET_HP - MONKEY_ATTACK \
		and int(state.get_player("player").gold) == EXPECTED_GOLD:
		_client_saw_sync = true
		if monkey.action_quotas != ALL_QUOTAS:
			_fail("client action_quotas mismatch: %s" % str(monkey.action_quotas))
			return
		if not ActionRulesScript.uses_separate_quotas(monkey):
			_fail("client mirror should use separate quotas")
			return
		if ActionRulesScript.can_move(monkey) or ActionRulesScript.can_attack(monkey) \
			or ActionRulesScript.can_use_action_skill(monkey) or ActionRulesScript.can_act(monkey):
			_fail("client mirror should see all three quotas spent")
			return
		if int(monkey.hp) != 3:
			_fail("client mirror monkey hp mismatch: %d" % int(monkey.hp))
			return
		print("LAN_SANTOU_CLIENT_SAW_SYNC pos=%s target_hp=%d gold=%d quotas=%s" % [
			str(monkey.pos), int(target.hp),
			int(state.get_player("player").gold), str(monkey.action_quotas),
		])

	# 敌方回合：非拥有者（普通墨刀客）先移动（消耗默认唯一行动），再攻击应被拒。
	if _client_saw_sync and not _client_move_sent \
		and state.active_side == "enemy" and state.phase == "TURN_ACTIONS":
		var mover = state.find_unit(ENEMY_MOVER_ID)
		if mover == null:
			_fail("client enemy mover missing")
			return
		if mover.moved_this_turn or mover.has_acted_this_turn:
			_fail("client enemy mover should start fresh")
			return
		if not _flow._move_wiring.commit_move(ENEMY_MOVER_ID, ENEMY_MOVE_CELL):
			_fail("client enemy move command failed to send")
			return
		_client_move_sent = true
		print("LAN_SANTOU_CLIENT_MOVE_SENT")
		return

	if _client_move_sent and not _client_move_confirmed:
		var mover = state.find_unit(ENEMY_MOVER_ID)
		if mover != null and mover.pos == ENEMY_MOVE_CELL and mover.moved_this_turn \
			and mover.has_acted_this_turn and not _flow.is_pending():
			_client_move_confirmed = true
			if not _flow.request_attack_unit(ENEMY_MOVER_ID, ALLY_ID):
				_fail("client could not submit attack after move")
				return
			_client_attack_sent = true
			print("LAN_SANTOU_CLIENT_ATTACK_SENT")
		return

	if _client_attack_sent and not _client_attack_checked:
		_client_attack_wait += delta
		if _client_attack_wait > 0.8:
			_client_attack_checked = true
			var mover = state.find_unit(ENEMY_MOVER_ID)
			var ally = state.find_unit(ALLY_ID)
			if mover == null or ally == null:
				_fail("client enemy mover/ally missing after rejected attack")
				return
			if int(mover.attacks_made_this_turn) != 0:
				_fail("rejected default-rule attack must not record attacks_made")
				return
			if int(ally.hp) != ALLY_HP:
				_fail("rejected default-rule attack must not damage ally, hp=%d" % int(ally.hp))
				return
			if not mover.moved_this_turn or not mover.has_acted_this_turn:
				_fail("rejected attack must keep mover moved/acted state")
				return
			if _flow.is_pending():
				_fail("client pending flag should clear after resync snapshot")
				return
			print("LAN_SANTOU_CLIENT_SAW_DEFAULT_ACTION_REJECT")
			# 越权命令：敌方回合伪造使用/移动房主猴哥，房主应拒绝并回快照。
			if not NetSession.send_match_command("use_enhancement", {
				"caster": MONKEY_ID,
				"enhancement": HUADI_ID,
				"target": ALLY_ID,
			}):
				_fail("client could not send forged use_enhancement")
				return
			if not NetSession.send_match_command("move_unit", {
				"unit_id": MONKEY_ID,
				"to": {"col": 2, "row": 4},
			}):
				_fail("client could not send forged move_unit")
				return
			_client_forged_sent = true
		return

	if _client_forged_sent and not _client_forged_checked:
		_client_forged_wait += delta
		if _client_forged_wait > 0.8:
			_client_forged_checked = true
			var after_monkey = state.find_unit(MONKEY_ID)
			var after_ally = state.find_unit(ALLY_ID)
			if after_monkey == null or after_ally == null:
				_fail("client monkey/ally missing after forged commands")
				return
			if int(state.get_player("player").gold) != EXPECTED_GOLD:
				_fail("forged commands must not spend gold, got %d"
					% int(state.get_player("player").gold))
				return
			if after_monkey.pos != MONKEY_MOVE_CELL \
				or not after_monkey.is_stealthed() \
				or int(after_monkey.active_stealth_turns()) != 3:
				_fail("forged commands must not move or change host monkey")
				return
			if not ProtectionShieldRulesScript.all_active_shields(state).is_empty() \
				or ProtectionShieldRulesScript.is_shielded(after_ally):
				_fail("forged huadi must not create shield")
				return
			print("LAN_SANTOU_CLIENT_SAW_FORGED_REJECT")
			_flow._sync.on_end_turn_pressed()
			_client_ended = true
		return

	if _client_ended and not _client_reset_seen \
		and state.active_side == "player" and state.phase == "TURN_ACTIONS":
		var reset_monkey = state.find_unit(MONKEY_ID)
		if reset_monkey != null and not reset_monkey.moved_this_turn \
			and int(reset_monkey.attacks_made_this_turn) == 0 \
			and not reset_monkey.action_skill_used_this_turn:
			_client_reset_seen = true
			if reset_monkey.action_quotas != ALL_QUOTAS:
				_fail("client quotas must persist across turns: %s"
					% str(reset_monkey.action_quotas))
				return
			if not ActionRulesScript.uses_separate_quotas(reset_monkey) \
				or not ActionRulesScript.can_move(reset_monkey) \
				or not ActionRulesScript.can_attack(reset_monkey) \
				or not ActionRulesScript.can_use_action_skill(reset_monkey) \
				or not ActionRulesScript.can_act(reset_monkey):
				_fail("client new turn should restore all three quotas")
				return
			if int(ActionRulesScript.attacks_left(reset_monkey)) != 1:
				_fail("client new turn should restore 1 attack")
				return
			if int(reset_monkey.active_stealth_turns()) != 2:
				_fail("client stealth should tick 3->2, got %d"
					% int(reset_monkey.active_stealth_turns()))
				return
			var final_target = state.find_unit(ENEMY_TARGET_ID)
			if final_target == null or int(final_target.hp) != TARGET_HP - MONKEY_ATTACK:
				_fail("client target hp should remain %d" % (TARGET_HP - MONKEY_ATTACK))
				return
			if int(state.get_player("player").gold) != TURN_START_GOLD:
				_fail("client gold should reset to %d on player turn start, got %d"
					% [TURN_START_GOLD, int(state.get_player("player").gold)])
				return
			print("LAN_SANTOU_CLIENT_SAW_RESET quotas=%s stealth=%d" % [
				str(reset_monkey.action_quotas), int(reset_monkey.active_stealth_turns()),
			])

	if _client_reset_seen:
		_client_reset_wait += delta
		if _client_reset_wait > 0.8:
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
	print("LAN_SANTOU_READY role=%s local_side=%s" % [_role, str(NetSession.local_side)])


func _add_units(state) -> void:
	var config = get_node_or_null("/root/ConfigDB")
	if config == null:
		_fail("ConfigDB missing for santou setup")
		return
	var player = state.get_player("player")
	player.gold = INITIAL_GOLD

	var monkey = BattleUnitScript.new()
	monkey.setup_from_data(
		MONKEY_ID, "monkey_king", config.get_piece("monkey_king"),
		"player", MONKEY_CELL, 1
	)
	monkey.entry_seq = state.next_entry_seq()
	monkey.entered_board_this_turn = false
	monkey.summoned_this_turn = false
	monkey.set_enhancements([SANTOU_ID, YINSHEN_ID, HUADI_ID])
	var abilities := {
		SANTOU_ID: config.get_ability(SANTOU_ID),
		YINSHEN_ID: config.get_ability(YINSHEN_ID),
		HUADI_ID: config.get_ability(HUADI_ID),
	}
	# 与筋斗云获得/部署恢复一致：通过通用强化挂接启用 action_quotas。
	EnhancementRulesScript.apply_traits(monkey, monkey.enhancements, abilities)
	player.add_unit(monkey)
	state.board.place(MONKEY_ID, MONKEY_CELL)
	if not ActionRulesScript.uses_separate_quotas(monkey):
		_fail("fixture failed to enable santou action_quotas")
		return

	var ally = BattleUnitScript.new()
	ally.setup_from_data(
		ALLY_ID, "ink_blade", config.get_piece("ink_blade"),
		"player", ALLY_CELL, 1
	)
	ally.entry_seq = state.next_entry_seq()
	ally.entered_board_this_turn = false
	ally.summoned_this_turn = false
	ally.max_hp = ALLY_HP
	ally.hp = ALLY_HP
	player.add_unit(ally)
	state.board.place(ALLY_ID, ALLY_CELL)

	var target = BattleUnitScript.new()
	target.setup_from_data(
		ENEMY_TARGET_ID, "ink_blade", config.get_piece("ink_blade"),
		"enemy", ENEMY_TARGET_CELL, 1
	)
	target.entry_seq = state.next_entry_seq()
	target.entered_board_this_turn = false
	target.summoned_this_turn = false
	target.max_hp = TARGET_HP
	target.hp = TARGET_HP
	state.get_player("enemy").add_unit(target)
	state.board.place(ENEMY_TARGET_ID, ENEMY_TARGET_CELL)

	var mover = BattleUnitScript.new()
	mover.setup_from_data(
		ENEMY_MOVER_ID, "ink_blade", config.get_piece("ink_blade"),
		"enemy", ENEMY_MOVER_CELL, 1
	)
	mover.entry_seq = state.next_entry_seq()
	mover.entered_board_this_turn = false
	mover.summoned_this_turn = false
	mover.max_hp = ALLY_HP
	mover.hp = ALLY_HP
	state.get_player("enemy").add_unit(mover)
	state.board.place(ENEMY_MOVER_ID, ENEMY_MOVER_CELL)


func _ok(state, role: String) -> void:
	if _done:
		return
	_done = true
	var monkey = state.find_unit(MONKEY_ID)
	print("LAN_SANTOU_OK role=%s active=%s pos=%s gold=%d quotas=%s skill_used=%s stealth=%d" % [
		role,
		state.active_side,
		str(monkey.pos) if monkey != null else "missing",
		int(state.get_player("player").gold),
		str(monkey.action_quotas) if monkey != null else "missing",
		str(monkey.action_skill_used_this_turn) if monkey != null else "missing",
		int(monkey.active_stealth_turns()) if monkey != null else -1,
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
		and _santou_state_complete(_flow.director.state):
		_ok(_flow.director.state, _role)
		return
	_fail(reason)


func _santou_state_complete(state) -> bool:
	var monkey = state.find_unit(MONKEY_ID)
	var target = state.find_unit(ENEMY_TARGET_ID)
	return monkey != null and target != null \
		and state.active_side == "player" \
		and not monkey.moved_this_turn \
		and int(monkey.attacks_made_this_turn) == 0 \
		and not monkey.action_skill_used_this_turn \
		and ActionRulesScript.uses_separate_quotas(monkey) \
		and monkey.action_quotas == ALL_QUOTAS \
		and int(target.hp) == TARGET_HP - MONKEY_ATTACK \
		and int(state.get_player("player").gold) == TURN_START_GOLD \
		and ProtectionShieldRulesScript.all_active_shields(state).is_empty()


func _fail(message: String) -> void:
	if _done:
		return
	_done = true
	printerr("LAN_SANTOU_FAIL role=%s: %s" % [_role, message])
	NetSession.leave_session()
	get_tree().quit(1)


func _read_arg(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(key + "="):
			return arg.substr(key.length() + 1)
	return fallback
