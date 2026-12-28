extends TestCase

## 反击（counterattack）表现层单测（不加载主场景，纯表现、只读公开事件）：
## - 公开 counterattack_seq / counterattack_events 驱动：seq 增长才入队，全量累积不重播；
## - 事件 12 字段解析（格位 Vector2i / [col,row] / {col,row}，缺省回落 board.unit_cell）；
## - 入队 kind="counterattack" / estimate 1.0（目标有金刚不坏时 +0.12 亮字延迟）；
## - seq 回退（重赛/新局）清计数；非法事件跳过、不入队、不锁输入；
## - 与 main_combat_visuals 接线冒烟：先锁反击者与被反击者视图（sync_board_units 之前），
##   play 复用普攻命中动画（近战/远程由公开 ranged 决定，命中格走 board meta）；
## - S4-5 表现入队顺序（真实 CombatVisuals + 真实 main_state_sync.sync_all + 假队列）：
##   房主 on_unit_attacked / 客机 on_client_attack_visual 均「原攻击先入队 → 分身同步 →
##   反击入队 → sync_board_units」，且反击前先锁目标视图；
## - G1 现状锁定（登记不修）：嵌套抛硬币由 check_coinflip 先入队、排在反击之前。

const Presentation := preload("res://scripts/match/counterattack_presentation.gd")
const CombatVisuals := preload("res://scripts/main_combat_visuals.gd")
const StateSync := preload("res://scripts/main_state_sync.gd")

const BATTLE_KEY := "attack_target_cell"


class FakeStateBoard extends RefCounted:
	func ground_treasures() -> Array:
		return []


class FakeState extends RefCounted:
	var counterattack_seq := 0
	var counterattack_events: Array = []
	var coinflip_seq := 0
	var coinflip_events: Array = []
	var star_scaling: Dictionary = {}
	var board = FakeStateBoard.new()

	func get_units() -> Array:
		return []

	func is_pending_merge() -> bool:
		return false

	func is_pending_chest() -> bool:
		return false

	func get_player(_side: String):
		return null


class FakeBoard extends RefCounted:
	var cells := {"bao_an": Vector2i(2, 5), "ink_blade": Vector2i(3, 5)}
	var held: Array = []
	var released: Array = []
	var play_calls: Array = []
	var hero_dying: Array = []
	var play_duration := 0.32
	var jingang := false
	var order: Array = []

	func unit_cell(id: String) -> Vector2i:
		return cells.get(id, Vector2i(-1, -1))

	func unit_view(_id: String):
		return null

	func hold_unit(id: String) -> void:
		held.append(id)
		order.append("hold:" + id)

	func release_unit(id: String) -> void:
		released.append(id)

	func mark_hero_dying(id: String) -> void:
		hero_dying.append(id)

	func jingang_hit_delayed(_target_id: String, _damage: int, _immune: Array = []) -> bool:
		return jingang

	func jingang_flash_delay() -> float:
		return 0.12

	func play_attack(
		attacker_id: String, target_id: String, damage: int, ranged: bool,
		target_hp := -1, bonus := 0, true_damage := false, attack_fx := "",
		immune: Array = []
	) -> float:
		play_calls.append({
			"attacker": attacker_id, "target": target_id, "damage": damage,
			"ranged": ranged, "target_hp": target_hp, "bonus": bonus,
			"true_damage": true_damage, "attack_fx": attack_fx, "immune": immune,
		})
		return play_duration

	func set_unit_resolver(_resolver) -> void:
		pass

	func set_view_side(_side: String) -> void:
		pass

	func sync_units(_units: Array, _star_scaling: Dictionary = {}) -> void:
		order.append("sync_board_units")

	func sync_ground_treasures(_list: Array) -> void:
		pass

	func set_hero_stars(_stars: Dictionary) -> void:
		pass

	func set_actionable_units(_ids: Array, _highlighted: Array = []) -> void:
		pass

	func set_hoverable_units(_ids: Array) -> void:
		pass


class FakeCombat extends RefCounted:
	var calls: Array = []
	var estimate := 1.0

	func prepare_counterattack_attack(
		attacker_id: String, target_id: String, damage: int, ranged: bool,
		target_hp: int, target_cell := Vector2i(-1, -1)
	) -> Dictionary:
		calls.append({
			"attacker": attacker_id, "target": target_id, "damage": damage,
			"ranged": ranged, "target_hp": target_hp, "target_cell": target_cell,
		})
		var play := func() -> float:
			return 0.5
		return {"play": play, "estimate": estimate}


