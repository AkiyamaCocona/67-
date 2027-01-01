extends "res://tests/test_case.gd"

## 客机峰哥 `feng_ge` / 被动「援盾」（format 36）公开事件消费链路与快照契约：
## - FORMAT_VERSION = 36 / ACCEPTED_FORMATS = [35, 36]，旧 35 缺省兼容并清残留，
##   旧 34 / 未来 37 拒收；
## - 顶层公开全量累积 divine_shield_seq / divine_shield_events（divine_shield_echo，
##   恰好 8 字段）；白名单捕获、属性 + meta 双写、公开视角一致、无新隐藏信息；
## - 负例（seq != size、缺字段、非法 side/cell/id、超长 id、超上限、只缺其一）；
## - 客机按 [before:after] 新切片回放游标幂等（只测数据契约，不调用 coder-ui 表现类）；
## - 无新命令，客机不本地判定 / 不预测 / 不回滚。

const MatchStateScript = preload("res://core/model/match_state.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const SnapshotScript = preload("res://core/net/match_snapshot.gd")
const FormatScript = preload("res://core/net/match_snapshot_format.gd")
const FengGeFormat = preload("res://core/net/match_snapshot_format_feng_ge.gd")
const FengGeValidate = preload("res://core/net/match_snapshot_validate_feng_ge.gd")

const ABILITY_ID := "feng_ge_yundun"
const EVENT_FIELDS := [
	"type", "caster_id", "caster_side", "broken_unit_id", "broken_side",
	"broken_cell", "caster_cell", "ability_id",
]


func _hero_def() -> Dictionary:
	return {
		"is_hero": true,
		"rarity": 0,
		"stats": {"hp": 30, "atk": 1, "mov": 1, "rng": 1},
	}


func _state():
	var state = MatchStateScript.new()
	var ok: bool = state.setup(
		{"first_side": "player", "max_rounds": 5, "heroes": {"player": "h_p", "enemy": "h_e"}},
		{"h_p": _hero_def(), "h_e": _hero_def()},
		{
			"cols": 8,
			"rows": 8,
			"hero_start": {
				"player": {"col": 3, "row": 7},
				"enemy": {"col": 4, "row": 0},
			},
		}
	)
	assert_true(ok, "state setup")
	return state


func _echo_event(
	caster_id := "p_feng", caster_cell = Vector2i(3, 6),
	broken_unit_id := "p_ally", broken_cell = Vector2i(4, 6),
	broken_side := "player", caster_side := "player"
) -> Dictionary:
	return {
		"type": "divine_shield_echo",
		"caster_id": caster_id,
		"caster_side": caster_side,
		"broken_unit_id": broken_unit_id,
		"broken_side": broken_side,
		"broken_cell": broken_cell,
		"caster_cell": caster_cell,
		"ability_id": ABILITY_ID,
		"core_only": "drop",
	}


func _seed_state(events: Array):
	var state = _state()
	MatchFlowScript.start_match(state)
	FengGeFormat.set_divine_shield_events(state, events.size(), events)
	return state


## 1) format 36 契约 + capture→validate→apply roundtrip（8 字段白名单、属性 + meta 镜像）。
func test_format36_divine_shield_echo_roundtrip_public_fields_and_mirror() -> void:
	assert_eq(FormatScript.FORMAT_VERSION, 37, "FORMAT_VERSION is 37")
	assert_eq(FormatScript.ACCEPTED_FORMATS, [36, 37], "ACCEPTED_FORMATS is [36, 37]")
	assert_eq(FengGeFormat.DIVINE_SHIELD_EVENT_FIELDS.size(), 8, "8 event fields")

	var state = _seed_state([
		_echo_event("p_feng", Vector2i(3, 6), "p_ally", Vector2i(4, 6)),
		_echo_event("e_feng", Vector2i(4, 1), "e_ally", Vector2i(3, 1), "enemy", "enemy"),
	])
	var snapshot := SnapshotScript.capture(state, "enemy")
	assert_eq(int(snapshot.get("format", 0)), 37, "format 36 snapshot")
	assert_true(SnapshotScript.is_valid(snapshot), "format 36 snapshot valid")
	assert_eq(snapshot.get("divine_shield_seq"), 2, "divine_shield_seq == events size")
	var events: Array = snapshot.get("divine_shield_events", [])
	assert_eq(events.size(), 2, "two public divine_shield_echo events")
	var first: Dictionary = events[0]
	assert_eq(first.size(), 8, "event exactly 8 public fields")
	for field in EVENT_FIELDS:
		assert_true(first.has(field), "event field %s present" % field)
	assert_false(first.has("core_only"), "core extra field dropped by whitelist")
	assert_eq(str(first.get("type", "")), "divine_shield_echo", "event type")
	assert_eq(str(first.get("caster_id", "")), "p_feng", "event caster_id")
	assert_eq(str(first.get("caster_side", "")), "player", "event caster_side")
	assert_eq(str(first.get("broken_unit_id", "")), "p_ally", "event broken_unit_id")
	assert_eq(str(first.get("broken_side", "")), "player", "event broken_side")
	assert_eq(first.get("broken_cell", {}), {"col": 4, "row": 6}, "broken_cell {col,row}")
	assert_eq(first.get("caster_cell", {}), {"col": 3, "row": 6}, "caster_cell {col,row}")
	assert_eq(str(first.get("ability_id", "")), ABILITY_ID, "event ability_id")
	var second: Dictionary = events[1]
	assert_eq(str(second.get("caster_side", "")), "enemy", "second event enemy caster_side")
	assert_eq(second.get("caster_cell", {}), {"col": 4, "row": 1}, "second caster_cell")

	# 公开视角一致 / 无新隐藏信息：池余量仍私有，对手商店格不泄露。
	var public_full := SnapshotScript.capture(state)
	assert_eq(public_full.get("divine_shield_events"), events, "both viewers see same events")
	assert_false(snapshot.has("shop_pool_remaining"), "online snapshot hides pool counts")
	var players: Dictionary = snapshot.get("players", {})
	assert_false((players["player"] as Dictionary).has("shop_slots"), "opponent shop hidden")
	assert_true((players["enemy"] as Dictionary).has("shop_slots"), "own shop included")

	# apply → 镜像（属性 + meta 双写、accessor 一致），重复 apply 幂等。
	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply format 36 snapshot")
	assert_eq(int(mirror.divine_shield_seq), 2, "mirror divine_shield_seq property")
	assert_eq((mirror.divine_shield_events as Array).size(), 2, "mirror events property")
	assert_eq(int(mirror.get_meta("divine_shield_seq", -1)), 2, "mirror seq meta")
	assert_eq((mirror.get_meta("divine_shield_events", []) as Array).size(), 2, "mirror events meta")
	assert_eq(FengGeFormat.divine_shield_seq_of(mirror), 2, "seq accessor")
	assert_eq(FengGeFormat.divine_shield_events_of(mirror).size(), 2, "events accessor")
	assert_eq((mirror.divine_shield_events[0] as Dictionary).get("broken_cell", {}),
		{"col": 4, "row": 6}, "mirror broken_cell {col,row} dict")
	assert_true(SnapshotScript.apply(snapshot, mirror), "re-apply same snapshot idempotent")
	assert_eq(int(mirror.divine_shield_seq), 2, "idempotent mirror seq")

	# 未知额外字段容忍（前向兼容）。
	var with_extras := snapshot.duplicate(true)
	((with_extras["divine_shield_events"] as Array)[0] as Dictionary)["future_field"] = 1
	assert_true(SnapshotScript.is_valid(with_extras), "unknown extra fields tolerated")


## 2) 旧 format 36 缺省兼容 + 清残留；旧 35 / 未来 38 拒收。
func test_format35_legacy_defaults_and_clears_residue() -> void:
	var state = _seed_state([_echo_event()])
	var snapshot := SnapshotScript.capture(state, "enemy")
	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "seed mirror with format 36 fields")
	assert_eq(int(mirror.divine_shield_seq), 1, "seeded mirror seq")

	var legacy := snapshot.duplicate(true)
	legacy["format"] = 36
	legacy.erase("divine_shield_seq")
	legacy.erase("divine_shield_events")
	assert_true(SnapshotScript.is_valid(legacy), "legacy format 35 (missing new fields) valid")
	assert_true(SnapshotScript.apply(legacy, mirror), "apply legacy format 35 snapshot")
	assert_eq(int(mirror.divine_shield_seq), 0, "legacy clears stale seq property")
	assert_eq((mirror.divine_shield_events as Array).size(), 0, "legacy clears stale events")
	assert_eq(FengGeFormat.divine_shield_seq_of(mirror), 0, "legacy clears seq accessor")
	assert_eq(int(mirror.get_meta("divine_shield_seq", -1)), 0, "legacy clears seq meta")
	assert_eq(FengGeFormat.divine_shield_events_of(mirror).size(), 0,
		"legacy clears events accessor")

	# 新局空快照同样清空残留。
	assert_true(SnapshotScript.apply(snapshot, mirror), "re-seed mirror")
	var fresh_snap := SnapshotScript.capture(_state(), "enemy")
	assert_true(SnapshotScript.apply(fresh_snap, mirror), "apply fresh game snapshot")
	assert_eq(int(mirror.divine_shield_seq), 0, "fresh game clears seq")

	# 拒收：35（过旧）、38（未来）；36 / 37 接受。
	for bad_format in [35, 38]:
		var bad := snapshot.duplicate(true)
		bad["format"] = bad_format
		assert_false(SnapshotScript.is_valid(bad),
			"format %d rejected by ACCEPTED [36,37]" % bad_format)


