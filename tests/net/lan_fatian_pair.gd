extends Node

## 局域网猴哥 3★ 强化「法天象地」双进程协议验收（format 27，含持定海神针场景）：
##   godot --headless --path . res://tests/net/lan_fatian_pair.tscn -- --role=host
##   godot --headless --path . res://tests/net/lan_fatian_pair.tscn -- --role=client --delay=1.0
## 2026-12-20 实测反馈变更（decisions/0040）：施法者持定海神针，房主展开写入
## format 26 的 units[].fatian.attack_radius=4（含宝器有效射程），客机按快照有效值
## 算攻击高亮/命中得 72 格、不本地叠加宝器（form 无 base_attack_radius）、不预测/不回滚。
## 期望：无新命令（复用 use_enhancement、无 target，释放/变回由房主按当前形态判定）：
##   1) 房主猴哥获得法天象地强化，释放前套画地为牢护罩；释放（前置 3×3 内圈 8 格全空）
##      → 护罩破裂（shield_ended reason=fatian_form）+ fatian_cast（shield_broken=true）；
##   2) 客机快照见 format 25/26 字段结构相同的公开字段：units[].fatian.active=true / center / mult，
##      board_cells 9 格同 unit_id + fatian 标记；客机只读镜像，不本地执行规则；
##   3) 客机按 fatian_seq 增长逐条收到 fatian_visual_requested（cast/move/revert 三条不漏播）；
##   4) 整片移动（中心平移 1 格，fatian_move）→ 客机快照中心/占位随行；
##   5) 同一按钮变回 1×1（fatian_revert）→ 客机见 9 格释放；
##   6) 敌方回合客机用 rng=1 普通棋子攻击法天象地，target_cell=玩家点的 footprint 格
##      (3,4)（距中心切比雪夫 2，只有按该格判射程才合法）；房主公开攻击事件带同一格，
##      客机按事件在该格播攻击动画（dmg 反推亦按该格判射程）、不本地执行规则；
##   7) 敌方回合客机伪造 use_enhancement（带伪造 gold/active/fatian 字段）与 move_unit
##      被房主拒绝并回权威快照，不扣金/不改形态/不加事件；
##   8) 断线 v1 不重连：客机先退出、房主按权威状态完成即通过。
## 打印 LAN_FATIAN_OK。

const DEFAULT_PORT := 27038
const TIMEOUT := 60.0
const FLOW_SCRIPT := preload("res://scripts/match/online_turn_flow.gd")
const BOARD_SCRIPT := preload("res://scripts/board.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const FatianRulesScript := preload("res://core/rules/fatian_rules.gd")
const FatianDataScript := preload("res://core/rules/fatian_rules_data.gd")
const AttackRulesScript := preload("res://core/rules/attack_rules.gd")
const TargetingRulesScript := preload("res://core/rules/targeting_rules.gd")
const ProtectionShieldRulesScript := preload("res://core/rules/protection_shield_rules.gd")
const SnapshotFormatScript := preload("res://core/net/match_snapshot_format.gd")

const FATIAN_ID := "monkey_enhance_fatiang"
const HUADI_ID := "monkey_enhance_huadi"
const TREASURE_ID := "dinghai_shenzhen"
const P_FATIAN := "player_fatian"
## rng=1 敌方普通棋子：位于 (3,3)，只够到法天象地 footprint 的 (3,4)，
## 距中心 (3,5) 切比雪夫 2 打不到——用来验证「按玩家点的 footprint 格判射程」。
const E_ATTACKER := "enemy_melee"
const ATTACK_CELL := Vector2i(3, 4)

## 中心格 3×3（列 2–4 / 行 4–6）与移动后 3×3（列 3–5 / 行 4–6）重叠 6 格，
## 仅自身可覆盖；棋盘无其它单位/地面宝器，故内圈 8 格全可踩、移动合法。
const CENTER := Vector2i(3, 5)
const MOVE_TO := Vector2i(4, 5)
const INITIAL_GOLD := 100

## coder-ui 表现入口替身：验证「每条公开事件逐条调用」，不依赖完整 main 场景。
class FatianSpy:
	var events: Array = []
	func on_fatian_visual(events_in: Array) -> void:
		for raw in events_in:
			events.append((raw as Dictionary).duplicate(true))


var _role := "host"
var _elapsed := 0.0
var _since_start := 0.0
var _done := false
var _starting := false
var _flow = null
var _board = null

# 房主阶段
var _host_setup := false
var _host_shield := false
var _host_cast := false
var _host_end1 := false
var _host_move := false
var _host_end2 := false
var _host_revert := false
var _host_end3 := false
var _host_next_wait := 0.0
var _host_finish_wait := 0.0
var _host_attack_checked := false

# 客机阶段
var _client_attacked := false
var _client_attack_checked := false
var _client_attack_wait := 0.0
var _client_attack_visuals: Array = []
var _client_saw_attack_event := false
var _client_saw_setup := false
var _client_saw_shield := false
var _client_saw_cast := false
var _client_forged := false
var _client_forged_wait := 0.0
var _client_rejection_checked := false
var _client_end1 := false
var _client_saw_move := false
var _client_end2 := false
var _client_saw_revert := false
var _client_saw_format25 := false
var _client_saw_format26 := false
var _client_visual_events: Array = []
var _fatian_spy = null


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
		var result: Dictionary = NetSession.host_lan(port, "法天象地测试房")
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "host failed")))
			return
		print("LAN_FATIAN_HOST_READY port=%d" % port)
	else:
		await get_tree().create_timer(delay).timeout
		var result: Dictionary = NetSession.join_lan("127.0.0.1", port)
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "client failed")))
			return
		print("LAN_FATIAN_CLIENT_JOINED")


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


