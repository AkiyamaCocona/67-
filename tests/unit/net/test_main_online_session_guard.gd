extends TestCase

## S26 追加回归（纯生命周期稳定性修复，不改协议 / 快照 / 命令 / 规则）：
## main_online_session.on_peer_left / on_session_ended 的第一道守卫必须是
## _session_alive()（is_instance_valid(_m) 短路，freed 引用安全），然后才允许读
## _m._online_leaving / _m._peer_left_pending。
## 背景：peer_left 信号挂在长生命周期的 NetSession 上，2 秒返回大厅定时器
## （SceneTreeTimer 不随 Main 释放）窗口内玩家 F10 回大厅会释放 main；旧顺序先读
## 已释放 main 的字段会报 SCRIPT ERROR。
## 本测试用 RefCounted 假 main 的属性 getter 访问计数证明顺序：
## 假 main 报告「不在树中」（_session_alive=false）时，两个字段 getter 一次都不应被调用
## （旧顺序会先读 _online_leaving，计数为 1，本测试即失败）；另用真实 freed Node
## 覆盖「_m 已释放」的生产事故形态（进程级无 SCRIPT ERROR 另由临时探针 + 全量日志扫描）。

const SessionScript := preload("res://scripts/main_online_session.gd")


## RefCounted 假 main：is_instance_valid 为真；is_inside_tree/can_process 是普通方法
## （不是重写 Node 原生方法，避免 NATIVE_METHOD_OVERRIDE 警告被当错误）。
class FakeMain extends RefCounted:
	var leaving_value := false
	var pending_value := false
	var force_alive := false
	var leaving_reads := 0
	var pending_reads := 0
	var return_calls := 0

	var _online_leaving: bool:
		get:
			leaving_reads += 1
			return leaving_value
		set(value):
			leaving_value = value

	var _peer_left_pending: bool:
		get:
			pending_reads += 1
			return pending_value
		set(value):
			pending_value = value

	func is_inside_tree() -> bool:
		return force_alive

	func can_process() -> bool:
		return force_alive

	func _return_to_lobby() -> void:
		return_calls += 1


func test_peer_left_and_session_ended_guard_before_main_fields() -> void:
	var main := FakeMain.new()
	var session = SessionScript.new()
	session.setup(main)

	# 情形 1：main 有效但不在场景树中（_session_alive 为 false）。
	session.on_peer_left("对手离开了")
	assert_eq(main.leaving_reads, 0, "存活短路前不得读 _online_leaving")
	assert_eq(main.pending_reads, 0, "存活短路前不得读 _peer_left_pending")
	assert_false(main.pending_value, "不置 pending 标记")
	assert_eq(main.return_calls, 0, "不触发返回大厅")
	session.on_session_ended()
	assert_eq(main.leaving_reads, 0, "session_ended 同样先存活短路")
	assert_eq(main.return_calls, 0)

	# 情形 2：main 存活（在树中且可处理），但 F10 离开标记已置 / 已有 pending：短路且无副作用。
	main.force_alive = true
	main.leaving_value = true
	session.on_peer_left("对手离开了")
	assert_eq(main.pending_reads, 0, "_online_leaving 已短路，不应再读 pending")
	assert_false(main.pending_value)
	assert_eq(main.return_calls, 0)

	main.leaving_value = false
	main.pending_value = true
	session.on_peer_left("对手离开了")
	assert_true(main.pending_value, "既有 pending 标记保持不变")
	assert_eq(main.return_calls, 0, "pending 短路不触发返回大厅")
	main.pending_value = false

	session.on_session_ended()
	assert_eq(main.return_calls, 1, "存活且无标记时 session_ended 正常返回大厅")

	# 情形 3：真实 Node 已 free（2 秒窗口内回大厅 / 信号延迟触发）：
	# 两个入口都必须在 is_instance_valid 短路处安全返回，不在 freed 实例上读字段。
	var freed_main := Node.new()
	session.setup(freed_main)
	freed_main.free()
	assert_false(is_instance_valid(session._m), "夹具前提：main 已 free")
	session.on_peer_left("对手离开了")
	session.on_session_ended()
	assert_true(is_instance_valid(session), "session 叶子本身仍由信号/调用方持有")
