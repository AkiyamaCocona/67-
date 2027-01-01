extends SceneTree

## Headless check: 大厅 → 加载页 → main.tscn 转场接线（含 M1 入场时序 / M2 超时与场景竞争 / M3 联机断线）。
## 覆盖：直接 load("res://main.tscn") 仍同步就绪；真实 Lobby 卡片切换后加载层出现（/root 末子节点）、
## 页面显示、键鼠输入被吞、墨迹盖满时启动入场（tween 有效 + scale<1 + alpha 淡入）、揭示后入场继续完成、
## current_scene 成为 Main 且关键节点齐全 / 状态正常、加载层与旧 Lobby 释放、重复触发幂等；
## 联机断线（peer_left / session_ended / 静默离线意图 / 外部改走 current_scene）取消加载回大厅且无残留；
## 新顺序：加载页先可见且在动（盖场末帧不加载目标场景），异步预载/分帧预热期间页面持续动效、
## 进度在预热区间 <100% 停住并持续推进；首次进 vs 二次进 headless 计时（总耗时 / 最大单帧间隔）；
## 快照 format 现为 37（旧 36 仍兼容）。
## 用法：godot --headless --path . -s tests/integration/main_loading_check.gd

const Overlay := preload("res://scripts/ui/match_loading_overlay.gd")
const Logic := preload("res://scripts/ui/match_loading_logic.gd")
const SnapshotFormat := preload("res://core/net/match_snapshot_format.gd")

const MAIN_SCENE := "res://main.tscn"
const LOBBY_SCENE := "res://scenes/lobby/Lobby.tscn"
const WAIT_LIMIT_MS := 10000
## 首次进（异步预载 + 分帧预热）单帧阻塞上限（headless 实测约几十 ms；宽松阈值防慢机器 flaky）。
const MAX_FRAME_MS_LIMIT := 200.0
const PRE_PAGE_MAX_FRAME_MS := 100.0


class InputProbe extends Node:
	var seen := 0

	func _input(event: InputEvent) -> void:
		if event is InputEventKey and event.pressed:
			seen += 1


var _entry_metrics: Dictionary = {}


func _init() -> void:
	call_deferred("_run")


func _expect(cond: bool, message: String) -> bool:
	if cond:
		return true
	printerr("main loading check FAIL: " + message)
	quit(1)
	return false


func _run() -> void:
	await process_frame
	if not _expect(SnapshotFormat.FORMAT_VERSION == 37, "snapshot format must stay 37"):
		return
	if not _expect(SnapshotFormat.ACCEPTED_FORMATS.has(36), "legacy format 36 accepted"):
		return
	if not _expect(Overlay.find_active(self) == null, "no overlay at startup"):
		return
	# 先跑两次真实大厅转场（首次冷加载 → 二次命中缓存），再验证直载同步路径（此时已缓存）。
	if not await _check_lobby_transition(0, false, "FIRST"):
		return
	if not await _check_lobby_transition(1, true, "SECOND"):
		return
	if not _check_entry_timings():
		return
	if not await _check_direct_main_sync():
		return
	if not await _check_online_disconnect_cases():
		return
	if not await _check_scene_changed_before_finish():
		return
	print("main loading check: OK")
	quit(0)


func _check_entry_timings() -> bool:
	var first: Dictionary = _entry_metrics.get("FIRST", {})
	var second: Dictionary = _entry_metrics.get("SECOND", {})
	if not _expect(not first.is_empty() and not second.is_empty(), "entry metrics recorded"):
		return false
	if not _expect(float(first.get("max_frame_ms", 9999.0)) < MAX_FRAME_MS_LIMIT,
		"first entry max frame gap bounded: %s" % str(first.get("max_frame_ms"))):
		return false
	if not _expect(float(first.get("before_page_max_frame_ms", 9999.0)) < PRE_PAGE_MAX_FRAME_MS,
		"cover / pre-page frames non-blocking: %s" % str(first.get("before_page_max_frame_ms"))):
		return false
	if not _expect(float(second.get("max_frame_ms", 9999.0)) < MAX_FRAME_MS_LIMIT,
		"second entry max frame gap bounded"):
		return false
	if not _expect(float(second.get("total_ms", 9999.0)) <= float(first.get("total_ms", 0.0)) + 50.0,
		"second entry not slower than first"):
		return false
	return true