## 3) 负向校验：成对 / seq == size / 上限 / 8 字段 / 类型 / 枚举 / 格。
func test_format36_divine_shield_negative_validation() -> void:
	var state = _seed_state([_echo_event()])
	var snapshot := SnapshotScript.capture(state)
	assert_true(SnapshotScript.is_valid(snapshot), "base format 36 snapshot valid")

	# 只缺其一 → 拒；seq 与 events.size() 不符 / 非法 seq 值 → 拒。
	var missing_seq := snapshot.duplicate(true)
	missing_seq.erase("divine_shield_seq")
	assert_false(SnapshotScript.is_valid(missing_seq), "events without seq rejected")
	var missing_events := snapshot.duplicate(true)
	missing_events.erase("divine_shield_events")
	assert_false(SnapshotScript.is_valid(missing_events), "seq without events rejected")
	var mismatch := snapshot.duplicate(true)
	mismatch["divine_shield_seq"] = 2
	assert_false(SnapshotScript.is_valid(mismatch), "seq != events size rejected")
	for bad_seq in [-1, 1.5, "1", true, null]:
		var bad := snapshot.duplicate(true)
		bad["divine_shield_seq"] = bad_seq
		assert_false(SnapshotScript.is_valid(bad), "invalid seq rejected: %s" % str(bad_seq))
	var not_array := snapshot.duplicate(true)
	not_array["divine_shield_events"] = "event"
	assert_false(SnapshotScript.is_valid(not_array), "non-array events rejected")
	var non_dict := snapshot.duplicate(true)
	non_dict["divine_shield_events"] = ["event"]
	assert_false(SnapshotScript.is_valid(non_dict), "non-dict event rejected")

	# 8 字段缺一拒绝。
	for field in EVENT_FIELDS:
		var missing := snapshot.duplicate(true)
		((missing["divine_shield_events"] as Array)[0] as Dictionary).erase(field)
		assert_false(SnapshotScript.is_valid(missing), "missing field rejected: %s" % field)

	var bad_cases: Array = [
		["type", "divine_shield"], ["type", ""], ["type", 7],
		["caster_id", ""], ["caster_id", 7], ["caster_id", "c".repeat(65)],
		["caster_side", "draw"], ["caster_side", ""], ["caster_side", 1],
		["broken_unit_id", ""], ["broken_unit_id", 7], ["broken_unit_id", "u".repeat(65)],
		["broken_side", "draw"], ["broken_side", null],
		["ability_id", ""], ["ability_id", "a".repeat(65)],
		["broken_cell", {"col": 8, "row": 0}], ["broken_cell", {"col": 0, "row": -1}],
		["broken_cell", {"col": 1.0, "row": 0}], ["broken_cell", {"col": "1", "row": 0}],
		["broken_cell", {"row": 1}], ["broken_cell", Vector2i(1, 1)],
		["caster_cell", {"col": -1, "row": 0}], ["caster_cell", {"row": 8}],
		["caster_cell", {"col": 1, "row": 1.0}], ["caster_cell", "cell"],
	]
	for item in bad_cases:
		var bad := snapshot.duplicate(true)
		((bad["divine_shield_events"] as Array)[0] as Dictionary)[item[0]] = item[1]
		assert_false(SnapshotScript.is_valid(bad),
			"invalid %s rejected: %s" % [str(item[0]), str(item[1])])

	# 上限 4096 + 合法边界（id 恰 64、格 0/0 与 7/7）。
	var repeated: Array = []
	var one: Dictionary = ((snapshot["divine_shield_events"] as Array)[0] as Dictionary).duplicate(true)
	for i in 4097:
		repeated.append(one)
	var too_many := snapshot.duplicate(true)
	too_many["divine_shield_events"] = repeated
	too_many["divine_shield_seq"] = 4097
	assert_false(SnapshotScript.is_valid(too_many), "events above 4096 rejected")
	var boundary := snapshot.duplicate(true)
	var entry: Dictionary = (boundary["divine_shield_events"] as Array)[0] as Dictionary
	entry["caster_id"] = "c".repeat(64)
	entry["broken_cell"] = {"col": 0, "row": 0}
	entry["caster_cell"] = {"col": 7, "row": 7}
	assert_true(SnapshotScript.is_valid(boundary), "boundary id/cell valid")


