extends Node

## 局域网小雪（format 32 引入，当前快照 format 34：误打误撞 / 闪避 / 雪中迷途）双进程协议验收（真实命令链路）：
##   godot --headless --path . res://tests/net/lan_xiaoxue_pair.tscn -- --role=host
##   godot --headless --path . res://tests/net/lan_xiaoxue_pair.tscn -- --role=client --delay=0.8
## 期望（spec §5 / decisions/0047，无新命令 / 无新 signal / 无隐藏信息）：
##   1) 房主 3★ 小雪（误打误撞）真实 request_attack_unit 普攻 e_target，固定种子 SEED_MISDIRECT：
##      触发 misdirect_attack（恰好 15 公开字段、chosen=e_target / actual=e_other），
##      attack_events 记实际目标格，e_other HP 100→52、e_target 不变；顶层 misdirect_seq=1；
##   2) end_turn 到客机（enemy）→ 客机真实 attack_unit（e_probe 普攻 2★ 小雪 p_xue2），
##      固定种子 SEED_DODGE：闪避成功（dodge 事件恰好 5 字段、source_kind=attack、HP 不变 32），
##      attack_seq=2（被闪避仍算攻击）；客机镜像 dodge_events 可读、无本地掷骰；
##   3) 客机在己方回合伪造 use_ability（施放玩家方 p_caster）与未知 set_confusion → 房主拒绝 +
##      resync（2 次），事件/seq/HP 不变；
##   4) 客机正常 end_turn → 房主 3★ 小雪 p_caster 真实 request_use_ability 自施放「雪中迷途」
##      （4 金 + 行动、限定技 once_per_game）：confusion_cast seq=1、players.enemy.confusion_turns=1、
##      units[].limited_used 公开；同回合再放被拒且零副作用；随后 end_turn；
##   5) 客机真实 attack_unit（e_probe 普攻 p_xue3）在迷途下固定种子 SEED_CONFUSION 触发
##      confusion_redirect（9 字段：chosen=p_xue3 → actual=e_other）→ 实际目标 e_other HP 52→51、
##      attack_events 记实际目标；confusion_seq=2；客机镜像可读且与房主一致；
##   6) 客机 end_turn → 敌方回合结束 target_confusion 到期 confusion_expired（seq=3）、
##      players.enemy.confusion_turns=0；房主新回合再放同一限定技被拒 ERR_LIMITED_USED（零副作用）；
##   7) 客机只发命令 / 应用快照，不本地掷骰 / 不预测 / 不回滚；断线 v1 不重连；客机先退出，
##      房主按权威状态完成即通过。打印 LAN_XIAOXUE_OK。

const DEFAULT_PORT := 27046
const TIMEOUT := 90.0
const FLOW_SCRIPT := preload("res://scripts/match/online_turn_flow.gd")
const BOARD_SCRIPT := preload("res://scripts/board.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const SnapshotScript := preload("res://core/net/match_snapshot.gd")
const SnapshotFormatScript := preload("res://core/net/match_snapshot_format.gd")
const XFORMAT := preload("res://core/net/match_snapshot_format_xiaoxue.gd")
const MisTargetRulesScript := preload("res://core/rules/mis_target_rules.gd")
const TargetConfusionRulesScript := preload("res://core/rules/target_confusion_rules.gd")
const DodgeRulesScript := preload("res://core/rules/dodge_rules.gd")
const LimitedSkillRulesScript := preload("res://core/rules/limited_skill_rules.gd")
const StarRulesScript := preload("res://core/rules/star_rules.gd")

const ABILITY_XM := "xiaoxue_xuezhongmitu"
const SEED_MISDIRECT := 3
const SEED_DODGE := 2
const SEED_CONFUSION := 1

const P_CASTER_ID := "p_caster"
const P_XUE3_ID := "p_xue3"
const P_XUE2_ID := "p_xue2"
const E_TARGET_ID := "e_target"
const E_OTHER_ID := "e_other"
const E_PROBE_ID := "e_probe"
const P_CASTER_CELL := Vector2i(0, 4)
const P_XUE3_CELL := Vector2i(1, 4)
const P_XUE2_CELL := Vector2i(2, 4)
const E_TARGET_CELL := Vector2i(3, 4)
const E_PROBE_CELL := Vector2i(4, 4)
const E_OTHER_CELL := Vector2i(6, 4)
const DUMMY_HP := 100
const DUMMY_ATK := 1
const XUE3_ATK := 48
const MISDIRECT_DAMAGE := 48
const E_OTHER_AFTER_MISDIRECT := 52
const E_OTHER_AFTER_REDIRECT := 51
const P_XUE2_HP := 32
const P_XUE3_HP := 64

const MISDIRECT_FIELDS := [
	"type", "attacker_id", "chosen_target_id", "chosen_cell",
	"actual_target_id", "actual_cell", "damage", "hp_lost", "target_hp",
	"ranged", "true_damage", "huoyan_bonus", "attack_fx", "dodged", "immune",
]
const DODGE_FIELDS := ["type", "unit_id", "source_id", "source_kind", "cell"]
const CAST_FIELDS := [
	"type", "caster_id", "caster_side", "target_side", "cell", "remaining_turns",
]
const REDIRECT_FIELDS := [
	"type", "actor_id", "actor_side", "action", "ability_id",
	"chosen_target_id", "chosen_cell", "actual_target_id", "actual_cell",
]
const EXPIRED_FIELDS := ["type", "target_side", "owner_side", "reason"]

var _role := "host"
var _elapsed := 0.0
var _since_start := 0.0
var _done := false
var _starting := false
var _flow = null
var _board = null

# 房主阶段
var _host_setup := false
var _host_misdirect_done := false
var _host_ended_first := false
var _host_dodge_checked := false
var _host_cast_done := false
var _host_cast_wait := 0.0
var _host_ended_second := false
var _host_redirect_checked := false
var _host_limited_checked := false
var _host_finish_wait := 0.0

# 客机阶段
var _client_snapshot_count := 0
var _client_saw_format33 := false
var _client_saw_misdirect := false
var _client_sent_dodge_attack := false
var _client_saw_dodge := false
var _client_forged := false
var _client_forge_snapshot_base := 0
var _client_rejection_wait := 0.0
var _client_rejection_checked := false
var _client_saw_cast := false
var _client_sent_confused_attack := false
var _client_saw_redirect := false
var _client_ended_second := false
var _client_saw_expired := false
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
		var result: Dictionary = NetSession.host_lan(port, "小雪测试房")
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "host failed")))
			return
		print("LAN_XIAOXUE_HOST_READY port=%d" % port)
	else:
		await get_tree().create_timer(delay).timeout
		var result: Dictionary = NetSession.join_lan("127.0.0.1", port)
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "client failed")))
			return
		print("LAN_XIAOXUE_CLIENT_JOINED")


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
# 房主：真实命令 → 核心真实结算三机制 → 广播快照
# ---------------------------------------------------------------------------