## ③ 直接 load("res://main.tscn") 不走加载页：add_child 返回时已同步构建完成。
func _check_direct_main_sync() -> bool:
	var packed: PackedScene = load(MAIN_SCENE)
	if not _expect(packed != null, "main.tscn loads"):
		return false
	var main = packed.instantiate()
	root.add_child(main)
	if not _expect(is_instance_valid(main._board), "direct main: board built synchronously"):
		return false
	if not _expect(is_instance_valid(main._shop) and is_instance_valid(main._bench) \
		and is_instance_valid(main._gold_purse), "direct main: ui built synchronously"):
		return false
	if not _expect(main._local_turn_flow != null, "direct main: local flow ready"):
		return false
	if not _expect(Overlay.find_active(self) == null, "direct main: no loading overlay"):
		return false
	if not _expect(main._local_turn_flow.director.state.round == 1, "direct main: round 1"):
		return false
	main._sync_all()
	root.remove_child(main)
	main.free()
	await process_frame
	return true


func _load_lobby() -> bool:
	var net = root.get_node_or_null("NetSession")
	if not _expect(net != null, "NetSession autoload is missing"):
		return false
	net.leave_session()
	change_scene_to_file(LOBBY_SCENE)
	await process_frame
	await process_frame
	var lobby = current_scene
	if not _expect(lobby != null and lobby.name == "Lobby", "lobby scene loaded"):
		return false
	return true


## ① 真实 Lobby 卡片入口 → 加载页先可见且在动 → 异步预载/分帧构建/分帧预热 → 盖满入场 → 揭示。
func _check_lobby_transition(card_index: int, expect_sandbox: bool, label: String) -> bool:
	if not await _load_lobby():
		return false
	var lobby = current_scene
	var probe := InputProbe.new()
	root.add_child(probe)
	var start_us := Time.get_ticks_usec()
	lobby._on_card_pressed(card_index)
	var overlay = root.get_node_or_null(Overlay.OVERLAY_NAME)
	if not _expect(overlay != null, "loading overlay mounted on /root"):
		return false
	if not _expect(overlay.is_active() and overlay.swallows_input(), "overlay active + swallows input"):
		return false
	if not _expect(overlay.layer == Logic.OVERLAY_LAYER, "overlay uses dedicated layer"):
		return false
	if not _expect(overlay.current_phase() == Logic.Phase.COVER, "starts with ink cover"):
		return false
	if not _expect(bool(lobby._transitioning), "lobby guard set"):
		return false
	lobby._transition_to(MAIN_SCENE)
	if not _expect(root.get_node_or_null(Overlay.OVERLAY_NAME) == overlay,
		"transition is idempotent"):
		return false
	var results := await _wait_loading_finished(lobby, probe, start_us)
	if not _expect(bool(results.get("ok", false)), str(results.get("error", "loading failed"))):
		return false
	if not _expect(bool(results.get("saw_page", false)), label + ": loading page was visible"):
		return false
	if not _expect(bool(results.get("page_before_main", false)),
		label + ": page visible before target scene instantiated"):
		return false
	if not _expect(bool(results.get("anim_advancing_before_main", false)),
		label + ": loading page animating before target scene instantiated"):
		return false
	if not _expect(bool(results.get("saw_prewarm_interval", false)),
		label + ": progress held below 100% during prewarm frames"):
		return false
	if not _expect(bool(results.get("prewarm_anim_advancing", false)),
		label + ": page kept animating during prewarm"):
		return false
	if not _expect(bool(results.get("overlay_on_top", false)),
		label + ": overlay stays last /root child"):
		return false
	if not _expect(bool(results.get("input_swallowed", false)),
		label + ": input swallowed during loading"):
		return false
	var main = current_scene
	if not _expect(main != null and main.name == "Main", label + ": main is current scene"):
		return false
	await process_frame
	if not _expect(not is_instance_valid(lobby), label + ": previous lobby freed"):
		return false
	if not _expect(root.get_node_or_null(Overlay.OVERLAY_NAME) == null, label + ": overlay freed"):
		return false
	if not await _verify_main(main, expect_sandbox, probe, results):
		return false
	_entry_metrics[label] = results
	print("MAIN_LOADING_%s_ENTRY total_ms=%.1f max_frame_ms=%.1f before_page_max_frame_ms=%.1f max_gap[%s]" % [
		label, float(results.get("total_ms", 0.0)), float(results.get("max_frame_ms", 0.0)),
		float(results.get("before_page_max_frame_ms", 0.0)), str(results.get("max_gap_info", "")),
	])
	print("MAIN_LOADING_%s_PREWARM_PAGE_VISIBLE page_before_main=%s anim_advancing=%s prewarm_interval=%s prewarm_anim=%s" % [
		label, str(results.get("page_before_main", false)),
		str(results.get("anim_advancing_before_main", false)),
		str(results.get("saw_prewarm_interval", false)),
		str(results.get("prewarm_anim_advancing", false)),
	])
	probe.queue_free()
	return true