class FakeHost extends RefCounted:
	var _board = null
	var _combat_visuals = null
	var enqueued: Array = []

	func _enqueue(kind: String, play: Callable, estimate: float) -> void:
		enqueued.append({"kind": kind, "play": play, "estimate": estimate})


class FakeQueue extends RefCounted:
	var entries: Array = []
	var order: Array = []

	func enqueue(kind: String, play: Callable, estimate: float) -> void:
		entries.append({"kind": kind, "play": play, "estimate": estimate})
		order.append("enqueue:" + kind)

	func kinds() -> Array:
		var out: Array = []
		for entry in entries:
			out.append(str(entry["kind"]))
		return out

	func remaining_estimate() -> float:
		var total := 0.0
		for entry in entries:
			total += float(entry["estimate"])
		return total

	func is_busy() -> bool:
		return false

	func clear() -> void:
		entries.clear()


class FakeShenwai extends RefCounted:
	var order: Array = []

	func sync(_state) -> void:
		order.append("shenwai_sync")


class FakeDirector extends RefCounted:
	var state = null

	func hoverable_unit_ids() -> Array:
		return []

	func actionable_unit_ids() -> Array:
		return []

	func highlightable_unit_ids() -> Array:
		return []


class FakeLocalFlow extends RefCounted:
	var director = null

	func refresh_action_state() -> void:
		pass


class FakeMain extends RefCounted:
	var _board = null
	var _combat_visuals = null
	var _state = null
	var _state_sync = null
	var _local_turn_flow = null
	var _online_turn_flow = null
	var _shenwai_visuals = null
	var _fatian_visuals = null
	var _warehouse = null
	var _gold_purse = null
	var _shop = null
	var _bench = null
	var _merge_prompt = null
	var _shield_visuals = null
	var _last_attack_duration := 0.0

	func get_node_or_null(_path: String):
		return null

	func _current_match_state():
		return _state

	func _board_view_side() -> String:
		return "player"

	func _cancel_result_wait() -> void:
		pass

	func _sync_all() -> void:
		if _state_sync != null:
			_state_sync.sync_all()

	func _sync_chest_overlay() -> void:
		pass

	func _sync_skill_menu() -> void:
		pass

	func _sync_skill_targeting() -> void:
		pass

	func _sync_cloud_targeting() -> void:
		pass

	func _sync_sell_shovel() -> void:
		pass

	func _sync_result_view() -> void:
		pass

	func _refresh_piece_info() -> void:
		pass

	func _current_hud():
		return null

	func get_global_transform() -> Transform2D:
		return Transform2D.IDENTITY

	func create_tween() -> Tween:
		return Tween.new()


func _event(overrides := {}) -> Dictionary:
	var event := {
		"type": "counterattack",
		"attacker_id": "bao_an",
		"target_id": "ink_blade",
		"trigger": "attack",
		"cell": Vector2i(2, 5),
		"target_cell": Vector2i(3, 5),
		"damage": 2,
		"hp_lost": 2,
		"blocked": false,
		"target_hp": 8,
		"reflected": 0,
		"ranged": true,
	}
	for key in overrides:
		event[key] = overrides[key]
	return event


func _setup() -> Array:
	var host := FakeHost.new()
	host._board = FakeBoard.new()
	host._combat_visuals = FakeCombat.new()
	var presentation := Presentation.new()
	presentation.setup(host, Callable(host, "_enqueue"))
	return [host, presentation]


func test_event_enqueues_counterattack_with_public_fields() -> void:
	var pair := _setup()
	var host: FakeHost = pair[0]
	var p = pair[1]
	var state := FakeState.new()
	state.counterattack_events = [_event()]
	state.counterattack_seq = 1
	p.check(state)
	assert_eq(host.enqueued.size(), 1, "one public event -> one counterattack presentation")
	var entry: Dictionary = host.enqueued[0]
	assert_eq(str(entry.get("kind", "")), "counterattack", "enqueued as counterattack")
	assert_almost_eq(float(entry.get("estimate", 0.0)), 1.0, 0.001, "estimate is 1.0s")
	assert_true((entry.get("play") as Callable).is_valid(), "play callback is valid")
	var call: Dictionary = host._combat_visuals.calls[0]
	assert_eq(str(call["attacker"]), "bao_an", "counterattacker is attacker_id")
	assert_eq(str(call["target"]), "ink_blade", "damage source is target_id")
	assert_eq(int(call["damage"]), 2, "damage comes from the public event")
	assert_true(bool(call["ranged"]), "ranged comes from the public event")
	assert_eq(int(call["target_hp"]), 8, "target_hp comes from the public event")
	assert_eq(call["target_cell"], Vector2i(3, 5), "target_cell parsed from Vector2i")