func _host_tick(state, delta: float) -> void:
	if not _host_setup and _since_start > 1.2:
		_host_setup = true
		_add_units(state)
		_broadcast()
		print("LAN_XIAOXUE_HOST_SETUP active=%s" % str(state.active_side))
		return
	if _host_setup and not _host_misdirect_done and _since_start > 2.0:
		_host_misdirect_done = true
		_host_attack_misdirect(state)
		return
	if _host_misdirect_done and not _host_ended_first and _since_start > 2.8:
		_host_ended_first = true
		_host_end_first(state)
		return
	if _host_ended_first and not _host_dodge_checked \
		and XFORMAT.dodge_seq_of(state) >= 1 and _attack_seq(state) >= 2:
		_host_dodge_checked = true
		if not _host_check_dodge(state):
			return
		return
	if _host_dodge_checked and not _host_cast_done \
		and str(state.active_side) == "player" and int(state.round) >= 2:
		_host_cast_done = true
		_host_cast_wait = 0.0
		_host_cast(state)
		return
	if _host_cast_done and not _host_ended_second:
		_host_cast_wait += delta
		if _host_cast_wait > 0.8:
			_host_ended_second = true
			_host_end_second(state)
		return
	if _host_ended_second and not _host_redirect_checked \
		and XFORMAT.confusion_seq_of(state) >= 2 and _attack_seq(state) >= 3:
		_host_redirect_checked = true
		_host_check_redirect(state)
		return
	if _host_redirect_checked and not _host_limited_checked \
		and str(state.active_side) == "player" and int(state.round) >= 3 \
		and XFORMAT.confusion_seq_of(state) >= 3:
		_host_limited_checked = true
		_host_check_expired_and_limited(state)
		return
	if _host_limited_checked:
		_host_finish_wait += delta
		if _host_finish_wait > 0.5 and _host_state_complete(state):
			_ok(state, "host")


func _host_attack_misdirect(state) -> void:
	if str(state.active_side) != "player":
		_fail("host expected player turn, got %s" % str(state.active_side))
		return
	state.shop_pool_seed = SEED_MISDIRECT
	MisTargetRulesScript.reset_rng(state)
	DodgeRulesScript.reset_rng(state)
	if not _flow.request_attack_unit(P_XUE3_ID, E_TARGET_ID):
		_fail("host request_attack_unit misdirect failed")
		return
	var events := XFORMAT.misdirect_events_of(state)
	if XFORMAT.misdirect_seq_of(state) != 1 or events.size() != 1:
		_fail("host misdirect should produce seq=1 / 1 event, got seq=%d events=%d" % [
			XFORMAT.misdirect_seq_of(state), events.size()
		])
		return
	var event: Dictionary = events[0]
	if str(event.get("type", "")) != "misdirect_attack" \
		or str(event.get("attacker_id", "")) != P_XUE3_ID \
		or str(event.get("chosen_target_id", "")) != E_TARGET_ID \
		or _event_cell(event, "chosen_cell") != E_TARGET_CELL \
		or str(event.get("actual_target_id", "")) != E_OTHER_ID \
		or _event_cell(event, "actual_cell") != E_OTHER_CELL \
		or int(event.get("damage", -1)) != MISDIRECT_DAMAGE \
		or int(event.get("hp_lost", -1)) != MISDIRECT_DAMAGE \
		or int(event.get("target_hp", -1)) != E_OTHER_AFTER_MISDIRECT \
		or not bool(event.get("ranged", false)) \
		or bool(event.get("true_damage", true)) \
		or int(event.get("huoyan_bonus", -1)) != 0 \
		or str(event.get("attack_fx", "x")) != "" \
		or bool(event.get("dodged", true)) or bool(event.get("immune", true)):
		_fail("host misdirect event fields mismatch: %s" % str(event))
		return
	var attacks: Array = state.get_meta("attack_events", [])
	if _attack_seq(state) != 1 or attacks.size() != 1 \
		or str((attacks[0] as Dictionary).get("target_id", "")) != E_OTHER_ID \
		or _event_cell(attacks[0], "target_cell") != E_OTHER_CELL:
		_fail("host misdirect attack_events mismatch: seq=%d %s" % [
			_attack_seq(state), str(attacks)
		])
		return
	if not _host_hp(state, E_OTHER_ID, E_OTHER_AFTER_MISDIRECT) \
		or not _host_hp(state, E_TARGET_ID, DUMMY_HP) \
		or not _host_hp(state, P_XUE3_ID, P_XUE3_HP) \
		or not _host_hp(state, E_PROBE_ID, DUMMY_HP):
		return
	print("LAN_XIAOXUE_HOST_MISDIRECT seq=1 chosen=%s actual=%s damage=%d" % [
		E_TARGET_ID, E_OTHER_ID, MISDIRECT_DAMAGE
	])


func _host_end_first(state) -> void:
	state.shop_pool_seed = SEED_DODGE
	DodgeRulesScript.reset_rng(state)
	MisTargetRulesScript.reset_rng(state)
	_flow._on_end_turn_pressed()
	if str(state.active_side) != "enemy":
		_fail("host end turn 1 should switch active side to enemy, got %s" % str(state.active_side))
		return
	print("LAN_XIAOXUE_HOST_END_TURN_1 active=enemy")