# ---------------------------------------------------------------------------
# 房主：构造权威状态，释放/移动/变回由 MatchDirector/FatianRules 结算并广播快照
# ---------------------------------------------------------------------------

func _host_tick(state, delta: float) -> void:
	if not _host_setup and _since_start > 1.2:
		_host_setup = true
		_add_unit(state)
		_broadcast()
		print("LAN_FATIAN_HOST_SETUP center=%s" % str(CENTER))
		return

	if _host_setup and not _host_shield and _since_start > 1.8:
		_host_shield = true
		_inject_shield(state)
		_broadcast()
		print("LAN_FATIAN_HOST_SHIELD")
		return

	if _host_shield and not _host_cast and _since_start > 2.4:
		_host_cast = true
		_host_check_and_cast(state)
		return

	if _host_cast and not _host_end1 and _since_start > 3.0:
		_host_end1 = true
		_flow._on_end_turn_pressed()
		if state.active_side != "enemy":
			_fail("host end turn should switch to enemy")
			return
		print("LAN_FATIAN_HOST_END_TURN_1")
		return

	if _host_end1 and not _host_move and state.active_side == "player" \
		and state.phase == "TURN_ACTIONS":
		_host_next_wait += delta
		if _host_next_wait > 0.5:
			_host_next_wait = 0.0
			# 敌方按 footprint 格攻击已由房主执行：公开攻击事件须保真携带该格。
			if not _host_attack_checked:
				_host_attack_checked = true
				var raw_seq := SnapshotFormatScript.attack_seq_of(state)
				var raw_events := SnapshotFormatScript.attack_events_of(state)
				if raw_seq != 1 or raw_events.is_empty():
					_fail("host attack_event missing (attack_seq=%s)" % str(raw_seq))
					return
				var ev: Dictionary = raw_events[0]
				if str(ev.get("attacker_id", "")) != E_ATTACKER \
					or str(ev.get("target_id", "")) != P_FATIAN:
					_fail("host attack_event ids mismatch: %s" % str(ev))
					return
				# 房主权威态的逻辑层事件 target_cell 是 Vector2i（客机镜像快照里是字典）。
				var cell = ev.get("target_cell", null)
				var cell_vec := Vector2i(-1, -1)
				if typeof(cell) == TYPE_VECTOR2I:
					cell_vec = cell
				elif typeof(cell) == TYPE_DICTIONARY:
					cell_vec = Vector2i(
						int((cell as Dictionary).get("col", -1)),
						int((cell as Dictionary).get("row", -1))
					)
				if cell_vec != ATTACK_CELL:
					_fail("host attack_event target_cell must be clicked footprint cell: %s" % str(cell))
					return
				var caster = state.find_unit(P_FATIAN)
				if caster == null or caster.hp >= caster.max_hp:
					_fail("host fatian caster should have taken attack damage")
					return
				print("LAN_FATIAN_HOST_ATTACK_EVENT cell=%s" % str(ATTACK_CELL))
			_host_move = true
			var result: Dictionary = _flow.director.move_unit(P_FATIAN, MOVE_TO)
			if not bool(result.get("ok", false)):
				_fail("host fatian move failed: %s" % str(result.get("error_code", "")))
				return
			var unit = state.find_unit(P_FATIAN)
			if unit == null or unit.pos != MOVE_TO \
				or state.board.footprint_of(P_FATIAN).size() != 9:
				_fail("host fatian move should relocate 9-cell footprint to %s" % str(MOVE_TO))
				return
			if int(state.fatian_seq) != 2 or state.fatian_events.is_empty() \
				or str((state.fatian_events[0] as Dictionary).get("type", "")) != "fatian_move":
				_fail("host fatian_move event missing")
				return
			_broadcast()
			print("LAN_FATIAN_HOST_MOVED to=%s" % str(MOVE_TO))
		return

	if _host_move and not _host_end2:
		_host_end2 = true
		_flow._on_end_turn_pressed()
		print("LAN_FATIAN_HOST_END_TURN_2")
		return

	if _host_end2 and not _host_revert and state.active_side == "player" \
		and state.phase == "TURN_ACTIONS":
		_host_next_wait += delta
		if _host_next_wait > 0.5:
			_host_next_wait = 0.0
			_host_revert = true
			if not _flow.request_use_enhancement(P_FATIAN, FATIAN_ID):
				_fail("host fatian revert request failed")
				return
			var unit = state.find_unit(P_FATIAN)
			if unit == null or FatianRulesScript.is_active(unit) \
				or state.board.footprint_of(P_FATIAN).size() != 1:
				_fail("host fatian revert should collapse to one cell")
				return
			if int(state.fatian_seq) != 3 or state.fatian_events.is_empty() \
				or str((state.fatian_events[0] as Dictionary).get("type", "")) != "fatian_revert":
				_fail("host fatian_revert event missing")
				return
			print("LAN_FATIAN_HOST_REVERTED footprint=1")
		return

	if _host_revert and not _host_end3:
		_host_end3 = true
		_flow._on_end_turn_pressed()
		print("LAN_FATIAN_HOST_END_TURN_3")
		return

	if _host_end3:
		_host_finish_wait += delta
		if _host_finish_wait > 0.8 and _host_state_complete(state):
			_ok(state, "host")