func test_cells_parse_all_formats_and_fall_back_to_board() -> void:
	var pair := _setup()
	var host: FakeHost = pair[0]
	var p = pair[1]
	assert_eq(Presentation.public_cell(Vector2i(1, 2)), Vector2i(1, 2), "Vector2i accepted")
	assert_eq(Presentation.public_cell([4, 6]), Vector2i(4, 6), "[col,row] accepted")
	assert_eq(Presentation.public_cell({"col": 7, "row": 0}), Vector2i(7, 0), "{col,row} accepted")
	assert_eq(Presentation.public_cell(null), Vector2i(-1, -1), "missing cell is sentinel")
	var cells: Dictionary = p.parsed_cells({"attacker_id": "bao_an", "target_id": "ink_blade"})
	assert_eq(cells["cell"], Vector2i(2, 5), "missing cell falls back to attacker unit cell")
	assert_eq(cells["target_cell"], Vector2i(3, 5), "missing target_cell falls back to target cell")
	var state := FakeState.new()
	state.counterattack_events = [
		_event({"cell": {"col": 1, "row": 1}, "target_cell": [6, 7]}),
	]
	state.counterattack_seq = 1
	p.check(state)
	assert_eq(host._combat_visuals.calls[0]["target_cell"], Vector2i(6, 7), "{col,row}/array parsed")


func test_resync_does_not_replay_and_seq_growth_only_enqueues_new_events() -> void:
	var pair := _setup()
	var host: FakeHost = pair[0]
	var p = pair[1]
	var state := FakeState.new()
	state.counterattack_events = [_event()]
	state.counterattack_seq = 1
	p.check(state)
	p.check(state)
	assert_eq(host.enqueued.size(), 1, "same seq/snapshot does not replay")
	# 累积快照：旧事件仍在，seq 增长后只播新增那条。
	state.counterattack_events.append(_event({"attacker_id": "bao_an", "target_id": "mu_nie"}))
	state.counterattack_seq = 2
	p.check(state)
	assert_eq(host.enqueued.size(), 2, "only the new slice event is enqueued")
	assert_eq(str(host._combat_visuals.calls[1]["target"]), "mu_nie", "second event played")
	p.check(state)
	assert_eq(host.enqueued.size(), 2, "repeat sync still does not replay")


func test_seq_regress_resets_counters_for_rematch() -> void:
	var pair := _setup()
	var host: FakeHost = pair[0]
	var p = pair[1]
	var state := FakeState.new()
	state.counterattack_events = [_event()]
	state.counterattack_seq = 1
	p.check(state)
	assert_eq(host.enqueued.size(), 1, "first event enqueued")
	state.counterattack_seq = 0
	state.counterattack_events = []
	p.check(state)
	assert_eq(p._last_seq, 0, "rematch seq reset clears counter")
	state.counterattack_events = [_event()]
	state.counterattack_seq = 1
	p.check(state)
	assert_eq(host.enqueued.size(), 2, "same event replays after rematch reset")
	p.reset()
	assert_eq(p._seen.size(), 0, "reset clears dedupe keys")


func test_invalid_events_are_skipped_without_enqueue() -> void:
	var pair := _setup()
	var host: FakeHost = pair[0]
	var p = pair[1]
	var state := FakeState.new()
	state.counterattack_seq = 7
	state.counterattack_events = [
		"not a dictionary",
		{"type": "attack", "attacker_id": "a", "target_id": "b", "target_hp": 1},
		_event({"attacker_id": "", "target_id": "ink_blade"}),
		_event({"attacker_id": "bao_an", "target_id": ""}),
		_event({"attacker_id": "bao_an", "target_id": "bao_an"}),
		_event({"target_hp": -1}),
		_event({"target_hp": 0}),
	]
	p.check(state)
	assert_eq(host.enqueued.size(), 1, "only the valid event is enqueued")
	var empty_pair := _setup()
	var empty_state := FakeState.new()
	(empty_pair[1] as RefCounted).call("check", empty_state)
	assert_eq((empty_pair[0] as FakeHost).enqueued.size(), 0, "no seq -> no animation, no lock")
	(empty_pair[1] as RefCounted).call("check", null)
	assert_eq((empty_pair[0] as FakeHost).enqueued.size(), 0, "null state ignored")


