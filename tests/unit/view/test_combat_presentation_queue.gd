extends TestCase

## 战斗表现队列：事件串行、busy 信号、剩余时长估计、清空/超时后的旧回调失效。

const QueueScript := preload("res://scripts/match/combat_presentation_queue.gd")

var _scheduled: Array = []
var _busy_events: Array = []


func reset() -> void:
	super.reset()
	_scheduled.clear()
	_busy_events.clear()


## 假调度器：记录时长与回调，由测试手动触发，不依赖场景树。
func _scheduler(duration: float, callback: Callable) -> Variant:
	_scheduled.append({"duration": duration, "callback": callback})
	return null


func _queue():
	var queue = QueueScript.new()
	queue.setup(null, Callable(self, "_scheduler"))
	queue.busy_changed.connect(func(busy: bool) -> void: _busy_events.append(busy))
	return queue


func test_entries_play_one_at_a_time() -> void:
	var order: Array = []
	var queue = _queue()
	var play_a := func() -> float:
		order.append("a")
		return 0.5
	var play_b := func() -> float:
		order.append("b")
		return 0.5
	queue.enqueue("a", play_a, 0.5)
	queue.enqueue("b", play_b, 0.5)

	assert_eq(order, ["a"], "only the first entry starts immediately")
	assert_true(queue.is_busy(), "queue is busy while entries remain")

	_scheduled[0]["callback"].call()
	assert_eq(order, ["a", "b"], "the second entry starts after the first finishes")

	_scheduled[2]["callback"].call()
	assert_eq(order, ["a", "b"], "finishing the last entry plays nothing else")
	assert_false(queue.is_busy(), "queue is idle after the last entry")
	assert_eq(_busy_events, [true, false], "busy signal only reports changes")


func test_estimate_covers_current_and_queued() -> void:
	var queue = _queue()
	var play_a := func() -> float: return 0.4
	var play_b := func() -> float: return 0.6
	queue.enqueue("a", play_a, 0.4)
	queue.enqueue("b", play_b, 0.6)

	assert_almost_eq(queue.remaining_estimate(), 1.0, 0.0001, "current + queued")
	queue.clear()
	assert_almost_eq(queue.remaining_estimate(), 0.0, 0.0001, "cleared queue")
	assert_false(queue.is_busy(), "cleared queue is idle")


func test_clear_invalidates_pending_callbacks() -> void:
	var order: Array = []
	var queue = _queue()
	var play_a := func() -> float:
		order.append("a")
		return 0.5
	var play_b := func() -> float:
		order.append("b")
		return 0.5
	queue.enqueue("a", play_a, 0.5)
	queue.enqueue("b", play_b, 0.5)
	queue.clear()

	_scheduled[0]["callback"].call()
	assert_eq(order, ["a"], "a cleared queue must not start the next entry")
	assert_false(queue.is_busy(), "cleared queue stays idle")


func test_timeout_advances_a_stuck_entry() -> void:
	var order: Array = []
	var queue = _queue()
	var play_a := func() -> float:
		order.append("a")
		return 0.5
	var play_b := func() -> float:
		order.append("b")
		return 0.5
	queue.enqueue("a", play_a, 0.5)
	queue.enqueue("b", play_b, 0.5)

	assert_gt(_scheduled[1]["duration"], _scheduled[0]["duration"], "timeout waits longer")
	# 正常回调当作丢失，只触发超时兜底。
	_scheduled[1]["callback"].call()
	assert_eq(order, ["a", "b"], "timeout must advance to the next entry")

	_scheduled[0]["callback"].call()
	assert_eq(order, ["a", "b"], "stale callback after timeout is ignored")
