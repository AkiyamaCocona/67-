extends RefCounted

## 主场景启动接线：创建所有子模块、构建界面、进入本地或联机流程、触发入场。
## 由 main.gd 的 _ready() 调用；成员全部写在传入的 view 上。

const PIECE_ART_ASSETS := preload("res://scripts/art/piece_art_assets.gd")


static func ready(view) -> void:
	TranslationServer.set_locale("zh_CN")
	_warn_missing_piece_art(view)
	view._net = view.get_node_or_null("/root/NetSession")
	view._sandbox_mode = view._net != null and view._net.is_sandbox()
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# 根节点不拦截空白区域的点击，让棋盘能通过 _unhandled_input 取消选择。
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view._build_fonts()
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
	view._combat_visuals = view.COMBAT_VISUALS_SCRIPT.new()
	view._combat_visuals.setup(view)
	view._shield_visuals = view.PROTECTION_SHIELD_VISUALS_SCRIPT.new()
	view._shield_visuals.setup(view)
	view._fatian_visuals = view.FATIAN_VISUALS_SCRIPT.new()
	view._fatian_visuals.setup(view)
	view._shenwai_visuals = view.SHENWAI_VISUALS_SCRIPT.new()
	view._shenwai_visuals.setup(view)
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
	view._build_wiring.build_background()
	view._build_wiring.build_board()
	view._build_wiring.build_attack_layer()
	view._build_wiring.build_targeting_focus()
	view._board.set_style(view._style_index)
	view._ornaments.build_left()
	view._ornaments.build_right()
	view._build_wiring.build_shop()
	view._build_wiring.build_bench()
	view._build_wiring.build_piece_info()
	view._build_wiring.build_gold_purse()
	view._build_wiring.build_sell_shovel()
	view._build_wiring.build_drag_layer()
	view._build_wiring.build_merge_prompt()
	view._build_wiring.build_merge_animation()
	view._build_wiring.build_bench_swap_animation()
	view._build_wiring.build_chest_animation()
	view._build_wiring.build_chest_reward()
	view._build_wiring.build_skill_menu()
	view._build_wiring.build_toast()
	view._ornaments.build_hint()
	view._build_settings()
	view._build_wiring.build_result_view()

	if view._net != null and view._net.is_online() and bool(view._net.match_running):
		view._online_session.setup_online()
	else:
		view._signal_wiring.build_local_turn_flow()
		# 单机/热座没有真正的对手名；竖排名用通用的「对手 / 棋手」占位。
		view._apply_side_names("对手", "棋手")
	view._sandbox_wiring.build()

	view.resized.connect(view._layout)
	view._layout()
	view._style_control.play_entrance()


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
