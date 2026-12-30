extends RefCounted

## 主场景启动接线：创建所有子模块、构建界面、进入本地或联机流程、触发入场。
## 由 main.gd 的 _ready() 调用；成员全部写在传入的 view 上。
##
## 阶段化：所有阶段共用同一批阶段函数。
## - 直接 load("res://main.tscn") / 切 main.tscn（无加载层）：同步依次执行全部阶段 + play_entrance()，与既有行为一致。
## - 经大厅/联机加载页进入（/root 有活跃 MatchLoadingOverlay）：分帧执行（阶段间 await process_frame）并回报进度；
##   全部完成后由加载页在遮罩下预热若干帧 → 墨迹揭示 → 回调 main.play_loading_entrance()。

const PIECE_ART_ASSETS := preload("res://scripts/art/piece_art_assets.gd")
const PIECE_PREWARM := preload("res://scripts/ui/match_loading_prewarm.gd")
const LOADING_OVERLAY := preload("res://scripts/ui/match_loading_overlay.gd")

## 阶段权重表（与 STAGE_COUNT 一一对应；加载页进度条按真实阶段完成度累计）。
## 8 = 外部图片分帧预热（staged 路径分批加载；sync 路径仍同步预热），9 = 遮罩下渲染预热帧。
const STAGE_WEIGHTS := [1.0, 2.0, 2.5, 1.0, 2.0, 1.5, 2.0, 0.5, 1.0, 0.5]
const STAGE_COUNT := 10
## 建立本地/联机流程的阶段下标（联机意图失效时在此前中止，不建 LocalTurnFlow）。
const FLOW_STAGE_INDEX := 6
const PREWARM_STAGE_INDEX := 8
## 遮罩下真实渲染预热帧数（让 shader 编译 / 纹理上传 / 字形栅格在加载页背面完成）。
const PREWARM_RENDER_FRAMES := 3


static func ready(view) -> void:
	assert(STAGE_WEIGHTS.size() == STAGE_COUNT, "STAGE_WEIGHTS/STAGE_COUNT drifted")
	var overlay = find_active_overlay(view)
	if overlay == null:
		_run_all_stages_sync(view)
		if is_instance_valid(view) and is_instance_valid(view._style_control):
			view._style_control.play_entrance()
		return
	_run_staged(view, overlay)


## 查找 /root 上正在加载本 view 的活跃加载层；没有返回 null。
static func find_active_overlay(view):
	var tree = view.get_tree()
	if tree == null or tree.root == null:
		return null
	var node = tree.root.get_node_or_null(LOADING_OVERLAY.OVERLAY_NAME)
	if node == null or not node.has_method("is_loading_scene"):
		return null
	if not bool(node.call("is_active")) or not bool(node.call("is_loading_scene", view)):
		return null
	return node


static func _run_all_stages_sync(view) -> void:
	for index in STAGE_COUNT:
		_run_stage(view, index)


## 分帧路径：先登记权重并让出一帧再跑 stage 0（mount 帧只做挂树，不阻塞加载页）；
## 阶段 0..7 每帧一个；随后分帧预热外部图 + 遮罩下渲染预热帧（进度停在 90%–97% 区间且页面持续动效）；
## 全部完成才通知加载层（进度到 100% + 最短展示由加载层校验）。
## 加载层中途 abort（超时/断线/取消）或联机意图已失效时立刻停手，不继续建流程、不播入场。
static func _run_staged(view, overlay) -> void:
	overlay.setup_stages(STAGE_WEIGHTS)
	await view.get_tree().process_frame
	for index in PREWARM_STAGE_INDEX:
		if not is_instance_valid(view) or not _overlay_running(overlay):
			return
		if index == FLOW_STAGE_INDEX and not _online_intent_ready(view, overlay):
			overlay.abort("online_lost")
			return
		_run_stage(view, index)
		overlay.complete_stage()
		await view.get_tree().process_frame
	if not await _run_prewarm_phase(view, overlay):
		return
	overlay.notify_scene_ready(view)


## staged 预热阶段：finish_entrance 让主场景在页面遮罩后真实可见 → 外部图分帧预热（阶段 8）→
## 遮罩下渲染预热帧（阶段 9，进度停在预热区间且页面在动）→ 完成最后一阶段（100%）。
static func _run_prewarm_phase(view, overlay) -> bool:
	if not is_instance_valid(view) or not _overlay_running(overlay):
		return false
	view._style_control.finish_entrance()
	if not await PIECE_PREWARM.run_staged(view, overlay):
		return false
	overlay.set_stage_fraction(0.0)
	overlay.complete_stage()
	for _i in PREWARM_RENDER_FRAMES:
		await view.get_tree().process_frame
		if not is_instance_valid(view) or not _overlay_running(overlay):
			return false
	overlay.set_stage_fraction(0.0)
	overlay.complete_stage()
	return true


