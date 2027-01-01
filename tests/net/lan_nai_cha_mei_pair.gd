extends Node

## 局域网奶茶妹（format 35 引入、当前快照 format 37：heal_seq/heal_events 主动治疗 heal_unit 恰好 11 字段 +
## units[].free_ability_used 免费技能本回合已用记录）双进程协议验收（真实命令链路）：
##   godot --headless --path . res://tests/net/lan_nai_cha_mei_pair.tscn -- --role=host
##   godot --headless --path . res://tests/net/lan_nai_cha_mei_pair.tscn -- --role=client --delay=0.8
## 期望（format 37 契约，无新命令（复用 use_ability {caster, ability, target}）/ 无新 signal / 无新隐藏信息）：
##   1) 房主 setup（测试态金币 100）：敌方 e_ncm1（奶茶妹 1★ hp 5）(3,1)、e_ncm2（2★ hp 10）(5,1)、
##      e_ncm3（1★ hp 5）(6,1)、e_ally（墨刀客 hp 50/70）(4,1)、敌方英雄 hp 26/30 (4,0)；
##      玩家 p_ally（墨刀客 hp 70/70）(4,6)；heal_seq=0、free_ability_used 空、快照 format 37；
##   2) 房主真实 end_turn（玩家回合 1 结束）→ 客机回合 1；
##   3) 客机真实 request_use_ability(e_ncm1, 「续杯」, e_ally)：房主执行 → 友方非英雄 +5
##      （50→55）、heal_seq=1、事件 11 字段、units[].free_ability_used 公开 key；客机镜像一致；
##   4) 客机真实 request_use_ability(e_ncm2 2★, 「续杯」, 敌方英雄)：英雄 +2（26→28）、
##      target_is_hero=true、star=2、heal_seq=2；
##   5) 房主对 e_ncm3（1★ 未用）直接校验：对英雄 → ERR_HERO_NOT_ALLOWED；对敌方单位 p_ally →
##      ERR_INVALID_TARGET；均零副作用（heal_seq 仍 2、e_ncm3 未标记已用、英雄/友方血量不变）；
##   6) 客机同回合重复 request_use_ability(e_ncm1, …) → 房主拒绝 + resync 1 次、状态不变；
##   7) 客机伪造 set_heal_events / set_free_ability_used / set_temp_turn_gold → 房主拒绝 +
##      resync 3 次、状态不变；客机真实 end_turn → 玩家回合 2；
##   8) 房主真实 end_turn（玩家回合 2 结束）→ 敌方回合 2 开始：敌方 free_ability_used 清空
##      （e_ncm1/e_ncm2/e_ncm3 均可再次施放）、heal_seq 仍 2；客机镜像一致；客机先退出、
##      房主按权威状态完成即通过。打印 LAN_NCM_OK。

const DEFAULT_PORT := 27050
const TIMEOUT := 90.0
const FLOW_SCRIPT := preload("res://scripts/match/online_turn_flow.gd")
const BOARD_SCRIPT := preload("res://scripts/board.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const SnapshotScript := preload("res://core/net/match_snapshot.gd")
const SnapshotFormatScript := preload("res://core/net/match_snapshot_format.gd")
const DanchaFormatScript := preload("res://core/net/match_snapshot_format_dancha.gd")
const StarRulesScript := preload("res://core/rules/star_rules.gd")
const HealUnitRulesScript := preload("res://core/rules/heal_unit_rules.gd")

const PIECE_NCM := "nai_cha_mei"
const PIECE_ALLY := "ink_blade"
const ABILITY_NCM := "nai_cha_mei_xubei"
const E_NCM1_ID := "e_ncm1"
const E_NCM2_ID := "e_ncm2"
const E_NCM3_ID := "e_ncm3"
const E_ALLY_ID := "e_ally"
const P_ALLY_ID := "p_ally"
const E_NCM1_CELL := Vector2i(3, 1)
const E_NCM2_CELL := Vector2i(5, 1)
const E_NCM3_CELL := Vector2i(6, 1)
const E_ALLY_CELL := Vector2i(4, 1)
const P_ALLY_CELL := Vector2i(4, 6)
const E_HERO_CELL := Vector2i(4, 0)
const NCM1_HP := 5
const NCM2_HP := 10
const E_ALLY_MAX_HP := 70
const E_ALLY_START_HP := 50
const E_ALLY_HEALED_HP := 55
const P_ALLY_HP := 70
const HERO_MAX_HP := 30
const HERO_START_HP := 26
const HERO_HEALED_HP := 28
const INITIAL_GOLD := 100
const HEAL_EVENT_FIELDS := [
	"type", "caster_id", "ability_id", "target_id", "target_cell", "star",
	"hp_before", "hp_after", "max_hp", "healed", "target_is_hero",
]

var _role := "host"
var _elapsed := 0.0
var _since_start := 0.0
var _done := false
var _starting := false
var _flow = null
var _board = null
var _enemy_hero_id := ""

# 房主阶段
var _host_stage := 0
var _host_stage_wait := 0.0
var _host_failures_checked := false
var _host_final_checked := false
var _host_finish_wait := 0.0

# 客机阶段
var _client_snapshot_count := 0
var _client_last_snapshot: Dictionary = {}
var _client_saw_format := false
var _client_saw_setup := false
var _client_sent_heal1 := false
var _client_saw_heal1 := false
var _client_sent_heal2 := false
var _client_saw_heal2 := false
var _client_sent_repeat := false
var _client_repeat_base := 0
var _client_saw_repeat_resync := false
var _client_forged := false
var _client_forge_base := 0
var _client_forge_wait := 0.0
var _client_saw_rejection := false
var _client_sent_end_turn := false
var _client_final_checked := false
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
		var result: Dictionary = NetSession.host_lan(port, "奶茶妹测试房")
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "host failed")))
			return
		print("LAN_NCM_HOST_READY port=%d" % port)
	else:
		await get_tree().create_timer(delay).timeout
		var result: Dictionary = NetSession.join_lan("127.0.0.1", port)
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "client failed")))
			return
		print("LAN_NCM_CLIENT_JOINED")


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
# 房主：真实 end_turn / use_ability（客机命令）→ 核心结算 → 广播快照
# ---------------------------------------------------------------------------

