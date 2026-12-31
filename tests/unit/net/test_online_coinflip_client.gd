extends "res://tests/test_case.gd"

## 客机卵神抛硬币公开事件消费链路（coinflip 字段自 format 29 起；当前快照 format 34）：
## - 回放不经过 OnlineTurnFlow 信号，而是 main_state_sync.sync_all()
##   → main_combat_visuals.check_coinflip() → coin_flip_presentation.check(state)；
##   本文件验证 net 层 apply() 写入的公开 coinflip_seq/events 能驱动这条路径。
## - 旧快照（format 29）无 coinflip 字段 → 缺省 0 / 清残留 / 不回放；
## - 同一 seq 重投不重播、seq 增长只回放新事件、重赛 seq 归零重置；
## - 客机只读公开事件 / 不本地掷骰 / 不预测 / 不回滚 / 不执行规则。
## 随机由房主独立 coin_flip_rng 决定，事件全公开、无隐藏信息（见 decisions/0044）。
## 说明：scripts/match/coin_flip_presentation.gd 属 UI 路实现；存在时直接使用真实表现入口，
## 尚未落地时用本文件内的同契约替身（check(state) 按公开事件/seq 去重入队）验证 net 层链路。

const SnapshotScript := preload("res://core/net/match_snapshot.gd")
const FormatScript := preload("res://core/net/match_snapshot_format.gd")
const MatchStateScript := preload("res://core/model/match_state.gd")
const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const PRESENTATION_PATH := "res://scripts/match/coin_flip_presentation.gd"


## check 路径的表现宿主替身：只记录入队，不加载主场景 / 不真正播动画。
class FakeHost:
	var _board = null
	var enqueued: Array = []

	func _enqueue(kind: String, play: Callable, estimate: float) -> void:
		enqueued.append({"kind": kind, "play": play, "estimate": estimate})


## 表现入口未落地时的同契约替身：按公开事件全量数组 + seq 去重只入队新切片。
## seq 回退（重赛首帧/旧快照）时重置去重计数；同一 seq 重复调用不重播。
class FallbackPresentation:
	const FMT := preload("res://core/net/match_snapshot_format.gd")
	var _host = null
	var _enqueue: Callable
	var _last_seq := 0
	var _dispatched := 0

	func setup(host, enqueue: Callable) -> void:
		_host = host
		_enqueue = enqueue

	func check(state) -> void:
		var seq: int = FMT.coinflip_seq_of(state)
		var events: Array = FMT.coinflip_events_of(state)
		if seq < _last_seq or seq < _dispatched:
			_dispatched = 0
		_last_seq = seq
		for i in range(_dispatched, events.size()):
			_enqueue.call("coin_flip", Callable(), 1.0)
		_dispatched = events.size()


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
	if ResourceLoader.exists(PRESENTATION_PATH):
		var script = load(PRESENTATION_PATH)
		if script != null:
			var presentation = script.new()
			presentation.setup(host, Callable(host, "_enqueue"))
			return [host, presentation]
	var fallback := FallbackPresentation.new()
	fallback.setup(host, Callable(host, "_enqueue"))
	return [host, fallback]


func _event(type := "coin_flip_out", result := "heads", before := 6, after := 18) -> Dictionary:
	return {
		"type": type,
		"caster_id": "p_luan",
		"source_id": "p_luan",
		"target_id": "e_blade",
		"result": result,
		"multiplier_num": 3,
		"multiplier_den": 1,
		"damage_before": before,
		"damage_after": after,
		"cell": {"col": 2, "row": 6},
	}


func _seed_host(state, events: Array, seq := -1) -> Dictionary:
	MatchFlowScript.start_match(state)
	var safe_seq := events.size() if seq < 0 else seq
	FormatScript.set_coinflip_events(state, safe_seq, events)
	var snapshot := SnapshotScript.capture(state)
	assert_true(SnapshotScript.is_valid(snapshot), "seeded snapshot valid")
	return snapshot


func test_missing_seq_defaults_to_zero() -> void:
	var state = RefCounted.new()
	assert_eq(FormatScript.coinflip_seq_of(state), 0, "missing field defaults to 0")
	assert_eq(FormatScript.coinflip_seq_of(null), 0, "null state defaults to 0")
	var dict_state := {"coinflip_seq": 2}
	assert_eq(FormatScript.coinflip_seq_of(dict_state), 2, "dict state reads seq")


