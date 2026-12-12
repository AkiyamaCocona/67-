extends Control

const BACKGROUND_SHADER := preload("res://shaders/ink_background.gdshader")
const BOARD_SCRIPT := preload("res://scripts/board.gd")
const SETTINGS_PAPER_SHADER := preload("res://shaders/settings_paper.gdshader")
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
const PIECE_INFO_SCRIPT := preload("res://scripts/ui/piece_info_panel.gd")
const PIECE_INFO_BUILDER := preload("res://scripts/ui/piece_info_builder.gd")
const RIPPLE_SCRIPT := preload("res://scripts/ink_ripple.gd")
const ATTACK_ARROW_SCRIPT := preload("res://scripts/ui/attack_arrow_layer.gd")
const ATTACK_GESTURE_SCRIPT := preload("res://scripts/match/attack_gesture.gd")
const SKILL_TARGET_GESTURE_SCRIPT := preload("res://scripts/match/skill_target_gesture.gd")
const CLOUD_TARGET_GESTURE_SCRIPT := preload("res://scripts/match/cloud_target_gesture.gd")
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
var _skill_side := ""
## 当前技能栏的主人：hero / piece；piece 时用 unit_id（猴哥筋斗云）。
var _skill_actor_kind := ""
var _skill_unit_id := ""
var _piece_info: Control
## 当前悬停来源：{kind: "board"|"bench"|"shop", unit_id / index}；{} 表示没有。
var _info_source: Dictionary = {}
var _attack_arrow: Control
var _attack_gesture: Node
var _skill_target_gesture: Control
var _cloud_target_gesture: Control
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

var _title_char_a: Label
var _title_char_b: Label
var _subtitle: Label
var _poem: Label
var _side_names: Control
var _seal_panel: Panel
var _seal_label: Label
var _title_rule: ColorRect
var _title_rule_dot: Panel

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

var _style_items: Array = []
# 进入游戏默认使用「净涂」(SPLASH_CLEAN)。
var _style_index := 5
var _style_tween: Tween
var _scale_tween: Tween
var _entrance_tween: Tween

# ESC settings overlay (classical ink-wash dialog), built procedurally
# over a rice-paper + ink-wash shader ground.
var _settings_layer: Control
var _settings_dim: ColorRect
var _settings_panel: Panel
var _settings_paper: ColorRect
var _settings_inner: Panel
var _settings_title: Label
var _settings_subtitle: Label
var _settings_rule: ColorRect
var _settings_rule_dot: Panel
var _settings_seal: Panel
var _settings_seal_label: Label
var _settings_section: Label
var _settings_footer: Label
var _settings_lobby_button: Button
var _settings_quit_button: Button
var _settings_open := false
var _settings_tween: Tween

var _net = null
var _online := false
var _local_turn_flow = null
var _online_turn_flow = null
var _online_status: Control
var _online_leaving := false
var _peer_left_pending := false


func _ready() -> void:
	TranslationServer.set_locale("zh_CN")
	_net = get_node_or_null("/root/NetSession")
	_sandbox_mode = _net != null and _net.is_sandbox()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# 根节点不拦截空白区域的点击，让棋盘能通过 _unhandled_input 取消选择。
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_fonts()
	_build_background()
	_build_board()
	_build_attack_layer()
	_board.set_style(_style_index)
	_build_left_ornament()
	_build_right_ornament()
	_build_shop()
	_build_bench()
	_build_piece_info()
	_build_gold_purse()
	_build_sell_shovel()
	_build_drag_layer()
	_build_merge_prompt()
	_build_merge_animation()
	_build_bench_swap_animation()
	_build_chest_animation()
	_build_chest_reward()
	_build_skill_menu()
	_build_toast()
	_build_hint()
	_build_settings()
	_build_result_view()

	if _net != null and _net.is_online() and bool(_net.match_running):
		_setup_online()
	else:
		_build_local_turn_flow()
		# 单机/热座没有真正的对手名；竖排名用通用的「对手 / 棋手」占位。
		_apply_side_names("对手", "棋手")
	_build_sandbox_warehouse()

	resized.connect(_layout)
	_layout()
	_play_entrance()


## 宝箱关闭候选后：放行 hover，但拦截所有左右键点击（「打开」按钮除外）。
## 没有宝箱挡板时，鼠标交给技能栏规则：
## 左键外部 = 关闭技能栏但原操作继续；右键外部 = 关闭并吃掉右键。
func _input(event: InputEvent) -> void:
	if _settings_open:
		return
	if is_instance_valid(_chest_reward) and _chest_reward.is_showing() \
		and _chest_reward.mode() == "reopen":
		if not (event is InputEventMouseButton):
			return
		var button := event as InputEventMouseButton
		if not button.pressed:
			return
		if button.button_index != MOUSE_BUTTON_LEFT \
			and button.button_index != MOUSE_BUTTON_RIGHT:
			return
		if _chest_reward.reopen_button_global_rect().has_point(button.position):
			return
		# 左键设置齿轮：允许直接打开设置面板（与 ESC 相同），其他位置仍拦截。
		if button.button_index == MOUSE_BUTTON_LEFT \
			and is_instance_valid(_gear_button) \
			and _gear_button.is_visible_in_tree() \
			and _gear_button.get_global_rect().has_point(button.position):
			return
		_show_chest_required_hint()
		get_viewport().set_input_as_handled()
		return
	if _skill_targeting_active() or _cloud_targeting_active():
		return
	_handle_skill_input(event)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			# 技能瞄准优先：ESC 先取消选目标；筋斗云选格同理。
			if _cloud_targeting_active():
				_cancel_cloud_targeting()
				get_viewport().set_input_as_handled()
				return
			if _skill_targeting_active():
				_cancel_skill_targeting()
				get_viewport().set_input_as_handled()
				return
			# 方案 C：技能栏开着时，ESC 只关技能栏；再按一次才开设置。
			if _dismiss_skill_menu():
				get_viewport().set_input_as_handled()
				return
			if is_instance_valid(_warehouse) and _warehouse.is_open():
				_close_warehouse()
				get_viewport().set_input_as_handled()
				return
			_toggle_settings()
			get_viewport().set_input_as_handled()
			return
		if _settings_open:
			return
		if event.keycode == KEY_F10:
			_dismiss_skill_menu(false)
			_return_to_lobby()
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_F11:
			_dismiss_skill_menu()
			var mode := DisplayServer.window_get_mode()
			if mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			else:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_B:
			_dismiss_skill_menu()
			_set_board_style(_style_index + 1)
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_G and _sandbox_mode:
			_dismiss_skill_menu()
			_toggle_warehouse()
			get_viewport().set_input_as_handled()


func _build_fonts() -> void:
	_kai_font = SystemFont.new()
	_kai_font.font_names = PackedStringArray(["KaiTi", "STKaiti", "楷体", "Microsoft YaHei UI", "Microsoft YaHei", "SimSun"])
	_kai_font.font_weight = 500
	_kai_font.allow_system_fallback = true


func _build_background() -> void:
	_background = ColorRect.new()
	_background.name = "InkPaperBackground"
	_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var material := ShaderMaterial.new()
	material.shader = BACKGROUND_SHADER
	_background.material = material
	add_child(_background)


func _build_board() -> void:
	_board = BOARD_SCRIPT.new()
	_board.name = "JadeBoard"
	_board.modulate = Color(1, 1, 1, 0)
	add_child(_board)


func _build_left_ornament() -> void:
	_left_group = Control.new()
	_left_group.name = "Calligraphy"
	_left_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_left_group.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_left_group.modulate = Color(1, 1, 1, 0)
	add_child(_left_group)

	_title_char_a = _make_chinese_label("玉", 66, INK)
	_title_char_a.position = Vector2(0, 0)
	_title_char_a.size = Vector2(86, 82)
	_left_group.add_child(_title_char_a)

	_title_char_b = _make_chinese_label("弈", 66, INK)
	_title_char_b.position = Vector2(0, 65)
	_title_char_b.size = Vector2(86, 82)
	_left_group.add_child(_title_char_b)

	_title_rule = ColorRect.new()
	_title_rule.position = Vector2(6, 151)
	_title_rule.size = Vector2(132, 1)
	_title_rule.color = Color(GOLD.r, GOLD.g, GOLD.b, 0.46)
	_title_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_left_group.add_child(_title_rule)

	_title_rule_dot = Panel.new()
	_title_rule_dot.position = Vector2(139, 147)
	_title_rule_dot.size = Vector2(8, 8)
	_title_rule_dot.rotation = PI * 0.25
	_title_rule_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dot_style := StyleBoxFlat.new()
	dot_style.bg_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.75)
	dot_style.corner_radius_top_left = 1
	dot_style.corner_radius_top_right = 1
	dot_style.corner_radius_bottom_left = 1
	dot_style.corner_radius_bottom_right = 1
	_title_rule_dot.add_theme_stylebox_override("panel", dot_style)
	_left_group.add_child(_title_rule_dot)

	_subtitle = _make_chinese_label("墨 玉 棋 局", 18, INK_SOFT)
	_subtitle.position = Vector2(4, 163)
	_subtitle.size = Vector2(220, 28)
	_left_group.add_child(_subtitle)

	_seal_panel = Panel.new()
	_seal_panel.position = Vector2(4, 207)
	_seal_panel.size = Vector2(43, 43)
	_seal_panel.pivot_offset = _seal_panel.size * 0.5
	_seal_panel.rotation = -0.045
	_seal_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var seal_style := StyleBoxFlat.new()
	seal_style.bg_color = SEAL_RED
	seal_style.border_color = Color(0.480, 0.160, 0.110, 0.85)
	seal_style.border_width_left = 1
	seal_style.border_width_top = 1
	seal_style.border_width_right = 1
	seal_style.border_width_bottom = 1
	seal_style.corner_radius_top_left = 2
	seal_style.corner_radius_top_right = 2
	seal_style.corner_radius_bottom_left = 2
	seal_style.corner_radius_bottom_right = 2
	_seal_panel.add_theme_stylebox_override("panel", seal_style)
	_left_group.add_child(_seal_panel)

	_seal_label = _make_chinese_label("弈", 25, Color(0.955, 0.890, 0.770))
	_seal_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_seal_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_seal_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_seal_panel.add_child(_seal_label)

	_poem = _make_chinese_label("一\n局\n山\n河", 17, Color(INK.r, INK.g, INK.b, 0.54))
	_poem.position = Vector2(74, 207)
	_poem.size = Vector2(28, 150)
	_poem.add_theme_constant_override("line_spacing", 7)
	_left_group.add_child(_poem)

	_update_theme_text()


func _build_right_ornament() -> void:
	_right_group = Control.new()
	_right_group.name = "SideNamesGroup"
	_right_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_right_group.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_right_group.modulate = Color(1, 1, 1, 0)
	_right_group.z_index = 1600
	add_child(_right_group)

	_side_names = SIDE_NAMES_SCRIPT.new()
	_side_names.name = "SideNames"
	_side_names.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_side_names.setup(_kai_font)
	_right_group.add_child(_side_names)


func _build_shop() -> void:
	_shop = SHOP_VIEW_SCRIPT.new()
	_shop.name = "Shop"
	add_child(_shop)
	_configure_shop()
	_shop.upgrade_requested.connect(_on_shop_upgrade_requested)
	_shop.refresh_requested.connect(_on_shop_refresh_requested)
	_shop.lock_toggled.connect(_on_shop_lock_toggled)
	_shop.slot_drag_started.connect(_on_shop_drag_started)


func _build_bench() -> void:
	_bench = BENCH_VIEW_SCRIPT.new()
	_bench.name = "Bench"
	add_child(_bench)
	_bench.drag_started.connect(_on_bench_drag_started)
	_bench.locked_slot_pressed.connect(_on_bench_locked_pressed)
	_bench.chest_pressed.connect(_on_chest_pressed)
	_bench.chest_left_pressed.connect(_on_chest_left_pressed)
	_bench.chest_drag_started.connect(_on_bench_chest_drag_started)
	_bench.chest_spawned.connect(_on_chest_spawned)


## 棋子介绍框：悬停棋盘/备战席/商店里的棋子时弹出的被动提示层。
## 只读状态，永远不拦截鼠标；联机不需要新命令或快照字段。
func _build_piece_info() -> void:
	_piece_info = PIECE_INFO_SCRIPT.new()
	_piece_info.name = "PieceInfo"
	add_child(_piece_info)
	_piece_info.setup(_kai_font)
	if is_instance_valid(_board):
		_board.unit_hovered.connect(_on_piece_hovered)
		_board.unit_hover_ended.connect(_on_piece_hover_ended)
		_board.unit_press_started.connect(func(_unit_id: String) -> void: _hide_piece_info())
	if is_instance_valid(_bench):
		_bench.slot_hovered.connect(_on_bench_slot_hovered)
		_bench.slot_unhovered.connect(_on_bench_slot_unhovered)
	if is_instance_valid(_shop):
		_shop.slot_hovered.connect(_on_shop_slot_hovered)
		_shop.slot_unhovered.connect(_on_shop_slot_unhovered)


## 金币牌：商店右下 / 备战席右上，显示本地玩家的当前金币与本回合上限。
func _build_gold_purse() -> void:
	_gold_purse = GOLD_PURSE_SCRIPT.new()
	_gold_purse.name = "GoldPurse"
	add_child(_gold_purse)


## 出售铲子：平时在金币牌左侧空档；拖动时由 SellShovelView 跟随鼠标。
func _build_sell_shovel() -> void:
	_sell_shovel = SELL_SHOVEL_SCRIPT.new()
	_sell_shovel.name = "SellShovel"
	add_child(_sell_shovel)
	_sell_shovel.drag_started.connect(_on_sell_drag_started)
	_sell_shovel.drag_moved.connect(_on_sell_drag_moved)
	_sell_shovel.dropped.connect(_on_sell_dropped)
	_sell_shovel.cancelled.connect(_on_sell_drag_cancelled)


## 攻击瞄准层：在棋盘/单位之上、商店/备战席之下，只画箭头和准星。
func _build_attack_layer() -> void:
	_attack_arrow = ATTACK_ARROW_SCRIPT.new()
	_attack_arrow.name = "AttackArrowLayer"
	add_child(_attack_arrow)


## 拖拽层放在商店/备战席之上、设置层之下。
func _build_drag_layer() -> void:
	_drag_layer = DRAG_LAYER_SCRIPT.new()
	_drag_layer.name = "PieceDragLayer"
	add_child(_drag_layer)
	_drag_layer.moved.connect(_on_drag_moved)
	_drag_layer.dropped.connect(_on_drag_dropped)
	_drag_layer.cancelled.connect(_on_drag_cancelled)


## 三合一待放置提示：盖住棋盘，只允许点己方两行空格。
func _build_merge_prompt() -> void:
	_merge_prompt = MERGE_PROMPT_SCRIPT.new()
	_merge_prompt.name = "MergePlacePrompt"
	add_child(_merge_prompt)
	_merge_prompt.cell_chosen.connect(_on_merge_cell_chosen)
	_merge_prompt.set_visible_prompt(false)


## 三合动画层：在状态同步后播放，纯表现，不拦截输入。
func _build_merge_animation() -> void:
	_merge_animation = MERGE_ANIMATION_SCRIPT.new()
	_merge_animation.name = "MergeAnimation"
	add_child(_merge_animation)


## 备战席交换动画层：两枚占用物交错飞行；播放期间短暂拦截鼠标。
func _build_bench_swap_animation() -> void:
	_bench_swap_animation = BENCH_SWAP_ANIMATION_SCRIPT.new()
	_bench_swap_animation.name = "BenchSwapAnimation"
	add_child(_bench_swap_animation)


## 宝箱表现层：备战席原地生成 + 选中奖励飞向宝箱格。
func _build_chest_animation() -> void:
	_chest_animation = CHEST_ANIMATION_SCRIPT.new()
	_chest_animation.name = "ChestAnimation"
	add_child(_chest_animation)


## 宝箱浮层：打开按钮 / 1–3 张候选 / 关闭观察。
func _build_chest_reward() -> void:
	_chest_reward = CHEST_REWARD_SCRIPT.new()
	_chest_reward.name = "ChestReward"
	add_child(_chest_reward)
	_chest_reward.setup(_kai_font)
	_chest_reward.open_pressed.connect(_on_chest_open_pressed)
	_chest_reward.choice_pressed.connect(_on_chest_choice_pressed)
	_chest_reward.close_pressed.connect(_on_chest_close_pressed)
	_chest_reward.reopen_pressed.connect(_on_chest_reopen_pressed)
	_chest_reward.visible = false


## 英雄技能菜单：右键英雄/其所在格 → 右侧技能按钮；右键其他区域关闭。
## 纯视图，不读写对局状态；打开条件、金币与释放流程由 main 判断。
func _build_skill_menu() -> void:
	_skill_menu = HERO_SKILL_MENU_SCRIPT.new()
	_skill_menu.name = "HeroSkillMenu"
	add_child(_skill_menu)
	_skill_menu.setup(_kai_font)
	_skill_menu.skill_chosen.connect(_on_skill_chosen)
	_skill_menu.skill_held.connect(_on_skill_held)


## 对局结算层：胜负/平局 + 再来一局 + 返回大厅。
func _build_result_view() -> void:
	_result_view = RESULT_VIEW_SCRIPT.new()
	_result_view.name = "MatchResult"
	add_child(_result_view)
	_result_view.rematch_pressed.connect(_on_result_rematch_pressed)
	_result_view.return_pressed.connect(_on_result_return_pressed)


## 轻提示：金币不足 / 此处不可放置。
func _build_toast() -> void:
	_toast = _make_chinese_label("", 15, Color(0.96, 0.91, 0.78, 0.98))
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_toast.add_theme_color_override("font_shadow_color", Color(0.02, 0.03, 0.02, 0.90))
	_toast.add_theme_constant_override("shadow_offset_x", 1)
	_toast.add_theme_constant_override("shadow_offset_y", 2)
	_toast.z_index = 3800
	_toast.modulate.a = 0.0
	add_child(_toast)


## 商店费用/星级来自 data；升级扣费由 ShopRules 在行动方状态上执行。
func _configure_shop() -> void:
	var config = get_node_or_null("/root/ConfigDB")
	if config == null or not is_instance_valid(_shop):
		return

	var match_data: Dictionary = config.get_match()
	var pool: Dictionary = config.get_shop_pool(str(match_data.get("shop_pool_id", "standard_pool")))
	var economy: Dictionary = config.get_economy(str(match_data.get("economy_id", "test_economy")))
	_shop_pool = pool
	_economy = economy
	_shop.set_refresh_cost(int(pool.get("refresh_cost", 0)))
	_shop.set_lock_enabled(bool(pool.get("lock_enabled", false)))

	# 开局 1 星；拿到对局状态后由 _sync_shop_from_state() 覆盖。
	_shop.set_level(1)
	_shop.set_upgrade_cost(ShopRulesScript.base_upgrade_cost(pool, 1), false)


## 备战席贴在商店下方，两行格子垂直对齐主棋盘最下面两行。
## 若对齐后离商店过近则下移少量（“尽量对齐”），窄窗口再整体等比缩小兜底。
func _layout_bench(screen: Vector2, board_size: float, shop_rect: Rect2, ui: float) -> void:
	if not is_instance_valid(_bench):
		return
	var bench_metrics: Dictionary = BENCH_VIEW_SCRIPT.metrics_for(board_size, _style_index)
	var bench_size: Vector2 = bench_metrics["size"]
	var bench_pad: float = bench_metrics["pad"]
	var board_metrics: Dictionary = BOARD_SCRIPT.tile_metrics(_style_index, board_size)
	var align_row := 6  # 8×8 棋盘的倒数第二行；行 6/7 即底部两行。
	var row_top: float = _board.position.y \
		+ float(board_metrics["pad"]) \
		+ float(board_metrics["cell"]) * float(align_row) \
		+ float(board_metrics["gap"]) * 0.5
	var min_gap := clampf(8.0 * ui, 6.0, 16.0)
	var origin := Vector2(
		shop_rect.position.x,
		maxf(
			row_top - bench_pad - float(board_metrics["gap"]) * 0.5,
			shop_rect.end.y + min_gap
		)
	)
	_bench.layout_for(origin, board_size, _style_index)

	var margin := clampf(20.0 * ui, 14.0, 46.0)
	var avail := Vector2(
		maxf(1.0, screen.x - margin - origin.x),
		maxf(1.0, screen.y - margin - origin.y)
	)
	var fit := minf(1.0, minf(avail.x / bench_size.x, avail.y / bench_size.y))
	_bench.scale = Vector2(fit, fit)
	_bench.pivot_offset = Vector2.ZERO

	var bench_rect := Rect2(origin, bench_size * fit)
	var gold_rect := Rect2()
	if is_instance_valid(_gold_purse):
		gold_rect = GOLD_PURSE_LAYOUT.rect_for(shop_rect, bench_rect, screen, ui)
		_gold_purse.visible = gold_rect.size.x > 0.0 and gold_rect.size.y > 0.0
		if _gold_purse.visible:
			_gold_purse.layout_for(gold_rect)
	_layout_sell_shovel(shop_rect, bench_rect, gold_rect, screen, ui)