func _host_tick(state, delta: float) -> void:
	_host_stage_wait += delta
	if _host_stage == 0 and _since_start > 1.2:
		_host_stage = 1
		_host_stage_wait = 0.0
		_host_setup(state)
		return
	if _host_stage == 1 and _host_stage_wait > 1.0:
		_host_stage = 2
		_host_stage_wait = 0.0
		_host_start_enemy_turn(state)
		return
	# 等客机完成 1★ / 2★ 两次真实施放 → 房主校验 + 1★ 英雄 / 敌方目标拒绝（零副作用）。
	if _host_stage == 2 and int(state.heal_seq) >= 2:
		_host_stage = 21
		_host_stage_wait = 0.0
		_host_after_heals(state)
		return
	if _host_stage == 21 and _host_stage_wait > 1.2:
		_host_stage = 3
		_host_stage_wait = 0.0
		return
	# 等客机重复施放拒绝 + 伪造拒绝 + 真实 end_turn → 玩家回合 2。
	if _host_stage == 3 and str(state.active_side) == "player" and int(state.round) >= 2:
		_host_stage = 31
		_host_stage_wait = 0.0
		return
	if _host_stage == 31 and _host_stage_wait > 0.8:
		_host_stage = 4
		_host_stage_wait = 0.0
		_host_end_turn_2(state)
		return
	if _host_final_checked:
		_host_finish_wait += delta
		if _host_finish_wait > 2.0 and _host_state_complete(state):
			_ok(state, "host")


func _host_setup(state) -> void:
	if int(SnapshotFormatScript.FORMAT_VERSION) < 37:
		_fail("host expected snapshot format >= 37, got %d" % int(SnapshotFormatScript.FORMAT_VERSION))
		return
	if str(state.active_side) != "player" or int(state.round) != 1:
		_fail("host expected player round 1 at setup, got active=%s round=%d" % [
			str(state.active_side), int(state.round)
		])
		return
	var config = get_node_or_null("/root/ConfigDB")
	if config == null:
		_fail("ConfigDB missing for nai_cha_mei setup")
		return
	var ncm_data: Dictionary = config.get_piece(PIECE_NCM)
	var ally_data: Dictionary = config.get_piece(PIECE_ALLY)
	if ncm_data.is_empty() or ally_data.is_empty():
		_fail("ConfigDB missing nai_cha_mei / ink_blade")
		return
	var enemy_hero = state.get_hero("enemy")
	if enemy_hero == null:
		_fail("missing enemy hero")
		return
	_enemy_hero_id = str(enemy_hero.battle_unit_id)
	enemy_hero.hp = HERO_START_HP
	_add_unit(state, E_NCM1_ID, PIECE_NCM, ncm_data, "enemy", E_NCM1_CELL, 1, NCM1_HP)
	_add_unit(state, E_NCM2_ID, PIECE_NCM, ncm_data, "enemy", E_NCM2_CELL, 2, NCM2_HP)
	_add_unit(state, E_NCM3_ID, PIECE_NCM, ncm_data, "enemy", E_NCM3_CELL, 1, NCM1_HP)
	_add_ally(state, E_ALLY_ID, ally_data, "enemy", E_ALLY_CELL, E_ALLY_MAX_HP, E_ALLY_START_HP)
	_add_ally(state, P_ALLY_ID, ally_data, "player", P_ALLY_CELL, P_ALLY_HP, P_ALLY_HP)
	_expect_unit(state, E_NCM1_ID, NCM1_HP, NCM1_HP)
	_expect_unit(state, E_NCM2_ID, NCM2_HP, NCM2_HP)
	_expect_unit(state, E_NCM3_ID, NCM1_HP, NCM1_HP)
	_expect_unit(state, E_ALLY_ID, E_ALLY_START_HP, E_ALLY_MAX_HP)
	_expect_unit(state, P_ALLY_ID, P_ALLY_HP, P_ALLY_HP)
	_expect_hero(state, "player", HERO_MAX_HP)
	_expect_hero(state, "enemy", HERO_START_HP)
	if int(state.heal_seq) != 0 or not (state.heal_events as Array).is_empty() \
		or int(state.turn_start_seq) != 0:
		_fail("host setup expected empty heal / turn_start events")
		return
	if not _host_check_snapshot(state, 0, false):
		return
	_broadcast()
	print("LAN_NCM_HOST_SETUP active=player heal_seq=0 e_ally=%d e_hero=%d format=%d" % [
		E_ALLY_START_HP, HERO_START_HP, int(SnapshotFormatScript.FORMAT_VERSION)
	])


func _host_start_enemy_turn(state) -> void:
	if str(state.active_side) != "player":
		_fail("host end turn 1 expected player turn, got %s" % str(state.active_side))
		return
	_flow._on_end_turn_pressed()
	if str(state.active_side) != "enemy" or int(state.round) != 1:
		_fail("host end turn 1 should switch to enemy round 1, got active=%s round=%d" % [
			str(state.active_side), int(state.round)
		])
		return
	if not _host_check_snapshot(state, 0, false):
		return
	print("LAN_NCM_HOST_ENEMY_TURN round=1 active=enemy")