func _host_check_dodge(state) -> bool:
	var events := XFORMAT.dodge_events_of(state)
	if XFORMAT.dodge_seq_of(state) != 1 or events.size() != 1:
		_fail("host dodge should produce seq=1 / 1 event, got %d / %d" % [
			XFORMAT.dodge_seq_of(state), events.size()
		])
		return false
	var event: Dictionary = events[0]
	if str(event.get("type", "")) != "dodge" \
		or str(event.get("unit_id", "")) != P_XUE2_ID \
		or str(event.get("source_id", "")) != E_PROBE_ID \
		or str(event.get("source_kind", "")) != "attack" \
		or _event_cell(event, "cell") != P_XUE2_CELL:
		_fail("host dodge event fields mismatch: %s" % str(event))
		return false
	var attacks: Array = state.get_meta("attack_events", [])
	if _attack_seq(state) != 2 or attacks.size() != 1 \
		or str((attacks[0] as Dictionary).get("target_id", "")) != P_XUE2_ID \
		or _event_cell(attacks[0], "target_cell") != P_XUE2_CELL:
		_fail("host dodge attack_events mismatch: seq=%d %s" % [_attack_seq(state), str(attacks)])
		return false
	if not _host_hp(state, P_XUE2_ID, P_XUE2_HP) \
		or not _host_hp(state, E_OTHER_ID, E_OTHER_AFTER_MISDIRECT):
		return false
	print("LAN_XIAOXUE_HOST_DODGE seq=1 unit=%s hp=%d" % [P_XUE2_ID, P_XUE2_HP])
	return true


func _host_cast(state) -> void:
	state.shop_pool_seed = SEED_CONFUSION
	MisTargetRulesScript.reset_rng(state)
	if not _flow.request_use_ability(P_CASTER_ID, ABILITY_XM, ""):
		_fail("host request_use_ability xuezhongmitu failed")
		return
	var gold_after := int(state.get_player("player").gold)
	if gold_after != 96:
		_fail("host cast should cost 4 gold (100 -> 96), got %d" % gold_after)
		return
	var events := XFORMAT.confusion_events_of(state)
	if XFORMAT.confusion_seq_of(state) != 1 or events.size() != 1:
		_fail("host cast should produce confusion seq=1 / 1 event, got %d / %d" % [
			XFORMAT.confusion_seq_of(state), events.size()
		])
		return
	var cast: Dictionary = events[0]
	var enemy_hero = state.get_hero("enemy")
	if str(cast.get("type", "")) != "confusion_cast" \
		or str(cast.get("caster_id", "")) != P_CASTER_ID \
		or str(cast.get("caster_side", "")) != "player" \
		or str(cast.get("target_side", "")) != "enemy" \
		or _event_cell(cast, "cell") != Vector2i(enemy_hero.pos) \
		or int(cast.get("remaining_turns", -1)) != 1:
		_fail("host confusion_cast event mismatch: %s" % str(cast))
		return
	if TargetConfusionRulesScript.confusion_turns(state, "enemy") != 1 \
		or TargetConfusionRulesScript.confusion_turns(state, "player") != 0:
		_fail("host confusion_turns mismatch after cast")
		return
	if not LimitedSkillRulesScript.is_used(state.find_unit(P_CASTER_ID), ABILITY_XM):
		_fail("host p_caster limited_used missing after cast")
		return
	# 公开快照：players[].confusion_turns / units[].limited_used 可观察。
	var snapshot := SnapshotScript.capture(state, "enemy")
	var players: Dictionary = snapshot.get("players", {})
	if int((players["enemy"] as Dictionary).get("confusion_turns", -1)) != 1 \
		or int((players["player"] as Dictionary).get("confusion_turns", -1)) != 0:
		_fail("host snapshot confusion_turns mismatch: %s" % str(players))
		return
	var limited_public := false
	for raw in snapshot.get("units", []):
		var info: Dictionary = raw
		if str(info.get("id", "")) == P_CASTER_ID \
			and (info.get("limited_used", []) as Array).has(ABILITY_XM):
			limited_public = true
		elif info.has("limited_used") and str(info.get("id", "")) != P_CASTER_ID:
			_fail("host unexpected limited_used on %s" % str(info.get("id", "")))
			return
	if not limited_public:
		_fail("host snapshot missing p_caster limited_used")
		return
	# 同回合再放：被拒且零副作用（金币 / 事件不变）。
	var recast: Dictionary = _flow.director.use_ability(P_CASTER_ID, ABILITY_XM, "")
	if bool(recast.get("ok", false)) \
		or XFORMAT.confusion_seq_of(state) != 1 \
		or int(state.get_player("player").gold) != gold_after:
		_fail("host same-turn recast must be rejected without side effects: %s" % str(recast))
		return
	print("LAN_XIAOXUE_HOST_CAST seq=1 gold=%d rejected_code=%s" % [
		gold_after, str(recast.get("error_code", ""))
	])


func _host_end_second(state) -> void:
	_flow._on_end_turn_pressed()
	if str(state.active_side) != "enemy":
		_fail("host end turn 2 should switch active side to enemy, got %s" % str(state.active_side))
		return
	print("LAN_XIAOXUE_HOST_END_TURN_2 active=enemy round=%d" % int(state.round))