func _layout_sell_shovel(
	shop_rect: Rect2,
	bench_rect: Rect2,
	gold_rect: Rect2,
	screen: Vector2,
	ui: float
) -> void:
	if not is_instance_valid(_sell_shovel):
		return
	var rect := SELL_SHOVEL_LAYOUT.rect_for(gold_rect, shop_rect, bench_rect, screen, ui)
	_sell_shovel.set_idle_rect(rect)
	_sell_shovel.set_overlay_hidden(_sell_shovel_blocked())


func _build_hint() -> void:
	_hint_group = Control.new()
	_hint_group.name = "SettingsHint"
	_hint_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_group.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hint_group.modulate = Color(1, 1, 1, 0)
	add_child(_hint_group)

	_hint = _make_chinese_label(
		"G 仓 库 · E S C 设 置" if _sandbox_mode else "E S C   设 置",
		12,
		Color(INK.r, INK.g, INK.b, 0.46)
	)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hint_group.add_child(_hint)

	_gear_button = GEAR_ICON_SCRIPT.new()
	_gear_button.name = "SettingsGear"
	_gear_button.tooltip_text = "设置（ESC）"
	_gear_button.pressed.connect(_open_settings)
	_hint_group.add_child(_gear_button)


func _build_settings() -> void:
	_settings_layer = Control.new()
	_settings_layer.name = "SettingsOverlay"
	_settings_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_settings_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	_settings_layer.visible = false
	_settings_layer.z_index = 4000
	add_child(_settings_layer)

	_settings_dim = ColorRect.new()
	_settings_dim.name = "InkDim"
	_settings_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_settings_dim.color = Color(0.040, 0.050, 0.040, 0.0)
	_settings_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_settings_dim.gui_input.connect(_on_settings_dim_input)
	_settings_layer.add_child(_settings_dim)

	_settings_panel = Panel.new()
	_settings_panel.name = "SettingsPanel"
	_settings_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color("#f3ecd7")
	panel_style.border_color = Color(0.286, 0.247, 0.176, 0.95)
	panel_style.border_width_left = 1
	panel_style.border_width_top = 1
	panel_style.border_width_right = 1
	panel_style.border_width_bottom = 1
	panel_style.corner_radius_top_left = 3
	panel_style.corner_radius_top_right = 3
	panel_style.corner_radius_bottom_left = 3
	panel_style.corner_radius_bottom_right = 3
	panel_style.shadow_color = Color(0.020, 0.030, 0.020, 0.42)
	panel_style.shadow_size = 26
	panel_style.shadow_offset = Vector2(0, 12)
	_settings_panel.add_theme_stylebox_override("panel", panel_style)
	_settings_layer.add_child(_settings_panel)

	# Rice-paper + ink-wash ground, drawn behind the gold frame and content.
	_settings_paper = ColorRect.new()
	_settings_paper.name = "InkWashPaper"
	_settings_paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var paper_material := ShaderMaterial.new()
	paper_material.shader = SETTINGS_PAPER_SHADER
	paper_material.set_shader_parameter("paper_color", Color("#f3ecd7"))
	paper_material.set_shader_parameter("paper_shadow", Color("#e0d4b8"))
	paper_material.set_shader_parameter("ink_color", Color("#2a2f28"))
	paper_material.set_shader_parameter("wash_strength", 0.85)
	_settings_paper.material = paper_material
	_settings_panel.add_child(_settings_paper)

	_settings_inner = Panel.new()
	_settings_inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var inner_style := StyleBoxFlat.new()
	inner_style.bg_color = Color(0, 0, 0, 0)
	inner_style.border_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.52)
	inner_style.border_width_left = 1
	inner_style.border_width_top = 1
	inner_style.border_width_right = 1
	inner_style.border_width_bottom = 1
	inner_style.corner_radius_top_left = 1
	inner_style.corner_radius_top_right = 1
	inner_style.corner_radius_bottom_left = 1
	inner_style.corner_radius_bottom_right = 1
	_settings_inner.add_theme_stylebox_override("panel", inner_style)
	_settings_panel.add_child(_settings_inner)

	_settings_title = _make_chinese_label("设  置", 34, INK)
	_settings_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_settings_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_settings_panel.add_child(_settings_title)

	_settings_subtitle = _make_chinese_label("棋 局 设 置", 13, Color(INK.r, INK.g, INK.b, 0.55))
	_settings_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_settings_subtitle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_settings_panel.add_child(_settings_subtitle)

	_settings_rule = ColorRect.new()
	_settings_rule.color = Color(GOLD.r, GOLD.g, GOLD.b, 0.50)
	_settings_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_settings_panel.add_child(_settings_rule)

	_settings_rule_dot = Panel.new()
	_settings_rule_dot.rotation = PI * 0.25
	_settings_rule_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dot_style := StyleBoxFlat.new()
	dot_style.bg_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.72)
	dot_style.corner_radius_top_left = 1
	dot_style.corner_radius_top_right = 1
	dot_style.corner_radius_bottom_left = 1
	dot_style.corner_radius_bottom_right = 1
	_settings_rule_dot.add_theme_stylebox_override("panel", dot_style)
	_settings_panel.add_child(_settings_rule_dot)

	_settings_seal = Panel.new()
	_settings_seal.rotation = -0.05
	_settings_seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var seal_style := StyleBoxFlat.new()
	seal_style.bg_color = SEAL_RED
	seal_style.border_color = Color(0.480, 0.160, 0.110, 0.85)
	seal_style.border_width_left = 1
	seal_style.border_width_top = 1
	seal_style.border_width_right = 1
	seal_style.border_width_bottom = 1
	seal_style.corner_radius_top_left = 2
	seal_style.corner_radius_top_right = 2
	seal_style.corner_radius_bottom_left = 2
	seal_style.corner_radius_bottom_right = 2
	_settings_seal.add_theme_stylebox_override("panel", seal_style)
	_settings_panel.add_child(_settings_seal)

	_settings_seal_label = _make_chinese_label("弈", 25, Color(0.955, 0.890, 0.770))
	_settings_seal_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_settings_seal_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_settings_seal_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_settings_seal.add_child(_settings_seal_label)

	_settings_section = _make_chinese_label("盘 面 样 式", 13, Color(0.420, 0.310, 0.180, 0.95))
	_settings_section.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_settings_panel.add_child(_settings_section)

	var empty := StyleBoxEmpty.new()
	var hover_box := StyleBoxFlat.new()
	hover_box.bg_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.10)
	hover_box.corner_radius_top_left = 2
	hover_box.corner_radius_top_right = 2
	hover_box.corner_radius_bottom_left = 2
	hover_box.corner_radius_bottom_right = 2
	var pressed_box := StyleBoxFlat.new()
	pressed_box.bg_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.16)
	pressed_box.corner_radius_top_left = 2
	pressed_box.corner_radius_top_right = 2
	pressed_box.corner_radius_bottom_left = 2
	pressed_box.corner_radius_bottom_right = 2
	for i in BOARD_STYLES.size():
		var button := Button.new()
		button.name = "Style%d" % i
		button.text = String(BOARD_STYLES[i]["label"])
		button.flat = true
		button.focus_mode = Control.FOCUS_NONE
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.add_theme_font_override("font", _kai_font)
		button.add_theme_stylebox_override("normal", empty)
		button.add_theme_stylebox_override("hover", hover_box)
		button.add_theme_stylebox_override("pressed", pressed_box)
		button.add_theme_stylebox_override("focus", empty)
		button.add_theme_stylebox_override("disabled", empty)
		button.pressed.connect(_set_board_style.bind(i))
		_settings_panel.add_child(button)

		var underline := ColorRect.new()
		underline.color = Color(GOLD.r, GOLD.g, GOLD.b, 0.90)
		underline.mouse_filter = Control.MOUSE_FILTER_IGNORE
		underline.visible = false
		_settings_panel.add_child(underline)

		_style_items.append([button, underline])

	_settings_footer = _make_chinese_label("E S C   关 闭      ·      点 击 样 式 实 时 切 换", 11,
		Color(INK.r, INK.g, INK.b, 0.45))
	_settings_footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_settings_footer.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_settings_panel.add_child(_settings_footer)

	var quit_hover := StyleBoxFlat.new()
	quit_hover.bg_color = Color(SEAL_RED.r, SEAL_RED.g, SEAL_RED.b, 0.10)
	quit_hover.corner_radius_top_left = 2
	quit_hover.corner_radius_top_right = 2
	quit_hover.corner_radius_bottom_left = 2
	quit_hover.corner_radius_bottom_right = 2
	var quit_pressed := StyleBoxFlat.new()
	quit_pressed.bg_color = Color(SEAL_RED.r, SEAL_RED.g, SEAL_RED.b, 0.18)
	quit_pressed.corner_radius_top_left = 2
	quit_pressed.corner_radius_top_right = 2
	quit_pressed.corner_radius_bottom_left = 2
	quit_pressed.corner_radius_bottom_right = 2
	_settings_quit_button = Button.new()
	_settings_quit_button.name = "QuitButton"
	_settings_quit_button.text = "退 出 游 戏"
	_settings_quit_button.flat = true
	_settings_quit_button.focus_mode = Control.FOCUS_NONE
	_settings_quit_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_settings_quit_button.add_theme_font_override("font", _kai_font)
	_settings_quit_button.add_theme_color_override("font_color", Color(SEAL_RED.r, SEAL_RED.g, SEAL_RED.b, 0.88))
	_settings_quit_button.add_theme_color_override("font_hover_color", SEAL_RED)
	_settings_quit_button.add_theme_color_override("font_pressed_color", SEAL_RED)
	_settings_quit_button.add_theme_stylebox_override("normal", empty)
	_settings_quit_button.add_theme_stylebox_override("hover", quit_hover)
	_settings_quit_button.add_theme_stylebox_override("pressed", quit_pressed)
	_settings_quit_button.add_theme_stylebox_override("focus", empty)
	_settings_quit_button.add_theme_stylebox_override("disabled", empty)
	_settings_quit_button.pressed.connect(_on_quit_pressed)
	_settings_panel.add_child(_settings_quit_button)

	var lobby_hover := StyleBoxFlat.new()
	lobby_hover.bg_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.10)
	lobby_hover.corner_radius_top_left = 2
	lobby_hover.corner_radius_top_right = 2
	lobby_hover.corner_radius_bottom_left = 2
	lobby_hover.corner_radius_bottom_right = 2
	var lobby_pressed := StyleBoxFlat.new()
	lobby_pressed.bg_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.17)
	lobby_pressed.corner_radius_top_left = 2
	lobby_pressed.corner_radius_top_right = 2
	lobby_pressed.corner_radius_bottom_left = 2
	lobby_pressed.corner_radius_bottom_right = 2
	_settings_lobby_button = Button.new()
	_settings_lobby_button.name = "ReturnToLobbyButton"
	_settings_lobby_button.text = "返 回 大 厅   F 1 0"
	_settings_lobby_button.flat = true
	_settings_lobby_button.focus_mode = Control.FOCUS_NONE
	_settings_lobby_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_settings_lobby_button.add_theme_font_override("font", _kai_font)
	_settings_lobby_button.add_theme_color_override("font_color", Color(INK.r, INK.g, INK.b, 0.72))
	_settings_lobby_button.add_theme_color_override("font_hover_color", GOLD.darkened(0.18))
	_settings_lobby_button.add_theme_color_override("font_pressed_color", INK)
	_settings_lobby_button.add_theme_stylebox_override("normal", empty)
	_settings_lobby_button.add_theme_stylebox_override("hover", lobby_hover)
	_settings_lobby_button.add_theme_stylebox_override("pressed", lobby_pressed)
	_settings_lobby_button.add_theme_stylebox_override("focus", empty)
	_settings_lobby_button.add_theme_stylebox_override("disabled", empty)
	_settings_lobby_button.pressed.connect(_return_to_lobby)
	_settings_panel.add_child(_settings_lobby_button)

	_update_style_buttons()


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
	if not is_instance_valid(_board):
		return
	var s := size
	if s.x < 2.0 or s.y < 2.0:
		return

	# The board is height-led and hugs the left edge of the screen; the
	# calligraphy column moves to its right, and the small seal mark is pinned
	# to the far right.  The bare variant has no border band, so it can claim
	# more of the canvas.
	var style_cfg: Dictionary = BOARD_STYLES[_style_index]
	var board_size := clampf(
		minf(s.x * float(style_cfg["width"]), s.y * float(style_cfg["height"])),
		360.0,
		4000.0
	)
	# Left gap matches the top/bottom gaps so the board sits flush in the
	# corner instead of floating with a wider margin on the left.
	var board_y := (s.y - board_size) * 0.5 - s.y * 0.002
	var board_x := maxf(board_y, 0.0)
	_board.size = Vector2(board_size, board_size)
	_board.position = Vector2(board_x, board_y)
	_board.pivot_offset = _board.size * 0.5

	# Scale the peripheral art direction together with the board.  This keeps
	# the composition identical at 900p, 1080p, 1440p and 4K instead of making
	# the calligraphy look smaller as the display grows.
	var ui := clampf(board_size / REFERENCE_BOARD_SIZE, 0.72, 2.8)

	_title_char_a.position = Vector2(0, 0) * ui
	_title_char_a.size = Vector2(86, 82) * ui
	_set_label_size(_title_char_a, 66, ui)

	_title_char_b.position = Vector2(0, 65) * ui
	_title_char_b.size = Vector2(86, 82) * ui
	_set_label_size(_title_char_b, 66, ui)

	_title_rule.position = Vector2(6, 151) * ui
	_title_rule.size = Vector2(132 * ui, maxf(1.0, ui))
	_title_rule_dot.position = Vector2(139, 147) * ui
	_title_rule_dot.size = Vector2(8, 8) * ui

	_subtitle.position = Vector2(4, 163) * ui
	_subtitle.size = Vector2(220, 28) * ui
	_set_label_size(_subtitle, 18, ui)

	_seal_panel.position = Vector2(4, 207) * ui
	_seal_panel.size = Vector2(43, 43) * ui
	_seal_panel.pivot_offset = _seal_panel.size * 0.5
	_set_label_size(_seal_label, 25, ui)

	_poem.position = Vector2(74, 207) * ui
	_poem.size = Vector2(28, 150) * ui
	_set_label_size(_poem, 17, ui)
	_poem.add_theme_constant_override("line_spacing", maxi(1, int(round(7.0 * ui))))

	# 商店放在棋盘右侧、书法左侧；书法块整体移到最右侧。
	var board_right := board_x + board_size
	var free_space := s.x - board_right
	var shop_gap := clampf(free_space * 0.08, 24.0, 90.0)
	var shop_x := board_right + shop_gap
	var shop_rect: Rect2 = ShopLayoutScript.metrics_for(s, shop_x)["panel"]
	if is_instance_valid(_shop):
		_shop.layout_for(s, shop_x)
		shop_rect = _shop.panel_rect()
		_layout_bench(s, board_size, shop_rect, ui)
		if is_instance_valid(_warehouse):
			_warehouse.layout_for(shop_rect, ui)
		if is_instance_valid(_warehouse_tab):
			var tab_size := 30.0 * ui
			_warehouse_tab.position = Vector2(
				shop_rect.position.x - tab_size * 0.5,
				shop_rect.position.y + 150.0 * ui
			)
			_warehouse_tab.size = Vector2(tab_size, tab_size)
			_warehouse_tab.add_theme_font_size_override(
				"font_size", maxi(12, int(round(15.0 * ui)))
			)

	var calligraphy_x := shop_rect.end.x + maxf(18.0 * ui, 16.0)
	var calligraphy_w := s.x - 28.0 * ui - calligraphy_x
	_left_group.visible = calligraphy_w > 120.0 * ui
	if _left_group.visible:
		# 商店面板向上延伸到接近画面顶部；书法块仍停在原来的顶线，
		# 避免「玉弈」标题顶到右上角的「结束回合」按钮。
		_left_group.position = Vector2(
			calligraphy_x,
			68.0 * ShopLayoutScript.ui_for(s)
		)

	# 双方竖排名字：敌人贴棋盘上边，己方放在棋盘底部两行内。
	var narrow_gap := shop_rect.position.x - board_right
	_right_group.visible = narrow_gap > 34.0 * ui
	if _right_group.visible:
		var grid: Dictionary = BOARD_SCRIPT.tile_metrics(_style_index, board_size)
		var bottom_band_top := float(grid["pad"]) \
			+ float(grid["cell"]) * 6.0 \
			+ float(grid["gap"]) * 0.5
		_right_group.position = Vector2(board_right + 8.0 * ui, board_y)
		_side_names.layout_for(
			Vector2(maxf(1.0, narrow_gap - 12.0 * ui), board_size),
			ui,
			bottom_band_top
		)

	# 「ESC 设置 + 齿轮」放在「结束回合」按钮下方，和 HUD 共用同一套缩放。
	var hud_metrics: Dictionary = TURN_HUD_SCRIPT.metrics_for(s)
	var hud_ui: float = hud_metrics["ui"]
	var hint_row: Rect2 = hud_metrics["hint_row"]
	var gear_size := 18.0 * hud_ui
	var gear_gap := 8.0 * hud_ui
	_hint.position = hint_row.position
	_hint.size = Vector2(maxf(1.0, hint_row.size.x - gear_size - gear_gap), hint_row.size.y)
	_set_label_size(_hint, 12, hud_ui)
	_gear_button.position = Vector2(
		hint_row.position.x + hint_row.size.x - gear_size,
		hint_row.position.y + (hint_row.size.y - gear_size) * 0.5
	)
	_gear_button.size = Vector2(gear_size, gear_size)
	_gear_button.queue_redraw()

	if is_instance_valid(_local_turn_flow):
		_local_turn_flow.layout_for(s)

	if is_instance_valid(_online_turn_flow):
		_online_turn_flow.layout_for(s)

	if is_instance_valid(_online_status):
		_online_status.layout_for(s)

	if is_instance_valid(_result_view):
		_result_view.layout_for(s)

	if is_instance_valid(_skill_menu) and _skill_menu.is_showing():
		var state = _current_match_state()
		var actor = state.find_unit(_skill_unit_id) if state != null else null
		_skill_menu.reposition(_skill_actor_global_rect(actor), s, ui)

	if is_instance_valid(_chest_reward):
		_chest_reward.layout_for(s, ui)

	if not _info_source.is_empty():
		_refresh_piece_info()

	_layout_settings()