func _host_after_heals(state) -> void:
	# 客机两次真实施放：1★ e_ncm1 → e_ally +5（50→55）；2★ e_ncm2 → 敌方英雄 +2（26→28）。
	if int(state.heal_seq) != 2 or (state.heal_events as Array).size() != 2:
		_fail("host expected heal_seq=2 / 2 events, got %d / %d" % [
			int(state.heal_seq), (state.heal_events as Array).size()
		])
		return
	if not _host_check_heal_event(state, 0, {
		"caster_id": E_NCM1_ID, "ability_id": ABILITY_NCM, "target_id": E_ALLY_ID,
		"target_cell": E_ALLY_CELL, "star": 1, "hp_before": E_ALLY_START_HP,
		"hp_after": E_ALLY_HEALED_HP, "max_hp": E_ALLY_MAX_HP, "healed": 5,
		"target_is_hero": false,
	}):
		return
	if not _host_check_heal_event(state, 1, {
		"caster_id": E_NCM2_ID, "ability_id": ABILITY_NCM, "target_id": _enemy_hero_id,
		"target_cell": E_HERO_CELL, "star": 2, "hp_before": HERO_START_HP,
		"hp_after": HERO_HEALED_HP, "max_hp": HERO_MAX_HP, "healed": 2,
		"target_is_hero": true,
	}):
		return
	if not _expect_unit(state, E_ALLY_ID, E_ALLY_HEALED_HP, E_ALLY_MAX_HP) \
		or not _expect_hero(state, "enemy", HERO_HEALED_HP) \
		or not _expect_unit(state, P_ALLY_ID, P_ALLY_HP, P_ALLY_HP):
		return
	var ncm1 = state.find_unit(E_NCM1_ID)
	var ncm2 = state.find_unit(E_NCM2_ID)
	var ncm3 = state.find_unit(E_NCM3_ID)
	if not ncm1.has_free_ability_used(ABILITY_NCM) \
		or not ncm2.has_free_ability_used(ABILITY_NCM):
		_fail("host expected e_ncm1 / e_ncm2 free_ability_used marked")
		return
	if ncm3.has_free_ability_used(ABILITY_NCM):
		_fail("host e_ncm3 should not be marked used before its casts")
		return
	# 免费技能不消耗行动 / 不扣金。
	if ncm1.has_acted_this_turn or ncm2.has_acted_this_turn:
		_fail("host free ability should not consume action")
		return
	if int(state.get_player("enemy").gold) != INITIAL_GOLD:
		_fail("host free ability should not cost gold: gold=%d" % int(state.get_player("enemy").gold))
		return
	# 房主直接校验拒绝码（1★ 未用的 e_ncm3）：对英雄 → ERR_HERO_NOT_ALLOWED；对敌方 → ERR_INVALID_TARGET。
	var hero_cast: Dictionary = _flow.director.use_ability(
		E_NCM3_ID, ABILITY_NCM, _enemy_hero_id, Vector2i(-1, -1)
	)
	if bool(hero_cast.get("ok", false)) \
		or str(hero_cast.get("error_code", "")) != HealUnitRulesScript.ERR_HERO_NOT_ALLOWED:
		_fail("host 1★ hero heal should fail ERR_HERO_NOT_ALLOWED, got %s" % str(hero_cast))
		return
	var enemy_target_cast: Dictionary = _flow.director.use_ability(
		E_NCM3_ID, ABILITY_NCM, P_ALLY_ID, Vector2i(-1, -1)
	)
	if bool(enemy_target_cast.get("ok", false)) \
		or str(enemy_target_cast.get("error_code", "")) != HealUnitRulesScript.ERR_INVALID_TARGET:
		_fail("host cross-side heal should fail ERR_INVALID_TARGET, got %s" % str(enemy_target_cast))
		return
	# 零副作用：heal_seq / events / 血量 / e_ncm3 已用 / 金币均不变。
	if int(state.heal_seq) != 2 or (state.heal_events as Array).size() != 2 \
		or ncm3.has_free_ability_used(ABILITY_NCM) \
		or int(state.get_player("enemy").gold) != INITIAL_GOLD:
		_fail("host rejected casts must have zero side effects")
		return
	if not _expect_unit(state, P_ALLY_ID, P_ALLY_HP, P_ALLY_HP) \
		or not _expect_hero(state, "enemy", HERO_HEALED_HP):
		return
	if not _host_check_snapshot(state, 2, true):
		return
	_host_failures_checked = true
	# 通知客户端房主侧校验已完成（确定性：客户端等这一帧再继续重复施放 / 伪造）。
	_broadcast()
	print("LAN_NCM_HOST_FAILURES error1=%s error2=%s heal_seq=2 e_ncm3_used=0" % [
		HealUnitRulesScript.ERR_HERO_NOT_ALLOWED, HealUnitRulesScript.ERR_INVALID_TARGET
	])


