extends Control

const BACKGROUND_SHADER := preload("res://shaders/ink_background.gdshader")
const UiLayers := preload("res://scripts/ui/ui_layers.gd")
const BOARD_SCRIPT := preload("res://scripts/board.gd")
const SETTINGS_OVERLAY_SCRIPT := preload("res://scripts/ui/settings_overlay.gd")
const ONLINE_STATUS_SCRIPT := preload("res://scenes/match/online_match_status.gd")
const SIDE_NAMES_SCRIPT := preload("res://scripts/match/side_names_view.gd")
const LOCAL_TURN_FLOW_SCRIPT := preload("res://scripts/match/local_turn_flow.gd")
const ONLINE_TURN_FLOW_SCRIPT := preload("res://scripts/match/online_turn_flow.gd")
const SHOP_VIEW_SCRIPT := preload("res://scripts/shop/shop_view.gd")
const BENCH_VIEW_SCRIPT := preload("res://scripts/bench/bench_view.gd")
const GOLD_PURSE_SCRIPT := preload("res://scripts/shop/gold_purse_view.gd")
const GOLD_PURSE_LAYOUT := preload("res://scripts/shop/gold_purse_layout.gd")
const SELL_SHOVEL_SCRIPT := preload("res://scripts/ui/sell_shovel_view.gd")
const SELL_SHOVEL_LAYOUT := preload("res://scripts/shop/sell_shovel_layout.gd")
const DRAG_LAYER_SCRIPT := preload("res://scripts/ui/piece_drag_layer.gd")
const MERGE_PROMPT_SCRIPT := preload("res://scripts/ui/merge_place_prompt.gd")
const MERGE_ANIMATION_SCRIPT := preload("res://scripts/ui/merge_animation.gd")
const BENCH_SWAP_ANIMATION_SCRIPT := preload("res://scripts/ui/bench_swap_animation.gd")
const CHEST_REWARD_SCRIPT := preload("res://scripts/ui/chest_reward_view.gd")
const CHEST_ANIMATION_SCRIPT := preload("res://scripts/ui/chest_animation.gd")
const RESULT_VIEW_SCRIPT := preload("res://scripts/ui/match_result_view.gd")
const HERO_SKILL_MENU_SCRIPT := preload("res://scripts/ui/hero_skill_menu.gd")
const TREASURE_MENU_SCRIPT := preload("res://scripts/ui/treasure_menu.gd")
const PIECE_INFO_SCRIPT := preload("res://scripts/ui/piece_info_panel.gd")
const TARGETING_FOCUS_SCRIPT := preload("res://scripts/ui/targeting_focus_overlay.gd")
const PIECE_INFO_WIRING_SCRIPT := preload("res://scripts/main_piece_info.gd")
const CLOUD_WIRING_SCRIPT := preload("res://scripts/main_cloud_targeting.gd")
const SKILL_TARGETING_SCRIPT := preload("res://scripts/main_skill_targeting.gd")
const SKILL_ENTRIES_SCRIPT := preload("res://scripts/main_skill_entries.gd")
const TREASURE_ENTRIES_SCRIPT := preload("res://scripts/main_treasure_entries.gd")
const SKILL_MENU_SCRIPT := preload("res://scripts/main_skill_menu.gd")
const CHEST_OVERLAY_SCRIPT := preload("res://scripts/main_chest_overlay.gd")
const CHEST_FLIGHT_SCRIPT := preload("res://scripts/main_chest_flight.gd")
const SELL_CONTROLLER_SCRIPT := preload("res://scripts/main_sell_controller.gd")
const DRAG_CONTROLLER_SCRIPT := preload("res://scripts/main_drag_controller.gd")
const DROP_CONTROLLER_SCRIPT := preload("res://scripts/main_drop_controller.gd")
const RESULT_FLOW_SCRIPT := preload("res://scripts/main_result_flow.gd")
const ONLINE_SESSION_SCRIPT := preload("res://scripts/main_online_session.gd")
const STYLE_CONTROLLER_SCRIPT := preload("res://scripts/main_style_controller.gd")
const SHOP_ACTIONS_SCRIPT := preload("res://scripts/main_shop_actions.gd")
const BENCH_ACTIONS_SCRIPT := preload("res://scripts/main_bench_actions.gd")
const LAYOUT_WIRING_SCRIPT := preload("res://scripts/main_layout.gd")
const BUILD_SCRIPT := preload("res://scripts/main_build.gd")
const ORNAMENTS_SCRIPT := preload("res://scripts/main_ornaments.gd")
const SANDBOX_WAREHOUSE_WIRING_SCRIPT := preload("res://scripts/main_sandbox_warehouse.gd")
const SANDBOX_STAT_MENU_SCRIPT := preload("res://scripts/sandbox/sandbox_stat_menu.gd")
const SANDBOX_ADJUST_SCRIPT := preload("res://scripts/main_sandbox_adjust.gd")
const COMBAT_VISUALS_SCRIPT := preload("res://scripts/main_combat_visuals.gd")
const PROTECTION_SHIELD_VISUALS_SCRIPT := preload("res://scripts/board/protection_shield_visuals.gd")
const FATIAN_VISUALS_SCRIPT := preload("res://scripts/board/fatian_visuals.gd")
const SHENWAI_VISUALS_SCRIPT := preload("res://scripts/board/shenwai_visuals.gd")
## 安检墙表现控制器（公开 wall_events 切片回放 + 攻击墙表现 + 输入锁）。
const WALL_PRESENTATION_SCRIPT := preload("res://scripts/match/wall_presentation.gd")
## 安检墙悬停介绍栏（节点 + 悬停接线）。
const WALL_INFO_TIP_SCRIPT := preload("res://scripts/ui/wall_info_tip.gd")
const WALL_INFO_WIRING_SCRIPT := preload("res://scripts/main_wall_info.gd")
## 地面宝器（定海神针亡语掉落）悬停介绍栏（节点 + 悬停接线）。
const GROUND_TREASURE_INFO_TIP_SCRIPT := preload("res://scripts/ui/ground_treasure_info_tip.gd")
const GROUND_TREASURE_INFO_WIRING_SCRIPT := preload("res://scripts/main_ground_treasure_info.gd")
const STATE_SYNC_SCRIPT := preload("res://scripts/main_state_sync.gd")
const GUARDS_SCRIPT := preload("res://scripts/main_guards.gd")
const INPUT_ROUTER_SCRIPT := preload("res://scripts/main_input_router.gd")
const SIGNAL_WIRING_SCRIPT := preload("res://scripts/main_signal_wiring.gd")
const READY_SCRIPT := preload("res://scripts/main_ready.gd")
const SETTINGS_FLOW_SCRIPT := preload("res://scripts/main_settings_flow.gd")
const PIECE_INFO_BUILDER := preload("res://scripts/ui/piece_info_builder.gd")
const RIPPLE_SCRIPT := preload("res://scripts/ink_ripple.gd")
const ATTACK_ARROW_SCRIPT := preload("res://scripts/ui/attack_arrow_layer.gd")
const ATTACK_GESTURE_SCRIPT := preload("res://scripts/match/attack_gesture.gd")
const SKILL_TARGET_GESTURE_SCRIPT := preload("res://scripts/match/skill_target_gesture.gd")
const CLOUD_TARGET_GESTURE_SCRIPT := preload("res://scripts/match/cloud_target_gesture.gd")
const WALL_TARGET_GESTURE_SCRIPT := preload("res://scripts/match/wall_target_gesture.gd")
const CloudRulesScript := preload("res://core/rules/cloud_rules.gd")
const EconomyRulesScript := preload("res://core/rules/economy_rules.gd")
const ShopRulesScript := preload("res://core/rules/shop_rules.gd")
const DeploymentRulesScript := preload("res://core/rules/deployment_rules.gd")
const BenchMoveRulesScript := preload("res://core/rules/bench_move_rules.gd")
const SellRulesScript := preload("res://core/rules/sell_rules.gd")
const MergeRulesScript := preload("res://core/rules/merge_rules.gd")
const ChestRulesScript := preload("res://core/rules/chest_rules.gd")
const StarRulesScript := preload("res://core/rules/star_rules.gd")
const AttackRulesScript := preload("res://core/rules/attack_rules.gd")
const AbilityRulesScript := preload("res://core/rules/ability_rules.gd")
const ShopStyleScript := preload("res://scripts/shop/shop_style.gd")
const ShopLayoutScript := preload("res://scripts/shop/shop_layout.gd")
const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const ActionGateRulesScript := preload("res://core/rules/action_gate_rules.gd")
const GEAR_ICON_SCRIPT := preload("res://scripts/ui/gear_icon_button.gd")
const TURN_HUD_SCRIPT := preload("res://scripts/match/turn_hud.gd")
const SANDBOX_WAREHOUSE_SCRIPT := preload("res://scripts/sandbox/sandbox_warehouse.gd")
const LOBBY_SCENE := "res://scenes/lobby/Lobby.tscn"