func _layout_settings() -> void:
	if not is_instance_valid(_settings_panel):
		return
	var s := size
	if s.x < 2.0 or s.y < 2.0:
		return

	var ui := clampf(minf(s.x / 1600.0, s.y / 1000.0), 0.62, 2.2)
	var panel_w := clampf(470.0 * ui, 320.0, maxf(320.0, s.x - 36.0))
	var panel_h := clampf(600.0 * ui, 380.0, maxf(380.0, s.y - 36.0))
	_settings_panel.size = Vector2(panel_w, panel_h)
	_settings_panel.position = (s - _settings_panel.size) * 0.5
	_settings_panel.pivot_offset = _settings_panel.size * 0.5

	var paper_inset := maxf(1.0, 1.0 * ui)
	_settings_paper.position = Vector2(paper_inset, paper_inset)
	_settings_paper.size = _settings_panel.size - Vector2(paper_inset * 2.0, paper_inset * 2.0)

	var margin := 34.0 * ui
	var inner_pad := 11.0 * ui
	_settings_inner.position = Vector2(inner_pad, inner_pad)
	_settings_inner.size = _settings_panel.size - Vector2(inner_pad * 2.0, inner_pad * 2.0)

	var title_h := 44.0 * ui
	var sub_h := 22.0 * ui
	var y := 28.0 * ui

	_settings_title.position = Vector2(0.0, y)
	_settings_title.size = Vector2(panel_w, title_h)
	_set_label_size(_settings_title, 34, ui)

	y += title_h - 2.0 * ui
	_settings_subtitle.position = Vector2(0.0, y)
	_settings_subtitle.size = Vector2(panel_w, sub_h)
	_set_label_size(_settings_subtitle, 13, ui)

	y += sub_h + 12.0 * ui
	var rule_w := panel_w * 0.34
	_settings_rule.position = Vector2((panel_w - rule_w) * 0.5, y)
	_settings_rule.size = Vector2(rule_w, maxf(1.0, 1.1 * ui))
	_settings_rule_dot.position = Vector2((panel_w + rule_w) * 0.5 + 5.0 * ui, y - 3.0 * ui)
	_settings_rule_dot.size = Vector2(7.0, 7.0) * ui

	var seal_size := 44.0 * ui
	_settings_seal.size = Vector2(seal_size, seal_size)
	_settings_seal.pivot_offset = _settings_seal.size * 0.5
	_settings_seal.position = Vector2(panel_w - margin - seal_size + 8.0 * ui, 26.0 * ui)
	_set_label_size(_settings_seal_label, 25, ui)

	y += 26.0 * ui
	_settings_section.position = Vector2(margin, y)
	_settings_section.size = Vector2(panel_w - margin * 2.0, 22.0 * ui)
	_set_label_size(_settings_section, 13, ui)

	y += 22.0 * ui + 8.0 * ui
	var row_h := 40.0 * ui
	var row_gap := 5.0 * ui
	var row_x := margin
	var row_w := panel_w - margin * 2.0
	for i in _style_items.size():
		var button: Button = _style_items[i][0]
		var underline: ColorRect = _style_items[i][1]
		var top := y + i * (row_h + row_gap)
		button.position = Vector2(row_x, top)
		button.size = Vector2(row_w, row_h)
		button.add_theme_font_size_override("font_size", maxi(1, int(round(18.0 * ui))))
		var line_h := maxf(1.0, 1.4 * ui)
		underline.position = Vector2(row_x + row_w * 0.30, top + row_h - line_h - 2.0 * ui)
		underline.size = Vector2(row_w * 0.40, line_h)

	var footer_h := 20.0 * ui
	_settings_footer.position = Vector2(0.0, panel_h - margin - footer_h + 2.0 * ui)
	_settings_footer.size = Vector2(panel_w, footer_h)
	_set_label_size(_settings_footer, 11, ui)

	var quit_h := 34.0 * ui
	var quit_w := minf(row_w, 220.0 * ui)
	_settings_quit_button.position = Vector2((panel_w - quit_w) * 0.5, _settings_footer.position.y - quit_h - 10.0 * ui)
	_settings_quit_button.size = Vector2(quit_w, quit_h)
	_settings_quit_button.add_theme_font_size_override("font_size", maxi(1, int(round(15.0 * ui))))

	_settings_lobby_button.position = Vector2((panel_w - quit_w) * 0.5, _settings_quit_button.position.y - quit_h - 8.0 * ui)
	_settings_lobby_button.size = Vector2(quit_w, quit_h)
	_settings_lobby_button.add_theme_font_size_override("font_size", maxi(1, int(round(15.0 * ui))))


func _toggle_settings() -> void:
	if _settings_open:
		_close_settings()
	else:
		_open_settings()


func _open_settings() -> void:
	if _settings_open:
		return
	_hide_piece_info()
	_cancel_skill_targeting()
	_cancel_attack_gesture()
	_close_skill_menu(false)
	_settings_open = true
	_sync_sell_shovel()
	_finish_entrance()
	_layout_settings()
	_settings_layer.visible = true
	_settings_dim.color = Color(0.040, 0.050, 0.040, 0.0)
	_settings_panel.modulate = Color(1, 1, 1, 0)
	_settings_panel.scale = Vector2(0.965, 0.965)
	_settings_panel.pivot_offset = _settings_panel.size * 0.5

	if is_instance_valid(_settings_tween) and _settings_tween.is_valid():
		_settings_tween.kill()
	_settings_tween = create_tween()
	_settings_tween.tween_property(_settings_panel, "modulate:a", 1.0, 0.20) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_settings_tween.parallel().tween_property(_settings_dim, "color:a", 0.46, 0.22) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_settings_tween.parallel().tween_property(_settings_panel, "scale", Vector2.ONE, 0.30) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _close_settings() -> void:
	if not _settings_open:
		return
	_settings_open = false
	_sync_sell_shovel()
	if is_instance_valid(_settings_tween) and _settings_tween.is_valid():
		_settings_tween.kill()
	_settings_tween = create_tween()
	_settings_tween.tween_property(_settings_panel, "modulate:a", 0.0, 0.16) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_settings_tween.parallel().tween_property(_settings_dim, "color:a", 0.0, 0.18) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_settings_tween.parallel().tween_property(_settings_panel, "scale", Vector2(0.97, 0.97), 0.20) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_settings_tween.tween_callback(_hide_settings)


func _hide_settings() -> void:
	_settings_layer.visible = false


func _on_settings_dim_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_close_settings()


func _on_quit_pressed() -> void:
	_finish_entrance()
	get_tree().quit()


func _return_to_lobby() -> void:
	_cancel_attack_gesture()
	_cancel_result_wait()
	_last_attack_duration = 0.0
	_rematch_in_progress = false
	if is_instance_valid(_result_view):
		_result_view.hide_result()
	_finish_entrance()
	if _online:
		_leave_online_to_lobby()
		return
	get_tree().change_scene_to_file(LOBBY_SCENE)


# ---------------------------------------------------------------------------
# Local turn flow
# ---------------------------------------------------------------------------

func _build_local_turn_flow() -> void:
	_local_turn_flow = LOCAL_TURN_FLOW_SCRIPT.new()
	_local_turn_flow.name = "LocalTurnFlow"
	add_child(_local_turn_flow)
	if not _local_turn_flow.setup(_board, _sandbox_mode):
		push_warning("[main] local turn flow setup failed; board stays display-only")
	_wire_state_updates()


# ---------------------------------------------------------------------------
# 单机沙盒仓库
# ---------------------------------------------------------------------------

## 沙盒仓库浮层 + 左侧「仓」页签；只在单机沙盒模式创建。
func _build_sandbox_warehouse() -> void:
	if not _sandbox_mode:
		return
	var state = _current_match_state()
	var config = get_node_or_null("/root/ConfigDB")
	if state == null or config == null:
		return

	_warehouse = SANDBOX_WAREHOUSE_SCRIPT.new()
	_warehouse.name = "SandboxWarehouse"
	add_child(_warehouse)
	_warehouse.setup(_kai_font, config.pieces, state.star_scaling, _display_side())
	_warehouse.drag_piece_requested.connect(_on_warehouse_drag_requested)
	_warehouse.clear_requested.connect(_on_warehouse_clear_requested)
	_warehouse.closed.connect(_on_warehouse_closed)

	_warehouse_tab = Button.new()
	_warehouse_tab.name = "WarehouseTab"
	_warehouse_tab.text = "仓"
	_warehouse_tab.focus_mode = Control.FOCUS_NONE
	_warehouse_tab.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_warehouse_tab.tooltip_text = "棋子仓库（G）"
	_warehouse_tab.z_index = 1610
	_warehouse_tab.add_theme_font_override("font", _kai_font)
	_warehouse_tab.add_theme_color_override("font_color", INK)
	_warehouse_tab.add_theme_color_override("font_hover_color", SEAL_RED)
	_apply_warehouse_tab_style()
	_warehouse_tab.pressed.connect(_toggle_warehouse)
	add_child(_warehouse_tab)


func _apply_warehouse_tab_style() -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.96, 0.93, 0.84, 0.97)
	normal.border_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.72)
	normal.border_width_left = 1
	normal.border_width_top = 1
	normal.border_width_right = 1
	normal.border_width_bottom = 1
	normal.corner_radius_top_left = 2
	normal.corner_radius_top_right = 2
	normal.corner_radius_bottom_left = 2
	normal.corner_radius_bottom_right = 2
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(1.0, 0.97, 0.88, 1.0)
	hover.border_color = Color(SEAL_RED.r, SEAL_RED.g, SEAL_RED.b, 0.86)
	_warehouse_tab.add_theme_stylebox_override("normal", normal)
	_warehouse_tab.add_theme_stylebox_override("hover", hover)
	_warehouse_tab.add_theme_stylebox_override("pressed", hover)
	_warehouse_tab.add_theme_stylebox_override("focus", StyleBoxEmpty.new())


func _toggle_warehouse() -> void:
	if not is_instance_valid(_warehouse):
		return
	if _warehouse.is_open():
		_warehouse.close_panel()
	else:
		_warehouse.open_panel()
	_update_warehouse_tab()


func _close_warehouse() -> void:
	if is_instance_valid(_warehouse) and _warehouse.is_open():
		_warehouse.close_panel()


func _on_warehouse_closed() -> void:
	_update_warehouse_tab()


func _update_warehouse_tab() -> void:
	if not is_instance_valid(_warehouse_tab) or not is_instance_valid(_warehouse):
		return
	_warehouse_tab.text = "收" if _warehouse.is_open() else "仓"


func _on_warehouse_drag_requested(piece_id: String, star: int) -> void:
	if not _can_place_now():
		return
	var state = _current_match_state()
	if state == null:
		return
	var config = get_node_or_null("/root/ConfigDB")
	var piece: Dictionary = config.get_piece(piece_id) if config != null else {}
	if piece.is_empty():
		return
	_hide_piece_info()
	_cancel_attack_gesture()
	_clear_board_selection()
	var stats := StarRulesScript.stats_for(piece, star, state.star_scaling)
	_begin_piece_drag(
		"sandbox", -1, piece_id, piece, star,
		int(stats.get("hp", 0)), int(stats.get("atk", 0))
	)


func _on_warehouse_clear_requested() -> void:
	if not is_instance_valid(_local_turn_flow) or not _sandbox_mode:
		return
	var result: Dictionary = _local_turn_flow.sandbox_clear()
	if not bool(result.get("ok", false)):
		_show_toast(_sandbox_error_text(str(result.get("error_code", ""))))
		return
	_sync_all()
	_show_toast("已 清 空 · 移 除 %d 枚" % int(result.get("removed", 0)))


func _sandbox_spawn(piece_id: String, star: int, cell: Vector2i) -> void:
	if not _sandbox_mode or not is_instance_valid(_local_turn_flow):
		return
	var side := "player"
	var immediate := false
	if is_instance_valid(_warehouse):
		side = _warehouse.selected_side()
		immediate = _warehouse.immediate_action()
	var result: Dictionary = _local_turn_flow.sandbox_spawn(
		side, cell, piece_id, star, immediate
	)
	if not bool(result.get("ok", false)):
		_show_toast(_sandbox_error_text(str(result.get("error_code", ""))))
		return
	_sync_all()
	var config = get_node_or_null("/root/ConfigDB")
	var piece: Dictionary = config.get_piece(piece_id) if config != null else {}
	_show_toast("已 生 成 · %s · %d 星" % [_piece_display_name(piece, piece_id), star])


func _sandbox_error_text(code: String) -> String:
	match code:
		"ERR_NOT_SANDBOX":
			return "只 在 沙 盒 模 式 可 用"
		"ERR_PHASE":
			return "现 在 不 是 行 动 窗 口"
		"ERR_PENDING_MERGE":
			return "请 先 放 置 合 成 棋 子"
		"ERR_PENDING_CHEST":
			return "请 先 选 择 宝 箱 奖 励"
		"ERR_OCCUPIED":
			return "此 处 已 有 棋 子"
		"ERR_INVALID_CELL":
			return "请 放 在 棋 盘 内"
		"ERR_HERO_NOT_EDITABLE":
			return "英 雄 不 可 编 辑"
		_:
			return "此 时 不 能 操 作"


# ---------------------------------------------------------------------------
# Gold purse (current gold / this turn's cap)
# ---------------------------------------------------------------------------

## 金币牌/商店只读视图：本地/热座显示当前行动方，联机显示 local_side。
## 客机不执行经济/商店规则，金币、星级与折扣来自房主快照（均为公开信息）。
func _wire_state_updates() -> void:
	if is_instance_valid(_local_turn_flow) and _local_turn_flow.director != null:
		var local_director = _local_turn_flow.director
		local_director.turn_started.connect(_on_state_turn_started)
		local_director.match_ended.connect(_on_state_match_ended)
		local_director.unit_attacked.connect(_on_unit_attacked)
		local_director.unit_skill_used.connect(_on_unit_skill_used)
		local_director.units_merged.connect(_on_merge_events)
		local_director.cloud_used.connect(_on_cloud_used)
	if is_instance_valid(_online_turn_flow) and _online_turn_flow.director != null:
		var online_director = _online_turn_flow.director
		online_director.turn_started.connect(_on_state_turn_started)
		online_director.match_ended.connect(_on_state_match_ended)
		online_director.unit_attacked.connect(_on_unit_attacked)
		online_director.unit_skill_used.connect(_on_unit_skill_used)
		online_director.units_merged.connect(_on_merge_events)
		online_director.cloud_used.connect(_on_cloud_used)
		_online_turn_flow.attack_visual_requested.connect(_on_client_attack_visual)
		_online_turn_flow.merge_visual_requested.connect(_on_merge_events)
		_online_turn_flow.skill_visual_requested.connect(_on_client_skill_visual)
		_online_turn_flow.cloud_visual_requested.connect(_on_client_cloud_visual)
		_online_turn_flow.rematch_status_changed.connect(_on_rematch_status_changed)
		_online_turn_flow.rematch_started.connect(_on_rematch_started)
		if _net != null and not bool(_net.is_host()):
			_net.match_snapshot_received.connect(_on_state_snapshot)
	_setup_attack_gesture()
	_setup_skill_target_gesture()
	_sync_all()


func _on_state_turn_started(_side: String, _round: int) -> void:
	_sync_all()


func _on_state_match_ended(_winner: String) -> void:
	_sync_all()


func _on_state_snapshot(_snapshot: Dictionary) -> void:
	var swap_info: Dictionary = _take_pending_bench_swap()
	if not _pending_chest_choice.is_empty():
		var info: Dictionary = _pending_chest_choice
		_pending_chest_choice = {}
		var state = _current_match_state()
		if state != null and not state.is_pending_chest():
			# 房主已确认选择：先播飞行动画，结束后再刷新备战席。
			_start_chest_reward_flight(info, {})
			return
		# 房主拒绝/仍在等待：重新同步，浮层会按 pending_chest 再显示。
	_sync_all()
	if not swap_info.is_empty():
		_start_bench_swap_animation(swap_info)
	if _chest_online_open_pending:
		_chest_online_open_pending = false
		var state = _current_match_state()
		if state != null and not state.is_pending_chest():
			_show_toast("池 中 暂 无 可 选 · 稍 后 再 开")


## 结算层只根据当前 MatchState 显示；新局开始时自动隐藏。
## 对局结束时不立刻弹窗：先等最后一击/英雄阵亡动画，再留一点余韵。
func _sync_result_view() -> void:
	if not is_instance_valid(_result_view):
		return
	var state = _current_match_state()
	var over: bool = state != null and state.is_match_over()
	_set_play_chrome_visible(not over)
	if state == null or not state.is_match_over():
		_cancel_result_wait()
		_last_attack_duration = 0.0
		_rematch_in_progress = false
		_result_view.hide_result()
		return
	if _rematch_in_progress:
		_cancel_result_wait()
		_result_view.hide_result()
		return
	if _result_view.is_showing() or _result_pending:
		return
	var delay := RESULT_NO_ATTACK_DELAY
	if _last_attack_duration > 0.0:
		delay = maxf(delay, _last_attack_duration + RESULT_HOLD)
	_schedule_result(delay)


func _set_play_chrome_visible(value: bool) -> void:
	if is_instance_valid(_hint_group):
		if value and not _hint_group.visible:
			_hint_group.visible = true
			_hint_group.modulate.a = 1.0
		elif not value:
			_hint_group.visible = false
			_hint_group.modulate.a = 0.0
	var hud = null
	if is_instance_valid(_local_turn_flow):
		hud = _local_turn_flow.hud
	elif is_instance_valid(_online_turn_flow):
		hud = _online_turn_flow.hud
	if is_instance_valid(hud):
		hud.visible = value


func _schedule_result(delay: float) -> void:
	_result_pending = true
	_result_wait_token += 1
	var token := _result_wait_token
	if is_instance_valid(_result_tween) and _result_tween.is_valid():
		_result_tween.kill()
	_result_tween = create_tween()
	_result_tween.tween_interval(maxf(0.01, delay))
	_result_tween.tween_callback(func() -> void: _show_result_now(token))


func _show_result_now(token: int) -> void:
	if token != _result_wait_token:
		return
	_result_pending = false
	var state = _current_match_state()
	if state == null or not state.is_match_over():
		return
	if _result_view.is_showing():
		return
	_result_view.show_result(_result_data(state))


func _cancel_result_wait() -> void:
	_result_wait_token += 1
	_result_pending = false
	if is_instance_valid(_result_tween) and _result_tween.is_valid():
		_result_tween.kill()


func _result_data(state) -> Dictionary:
	var local_side := "player"
	if _online and _net != null:
		local_side = str(_net.local_side)
	return {
		"winner": str(state.winner),
		"online": _online,
		"local_side": local_side,
		"round": int(state.round),
		"max_rounds": int(state.max_rounds),
	}


func _on_result_rematch_pressed() -> void:
	var state = _current_match_state()
	if state == null or not state.is_match_over():
		return
	_cancel_attack_gesture()
	if is_instance_valid(_drag_layer):
		_drag_layer.cancel()
	_pending_merge_events.clear()
	if _online:
		if is_instance_valid(_online_turn_flow) \
			and not _online_turn_flow.request_rematch():
			_result_view.set_rematch_status({"error": "无法提交重赛请求"})
		return
	if is_instance_valid(_local_turn_flow) and _local_turn_flow.restart():
		if is_instance_valid(_board):
			_board.clear_stat_gain_cache()
		_sync_all()
	else:
		_result_view.set_rematch_status({"error": "重赛失败"})


func _on_result_return_pressed() -> void:
	_return_to_lobby()


func _on_rematch_status_changed(status: Dictionary) -> void:
	if is_instance_valid(_result_view):
		_result_view.set_rematch_status(status)


func _on_rematch_started() -> void:
	_rematch_in_progress = true
	_cancel_result_wait()
	_last_attack_duration = 0.0
	if is_instance_valid(_result_view):
		_result_view.hide_result()
	if is_instance_valid(_board):
		_board.clear_stat_gain_cache()
	_sync_all()


var _pending_merge_events: Array = []
var _merge_animation_scheduled := false
var _rematch_in_progress := false
var _result_pending := false
var _result_tween: Tween
var _result_wait_token := 0
var _last_attack_duration := 0.0


## 本地/房主：Director 在状态改完后发事件；客机：快照里 merge_seq 增加后发事件。
## 延后到下一帧，让 _sync_all 先把源棋子视图移除、目标视图加好再播动画。
func _on_merge_events(events: Array) -> void:
	if events.is_empty():
		return
	_pending_merge_events.append_array(events.duplicate(true))
	if _merge_animation_scheduled:
		return
	_merge_animation_scheduled = true
	call_deferred("_flush_merge_animations")


func _flush_merge_animations() -> void:
	_merge_animation_scheduled = false
	if _pending_merge_events.is_empty() or not is_instance_valid(_merge_animation):
		_pending_merge_events.clear()
		return
	var events: Array = _pending_merge_events
	_pending_merge_events = []
	# 一次操作最多展示最后一合；3★ 的最终形态更重要。
	var event = events.back()
	if typeof(event) != TYPE_DICTIONARY:
		return
	var item := _build_merge_animation_item(event)
	if item.is_empty():
		return
	_merge_animation.play([item])