func _wait_loading_finished(lobby, probe, start_us: int) -> Dictionary:
	var start_ms := Time.get_ticks_msec()
	var results := {"ok": false}
	var injected_input := false
	var last_us := start_us
	var max_gap_us := 0
	var max_gap_us_before_page := 0
	var page_seen_before := false
	while true:
		await process_frame
		var now_us := Time.get_ticks_usec()
		var gap_us := now_us - last_us
		last_us = now_us
		var active = root.get_node_or_null(Overlay.OVERLAY_NAME)
		var phase := -1
		var progress := 0.0
		if active != null and active.is_active():
			phase = int(active.current_phase())
			progress = float(active.progress())
			if phase >= Logic.Phase.PAGE_REVEAL:
				page_seen_before = true
		if gap_us > max_gap_us:
			max_gap_us = gap_us
			var scene_name: String = current_scene.name if current_scene != null else "<null>"
			results["max_gap_info"] = "phase=%d progress=%.2f scene=%s t=%.0fms" % [
				phase, progress, scene_name, float(Time.get_ticks_usec() - start_us) / 1000.0
			]
		if not page_seen_before and gap_us > max_gap_us_before_page:
			max_gap_us_before_page = gap_us
		if active != null and active.is_active():
			if root.get_child(root.get_child_count() - 1) == active:
				results["overlay_on_top"] = true
			_sample_page_activity(active, results)
			if not injected_input and active.current_phase() >= Logic.Phase.LOADING \
				and root.get_node_or_null("Main") != null:
				injected_input = true
				var inject := await _inject_loading_input(active, lobby, probe)
				results["input_swallowed"] = bool(inject.get("swallowed", false))
			_sample_reveal_entrance(active, results)
		if current_scene != null and current_scene.name == "Main" \
			and root.get_node_or_null(Overlay.OVERLAY_NAME) == null:
			results["ok"] = true
			results["total_ms"] = float(Time.get_ticks_usec() - start_us) / 1000.0
			results["max_frame_ms"] = float(max_gap_us) / 1000.0
			results["before_page_max_frame_ms"] = float(max_gap_us_before_page) / 1000.0
			return results
		if Time.get_ticks_msec() - start_ms > WAIT_LIMIT_MS:
			var scene_name2: String = current_scene.name if current_scene != null else "<null>"
			results["error"] = "loading timeout (scene=%s overlay=%s)" % [
				scene_name2, str(active != null)
			]
			return results
	return results


## 页可见先于目标场景实例化、页动效持续推进、分帧预热期间进度停在 <100% 区间且页面在动。
func _sample_page_activity(active, results: Dictionary) -> void:
	var page = active.page_node()
	if page == null or not page.visible:
		return
	results["saw_page"] = true
	var anim_time := float(page.call("anim_time"))
	var main_node = root.get_node_or_null("Main")
	if main_node == null:
		results["page_before_main"] = true
		if not results.has("anim_before_main"):
			results["anim_before_main"] = anim_time
		elif anim_time > float(results.get("anim_before_main")) + 0.005:
			results["anim_advancing_before_main"] = true
	if active.current_phase() == Logic.Phase.LOADING and main_node != null \
		and float(active.progress()) > 0.85 and float(active.progress()) < 0.999:
		results["saw_prewarm_interval"] = true
		if not results.has("prewarm_anim"):
			results["prewarm_anim"] = anim_time
		elif anim_time > float(results.get("prewarm_anim")) + 0.01:
			results["prewarm_anim_advancing"] = true


