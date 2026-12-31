extends RefCounted

## 主界面节点构建：背景、棋盘、商店、备战席、各浮层与提示层，并接好信号。
## 由 main.gd 的 _ready() 调用；只建显示节点，不处理规则。

var _m = null


## main 是 main.gd 实例；所有节点都挂在它身上。
func setup(main) -> void:
	_m = main


func build_background() -> void:
	_m._background = ColorRect.new()
	_m._background.name = "InkPaperBackground"
	_m._background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_m._background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var material := ShaderMaterial.new()
	material.shader = _m.BACKGROUND_SHADER
	_m._background.material = material
	_m.add_child(_m._background)


func build_board() -> void:
	_m._board = _m.BOARD_SCRIPT.new()
	_m._board.name = "JadeBoard"
	_m._board.modulate = Color(1, 1, 1, 0)
	_m.add_child(_m._board)


func build_shop() -> void:
	_m._shop = _m.SHOP_VIEW_SCRIPT.new()
	_m._shop.name = "Shop"
	_m.add_child(_m._shop)
	configure_shop()
	_m._shop.upgrade_requested.connect(_m._shop_actions.on_upgrade_requested)
	_m._shop.refresh_requested.connect(_m._shop_actions.on_refresh_requested)
	_m._shop.lock_toggled.connect(_m._shop_actions.on_lock_toggled)
	_m._shop.slot_drag_started.connect(_m._drag_wiring.on_shop_drag_started)


func build_bench() -> void:
	_m._bench = _m.BENCH_VIEW_SCRIPT.new()
	_m._bench.name = "Bench"
	_m.add_child(_m._bench)
	_m._bench.drag_started.connect(_m._drag_wiring.on_bench_drag_started)
	_m._bench.locked_slot_pressed.connect(_m._drag_wiring.on_bench_locked_pressed)
	_m._bench.chest_pressed.connect(_m._chest_wiring.on_pressed)
	_m._bench.chest_left_pressed.connect(_m._chest_wiring.on_left_pressed)
	_m._bench.chest_drag_started.connect(_m._drag_wiring.on_bench_chest_drag_started)
	_m._bench.chest_spawned.connect(_m._chest_wiring.on_spawned)


## 棋子介绍框：悬停棋盘/备战席/商店里的棋子时弹出的被动提示层。
## 只读状态，永远不拦截鼠标；联机不需要新命令或快照字段。
func build_piece_info() -> void:
	_m._piece_info = _m.PIECE_INFO_SCRIPT.new()
	_m._piece_info.name = "PieceInfo"
	_m.add_child(_m._piece_info)
	_m._piece_info.setup(_m._kai_font)
	_m._piece_info_wiring = _m.PIECE_INFO_WIRING_SCRIPT.new()
	_m._piece_info_wiring.setup(_m)
	if is_instance_valid(_m._board):
		_m._board.unit_hovered.connect(_m._piece_info_wiring.on_piece_hovered)
		_m._board.unit_hover_ended.connect(_m._piece_info_wiring.on_piece_hover_ended)
		_m._board.unit_press_started.connect(
			func(_unit_id: String) -> void: _m._hide_piece_info()
		)
	if is_instance_valid(_m._bench):
		_m._bench.slot_hovered.connect(_m._piece_info_wiring.on_bench_slot_hovered)
		_m._bench.slot_unhovered.connect(_m._piece_info_wiring.on_bench_slot_unhovered)
	if is_instance_valid(_m._shop):
		_m._shop.slot_hovered.connect(_m._piece_info_wiring.on_shop_slot_hovered)
		_m._shop.slot_unhovered.connect(_m._piece_info_wiring.on_shop_slot_unhovered)


## 安检墙悬停介绍栏：悬停棋盘墙任意一格时显示的被动提示层（不拦点击）。
## 只读公开墙状态与翻译文本；联机不需要新命令或快照字段。
func build_wall_info() -> void:
	_m._wall_info_tip = _m.WALL_INFO_TIP_SCRIPT.new()
	_m._wall_info_tip.name = "WallInfo"
	_m.add_child(_m._wall_info_tip)
	_m._wall_info_tip.setup(_m._kai_font)
	if is_instance_valid(_m._board):
		_m._board.wall_hovered.connect(_m._wall_info_wiring.on_wall_hovered)
		_m._board.wall_hover_ended.connect(_m._wall_info_wiring.on_wall_hover_ended)


## 地面宝器悬停介绍栏：悬停棋盘地面宝器格时显示的被动提示层（不拦点击）。
## 只读公开状态与本地化文本；联机不需要新命令或快照字段。
func build_ground_treasure_info() -> void:
	_m._ground_treasure_info_tip = _m.GROUND_TREASURE_INFO_TIP_SCRIPT.new()
	_m._ground_treasure_info_tip.name = "GroundTreasureInfo"
	_m.add_child(_m._ground_treasure_info_tip)
	_m._ground_treasure_info_tip.setup(_m._kai_font)
	if is_instance_valid(_m._board):
		_m._board.ground_treasure_hovered.connect(
			_m._ground_treasure_info_wiring.on_treasure_hovered
		)
		_m._board.ground_treasure_hover_ended.connect(
			_m._ground_treasure_info_wiring.on_treasure_hover_ended
		)