## 结算层至少等这么久，保证最后一击/阵亡动画能播完。
const RESULT_HOLD := 0.30
const RESULT_NO_ATTACK_DELAY := 0.50

const INK := Color("#242b24")
const INK_SOFT := Color("#3f493f")
const GOLD := Color("#b8975d")
const SEAL_RED := Color("#a64230")

var _background: ColorRect
var _board: Control
var _left_group: Control
var _right_group: Control
var _shop: Control
var _bench: Control
var _gold_purse: Control
var _sell_shovel: Control
var _drag_layer: Control
var _merge_prompt: Control
var _merge_animation: Control
var _bench_swap_animation: Control
var _pending_bench_swap: Dictionary = {}
var _chest_animation: Control
var _chest_reward: Control
var _pending_chest_choice: Dictionary = {}
var _chest_prompt_index := -1
var _chest_overlay_dismissed := false
var _chest_pending_key := ""
var _chest_display_key := ""
var _chest_hud_blocking := false
var _chest_online_open_pending := false
var _chest_flight_active := false
var _result_view: Control
var _skill_menu: Control
## 宝器栏：右键已装备宝器的本方棋子时在左侧弹出（左侧放不下时叠在技能栏上/下）。
var _treasure_menu: Control
## 单机沙盒「沙盒调整」面板（右键沙盒任意棋盘棋子 / 英雄；与技能栏 / 宝器栏同一块上下文）。
var _sandbox_stat_menu: Control
var _skill_side := ""
## 右键上下文打开时的行动方：沙盒调整面板允许挂非当前方，换手时据此关闭。
var _skill_active_side := ""
## 当前技能栏的主人：hero / piece；piece 时用 unit_id（猴哥筋斗云）。
var _skill_actor_kind := ""
var _skill_unit_id := ""
var _piece_info: Control
## 技能选目标时的压暗/目标高亮/呼吸提示层。
var _targeting_focus: Control
## 当前悬停来源：{kind: "board"|"bench"|"shop", unit_id / index}；{} 表示没有。
## 棋子介绍框接线（悬停来源 → 组装 → 落点）。
var _piece_info_wiring = null
## 筋斗云选格接线。
var _cloud_wiring = null
## 技能瞄准接线。
var _skill_targeting = null
## 技能条目组装与技能栏交互。
var _skill_entries = null
## 宝器栏条目组装（读 ConfigDB 宝器数据 + 单位宝器槽）。
var _treasure_entries = null
var _skill_menu_wiring = null
## 宝箱浮层接线与奖励飞行。
var _chest_wiring = null
var _chest_flight = null
## 出售铲子拖拽接线。
var _sell_wiring = null
## 棋子拖拽放置接线。
var _drag_wiring = null
## 拖拽落点判定与提交。
var _drop_wiring = null
## 结算层弹出/重赛流程。
var _result_flow = null
## 联机入口与样式切换。
var _online_session = null
var _style_control = null
## 商店按钮与购买提交。
var _shop_actions = null
## 备战席操作提交。
var _bench_actions = null
## 主界面布局。
var _layout_wiring = null
## 节点构建与装饰。
var _build_wiring = null
var _ornaments = null
## 单机沙盒仓库接线。
var _sandbox_wiring = null
## 单机沙盒「沙盒调整」面板接线（调整走 LocalTurnFlow → 核心 SandboxStatRules）。
var _sandbox_adjust = null
## 战斗表现事件接线。
var _combat_visuals = null
## 保护罩（画地为牢）表现控制器：护罩挂接/刻度珠/收拢淡出/拦截与免疫反馈。
var _shield_visuals = null
## 法天象地表现控制器：整块法相/切换动画/绿格描边/攻击范围高亮（按宝器有效射程，无宝器 40 / 持定海神针 72），按公开状态与事件回放。
var _fatian_visuals = null
## 身外化身表现控制器：召唤/移动/攻击/消散按公开事件回放，seq 幂等。
var _shenwai_visuals = null
## 安检墙表现控制器：公开 wall_events 全量累积切片回放（生成/受击/摧毁）+ 输入锁。
var _wall_presentation = null
## 安检墙悬停介绍栏节点与悬停接线。
var _wall_info_tip: Control
var _wall_info_wiring = null
## 地面宝器悬停介绍栏节点与悬停接线。
var _ground_treasure_info_tip: Control
var _ground_treasure_info_wiring = null
## 状态同步。
var _state_sync = null
## 操作守卫与界面杂项。
var _guards = null
## 原始输入路由。
var _input_router = null
## 状态信号接线。
var _signal_wiring = null
## 设置开关与离开对局。
var _settings_flow = null
var _attack_arrow: Control
var _attack_gesture: Node
var _skill_target_gesture: Control
var _cloud_target_gesture: Control
## 安检选点手势（空格落点 + 1×3/1×2/1×1 预览）。
var _wall_target_gesture: Control
var _toast: Label
var _toast_tween: Tween
var _drag_source := ""
var _drag_slot := -1
var _drag_piece_id := ""
var _drag_star := 1
var _drag_piece: Dictionary = {}
var _sandbox_mode := false
var _warehouse: Control
var _warehouse_tab: Button
var _economy: Dictionary = {}
var _shop_pool: Dictionary = {}
var _hint_group: Control
var _hint: Label
var _gear_button: Button