## 加载层仍挂载且活跃（abort 后为 false）。
static func _overlay_running(overlay) -> bool:
	if not is_instance_valid(overlay):
		return false
	return bool(overlay.call("is_active"))


## 分帧路径联机意图判定：加载层认出联机会话但此刻 NetSession 已离线/中断 → 不建本地流程。
## 单机/沙盒转场 is_online_intent() 为 false，始终返回 true；sync 直载不经过这里。
static func _online_intent_ready(view, overlay) -> bool:
	if not bool(overlay.call("is_online_intent")):
		return true
	var net = view.get_node_or_null("/root/NetSession")
	if net == null:
		return false
	return bool(net.call("is_online")) and bool(net.get("match_running"))


static func _run_stage(view, index: int) -> void:
	match index:
		0:
			_stage_prepare(view)
		1:
			_stage_wire_modules_a(view)
		2:
			_stage_wire_modules_b(view)
		3:
			_stage_build_board(view)
		4:
			_stage_build_ui_a(view)
		5:
			_stage_build_ui_b(view)
		6:
			_stage_start_flow(view)
		7:
			_stage_layout(view)
		8:
			_stage_prewarm_art(view)
		9:
			_stage_prewarm_render(view)


static func _stage_prepare(view) -> void:
	TranslationServer.set_locale("zh_CN")
	_warn_missing_piece_art(view)
	view._net = view.get_node_or_null("/root/NetSession")
	view._sandbox_mode = view._net != null and view._net.is_sandbox()
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# 根节点不拦截空白区域的点击，让棋盘能通过 _unhandled_input 取消选择。
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view._build_fonts()


static func _stage_wire_modules_a(view) -> void:
	view._cloud_wiring = view.CLOUD_WIRING_SCRIPT.new()
	view._cloud_wiring.setup(view)
	view._skill_targeting = view.SKILL_TARGETING_SCRIPT.new()
	view._skill_targeting.setup(view)
	view._skill_entries = view.SKILL_ENTRIES_SCRIPT.new()
	view._skill_entries.setup(view)
	view._treasure_entries = view.TREASURE_ENTRIES_SCRIPT.new()
	view._treasure_entries.setup(view)
	view._skill_menu_wiring = view.SKILL_MENU_SCRIPT.new()
	view._skill_menu_wiring.setup(view)
	view._chest_wiring = view.CHEST_OVERLAY_SCRIPT.new()
	view._chest_wiring.setup(view)
	view._chest_flight = view.CHEST_FLIGHT_SCRIPT.new()
	view._chest_flight.setup(view)
	view._sell_wiring = view.SELL_CONTROLLER_SCRIPT.new()
	view._sell_wiring.setup(view)
	view._drag_wiring = view.DRAG_CONTROLLER_SCRIPT.new()
	view._drag_wiring.setup(view)
	view._drop_wiring = view.DROP_CONTROLLER_SCRIPT.new()
	view._drop_wiring.setup(view)
	view._result_flow = view.RESULT_FLOW_SCRIPT.new()
	view._result_flow.setup(view)
	view._online_session = view.ONLINE_SESSION_SCRIPT.new()
	view._online_session.setup(view)
	view._style_control = view.STYLE_CONTROLLER_SCRIPT.new()
	view._style_control.setup(view)