func _host_check_redirect(state) -> void:
	var events := XFORMAT.confusion_events_of(state)
	if XFORMAT.confusion_seq_of(state) != 2 or events.size() != 2:
		_fail("host redirect should produce confusion seq=2 / 2 events, got %d / %d" % [
			XFORMAT.confusion_seq_of(state), events.size()
		])
		return
	var redirect: Dictionary = events[1]
	if str(redirect.get("type", "")) != "confusion_redirect" \
		or str(redirect.get("actor_id", "")) != E_PROBE_ID \
		or str(redirect.get("actor_side", "")) != "enemy" \
		or str(redirect.get("action", "")) != "attack" \
		or str(redirect.get("ability_id", "x")) != "" \
		or str(redirect.get("chosen_target_id", "")) != P_XUE3_ID \
		or _event_cell(redirect, "chosen_cell") != P_XUE3_CELL \
		or str(redirect.get("actual_target_id", "")) != E_OTHER_ID \
		or _event_cell(redirect, "actual_cell") != E_OTHER_CELL:
		_fail("host confusion_redirect event mismatch: %s" % str(redirect))
		return
	var attacks: Array = state.get_meta("attack_events", [])
	if _attack_seq(state) != 3 or attacks.size() != 1 \
		or str((attacks[0] as Dictionary).get("target_id", "")) != E_OTHER_ID \
		or _event_cell(attacks[0], "target_cell") != E_OTHER_CELL:
		_fail("host redirect attack_events mismatch: seq=%d %s" % [
			_attack_seq(state), str(attacks)
		])
		return
	if XFORMAT.misdirect_seq_of(state) != 1 or XFORMAT.dodge_seq_of(state) != 1:
		_fail("host other event streams mutated during redirect")
		return
	if not _host_hp(state, E_OTHER_ID, E_OTHER_AFTER_REDIRECT) \
		or not _host_hp(state, P_XUE3_ID, P_XUE3_HP) \
		or not _host_hp(state, E_TARGET_ID, DUMMY_HP) \
		or not _host_hp(state, P_XUE2_ID, P_XUE2_HP):
		return
	print("LAN_XIAOXUE_HOST_REDIRECT seq=2 actor=%s chosen=%s actual=%s" % [
		E_PROBE_ID, P_XUE3_ID, E_OTHER_ID
	])


func _host_check_expired_and_limited(state) -> void:
	var events := XFORMAT.confusion_events_of(state)
	if XFORMAT.confusion_seq_of(state) != 3 or events.size() != 3:
		_fail("host expired should produce confusion seq=3 / 3 events, got %d / %d" % [
			XFORMAT.confusion_seq_of(state), events.size()
		])
		return
	var expired: Dictionary = events[2]
	if str(expired.get("type", "")) != "confusion_expired" \
		or str(expired.get("target_side", "")) != "enemy" \
		or str(expired.get("owner_side", "")) != "player" \
		or str(expired.get("reason", "")) != "expired":
		_fail("host confusion_expired event mismatch: %s" % str(expired))
		return
	if TargetConfusionRulesScript.confusion_turns(state, "enemy") != 0 \
		or TargetConfusionRulesScript.confusion_turns(state, "player") != 0:
		_fail("host confusion_turns should be 0 after expiry")
		return
	if not LimitedSkillRulesScript.is_used(state.find_unit(P_CASTER_ID), ABILITY_XM):
		_fail("host p_caster limited_used lost after turn change")
		return
	var gold_before := int(state.get_player("player").gold)
	var recast: Dictionary = _flow.director.use_ability(P_CASTER_ID, ABILITY_XM, "")
	if bool(recast.get("ok", false)) \
		or str(recast.get("error_code", "")) != "ERR_LIMITED_USED":
		_fail("host next-turn limited recast should fail ERR_LIMITED_USED, got %s" % str(recast))
		return
	if XFORMAT.confusion_seq_of(state) != 3 \
		or int(state.get_player("player").gold) != gold_before \
		or LimitedSkillRulesScript.used_ids(state.find_unit(P_CASTER_ID)).size() != 1:
		_fail("host rejected limited recast must have zero side effects")
		return
	print("LAN_XIAOXUE_HOST_LIMITED_REJECTED code=ERR_LIMITED_USED gold=%d" % gold_before)


func _host_state_complete(state) -> bool:
	return _host_limited_checked \
		and XFORMAT.misdirect_seq_of(state) == 1 \
		and XFORMAT.dodge_seq_of(state) == 1 \
		and XFORMAT.confusion_seq_of(state) == 3 \
		and _host_hp(state, E_OTHER_ID, E_OTHER_AFTER_REDIRECT)


func _add_units(state) -> void:
	var config = get_node_or_null("/root/ConfigDB")
	if config == null:
		_fail("ConfigDB missing for xiaoxue setup")
		return
	var xue_def: Dictionary = config.get_piece("xiaoxue")
	var dummy_def := {
		"stats": {"hp": DUMMY_HP, "atk": DUMMY_ATK, "mov": 1, "rng": 7},
		"attack_pattern": "any",
		"move_pattern": "any",
		"rarity": 1,
		"abilities": ["basic_attack"],
	}
	# 入场顺序决定 units_by_entry 候选顺序：p_caster(3) p_xue3(4) p_xue2(5)
	# e_target(6) e_other(7) e_probe(8)；英雄固定 entry_seq 1/2。
	_add_unit(state, P_CASTER_ID, "xiaoxue", xue_def, "player", P_CASTER_CELL, 3)
	_add_unit(state, P_XUE3_ID, "xiaoxue", xue_def, "player", P_XUE3_CELL, 3)
	_add_unit(state, P_XUE2_ID, "xiaoxue", xue_def, "player", P_XUE2_CELL, 2)
	_add_unit(state, E_TARGET_ID, "ink_blade", dummy_def, "enemy", E_TARGET_CELL, 1)
	_add_unit(state, E_OTHER_ID, "ink_blade", dummy_def, "enemy", E_OTHER_CELL, 1)
	_add_unit(state, E_PROBE_ID, "ink_blade", dummy_def, "enemy", E_PROBE_CELL, 1)


func _add_unit(
	state, unit_id: String, def_id: String, data: Dictionary, side: String,
	cell: Vector2i, star: int
) -> void:
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, def_id, data, side, cell, star)
	# 直接注入的单位按星级解析属性（等价于部署/三合后的最终属性，含 stats_by_star 的 mov/rng）。
	StarRulesScript.apply_to_unit(unit, data)
	unit.entry_seq = state.next_entry_seq()
	unit.entered_board_this_turn = false
	unit.summoned_this_turn = false
	unit.has_acted_this_turn = false
	state.get_player(side).add_unit(unit)
	if not state.board.place(unit_id, cell):
		_fail("host could not place %s at %s" % [unit_id, str(cell)])