func _build_merge_animation_item(event: Dictionary) -> Dictionary:
	var piece_id := str(event.get("piece_id", ""))
	var config = get_node_or_null("/root/ConfigDB")
	var piece: Dictionary = config.get_piece(piece_id) if config != null else {}
	if piece.is_empty():
		return {}
	var event_side := str(event.get("side", ""))
	var bench_visible := _merge_bench_visible(event_side)
	var sources: Array = event.get("sources", [])
	var source_positions: Array = []
	var source_stars: Array = []
	for source in sources:
		if typeof(source) != TYPE_DICTIONARY:
			continue
		var kind := str(source.get("kind", ""))
		if kind == "board" and is_instance_valid(_board):
			var cell = source.get("cell", Vector2i(-1, -1))
			if typeof(cell) == TYPE_VECTOR2I and cell != Vector2i(-1, -1):
				source_positions.append(_board.cell_global_rect(cell).get_center())
				source_stars.append(int(source.get("star", 1)))
		elif kind == "bench" and bench_visible and is_instance_valid(_bench):
			var index := int(source.get("index", -1))
			if index >= 0:
				source_positions.append(_bench.slot_global_center(index))
				source_stars.append(int(source.get("star", 1)))

	var kind := str(event.get("kind", ""))
	var target := _merge_animation_center(source_positions)
	var target_view = null
	if kind == "bench" and bench_visible and is_instance_valid(_bench):
		var bench_index := int(event.get("index", -1))
		target = _bench.slot_global_center(bench_index)
		target_view = _bench.piece_view_at(bench_index)
	elif kind == "board" and is_instance_valid(_board):
		var cell = event.get("cell", Vector2i(-1, -1))
		if typeof(cell) == TYPE_VECTOR2I:
			target = _board.cell_global_rect(cell).get_center()
			var state = _current_match_state()
			if state != null and state.board != null:
				target_view = _board.unit_view(state.board.unit_at(cell))

	return {
		"sources": source_positions,
		"source_stars": source_stars,
		"target": target,
		"target_view": target_view,
		"piece": piece,
		"color": _faction_color(piece),
		"token_size": _piece_token_size(),
		"new_star": int(event.get("to_star", 2)),
		"recycled": kind == "recycled",
		"pending": kind == "pending",
	}


## 联机时只显示 local_side 的备战席；对手的备战席合成退化为棋盘中心动画。
func _merge_bench_visible(event_side: String) -> bool:
	if not _online:
		return true
	return event_side == _display_side()


func _merge_animation_center(points: Array) -> Vector2:
	if points.is_empty():
		if is_instance_valid(_board):
			return _board.get_global_rect().get_center()
		return size * 0.5
	var total := Vector2.ZERO
	for point in points:
		total += point
	return total / float(points.size())


## 本地/热座/房主：先播攻击动画，再同步 HP/死亡/可行动状态。
func _on_unit_attacked(
	attacker_id: String,
	target_id: String,
	damage: int,
	_target_hp: int,
	ranged: bool
) -> void:
	_cancel_result_wait()
	if is_instance_valid(_board):
		_last_attack_duration = _board.play_attack(
			attacker_id, target_id, damage, ranged, _target_hp
		)
	_sync_all()


## 客机：快照确认后先播攻击动画，再同步 HP/死亡/可行动状态。
func _on_client_attack_visual(
	attacker_id: String,
	target_id: String,
	damage: int,
	ranged: bool
) -> void:
	_cancel_result_wait()
	var target_hp := -1
	if is_instance_valid(_board):
		var target_view = _board.unit_view(target_id)
		if target_view != null:
			var before_hp = target_view.get("hp")
			if typeof(before_hp) == TYPE_INT or typeof(before_hp) == TYPE_FLOAT:
				target_hp = maxi(0, int(before_hp) - damage)
		_last_attack_duration = _board.play_attack(
			attacker_id, target_id, damage, ranged, target_hp
		)
	_sync_all()


## 本地/房主：先播技能表现，再同步 HP/死亡/可行动状态。
func _on_unit_skill_used(
	caster_id: String,
	ability_id: String,
	target_id: String,
	damage: int,
	target_hp: int,
	target_cell: Vector2i,
	honorable := false,
	damage_bonus_after := 0,
	damage_bonus_delta := 0
) -> void:
	_cancel_result_wait()
	var visual_id := _ability_visual_id(ability_id)
	if is_instance_valid(_board):
		_last_attack_duration = _board.play_skill(
			caster_id, target_id, damage, target_cell,
			visual_id, honorable, damage_bonus_after, damage_bonus_delta, target_hp
		)
	_sync_all()


## 技能 JSON 的 visual.skill → 表现 id；缺省沿用墨锋的水墨残影。
func _ability_visual_id(ability_id: String) -> String:
	var config = get_node_or_null("/root/ConfigDB")
	if config == null:
		return "ink_slash"
	var ability: Dictionary = config.get_ability(ability_id)
	var visual = ability.get("visual", {})
	if typeof(visual) == TYPE_DICTIONARY:
		var skill := str(visual.get("skill", ""))
		if skill != "":
			return skill
	return "ink_slash"


## 客机：快照里的公开技能事件 → 本地播放同一套表现。
func _on_client_skill_visual(events: Array) -> void:
	for event in events:
		if typeof(event) != TYPE_DICTIONARY:
			continue
		_on_unit_skill_used(
			str(event.get("caster_id", "")),
			str(event.get("ability_id", "")),
			str(event.get("target_id", "")),
			int(event.get("damage", 0)),
			int(event.get("target_hp", 0)),
			event.get("target_cell", Vector2i.ZERO),
			bool(event.get("honorable", false)),
			int(event.get("damage_bonus_after", 0)),
			int(event.get("damage_bonus_delta", 0))
		)


## 攻击手势：200ms 长按、箭头瞄准、松手提交都走这里。
func _setup_attack_gesture() -> void:
	if is_instance_valid(_attack_gesture):
		return
	var state = _current_match_state()
	if state == null or not is_instance_valid(_board) or not is_instance_valid(_attack_arrow):
		return
	_attack_gesture = ATTACK_GESTURE_SCRIPT.new()
	_attack_gesture.name = "AttackGesture"
	add_child(_attack_gesture)
	_attack_gesture.setup(
		_board,
		state,
		_attack_arrow,
		Callable(self, "_can_attack_now"),
		Callable(self, "_clear_board_selection")
	)
	_attack_gesture.attack_requested.connect(_on_attack_requested)


func _can_attack_now() -> bool:
	if _settings_open:
		return false
	if _skill_targeting_active():
		return false
	return _can_place_now()


func _on_attack_requested(attacker_id: String, target_id: String) -> void:
	if not _can_attack_now():
		return
	_commit_unit_attack(attacker_id, target_id)


func _commit_unit_attack(attacker_id: String, target_id: String) -> bool:
	if _online:
		if not is_instance_valid(_online_turn_flow):
			return false
		return _online_turn_flow.request_attack_unit(attacker_id, target_id)
	if not is_instance_valid(_local_turn_flow):
		return false
	var result: Dictionary = _local_turn_flow.attack_unit(attacker_id, target_id)
	if not bool(result.get("ok", false)):
		_show_toast(_attack_error_text(str(result.get("error_code", ""))))
		_sync_all()
		return false
	return true


func _attack_error_text(code: String) -> String:
	match code:
		AttackRulesScript.ERR_OUT_OF_RANGE:
			return "目 标 不 在 攻 击 范 围"
		AttackRulesScript.ERR_NOT_YOUR_TURN, AttackRulesScript.ERR_PHASE:
			return "现 在 不 是 你 的 回 合"
		AttackRulesScript.ERR_CANNOT_ACT:
			return "该 棋 子 本 回 合 已 行 动"
		_:
			return "无 法 攻 击"


func _cancel_attack_gesture() -> void:
	if is_instance_valid(_attack_gesture):
		_attack_gesture.cancel()


# ---------------------------------------------------------------------------
# 技能瞄准：选定技能后按住左键拉箭，松开在合法目标上释放
# ---------------------------------------------------------------------------

func _setup_skill_target_gesture() -> void:
	if is_instance_valid(_skill_target_gesture):
		return
	if not is_instance_valid(_board) or not is_instance_valid(_attack_arrow):
		return
	_skill_target_gesture = SKILL_TARGET_GESTURE_SCRIPT.new()
	_skill_target_gesture.name = "SkillTargetGesture"
	add_child(_skill_target_gesture)
	_skill_target_gesture.setup(
		_board,
		_attack_arrow,
		Callable(self, "_current_match_state"),
		Callable(self, "_can_skill_interact")
	)
	_skill_target_gesture.ability_targeted.connect(_on_ability_targeted)
	_setup_cloud_target_gesture()


func _setup_cloud_target_gesture() -> void:
	if is_instance_valid(_cloud_target_gesture):
		return
	if not is_instance_valid(_board):
		return
	_cloud_target_gesture = CLOUD_TARGET_GESTURE_SCRIPT.new()
	_cloud_target_gesture.name = "CloudTargetGesture"
	add_child(_cloud_target_gesture)
	_cloud_target_gesture.setup(
		_board,
		Callable(self, "_current_match_state"),
		Callable(self, "_can_skill_interact")
	)
	_cloud_target_gesture.cloud_targeted.connect(_on_cloud_targeted)


func _can_skill_interact() -> bool:
	return _can_place_now()


func _skill_targeting_active() -> bool:
	return is_instance_valid(_skill_target_gesture) and _skill_target_gesture.is_active()


func _cancel_skill_targeting() -> void:
	if is_instance_valid(_skill_target_gesture):
		_skill_target_gesture.cancel()


## 进入技能瞄准：合法目标先亮红框；没有目标时不进入。
func _begin_skill_targeting(side: String, skill_id: String, carry_press := false) -> bool:
	var state = _current_match_state()
	if state == null:
		return false
	var hero = state.get_hero(side)
	if hero == null or not hero.is_alive():
		return false
	var config = get_node_or_null("/root/ConfigDB")
	if config == null:
		return false
	var ability: Dictionary = config.get_ability(skill_id)
	if ability.is_empty():
		return false
	var targets: Dictionary = AbilityRulesScript.targets(state, hero, ability)
	if targets.is_empty():
		_show_toast("没 有 可 释 放 的 目 标")
		return false
	_setup_skill_target_gesture()
	if not is_instance_valid(_skill_target_gesture):
		return false
	_clear_board_selection()
	_cancel_attack_gesture()
	return _skill_target_gesture.begin(
		hero.battle_unit_id,
		ability,
		targets,
		carry_press,
		get_global_mouse_position()
	)


func _on_ability_targeted(caster_id: String, ability_id: String, target_id: String) -> void:
	if _online:
		if is_instance_valid(_online_turn_flow) \
			and not _online_turn_flow.request_use_ability(caster_id, ability_id, target_id):
			_show_toast("无 法 释 放 技 能")
		return
	if is_instance_valid(_local_turn_flow):
		var result: Dictionary = _local_turn_flow.use_ability(caster_id, ability_id, target_id)
		if not bool(result.get("ok", false)):
			_show_toast(_ability_error_text(str(result.get("error_code", ""))))
			_sync_all()


func _ability_error_text(code: String) -> String:
	match code:
		AbilityRulesScript.ERR_NOT_ENOUGH_GOLD:
			return "金 币 不 足"
		AbilityRulesScript.ERR_CANNOT_ACT:
			return "该 棋 子 本 回 合 已 行 动"
		AbilityRulesScript.ERR_INVALID_TARGET, AbilityRulesScript.ERR_NO_TARGET:
			return "目 标 不 合 法"
		AbilityRulesScript.ERR_NOT_YOUR_TURN, AbilityRulesScript.ERR_PHASE:
			return "现 在 不 是 你 的 回 合"
		_:
			return "无 法 释 放 技 能"


# ---------------------------------------------------------------------------
# 技能菜单（右键英雄 / 带技能的普通棋子 + 其所在格）
# ---------------------------------------------------------------------------

## 技能栏是临时上下文面板：只有「面板内部」的点击属于它。
## 左键外部：关闭后让原操作继续；右键外部：关闭并吃掉这次右键。
## 右键技能主人格：没开时打开；开着时同一主人关闭，另一主人切换。
func _handle_skill_input(event: InputEvent) -> void:
	if _skill_targeting_active() or _cloud_targeting_active():
		return
	if not (event is InputEventMouseButton):
		return
	var button := event as InputEventMouseButton
	if not button.pressed:
		return
	var is_left := button.button_index == MOUSE_BUTTON_LEFT
	var is_right := button.button_index == MOUSE_BUTTON_RIGHT
	if not is_left and not is_right:
		return

	var showing: bool = is_instance_valid(_skill_menu) and _skill_menu.is_showing()
	var actor := _skill_owner_at_global(button.position)

	if showing:
		if _skill_menu.contains_global_point(button.position):
			return
		var same_actor := _is_same_skill_actor(actor)
		_close_skill_menu()
		if is_right:
			# 右键是「关闭」手势：只关闭，不把这次右键再传给宝箱/棋盘等。
			if not actor.is_empty() and not same_actor:
				_open_skill_menu(actor)
			get_viewport().set_input_as_handled()
		# 左键不标记 handled：技能栏先收起，原本的移动/购买/拖拽等继续执行。
		return

	if not is_right:
		return
	# 攻击瞄准/拖拽/出售拖拽优先用右键取消，不抢它们的输入。
	if is_instance_valid(_attack_gesture) and _attack_gesture.is_aiming():
		return
	if is_instance_valid(_drag_layer) and _drag_layer.dragging:
		return
	if is_instance_valid(_sell_shovel) and _sell_shovel.is_dragging():
		return

	if not actor.is_empty() and _open_skill_menu(actor):
		get_viewport().set_input_as_handled()


## 右键位置的主人：英雄优先，其次是带技能的当前方普通棋子。
func _skill_owner_at_global(global_pos: Vector2) -> Dictionary:
	if not is_instance_valid(_board):
		return {}
	var cell: Vector2i = _board.cell_at_global(global_pos)
	if cell == Vector2i(-1, -1):
		return {}
	for side in ["player", "enemy"]:
		if _board.hero_cell(side) == cell \
			and is_instance_valid(_board.unit_view("%s_hero" % side)):
			return {"kind": "hero", "side": side, "unit_id": "%s_hero" % side}

	var state = _current_match_state()
	if state == null or state.board == null:
		return {}
	var unit_id := str(state.board.unit_at(cell))
	if unit_id == "":
		return {}
	var unit = state.find_unit(unit_id)
	if unit == null or unit.is_hero or not unit.is_alive():
		return {}
	if str(unit.side) != str(state.active_side) or str(unit.side) != _display_side():
		return {}
	if _piece_skill_entries(unit).is_empty():
		return {}
	return {"kind": "piece", "side": str(unit.side), "unit_id": unit_id}


func _is_same_skill_actor(actor: Dictionary) -> bool:
	if actor.is_empty():
		return false
	return str(actor.get("kind", "")) == _skill_actor_kind \
		and str(actor.get("unit_id", "")) == _skill_unit_id


## 打开菜单只做 UI 校验，不扣金币、不消耗行动、不改任何状态。
func _open_skill_menu(actor: Dictionary) -> bool:
	if _settings_open:
		return false
	var state = _current_match_state()
	if state == null or state.is_match_over():
		return false
	if state.phase != MatchFlowScript.PHASE_TURN_ACTIONS:
		return false
	var side := str(actor.get("side", ""))
	if str(state.active_side) != side or _display_side() != side:
		return false
	if state.is_pending_merge() or state.is_pending_chest():
		return false
	if ActionGateRulesScript.check(
		state, side, ActionGateRulesScript.CMD_INTERACT
	) != "":
		return false
	var player = state.get_player(side)
	if player == null:
		return false

	var context := _skill_menu_context(state, side, actor)
	if context.is_empty():
		return false

	_clear_board_selection()
	_cancel_attack_gesture()
	_cancel_cloud_targeting()
	_hide_piece_info()
	if is_instance_valid(_drag_layer) and _drag_layer.dragging:
		_drag_layer.cancel()
	if is_instance_valid(_sell_shovel) and _sell_shovel.is_dragging():
		_sell_shovel.cancel()

	_skill_side = side
	_skill_actor_kind = str(context["kind"])
	_skill_unit_id = str(context["unit_id"])
	_skill_menu.show_for(
		context["anchor"],
		str(context["title"]),
		context["skills"],
		int(player.gold),
		bool(context["can_act"]),
		size,
		_skill_ui()
	)
	return true


## 技能主的技能行/标题/锚点/可行动状态；空字典表示这个主人没有可开的技能栏。
func _skill_menu_context(state, side: String, actor: Dictionary) -> Dictionary:
	var kind := str(actor.get("kind", ""))
	var unit_id := str(actor.get("unit_id", ""))
	var unit = state.find_unit(unit_id)
	if unit == null or not unit.is_alive() or not is_instance_valid(_board):
		return {}
	var skills: Array = []
	var title := ""
	var can_act := true
	var anchor := Rect2()
	if kind == "hero":
		skills = _hero_skill_entries(side)
		if skills.is_empty():
			_show_toast("该 英 雄 尚 无 技 能")
			return {}
		title = _hero_display_name(unit)
		can_act = _hero_actionable_now(side)
		anchor = _board.cell_global_rect(_board.hero_cell(side))
	else:
		skills = _piece_skill_entries(unit)
		if skills.is_empty():
			return {}
		title = _piece_display_name(_piece_data(str(unit.def_id)), str(unit.def_id))
		anchor = _board.cell_global_rect(unit.pos)
	return {
		"kind": kind,
		"unit_id": unit_id,
		"skills": skills,
		"title": title,
		"can_act": can_act,
		"anchor": anchor,
	}


func _close_skill_menu(animate := true) -> void:
	if is_instance_valid(_skill_menu) and _skill_menu.is_showing():
		_skill_menu.hide_menu(animate)
	_skill_side = ""
	_skill_actor_kind = ""
	_skill_unit_id = ""


## 键盘/外部浮层用：技能栏开着则关闭并返回 true。
func _dismiss_skill_menu(animate := true) -> bool:
	if not is_instance_valid(_skill_menu) or not _skill_menu.is_showing():
		return false
	_close_skill_menu(animate)
	return true


## 每次状态同步后校正菜单：换手、宝箱/三合、结算、主人移动/死亡都跟随。
func _sync_skill_menu() -> void:
	if not is_instance_valid(_skill_menu) or not _skill_menu.is_showing():
		return
	var state = _current_match_state()
	if state == null or state.is_match_over() or _settings_open \
		or state.is_pending_merge() or state.is_pending_chest() \
		or state.phase != MatchFlowScript.PHASE_TURN_ACTIONS \
		or str(state.active_side) != _skill_side or _display_side() != _skill_side:
		_close_skill_menu(false)
		return
	var unit = state.find_unit(_skill_unit_id)
	var player = state.get_player(_skill_side)
	if unit == null or not unit.is_alive() or player == null:
		_close_skill_menu(false)
		return
	if _skill_actor_kind == "piece" and _piece_skill_entries(unit).is_empty():
		_close_skill_menu(false)
		return
	var can_act := _hero_actionable_now(_skill_side) if _skill_actor_kind == "hero" else true
	_skill_menu.reposition(_skill_actor_global_rect(unit), size, _skill_ui())
	_skill_menu.update_context(int(player.gold), can_act)


## 瞄准中若回合/待处理状态/设置变化，立即退出，避免对着过期目标释放。
func _sync_skill_targeting() -> void:
	if not _skill_targeting_active():
		return
	var state = _current_match_state()
	if state == null or _settings_open or state.is_match_over() \
		or state.is_pending_merge() or state.is_pending_chest() \
		or state.phase != MatchFlowScript.PHASE_TURN_ACTIONS:
		_cancel_skill_targeting()


func _skill_actor_global_rect(unit) -> Rect2:
	if not is_instance_valid(_board) or unit == null:
		return Rect2()
	if _skill_actor_kind == "hero":
		return _board.cell_global_rect(_board.hero_cell(_skill_side))
	return _board.cell_global_rect(unit.pos)