func _host_end_turn_2(state) -> void:
	if str(state.active_side) != "player":
		_fail("host end turn 2 expected player turn, got %s" % str(state.active_side))
		return
	# 玩家回合 2 时：heal_seq 仍 2；敌方单位在敌方回合 1 结束时尚未重置（仍 used）。
	if int(state.heal_seq) != 2 or (state.heal_events as Array).size() != 2:
		_fail("host round 2 heal state mutated unexpectedly: seq=%d" % int(state.heal_seq))
		return
	_flow._on_end_turn_pressed()
	if str(state.active_side) != "enemy" or int(state.round) != 2:
		_fail("host end turn 2 should switch to enemy round 2, got active=%s round=%d" % [
			str(state.active_side), int(state.round)
		])
		return
	# 敌方回合 2 开始：begin_turn 重置 free_ability_used（e_ncm1 / e_ncm2 / e_ncm3 全部清空）。
	for unit_id in [E_NCM1_ID, E_NCM2_ID, E_NCM3_ID]:
		var unit = state.find_unit(unit_id)
		if unit == null or unit.has_free_ability_used(ABILITY_NCM) \
			or not DanchaFormatScript.free_ability_used_of(unit).is_empty():
			_fail("host begin_turn should clear %s free_ability_used" % unit_id)
			return
	if int(state.heal_seq) != 2 or (state.heal_events as Array).size() != 2:
		_fail("host enemy round 2 should keep heal events accumulated (seq=%d)" % int(state.heal_seq))
		return
	if not _expect_unit(state, E_NCM1_ID, NCM1_HP, NCM1_HP) \
		or not _expect_unit(state, E_NCM2_ID, NCM2_HP, NCM2_HP) \
		or not _expect_unit(state, E_ALLY_ID, E_ALLY_HEALED_HP, E_ALLY_MAX_HP):
		return
	if not _expect_hero(state, "enemy", HERO_HEALED_HP):
		return
	if not _host_check_snapshot(state, 2, false):
		return
	print("LAN_NCM_HOST_USED_CLEARED round=2 used=0 heal_seq=2")
	_host_final_checked = true
	_host_finish_wait = 0.0


func _host_check_heal_event(state, index: int, expected: Dictionary) -> bool:
	var events: Array = state.heal_events
	if index < 0 or index >= events.size():
		return _fail_bool("host heal_events missing index %d (size %d)" % [index, events.size()])
	var event: Dictionary = events[index]
	if event.size() != 11:
		return _fail_bool("host heal event %d should have exactly 11 fields, got %d" % [
			index, event.size()
		])
	for field in HEAL_EVENT_FIELDS:
		if not event.has(field):
			return _fail_bool("host heal event %d missing field %s" % [index, field])
	if str(event.get("type", "")) != "heal_unit":
		return _fail_bool("host heal event %d type mismatch: %s" % [index, str(event)])
	for key in ["caster_id", "ability_id", "target_id"]:
		if str(event.get(key, "")) != str(expected.get(key, "")):
			return _fail_bool("host heal event %d %s=%s expect %s" % [
				index, key, str(event.get(key, "")), str(expected.get(key, ""))
			])
	for key in ["star", "hp_before", "hp_after", "max_hp", "healed"]:
		if int(event.get(key, -999999)) != int(expected.get(key, 0)):
			return _fail_bool("host heal event %d %s=%s expect %s" % [
				index, key, str(event.get(key)), str(expected.get(key))
			])
	if bool(event.get("target_is_hero", false)) != bool(expected.get("target_is_hero", false)):
		return _fail_bool("host heal event %d target_is_hero mismatch" % index)
	if _event_cell(event, "target_cell") != expected.get("target_cell", Vector2i(-1, -1)):
		return _fail_bool("host heal event %d target_cell mismatch: %s" % [
			index, str(event.get("target_cell"))
		])
	return true


func _host_check_snapshot(state, expected_heal_seq: int, expect_used: bool) -> bool:
	var snapshot: Dictionary = SnapshotScript.capture(state, "enemy")
	var format := int(snapshot.get("format", 0))
	if format < 37:
		_fail("host snapshot format expected >= 37, got %d" % format)
		return false
	if not SnapshotScript.is_valid(snapshot):
		_fail("host captured format 37 snapshot invalid")
		return false
	if snapshot.has("shop_pool_remaining"):
		_fail("host online snapshot must not leak shop pool remaining")
		return false
	if not snapshot.has("heal_seq") or not snapshot.has("heal_events") \
		or not snapshot.has("turn_start_seq") or not snapshot.has("turn_start_events"):
		_fail("host format 37 snapshot missing heal / turn_start fields")
		return false
	if int(snapshot.get("heal_seq", -1)) != expected_heal_seq \
		or (snapshot.get("heal_events", []) as Array).size() != expected_heal_seq:
		_fail("host snapshot heal_seq/events mismatch: seq=%d events=%d expect %d" % [
			int(snapshot.get("heal_seq", -1)),
			(snapshot.get("heal_events", []) as Array).size(), expected_heal_seq
		])
		return false
	for raw in snapshot.get("heal_events", []):
		if typeof(raw) != TYPE_DICTIONARY or (raw as Dictionary).size() != 11:
			_fail("host snapshot heal event should expose exactly 11 fields")
			return false
	var used_count := 0
	for raw in snapshot.get("units", []):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var info: Dictionary = raw
		if not info.has("free_ability_used"):
			continue
		used_count += 1
		if not expect_used:
			_fail("host snapshot unexpected free_ability_used on %s" % str(info.get("id", "")))
			return false
		var used: Dictionary = info.get("free_ability_used", {})
		if not bool(used.get(ABILITY_NCM, false)):
			_fail("host snapshot free_ability_used missing ability key")
			return false
	if expect_used and used_count != 2:
		_fail("host snapshot expected 2 units with free_ability_used, got %d" % used_count)
		return false
	if not expect_used and used_count != 0:
		_fail("host snapshot expected no free_ability_used, got %d units" % used_count)
		return false
	var players: Dictionary = snapshot.get("players", {})
	for side in ["player", "enemy"]:
		if not (players[side] as Dictionary).has("temp_turn_gold"):
			_fail("host snapshot players.%s missing temp_turn_gold" % side)
			return false
	if (players["player"] as Dictionary).has("shop_slots") \
		or (players["player"] as Dictionary).has("shop_locked"):
		_fail("host snapshot leaked opponent shop to viewer=enemy")
		return false
	if not (players["enemy"] as Dictionary).has("shop_slots"):
		_fail("host snapshot missing viewer own shop_slots")
		return false
	return true