func _host_hp(state, unit_id: String, expected: int) -> bool:
	var unit = state.find_unit(unit_id)
	if unit == null:
		_fail("host missing unit %s" % unit_id)
		return false
	if int(unit.hp) != expected:
		_fail("host hp mismatch %s=%d (expect %d)" % [unit_id, int(unit.hp), expected])
		return false
	return true


func _broadcast() -> void:
	_flow._broadcast_snapshot()
	_flow._refresh()


# ---------------------------------------------------------------------------
# 客机：只读公开快照 + 公开事件切片（不本地掷骰 / 不预测 / 不回滚）
# ---------------------------------------------------------------------------

func _on_snapshot_received(snapshot: Dictionary) -> void:
	_client_snapshot_count += 1
	var problem := _validate_snapshot(snapshot)
	if problem != "":
		_fail(problem)
		return
	_client_saw_format33 = true


func _validate_snapshot(snapshot: Dictionary) -> String:
	var format := int(snapshot.get("format", 0))
	if format < 37:
		return "client expected format >= 37, got %d" % format
	if snapshot.has("shop_pool_remaining"):
		return "online snapshot must not leak shop pool remaining"
	for prefix in ["misdirect", "confusion", "dodge"]:
		var seq_key: String = str(prefix) + "_seq"
		var events_key: String = str(prefix) + "_events"
		if not snapshot.has(seq_key) or typeof(snapshot.get(events_key)) != TYPE_ARRAY:
			return "format 35 snapshot missing %s / %s" % [seq_key, events_key]
		var seq := int(snapshot.get(seq_key, -1))
		var events: Array = snapshot.get(events_key, [])
		if seq < 0 or seq != events.size():
			return "client %s != events size (%d vs %d)" % [seq_key, seq, events.size()]
	for raw in snapshot.get("misdirect_events", []):
		if typeof(raw) != TYPE_DICTIONARY:
			return "misdirect event not dict"
		var info: Dictionary = raw
		if info.size() != 15:
			return "misdirect event should expose exactly 15 public fields: %s" % str(info)
		for field in MISDIRECT_FIELDS:
			if not info.has(field):
				return "misdirect event missing %s" % field
		if str(info.get("type", "")) != "misdirect_attack":
			return "misdirect event bad type: %s" % str(info)
		if not _cell_dict_ok(info.get("chosen_cell", null)) \
			or not _cell_dict_ok(info.get("actual_cell", null)):
			return "misdirect event bad cell: %s" % str(info)
	for raw in snapshot.get("confusion_events", []):
		if typeof(raw) != TYPE_DICTIONARY:
			return "confusion event not dict"
		var info: Dictionary = raw
		var event_type := str(info.get("type", ""))
		var fields: Array = []
		if event_type == "confusion_cast":
			fields = CAST_FIELDS
		elif event_type == "confusion_redirect":
			fields = REDIRECT_FIELDS
		elif event_type == "confusion_expired":
			fields = EXPIRED_FIELDS
		else:
			return "confusion event bad type: %s" % str(info)
		if info.size() != fields.size():
			return "confusion %s should expose exactly %d public fields: %s" % [
				event_type, fields.size(), str(info)
			]
		for field in fields:
			if not info.has(field):
				return "confusion %s missing %s" % [event_type, field]
		if event_type == "confusion_cast" and not _cell_dict_ok(info.get("cell", null)):
			return "confusion_cast bad cell: %s" % str(info)
		if event_type == "confusion_redirect":
			if not _cell_dict_ok(info.get("chosen_cell", null)) \
				or not _cell_dict_ok(info.get("actual_cell", null)):
				return "confusion_redirect bad cell: %s" % str(info)
			if not ["attack", "ability", "enhancement"].has(str(info.get("action", ""))):
				return "confusion_redirect bad action: %s" % str(info)
	for raw in snapshot.get("dodge_events", []):
		if typeof(raw) != TYPE_DICTIONARY:
			return "dodge event not dict"
		var info: Dictionary = raw
		if info.size() != 5:
			return "dodge event should expose exactly 5 public fields: %s" % str(info)
		for field in DODGE_FIELDS:
			if not info.has(field):
				return "dodge event missing %s" % field
		if str(info.get("type", "")) != "dodge":
			return "dodge event bad type: %s" % str(info)
		if not ["attack", "counterattack", "thorns", "skill"].has(str(info.get("source_kind", ""))):
			return "dodge event bad source_kind: %s" % str(info)
		if not _cell_dict_ok(info.get("cell", null)):
			return "dodge event bad cell: %s" % str(info)
	var players: Dictionary = snapshot.get("players", {})
	if typeof(players) != TYPE_DICTIONARY:
		return "snapshot players not dict"
	for side in ["player", "enemy"]:
		var p_info = players.get(side, null)
		if typeof(p_info) != TYPE_DICTIONARY:
			return "snapshot missing players.%s" % side
		if not (p_info as Dictionary).has("confusion_turns"):
			return "format 35 snapshot missing players.%s.confusion_turns" % side
		var turns = (p_info as Dictionary).get("confusion_turns")
		if typeof(turns) != TYPE_INT and typeof(turns) != TYPE_FLOAT:
			return "players.%s.confusion_turns not number: %s" % [side, str(turns)]
		if int(turns) < 0 or int(turns) > 12:
			return "players.%s.confusion_turns out of range: %d" % [side, int(turns)]
	var c_seq := int(snapshot.get("confusion_seq", 0))
	var expected_enemy_turns := 1 if (c_seq == 1 or c_seq == 2) else 0
	if int((players["enemy"] as Dictionary).get("confusion_turns", -1)) != expected_enemy_turns:
		return "players.enemy.confusion_turns mismatch seq=%d: %s" % [
			c_seq, str(players["enemy"])
		]
	if int((players["player"] as Dictionary).get("confusion_turns", -1)) != 0:
		return "players.player.confusion_turns should be 0: %s" % str(players["player"])
	var p_caster_limited := false
	for raw in snapshot.get("units", []):
		if typeof(raw) != TYPE_DICTIONARY:
			return "unit entry not dict"
		var info: Dictionary = raw
		if not info.has("limited_used"):
			continue
		var used = info.get("limited_used")
		if typeof(used) != TYPE_ARRAY or (used as Array).size() > 16:
			return "unit limited_used shape invalid: %s" % str(info)
		for item in used:
			if typeof(item) != TYPE_STRING or str(item) == "" or str(item).length() > 64:
				return "unit limited_used item invalid: %s" % str(item)
		if str(info.get("id", "")) != P_CASTER_ID:
			return "only p_caster may carry limited_used, got %s" % str(info.get("id", ""))
		if (used as Array).has(ABILITY_XM):
			p_caster_limited = true
	if c_seq >= 1 and not p_caster_limited:
		return "snapshot missing p_caster limited_used after cast (confusion_seq=%d)" % c_seq
	if c_seq == 0 and p_caster_limited:
		return "p_caster limited_used leaked before cast"
	var pending = snapshot.get("pending_merge", {})
	if typeof(pending) == TYPE_DICTIONARY and not (pending as Dictionary).is_empty():
		return "unexpected pending_merge in xiaoxue fixture"
	return ""