var _side_names: Control

var _kai_font: SystemFont

const REFERENCE_BOARD_SIZE := 783.0

# Board display variants.  The order mirrors board.gd's Style enum.
const BOARD_STYLES := [
	{"label": "墨 框", "width": 0.640, "height": 0.940},
	{"label": "素 面", "width": 0.720, "height": 0.960},
	{"label": "敦 煌", "width": 0.655, "height": 0.940},
	{"label": "墨 莲", "width": 0.700, "height": 0.950},
	{"label": "厚 涂", "width": 0.655, "height": 0.940},
	{"label": "净 涂", "width": 0.760, "height": 0.985},
]

# 进入游戏默认使用「净涂」(SPLASH_CLEAN)。
var _style_index := 5
var _style_tween: Tween
var _scale_tween: Tween
var _entrance_tween: Tween

## ESC 设置浮层（组件见 scripts/ui/settings_overlay.gd）。
var _settings = null

var _net = null
var _online := false
var _local_turn_flow = null
var _online_turn_flow = null
var _online_status: Control
var _online_leaving := false
var _peer_left_pending := false

# 表现与结算的跨模块状态（原声明在结算流程中，拆分后集中到这里）。
var _pending_merge_events: Array = []
var _merge_animation_scheduled := false
var _rematch_in_progress := false
var _result_pending := false
var _result_wait_token := 0
var _result_tween: Tween
var _last_attack_duration := 0.0