func _piece_data(piece_id: String) -> Dictionary:
	var config = get_node_or_null("/root/ConfigDB")
	return config.get_piece(piece_id) if config != null else {}


func _hero_actionable_now(side: String) -> bool:
	var director = null
	if is_instance_valid(_local_turn_flow) and _local_turn_flow.director != null:
		director = _local_turn_flow.director
	elif is_instance_valid(_online_turn_flow) and _online_turn_flow.director != null:
		director = _online_turn_flow.director
	if director == null:
		return false
	return director.actionable_unit_ids().has("%s_hero" % side)


func _skill_ui() -> float:
	if not is_instance_valid(_board):
		return 1.0
	return clampf(_board.size.x / REFERENCE_BOARD_SIZE, 0.72, 2.6)


func _hero_display_name(hero) -> String:
	var config = get_node_or_null("/root/ConfigDB")
	if config == null or hero == null:
		return "英 雄"
	var hero_data: Dictionary = config.get_hero(str(hero.def_id))
	return _piece_display_name(hero_data, str(hero.def_id))


## data 驱动：英雄的 skills 数组 → 菜单条目。cost 优先读英雄条目，缺省读技能。
func _hero_skill_entries(side: String) -> Array:
	var state = _current_match_state()
	var config = get_node_or_null("/root/ConfigDB")
	if state == null or config == null:
		return []
	var hero = state.get_hero(side)
	if hero == null:
		return []
	var hero_data: Dictionary = config.get_hero(str(hero.def_id))
	var raw = hero_data.get("skills", [])
	if typeof(raw) != TYPE_ARRAY:
		return []

	var entries: Array = []
	for item in raw:
		var skill_id := ""
		var cost := -1
		if typeof(item) == TYPE_DICTIONARY:
			skill_id = str(item.get("id", ""))
			if item.has("gold_cost"):
				cost = int(item.get("gold_cost", 0))
		else:
			skill_id = str(item)
		if skill_id == "":
			continue
		var ability: Dictionary = config.get_ability(skill_id)
		if ability.is_empty():
			continue
		if cost < 0:
			cost = maxi(0, int(ability.get("gold_cost", 0)))
		entries.append(_hero_skill_entry(hero, ability, skill_id, cost))
	return entries


func _hero_skill_entry(hero, ability: Dictionary, skill_id: String, cost: int) -> Dictionary:
	# 占位技能没有正式描述：描述框显示「暂无」；真实技能才读 description_key。
	var desc_key := str(ability.get("description_key", ""))
	var desc := ""
	if desc_key != "" and not bool(ability.get("placeholder", false)):
		desc = tr(desc_key)
	# 当前伤害（含恰好击杀累积的永久 +N）直接显示在技能行上。
	var detail := ""
	var preview := AbilityRulesScript.flat_damage_preview(hero, ability)
	if preview > 0:
		detail = "伤 %d" % preview
	return {
		"id": skill_id,
		"name": _piece_display_name(ability, skill_id),
		"cost": cost,
		"desc": desc,
		"detail": detail,
		"kind": "hero",
		"available": true,
	}


## 普通棋子的技能栏：筋斗云（含激活/已用状态）+ 已获得的强化按钮。
## 强化效果尚未接入，按钮只显示名称并提示；不做任何数值改动。
func _piece_skill_entries(unit) -> Array:
	var state = _current_match_state()
	var config = get_node_or_null("/root/ConfigDB")
	if state == null or config == null or unit == null:
		return []
	var entries: Array = []
	for ability_id in unit.abilities:
		var ability: Dictionary = config.get_ability(str(ability_id))
		if not CloudRulesScript.is_cloud_ability(ability):
			continue
		var code: String = CloudRulesScript.check(state, unit, ability)
		var desc_key := str(ability.get("description_key", ""))
		entries.append({
			"id": str(ability_id),
			"name": _piece_display_name(ability, str(ability_id)),
			"cost": maxi(0, int(ability.get("gold_cost", 0))),
			"desc": tr(desc_key) if desc_key != "" else "",
			"detail": _cloud_detail(code),
			"kind": "cloud",
			"available": code == "",
		})
	for enhancement_id in unit.enhancements:
		var ability: Dictionary = config.get_ability(str(enhancement_id))
		if ability.is_empty():
			continue
		var desc_key := str(ability.get("description_key", ""))
		entries.append({
			"id": str(enhancement_id),
			"name": _piece_display_name(ability, str(enhancement_id)),
			"cost": 0,
			"desc": tr(desc_key) if desc_key != "" else "",
			"detail": "未接入",
			"kind": "enhancement",
			"available": true,
		})
	return entries


func _cloud_detail(code: String) -> String:
	match code:
		CloudRulesScript.ERR_ALREADY_USED:
			return "已用"
		CloudRulesScript.ERR_NOT_ACTIVATED:
			return "未激活"
		CloudRulesScript.ERR_SUMMONING_SICK:
			return "失调"
		"":
			return ""
		_:
			return "不可用"


func _current_skill_entries() -> Array:
	match _skill_actor_kind:
		"hero":
			return _hero_skill_entries(_skill_side)
		"piece":
			var state = _current_match_state()
			var unit = state.find_unit(_skill_unit_id) if state != null else null
			return _piece_skill_entries(unit)
	return []


func _skill_entry_by_id(skill_id: String) -> Dictionary:
	for entry in _current_skill_entries():
		if typeof(entry) == TYPE_DICTIONARY and str(entry.get("id", "")) == skill_id:
			return entry
	return {}


## 点击技能按钮：重新做一次权威校验。
func _on_skill_chosen(skill_id: String) -> void:
	_activate_skill(skill_id, false)


## 按住技能按钮超过阈值：同一套校验，但沿用手上这次左键按压直接拉箭。
func _on_skill_held(skill_id: String) -> void:
	_activate_skill(skill_id, true)


func _activate_skill(skill_id: String, carry_press: bool) -> void:
	var side := _skill_side
	var actor_kind := _skill_actor_kind
	var unit_id := _skill_unit_id
	if not is_instance_valid(_skill_menu) or not _skill_menu.is_showing():
		return
	var entry := _skill_entry_by_id(skill_id)
	_close_skill_menu()
	if entry.is_empty():
		return

	var state = _current_match_state()
	if state == null or state.is_match_over() or side == "":
		return
	var unit = state.find_unit(unit_id)
	if unit == null or not unit.is_alive():
		return
	var player = state.get_player(side)
	if player == null:
		return

	if actor_kind == "piece":
		_activate_piece_skill(unit, entry, carry_press)
		return

	if not _hero_actionable_now(side):
		_show_toast("该 英 雄 本 回 合 已 行 动")
		return
	var cost := int(entry.get("cost", 0))
	if int(player.gold) < cost:
		_show_toast("金 币 不 足")
		return

	# 扣金/行动/伤害都由核心在释放时处理；这里只进入选目标。
	_begin_skill_targeting(side, skill_id, carry_press)


## 普通棋子技能：筋斗云进入选格；强化按钮只提示效果未接入。
func _activate_piece_skill(unit, entry: Dictionary, _carry_press: bool) -> void:
	match str(entry.get("kind", "")):
		"cloud":
			var config = get_node_or_null("/root/ConfigDB")
			var ability: Dictionary = config.get_ability(str(entry.get("id", ""))) \
				if config != null else {}
			var code: String = CloudRulesScript.check(_current_match_state(), unit, ability)
			if code != "":
				_show_toast(_cloud_error_text(code))
				return
			_begin_cloud_targeting(str(unit.battle_unit_id), str(entry.get("id", "")))
		"enhancement":
			_show_toast("该 强 化 效 果 还 未 接 入")
		_:
			pass


# ---------------------------------------------------------------------------
# 筋斗云选格（猴哥：敌方区域激活 → 点己方两行空格）
# ---------------------------------------------------------------------------

func _cloud_targeting_active() -> bool:
	return is_instance_valid(_cloud_target_gesture) \
		and _cloud_target_gesture.is_active()


func _cancel_cloud_targeting() -> void:
	if is_instance_valid(_cloud_target_gesture):
		_cloud_target_gesture.cancel()


func _begin_cloud_targeting(caster_id: String, ability_id: String) -> bool:
	var state = _current_match_state()
	if state == null:
		return false
	var config = get_node_or_null("/root/ConfigDB")
	if config == null:
		return false
	var caster = state.find_unit(caster_id)
	if caster == null:
		return false
	var ability: Dictionary = config.get_ability(ability_id)
	var code: String = CloudRulesScript.check(state, caster, ability)
	if code != "":
		_show_toast(_cloud_error_text(code))
		return false
	var cells: Array = CloudRulesScript.target_cells(state, caster, ability)
	if cells.is_empty():
		_show_toast("没 有 可 落 的 位 置")
		return false
	_setup_cloud_target_gesture()
	if not is_instance_valid(_cloud_target_gesture):
		return false
	_clear_board_selection()
	_cancel_attack_gesture()
	_hide_piece_info()
	if is_instance_valid(_drag_layer) and _drag_layer.dragging:
		_drag_layer.cancel()
	if is_instance_valid(_sell_shovel) and _sell_shovel.is_dragging():
		_sell_shovel.cancel()
	return _cloud_target_gesture.begin(caster_id, ability, cells)


func _on_cloud_targeted(caster_id: String, ability_id: String, cell: Vector2i) -> void:
	var state = _current_match_state()
	if state == null:
		return
	var config = get_node_or_null("/root/ConfigDB")
	var caster = state.find_unit(caster_id)
	var ability: Dictionary = config.get_ability(ability_id) if config != null else {}
	if caster == null or not CloudRulesScript.can_target_cell(state, caster, cell, ability):
		_show_toast("目 标 不 合 法")
		return
	if _online:
		if is_instance_valid(_online_turn_flow) \
			and not _online_turn_flow.request_use_cloud(caster_id, cell):
			_show_toast("无 法 使 用 筋 斗 云")
		else:
			_sync_all()
		return
	if is_instance_valid(_local_turn_flow):
		var result: Dictionary = _local_turn_flow.use_cloud(caster_id, cell)
		if not bool(result.get("ok", false)):
			_show_toast(_cloud_error_text(str(result.get("error_code", ""))))
		_sync_all()


## 本地/房主/客机共用：先锁住棋子视图并播放腾云移动，再同步权威状态。
func _on_cloud_used(
	caster_id: String,
	from_cell: Vector2i,
	to_cell: Vector2i,
	enhancement_id: String
) -> void:
	_cancel_cloud_targeting()
	if is_instance_valid(_board):
		_board.play_cloud_move(caster_id, from_cell, to_cell)
	_sync_all()
	if enhancement_id != "":
		var config = get_node_or_null("/root/ConfigDB")
		var ability: Dictionary = config.get_ability(enhancement_id) if config != null else {}
		var name := _piece_display_name(ability, enhancement_id) if not ability.is_empty() else enhancement_id
		_show_toast("获 得 强 化 · %s" % name)


func _on_client_cloud_visual(events: Array) -> void:
	for event in events:
		if typeof(event) != TYPE_DICTIONARY:
			continue
		_on_cloud_used(
			str(event.get("caster_id", "")),
			event.get("from_cell", Vector2i.ZERO),
			event.get("to_cell", Vector2i.ZERO),
			str(event.get("enhancement_id", ""))
		)


func _sync_cloud_targeting() -> void:
	if not _cloud_targeting_active():
		return
	var state = _current_match_state()
	if state == null or _settings_open or state.is_match_over() \
		or state.is_pending_merge() or state.is_pending_chest() \
		or state.phase != MatchFlowScript.PHASE_TURN_ACTIONS \
		or _display_side() != str(state.active_side):
		_cancel_cloud_targeting()
		return
	var caster = state.find_unit(_cloud_target_gesture.caster_id())
	if caster == null or not caster.is_alive():
		_cancel_cloud_targeting()


func _cloud_error_text(code: String) -> String:
	match code:
		CloudRulesScript.ERR_NOT_ACTIVATED:
			return "需 在 敌 方 区 域 才 能 腾 云"
		CloudRulesScript.ERR_ALREADY_USED:
			return "本 回 合 已 用 过 筋 斗 云"
		CloudRulesScript.ERR_SUMMONING_SICK:
			return "召 唤 失 调 · 本 回 合 不 能 行 动"
		CloudRulesScript.ERR_NOT_ENOUGH_GOLD:
			return "金 币 不 足"
		CloudRulesScript.ERR_PENDING_MERGE, CloudRulesScript.ERR_PENDING_CHEST:
			return "请 先 处 理 当 前 选 择"
		CloudRulesScript.ERR_NOT_YOUR_TURN, CloudRulesScript.ERR_PHASE:
			return "现 在 不 是 你 的 回 合"
		CloudRulesScript.ERR_INVALID_CELL, CloudRulesScript.ERR_OCCUPIED:
			return "目 标 格 不 可 落"
		_:
			return "无 法 使 用 筋 斗 云"


## 一次把金币、商店、备战席、棋盘单位同步到当前权威状态。
func _sync_all() -> void:
	if is_instance_valid(_warehouse):
		_warehouse.set_interactive(_can_place_now())
	_sync_gold()
	_sync_shop_from_state()
	_sync_bench_from_state()
	_sync_board_units()
	_sync_hero_stars()
	_sync_pending_merge()
	_sync_chest_overlay()
	_sync_skill_menu()
	_sync_skill_targeting()
	_sync_cloud_targeting()
	_sync_sell_shovel()
	_sync_result_view()
	_refresh_piece_info()
	if is_instance_valid(_local_turn_flow):
		_local_turn_flow.refresh_action_state()
	elif is_instance_valid(_online_turn_flow):
		_online_turn_flow.refresh_action_state()


## 单机/热座看当前行动方；联机始终看 local_side。
func _display_side() -> String:
	if _online and _net != null:
		return str(_net.local_side)
	var state = _current_match_state()
	if state == null:
		return "player"
	return str(state.active_side)


## 棋盘视角的「己方」：单机/热座固定 player（不翻转），联机固定 local_side。
## 视角另一侧即敌方，棋子统一用红色边框区分。
func _board_view_side() -> String:
	if _online and _net != null:
		return str(_net.local_side)
	return "player"


func _sync_gold() -> void:
	if not is_instance_valid(_gold_purse):
		return
	var state = null
	if is_instance_valid(_local_turn_flow) and _local_turn_flow.director != null:
		state = _local_turn_flow.director.state
	elif is_instance_valid(_online_turn_flow) and _online_turn_flow.director != null:
		state = _online_turn_flow.director.state
	if state == null:
		return

	var side := _display_side()
	var player = state.get_player(side)
	if player == null:
		return

	var cap := EconomyRulesScript.grant_for_turn(_economy, player.own_turn_index)
	_gold_purse.set_gold(int(player.gold), cap)


func _current_match_state():
	if is_instance_valid(_local_turn_flow) and _local_turn_flow.director != null:
		return _local_turn_flow.director.state
	if is_instance_valid(_online_turn_flow) and _online_turn_flow.director != null:
		return _online_turn_flow.director.state
	return null


## 商店星级/当前升级价/可交互状态都从状态同步；视图不自己算规则。
func _sync_shop_from_state() -> void:
	if not is_instance_valid(_shop):
		return
	var state = _current_match_state()
	if state == null:
		return
	var side := _display_side()
	var player = state.get_player(side)
	if player == null:
		return

	var maxed: bool = ShopRulesScript.is_max_level(player, _shop_pool)
	var cost := 0 if maxed else ShopRulesScript.current_upgrade_cost(player, _shop_pool)
	_shop.set_level(int(player.shop_level))
	_shop.set_upgrade_cost(cost, maxed)
	_shop.set_locked(bool(player.shop_locked))
	_shop.set_slots(_shop_slot_entries(player))

	var can_act: bool = ActionGateRulesScript.check(
		state, side, ActionGateRulesScript.CMD_INTERACT
	) == ""
	var chest_mine: bool = state.is_pending_chest() and state.pending_chest_side() == side
	if chest_mine:
		_shop.set_interactive(false)
		_shop.set_slots_hover_only(true)
	else:
		_shop.set_slots_hover_only(false)
		_shop.set_interactive(can_act)


## 把状态里的 5 格商店转成视图显示数据；视图不读 ConfigDB。
func _shop_slot_entries(player) -> Array:
	var entries: Array = []
	var config = get_node_or_null("/root/ConfigDB")
	for slot in player.shop_slots:
		if typeof(slot) != TYPE_DICTIONARY or slot.is_empty():
			entries.append({"empty": true})
			continue
		var piece_id := str(slot.get("piece_id", ""))
		var piece: Dictionary = {}
		if config != null:
			piece = config.get_piece(piece_id)
		var rarity := int(piece.get("rarity", 0))
		var star := int(slot.get("star", 1))
		var cost_value := int(piece.get("cost", 0))
		entries.append({
			"empty": false,
			"piece_id": piece_id,
			"piece": piece,
			"color": _faction_color(piece),
			"name": _piece_display_name(piece, piece_id),
			"subtitle": "稀有度 %s · %d 星" % [ShopLayoutScript.level_char_for(rarity), star],
			"cost": ShopStyleScript.cost_text(cost_value),
			"disc": ShopLayoutScript.level_char_for(rarity),
		})
	return entries


func _faction_color(piece: Dictionary) -> Color:
	var config = get_node_or_null("/root/ConfigDB")
	var faction_id := str(piece.get("faction", ""))
	if config != null and config.factions.has(faction_id):
		var color_text := str(config.factions[faction_id].get("color", ""))
		if Color.html_is_valid(color_text):
			return Color(color_text)
	return Color("#3f493f")


## 备战席：固定 8 格；空格也下发，方便视图保持位置。
func _sync_bench_from_state() -> void:
	if not is_instance_valid(_bench):
		return
	var state = _current_match_state()
	if state == null:
		return
	var player = state.get_player(_display_side())
	if player == null:
		return
	player.ensure_bench()
	var config = get_node_or_null("/root/ConfigDB")
	var entries: Array = []
	var pending_chest_here: bool = state.is_pending_chest() \
		and state.pending_chest_side() == _display_side()
	for i in player.bench.size():
		if player.bench_is_chest(i):
			entries.append({
				"kind": "chest",
				"rarity": player.bench_chest_rarity(i),
				"opened": pending_chest_here and state.pending_chest_index() == i,
			})
			continue
		var piece_id: String = player.bench_piece(i)
		if player.is_bench_empty(i):
			entries.append({"empty": true})
			continue
		var piece: Dictionary = config.get_piece(piece_id) if config != null else {}
		var star: int = player.bench_star(i)
		var bonuses: Dictionary = player.bench_bonuses(i)
		var stats := StarRulesScript.stats_for(
			piece, star, state.star_scaling, bonuses
		)
		var base_stats := StarRulesScript.base_stats_for(
			piece, star, state.star_scaling
		)
		entries.append({
			"empty": false,
			"piece_id": piece_id,
			"piece": piece,
			"color": _faction_color(piece),
			"star": star,
			"hp": int(stats.get("hp", 0)),
			"max_hp": int(stats.get("hp", 0)),
			"atk": int(stats.get("atk", 0)),
			"base_hp": int(base_stats.get("hp", 0)),
			"base_atk": int(base_stats.get("atk", 0)),
		})
	_bench.set_slots(entries)
	_bench.set_slot_locks(player.locked_bench_slots())


# ---------------------------------------------------------------------------
# 棋子介绍框：悬停来源 → 数据组装 → 落点
# ---------------------------------------------------------------------------

func _on_piece_hovered(unit_id: String) -> void:
	if not _piece_info_allowed():
		return
	_show_piece_info({"kind": "board", "unit_id": unit_id})


func _on_piece_hover_ended(unit_id: String) -> void:
	if str(_info_source.get("kind", "")) == "board" \
		and str(_info_source.get("unit_id", "")) == unit_id:
		_hide_piece_info()


func _on_bench_slot_hovered(index: int) -> void:
	if not _piece_info_allowed():
		return
	_show_piece_info({"kind": "bench", "index": index})


func _on_bench_slot_unhovered(index: int) -> void:
	if str(_info_source.get("kind", "")) == "bench" \
		and int(_info_source.get("index", -1)) == index:
		_hide_piece_info()


func _on_shop_slot_hovered(index: int) -> void:
	if not _piece_info_allowed():
		return
	_show_piece_info({"kind": "shop", "index": index})


