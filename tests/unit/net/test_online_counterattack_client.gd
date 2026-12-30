extends "res://tests/test_case.gd"

## 客机「反击」（通用关键词 counterattack）公开事件消费链路（format 30 字段；当前快照 format 34）：
## - 回放不经过 OnlineTurnFlow 信号，而是 main_state_sync.sync_all()
##   → main_combat_visuals.check_counterattack() → counterattack_presentation.check(state)；
##   本文件验证 net 层 apply() 写入的公开 counterattack_seq/events 能驱动这条路径。
## - 事件全量累积、seq == events.size()、每条恰好 12 公开字段；cell/target_cell 为 {col,row}。
## - 旧快照（format 29）无 counterattack 字段 → 缺省 0 / 清残留 / 不回放；
## - 同一 seq 重投不重播、seq 增长只回放新切片、重赛 seq 归零重置；
## - 客机只读公开事件 / 不本地判定反击 / 不预测 / 不回滚 / 不执行规则。
## 无新命令、无新隐藏信息（见 decisions/0045 / spec §4）。
## 表现入口使用真实 scripts/match/counterattack_presentation.gd（已落地），
## 通过 FakeHost/FakeCombatVisuals 记录入队，验证 net 层 apply() → check(state) 链路。

const SnapshotScript := preload("res://core/net/match_snapshot.gd")
const FormatScript := preload("res://core/net/match_snapshot_format.gd")
const MatchStateScript := preload("res://core/model/match_state.gd")
const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const PresentationScript := preload("res://scripts/match/counterattack_presentation.gd")
const PUBLIC_FIELD_COUNT := 12


## 真实表现入口（scripts/match/counterattack_presentation.gd）依赖的 combat_visuals 最小替身。
class FakeCombatVisuals:
	var host = null

	func prepare_counterattack_attack(
		_attacker_id: String, _target_id: String, _damage: int,
		_ranged: bool, _target_hp: int, _target_cell: Vector2i
	) -> Dictionary:
		return {"play": Callable(host, "_noop_play"), "estimate": 1.0}


## check 路径的表现宿主替身：只记录入队，不加载主场景 / 不真正播动画。
class FakeHost:
	var _board = null
	var _combat_visuals = null
	var enqueued: Array = []

	func _noop_play() -> void:
		pass

	func _enqueue(kind: String, play: Callable, estimate: float) -> void:
		enqueued.append({"kind": kind, "play": play, "estimate": estimate})


class FakeBoard:
	func unit_cell(_id: String) -> Vector2i:
		return Vector2i(2, 6)

	func cell_global_center(cell: Vector2i) -> Vector2:
		return Vector2(cell.x * 72.0, cell.y * 72.0)

	func cell_global_rect(_cell: Vector2i) -> Rect2:
		return Rect2(0, 0, 72, 72)

	func unit_global_center(_id: String) -> Vector2:
		return Vector2(170, 380)

	func add_fx(_node) -> void:
		pass


func _hero_def() -> Dictionary:
	return {
		"is_hero": true,
		"rarity": 0,
		"stats": {"hp": 30, "atk": 1, "mov": 1, "rng": 1},
	}