func _expect_unit(state, unit_id: String, hp: int, max_hp: int) -> bool:
	var unit = state.find_unit(unit_id)
	if unit == null:
		return _fail_bool("host/mirror missing unit %s" % unit_id)
	if int(unit.hp) != hp or int(unit.max_hp) != max_hp:
		return _fail_bool("unit %s expected hp=%d max_hp=%d, got hp=%d max_hp=%d" % [
			unit_id, hp, max_hp, int(unit.hp), int(unit.max_hp)
		])
	return true


func _expect_hero(state, side: String, hp: int) -> bool:
	var hero = state.get_hero(side)
	if hero == null:
		return _fail_bool("missing %s hero" % side)
	if int(hero.hp) != hp or int(hero.max_hp) != HERO_MAX_HP:
		return _fail_bool("%s hero expected %d/%d, got %d/%d" % [
			side, hp, HERO_MAX_HP, int(hero.hp), int(hero.max_hp)
		])
	return true


func _event_cell(event: Dictionary, key: String) -> Vector2i:
	var cell = event.get(key, null)
	if typeof(cell) == TYPE_DICTIONARY:
		var info: Dictionary = cell
		return Vector2i(int(info.get("col", -1)), int(info.get("row", -1)))
	if typeof(cell) == TYPE_VECTOR2I:
		return cell
	return Vector2i(-1, -1)


func _add_unit(
	state, unit_id: String, piece_id: String, data: Dictionary, side: String,
	cell: Vector2i, star: int, hp: int
) -> void:
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, piece_id, data, side, cell, star)
	StarRulesScript.apply_to_unit(unit, data)
	if hp >= 0:
		unit.hp = hp
	unit.entry_seq = state.next_entry_seq()
	unit.entered_board_this_turn = false
	unit.summoned_this_turn = false
	unit.has_acted_this_turn = false
	state.get_player(side).add_unit(unit)
	if not state.board.place(unit_id, cell):
		_fail("host could not place %s at %s" % [unit_id, str(cell)])


func _add_ally(
	state, unit_id: String, data: Dictionary, side: String, cell: Vector2i,
	max_hp: int, hp: int
) -> void:
	_add_unit(state, unit_id, PIECE_ALLY, data, side, cell, 1, -1)
	var unit = state.find_unit(unit_id)
	unit.max_hp = max_hp
	unit.hp = hp


func _host_state_complete(state) -> bool:
	if not _host_final_checked or not _host_failures_checked:
		return false
	var ncm1 = state.find_unit(E_NCM1_ID)
	return str(state.active_side) == "enemy" and int(state.round) == 2 \
		and int(state.heal_seq) == 2 and (state.heal_events as Array).size() == 2 \
		and ncm1 != null and not ncm1.has_free_ability_used(ABILITY_NCM) \
		and int(state.get_player("player").gold) == INITIAL_GOLD


func _broadcast() -> void:
	_flow._broadcast_snapshot()
	_flow._refresh()


# ---------------------------------------------------------------------------
# 客机：只读公开快照（format 37 + heal 事件 + free_ability_used），不本地执行规则
# ---------------------------------------------------------------------------

func _on_snapshot_received(snapshot: Dictionary) -> void:
	_client_snapshot_count += 1
	_client_last_snapshot = snapshot.duplicate(true)
	var problem := _validate_snapshot(snapshot)
	if problem != "":
		_fail(problem)
		return
	_client_saw_format = true


func _validate_snapshot(snapshot: Dictionary) -> String:
	var format := int(snapshot.get("format", 0))
	if format < 37:
		return "client expected format >= 37, got %d" % format
	if snapshot.has("shop_pool_remaining"):
		return "online snapshot must not leak shop pool remaining"
	for key in ["heal_seq", "heal_events", "turn_start_seq", "turn_start_events"]:
		if not snapshot.has(key):
			return "format 37 snapshot missing %s" % key
	if int(snapshot.get("heal_seq", -1)) != (snapshot.get("heal_events", []) as Array).size():
		return "format 37 snapshot heal_seq != heal_events.size()"
	for raw in snapshot.get("heal_events", []):
		if typeof(raw) != TYPE_DICTIONARY or (raw as Dictionary).size() != 11:
			return "format 37 snapshot heal event should expose exactly 11 fields"
	var players = snapshot.get("players", {})
	if typeof(players) != TYPE_DICTIONARY:
		return "snapshot missing players"
	for side in ["player", "enemy"]:
		if not (players[side] as Dictionary).has("temp_turn_gold"):
			return "format 37 snapshot missing players.%s.temp_turn_gold" % side
	if (players["player"] as Dictionary).has("shop_slots") \
		or (players["player"] as Dictionary).has("shop_locked"):
		return "snapshot leaked opponent shop to viewer=enemy"
	if not SnapshotScript.is_valid(snapshot):
		return "format 37 snapshot failed validation"
	return ""