## 全量累积 + seq=size：net 层 apply 写入真实属性后，check 路径只回放新事件、不重播历史。
func test_apply_public_fields_drive_check_path_new_slice() -> void:
	var host_state = _state()
	var snapshot := _seed_host(host_state, [_event("coin_flip_out", "heads")])
	var mirror = _state()
	var parts = _check_path()
	var host: FakeHost = parts[0]
	var presentation = parts[1]

	assert_true(SnapshotScript.apply(snapshot, mirror), "apply format 32 snapshot")
	assert_eq(int(FormatScript.coinflip_seq_of(mirror)), 1, "public seq mirrored")
	assert_eq(FormatScript.coinflip_events_of(mirror).size(), 1, "public events mirrored")
	presentation.check(mirror)
	assert_eq(host.enqueued.size(), 1, "first event enqueued once")
	assert_eq(str((host.enqueued[0] as Dictionary).get("kind", "")), "coin_flip", "enqueued kind")

	# 同一 seq 的重复快照不重播。
	presentation.check(mirror)
	assert_eq(host.enqueued.size(), 1, "same seq does not replay")

	# 同批追加两条到累积数组尾部：一次 seq 跳变只入队新切片 [1:3]。
	var newer := snapshot.duplicate(true)
	newer["coinflip_events"] = [
		_event("coin_flip_out", "heads"),
		_event("coin_flip_in", "tails", 12, 4),
		_event("coin_flip_out", "tails", 9, 3),
	]
	newer["coinflip_seq"] = 3
	assert_true(SnapshotScript.apply(newer, mirror), "apply cumulative snapshot")
	assert_eq(int(FormatScript.coinflip_seq_of(mirror)), 3, "cumulative seq mirrored")
	assert_eq(FormatScript.coinflip_events_of(mirror).size(), 3, "cumulative events mirrored")
	presentation.check(mirror)
	assert_eq(host.enqueued.size(), 3, "only 2 new events enqueued, no history replay")


func test_legacy_format30_clears_public_fields_and_no_replay() -> void:
	var host_state = _state()
	var snapshot := _seed_host(
		host_state, [_event("coin_flip_out", "heads"), _event("coin_flip_in", "tails", 12, 4)]
	)
	var mirror = _state()
	var parts = _check_path()
	var host: FakeHost = parts[0]
	var presentation = parts[1]

	assert_true(SnapshotScript.apply(snapshot, mirror), "seed mirror with public events")
	presentation.check(mirror)
	assert_eq(host.enqueued.size(), 2, "seeded events enqueued")

	# 旧快照（format 31）无 coinflip 字段 → 回落 0 / 空事件、清残留、不回放。
	var legacy := snapshot.duplicate(true)
	legacy["format"] = 35
	legacy.erase("coinflip_seq")
	legacy.erase("coinflip_events")
	legacy.erase("counterattack_seq")
	legacy.erase("counterattack_events")
	legacy.erase("walls")
	legacy.erase("wall_seq")
	legacy.erase("wall_events")
	assert_true(SnapshotScript.apply(legacy, mirror), "format 31 snapshot applies")
	assert_eq(int(FormatScript.coinflip_seq_of(mirror)), 0, "stale seq cleared")
	assert_eq(FormatScript.coinflip_events_of(mirror).size(), 0, "stale events cleared")
	presentation.check(mirror)
	assert_eq(host.enqueued.size(), 2, "no replay on legacy snapshot")


func test_rematch_seq_regress_resets_dedupe() -> void:
	var host_state = _state()
	var snapshot := _seed_host(host_state, [_event("coin_flip_out", "heads")], 1)
	var mirror = _state()
	var parts = _check_path()
	var host: FakeHost = parts[0]
	var presentation = parts[1]

	assert_true(SnapshotScript.apply(snapshot, mirror), "apply first game snapshot")
	presentation.check(mirror)
	assert_eq(host.enqueued.size(), 1, "first event enqueued")

	# 重赛首帧：房主把 seq/events 清零，net 层 apply 清镜像，check 据此重置去重计数。
	var rematch := snapshot.duplicate(true)
	rematch["coinflip_seq"] = 0
	rematch["coinflip_events"] = []
	assert_true(SnapshotScript.apply(rematch, mirror), "apply rematch snapshot")
	assert_eq(int(FormatScript.coinflip_seq_of(mirror)), 0, "seq reset on rematch")
	presentation.check(mirror)
	assert_eq(host.enqueued.size(), 1, "rematch snapshot enqueues nothing")

	# 新局第一条结果照常播放。
	var next_game := rematch.duplicate(true)
	next_game["coinflip_seq"] = 1
	next_game["coinflip_events"] = [_event("coin_flip_in", "tails", 12, 4)]
	assert_true(SnapshotScript.apply(next_game, mirror), "apply new-game snapshot")
	presentation.check(mirror)
	assert_eq(host.enqueued.size(), 2, "new-game event enqueued after dedupe reset")


## 客机不本地掷骰：apply 不创建独立 coin_flip_rng，结果只来自公开事件。
func test_client_never_rolls_locally() -> void:
	var host_state = _state()
	var snapshot := _seed_host(host_state, [_event("coin_flip_out", "tails", 6, 2)])
	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply snapshot")
	assert_false(mirror.has_meta("coin_flip_rng"), "client mirror has no coin_flip_rng")
	var events: Array = FormatScript.coinflip_events_of(mirror)
	assert_eq(str((events[0] as Dictionary).get("result", "")), "tails", "result read from public event")
	assert_eq(int((events[0] as Dictionary).get("damage_after", 0)), 2, "damage read from public event")