func _host_check_and_cast(state) -> void:
	var player = state.get_player("player")
	var gold_before := int(player.gold)
	var unit = state.find_unit(P_FATIAN)
	if unit == null:
		_fail("host fatian caster missing")
		return

	# 非法释放①：召唤失调 —— 拒绝、不扣金、不耗行动、不记事件。
	unit.entered_board_this_turn = true
	var sick: Dictionary = _flow.director.use_enhancement(P_FATIAN, FATIAN_ID)
	unit.entered_board_this_turn = false
	if bool(sick.get("ok", false)):
		_fail("summoning-sick fatian cast must be rejected")
		return

	# 非法释放②：金币不足 —— 拒绝、不扣金、不耗行动、不记事件。
	player.gold = 0
	var poor: Dictionary = _flow.director.use_enhancement(P_FATIAN, FATIAN_ID)
	player.gold = gold_before
	if bool(poor.get("ok", false)):
		_fail("insufficient-gold fatian cast must be rejected")
		return
	if unit.has_acted_this_turn or int(state.fatian_seq) != 0 \
		or int(player.gold) != gold_before:
		_fail("failed casts must not change gold/action/fatian state")
		return

	# 正常释放：3 金 + 行动，护罩破裂 + 九宫占位。
	if not _flow.request_use_enhancement(P_FATIAN, FATIAN_ID):
		_fail("host request_use_enhancement failed")
		return
	if not FatianRulesScript.is_active(unit) \
		or state.board.footprint_of(P_FATIAN).size() != 9:
		_fail("host fatian cast should produce 9-cell footprint")
		return
	# format 26：房主按宝器写入有效攻击半径 4（base_attack_radius 仅房主内部、不入快照）。
	if int((unit.fatian_form as Dictionary).get("attack_radius", 0)) != 4 \
		or int((unit.fatian_form as Dictionary).get("base_attack_radius", 0)) != 3:
		_fail("host fatian form must carry effective radius 4 + base 3 with treasure")
		return
	if int(player.gold) != gold_before - 3:
		_fail("fatian cast should cost 3 gold, gold=%d" % int(player.gold))
		return
	if int(state.fatian_seq) != 1 or state.fatian_events.is_empty():
		_fail("host fatian_cast event missing")
		return
	var cast_event: Dictionary = state.fatian_events[0]
	if str(cast_event.get("type", "")) != "fatian_cast" \
		or not bool(cast_event.get("shield_broken", false)) \
		or int(cast_event.get("mult", 0)) != 5 \
		or (cast_event.get("cells", []) as Array).size() != 9 \
		or not (cast_event.get("center", null) is Dictionary):
		_fail("host fatian_cast event shape mismatch: %s" % str(cast_event))
		return
	if ProtectionShieldRulesScript.is_shielded(unit):
		_fail("host pre-cast shield must break on fatian form")
		return
	if int(state.shield_seq) < 1 or state.shield_events.is_empty() \
		or str((state.shield_events[0] as Dictionary).get("reason", "")) != "fatian_form":
		_fail("host shield_ended reason=fatian_form missing")
		return
	# 同回合再次释放（已处于形态）由房主按当前形态分派为变回；但本回合行动已消耗 → 拒绝。
	var again: Dictionary = _flow.director.use_enhancement(P_FATIAN, FATIAN_ID)
	if bool(again.get("ok", false)) or int(state.fatian_seq) != 1 \
		or int(player.gold) != gold_before - 3:
		_fail("same-turn second fatian command must be rejected (action consumed)")
		return
	print("LAN_FATIAN_HOST_CAST seq=1 shield_broken cells=9 gold=%d" % int(player.gold))