static func _stage_wire_modules_b(view) -> void:
	view._shop_actions = view.SHOP_ACTIONS_SCRIPT.new()
	view._shop_actions.setup(view)
	view._bench_actions = view.BENCH_ACTIONS_SCRIPT.new()
	view._bench_actions.setup(view)
	view._layout_wiring = view.LAYOUT_WIRING_SCRIPT.new()
	view._layout_wiring.setup(view)
	view._build_wiring = view.BUILD_SCRIPT.new()
	view._build_wiring.setup(view)
	view._ornaments = view.ORNAMENTS_SCRIPT.new()
	view._ornaments.setup(view)
	view._sandbox_wiring = view.SANDBOX_WAREHOUSE_WIRING_SCRIPT.new()
	view._sandbox_wiring.setup(view)
	view._sandbox_adjust = view.SANDBOX_ADJUST_SCRIPT.new()
	view._sandbox_adjust.setup(view)
	view._combat_visuals = view.COMBAT_VISUALS_SCRIPT.new()
	view._combat_visuals.setup(view)
	view._shield_visuals = view.PROTECTION_SHIELD_VISUALS_SCRIPT.new()
	view._shield_visuals.setup(view)
	view._fatian_visuals = view.FATIAN_VISUALS_SCRIPT.new()
	view._fatian_visuals.setup(view)
	view._shenwai_visuals = view.SHENWAI_VISUALS_SCRIPT.new()
	view._shenwai_visuals.setup(view)
	view._wall_presentation = view.WALL_PRESENTATION_SCRIPT.new()
	view._wall_presentation.setup(view)
	view._wall_info_wiring = view.WALL_INFO_WIRING_SCRIPT.new()
	view._wall_info_wiring.setup(view)
	view._ground_treasure_info_wiring = view.GROUND_TREASURE_INFO_WIRING_SCRIPT.new()
	view._ground_treasure_info_wiring.setup(view)
	view._state_sync = view.STATE_SYNC_SCRIPT.new()
	view._state_sync.setup(view)
	view._guards = view.GUARDS_SCRIPT.new()
	view._guards.setup(view)
	view._input_router = view.INPUT_ROUTER_SCRIPT.new()
	view._input_router.setup(view)
	view._signal_wiring = view.SIGNAL_WIRING_SCRIPT.new()
	view._signal_wiring.setup(view)
	view._settings_flow = view.SETTINGS_FLOW_SCRIPT.new()
	view._settings_flow.setup(view)


static func _stage_build_board(view) -> void:
	view._build_wiring.build_background()
	view._build_wiring.build_board()
	view._build_wiring.build_attack_layer()
	view._build_wiring.build_targeting_focus()
	view._board.set_style(view._style_index)
	view._ornaments.build_left()
	view._ornaments.build_right()


static func _stage_build_ui_a(view) -> void:
	view._build_wiring.build_shop()
	view._build_wiring.build_bench()
	view._build_wiring.build_piece_info()
	view._build_wiring.build_wall_info()
	view._build_wiring.build_ground_treasure_info()
	view._build_wiring.build_gold_purse()
	view._build_wiring.build_sell_shovel()
	view._build_wiring.build_drag_layer()
	view._build_wiring.build_merge_prompt()
	view._build_wiring.build_merge_animation()
	view._build_wiring.build_bench_swap_animation()
	view._build_wiring.build_chest_animation()


static func _stage_build_ui_b(view) -> void:
	view._build_wiring.build_chest_reward()
	view._build_wiring.build_skill_menu()
	view._build_wiring.build_sandbox_stat_menu()
	view._build_wiring.build_toast()
	view._ornaments.build_hint()
	view._build_settings()
	view._build_wiring.build_result_view()


static func _stage_start_flow(view) -> void:
	if view._net != null and view._net.is_online() and bool(view._net.match_running):
		view._online_session.setup_online()
	else:
		view._signal_wiring.build_local_turn_flow()
		# 单机/热座没有真正的对手名；竖排名用通用的「对手 / 棋手」占位。
		view._apply_side_names("对手", "棋手")
	view._sandbox_wiring.build()


static func _stage_layout(view) -> void:
	view.resized.connect(view._layout)
	view._layout()


static func _stage_prewarm_art(view) -> void:
	var config = view.get_node_or_null("/root/ConfigDB")
	if config == null:
		return
	var pieces: Variant = config.get("pieces")
	if typeof(pieces) == TYPE_DICTIONARY:
		PIECE_ART_ASSETS.prewarm(pieces)


## 遮罩下渲染预热阶段：staged 路径在 _run_prewarm_phase 里分帧 await；sync 直载路径无需额外帧（no-op）。
static func _stage_prewarm_render(_view) -> void:
	pass


## 开发期主动提醒：普通棋子 4 个用图位置（head/shop_bg/token/full）缺哪张列一次。
static func _warn_missing_piece_art(view) -> void:
	if not OS.is_debug_build():
		return
	var config = view.get_node_or_null("/root/ConfigDB")
	if config == null:
		return
	var pieces: Variant = config.get("pieces")
	if typeof(pieces) == TYPE_DICTIONARY:
		PIECE_ART_ASSETS.warn_missing_pieces(pieces)