func _on_shop_slot_unhovered(index: int) -> void:
	if str(_info_source.get("kind", "")) == "shop" \
		and int(_info_source.get("index", -1)) == index:
		_hide_piece_info()


func _show_piece_info(source: Dictionary) -> void:
	if not is_instance_valid(_piece_info):
		return
	_info_source = source
	_refresh_piece_info()


func _hide_piece_info() -> void:
	_info_source = {}
	if is_instance_valid(_piece_info):
		_piece_info.hide_info()


## 重新组装当前悬停来源的数据并刷新；来源失效或界面被遮挡时收起。
## _sync_all()/窗口缩放都会调用，保证 HP/星级/位置变化后仍然是最新值。
func _refresh_piece_info() -> void:
	if _info_source.is_empty() or not is_instance_valid(_piece_info):
		return
	if not _piece_info_allowed():
		_hide_piece_info()
		return
	var state = _current_match_state()
	var config = get_node_or_null("/root/ConfigDB")
	var info: Dictionary = PIECE_INFO_BUILDER.resolve(
		config, state, _info_source, _display_side()
	)
	var anchor := _piece_info_anchor()
	if info.is_empty() or anchor.size.x <= 0.0 or anchor.size.y <= 0.0:
		_hide_piece_info()
		return
	var key := "%s:%s" % [
		str(_info_source.get("kind", "")),
		str(_info_source.get("unit_id", _info_source.get("index", ""))),
	]
	_piece_info.show_info(info, key, anchor, size, _skill_ui())


func _piece_info_anchor() -> Rect2:
	match str(_info_source.get("kind", "")):
		"board":
			if is_instance_valid(_board):
				return _board.cell_global_rect(
					_board.unit_cell(str(_info_source.get("unit_id", "")))
				)
		"bench":
			if is_instance_valid(_bench):
				return _bench.slot_global_rect(int(_info_source.get("index", -1)))
		"shop":
			if is_instance_valid(_shop):
				return _shop.slot_global_rect(int(_info_source.get("index", -1)))
	return Rect2()


## 介绍框只在没有更高优先级操作层时出现；它本身不拦截输入。
func _piece_info_allowed() -> bool:
	if _settings_open:
		return false
	if _drag_source != "":
		return false
	if is_instance_valid(_sell_shovel) and _sell_shovel.is_dragging():
		return false
	if is_instance_valid(_skill_menu) and _skill_menu.is_showing():
		return false
	if is_instance_valid(_chest_reward) and _chest_reward.is_showing():
		return false
	if is_instance_valid(_result_view) and _result_view.is_showing():
		return false
	if _skill_targeting_active():
		return false
	if _cloud_targeting_active():
		return false
	return true


## 棋盘单位：英雄 + 普通棋子都由权威状态重建/更新。
func _sync_board_units() -> void:
	if not is_instance_valid(_board):
		return
	var state = _current_match_state()
	if state == null:
		return
	_board.set_view_side(_board_view_side())
	_board.sync_units(state.get_units(), state.star_scaling)
	var director = null
	if is_instance_valid(_local_turn_flow) and _local_turn_flow.director != null:
		director = _local_turn_flow.director
	elif is_instance_valid(_online_turn_flow) and _online_turn_flow.director != null:
		director = _online_turn_flow.director
	if director != null:
		var chest_hover: bool = state.is_pending_chest() \
			and state.pending_chest_side() == _display_side()
		if chest_hover:
			_board.set_actionable_units([])
			_board.set_hoverable_units(director.hoverable_unit_ids())
		else:
			_board.set_hoverable_units([])
			_board.set_actionable_units(director.actionable_unit_ids())


## 英雄左上角展示星级：暂定等于英雄所属方自己的商店等级。
## 商店等级是公开信息，联机快照已包含双方 shop_level，不新增命令或隐藏信息。
func _sync_hero_stars() -> void:
	if not is_instance_valid(_board):
		return
	var state = _current_match_state()
	if state == null:
		return
	var stars: Dictionary = {}
	for side in ["player", "enemy"]:
		var player = state.get_player(side)
		if player != null:
			stars[side] = int(player.shop_level)
	_board.set_hero_stars(stars)


## 三合一待放置：只有当前行动方（联机为 local_side）看到提示和可选格。
func _sync_pending_merge() -> void:
	if not is_instance_valid(_merge_prompt):
		return
	var state = _current_match_state()
	if state == null or not state.is_pending_merge():
		_merge_prompt.set_visible_prompt(false)
		if is_instance_valid(_board):
			_board.clear_place_targets()
		return

	var pending: Dictionary = state.pending_merge
	var side := str(pending.get("side", ""))
	var local_can_place := not _online
	if _online and _net != null:
		local_can_place = side == str(_net.local_side)
	if not local_can_place:
		_merge_prompt.set_visible_prompt(false)
		return

	var cells: Array = MergeRulesScript.pending_cells(state, side)
	if cells.is_empty():
		_merge_prompt.set_visible_prompt(false)
		return

	var piece_id := str(pending.get("piece_id", ""))
	var config = get_node_or_null("/root/ConfigDB")
	var piece: Dictionary = config.get_piece(piece_id) if config != null else {}
	var name := _piece_display_name(piece, piece_id)
	var star := int(pending.get("star", 1))
	if is_instance_valid(_board):
		_board.set_place_targets(cells)
	_merge_prompt.show_prompt(name, star, cells, Callable(self, "_board_cell_at_global"))


func _board_cell_at_global(global_pos: Vector2) -> Vector2i:
	if not is_instance_valid(_board):
		return Vector2i(-1, -1)
	return _board.cell_at_global(global_pos)


func _on_merge_cell_chosen(cell: Vector2i) -> void:
	if cell == Vector2i(-1, -1):
		return
	if _online:
		if is_instance_valid(_online_turn_flow):
			if _online_turn_flow.request_place_merged_piece(cell):
				_sync_all()
		return
	if is_instance_valid(_local_turn_flow):
		var result: Dictionary = _local_turn_flow.place_merged_piece(cell)
		if not bool(result.get("ok", false)):
			_show_toast(_error_text(str(result.get("error_code", ""))))
	_sync_all()


# ---------------------------------------------------------------------------
# 宝箱奖励（右键打开 → 1–3 选 1）
# ---------------------------------------------------------------------------

func _sync_chest_overlay() -> void:
	if not is_instance_valid(_chest_reward):
		return
	var state = _current_match_state()
	_sync_local_hud_chest(state)
	if state == null:
		_chest_pending_key = ""
		_chest_display_key = ""
		_chest_overlay_dismissed = false
		_chest_prompt_index = -1
		if _chest_reward.is_showing():
			_chest_reward.hide_overlay()
		return
	if not state.is_pending_chest():
		_chest_pending_key = ""
		_chest_display_key = ""
		_chest_overlay_dismissed = false
		# 「打开」提示可以留着；已打开候选/常驻打开按钮需要随状态关闭。
		if _chest_reward.is_showing() \
			and (_chest_reward.mode() == "choices" or _chest_reward.mode() == "reopen"):
			_chest_reward.hide_overlay()
		if state.is_match_over() and _chest_reward.is_showing():
			_chest_prompt_index = -1
			_chest_reward.hide_overlay()
		return

	var side: String = state.pending_chest_side()
	var local_view := not _online
	if _online and _net != null:
		local_view = side == str(_net.local_side)
	if not local_view:
		if _chest_reward.is_showing():
			_chest_reward.hide_overlay()
		return

	var index: int = state.pending_chest_index()
	var key := "%s:%d" % [side, index]
	if key != _chest_pending_key:
		_chest_pending_key = key
		_chest_display_key = ""
		_chest_overlay_dismissed = false
	if _chest_overlay_dismissed:
		if not _chest_reward.is_showing() or _chest_reward.mode() != "reopen":
			_chest_reward.show_reopen()
		return
	if _chest_display_key == key and _chest_reward.is_showing() \
		and _chest_reward.mode() == "choices":
		return

	var player = state.get_player(side)
	if player == null or not player.bench_is_chest(index):
		return
	var config = get_node_or_null("/root/ConfigDB")
	var pieces: Dictionary = config.pieces if config != null else {}
	_chest_display_key = key
	_chest_prompt_index = -1
	_chest_reward.show_choices(
		player.bench_chest_rarity(index), player.bench_chest_choices(index), pieces
	)


## 本地/热座：宝箱强制选择期间锁住「结束回合」，并在 HUD 小字提示。
func _sync_local_hud_chest(state) -> void:
	if _online or not is_instance_valid(_local_turn_flow):
		return
	var hud = _local_turn_flow.hud
	if not is_instance_valid(hud):
		return
	var blocking: bool = state != null and state.is_pending_chest()
	if blocking:
		hud.set_enabled(false)
		hud.set_status("请 选 择 宝 箱 奖 励")
	elif _chest_hud_blocking and state != null:
		hud.set_enabled(true)
		hud.set_turn(state.active_side, state.round)
	_chest_hud_blocking = blocking


func _on_chest_pressed(index: int) -> void:
	var state = _current_match_state()
	if state == null or state.is_match_over():
		return
	# 宝箱提示是主动浮层：先收技能栏，避免两个操作层叠在一起。
	_dismiss_skill_menu(false)
	_clear_board_selection()
	_cancel_attack_gesture()
	if is_instance_valid(_drag_layer) and _drag_layer.dragging:
		_drag_layer.cancel()
	if state.is_pending_chest():
		# 不再用右键重新打开：提示玩家点右下角常驻的「打开」按钮。
		_show_chest_required_hint()
		return

	var player = state.get_player(_display_side())
	if player == null or not player.bench_is_chest(index):
		return
	if not _can_place_now():
		_show_toast("现 在 不 能 打 开 宝 箱")
		return
	_chest_prompt_index = index
	_chest_reward.show_prompt(player.bench_chest_rarity(index))
	_sync_sell_shovel()


func _on_chest_spawned(index: int) -> void:
	if not is_instance_valid(_chest_animation) or not is_instance_valid(_bench):
		return
	if _bench.size.x < 8.0:
		return
	var state = _current_match_state()
	if state == null:
		return
	var player = state.get_player(_display_side())
	if player == null or not player.bench_is_chest(index):
		return
	_chest_animation.play_spawn(
		_bench.slot_global_center(index),
		_piece_token_size() * 0.94,
		player.bench_chest_rarity(index)
	)


func _on_chest_left_pressed(_index: int) -> void:
	var state = _current_match_state()
	if state != null and state.is_pending_chest():
		_show_chest_required_hint()
		return
	_show_toast("右 键 打 开 宝 箱")


func _on_chest_reopen_pressed() -> void:
	var state = _current_match_state()
	if state == null or not state.is_pending_chest():
		return
	_chest_overlay_dismissed = false
	_chest_display_key = ""
	_sync_chest_overlay()
	_sync_sell_shovel()


func _show_chest_required_hint() -> void:
	_show_toast("请 先 选 择 宝 箱 中 的 奖 励", Color("#df5a48"))
	if is_instance_valid(_chest_reward):
		_chest_reward.pulse_reopen()


func _on_chest_open_pressed() -> void:
	var index := _chest_prompt_index
	var state = _current_match_state()
	if index < 0 or state == null or state.is_match_over():
		return
	if not state.is_pending_chest() and not _can_place_now():
		_show_toast("现 在 不 能 打 开 宝 箱")
		return

	if _online:
		if not is_instance_valid(_online_turn_flow):
			return
		if not _online_turn_flow.request_open_chest(index):
			_show_toast("宝 箱 暂 不 能 打 开")
			return
		if _net != null and not bool(_net.is_host()):
			_chest_online_open_pending = true
		_chest_overlay_dismissed = false
		_chest_display_key = ""
		_sync_all()
		return

	if not is_instance_valid(_local_turn_flow):
		return
	var result: Dictionary = _local_turn_flow.open_chest(index)
	if not bool(result.get("ok", false)):
		_show_toast(_chest_error_text(str(result.get("error_code", ""))))
		return
	_chest_prompt_index = -1
	_chest_overlay_dismissed = false
	_chest_display_key = ""
	_sync_all()


func _on_chest_choice_pressed(choice_index: int) -> void:
	var state = _current_match_state()
	if state == null or not state.is_pending_chest():
		return
	var index: int = state.pending_chest_index()
	var player = state.get_player(_display_side())
	if player == null:
		return
	var choices: Array = player.bench_chest_choices(index)
	if choice_index < 0 or choice_index >= choices.size():
		return
	var piece_id := str(choices[choice_index])
	var config = get_node_or_null("/root/ConfigDB")
	var piece: Dictionary = config.get_piece(piece_id) if config != null else {}
	var stats := StarRulesScript.stats_for(piece, 1, state.star_scaling)
	var info := {
		"index": index,
		"choice": choice_index,
		"piece_id": piece_id,
		"piece": piece,
		"color": _faction_color(piece),
		"hp": int(stats.get("hp", 0)),
		"atk": int(stats.get("atk", 0)),
		"from_global": _chest_reward.choice_global_center(choice_index),
		"from_size": maxf(
			_piece_token_size() * 1.2,
			_chest_reward.choice_card_size(choice_index).y * 0.78
		),
	}

	# 玩家已选：先让卡片消失，再用飞行动画把奖励送到宝箱格。
	_chest_reward.hide_overlay()
	_chest_display_key = ""
	_chest_overlay_dismissed = false
	_sync_sell_shovel()

	var online_host := _online and _net != null and bool(_net.is_host())
	if _online and not online_host:
		if not is_instance_valid(_online_turn_flow):
			return
		if not _online_turn_flow.request_choose_chest_reward(index, choice_index):
			_show_toast("现 在 不 能 选 择")
			_sync_chest_overlay()
			return
		# 等房主快照确认后再播飞行动画。
		_pending_chest_choice = info
		return

	if _online:
		if not is_instance_valid(_online_turn_flow) \
			or not _online_turn_flow.request_choose_chest_reward(index, choice_index):
			_show_toast("现 在 不 能 选 择")
			_sync_chest_overlay()
			return
		_start_chest_reward_flight(info, {})
		return

	if not is_instance_valid(_local_turn_flow):
		return
	var result: Dictionary = _local_turn_flow.choose_chest_reward(index, choice_index)
	if not bool(result.get("ok", false)):
		_show_toast(_chest_error_text(str(result.get("error_code", ""))))
		_sync_chest_overlay()
		return
	_start_chest_reward_flight(info, result)


## 奖励棋子从卡片中心飞到宝箱格；飞行结束后再刷新备战席，让宝箱变成棋子。
func _start_chest_reward_flight(info: Dictionary, result: Dictionary) -> void:
	_chest_flight_active = true
	var hud = _current_hud()
	if is_instance_valid(hud):
		hud.set_enabled(false)
	var done := func() -> void:
		_chest_flight_active = false
		_sync_all()
		if _online and is_instance_valid(_online_turn_flow):
			_online_turn_flow.refresh_hud()
		var merge_text := _merge_result_text(result)
		if merge_text != "":
			_show_toast(merge_text)
		else:
			_show_toast("宝 箱 已 开 · %s" % _chest_piece_name(str(info.get("piece_id", ""))))
	if not is_instance_valid(_chest_animation) or not is_instance_valid(_bench):
		done.call()
		return
	var dest: Vector2 = _bench.slot_global_center(int(info.get("index", -1)))
	_chest_animation.play_fly(
		info.get("piece", {}),
		info.get("color", Color("#3f493f")),
		info.get("from_global", Vector2.ZERO),
		dest,
		float(info.get("from_size", _piece_token_size())),
		_piece_token_size(),
		1,
		int(info.get("hp", 0)),
		int(info.get("atk", 0)),
		done
	)


func _on_chest_close_pressed() -> void:
	if not is_instance_valid(_chest_reward):
		return
	var state = _current_match_state()
	if state != null and state.is_pending_chest():
		# 不真正隐藏：留下「打开」按钮 + 光环，玩家必须先选奖励。
		_chest_overlay_dismissed = true
		_chest_reward.show_reopen()
		_show_toast("点 击 「打 开」继 续 选 择 奖 励")
	else:
		_chest_reward.hide_overlay()
		_chest_prompt_index = -1
	_sync_sell_shovel()


func _chest_piece_name(piece_id: String) -> String:
	var config = get_node_or_null("/root/ConfigDB")
	var piece: Dictionary = config.get_piece(piece_id) if config != null else {}
	return _piece_display_name(piece, piece_id)


func _chest_error_text(code: String) -> String:
	match code:
		ChestRulesScript.ERR_NO_CHOICE:
			return "池 中 暂 无 可 选 · 稍 后 再 开"
		ChestRulesScript.ERR_PENDING_CHEST:
			return "请 先 完 成 当 前 宝 箱"
		ChestRulesScript.ERR_NO_CHEST:
			return "宝 箱 不 存 在"
		ChestRulesScript.ERR_PENDING_MERGE:
			return "请 先 放 置 合 成 棋 子"
		ChestRulesScript.ERR_PHASE, ChestRulesScript.ERR_NOT_YOUR_TURN:
			return "现 在 不 是 你 的 回 合"
		_:
			return "宝 箱 暂 不 能 打 开"


func _piece_display_name(piece: Dictionary, fallback_id: String) -> String:
	var key := str(piece.get("name_key", ""))
	if key != "":
		var translated := tr(key)
		if translated != "" and translated != key:
			return translated
	return fallback_id


func _on_shop_refresh_requested() -> void:
	var state = _current_match_state()
	if state == null:
		return
	var side := _display_side()
	if ActionGateRulesScript.check(state, side, ActionGateRulesScript.CMD_REFRESH) != "":
		_sync_shop_from_state()
		return
	if _online:
		if not is_instance_valid(_online_turn_flow):
			_sync_shop_from_state()
			return
		if _online_turn_flow.request_refresh_shop():
			_shop.lock_refresh(0.5)
			_sync_shop_from_state()
			_sync_gold()
		return

	if not is_instance_valid(_local_turn_flow):
		return
	var result: Dictionary = _local_turn_flow.refresh_shop()
	if not result.ok:
		push_warning("[main] shop refresh rejected: " + str(result.get("error_code", "")))
		return
	_shop.lock_refresh(0.5)
	_sync_shop_from_state()
	_sync_gold()


func _on_shop_lock_toggled(locked: bool) -> void:
	var state = _current_match_state()
	if state == null:
		_sync_shop_from_state()
		return
	var side := _display_side()
	if ActionGateRulesScript.check(state, side, ActionGateRulesScript.CMD_LOCK) != "":
		_sync_shop_from_state()
		return
	if _online:
		if not is_instance_valid(_online_turn_flow):
			_sync_shop_from_state()
			return
		if not _online_turn_flow.request_set_shop_lock(locked):
			_sync_shop_from_state()
		return

	if is_instance_valid(_local_turn_flow):
		var result: Dictionary = _local_turn_flow.set_shop_lock(locked)
		if not result.ok:
			push_warning("[main] shop lock rejected: " + str(result.get("error_code", "")))
	_sync_shop_from_state()


func _on_shop_upgrade_requested() -> void:
	var state = _current_match_state()
	if state == null:
		return
	var side := _display_side()
	if ActionGateRulesScript.check(state, side, ActionGateRulesScript.CMD_UPGRADE) != "":
		return
	var player = state.get_player(side)
	if player == null or not ShopRulesScript.can_upgrade(player, _shop_pool):
		return

	if _online:
		if not is_instance_valid(_online_turn_flow):
			return
		if _online_turn_flow.request_upgrade_shop():
			_shop.lock_upgrade(1.0)
			_show_toast("升 级 完 成 · 刷 新 查 看 新 货")
			_sync_shop_from_state()
			_sync_gold()
			_sync_hero_stars()
		return

	if not is_instance_valid(_local_turn_flow):
		return
	var result: Dictionary = _local_turn_flow.upgrade_shop()
	if not result.ok:
		push_warning("[main] shop upgrade rejected: " + str(result.get("error_code", "")))
		return
	_shop.lock_upgrade(1.0)
	_show_toast("升 级 完 成 · 刷 新 查 看 新 货")
	_sync_shop_from_state()
	_sync_gold()
	_sync_hero_stars()