func _add_unit(state) -> void:
	var config = get_node_or_null("/root/ConfigDB")
	if config == null:
		_fail("ConfigDB missing for fatian setup")
		return
	var unit = BattleUnitScript.new()
	unit.setup_from_data(
		P_FATIAN, "monkey_king", config.get_piece("monkey_king"), "player", CENTER, 3
	)
	unit.entry_seq = state.next_entry_seq()
	unit.entered_board_this_turn = false
	unit.summoned_this_turn = false
	unit.set_enhancements([FATIAN_ID])
	# 持定海神针（format 26 攻击吃宝器射程 R=3→4）；宝器形态内不挂起（decisions/0040）。
	unit.equip_treasure(TREASURE_ID)
	state.get_player("player").add_unit(unit)
	state.get_player("player").gold = INITIAL_GOLD
	if not state.board.place(P_FATIAN, CENTER):
		_fail("host could not place fatian caster at %s" % str(CENTER))
		return
	# 前置：内圈 8 格（C+d）全空。
	var ring: Array[Vector2i] = FatianDataScript.ring_cells(CENTER, 1)
	for cell in ring:
		if state.board.is_occupied(cell):
			_fail("fatian inner ring must be clear, found %s" % str(cell))
			return

	# 敌方 rng=1 普通棋子：用于「敌人打法天象地按悬停格判射程」场景。
	var enemy = BattleUnitScript.new()
	enemy.setup_from_data(
		E_ATTACKER, "ink_blade", {
			"stats": {"hp": 20, "atk": 2, "mov": 1, "rng": 1},
			"attack_pattern": "orthogonal", "rarity": 1,
			"abilities": ["basic_attack"],
		},
		"enemy", Vector2i(3, 3), 1
	)
	enemy.entry_seq = state.next_entry_seq()
	enemy.entered_board_this_turn = false
	enemy.summoned_this_turn = false
	state.get_player("enemy").add_unit(enemy)
	if not state.board.place(E_ATTACKER, Vector2i(3, 3)):
		_fail("host could not place enemy melee attacker")
		return