func _client_tick(state, delta: float) -> void:
	if not _client_saw_format:
		return
	var enemy = state.get_player("enemy")
	if enemy == null:
		return
	if not _client_saw_setup:
		if int(state.round) == 1 and str(state.active_side) == "player" \
			and int(state.heal_seq) == 0 \
			and state.find_unit(E_NCM1_ID) != null and state.find_unit(E_NCM2_ID) != null \
			and state.find_unit(E_NCM3_ID) != null and state.find_unit(E_ALLY_ID) != null:
			if not _client_check_setup(state):
				return
			_client_saw_setup = true
			print("LAN_NCM_CLIENT_SAW_SETUP format=%d heal_seq=0" % int(_client_last_snapshot.get("format", 0)))
		return
	if not _client_sent_heal1:
		if str(state.active_side) == "enemy" and int(state.round) == 1:
			_client_sent_heal1 = true
			if not _flow.request_use_ability(E_NCM1_ID, ABILITY_NCM, E_ALLY_ID):
				_fail("client request_use_ability xubei (1★ -> ally) failed")
				return
			print("LAN_NCM_CLIENT_SENT_HEAL_1 caster=%s target=%s" % [E_NCM1_ID, E_ALLY_ID])
		return
	if not _client_saw_heal1:
		if int(state.heal_seq) >= 1 and state.find_unit(E_ALLY_ID) != null \
			and _unit_hp_max(state, E_ALLY_ID) == Vector2i(E_ALLY_HEALED_HP, E_ALLY_MAX_HP):
			if not _client_check_heal1(state):
				return
			_client_saw_heal1 = true
			print("LAN_NCM_CLIENT_SAW_HEAL seq=1 target=%s healed=5 hp=%d" % [
				E_ALLY_ID, E_ALLY_HEALED_HP
			])
			print("LAN_NCM_CLIENT_SAW_USED unit=%s ability=used" % E_NCM1_ID)
		return
	if not _client_sent_heal2:
		_client_sent_heal2 = true
		if not _flow.request_use_ability(E_NCM2_ID, ABILITY_NCM, _enemy_hero_id):
			_fail("client request_use_ability xubei (2★ -> hero) failed")
			return
		print("LAN_NCM_CLIENT_SENT_HEAL_2 caster=%s target=hero" % E_NCM2_ID)
		return
	if not _client_saw_heal2:
		if int(state.heal_seq) >= 2 and state.get_hero("enemy") != null \
			and int(state.get_hero("enemy").hp) == HERO_HEALED_HP:
			if not _client_check_heal2(state):
				return
			_client_saw_heal2 = true
			print("LAN_NCM_CLIENT_SAW_HERO_HEAL seq=2 target_is_hero=1 healed=2 hero=%d" % HERO_HEALED_HP)
		return
	# 等房主侧 1★ 拒绝校验广播后（确定性帧），再发同回合重复施放。
	if not _client_sent_repeat:
		if _client_repeat_base == 0:
			# 记录房主校验完成后的快照计数（heal2 快照 + 房主校验快照）。
			if _client_snapshot_count >= 5:
				_client_repeat_base = _client_snapshot_count
			else:
				return
		_client_sent_repeat = true
		if not _flow.request_use_ability(E_NCM1_ID, ABILITY_NCM, E_ALLY_ID):
			_fail("client repeat request_use_ability should still send (host rejects)")
			return
		print("LAN_NCM_CLIENT_SENT_REPEAT caster=%s" % E_NCM1_ID)
		return
	if not _client_saw_repeat_resync:
		if _client_snapshot_count >= _client_repeat_base + 1:
			if not _client_check_repeat_resync(state):
				return
			_client_saw_repeat_resync = true
			print("LAN_NCM_CLIENT_SAW_REPEAT_REJECTED resync=%d heal_seq=2 hp=%d" % [
				_client_snapshot_count - _client_repeat_base, E_ALLY_HEALED_HP
			])
			_client_send_forged(state)
		return
	if not _client_saw_rejection:
		_client_forge_wait += delta
		if _client_snapshot_count >= _client_forge_base + 3:
			if not _client_check_forge_rejection(state):
				return
			_client_saw_rejection = true
			print("LAN_NCM_CLIENT_SAW_REJECTION resync=%d heal_seq=2 gold=%d" % [
				_client_snapshot_count - _client_forge_base, INITIAL_GOLD
			])
			_client_sent_end_turn = true
			_flow._sync.on_end_turn_pressed()
			print("LAN_NCM_CLIENT_END_TURN_1")
			return
		if _client_forge_wait > 5.0:
			_fail("forged commands should trigger authoritative resync snapshots (got %d)" % [
				_client_snapshot_count - _client_forge_base
			])
		return
	if not _client_final_checked:
		if str(state.active_side) == "enemy" and int(state.round) >= 2 \
			and int(state.heal_seq) == 2 \
			and not state.find_unit(E_NCM1_ID).has_free_ability_used(ABILITY_NCM):
			if not _client_check_final(state):
				return
			_client_final_checked = true
			_client_finish_wait = 0.0
			print("LAN_NCM_CLIENT_SAW_USED_CLEARED round=%d used=0 heal_seq=2" % int(state.round))
			print("LAN_NCM_CLIENT_FINAL round=%d heal_seq=2" % int(state.round))
		return
	_client_finish_wait += delta
	if _client_finish_wait > 1.5:
		_ok(state, "client")


func _client_check_setup(state) -> bool:
	# 对手尚未开始自己的回合；测试模式金币在 begin_turn 才发放（允许 0）。
	if int(state.heal_seq) != 0 or not (state.heal_events as Array).is_empty():
		return _fail_bool("client setup heal state should be empty")
	if not _expect_unit(state, E_NCM1_ID, NCM1_HP, NCM1_HP) \
		or not _expect_unit(state, E_NCM2_ID, NCM2_HP, NCM2_HP) \
		or not _expect_unit(state, E_NCM3_ID, NCM1_HP, NCM1_HP) \
		or not _expect_unit(state, E_ALLY_ID, E_ALLY_START_HP, E_ALLY_MAX_HP):
		return false
	if not _expect_hero(state, "enemy", HERO_START_HP):
		return false
	if not _expect_unit(state, P_ALLY_ID, P_ALLY_HP, P_ALLY_HP):
		return false
	for unit_id in [E_NCM1_ID, E_NCM2_ID, E_NCM3_ID]:
		if state.find_unit(unit_id).has_free_ability_used(ABILITY_NCM):
			return _fail_bool("client setup %s should not be marked used" % unit_id)
	var snapshot := _client_last_snapshot
	if int(snapshot.get("format", 0)) < 37 or int(snapshot.get("heal_seq", -1)) != 0 \
		or not (snapshot.get("heal_events", []) as Array).is_empty():
		return _fail_bool("client setup snapshot fields mismatch: %s" % str(snapshot))
	return true