func _ready() -> void:
	READY_SCRIPT.ready(self)


func _input(event: InputEvent) -> void:
	_input_router.on_input(event)


func _unhandled_input(event: InputEvent) -> void:
	_input_router.on_unhandled_input(event)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and _input_router != null:
		_input_router.on_focus_out()


func _build_fonts() -> void:
	_kai_font = SystemFont.new()
	_kai_font.font_names = PackedStringArray(["KaiTi", "STKaiti", "楷体", "Microsoft YaHei UI", "Microsoft YaHei", "SimSun"])
	_kai_font.font_weight = 500
	_kai_font.allow_system_fallback = true


func _build_settings() -> void:
	_settings = SETTINGS_OVERLAY_SCRIPT.new()
	add_child(_settings)
	_settings.setup(_kai_font, BOARD_STYLES, INK, GOLD, SEAL_RED)
	_settings.style_selected.connect(_set_board_style)
	_settings.lobby_requested.connect(_return_to_lobby)
	_settings.quit_requested.connect(_settings_flow.on_quit_pressed)
	_settings.closed.connect(_sync_sell_shovel)
	_settings.update_style_buttons(_style_index)


func _make_chinese_label(text_value: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text_value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", _kai_font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color(0.92, 0.87, 0.73, 0.16))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	return label


func _layout() -> void:
	_layout_wiring.layout()


func _toggle_settings() -> void:
	_settings_flow.toggle()


func _open_settings() -> void:
	_settings_flow.open()


func _return_to_lobby() -> void:
	_settings_flow.return_to_lobby()


# Local turn flow

func _sync_result_view() -> void:
	_result_flow.sync_result_view()


func _cancel_result_wait() -> void:
	_result_flow.cancel_result_wait()


func _cancel_attack_gesture() -> void:
	_combat_visuals.cancel_attack()


# 技能瞄准：选定技能后按住左键拉箭，松开在合法目标上释放

func _skill_targeting_active() -> bool:
	return _skill_targeting.is_active()


func _cancel_skill_targeting() -> void:
	_skill_targeting.cancel()


## 进入技能瞄准：英雄技能 / 火眼金睛共用；没有目标时不进入。
func _begin_skill_targeting(caster_id: String, skill_id: String, carry_press := false) -> bool:
	return _skill_targeting.begin(caster_id, skill_id, carry_press)


func _setup_cloud_target_gesture() -> void:
	_skill_targeting.setup_cloud_target_gesture()


# 技能菜单（右键英雄 / 带技能的普通棋子 + 其所在格）

## 技能栏是临时上下文面板：只有「面板内部」的点击属于它。
## 左键外部：关闭后让原操作继续；右键外部：关闭并吃掉这次右键。
## 右键技能主人格：没开时打开；开着时同一主人关闭，另一主人切换。
func _handle_skill_input(event: InputEvent) -> void:
	_skill_menu_wiring.handle_input(event)


func _close_skill_menu(animate := true) -> void:
	_skill_menu_wiring.close_menu(animate)


func _dismiss_skill_menu(animate := true) -> bool:
	return _skill_menu_wiring.dismiss_menu(animate)


func _sync_skill_menu() -> void:
	_skill_menu_wiring.sync_menu()


func _sync_skill_targeting() -> void:
	_skill_menu_wiring.sync_targeting()


func _skill_ui() -> float:
	return _skill_entries.skill_ui()


## 技能栏跟随窗口/样式重排时，取当前技能主的全局矩形。
func _skill_actor_global_rect(unit) -> Rect2:
	return _skill_entries.actor_global_rect(unit)


func _cloud_targeting_active() -> bool:
	return _cloud_wiring.is_active()


func _cancel_cloud_targeting() -> void:
	_cloud_wiring.cancel()


func _begin_cloud_targeting(caster_id: String, ability_id: String) -> bool:
	return _cloud_wiring.begin(caster_id, ability_id)


func _sync_cloud_targeting() -> void:
	_cloud_wiring.sync()


func _cloud_error_text(code: String) -> String:
	return _cloud_wiring.error_text(code)


func _huoyan_error_text(code: String) -> String:
	return _skill_targeting.huoyan_error_text(code)


func _qishier_error_text(code: String) -> String:
	return _skill_targeting.qishier_error_text(code)


## 一次把金币、商店、备战席、棋盘单位同步到当前权威状态。
func _sync_all() -> void:
	_state_sync.sync_all()


## 小雪（迷途/误打）：net 的 online_turn_snapshot 在 apply 后、emit 前调用；dodge 由 sync_all 兜底。
func check_xiaoxue_before_events(state) -> void:
	if _combat_visuals != null and _combat_visuals.has_method("check_xiaoxue_events"):
		_combat_visuals.check_xiaoxue_events(state)


func _display_side() -> String:
	return _state_sync.display_side()


func _sync_gold() -> void:
	_state_sync.sync_gold()


func _current_match_state():
	return _state_sync.current_match_state()


func _sync_shop_from_state() -> void:
	_state_sync.sync_shop_from_state()


func _faction_color(piece: Dictionary) -> Color:
	return _state_sync.faction_color(piece)


func _sync_bench_from_state() -> void:
	_state_sync.sync_bench_from_state()


## 三处宣纸悬停介绍栏统一立即收起（左键按下 / 失焦时 centrally 调用）。
## 只清来源并隐藏被动提示层，不自动重弹；须产生新的 mouse_entered 才弹。
func _hide_all_hover_hints() -> void:
	_hide_piece_info(true)
	_hide_wall_info(true)
	_hide_ground_treasure_info(true)


func _hide_piece_info(immediate := false) -> void:
	if _piece_info_wiring != null:
		_piece_info_wiring.hide_info(immediate)


func _refresh_piece_info() -> void:
	_piece_info_wiring.refresh()


## 安检墙悬停介绍栏：收起（immediate=true 立即）/ 状态变化后刷新。
func _hide_wall_info(immediate := false) -> void:
	if _wall_info_wiring != null:
		_wall_info_wiring.hide_info(immediate)


func _refresh_wall_info() -> void:
	if _wall_info_wiring != null:
		_wall_info_wiring.refresh()


## 地面宝器悬停介绍栏：收起（immediate=true 立即）/ 状态变化后刷新。
func _hide_ground_treasure_info(immediate := false) -> void:
	if _ground_treasure_info_wiring != null:
		_ground_treasure_info_wiring.hide_info(immediate)


func _refresh_ground_treasure_info() -> void:
	if _ground_treasure_info_wiring != null:
		_ground_treasure_info_wiring.refresh()


func _sync_hero_stars() -> void:
	_state_sync.sync_hero_stars()


## 棋盘视角的「己方」：单机/热座固定 player（不翻转），联机固定 local_side；另一侧为敌方红框。
func _board_view_side() -> String:
	if _online and _net != null:
		return str(_net.local_side)
	return "player"


func _sync_chest_overlay() -> void:
	_chest_wiring.sync_overlay()


func _show_chest_required_hint() -> void:
	_chest_wiring.show_required_hint()


func _start_chest_reward_flight(info: Dictionary, result: Dictionary) -> void:
	_chest_flight.start(info, result)


func _piece_display_name(piece: Dictionary, fallback_id: String) -> String:
	var key := str(piece.get("name_key", ""))
	if key != "":
		var translated := tr(key)
		if translated != "" and translated != key:
			return translated
	return fallback_id


func _can_place_now() -> bool:
	return _guards.can_place_now()


func _can_sell_now() -> bool:
	return _guards.can_sell_now()


func _chest_overlay_is_showing() -> bool:
	return _guards.chest_overlay_is_showing()


func _current_hud():
	return _guards.current_hud()


func _sell_shovel_blocked() -> bool:
	return _guards.sell_shovel_blocked()


func _sync_sell_shovel() -> void:
	_guards.sync_sell_shovel()


func _begin_piece_drag(
	source: String,
	index: int,
	piece_id: String,
	piece: Dictionary,
	star := 1,
	hp := -1,
	atk := -1,
	keywords: Dictionary = {},
	jingang := false
) -> void:
	_drag_wiring.begin_piece_drag(
		source, index, piece_id, piece, star, hp, atk, keywords, jingang
	)


func _piece_token_size() -> float:
	return _guards.piece_token_size()


func _clear_board_selection() -> void:
	_guards.clear_board_selection()


func _error_text(code: String) -> String:
	return _guards.error_text(code)


func _show_toast(text: String, color := Color(0.96, 0.91, 0.78, 0.98)) -> void:
	_guards.show_toast(text, color)


func _show_toast_at(
	text: String, anchor: Vector2, color := Color(0.96, 0.91, 0.78, 0.98)
) -> void:
	_guards.show_toast_at(text, anchor, color)


# Online session

func is_online_match() -> bool:
	return _online_session.is_online_match()


func _apply_side_names(enemy_name: String, local_name: String) -> void:
	_online_session.apply_side_names(enemy_name, local_name)


func _set_board_style(index: int, animate := true) -> void:
	_style_control.set_board_style(index, animate)


func _set_label_size(label: Label, base_size: float, ui: float) -> void:
	label.add_theme_font_size_override("font_size", maxi(1, int(round(base_size * ui))))


func _finish_entrance() -> void:
	_style_control.finish_entrance()


## 加载页在墨迹盖满后触发入场（由 MatchLoadingOverlay 回调；复位到入场起始态再播放）。
func play_loading_entrance() -> void:
	if _style_control == null:
		return
	if not is_instance_valid(_board) or not is_instance_valid(_left_group) \
		or not is_instance_valid(_right_group) or not is_instance_valid(_hint_group):
		return
	_style_control.restart_entrance()