# ---------------------------------------------------------------------------
# 拖拽购买 / 部署（商店 → 友方区域或备战席；备战席 → 友方区域）
# ---------------------------------------------------------------------------

func _can_place_now() -> bool:
	var state = _current_match_state()
	if state == null:
		return false
	if _settings_open:
		return false
	if is_instance_valid(_bench_swap_animation) and _bench_swap_animation.is_playing():
		return false
	var side := _display_side()
	if ActionGateRulesScript.check(state, side, ActionGateRulesScript.CMD_INTERACT) != "":
		return false
	if _chest_flight_active:
		return false
	if _online:
		if is_instance_valid(_online_turn_flow) and _online_turn_flow.is_pending():
			return false
	return true


func _can_sell_now() -> bool:
	if _settings_open:
		return false
	if _sell_shovel_blocked():
		return false
	return _can_place_now()


func _chest_overlay_is_showing() -> bool:
	return is_instance_valid(_chest_reward) and _chest_reward.is_showing()


func _current_hud():
	if is_instance_valid(_local_turn_flow):
		return _local_turn_flow.hud
	if is_instance_valid(_online_turn_flow):
		return _online_turn_flow.hud
	return null


func _sell_shovel_blocked() -> bool:
	if _chest_overlay_is_showing():
		return true
	var state = _current_match_state()
	return state != null and state.is_pending_chest()


func _sync_sell_shovel() -> void:
	if not is_instance_valid(_sell_shovel):
		return
	var blocked := _sell_shovel_blocked()
	_sell_shovel.set_overlay_hidden(blocked)
	_sell_shovel.set_enabled(not blocked and _can_sell_now())


func _on_shop_drag_started(index: int) -> void:
	if not _can_place_now():
		return
	_hide_piece_info()
	_cancel_attack_gesture()
	var state = _current_match_state()
	var player = state.get_player(_display_side())
	if player == null or index < 0 or index >= player.shop_slots.size():
		return
	var slot = player.shop_slots[index]
	if typeof(slot) != TYPE_DICTIONARY or slot.is_empty():
		return
	var piece_id := str(slot.get("piece_id", ""))
	var piece: Dictionary = {}
	var config = get_node_or_null("/root/ConfigDB")
	if config != null:
		piece = config.get_piece(piece_id)
	if piece.is_empty():
		return
	if int(player.gold) < maxi(0, int(piece.get("cost", 0))):
		_show_toast("金 币 不 足")
		return
	_clear_board_selection()
	var star: int = clampi(int(slot.get("star", 1)), 1, 3)
	var stats := StarRulesScript.stats_for(piece, star, state.star_scaling)
	_begin_piece_drag(
		"shop", index, piece_id, piece, star,
		int(stats.get("hp", 0)), int(stats.get("atk", 0))
	)


## 点击锁格：按顺序花金币解锁；成功后棋盘普通棋子上限 +1。
func _on_bench_locked_pressed(index: int) -> void:
	if not _can_place_now():
		_show_toast("现 在 不 能 解 锁")
		return
	var player = _current_match_state().get_player(_display_side())
	if player == null:
		return
	var cost: int = player.next_bench_unlock_cost()
	if _online:
		if not is_instance_valid(_online_turn_flow):
			return
		if _online_turn_flow.request_unlock_bench_slot(index):
			if _net != null and _net.is_host():
				_show_toast("解 锁 成 功 · -%d 金 · 棋 盘 上 限 +1" % cost)
			else:
				_show_toast("已 提 交 · 等 待 房 主")
		_sync_all()
		return
	if not is_instance_valid(_local_turn_flow):
		return
	var result: Dictionary = _local_turn_flow.unlock_bench_slot(index)
	if not bool(result.get("ok", false)):
		_show_toast(_bench_unlock_error_text(str(result.get("error_code", ""))))
		_sync_all()
		return
	_show_toast("解 锁 成 功 · -%d 金 · 棋 盘 上 限 +1" % cost)
	_sync_all()


func _bench_unlock_error_text(code: String) -> String:
	match code:
		"ERR_NOT_ENOUGH_GOLD":
			return "金 币 不 足"
		"ERR_BENCH_UNLOCK_ORDER":
			return "请 先 解 锁 前 一 个 格 子"
		"ERR_ALREADY_UNLOCKED":
			return "该 格 已 解 锁"
		"ERR_ALL_UNLOCKED":
			return "备 战 席 已 全 部 解 锁"
		"ERR_PENDING_MERGE":
			return "请 先 放 置 合 成 棋 子"
		"ERR_PENDING_CHEST":
			return "请 先 选 择 宝 箱 奖 励"
		"ERR_NOT_YOUR_TURN", "ERR_PHASE":
			return "现 在 不 是 你 的 回 合"
		_:
			return "此 时 不 能 解 锁"


func _on_bench_drag_started(index: int, piece_id: String) -> void:
	if not _can_place_now():
		return
	_hide_piece_info()
	_cancel_attack_gesture()
	var state = _current_match_state()
	var player = state.get_player(_display_side())
	if player == null or player.bench_piece(index) != piece_id:
		return
	var piece: Dictionary = {}
	var config = get_node_or_null("/root/ConfigDB")
	if config != null:
		piece = config.get_piece(piece_id)
	if piece.is_empty():
		return
	_clear_board_selection()
	var star: int = player.bench_star(index)
	var bonuses: Dictionary = player.bench_bonuses(index)
	var stats := StarRulesScript.stats_for(
		piece, star, state.star_scaling, bonuses
	)
	_begin_piece_drag(
		"bench", index, piece_id, piece, star,
		int(stats.get("hp", 0)), int(stats.get("atk", 0))
	)


func _on_bench_chest_drag_started(index: int) -> void:
	if not _can_place_now():
		return
	_hide_piece_info()
	_cancel_attack_gesture()
	var state = _current_match_state()
	var player = state.get_player(_display_side())
	if player == null or not player.bench_is_chest(index):
		return
	_clear_board_selection()
	_restore_bench_dim(_drag_source, _drag_slot)
	_drag_source = "bench_chest"
	_drag_slot = index
	_drag_piece_id = ""
	_drag_piece = {}
	if is_instance_valid(_drag_layer):
		_drag_layer.begin_chest(player.bench_chest_rarity(index), _piece_token_size())
		_drag_layer.set_valid(false, "")
	if is_instance_valid(_bench):
		_bench.set_occupant_dimmed(index, true)
	_refresh_drag_guides()


func _begin_piece_drag(
	source: String,
	index: int,
	piece_id: String,
	piece: Dictionary,
	star := 1,
	hp := -1,
	atk := -1
) -> void:
	_restore_bench_dim(_drag_source, _drag_slot)
	_drag_source = source
	_drag_slot = index
	_drag_piece_id = piece_id
	_drag_star = clampi(star, 1, 3)
	_drag_piece = piece
	if is_instance_valid(_drag_layer):
		var base_hp := -1
		var base_atk := -1
		var state = _current_match_state()
		if state != null:
			var base_stats := StarRulesScript.base_stats_for(
				piece, star, state.star_scaling
			)
			base_hp = int(base_stats.get("hp", -1))
			base_atk = int(base_stats.get("atk", -1))
		_drag_layer.begin(
			piece, _faction_color(piece), _piece_token_size(), star, hp, atk,
			base_hp, base_atk
		)
		_drag_layer.set_valid(false, "")
	if source == "bench" and is_instance_valid(_bench):
		_bench.set_occupant_dimmed(index, true)
	_refresh_drag_guides()


func _restore_bench_dim(source: String, slot: int) -> void:
	if (source == "bench" or source == "bench_chest") and slot >= 0 and is_instance_valid(_bench):
		_bench.set_occupant_dimmed(slot, false)


func _refresh_drag_guides() -> void:
	var state = _current_match_state()
	if state == null:
		return
	var side := _display_side()
	var player = state.get_player(side)
	var chest_drag := _drag_source == "bench_chest"
	var sandbox_drag := _drag_source == "sandbox"
	if is_instance_valid(_board):
		var cells: Array = []
		if sandbox_drag:
			for row in state.board.rows:
				for col in state.board.cols:
					var free_cell := Vector2i(col, row)
					if not state.board.is_occupied(free_cell):
						cells.append(free_cell)
		elif not chest_drag and player != null \
			and player.board_piece_count() < player.board_piece_cap():
			for cell in state.friendly_cells(side):
				if not state.board.is_occupied(cell):
					cells.append(cell)
		_board.set_place_targets(cells)

	if is_instance_valid(_bench):
		if player != null:
			var from_bench := _drag_source == "bench" or chest_drag
			var drop_slots: Array = []
			var swap_slots: Array = []
			player.ensure_bench()
			for i in player.bench.size():
				if player.is_bench_locked(i):
					continue
				if from_bench:
					if i == _drag_slot:
						continue
					if player.is_bench_empty(i):
						drop_slots.append(i)
					else:
						swap_slots.append(i)
				elif _drag_source == "shop" and player.is_bench_free(i):
					drop_slots.append(i)
			if from_bench or _drag_source == "shop":
				_bench.set_drag_highlights(drop_slots, swap_slots)
			else:
				_bench.clear_drop_highlights()
		else:
			_bench.clear_drop_highlights()


func _on_drag_moved(position: Vector2) -> void:
	if not is_instance_valid(_drag_layer):
		return
	var target := _drop_target_at(position)
	var valid := bool(target.get("valid", false))
	var hint := ""
	if valid:
		hint = "松 开 交 换" if bool(target.get("swap", false)) else "松 开 放 置"
	elif not target.is_empty():
		hint = str(target.get("hint", "此 处 不 可 放 置"))
	_drag_layer.set_valid(valid, hint)


func _on_drag_dropped(position: Vector2) -> void:
	var source := _drag_source
	var slot := _drag_slot
	var dragged_piece_id := _drag_piece_id
	var dragged_star := _drag_star
	var target := _drop_target_at(position)
	_clear_drag_guides()
	_restore_bench_dim(source, slot)
	_reset_drag_state()
	if target.is_empty() or not bool(target.get("valid", false)):
		var hint := str(target.get("hint", "")) if not target.is_empty() else ""
		if hint != "":
			_show_toast(hint)
		return
	if source == "sandbox":
		_sandbox_spawn(dragged_piece_id, dragged_star, target["cell"])
	elif source == "shop":
		_buy_piece_from_shop(slot, target)
	elif source == "bench" or source == "bench_chest":
		if str(target.get("kind", "")) == "bench":
			if bool(target.get("swap", false)):
				_swap_bench_occupants(slot, int(target.get("index", -1)))
			else:
				_move_bench_occupant(slot, int(target.get("index", -1)))
		else:
			_deploy_bench_piece(slot, target["cell"])


func _on_drag_cancelled() -> void:
	var source := _drag_source
	var slot := _drag_slot
	_clear_drag_guides()
	_restore_bench_dim(source, slot)
	_reset_drag_state()


func _reset_drag_state() -> void:
	_drag_source = ""
	_drag_slot = -1
	_drag_piece_id = ""
	_drag_star = 1
	_drag_piece = {}


func _clear_drag_guides() -> void:
	if is_instance_valid(_board):
		_board.clear_place_targets()
	if is_instance_valid(_bench):
		_bench.clear_drop_highlights()


## 鼠标位置 → 落点。棋盘优先；其次备战席。
func _drop_target_at(position: Vector2) -> Dictionary:
	if not _can_place_now() or not is_instance_valid(_board):
		return {}
	var state = _current_match_state()
	var side := _display_side()
	var player = state.get_player(side)
	if player == null:
		return {}

	var cell: Vector2i = _board.cell_at_global(position)
	if _drag_source == "sandbox":
		if cell == Vector2i(-1, -1):
			return {}
		if state.board.is_occupied(cell):
			return {"kind": "board", "cell": cell, "valid": false, "hint": "此 处 已 有 棋 子"}
		return {"kind": "board", "cell": cell, "valid": true, "hint": "松 开 生 成"}
	if cell != Vector2i(-1, -1):
		var friendly: bool = state.is_friendly_cell(side, cell) \
			and not state.board.is_occupied(cell)
		var cap_full: bool = player.board_piece_count() >= player.board_piece_cap()
		var chest_drag := _drag_source == "bench_chest"
		var valid: bool = friendly and not cap_full and not chest_drag
		var hint := ""
		if chest_drag and friendly:
			hint = "宝 箱 不 可 部 署"
		elif friendly and cap_full:
			hint = "棋 盘 上 限 已 满"
		elif not friendly:
			hint = "此 处 不 可 放 置"
		return {"kind": "board", "cell": cell, "valid": valid, "hint": hint}

	if is_instance_valid(_bench):
		var slot: int = _bench.slot_at_global(position)
		if slot >= 0:
			var from_bench := _drag_source == "bench" or _drag_source == "bench_chest"
			var occupied: bool = not player.is_bench_empty(slot)
			var valid := false
			var swap := false
			if from_bench and slot != _drag_slot and not player.is_bench_locked(slot):
				valid = true
				swap = occupied
			elif _drag_source == "shop":
				valid = player.is_bench_free(slot)
			var hint := ""
			if player.is_bench_locked(slot):
				hint = "此 格 尚 未 解 锁"
			elif from_bench and slot == _drag_slot:
				hint = ""
			elif not valid:
				hint = "此 处 不 可 放 置"
			return {
				"kind": "bench",
				"index": slot,
				"valid": valid,
				"swap": swap,
				"hint": hint,
			}
	return {}


# ---------------------------------------------------------------------------
# 出售铲子（拖动 → 棋子所在格/备战格松手）
# ---------------------------------------------------------------------------

func _on_sell_drag_started() -> void:
	if not _can_sell_now():
		if is_instance_valid(_sell_shovel):
			_sell_shovel.cancel()
		return
	if is_instance_valid(_drag_layer) and _drag_layer.dragging:
		if is_instance_valid(_sell_shovel):
			_sell_shovel.cancel()
		return
	_hide_piece_info()
	_cancel_attack_gesture()
	_clear_board_selection()
	if is_instance_valid(_sell_shovel):
		_sell_shovel.set_sellable_targets(_collect_sellable_targets())
		_sell_shovel.set_target({})


func _on_sell_drag_moved(position: Vector2) -> void:
	if is_instance_valid(_sell_shovel):
		_sell_shovel.set_target(_sell_target_at(position))


func _on_sell_dropped(position: Vector2) -> void:
	if not is_instance_valid(_sell_shovel):
		return
	var target := _sell_target_at(position)
	_sell_shovel.set_target({})
	if target.is_empty():
		return
	if not bool(target.get("valid", false)):
		var hint := str(target.get("hint", ""))
		if hint != "":
			_show_toast(hint)
		return
	var kind := str(target.get("kind", ""))
	if kind == "board":
		_sell_board_unit(str(target.get("unit_id", "")))
	elif kind == "bench":
		_sell_bench_piece(int(target.get("index", -1)))


func _on_sell_drag_cancelled() -> void:
	if is_instance_valid(_sell_shovel):
		_sell_shovel.set_target({})


## 拖动时所有可出售棋子周围的淡朱砂环；只做显示。
func _collect_sellable_targets() -> Array:
	var targets: Array = []
	var state = _current_match_state()
	if state == null or not is_instance_valid(_board):
		return targets
	var side := _display_side()
	var player = state.get_player(side)
	if player == null:
		return targets

	for unit in player.board_units():
		if unit == null or bool(unit.is_hero) or not unit.is_alive():
			continue
		var center: Vector2 = _board.unit_global_center(unit.battle_unit_id)
		var radius: float = _board.unit_edge_radius(unit.battle_unit_id)
		if radius <= 0.0:
			radius = _piece_token_size() * 0.36
		targets.append({
			"kind": "board",
			"unit_id": str(unit.battle_unit_id),
			"center": center,
			"radius": radius,
		})

	player.ensure_bench()
	for i in player.bench.size():
		if player.bench_piece(i) == "":
			continue
		targets.append({
			"kind": "bench",
			"index": i,
			"center": _bench_slot_center(i),
			"radius": _bench_piece_radius(i),
		})
	return targets


func _bench_slot_center(index: int) -> Vector2:
	if is_instance_valid(_bench):
		return _bench.slot_global_center(index)
	return Vector2.ZERO


func _bench_piece_radius(index: int) -> float:
	if is_instance_valid(_bench):
		var view = _bench.piece_view_at(index)
		if is_instance_valid(view):
			var scale_x: float = view.get_global_transform().get_scale().x
			return maxf(6.0, minf(view.size.x, view.size.y) * 0.36 * scale_x)
	return maxf(6.0, _piece_token_size() * 0.36)


## 鼠标位置 → 出售目标。棋盘优先，其次备战席。
func _sell_target_at(position: Vector2) -> Dictionary:
	if not _can_sell_now():
		return {}
	var state = _current_match_state()
	if state == null or not is_instance_valid(_board):
		return {}
	var side := _display_side()
	var player = state.get_player(side)
	if player == null:
		return {}
	var board_target := _sell_board_target_at(position, state, side)
	if not board_target.is_empty():
		return board_target
	return _sell_bench_target_at(position, player)


func _sell_board_target_at(position: Vector2, state, side: String) -> Dictionary:
	var cell: Vector2i = _board.cell_at_global(position)
	if cell == Vector2i(-1, -1):
		return {}
	var cell_center: Vector2 = _board.cell_global_center(cell)
	var cell_radius: float = _piece_token_size() * 0.42
	var unit_id := str(state.board.unit_at(cell))
	if unit_id == "":
		return _make_sell_target("board", false, "此 处 无 棋 子", cell_center, cell_radius, "", cell)
	var unit = state.find_unit(unit_id)
	if unit == null:
		return _make_sell_target("board", false, "此 处 无 棋 子", cell_center, cell_radius, "", cell)
	var unit_center: Vector2 = _board.unit_global_center(unit_id)
	var unit_radius: float = _board.unit_edge_radius(unit_id)
	if unit_radius <= 0.0:
		unit_radius = cell_radius
	if str(unit.side) != side:
		return _make_sell_target(
			"board", false, "不 能 出 售 对 方 棋 子", unit_center, unit_radius, unit_id, cell
		)
	if bool(unit.is_hero):
		return _make_sell_target(
			"board", false, "英 雄 不 可 出 售", unit_center, unit_radius, unit_id, cell
		)
	if not unit.is_alive():
		return _make_sell_target(
			"board", false, "此 处 无 棋 子", unit_center, unit_radius, unit_id, cell
		)
	return _make_sell_target("board", true, "松 开 出 售", unit_center, unit_radius, unit_id, cell)


func _sell_bench_target_at(position: Vector2, player) -> Dictionary:
	if not is_instance_valid(_bench):
		return {}
	var slot: int = _bench.slot_at_global(position)
	if slot < 0:
		return {}
	var center := _bench_slot_center(slot)
	var radius := _bench_piece_radius(slot)
	if player.bench_is_chest(slot):
		return _make_sell_target("bench", false, "宝 箱 不 可 出 售", center, radius, "", Vector2i(-1, -1), slot)
	if player.bench_piece(slot) == "":
		return _make_sell_target("bench", false, "此 处 无 棋 子", center, radius, "", Vector2i(-1, -1), slot)
	return _make_sell_target("bench", true, "松 开 出 售", center, radius, "", Vector2i(-1, -1), slot)


func _make_sell_target(
	kind: String,
	valid: bool,
	hint: String,
	center: Vector2,
	radius: float,
	unit_id := "",
	cell := Vector2i(-1, -1),
	index := -1
) -> Dictionary:
	var target := {
		"kind": kind,
		"valid": valid,
		"hint": hint,
		"center": center,
		"radius": radius,
	}
	if unit_id != "":
		target["unit_id"] = unit_id
	if cell != Vector2i(-1, -1):
		target["cell"] = cell
	if index >= 0:
		target["index"] = index
	return target