func _client_check_heal1(state) -> bool:
	if int(state.heal_seq) != 1 or (state.heal_events as Array).size() != 1:
		return _fail_bool("client heal1 expected seq=1 / 1 event, got %d / %d" % [
			int(state.heal_seq), (state.heal_events as Array).size()
		])
	if not _check_event_fields(state, 0, {
		"caster_id": E_NCM1_ID, "ability_id": ABILITY_NCM, "target_id": E_ALLY_ID,
		"target_cell": E_ALLY_CELL, "star": 1, "hp_before": E_ALLY_START_HP,
		"hp_after": E_ALLY_HEALED_HP, "max_hp": E_ALLY_MAX_HP, "healed": 5,
		"target_is_hero": false,
	}):
		return false
	if not _expect_unit(state, E_ALLY_ID, E_ALLY_HEALED_HP, E_ALLY_MAX_HP):
		return false
	var caster = state.find_unit(E_NCM1_ID)
	if caster == null or not caster.has_free_ability_used(ABILITY_NCM):
		return _fail_bool("client mirror e_ncm1 free_ability_used not restored")
	if not DanchaFormatScript.free_ability_used_of(caster).has(ABILITY_NCM):
		return _fail_bool("client mirror e_ncm1 free_ability_used accessor empty")
	if caster.has_acted_this_turn:
		return _fail_bool("client mirror free ability should not consume action")
	var snapshot := _client_last_snapshot
	if int(snapshot.get("heal_seq", -1)) != 1:
		return _fail_bool("client heal1 last snapshot seq mismatch")
	return true


func _client_check_heal2(state) -> bool:
	if int(state.heal_seq) != 2 or (state.heal_events as Array).size() != 2:
		return _fail_bool("client heal2 expected seq=2 / 2 events, got %d / %d" % [
			int(state.heal_seq), (state.heal_events as Array).size()
		])
	if not _check_event_fields(state, 1, {
		"caster_id": E_NCM2_ID, "ability_id": ABILITY_NCM, "target_id": _enemy_hero_id,
		"target_cell": E_HERO_CELL, "star": 2, "hp_before": HERO_START_HP,
		"hp_after": HERO_HEALED_HP, "max_hp": HERO_MAX_HP, "healed": 2,
		"target_is_hero": true,
	}):
		return false
	if not _expect_hero(state, "enemy", HERO_HEALED_HP):
		return false
	var caster = state.find_unit(E_NCM2_ID)
	if caster == null or not caster.has_free_ability_used(ABILITY_NCM):
		return _fail_bool("client mirror e_ncm2 free_ability_used not restored")
	if state.find_unit(E_NCM3_ID).has_free_ability_used(ABILITY_NCM):
		return _fail_bool("client mirror e_ncm3 should stay unused")
	# 第 1 条事件保持不变（全量累积）。
	if not _check_event_fields(state, 0, {
		"caster_id": E_NCM1_ID, "ability_id": ABILITY_NCM, "target_id": E_ALLY_ID,
		"target_cell": E_ALLY_CELL, "star": 1, "hp_before": E_ALLY_START_HP,
		"hp_after": E_ALLY_HEALED_HP, "max_hp": E_ALLY_MAX_HP, "healed": 5,
		"target_is_hero": false,
	}):
		return false
	return _expect_unit(state, E_ALLY_ID, E_ALLY_HEALED_HP, E_ALLY_MAX_HP)


func _client_check_repeat_resync(state) -> bool:
	if int(state.heal_seq) != 2 or (state.heal_events as Array).size() != 2:
		return _fail_bool("repeat rejected should keep heal seq 2: seq=%d events=%d" % [
			int(state.heal_seq), (state.heal_events as Array).size()
		])
	if not _expect_unit(state, E_ALLY_ID, E_ALLY_HEALED_HP, E_ALLY_MAX_HP):
		return false
	if str(state.active_side) != "enemy" or int(state.round) != 1:
		return _fail_bool("repeat rejection changed turn: %s round %d" % [
			str(state.active_side), int(state.round)
		])
	if int(state.get_player("enemy").gold) != INITIAL_GOLD:
		return _fail_bool("repeat rejection changed enemy gold")
	return true


func _client_send_forged(state) -> void:
	_client_forged = true
	_client_forge_base = _client_snapshot_count
	if not NetSession.send_match_command("set_heal_events", {"heal_seq": 99, "heal_events": []}):
		_fail("client could not send forged set_heal_events")
		return
	if not NetSession.send_match_command("set_free_ability_used", {
		"unit_id": E_NCM3_ID, "ability_id": ABILITY_NCM,
	}):
		_fail("client could not send forged set_free_ability_used")
		return
	if not NetSession.send_match_command("set_temp_turn_gold", {"side": "enemy", "temp_turn_gold": 99}):
		_fail("client could not send forged set_temp_turn_gold")
		return
	# 客机只发命令：发送后本地镜像不得预先改变。
	if int(state.heal_seq) != 2 or (state.heal_events as Array).size() != 2 \
		or int(state.get_hero("enemy").hp) != HERO_HEALED_HP \
		or state.find_unit(E_NCM3_ID).has_free_ability_used(ABILITY_NCM) \
		or int(state.get_player("enemy").temp_turn_gold) != 0:
		_fail("client locally applied forged command before host snapshot")
		return
	print("LAN_NCM_CLIENT_FORGED_SENT active=%s" % str(state.active_side))