## 直接注入一条公开护罩（等价于快照恢复），用于验证护罩互斥 B9：
## 施法前已套罩 → 变法天象地时罩破裂（reason fatian_form）。
func _inject_shield(state) -> void:
	var info := {
		"caster_id": "test_shield_caster",
		"side": "player",
		"owner_side": "player",
		"target_id": P_FATIAN,
		"target_side": "player",
		"cell": CENTER,
		"remaining_turns": 3,
		"max_turns": 5,
		"is_hero_shield": false,
		"enhancement_id": HUADI_ID,
	}
	if not ProtectionShieldRulesScript.restore_shield(state, info):
		_fail("host could not inject pre-cast shield")
		return
	var unit = state.find_unit(P_FATIAN)
	if unit == null or not ProtectionShieldRulesScript.is_shielded(unit):
		_fail("pre-cast shield not active on fatian caster")


func _broadcast() -> void:
	_flow._broadcast_snapshot()
	_flow._refresh()


func _host_state_complete(state) -> bool:
	var unit = state.find_unit(P_FATIAN)
	# 变回 0 金，且自己回合开始会重置金币，故最终金币不再断言；
	# 释放扣 3 金已在 cast 阶段（房主/客机）双方断言。
	return int(state.fatian_seq) == 3 \
		and unit != null and not FatianRulesScript.is_active(unit) \
		and unit.pos == MOVE_TO \
		and state.board.footprint_of(P_FATIAN).size() == 1


# ---------------------------------------------------------------------------
# 客机：只读公开快照 + 公开事件回放（不本地结算 ×5 / 不预测 / 不回滚）
# ---------------------------------------------------------------------------

func _on_snapshot_received(snapshot: Dictionary) -> void:
	var format := int(snapshot.get("format", 0))
	if format >= 25:
		_client_saw_format25 = true
		if not snapshot.has("fatian_seq") \
			or typeof(snapshot.get("fatian_events")) != TYPE_ARRAY \
			or typeof(snapshot.get("board_cells")) != TYPE_ARRAY:
			_fail("format 25/26 snapshot missing fatian_seq/fatian_events/board_cells")
			return
		# board_cells 逐格占用表：每格 {col,row,unit_id,fatian}。
		for raw in (snapshot.get("board_cells", []) as Array):
			if typeof(raw) != TYPE_DICTIONARY:
				continue
			var cell: Dictionary = raw
			if not cell.has("col") or not cell.has("row") \
				or not cell.has("unit_id") or not cell.has("fatian"):
				_fail("format 25/26 board_cells entry shape mismatch: %s" % str(cell))
				return
		if format >= 26:
			_client_saw_format26 = true
		# format 27：公开攻击事件含 target_cell（玩家点的 footprint 格，无隐藏信息）。
		if format >= 27:
			if not snapshot.has("attack_seq") \
				or typeof(snapshot.get("attack_events")) != TYPE_ARRAY:
				_fail("format 27 snapshot missing attack_seq/attack_events")
				return
			for raw in (snapshot.get("attack_events", []) as Array):
				if typeof(raw) != TYPE_DICTIONARY:
					continue
				var ev: Dictionary = raw
				if not ev.has("attacker_id") or not ev.has("target_id") \
					or typeof(ev.get("target_cell")) != TYPE_DICTIONARY:
					_fail("format 27 attack_event shape mismatch: %s" % str(ev))
					return
	var units = snapshot.get("units", [])
	if typeof(units) != TYPE_ARRAY:
		return
	for entry in units:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var data: Dictionary = entry
		if str(data.get("id", "")) != P_FATIAN:
			continue
		if not data.has("fatian") or typeof(data.get("fatian")) != TYPE_DICTIONARY:
			_fail("format 25/26 unit missing public fatian field")
			return
		var fatian: Dictionary = data.get("fatian")
		if not fatian.has("active") or not fatian.has("center") \
			or not fatian.has("mult"):
			_fail("format 25/26 units[].fatian shape mismatch: %s" % str(fatian))
			return
		# format 26：房主写入含宝器有效射程值；客机只读，不带 base_attack_radius。
		if format >= 26 and bool(fatian.get("active", false)):
			if int(fatian.get("attack_radius", 0)) != 4:
				_fail("format 26 snapshot attack_radius should be 4 (treasure), got %s"
					% str(fatian.get("attack_radius")))
				return
			if fatian.has("base_attack_radius"):
				_fail("base_attack_radius must not be in client snapshot")
				return