## M1：揭示阶段必须已经处于入场动画中（tween 有效、棋盘 scale<1、alpha 处于淡入而非恒 1）。
func _sample_reveal_entrance(active, results: Dictionary) -> void:
	if active.current_phase() != Logic.Phase.REVEAL:
		return
	var main_now = root.get_node_or_null("Main")
	if main_now == null or not is_instance_valid(main_now.get("_board")):
		return
	var tween = main_now.get("_entrance_tween")
	if tween != null and is_instance_valid(tween) and tween.is_valid() and tween.is_running():
		results["entrance_tween"] = true
	if main_now.get("_board").scale.x < 0.999:
		results["entrance_scale"] = true
	if main_now.get("_board").modulate.a < 0.99:
		results["entrance_fade"] = true


func _inject_loading_input(overlay, lobby, probe) -> Dictionary:
	var seen_before: int = probe.seen
	var main_now = root.get_node_or_null("Main")
	var point := Vector2(800, 500)
	if main_now != null and is_instance_valid(main_now.get("_gear_button")):
		point = main_now.get("_gear_button").get_global_rect().get_center()
	_send_key(KEY_ESCAPE)
	_send_key(KEY_B)
	_send_mouse_click(point)
	await process_frame
	var settings_closed: bool = main_now == null or main_now.get("_settings") == null \
		or not bool(main_now.get("_settings").is_open())
	var swallowed: bool = probe.seen == seen_before \
		and not bool(lobby._panel_layer.is_open()) \
		and settings_closed \
		and bool(overlay.swallows_input())
	return {"swallowed": swallowed}


func _verify_main(main, expect_sandbox: bool, probe, results: Dictionary) -> bool:
	if not _expect(is_instance_valid(main._board) and is_instance_valid(main._shop) \
		and is_instance_valid(main._bench) and is_instance_valid(main._gold_purse),
		"main key nodes exist"):
		return false
	if not _expect(main._local_turn_flow != null, "local turn flow built"):
		return false
	if not _expect(bool(main._sandbox_mode) == expect_sandbox, "card mode matches sandbox flag"):
		return false
	if not _expect(not bool(main._settings.is_open()), "loading input did not open settings"):
		return false
	if not _expect(int(main._style_index) == 5, "loading input did not change board style"):
		return false
	main._sync_all()
	var state = main._local_turn_flow.director.state
	if not _expect(state != null and state.round == 1 and state.active_side == "player",
		"main state synced after reveal"):
		return false
	if not _expect(bool(results.get("entrance_tween", false)) \
		and bool(results.get("entrance_scale", false)) \
		and bool(results.get("entrance_fade", false)),
		"entrance playing during reveal (tween + scale<1 + fading alpha)"):
		return false
	if not await _wait_entrance_done(main):
		return false
	var seen_before: int = probe.seen
	_send_key(KEY_X)
	await process_frame
	if not _expect(probe.seen > seen_before, "input no longer swallowed after reveal"):
		return false
	return true


func _wait_entrance_done(main) -> bool:
	var deadline := Time.get_ticks_msec() + 1500
	while Time.get_ticks_msec() < deadline:
		var tween = main.get("_entrance_tween")
		if tween == null or not is_instance_valid(tween) or not tween.is_valid() \
			or not tween.is_running():
			break
		await process_frame
	if not _expect(main._board.modulate.a > 0.9 \
		and absf(main._board.scale.x - 1.0) < 0.06, "entrance completed with board visible"):
		return false
	return true


func _set_fake_online(net) -> void:
	# mode=LAN(1), role=HOST(1)：模拟联机会话已进入对局，供加载页识别在线意图。
	net.mode = 1
	net.role = 1
	net.local_side = "player"
	net.remote_side = "enemy"
	net.remote_name = "对手"
	net.local_match_mode = "standard"
	net.match_running = true
	net.match_id = "loadtest"
	net.match_seed = 7
	net.last_match_snapshot.clear()


func _clear_fake_online(net) -> void:
	net.mode = 0
	net.role = 0
	net.local_side = ""
	net.remote_side = ""
	net.remote_name = ""
	net.local_match_mode = "standard"
	net.match_running = false
	net.match_id = ""
	net.match_seed = 0
	net.last_match_snapshot.clear()


func _wait_for_main(limit_ms: int):
	var deadline := Time.get_ticks_msec() + limit_ms
	while Time.get_ticks_msec() < deadline:
		var node = root.get_node_or_null("Main")
		if node != null:
			return node
		await process_frame
	return null