func _client_check_forge_rejection(state) -> bool:
	if int(state.heal_seq) != 2 or (state.heal_events as Array).size() != 2:
		return _fail_bool("forged commands changed heal state: seq=%d events=%d" % [
			int(state.heal_seq), (state.heal_events as Array).size()
		])
	if int(state.get_hero("enemy").hp) != HERO_HEALED_HP:
		return _fail_bool("forged commands changed hero hp")
	if state.find_unit(E_NCM3_ID).has_free_ability_used(ABILITY_NCM):
		return _fail_bool("forged set_free_ability_used changed mirror state")
	if int(state.get_player("enemy").gold) != INITIAL_GOLD \
		or int(state.get_player("enemy").temp_turn_gold) != 0:
		return _fail_bool("forged commands changed enemy gold/temp")
	if str(state.active_side) != "enemy" or int(state.round) != 1:
		return _fail_bool("forged commands changed turn")
	return _expect_unit(state, E_ALLY_ID, E_ALLY_HEALED_HP, E_ALLY_MAX_HP)


func _client_check_final(state) -> bool:
	if str(state.active_side) != "enemy" or int(state.round) != 2:
		return _fail_bool("client final expected enemy round 2, got %s round %d" % [
			str(state.active_side), int(state.round)
		])
	if int(state.heal_seq) != 2 or (state.heal_events as Array).size() != 2:
		return _fail_bool("client final heal state mismatch: seq=%d events=%d" % [
			int(state.heal_seq), (state.heal_events as Array).size()
		])
	for unit_id in [E_NCM1_ID, E_NCM2_ID, E_NCM3_ID]:
		var unit = state.find_unit(unit_id)
		if unit == null or unit.has_free_ability_used(ABILITY_NCM) \
			or not DanchaFormatScript.free_ability_used_of(unit).is_empty():
			return _fail_bool("client final %s free_ability_used should be cleared" % unit_id)
	if not _expect_unit(state, E_NCM1_ID, NCM1_HP, NCM1_HP) \
		or not _expect_unit(state, E_NCM2_ID, NCM2_HP, NCM2_HP) \
		or not _expect_unit(state, E_ALLY_ID, E_ALLY_HEALED_HP, E_ALLY_MAX_HP):
		return false
	if not _expect_hero(state, "enemy", HERO_HEALED_HP):
		return false
	if int(state.get_player("enemy").gold) != INITIAL_GOLD:
		return _fail_bool("client final enemy gold mismatch: %d" % int(state.get_player("enemy").gold))
	var snapshot := _client_last_snapshot
	if int(snapshot.get("heal_seq", -1)) != 2:
		return _fail_bool("client final snapshot heal_seq mismatch")
	for raw in snapshot.get("units", []):
		if typeof(raw) == TYPE_DICTIONARY and (raw as Dictionary).has("free_ability_used"):
			return _fail_bool("client final snapshot still exposes free_ability_used")
	return true


func _check_event_fields(state, index: int, expected: Dictionary) -> bool:
	var events: Array = state.heal_events
	if index < 0 or index >= events.size():
		return _fail_bool("client heal_events missing index %d (size %d)" % [index, events.size()])
	var event: Dictionary = events[index]
	if event.size() != 11:
		return _fail_bool("client heal event %d should have exactly 11 fields, got %d" % [
			index, event.size()
		])
	for field in HEAL_EVENT_FIELDS:
		if not event.has(field):
			return _fail_bool("client heal event %d missing field %s" % [index, field])
	if str(event.get("type", "")) != "heal_unit":
		return _fail_bool("client heal event %d type mismatch: %s" % [index, str(event)])
	for key in ["caster_id", "ability_id", "target_id"]:
		if str(event.get(key, "")) != str(expected.get(key, "")):
			return _fail_bool("client heal event %d %s=%s expect %s" % [
				index, key, str(event.get(key, "")), str(expected.get(key, ""))
			])
	for key in ["star", "hp_before", "hp_after", "max_hp", "healed"]:
		if int(event.get(key, -999999)) != int(expected.get(key, 0)):
			return _fail_bool("client heal event %d %s=%s expect %s" % [
				index, key, str(event.get(key)), str(expected.get(key))
			])
	if bool(event.get("target_is_hero", false)) != bool(expected.get("target_is_hero", false)):
		return _fail_bool("client heal event %d target_is_hero mismatch" % index)
	if _event_cell(event, "target_cell") != expected.get("target_cell", Vector2i(-1, -1)):
		return _fail_bool("client heal event %d target_cell mismatch: %s" % [
			index, str(event.get("target_cell"))
		])
	return true


func _unit_hp_max(state, unit_id: String) -> Vector2i:
	var unit = state.find_unit(unit_id)
	if unit == null:
		return Vector2i(-1, -1)
	return Vector2i(int(unit.hp), int(unit.max_hp))


func _fail_bool(message: String) -> bool:
	_fail(message)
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
	if not _flow.setup(_board):
		_fail("online turn flow setup failed")
		return
	_since_start = 0.0
	if _role == "client" and _flow.director != null and _flow.director.state != null:
		var hero = _flow.director.state.get_hero("enemy")
		if hero != null:
			_enemy_hero_id = str(hero.battle_unit_id)
	print("LAN_NCM_READY role=%s local_side=%s" % [_role, str(NetSession.local_side)])


func _ok(state, role: String) -> void:
	if _done:
		return
	_done = true
	print("LAN_NCM_OK role=%s active=%s round=%d heal_seq=%d events=%d enemy_gold=%d" % [
		role, str(state.active_side), int(state.round), int(state.heal_seq),
		(state.heal_events as Array).size(), int(state.get_player("enemy").gold)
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
	if _role == "client" and _client_final_checked:
		_ok(_flow.director.state, "client")
		return
	_fail(reason)


func _fail(message: String) -> void:
	if _done:
		return
	_done = true
	printerr("LAN_NCM_FAIL role=%s: %s" % [_role, message])
	NetSession.leave_session()
	get_tree().quit(1)


func _read_arg(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(key + "="):
			return arg.substr(key.length() + 1)
	return fallback