## 4) 客机新切片回放游标幂等（只测公开事件数据契约，不调用表现层类）。
func test_client_new_slice_replay_cursor_idempotent() -> void:
	var mirror = _state()
	var cursor := 0
	var dispatched: Array = []

	# 首次快照 seq=2 → 回放 [0:2]。
	var first = _seed_state([
		_echo_event("p_feng", Vector2i(3, 6), "p_ally", Vector2i(4, 6)),
		_echo_event("e_feng", Vector2i(4, 1), "e_ally", Vector2i(3, 1), "enemy", "enemy"),
	])
	assert_true(SnapshotScript.apply(SnapshotScript.capture(first, "enemy"), mirror),
		"apply first snapshot")
	_replay(mirror, cursor, dispatched)
	cursor = int(mirror.divine_shield_seq)
	assert_eq(dispatched.size(), 2, "first snapshot replays 2 new events")
	assert_eq(str((dispatched[0] as Dictionary).get("caster_id", "")), "p_feng", "first event order")

	# 同一 seq 重复快照不重播。
	_replay(mirror, cursor, dispatched)
	assert_eq(dispatched.size(), 2, "same seq does not replay")

	# 增量第 3 条 → 只播 [2:3]。
	FengGeFormat.set_divine_shield_events(first, 3, [
		_echo_event("p_feng", Vector2i(3, 6), "p_ally", Vector2i(4, 6)),
		_echo_event("e_feng", Vector2i(4, 1), "e_ally", Vector2i(3, 1), "enemy", "enemy"),
		_echo_event("p_feng", Vector2i(2, 6), "p_ally2", Vector2i(2, 5)),
	])
	assert_true(SnapshotScript.apply(SnapshotScript.capture(first, "enemy"), mirror),
		"apply incremental snapshot")
	_replay(mirror, cursor, dispatched)
	cursor = int(mirror.divine_shield_seq)
	assert_eq(dispatched.size(), 3, "incremental snapshot replays only new slice")
	assert_eq(str((dispatched[2] as Dictionary).get("broken_unit_id", "")), "p_ally2",
		"new event is third")

	# 重赛 seq 回归 0 → 游标重置，下一条新事件重新从第 0 条播。
	var rematch := SnapshotScript.capture(_state(), "enemy")
	assert_true(SnapshotScript.apply(rematch, mirror), "apply rematch snapshot")
	if int(mirror.divine_shield_seq) < cursor:
		cursor = 0
	assert_eq(int(mirror.divine_shield_seq), 0, "rematch seq 0")
	FengGeFormat.set_divine_shield_events(first, 1, [_echo_event()])
	assert_true(SnapshotScript.apply(SnapshotScript.capture(first, "enemy"), mirror),
		"apply post-rematch snapshot")
	_replay(mirror, cursor, dispatched)
	assert_eq(dispatched.size(), 4, "post-rematch replays one event")


func _replay(state, cursor: int, out: Array) -> void:
	var seq := FengGeFormat.divine_shield_seq_of(state)
	var events := FengGeFormat.divine_shield_events_of(state)
	if seq <= cursor or seq > events.size():
		return
	for i in range(cursor, seq):
		out.append(events[i])