func _client_tick(state, delta: float) -> void:
	if not _client_saw_format33:
		return
	if not _client_saw_misdirect and XFORMAT.misdirect_seq_of(state) >= 1:
		if not _check_client_misdirect(state):
			return
		_client_saw_misdirect = true
		return
	if _client_saw_misdirect and not _client_sent_dodge_attack \
		and str(state.active_side) == "enemy" and _attack_seq(state) < 2:
		_client_sent_dodge_attack = true
		if not _flow.request_attack_unit(E_PROBE_ID, P_XUE2_ID):
			_fail("client request_attack_unit dodge failed")
			return
		print("LAN_XIAOXUE_CLIENT_SENT_DODGE_ATTACK")
		return
	if _client_sent_dodge_attack and not _client_saw_dodge \
		and XFORMAT.dodge_seq_of(state) >= 1 and _attack_seq(state) >= 2:
		if not _check_client_dodge(state):
			return
		_client_saw_dodge = true
		return
	if _client_saw_dodge and not _client_forged:
		_client_forged = true
		_client_forge_snapshot_base = _client_snapshot_count
		if not NetSession.send_match_command("use_ability", {
			"caster": P_CASTER_ID, "ability": ABILITY_XM, "target": "",
		}):
			_fail("client could not send forged use_ability")
			return
		if not NetSession.send_match_command("set_confusion", {
			"confusion_seq": 999, "confusion_events": [],
		}):
			_fail("client could not send forged set_confusion")
			return
		print("LAN_XIAOXUE_CLIENT_FORGED_SENT active=enemy")
		return
	if _client_forged and not _client_rejection_checked:
		_client_rejection_wait += delta
		if _client_snapshot_count >= _client_forge_snapshot_base + 2:
			_client_rejection_checked = true
			if XFORMAT.misdirect_seq_of(state) != 1 or XFORMAT.dodge_seq_of(state) != 1 \
				or XFORMAT.confusion_seq_of(state) != 0 or _attack_seq(state) != 2:
				_fail("forged commands must not change event seqs")
				return
			if not _client_hp(state, E_OTHER_ID, E_OTHER_AFTER_MISDIRECT) \
				or not _client_hp(state, P_XUE2_ID, P_XUE2_HP):
				return
			print("LAN_XIAOXUE_CLIENT_SAW_REJECTION resync=%d" % [
				_client_snapshot_count - _client_forge_snapshot_base
			])
			_flow._sync.on_end_turn_pressed()
			print("LAN_XIAOXUE_CLIENT_END_TURN_1")
			return
		if _client_rejection_wait > 5.0:
			_fail("forged commands should trigger authoritative resync snapshots (got %d)" % [
				_client_snapshot_count - _client_forge_snapshot_base
			])
		return
	if _client_rejection_checked and not _client_saw_cast \
		and XFORMAT.confusion_seq_of(state) >= 1:
		if not _check_client_cast(state):
			return
		_client_saw_cast = true
		return
	if _client_saw_cast and not _client_sent_confused_attack \
		and str(state.active_side) == "enemy" and XFORMAT.confusion_seq_of(state) == 1:
		_client_sent_confused_attack = true
		if not _flow.request_attack_unit(E_PROBE_ID, P_XUE3_ID):
			_fail("client request_attack_unit confused failed")
			return
		print("LAN_XIAOXUE_CLIENT_SENT_CONFUSED_ATTACK")
		return
	if _client_sent_confused_attack and not _client_saw_redirect \
		and XFORMAT.confusion_seq_of(state) >= 2:
		if not _check_client_redirect(state):
			return
		_client_saw_redirect = true
		return
	if _client_saw_redirect and not _client_ended_second:
		_client_ended_second = true
		_flow._sync.on_end_turn_pressed()
		print("LAN_XIAOXUE_CLIENT_END_TURN_2")
		return
	if _client_ended_second and not _client_saw_expired \
		and XFORMAT.confusion_seq_of(state) >= 3:
		if not _check_client_expired(state):
			return
		_client_saw_expired = true
		_client_finish_wait = 0.0
		return
	if _client_saw_expired:
		_client_finish_wait += delta
		if _client_finish_wait > 2.0:
			_ok(state, "client")