func _sell_board_unit(unit_id: String) -> void:
	if unit_id == "":
		return
	var center := Vector2.ZERO
	var radius := 12.0
	var state = _current_match_state()
	if state != null and state.find_unit(unit_id) != null:
		if is_instance_valid(_board):
			center = _board.unit_global_center(unit_id)
			radius = _board.unit_edge_radius(unit_id)

	if _online:
		if not is_instance_valid(_online_turn_flow):
			return
		if not _online_turn_flow.request_sell_unit(unit_id):
			_show_toast("现 在 不 能 出 售")
			_sync_all()
			return
		_play_sell_fx(center, radius, 1)
		_show_toast("出 售 成 功 · +1 金")
		_sync_all()
		return

	if not is_instance_valid(_local_turn_flow):
		return
	var result: Dictionary = _local_turn_flow.sell_unit(unit_id)
	if not bool(result.get("ok", false)):
		_show_toast(_sell_error_text(str(result.get("error_code", ""))))
		_sync_all()
		return
	var gold := int(result.get("gold", 1))
	_play_sell_fx(center, radius, gold)
	_show_sell_result(gold, int(result.get("returned", 0)))
	_sync_all()


func _sell_bench_piece(bench_index: int) -> void:
	if bench_index < 0:
		return
	var center := _bench_slot_center(bench_index)
	var radius := _bench_piece_radius(bench_index)

	if _online:
		if not is_instance_valid(_online_turn_flow):
			return
		if not _online_turn_flow.request_sell_bench(bench_index):
			_show_toast("现 在 不 能 出 售")
			_sync_all()
			return
		_play_sell_fx(center, radius, 1)
		_show_toast("出 售 成 功 · +1 金")
		_sync_all()
		return

	if not is_instance_valid(_local_turn_flow):
		return
	var result: Dictionary = _local_turn_flow.sell_bench(bench_index)
	if not bool(result.get("ok", false)):
		_show_toast(_sell_error_text(str(result.get("error_code", ""))))
		_sync_all()
		return
	var gold := int(result.get("gold", 1))
	_play_sell_fx(center, radius, gold)
	_show_sell_result(gold, int(result.get("returned", 0)))
	_sync_all()


func _play_sell_fx(center: Vector2, radius: float, gold: int) -> void:
	if is_instance_valid(_sell_shovel):
		_sell_shovel.play_sell_burst(center, radius, "+%d 金" % gold)


func _show_sell_result(gold: int, returned: int) -> void:
	var text := "出 售 成 功 · +%d 金" % gold
	if returned > 0:
		text += " · 返 还 %d 份" % returned
	_show_toast(text)


func _sell_error_text(code: String) -> String:
	match code:
		SellRulesScript.ERR_HERO_RESTRICTED:
			return "英 雄 不 可 出 售"
		SellRulesScript.ERR_PENDING_MERGE:
			return "请 先 放 置 合 成 棋 子"
		SellRulesScript.ERR_PENDING_CHEST:
			return "请 先 选 择 宝 箱 奖 励"
		SellRulesScript.ERR_PHASE, SellRulesScript.ERR_NOT_YOUR_TURN:
			return "现 在 不 是 你 的 回 合"
		SellRulesScript.ERR_NO_UNIT, SellRulesScript.ERR_BENCH_EMPTY:
			return "此 处 无 棋 子"
		SellRulesScript.ERR_NOT_SELLABLE:
			return "该 棋 子 不 可 出 售"
		_:
			return "此 处 不 能 出 售"


func _buy_piece_from_shop(slot_index: int, target: Dictionary) -> void:
	if _online:
		if is_instance_valid(_online_turn_flow):
			if _online_turn_flow.request_buy_piece(slot_index, target):
				_show_toast("购 买 成 功")
		_sync_all()
		if _current_match_state() != null and _current_match_state().is_pending_merge():
			_show_toast("合 成 · 请 选 择 落 点")
		return
	if not is_instance_valid(_local_turn_flow):
		return
	var result: Dictionary = _local_turn_flow.buy_piece(slot_index, target)
	if not result.ok:
		_show_toast(_error_text(str(result.get("error_code", ""))))
	else:
		var merge_text := _merge_result_text(result)
		if merge_text != "":
			_show_toast(merge_text)
		elif str(target.get("kind", "")) == "board":
			_show_toast("上 阵 · 本 回 合 待 机")
	_sync_all()


## 备战席内部移动（棋子/宝箱 → 空格）；成功不刷新金币。
func _move_bench_occupant(from_index: int, to_index: int) -> void:
	if from_index < 0 or to_index < 0 or from_index == to_index:
		return
	if _online:
		if is_instance_valid(_online_turn_flow):
			_online_turn_flow.request_move_bench(from_index, to_index)
		_sync_all()
		return
	if not is_instance_valid(_local_turn_flow):
		return
	var result: Dictionary = _local_turn_flow.move_bench(from_index, to_index)
	if not bool(result.get("ok", false)):
		_show_toast(_bench_move_error_text(str(result.get("error_code", ""))))
	_sync_all()


func _bench_move_error_text(code: String) -> String:
	match code:
		BenchMoveRulesScript.ERR_BENCH_EMPTY:
			return "该 备 战 格 没 有 棋 子"
		BenchMoveRulesScript.ERR_BENCH_FULL:
			return "此 处 不 可 放 置"
		BenchMoveRulesScript.ERR_BENCH_LOCKED:
			return "该 备 战 格 尚 未 解 锁"
		BenchMoveRulesScript.ERR_SAME_SLOT:
			return ""
		_:
			return _error_text(code)


## 交换两个备战格的占用物；成功后播放双影交错动画，再同步视图。
func _swap_bench_occupants(first: int, second: int) -> void:
	if first < 0 or second < 0 or first == second:
		return
	var info := _bench_swap_info(first, second)
	if info.is_empty():
		return
	if _online:
		if is_instance_valid(_online_turn_flow):
			if _online_turn_flow.request_swap_bench(first, second):
				if _net != null and _net.is_host():
					_start_bench_swap_animation(info)
				else:
					_pending_bench_swap = info
		_sync_all()
		return
	if not is_instance_valid(_local_turn_flow):
		return
	var result: Dictionary = _local_turn_flow.swap_bench(first, second)
	if not bool(result.get("ok", false)):
		_show_toast(_bench_move_error_text(str(result.get("error_code", ""))))
		_sync_all()
		return
	_start_bench_swap_animation(info)
	_sync_all()


## 交换动画所需的双方外观、原始条目与格子中心；必须在状态交换前调用。
func _bench_swap_info(first: int, second: int) -> Dictionary:
	var state = _current_match_state()
	if state == null:
		return {}
	var player = state.get_player(_display_side())
	if player == null:
		return {}
	var visual_a := _bench_occupant_visual(player, first)
	var visual_b := _bench_occupant_visual(player, second)
	if visual_a.is_empty() or visual_b.is_empty():
		return {}
	return {
		"a": first,
		"b": second,
		"entry_a": player.bench_entry(first).duplicate(true),
		"entry_b": player.bench_entry(second).duplicate(true),
		"visual_a": visual_a,
		"visual_b": visual_b,
		"from": _bench_slot_center(first),
		"to": _bench_slot_center(second),
		"token_size": _piece_token_size(),
	}


func _bench_occupant_visual(player, index: int) -> Dictionary:
	if player.bench_is_chest(index):
		return {"kind": "chest", "rarity": player.bench_chest_rarity(index)}
	var piece_id: String = player.bench_piece(index)
	if piece_id == "":
		return {}
	var piece: Dictionary = {}
	var config = get_node_or_null("/root/ConfigDB")
	if config != null:
		piece = config.get_piece(piece_id)
	if piece.is_empty():
		return {}
	var state = _current_match_state()
	var star: int = player.bench_star(index)
	var bonuses: Dictionary = player.bench_bonuses(index)
	var stats := StarRulesScript.stats_for(piece, star, state.star_scaling, bonuses)
	var base_stats := StarRulesScript.base_stats_for(piece, star, state.star_scaling)
	return {
		"kind": "piece",
		"piece": piece,
		"color": _faction_color(piece),
		"star": star,
		"hp": int(stats.get("hp", 0)),
		"atk": int(stats.get("atk", 0)),
		"base_hp": int(base_stats.get("hp", 0)),
		"base_atk": int(base_stats.get("atk", 0)),
	}


func _start_bench_swap_animation(info: Dictionary) -> void:
	if not is_instance_valid(_bench_swap_animation) or not is_instance_valid(_bench):
		return
	var first := int(info.get("a", -1))
	var second := int(info.get("b", -1))
	if first < 0 or second < 0:
		return
	_bench.set_occupant_hidden(first, true)
	_bench.set_occupant_hidden(second, true)
	_bench.set_spawn_suppressed(true)
	var started: bool = _bench_swap_animation.play(
		info, Callable(self, "_on_bench_swap_finished").bind(first, second)
	)
	if not started:
		_bench.set_spawn_suppressed(false)
		_bench.set_occupant_hidden(first, false)
		_bench.set_occupant_hidden(second, false)


func _on_bench_swap_finished(first: int, second: int) -> void:
	if is_instance_valid(_bench):
		_bench.set_spawn_suppressed(false)
		_bench.set_occupant_hidden(first, false)
		_bench.set_occupant_hidden(second, false)
	_sync_bench_from_state()


## 客机收到快照后确认交换确实生效；房主拒绝时不播放动画。
func _take_pending_bench_swap() -> Dictionary:
	if _pending_bench_swap.is_empty():
		return {}
	var info: Dictionary = _pending_bench_swap
	_pending_bench_swap = {}
	var state = _current_match_state()
	if state == null:
		return {}
	var player = state.get_player(_display_side())
	if player == null:
		return {}
	var first := int(info.get("a", -1))
	var second := int(info.get("b", -1))
	if first < 0 or second < 0:
		return {}
	if player.bench_entry(first) != info.get("entry_b", {}):
		return {}
	if player.bench_entry(second) != info.get("entry_a", {}):
		return {}
	return info


func _deploy_bench_piece(bench_index: int, cell: Vector2i) -> void:
	if _online:
		if is_instance_valid(_online_turn_flow):
			if _online_turn_flow.request_deploy_piece(bench_index, cell):
				_show_toast("部 署 成 功")
		_sync_all()
		if _current_match_state() != null and _current_match_state().is_pending_merge():
			_show_toast("合 成 · 请 选 择 落 点")
		return
	if not is_instance_valid(_local_turn_flow):
		return
	var result: Dictionary = _local_turn_flow.deploy_from_bench(bench_index, cell)
	if not result.ok:
		_show_toast(_error_text(str(result.get("error_code", ""))))
	else:
		var merge_text := _merge_result_text(result)
		var base := merge_text if merge_text != "" else "上 阵 · 本 回 合 待 机"
		_show_toast(base + _chest_grant_text(result))
	_sync_all()


func _chest_grant_text(result: Dictionary) -> String:
	var chest = result.get("chest", {})
	if typeof(chest) != TYPE_DICTIONARY:
		return ""
	if str(chest.get("error_code", "")) == "ERR_BENCH_FULL":
		return " · 备 战 席 已 满 · 宝 箱 丢 失"
	if bool(chest.get("ok", false)):
		return " · 获 得 宝 箱"
	return ""


func _merge_result_text(result: Dictionary) -> String:
	var merge = result.get("merge", {})
	if typeof(merge) != TYPE_DICTIONARY:
		return ""
	var merges: Array = merge.get("merges", [])
	if merges.is_empty():
		return ""
	var last = merges.back()
	if typeof(last) != TYPE_DICTIONARY:
		return ""
	var kind := str(last.get("kind", ""))
	if kind == "pending":
		return "合 成 · 请 选 择 落 点"
	if kind == "recycled":
		return "无 处 安 置 · 已 回 收 份 数"
	return "合 成 · %d 星" % int(last.get("to_star", 2))


func _piece_token_size() -> float:
	if not is_instance_valid(_board):
		return 72.0
	var metrics: Dictionary = BOARD_SCRIPT.tile_metrics(_style_index, _board.size.x)
	return maxf(28.0, float(metrics.get("tile_size", 72.0)))


func _clear_board_selection() -> void:
	if is_instance_valid(_local_turn_flow):
		_local_turn_flow.clear_selection()
	elif is_instance_valid(_online_turn_flow):
		_online_turn_flow.clear_selection()


func _error_text(code: String) -> String:
	match code:
		DeploymentRulesScript.ERR_NOT_ENOUGH_GOLD:
			return "金 币 不 足"
		DeploymentRulesScript.ERR_BENCH_FULL, DeploymentRulesScript.ERR_OCCUPIED:
			return "该 位 置 已 被 占 用"
		DeploymentRulesScript.ERR_BOARD_CAP:
			return "棋 盘 上 限 已 满"
		DeploymentRulesScript.ERR_BENCH_LOCKED:
			return "该 备 战 格 尚 未 解 锁"
		DeploymentRulesScript.ERR_PHASE, DeploymentRulesScript.ERR_NOT_YOUR_TURN:
			return "现 在 不 是 你 的 回 合"
		MergeRulesScript.ERR_PENDING_MERGE:
			return "请 先 放 置 合 成 棋 子"
		"ERR_PENDING_CHEST":
			return "请 先 选 择 宝 箱 奖 励"
		MergeRulesScript.ERR_INVALID_CELL, MergeRulesScript.ERR_OCCUPIED:
			return "请 选 择 己 方 空 格"
		_:
			return "此 处 不 能 放 置"


func _show_toast(text: String, color := Color(0.96, 0.91, 0.78, 0.98)) -> void:
	if not is_instance_valid(_toast) or text == "":
		return
	_toast.text = text
	_toast.add_theme_color_override("font_color", color)
	_toast.size = Vector2(420.0, 30.0)
	if is_instance_valid(_board):
		_toast.position = _board.position + Vector2(
			_board.size.x * 0.5 - _toast.size.x * 0.5,
			_board.size.y - 62.0
		)
	if is_instance_valid(_toast_tween) and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast.modulate.a = 1.0
	_toast_tween = create_tween()
	_toast_tween.tween_interval(0.85)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.45)


# ---------------------------------------------------------------------------
# Online session
# ---------------------------------------------------------------------------

func is_online_match() -> bool:
	return _online


## 棋盘右侧窄缝：对手名在上、自己名在下。只影响显示，联机名字来自快照/会话。
func _apply_side_names(enemy_name: String, local_name: String) -> void:
	if is_instance_valid(_side_names):
		_side_names.set_names(enemy_name, local_name)


func _setup_online() -> void:
	_online = true
	var is_host := bool(_net.is_host())
	# 在线客机 180° 旋转显示，让己方在下方；单机/热座保持不翻转。
	_board.set_board_flip(str(_net.local_side) == "enemy")
	_board.set_locked(false)
	_settings_lobby_button.text = "离 开 对 局   F 1 0"

	_online_status = ONLINE_STATUS_SCRIPT.new()
	_online_status.name = "OnlineStatus"
	add_child(_online_status)
	_online_status.set_info({
		"local_name": str(_net.player_name),
		"remote_name": str(_net.remote_name) if str(_net.remote_name) != "" else "对手",
		"is_host": is_host,
		"local_side": str(_net.local_side),
		"mode_text": str(_net.mode_label()),
		"match_id": str(_net.match_id),
	})
	_apply_side_names(
		str(_net.remote_name) if str(_net.remote_name) != "" else "对手",
		str(_net.player_name) if str(_net.player_name) != "" else "棋手"
	)

	_online_turn_flow = ONLINE_TURN_FLOW_SCRIPT.new()
	_online_turn_flow.name = "OnlineTurnFlow"
	add_child(_online_turn_flow)
	if not _online_turn_flow.setup(_board):
		push_warning("[main] online turn flow setup failed")

	_net.peer_left.connect(_on_online_peer_left)
	_net.session_ended.connect(_on_online_session_ended)
	_wire_state_updates()


func _leave_online_to_lobby() -> void:
	if _online_leaving:
		return
	_online_leaving = true
	if _net != null:
		_net.leave_session()
	get_tree().change_scene_to_file(LOBBY_SCENE)


func _on_online_peer_left(reason: String) -> void:
	if _online_leaving or _peer_left_pending:
		return
	_peer_left_pending = true
	if is_instance_valid(_online_status):
		_online_status.show_banner("%s · 2 秒后返回大厅" % reason)
	_settings_lobby_button.disabled = true
	await get_tree().create_timer(2.0).timeout
	if not is_inside_tree():
		return
	_return_to_lobby()


func _on_online_session_ended() -> void:
	if _online_leaving or _peer_left_pending:
		return
	_return_to_lobby()


func _set_board_style(index: int, animate := true) -> void:
	index = wrapi(index, 0, BOARD_STYLES.size())
	if index == _style_index:
		return
	_style_index = index
	_update_style_buttons()
	_update_theme_text()

	if not animate:
		_board.set_style(_style_index)
		_layout()
		return

	_finish_entrance()
	if is_instance_valid(_style_tween) and _style_tween.is_valid():
		_style_tween.kill()

	_style_tween = create_tween()
	_style_tween.tween_property(_board, "modulate:a", 0.0, 0.10) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_style_tween.tween_callback(_apply_style_change)
	_style_tween.tween_property(_board, "modulate:a", 1.0, 0.24) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _apply_style_change() -> void:
	_board.set_style(_style_index)
	_layout()
	_board.pivot_offset = _board.size * 0.5
	_board.scale = Vector2(0.986, 0.986)
	if is_instance_valid(_scale_tween) and _scale_tween.is_valid():
		_scale_tween.kill()
	_scale_tween = create_tween()
	_scale_tween.tween_property(_board, "scale", Vector2.ONE, 0.34) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _update_style_buttons() -> void:
	for i in _style_items.size():
		var button: Button = _style_items[i][0]
		var underline: ColorRect = _style_items[i][1]
		var active := i == _style_index
		var ink_alpha := 0.92 if active else 0.54
		button.add_theme_color_override("font_color", Color(INK.r, INK.g, INK.b, ink_alpha))
		button.add_theme_color_override("font_hover_color", Color(GOLD.darkened(0.24), 1.0))
		button.add_theme_color_override("font_pressed_color", Color(INK.r, INK.g, INK.b, 1.0))
		button.add_theme_color_override("font_focus_color", Color(INK.r, INK.g, INK.b, ink_alpha))
		underline.visible = active


func _update_theme_text() -> void:
	if not is_instance_valid(_subtitle):
		return
	if _style_index == 3:
		_subtitle.text = "墨 莲 棋 局"
		_subtitle.add_theme_color_override("font_color", Color("#6d4b2b"))
	elif _style_index == 4:
		_subtitle.text = "厚 涂 棋 局"
		_subtitle.add_theme_color_override("font_color", Color("#6b3a2f"))
	elif _style_index == 5:
		_subtitle.text = "净 涂 棋 局"
		_subtitle.add_theme_color_override("font_color", Color("#5a4a3a"))
	elif _style_index == 2:
		_subtitle.text = "敦 煌 棋 局"
		_subtitle.add_theme_color_override("font_color", Color("#8c4b2b"))
	else:
		_subtitle.text = "墨 玉 棋 局"
		_subtitle.add_theme_color_override("font_color", INK_SOFT)


func _set_label_size(label: Label, base_size: float, ui: float) -> void:
	label.add_theme_font_size_override("font_size", maxi(1, int(round(base_size * ui))))


func _play_entrance() -> void:
	_board.scale = Vector2(0.972, 0.972)
	_board.pivot_offset = _board.size * 0.5

	_entrance_tween = create_tween().set_parallel(true)
	_entrance_tween.tween_property(_board, "modulate:a", 1.0, 0.55) \
		.set_delay(0.04).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_entrance_tween.tween_property(_board, "scale", Vector2.ONE, 0.82) \
		.set_delay(0.04).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_entrance_tween.tween_property(_left_group, "modulate:a", 1.0, 0.72) \
		.set_delay(0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_entrance_tween.tween_property(_right_group, "modulate:a", 1.0, 0.72) \
		.set_delay(0.30).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_entrance_tween.tween_property(_hint_group, "modulate:a", 1.0, 0.55) \
		.set_delay(0.58).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _finish_entrance() -> void:
	if is_instance_valid(_entrance_tween) and _entrance_tween.is_valid():
		_entrance_tween.kill()
	_board.modulate.a = 1.0
	_board.scale = Vector2.ONE
	_left_group.modulate.a = 1.0
	_right_group.modulate.a = 1.0
	_hint_group.modulate.a = 1.0
	if is_instance_valid(_shop):
		_shop.finish_entrance()
	if is_instance_valid(_bench):
		_bench.finish_entrance()
	if is_instance_valid(_gold_purse):
		_gold_purse.finish_entrance()
