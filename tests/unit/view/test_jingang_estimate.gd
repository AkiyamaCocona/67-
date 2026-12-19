extends TestCase

## 金刚不坏亮字延迟必须计入表现队列 estimate（纯表现层，假棋盘/假队列）：
## - 攻击基准 1.0 + 0.12、技能基准 2.0 + 0.12；
## - 无金刚不坏 / 被抑制时仍为基准时长（对照组，证明 +extra 是条件连线）；
## - 删除 main_combat_visuals 里任一 `+ _jingang_extra(...)` 时本测试必红。

const CombatVisuals := preload("res://scripts/main_combat_visuals.gd")

const BASE_ATTACK := 1.0
const BASE_SKILL := 2.0
const JINGANG_DELAY := 0.12


class FakeQueue extends RefCounted:
	var entries: Array = []

	func enqueue(kind: String, _play: Callable, estimate: float) -> void:
		entries.append({"kind": kind, "estimate": estimate})

	func remaining_estimate() -> float:
		var total := 0.0
		for entry in entries:
			total += float(entry["estimate"])
		return total

	func is_busy() -> bool:
		return not entries.is_empty()

	func clear() -> void:
		entries.clear()


class FakeBoard extends RefCounted:
	var delayed := true
	var locked := false
	var play_attack_calls := 0
	var play_skill_calls := 0

	func set_locked(value: bool) -> void:
		locked = value

	func jingang_hit_delayed(_target_id: String, _damage: int, _shield_immune: Array = []) -> bool:
		return delayed

	func jingang_flash_delay() -> float:
		return JINGANG_DELAY

	func play_attack(
		_a: String, _b: String, _damage: int, _ranged: bool,
		_hp := -1, _bonus := 0, _true := false, _fx := "", _immune: Array = []
	) -> float:
		play_attack_calls += 1
		return 1.0

	func play_skill(
		_a: String, _b: String, _damage: int, _cell: Vector2i,
		_visual := "ink_slash", _honorable := false, _bonus_after := 0,
		_bonus_delta := 0, _hp := -1
	) -> float:
		play_skill_calls += 1
		return 1.0

	func release_unit(_unit_id: String) -> void:
		pass

	func hold_unit(_unit_id: String) -> void:
		pass

	func unit_view(_unit_id: String):
		return null

	func clear_unit_holds() -> void:
		pass


class FakeMain extends RefCounted:
	var _board = null
	var _local_turn_flow = null
	var _online_turn_flow = null
	var _last_attack_duration := 0.0
	var syncs := 0

	func get_node_or_null(_path: String):
		return null

	func _current_match_state():
		return null

	func _cancel_result_wait() -> void:
		pass

	func _sync_all() -> void:
		syncs += 1

	func _current_hud():
		return null

	func get_global_transform() -> Transform2D:
		return Transform2D.IDENTITY

	func create_tween() -> Tween:
		return Tween.new()


func _visuals(board: FakeBoard):
	var main := FakeMain.new()
	main._board = board
	var visuals := CombatVisuals.new()
	visuals.setup(main)
	visuals._queue = FakeQueue.new()
	return visuals


func test_attack_estimate_includes_jingang_delay() -> void:
	var board := FakeBoard.new()
	board.delayed = true
	var visuals = _visuals(board)
	assert_almost_eq(
		visuals._jingang_extra("target", 6), JINGANG_DELAY, 0.0001,
		"helper itself reports the 0.12s delay"
	)
	visuals.on_unit_attacked("attacker", "target", 6, -1, false)
	assert_eq(visuals._queue.entries.size(), 1, "one attack entry")
	assert_eq(str(visuals._queue.entries[0]["kind"]), "attack", "attack kind")
	assert_almost_eq(
		float(visuals._queue.entries[0]["estimate"]), BASE_ATTACK + JINGANG_DELAY, 0.0001,
		"attack estimate must include the 0.12s gold-seal flash delay"
	)
	assert_almost_eq(
		float(visuals._m._last_attack_duration), BASE_ATTACK + JINGANG_DELAY, 0.0001,
		"settlement delay mirror follows the same estimate"
	)

	# 对照组：无金刚不坏时不得加延迟。
	board.delayed = false
	var plain = _visuals(board)
	plain.on_unit_attacked("attacker", "target", 6, -1, false)
	assert_almost_eq(
		float(plain._queue.entries[0]["estimate"]), BASE_ATTACK, 0.0001,
		"no jingang means the plain attack estimate"
	)


func test_skill_estimate_includes_jingang_delay() -> void:
	var board := FakeBoard.new()
	board.delayed = true
	var visuals = _visuals(board)
	visuals.on_unit_skill_used(
		"caster", "ink_slash", "target", 6, -1, Vector2i(4, 2)
	)
	assert_eq(str(visuals._queue.entries[0]["kind"]), "skill", "skill kind")
	assert_almost_eq(
		float(visuals._queue.entries[0]["estimate"]), BASE_SKILL + JINGANG_DELAY, 0.0001,
		"skill estimate must include the 0.12s gold-seal flash delay"
	)

	board.delayed = false
	var plain = _visuals(board)
	plain.on_unit_skill_used("caster", "ink_slash", "target", 6, -1, Vector2i(4, 2))
	assert_almost_eq(
		float(plain._queue.entries[0]["estimate"]), BASE_SKILL, 0.0001,
		"no jingang means the plain skill estimate"
	)


func test_client_attack_estimate_includes_jingang_delay() -> void:
	var board := FakeBoard.new()
	board.delayed = true
	var visuals = _visuals(board)
	visuals.on_client_attack_visual("attacker", "target", 6, false)
	assert_almost_eq(
		float(visuals._queue.entries[0]["estimate"]), BASE_ATTACK + JINGANG_DELAY, 0.0001,
		"client replay uses the same delayed estimate"
	)


func test_busy_lock_is_released_when_queue_finishes() -> void:
	# 真实队列 + 手动触发的调度器：busy 期间锁棋盘，回调完成后解锁。
	var board := FakeBoard.new()
	var main := FakeMain.new()
	main._board = board
	var visuals := CombatVisuals.new()
	visuals.setup(main)
	var scheduled: Array = []
	visuals._queue.setup(
		null, func(duration: float, callback: Callable) -> Variant:
			scheduled.append({"duration": duration, "callback": callback})
			return null
	)
	visuals.on_unit_attacked("attacker", "target", 6, -1, false)
	assert_true(board.locked, "busy presentation locks the board")
	assert_true(scheduled.size() >= 2, "queue schedules normal and timeout handles")
	visuals._queue._finish(visuals._queue._token)
	assert_false(board.locked, "lock clears only after the delayed presentation finishes")