func test_event_key_includes_index_and_content() -> void:
	var base := _event()
	assert_ne(Presentation.event_key(0, base), Presentation.event_key(1, base),
		"index separates identical events (windfury two hits)")
	assert_ne(Presentation.event_key(0, base), Presentation.event_key(0, _event({"target_hp": 9})),
		"content changes the key")
	assert_eq(Presentation.event_key(0, base), Presentation.event_key(0, _event()),
		"same index/content gives same key")


func test_check_counterattack_smoke_with_real_combat_visuals() -> void:
	var board := FakeBoard.new()
	var main := FakeMain.new()
	main._board = board
	var visuals := CombatVisuals.new()
	visuals.setup(main)
	main._combat_visuals = visuals
	var queue := FakeQueue.new()
	visuals._queue = queue
	var state := FakeState.new()
	state.counterattack_events = [_event()]
	state.counterattack_seq = 1
	visuals.check_counterattack(state)
	visuals.check_counterattack(state)
	assert_eq(queue.entries.size(), 1, "check_counterattack forwards to the state-driven scheduler once")
	var entry: Dictionary = queue.entries[0]
	assert_eq(str(entry["kind"]), "counterattack", "queued as counterattack in the shared queue")
	assert_almost_eq(float(entry["estimate"]), 1.0, 0.0001, "no jingang -> estimate 1.0")
	assert_eq(board.held, ["bao_an", "ink_blade"],
		"counterattacker and target views are held before sync_board_units")
	var duration: float = (entry["play"] as Callable).call()
	assert_almost_eq(duration, 0.32, 0.0001, "play returns the board attack duration")
	assert_eq(board.play_calls.size(), 1, "play reuses board.play_attack")
	var call: Dictionary = board.play_calls[0]
	assert_eq(str(call["attacker"]), "bao_an", "attack animation from counterattacker")
	assert_eq(str(call["target"]), "ink_blade", "aimed at the damage source")
	assert_eq(int(call["damage"]), 2, "reported damage forwarded")
	assert_true(bool(call["ranged"]), "ranged flag forwarded (projectile)")
	assert_eq(int(call["target_hp"]), 8, "target_hp forwarded for hit frame")
	assert_eq(board.get_meta(BATTLE_KEY), Vector2i(3, 5), "impact cell travels via board meta")
	# 目标有金刚不坏：estimate 带上亮字延迟（1.0 + 0.12）。
	var jingang_board := FakeBoard.new()
	jingang_board.jingang = true
	var main2 := FakeMain.new()
	main2._board = jingang_board
	var visuals2 := CombatVisuals.new()
	visuals2.setup(main2)
	main2._combat_visuals = visuals2
	var queue2 := FakeQueue.new()
	visuals2._queue = queue2
	visuals2.check_counterattack(state)
	var entry2: Dictionary = queue2.entries[0]
	assert_almost_eq(float(entry2["estimate"]), 1.12, 0.0001, "jingang flash delay counted in estimate")
	# 播放失败（棋盘返回 0）时释放目标锁，避免 hold 泄漏。
	jingang_board.play_duration = 0.0
	(entry2["play"] as Callable).call()
	assert_true(jingang_board.released.has("ink_blade"), "zero-duration play releases target hold")


## 共享测试台：真实 CombatVisuals + 真实 main_state_sync.sync_all + 假棋盘/假队列/假状态，
## 记录「入队 / 锁视图 / 分身同步 / 棋盘同步」的发生顺序。
func _sync_harness() -> Dictionary:
	var order: Array = []
	var state := FakeState.new()
	var director := FakeDirector.new()
	director.state = state
	var flow := FakeLocalFlow.new()
	flow.director = director
	var board := FakeBoard.new()
	board.order = order
	var fake_main := FakeMain.new()
	fake_main._board = board
	fake_main._state = state
	fake_main._local_turn_flow = flow
	var shenwai := FakeShenwai.new()
	shenwai.order = order
	fake_main._shenwai_visuals = shenwai
	var visuals := CombatVisuals.new()
	visuals.setup(fake_main)
	fake_main._combat_visuals = visuals
	var queue := FakeQueue.new()
	queue.order = order
	visuals._queue = queue
	var state_sync = StateSync.new()
	state_sync.setup(fake_main)
	fake_main._state_sync = state_sync
	return {
		"main": fake_main, "visuals": visuals, "state": state, "queue": queue,
		"order": order, "board": board,
	}