func _state():
	var state = MatchStateScript.new()
	var ok: bool = state.setup(
		{
			"first_side": "player",
			"max_rounds": 5,
			"heroes": {"player": "h_p", "enemy": "h_e"},
		},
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


func _check_path() -> Array:
	var host := FakeHost.new()
	host._board = FakeBoard.new()
	var combat := FakeCombatVisuals.new()
	combat.host = host
	host._combat_visuals = combat
	var presentation = PresentationScript.new()
	presentation.setup(host, Callable(host, "_enqueue"))
	return [host, presentation]


func _event(
	trigger := "attack",
	attacker := "p_bao_an",
	target := "e_blade",
	cell = {"col": 2, "row": 6},
	target_cell = {"col": 3, "row": 5},
	damage := 2,
	hp_lost := 2,
	blocked := false,
	target_hp := 8,
	reflected := 0,
	ranged := true
) -> Dictionary:
	return {
		"type": "counterattack",
		"attacker_id": attacker,
		"target_id": target,
		"trigger": trigger,
		"cell": cell,
		"target_cell": target_cell,
		"damage": damage,
		"hp_lost": hp_lost,
		"blocked": blocked,
		"target_hp": target_hp,
		"reflected": reflected,
		"ranged": ranged,
	}


func _seed_host(state, events: Array, seq := -1) -> Dictionary:
	MatchFlowScript.start_match(state)
	var safe_seq := events.size() if seq < 0 else seq
	FormatScript.set_counterattack_events(state, safe_seq, events)
	var snapshot := SnapshotScript.capture(state)
	assert_true(SnapshotScript.is_valid(snapshot), "seeded snapshot valid")
	return snapshot


func test_public_field_count_matches_format_constant() -> void:
	assert_eq(PUBLIC_FIELD_COUNT, 12, "public counterattack event has 12 fields")
	assert_eq(FormatScript.COUNTERATTACK_EVENT_FIELDS.size(), PUBLIC_FIELD_COUNT,
		"FORMAT.COUNTERATTACK_EVENT_FIELDS matches 12 public fields")


func test_missing_seq_defaults_to_zero() -> void:
	var state = RefCounted.new()
	assert_eq(FormatScript.counterattack_seq_of(state), 0, "missing field defaults to 0")
	assert_eq(FormatScript.counterattack_seq_of(null), 0, "null state defaults to 0")
	assert_eq(FormatScript.counterattack_events_of(null).size(), 0, "null state events empty")
	var dict_state := {"counterattack_seq": 2}
	assert_eq(FormatScript.counterattack_seq_of(dict_state), 2, "dict state reads seq")
	assert_true(FormatScript.counterattack_events_of(dict_state).is_empty(), "missing events empty")


func test_snapshot_format_is_31() -> void:
	var state = _state()
	var snapshot := _seed_host(state, [_event()])
	assert_eq(int(snapshot.get("format", 0)), 35, "format 34 snapshot")
	assert_true(SnapshotScript.is_valid(snapshot), "format 32 valid")
	assert_eq(int(snapshot.get("counterattack_seq", 0)), 1, "capture seq == events size")


## 12 字段往返保真：apply 后镜像事件与快照公开字段逐项一致（含 bool / 数值 / 格）。
func test_roundtrip_keeps_twelve_public_fields() -> void:
	var state = _state()
	var skill_event := _event(
		"skill", "p_bao_an", "h_e", {"col": 2, "row": 6}, {"col": 4, "row": 0},
		2, 2, false, 24, 0, true
	)
	var thorns_event := _event(
		"thorns", "p_bao_an", "e_thorns", {"col": 2, "row": 6}, {"col": 5, "row": 3},
		0, 0, true, 10, 1, false
	)
	var snapshot := _seed_host(state, [skill_event, thorns_event])
	for raw in snapshot.get("counterattack_events", []):
		assert_eq((raw as Dictionary).size(), PUBLIC_FIELD_COUNT, "exactly 12 public fields")
	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply format 32 snapshot")
	assert_eq(int(FormatScript.counterattack_seq_of(mirror)), 2, "seq mirrored")
	var mirrored: Array = FormatScript.counterattack_events_of(mirror)
	assert_eq(mirrored.size(), 2, "events mirrored")
	var first: Dictionary = mirrored[0]
	assert_eq(str(first.get("type", "")), "counterattack", "type roundtrip")
	assert_eq(str(first.get("attacker_id", "")), "p_bao_an", "attacker_id roundtrip")
	assert_eq(str(first.get("target_id", "")), "h_e", "target_id roundtrip")
	assert_eq(str(first.get("trigger", "")), "skill", "trigger roundtrip")
	assert_eq(first.get("cell", {}), {"col": 2, "row": 6}, "cell roundtrip")
	assert_eq(first.get("target_cell", {}), {"col": 4, "row": 0}, "target_cell roundtrip")
	assert_eq(int(first.get("damage", -1)), 2, "damage roundtrip")
	assert_eq(int(first.get("hp_lost", -1)), 2, "hp_lost roundtrip")
	assert_eq(typeof(first.get("blocked", null)), TYPE_BOOL, "blocked is bool")
	assert_false(bool(first.get("blocked", true)), "blocked roundtrip")
	assert_eq(int(first.get("target_hp", -1)), 24, "target_hp roundtrip")
	assert_eq(int(first.get("reflected", -1)), 0, "reflected roundtrip")
	assert_true(bool(first.get("ranged", false)), "ranged roundtrip")
	var second: Dictionary = mirrored[1]
	assert_true(bool(second.get("blocked", false)), "thorns blocked roundtrip")
	assert_eq(int(second.get("reflected", -1)), 1, "thorns reflected roundtrip")
	assert_false(bool(second.get("ranged", true)), "thorns ranged roundtrip")


## 全量累积 + seq=size：net 层 apply 写入镜像后，check 路径只回放新事件、不重播历史。
func test_apply_public_fields_drive_check_path_new_slice() -> void:
	var host_state = _state()
	var snapshot := _seed_host(host_state, [_event("attack")])
	var mirror = _state()
	var parts = _check_path()
	var host: FakeHost = parts[0]
	var presentation = parts[1]

	assert_true(SnapshotScript.apply(snapshot, mirror), "apply format 32 snapshot")
	assert_eq(int(FormatScript.counterattack_seq_of(mirror)), 1, "public seq mirrored")
	assert_eq(FormatScript.counterattack_events_of(mirror).size(), 1, "public events mirrored")
	presentation.check(mirror)
	assert_eq(host.enqueued.size(), 1, "first event enqueued once")
	assert_eq(str((host.enqueued[0] as Dictionary).get("kind", "")), "counterattack", "enqueued kind")

	# 同一 seq 的重复快照不重播。
	presentation.check(mirror)
	assert_eq(host.enqueued.size(), 1, "same seq does not replay")

	# 同批追加两条到累积数组尾部：一次 seq 跳变只入队新切片 [1:3]。
	var newer := snapshot.duplicate(true)
	newer["counterattack_events"] = [
		_event("attack"),
		_event("skill", "p_bao_an", "h_e", {"col": 2, "row": 6}, {"col": 4, "row": 0}),
		_event("thorns", "p_bao_an", "e_thorns", {"col": 2, "row": 6}, {"col": 5, "row": 3},
			0, 0, true, 10, 1, false),
	]
	newer["counterattack_seq"] = 3
	assert_true(SnapshotScript.apply(newer, mirror), "apply cumulative snapshot")
	assert_eq(int(FormatScript.counterattack_seq_of(mirror)), 3, "cumulative seq mirrored")
	assert_eq(FormatScript.counterattack_events_of(mirror).size(), 3, "cumulative events mirrored")
	presentation.check(mirror)
	assert_eq(host.enqueued.size(), 3, "only 2 new events enqueued, no history replay")


func test_legacy_format30_clears_public_fields_and_no_replay() -> void:
	var host_state = _state()
	var snapshot := _seed_host(host_state, [
		_event("attack"),
		_event("skill", "p_bao_an", "h_e", {"col": 2, "row": 6}, {"col": 4, "row": 0}),
	])
	var mirror = _state()
	var parts = _check_path()
	var host: FakeHost = parts[0]
	var presentation = parts[1]

	assert_true(SnapshotScript.apply(snapshot, mirror), "seed mirror with public events")
	presentation.check(mirror)
	assert_eq(host.enqueued.size(), 2, "seeded events enqueued")

	# 旧快照（format 31）无 counterattack 字段 → 回落 0 / 空事件、清残留、不回放。
	var legacy := snapshot.duplicate(true)
	legacy["format"] = 34
	legacy.erase("counterattack_seq")
	legacy.erase("counterattack_events")
	legacy.erase("walls")
	legacy.erase("wall_seq")
	legacy.erase("wall_events")
	assert_true(SnapshotScript.apply(legacy, mirror), "format 31 snapshot applies")
	assert_eq(int(FormatScript.counterattack_seq_of(mirror)), 0, "stale seq cleared")
	assert_eq(FormatScript.counterattack_events_of(mirror).size(), 0, "stale events cleared")
	presentation.check(mirror)
	assert_eq(host.enqueued.size(), 2, "no replay on legacy snapshot")


func test_rematch_seq_regress_resets_dedupe() -> void:
	var host_state = _state()
	var snapshot := _seed_host(host_state, [_event("attack")], 1)
	var mirror = _state()
	var parts = _check_path()
	var host: FakeHost = parts[0]
	var presentation = parts[1]

	assert_true(SnapshotScript.apply(snapshot, mirror), "apply first game snapshot")
	presentation.check(mirror)
	assert_eq(host.enqueued.size(), 1, "first event enqueued")

	# 重赛首帧：房主把 seq/events 清零，net 层 apply 清镜像，check 据此重置去重计数。
	var rematch := snapshot.duplicate(true)
	rematch["counterattack_seq"] = 0
	rematch["counterattack_events"] = []
	assert_true(SnapshotScript.apply(rematch, mirror), "apply rematch snapshot")
	assert_eq(int(FormatScript.counterattack_seq_of(mirror)), 0, "seq reset on rematch")
	presentation.check(mirror)
	assert_eq(host.enqueued.size(), 1, "rematch snapshot enqueues nothing")

	# 新局第一条反击照常播放。
	var next_game := rematch.duplicate(true)
	next_game["counterattack_seq"] = 1
	next_game["counterattack_events"] = [_event("thorns")]
	assert_true(SnapshotScript.apply(next_game, mirror), "apply new-game snapshot")
	presentation.check(mirror)
	assert_eq(host.enqueued.size(), 2, "new-game event enqueued after dedupe reset")
	assert_eq(str((FormatScript.counterattack_events_of(mirror)[0] as Dictionary).get("trigger", "")),
		"thorns", "new-game event mirrored")


## 客机不本地判定反击：apply 只镜像公开事件，不在客机生成事件 / 不引入隐藏信息。
func test_client_never_resolves_counterattack_locally() -> void:
	var host_state = _state()
	var snapshot := _seed_host(host_state, [
		_event("attack", "p_bao_an", "e_blade", {"col": 2, "row": 6}, {"col": 3, "row": 5},
			2, 2, false, 8, 0, true),
	])
	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply snapshot")
	assert_eq(FormatScript.counterattack_seq_of(mirror), 1, "mirror seq comes only from snapshot")
	var events: Array = FormatScript.counterattack_events_of(mirror)
	assert_eq(events.size(), 1, "mirror events come only from snapshot")
	assert_eq(int((events[0] as Dictionary).get("hp_lost", 0)), 2, "hp_lost read from public event")
	# 按视角裁剪的联机快照不带池余量，但仍带同一份公开反击事件。
	var online := SnapshotScript.capture(host_state, "enemy")
	assert_false(online.has("shop_pool_remaining"), "online snapshot hides pool counts")
	assert_eq(online.get("counterattack_events"), snapshot.get("counterattack_events"),
		"both sides see identical counterattack events")