func _on_fatian_visual(events: Array) -> void:
	if _fatian_spy != null:
		_fatian_spy.on_fatian_visual(events)
	for raw in events:
		_client_visual_events.append((raw as Dictionary).duplicate(true))


## 客机按公开攻击事件回放：末参 target_cell = 玩家点的 footprint 格（Vector2i），
## 哨兵 Vector2i(-1,-1) 表示旧快照无事件、按中心格回退（本场景不应出现）。
func _on_attack_visual(
	attacker_id: String, target_id: String, damage: int, ranged: bool, _bonus: int,
	attack_fx: String, true_damage: bool, target_cell: Vector2i
) -> void:
	_client_attack_visuals.append({
		"attacker": attacker_id, "target": target_id, "damage": damage,
		"ranged": ranged, "attack_fx": attack_fx, "true_damage": true_damage,
		"target_cell": target_cell,
	})
	print("LAN_FATIAN_CLIENT_ATTACK_VISUAL_CB attacker=%s target=%s dmg=%d cell=%s" % [
		attacker_id, target_id, damage, str(target_cell)
	])


func _client_tick(state, delta: float) -> void:
	var unit = state.find_unit(P_FATIAN)
	if not _client_saw_setup and unit != null and unit.has_enhancement(FATIAN_ID):
		_client_saw_setup = true
		if not _client_saw_format25:
			_fail("client never saw format 25/26 snapshot fields")
			return
		print("LAN_FATIAN_CLIENT_SAW_SETUP format25=%s" % str(_client_saw_format25))

	if _client_saw_setup and not _client_saw_shield and unit != null \
		and ProtectionShieldRulesScript.is_shielded(unit):
		_client_saw_shield = true
		print("LAN_FATIAN_CLIENT_SAW_SHIELD")

	if _client_saw_shield and not _client_saw_cast and unit != null \
		and FatianRulesScript.is_active(unit):
		_client_saw_cast = true
		if not _client_check_footprint(state, CENTER):
			_fail("client should mirror 9 cells around center")
			return
		if int(state.fatian_seq) != 1 or state.fatian_events.is_empty():
			_fail("client should see fatian_seq 1 and cast event")
			return
		var cast_event: Dictionary = state.fatian_events[0]
		if str(cast_event.get("type", "")) != "fatian_cast" \
			or not bool(cast_event.get("shield_broken", false)):
			_fail("client cast event should carry shield_broken: %s" % str(cast_event))
			return
		if ProtectionShieldRulesScript.is_shielded(unit):
			_fail("client should see pre-cast shield broken")
			return
		if int(state.shield_seq) < 1 or state.shield_events.is_empty() \
			or str((state.shield_events[0] as Dictionary).get("reason", "")) != "fatian_form":
			_fail("client should see shield_ended reason=fatian_form")
			return
		if not _has_visual_type("fatian_cast"):
			_fail("client did not receive fatian_visual_requested for cast")
			return
		if int(state.get_player("player").gold) != INITIAL_GOLD - 3:
			_fail("client should mirror 3 gold spent")
			return
		# format 26：客机按快照有效 attack_radius=4 算高亮/命中，不本地叠加宝器。
		if not _client_saw_format26:
			_fail("client never saw format 26 snapshot")
			return
		if str(unit.treasure_id) != TREASURE_ID:
			_fail("client should mirror equipped treasure")
			return
		var form: Dictionary = unit.fatian_form
		if int(form.get("attack_radius", 0)) != 4 or form.has("base_attack_radius"):
			_fail("client form must be snapshot radius 4 without base_attack_radius: %s" % str(form))
			return
		var config = get_node_or_null("/root/ConfigDB")
		var treasures: Dictionary = config.treasures if config != null else {}
		if TargetingRulesScript.attack_cells(unit, treasures).size() != 72:
			_fail("client attack cells must be 72 from snapshot radius 4 (no double count)")
			return
		var with_t: int = AttackRulesScript.attack_range_cells(state, unit, treasures).size()
		var without_t: int = AttackRulesScript.attack_range_cells(state, unit, {}).size()
		if with_t != without_t or with_t <= 0:
			_fail("client highlight must not double-count treasure (%d vs %d)" % [with_t, without_t])
			return
		print("LAN_FATIAN_CLIENT_SAW_CAST seq=1 cells=9 shield_broken radius=4 attack=72")

	# 敌方回合：客机（enemy）用 rng=1 普通棋子攻击法天象地，target_cell = 玩家点的
	# footprint 格 (3,4)（距中心 (3,5) 切比雪夫 2，只有按该格判射程才合法）。
	# 走完整命令通道：客机发 attack_unit → 房主 core 校验执行 → 公开事件带同一格广播。
	if _client_saw_cast and not _client_attacked and state.active_side == "enemy":
		_client_attacked = true
		if state.find_unit(E_ATTACKER) == null:
			_fail("client mirror missing enemy melee attacker")
			return
		if not _flow.request_attack_unit(E_ATTACKER, P_FATIAN, ATTACK_CELL):
			_fail("client could not send footprint-cell attack_unit")
			return
		print("LAN_FATIAN_CLIENT_ATTACK_SENT cell=%s" % str(ATTACK_CELL))
		return

	# 收到公开攻击事件后，客机按事件同一格回放攻击动画（不本地执行规则）。
	if _client_attacked and not _client_attack_checked:
		_client_attack_wait += delta
		if _client_attack_wait > 0.8:
			_client_attack_checked = true
			if _client_attack_visuals.size() != 1:
				_fail("client expected exactly one attack visual, got %d"
					% _client_attack_visuals.size())
				return
			var got: Dictionary = _client_attack_visuals[0]
			if str(got.get("attacker", "")) != E_ATTACKER \
				or str(got.get("target", "")) != P_FATIAN:
				_fail("client attack visual ids mismatch: %s" % str(got))
				return
			if got.get("target_cell") != ATTACK_CELL:
				_fail("client must play attack on clicked footprint cell, got %s"
					% str(got.get("target_cell")))
				return
			var raw_seq := SnapshotFormatScript.attack_seq_of(state)
			var raw_events := SnapshotFormatScript.attack_events_of(state)
			if raw_seq != 1 or raw_events.is_empty():
				_fail("client missing public attack_event (attack_seq=%s)" % str(raw_seq))
				return
			var cell = (raw_events[0] as Dictionary).get("target_cell", null)
			if typeof(cell) != TYPE_DICTIONARY \
				or int((cell as Dictionary).get("col", -1)) != ATTACK_CELL.x \
				or int((cell as Dictionary).get("row", -1)) != ATTACK_CELL.y:
				_fail("client attack_event target_cell not clicked cell: %s" % str(cell))
				return
			_client_saw_attack_event = true
			print("LAN_FATIAN_CLIENT_ATTACK_VISUAL cell=%s seq=1" % str(ATTACK_CELL))
			return

	# 敌方回合：客机伪造 use_enhancement（带伪造 gold/active/fatian 字段）与 move_unit。
	# parser 只取 caster/enhancement/target；sender 归属 + caster.side==active_side 双重拦截。
	if _client_attack_checked and not _client_forged and state.active_side == "enemy":
		_client_forged = true
		if not NetSession.send_match_command("use_enhancement", {
			"caster": P_FATIAN,
			"enhancement": FATIAN_ID,
			"gold": 9999,
			"active": false,
			"fatian": {"active": false},
		}):
			_fail("client could not send forged use_enhancement")
			return
		if not NetSession.send_match_command("move_unit", {
			"unit_id": P_FATIAN,
			"to": {"col": 0, "row": 0},
		}):
			_fail("client could not send forged move_unit")
			return
		print("LAN_FATIAN_CLIENT_FORGED_SENT")
		return

	if _client_forged and not _client_rejection_checked:
		_client_forged_wait += delta
		if _client_forged_wait > 0.8:
			_client_rejection_checked = true
			if unit == null or not FatianRulesScript.is_active(unit) or unit.pos != CENTER:
				_fail("forged commands must not revert/move host fatian form")
				return
			if int(state.fatian_seq) != 1:
				_fail("forged commands must not add fatian event")
				return
			if int(state.get_player("player").gold) != INITIAL_GOLD - 3:
				_fail("forged commands must not change gold")
				return
			print("LAN_FATIAN_CLIENT_SAW_REJECTION")
			_client_end1 = true
			_flow._sync.on_end_turn_pressed()
		return

	# 房主整片移动后（回到玩家回合），客机按公开事件镜像中心与九宫。
	if _client_rejection_checked and not _client_saw_move and unit != null \
		and FatianRulesScript.is_active(unit) and unit.pos == MOVE_TO:
		_client_saw_move = true
		if not _client_check_footprint(state, MOVE_TO):
			_fail("client should mirror moved 9-cell footprint")
			return
		if int(state.fatian_seq) != 2 or state.fatian_events.is_empty() \
			or str((state.fatian_events[0] as Dictionary).get("type", "")) != "fatian_move":
			_fail("client should see fatian_move event")
			return
		if not _has_visual_type("fatian_move"):
			_fail("client did not receive fatian_visual_requested for move")
			return
		print("LAN_FATIAN_CLIENT_SAW_MOVE to=%s" % str(MOVE_TO))
		return

	if _client_saw_move and not _client_end2 and state.active_side == "enemy":
		_client_end2 = true
		_flow._sync.on_end_turn_pressed()
		print("LAN_FATIAN_CLIENT_END_TURN_2")
		return

	# 房主变回后，客机见 9 格释放、形态关闭、第三条事件。
	if _client_end2 and not _client_saw_revert and unit != null \
		and not FatianRulesScript.is_active(unit) and int(state.fatian_seq) == 3:
		_client_saw_revert = true
		if state.board.footprint_of(P_FATIAN).size() != 1 or unit.pos != MOVE_TO:
			_fail("client should see footprint collapsed to one cell at %s" % str(MOVE_TO))
			return
		if state.fatian_events.is_empty() \
			or str((state.fatian_events[0] as Dictionary).get("type", "")) != "fatian_revert":
			_fail("client should see fatian_revert event")
			return
		if not _has_visual_type("fatian_revert"):
			_fail("client did not receive fatian_visual_requested for revert")
			return
		if _fatian_spy == null or _fatian_spy.events.size() != 3:
			_fail("client should dispatch exactly 3 public fatian events, got %d"
				% (_fatian_spy.events.size() if _fatian_spy != null else -1))
			return
		print("LAN_FATIAN_CLIENT_SAW_REVERT events=3")
		_ok(state, "client")