## 金币牌：商店右下 / 备战席右上，显示本地玩家的当前金币与本回合上限。
func build_gold_purse() -> void:
	_m._gold_purse = _m.GOLD_PURSE_SCRIPT.new()
	_m._gold_purse.name = "GoldPurse"
	_m.add_child(_m._gold_purse)


## 出售铲子：平时在金币牌左侧空档；拖动时由 SellShovelView 跟随鼠标。
func build_sell_shovel() -> void:
	_m._sell_shovel = _m.SELL_SHOVEL_SCRIPT.new()
	_m._sell_shovel.name = "SellShovel"
	_m.add_child(_m._sell_shovel)
	_m._sell_shovel.drag_started.connect(_m._sell_wiring.on_drag_started)
	_m._sell_shovel.drag_moved.connect(_m._sell_wiring.on_drag_moved)
	_m._sell_shovel.dropped.connect(_m._sell_wiring.on_dropped)
	_m._sell_shovel.cancelled.connect(_m._sell_wiring.on_drag_cancelled)


## 攻击瞄准层：在棋盘/单位之上、商店/备战席之下，只画箭头和准星。
func build_attack_layer() -> void:
	_m._attack_arrow = _m.ATTACK_ARROW_SCRIPT.new()
	_m._attack_arrow.name = "AttackArrowLayer"
	_m.add_child(_m._attack_arrow)


## 技能选目标聚焦层：压暗全屏、重绘目标高亮、显示呼吸提示；
## 纯本机表现，联机不新增命令或快照字段。
func build_targeting_focus() -> void:
	_m._targeting_focus = _m.TARGETING_FOCUS_SCRIPT.new()
	_m._targeting_focus.name = "TargetingFocus"
	_m.add_child(_m._targeting_focus)
	_m._targeting_focus.setup(_m._kai_font)


## 拖拽层放在商店/备战席之上、设置层之下。
func build_drag_layer() -> void:
	_m._drag_layer = _m.DRAG_LAYER_SCRIPT.new()
	_m._drag_layer.name = "PieceDragLayer"
	_m.add_child(_m._drag_layer)
	_m._drag_layer.moved.connect(_m._drop_wiring.on_drag_moved)
	_m._drag_layer.dropped.connect(_m._drop_wiring.on_drag_dropped)
	_m._drag_layer.cancelled.connect(_m._drop_wiring.on_drag_cancelled)


## 三合一待放置提示：盖住棋盘，只允许点己方两行空格。
func build_merge_prompt() -> void:
	_m._merge_prompt = _m.MERGE_PROMPT_SCRIPT.new()
	_m._merge_prompt.name = "MergePlacePrompt"
	_m.add_child(_m._merge_prompt)
	_m._merge_prompt.cell_chosen.connect(_m._state_sync.on_merge_cell_chosen)
	_m._merge_prompt.set_visible_prompt(false)


## 三合动画层：在状态同步后播放，纯表现，不拦截输入。
func build_merge_animation() -> void:
	_m._merge_animation = _m.MERGE_ANIMATION_SCRIPT.new()
	_m._merge_animation.name = "MergeAnimation"
	_m.add_child(_m._merge_animation)


## 备战席交换动画层：两枚占用物交错飞行；播放期间短暂拦截鼠标。
func build_bench_swap_animation() -> void:
	_m._bench_swap_animation = _m.BENCH_SWAP_ANIMATION_SCRIPT.new()
	_m._bench_swap_animation.name = "BenchSwapAnimation"
	_m.add_child(_m._bench_swap_animation)


## 宝箱表现层：备战席原地生成 + 选中奖励飞向宝箱格。
func build_chest_animation() -> void:
	_m._chest_animation = _m.CHEST_ANIMATION_SCRIPT.new()
	_m._chest_animation.name = "ChestAnimation"
	_m.add_child(_m._chest_animation)


## 宝箱浮层：打开按钮 / 1–3 张候选 / 关闭观察。
func build_chest_reward() -> void:
	_m._chest_reward = _m.CHEST_REWARD_SCRIPT.new()
	_m._chest_reward.name = "ChestReward"
	_m.add_child(_m._chest_reward)
	_m._chest_reward.setup(_m._kai_font)
	_m._chest_reward.open_pressed.connect(_m._chest_wiring.on_open_pressed)
	_m._chest_reward.choice_pressed.connect(_m._chest_wiring.on_choice_pressed)
	_m._chest_reward.close_pressed.connect(_m._chest_wiring.on_close_pressed)
	_m._chest_reward.reopen_pressed.connect(_m._chest_wiring.on_reopen_pressed)
	_m._chest_reward.visible = false