func _check_client_misdirect(state) -> bool:
	if XFORMAT.misdirect_seq_of(state) != 1:
		return _fail_bool("client misdirect seq expected 1")
	var events := XFORMAT.misdirect_events_of(state)
	if events.size() != 1 or typeof(events[0]) != TYPE_DICTIONARY:
		return _fail_bool("client misdirect events size=%d" % events.size())
	var event: Dictionary = events[0]
	if str(event.get("type", "")) != "misdirect_attack" \
		or str(event.get("attacker_id", "")) != P_XUE3_ID \
		or str(event.get("chosen_target_id", "")) != E_TARGET_ID \
		or _event_cell(event, "chosen_cell") != E_TARGET_CELL \
		or str(event.get("actual_target_id", "")) != E_OTHER_ID \
		or _event_cell(event, "actual_cell") != E_OTHER_CELL \
		or int(event.get("damage", -1)) != MISDIRECT_DAMAGE \
		or int(event.get("hp_lost", -1)) != MISDIRECT_DAMAGE \
		or int(event.get("target_hp", -1)) != E_OTHER_AFTER_MISDIRECT \
		or not bool(event.get("ranged", false)) \
		or bool(event.get("true_damage", true)) \
		or int(event.get("huoyan_bonus", -1)) != 0 \
		or str(event.get("attack_fx", "x")) != "" \
		or bool(event.get("dodged", true)) or bool(event.get("immune", true)):
		return _fail_bool("client misdirect event fields mismatch: %s" % str(event))
	var attacks: Array = state.get_meta("attack_events", [])
	if _attack_seq(state) != 1 or attacks.size() != 1 \
		or str((attacks[0] as Dictionary).get("target_id", "")) != E_OTHER_ID \
		or _event_cell(attacks[0], "target_cell") != E_OTHER_CELL:
		return _fail_bool("client misdirect attack_events mismatch: %s" % str(attacks))
	if not _client_hp(state, E_OTHER_ID, E_OTHER_AFTER_MISDIRECT) \
		or not _client_hp(state, E_TARGET_ID, DUMMY_HP) \
		or not _client_hp(state, P_XUE3_ID, P_XUE3_HP) \
		or not _client_hp(state, E_PROBE_ID, DUMMY_HP):
		return false
	print("LAN_XIAOXUE_CLIENT_SAW_MISDIRECT seq=1 actual=%s hp=%d" % [
		E_OTHER_ID, E_OTHER_AFTER_MISDIRECT
	])
	return true


func _check_client_dodge(state) -> bool:
	if XFORMAT.dodge_seq_of(state) != 1:
		return _fail_bool("client dodge seq expected 1")
	var events := XFORMAT.dodge_events_of(state)
	if events.size() != 1 or typeof(events[0]) != TYPE_DICTIONARY:
		return _fail_bool("client dodge events size=%d" % events.size())
	var event: Dictionary = events[0]
	if str(event.get("type", "")) != "dodge" \
		or str(event.get("unit_id", "")) != P_XUE2_ID \
		or str(event.get("source_id", "")) != E_PROBE_ID \
		or str(event.get("source_kind", "")) != "attack" \
		or _event_cell(event, "cell") != P_XUE2_CELL:
		return _fail_bool("client dodge event fields mismatch: %s" % str(event))
	var attacks: Array = state.get_meta("attack_events", [])
	if _attack_seq(state) != 2 or attacks.size() != 1 \
		or str((attacks[0] as Dictionary).get("target_id", "")) != P_XUE2_ID \
		or _event_cell(attacks[0], "target_cell") != P_XUE2_CELL:
		return _fail_bool("client dodge attack_events mismatch: %s" % str(attacks))
	if not _client_hp(state, P_XUE2_ID, P_XUE2_HP) \
		or not _client_hp(state, E_OTHER_ID, E_OTHER_AFTER_MISDIRECT):
		return false
	print("LAN_XIAOXUE_CLIENT_SAW_DODGE seq=1 unit=%s hp=%d" % [P_XUE2_ID, P_XUE2_HP])
	return true


func _check_client_cast(state) -> bool:
	if XFORMAT.confusion_seq_of(state) != 1:
		return _fail_bool("client confusion seq expected 1 after cast")
	var events := XFORMAT.confusion_events_of(state)
	if events.size() != 1 or typeof(events[0]) != TYPE_DICTIONARY:
		return _fail_bool("client confusion events size=%d" % events.size())
	var cast: Dictionary = events[0]
	var enemy_hero = state.get_hero("enemy")
	if enemy_hero == null:
		return _fail_bool("client mirror missing enemy hero")
	if str(cast.get("type", "")) != "confusion_cast" \
		or str(cast.get("caster_id", "")) != P_CASTER_ID \
		or str(cast.get("caster_side", "")) != "player" \
		or str(cast.get("target_side", "")) != "enemy" \
		or _event_cell(cast, "cell") != Vector2i(enemy_hero.pos) \
		or int(cast.get("remaining_turns", -1)) != 1:
		return _fail_bool("client confusion_cast mismatch: %s" % str(cast))
	if TargetConfusionRulesScript.confusion_turns(state, "enemy") != 1 \
		or TargetConfusionRulesScript.confusion_turns(state, "player") != 0:
		return _fail_bool("client confusion_turns mismatch after cast")
	var active: Dictionary = TargetConfusionRulesScript.active_confusion(state, "enemy")
	if str(active.get("caster_side", "")) != "player" \
		or absf(float(active.get("chance", 0.0)) - 0.5) > 0.0001:
		return _fail_bool("client restored confusion payload mismatch: %s" % str(active))
	if not LimitedSkillRulesScript.is_used(state.find_unit(P_CASTER_ID), ABILITY_XM):
		return _fail_bool("client p_caster limited_used not restored")
	if not _client_hp(state, E_OTHER_ID, E_OTHER_AFTER_MISDIRECT) \
		or not _client_hp(state, P_XUE2_ID, P_XUE2_HP) \
		or not _client_hp(state, P_XUE3_ID, P_XUE3_HP) \
		or not _client_hp(state, E_TARGET_ID, DUMMY_HP):
		return false
	print("LAN_XIAOXUE_CLIENT_SAW_CAST seq=1 turns=1")
	return true