func _client_check_footprint(state, center: Vector2i) -> bool:
	var footprint: Array = state.board.footprint_of(P_FATIAN)
	if footprint.size() != 9:
		return false
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var cell := center + Vector2i(dx, dy)
			if not footprint.has(cell) or state.board.unit_at(cell) != P_FATIAN:
				return false
	return true


func _has_visual_type(event_type: String) -> bool:
	for raw in _client_visual_events:
		var event: Dictionary = raw
		if str(event.get("type", "")) == event_type:
			return true
	return false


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
		_fatian_spy = FatianSpy.new()
		_flow.fatian_visual_requested.connect(_on_fatian_visual)
		_flow.attack_visual_requested.connect(_on_attack_visual)
	if not _flow.setup(_board):
		_fail("online turn flow setup failed")
		return
	_since_start = 0.0
	print("LAN_FATIAN_READY role=%s local_side=%s" % [_role, str(NetSession.local_side)])


func _ok(state, role: String) -> void:
	if _done:
		return
	_done = true
	if role == "client":
		print("LAN_FATIAN_OK role=%s active=%s seq=%d dispatch=%d format26=%s" % [
			role, state.active_side, int(state.fatian_seq),
			_fatian_spy.events.size() if _fatian_spy != null else 0,
			str(_client_saw_format26)
		])
	else:
		print("LAN_FATIAN_OK role=%s active=%s seq=%d" % [
			role, state.active_side, int(state.fatian_seq)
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


func _fail(message: String) -> void:
	if _done:
		return
	_done = true
	printerr("LAN_FATIAN_FAIL role=%s: %s" % [_role, message])
	NetSession.leave_session()
	get_tree().quit(1)


func _read_arg(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(key + "="):
			return arg.substr(key.length() + 1)
	return fallback