func _assert_sync_order(order: Array) -> void:
	var attack_at := order.find("enqueue:attack")
	var shenwai_at := order.find("shenwai_sync")
	var counter_at := order.find("enqueue:counterattack")
	var board_at := order.find("sync_board_units")
	assert_ge(attack_at, 0, "original attack enqueued")
	assert_ge(shenwai_at, 0, "shenwai sync ran")
	assert_ge(counter_at, 0, "counterattack enqueued")
	assert_ge(board_at, 0, "board units synced")
	assert_lt(attack_at, shenwai_at, "original attack enqueued before sync_all body")
	assert_lt(shenwai_at, counter_at, "check_counterattack runs after shenwai sync")
	assert_lt(counter_at, board_at, "check_counterattack runs before sync_board_units")
	assert_lt(
		order.find("hold:ink_blade"), board_at,
		"counterattack target view locked before sync_board_units"
	)


## S4-5 房主路径：on_unit_attacked 先入队原攻击 → sync_all 再入队反击 → 最后同步棋盘单位；
## 反击入队前先锁住反击目标，避免被击杀视图提前移除。
func test_host_attack_then_counterattack_enqueue_order() -> void:
	var h := _sync_harness()
	var visuals = h["visuals"]
	var state: FakeState = h["state"]
	var queue: FakeQueue = h["queue"]
	var order: Array = h["order"]
	state.counterattack_events = [_event()]
	state.counterattack_seq = 1
	visuals.on_unit_attacked("ink_blade", "bao_an", 2, 10, false)
	assert_eq(
		queue.kinds(), ["attack", "counterattack"],
		"host: original attack enqueued first, counterattack second"
	)
	_assert_sync_order(order)
	assert_almost_eq(float(queue.entries[1]["estimate"]), 1.0, 0.001,
		"counterattack estimate stays 1.0 without jingang")
	assert_true((queue.entries[1]["play"] as Callable).is_valid(), "counterattack play is valid")


## S4-5 客机/同步路径：on_client_attack_visual 先入队原攻击 → sync_all 内
## _shenwai_visuals.sync 之后 check_counterattack、再 sync_board_units。
func test_client_sync_path_attack_then_counterattack_order() -> void:
	var h := _sync_harness()
	var visuals = h["visuals"]
	var state: FakeState = h["state"]
	var queue: FakeQueue = h["queue"]
	var order: Array = h["order"]
	state.counterattack_events = [_event()]
	state.counterattack_seq = 1
	visuals.on_client_attack_visual("ink_blade", "bao_an", 2, false)
	assert_eq(
		queue.kinds(), ["attack", "counterattack"],
		"client: attack visual enqueued before the sync_all counterattack"
	)
	_assert_sync_order(order)


## G1 现状锁定（已知表现顺序限制，登记不修）：同一状态同时带 coinflip 与 counterattack
## 公开事件时，sync_all 顶部 check_coinflip 先把抛硬币入队，反击排在它之后。
func test_nested_coinflip_enqueues_before_counterattack_known_limit() -> void:
	var h := _sync_harness()
	var fake_main: FakeMain = h["main"]
	var state: FakeState = h["state"]
	var queue: FakeQueue = h["queue"]
	var order: Array = h["order"]
	state.coinflip_events = [{
		"type": "coin_flip_in", "caster_id": "bao_an", "source_id": "ink_blade",
		"target_id": "bao_an", "result": "heads", "multiplier_num": 2,
		"multiplier_den": 1, "damage_before": 2, "damage_after": 4,
		"cell": Vector2i(2, 5),
	}]
	state.coinflip_seq = 1
	state.counterattack_events = [_event()]
	state.counterattack_seq = 1
	fake_main._sync_all()
	assert_eq(
		queue.kinds(), ["coin_flip", "counterattack"],
		"G1 known limit: nested coin flip enqueues before the counterattack"
	)
	assert_lt(order.find("enqueue:coin_flip"), order.find("shenwai_sync"),
		"coin flip stays at the top of sync_all (current behavior)")
	assert_lt(order.find("enqueue:coin_flip"), order.find("enqueue:counterattack"),
		"coin flip precedes counterattack (documented limitation, not a sync bug)")