func _check_client_redirect(state) -> bool:
	if XFORMAT.confusion_seq_of(state) != 2:
		return _fail_bool("client confusion seq expected 2 after redirect")
	var events := XFORMAT.confusion_events_of(state)
	if events.size() != 2 or typeof(events[1]) != TYPE_DICTIONARY:
		return _fail_bool("client confusion events size=%d" % events.size())
	var redirect: Dictionary = events[1]
	if str(redirect.get("type", "")) != "confusion_redirect" \
		or str(redirect.get("actor_id", "")) != E_PROBE_ID \
		or str(redirect.get("actor_side", "")) != "enemy" \
		or str(redirect.get("action", "")) != "attack" \
		or str(redirect.get("ability_id", "x")) != "" \
		or str(redirect.get("chosen_target_id", "")) != P_XUE3_ID \
		or _event_cell(redirect, "chosen_cell") != P_XUE3_CELL \
		or str(redirect.get("actual_target_id", "")) != E_OTHER_ID \
		or _event_cell(redirect, "actual_cell") != E_OTHER_CELL:
		return _fail_bool("client confusion_redirect mismatch: %s" % str(redirect))
	var attacks: Array = state.get_meta("attack_events", [])
	if _attack_seq(state) != 3 or attacks.size() != 1 \
		or str((attacks[0] as Dictionary).get("target_id", "")) != E_OTHER_ID \
		or _event_cell(attacks[0], "target_cell") != E_OTHER_CELL:
		return _fail_bool("client redirect attack_events mismatch: %s" % str(attacks))
	if XFORMAT.misdirect_seq_of(state) != 1 or XFORMAT.dodge_seq_of(state) != 1:
		return _fail_bool("client other event streams mutated during redirect")
	if not _client_hp(state, E_OTHER_ID, E_OTHER_AFTER_REDIRECT) \
		or not _client_hp(state, P_XUE3_ID, P_XUE3_HP) \
		or not _client_hp(state, E_TARGET_ID, DUMMY_HP) \
		or not _client_hp(state, P_XUE2_ID, P_XUE2_HP):
		return false
	print("LAN_XIAOXUE_CLIENT_SAW_REDIRECT seq=2 actual=%s hp=%d" % [
		E_OTHER_ID, E_OTHER_AFTER_REDIRECT
	])
	return true


func _check_client_expired(state) -> bool:
	if XFORMAT.confusion_seq_of(state) != 3:
		return _fail_bool("client confusion seq expected 3 after expiry")
	var events := XFORMAT.confusion_events_of(state)
	if events.size() != 3 or typeof(events[2]) != TYPE_DICTIONARY:
		return _fail_bool("client confusion events size=%d" % events.size())
	var expired: Dictionary = events[2]
	if str(expired.get("type", "")) != "confusion_expired" \
		or str(expired.get("target_side", "")) != "enemy" \
		or str(expired.get("owner_side", "")) != "player" \
		or str(expired.get("reason", "")) != "expired":
		return _fail_bool("client confusion_expired mismatch: %s" % str(expired))
	if TargetConfusionRulesScript.confusion_turns(state, "enemy") != 0 \
		or TargetConfusionRulesScript.confusion_turns(state, "player") != 0:
		return _fail_bool("client confusion_turns should be 0 after expiry")
	if not LimitedSkillRulesScript.is_used(state.find_unit(P_CASTER_ID), ABILITY_XM):
		return _fail_bool("client p_caster limited_used lost after rematch-free turn change")
	if not _client_hp(state, E_OTHER_ID, E_OTHER_AFTER_REDIRECT) \
		or not _client_hp(state, P_XUE3_ID, P_XUE3_HP) \
		or not _client_hp(state, P_XUE2_ID, P_XUE2_HP):
		return false
	print("LAN_XIAOXUE_CLIENT_SAW_EXPIRED seq=3 turns=0")
	return true


func _client_hp(state, unit_id: String, expected: int) -> bool:
	var unit = state.find_unit(unit_id)
	if unit == null:
		return _fail_bool("client missing unit %s" % unit_id)
	if int(unit.hp) != expected:
		return _fail_bool("client hp mismatch %s=%d (expect %d)" % [
			unit_id, int(unit.hp), expected
		])
	return true


func _fail_bool(message: String) -> bool:
	_fail(message)
	return false


# ---------------------------------------------------------------------------
# 公开字段工具
# ---------------------------------------------------------------------------

static func _attack_seq(state) -> int:
	return int(state.get_meta("attack_seq", 0))


static func _cell_dict_ok(raw) -> bool:
	if typeof(raw) != TYPE_DICTIONARY:
		return false
	var cell: Dictionary = raw
	for axis in ["col", "row"]:
		var value = cell.get(axis, null)
		if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
			return false
		if int(value) < 0 or int(value) > SnapshotFormatScript.COINFLIP_CELL_MAX:
			return false
	return true


static func _event_cell(event: Dictionary, field: String) -> Vector2i:
	var raw = event.get(field, null)
	if typeof(raw) == TYPE_VECTOR2I:
		return raw
	if typeof(raw) != TYPE_DICTIONARY:
		return Vector2i(-1, -1)
	var cell: Dictionary = raw
	return Vector2i(int(cell.get("col", -1)), int(cell.get("row", -1)))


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
	print("LAN_XIAOXUE_READY role=%s local_side=%s" % [_role, str(NetSession.local_side)])


func _ok(state, role: String) -> void:
	if _done:
		return
	_done = true
	print("LAN_XIAOXUE_OK role=%s active=%s misdirect=%d dodge=%d confusion=%d" % [
		role, str(state.active_side), XFORMAT.misdirect_seq_of(state),
		XFORMAT.dodge_seq_of(state), XFORMAT.confusion_seq_of(state)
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
	if _role == "client" and _client_saw_expired:
		_ok(_flow.director.state, "client")
		return
	_fail(reason)


func _fail(message: String) -> void:
	if _done:
		return
	_done = true
	printerr("LAN_XIAOXUE_FAIL role=%s: %s" % [_role, message])
	NetSession.leave_session()
	get_tree().quit(1)


func _read_arg(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(key + "="):
			return arg.substr(key.length() + 1)
	return fallback