## 英雄技能菜单：右键英雄/其所在格 → 右侧技能按钮；右键其他区域关闭。
## 纯视图，不读写对局状态；打开条件、金币与释放流程由 main 判断。
func build_skill_menu() -> void:
	_m._skill_menu = _m.HERO_SKILL_MENU_SCRIPT.new()
	_m._skill_menu.name = "HeroSkillMenu"
	_m.add_child(_m._skill_menu)
	_m._skill_menu.setup(_m._kai_font)
	_m._skill_menu.skill_chosen.connect(_m._skill_menu_wiring.on_chosen)
	_m._skill_menu.skill_held.connect(_m._skill_menu_wiring.on_held)
	_m._treasure_menu = _m.TREASURE_MENU_SCRIPT.new()
	_m._treasure_menu.name = "TreasureMenu"
	_m.add_child(_m._treasure_menu)
	_m._treasure_menu.setup(_m._kai_font)


## 单机沙盒「沙盒调整」面板：右键沙盒棋盘任意棋子 / 英雄弹出（与技能栏同一层级/上下文）。
## 只在单机沙盒显示；纯视图，调整经 main_sandbox_adjust → LocalTurnFlow → 核心规则。
func build_sandbox_stat_menu() -> void:
	_m._sandbox_stat_menu = _m.SANDBOX_STAT_MENU_SCRIPT.new()
	_m._sandbox_stat_menu.name = "SandboxStatMenu"
	_m.add_child(_m._sandbox_stat_menu)
	_m._sandbox_stat_menu.setup(_m._kai_font)
	_m._sandbox_stat_menu.adjust_requested.connect(_m._sandbox_adjust.on_adjust_requested)
	_m._sandbox_stat_menu.value_chosen.connect(_m._sandbox_adjust.on_value_chosen)
	_m._sandbox_stat_menu.reset_requested.connect(_m._sandbox_adjust.on_reset_requested)


## 对局结算层：胜负/平局 + 再来一局 + 返回大厅。
func build_result_view() -> void:
	_m._result_view = _m.RESULT_VIEW_SCRIPT.new()
	_m._result_view.name = "MatchResult"
	_m.add_child(_m._result_view)
	_m._result_view.rematch_pressed.connect(_m._result_flow.on_rematch_pressed)
	_m._result_view.return_pressed.connect(_m._result_flow.on_return_pressed)


## 轻提示：金币不足 / 此处不可放置。
func build_toast() -> void:
	_m._toast = _m._make_chinese_label("", 15, Color(0.96, 0.91, 0.78, 0.98))
	_m._toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_m._toast.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_m._toast.add_theme_color_override("font_shadow_color", Color(0.02, 0.03, 0.02, 0.90))
	_m._toast.add_theme_constant_override("shadow_offset_x", 1)
	_m._toast.add_theme_constant_override("shadow_offset_y", 2)
	_m._toast.z_index = _m.UiLayers.TOAST
	_m._toast.modulate.a = 0.0
	_m.add_child(_m._toast)


## 商店费用/星级来自 data；升级扣费由 ShopRules 在行动方状态上执行。
func configure_shop() -> void:
	var config = _m.get_node_or_null("/root/ConfigDB")
	if config == null or not is_instance_valid(_m._shop):
		return

	var match_data: Dictionary = config.get_match()
	var pool: Dictionary = config.get_shop_pool(
		str(match_data.get("shop_pool_id", "standard_pool"))
	)
	# S19 酒馆联机：NetSession.active_economy_id 非空时优先于 match_data（经典 / 单机 / 热座 / Steam 仍走原逻辑）。
	var economy: Dictionary = config.get_economy(_economy_id_for_match(match_data))
	_m._shop_pool = pool
	_m._economy = economy
	_m._shop.set_refresh_cost(int(pool.get("refresh_cost", 0)))
	_m._shop.set_lock_enabled(bool(pool.get("lock_enabled", false)))

	# 开局 1 星；拿到对局状态后由 _sync_shop_from_state() 覆盖。
	_m._shop.set_level(1)
	_m._shop.set_upgrade_cost(_m.ShopRulesScript.base_upgrade_cost(pool, 1), false)


func _economy_id_for_match(match_data: Dictionary) -> String:
	var active := _net_active_economy_id()
	if active != "":
		return active
	return str(match_data.get("economy_id", "test_economy"))


func _net_active_economy_id() -> String:
	if _m == null:
		return ""
	# 活动场景树走 /root/NetSession 自动加载；无树单测允许假 main 注入同名相对子节点。
	var net = _m.get_node_or_null("/root/NetSession") if _m.is_inside_tree() \
		else _m.get_node_or_null("NetSession")
	if net == null:
		return ""
	for prop in net.get_property_list():
		if str(prop.get("name", "")) == "active_economy_id":
			var value = net.get("active_economy_id")
			if typeof(value) == TYPE_STRING:
				return value
	return ""