func _expect_lobby_cancelled(lobby, label: String) -> bool:
	await process_frame
	if not _expect(root.get_node_or_null(Overlay.OVERLAY_NAME) == null, label + ": overlay freed"):
		return false
	if not _expect(current_scene == lobby and is_instance_valid(lobby), label + ": lobby stays current"):
		return false
	if not _expect(not bool(lobby._transitioning), label + ": lobby _transitioning reset"):
		return false
	if not _expect(root.get_node_or_null("Main") == null, label + ": no Main left"):
		return false
	return true


## M3：加载窗口内断线 / 静默离线意图 / 外部 cancel_active 全部取消加载回大厅。
func _check_online_disconnect_cases() -> bool:
	var net = root.get_node_or_null("NetSession")
	if not _expect(net != null, "NetSession autoload is missing"):
		return false
	# A: peer_left 在盖场阶段（Main 尚未实例化）
	if not await _load_lobby():
		return false
	var lobby = current_scene
	_set_fake_online(net)
	lobby._transition_to(MAIN_SCENE)
	var overlay = root.get_node_or_null(Overlay.OVERLAY_NAME)
	if not _expect(overlay != null and overlay.is_online_intent(), "online transition marks intent"):
		return false
	net.peer_left.emit("对手已离开，对局中断")
	if not await _expect_lobby_cancelled(lobby, "peer_left during cover"):
		return false
	_clear_fake_online(net)
	# A2: 外部 cancel_active（返回大厅/离开对局前取消入口）
	if not await _load_lobby():
		return false
	lobby = current_scene
	lobby._transition_to(MAIN_SCENE)
	if not _expect(Overlay.cancel_active(self, "test_cancel"), "cancel_active cancels overlay"):
		return false
	if not await _expect_lobby_cancelled(lobby, "cancel_active"):
		return false
	# B: session_ended 在 Main 已实例化、流程阶段之前
	if not await _load_lobby():
		return false
	lobby = current_scene
	_set_fake_online(net)
	lobby._transition_to(MAIN_SCENE)
	if not _expect(await _wait_for_main(3000) != null, "Main spawned before disconnect"):
		return false
	net.session_ended.emit()
	if not await _expect_lobby_cancelled(lobby, "session_ended before flow stage"):
		return false
	_clear_fake_online(net)
	# C: 静默离线（不触发信号）+ 加载层在线意图 → 流程阶段拒绝建本地流程并 abort
	if not await _load_lobby():
		return false
	lobby = current_scene
	_set_fake_online(net)
	lobby._transition_to(MAIN_SCENE)
	if not _expect(await _wait_for_main(3000) != null, "Main spawned for intent defense"):
		return false
	net.match_running = false
	var deadline := Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < deadline and root.get_node_or_null(Overlay.OVERLAY_NAME) != null:
		await process_frame
	if not _expect(root.get_node_or_null(Overlay.OVERLAY_NAME) == null,
		"offline intent aborts loading"):
		return false
	if not await _expect_lobby_cancelled(lobby, "silent offline intent"):
		return false
	_clear_fake_online(net)
	return true


## M2/M3：加载中 current_scene 被外部改走 → 揭示完成时 _finish 不得写回旧 Main，改为 abort。
func _check_scene_changed_before_finish() -> bool:
	if not await _load_lobby():
		return false
	var lobby = current_scene
	lobby._transition_to(MAIN_SCENE)
	if not _expect(await _wait_for_main(3000) != null, "Main spawned for scene-change test"):
		return false
	change_scene_to_file(LOBBY_SCENE)
	await process_frame
	await process_frame
	var new_lobby = current_scene
	if not _expect(new_lobby != null and new_lobby != lobby and new_lobby.name == "Lobby",
		"external scene change loaded new lobby"):
		return false
	var deadline := Time.get_ticks_msec() + 6000
	while Time.get_ticks_msec() < deadline and root.get_node_or_null(Overlay.OVERLAY_NAME) != null:
		await process_frame
	if not _expect(root.get_node_or_null(Overlay.OVERLAY_NAME) == null, "overlay finished"):
		return false
	await process_frame
	if not _expect(current_scene == new_lobby and new_lobby.name == "Lobby",
		"finish must not write back old Main"):
		return false
	if not _expect(root.get_node_or_null("Main") == null, "old Main discarded after scene change"):
		return false
	return true


func _send_key(keycode: int) -> void:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = true
	Input.parse_input_event(event)


func _send_mouse_click(point: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = point
		event.global_position = point
		Input.parse_input_event(event)
