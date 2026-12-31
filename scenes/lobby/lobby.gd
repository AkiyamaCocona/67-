extends Control

## 启动后的大厅主界面：水墨宣纸底、泼墨飞溅、五种入口（含 S19 酒馆联机）。

const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")
const Background := preload("res://scenes/lobby/lobby_background.gd")
const ModeCard := preload("res://scenes/lobby/lobby_mode_card.gd")
const LobbyTitle := preload("res://scenes/lobby/lobby_title.gd")
const LobbyFooter := preload("res://scenes/lobby/lobby_footer.gd")
const PanelLayer := preload("res://scenes/lobby/lobby_panel_layer.gd")
const MatchLoadingOverlay := preload("res://scripts/ui/match_loading_overlay.gd")
const QuickBar := preload("res://scenes/lobby/lobby_quick_bar.gd")
const QuitButton := preload("res://scenes/lobby/lobby_quit_button.gd")
const LobbyIntro := preload("res://scenes/lobby/lobby_intro.gd")
const LanPanel := preload("res://scenes/lobby/lan_panel.gd")
const SteamPanel := preload("res://scenes/lobby/steam_panel.gd")

const MAIN_SCENE := "res://main.tscn"
const MATCH_SCENE := MAIN_SCENE

## 大厅模式卡：编号 + 标题 + 副题（第 5 张为 S19 酒馆经济局域网入口）。
const CARD_DEFINITIONS: Array = [
	["壹", "单 机 对 弈", "进入棋盘，一人推演"],
	["贰", "沙 盒 推 演", "破解棋子库 · 任意星级 · 自由摆放"],
	["叁", "局 域 网 联 机", "同网段建房 · 满二人即刻开局"],
	["肆", "S t e a m  联 机", "好友房 · 双方准备 · 房主开始"],
	["伍", "酒馆联机", "3 金起，每回合 +1 至 15"],
]
const BG_LAN_CARD_INDEX := 4

var _font: SystemFont
var _background: Control
var _title: Control
var _cards: Array = []
var _focused_card := 0
var _section_label: Label
var _section_rule: ColorRect
var _hint: Label
var _quick_bar: Control
var _footer: Control
var _quit_button: Control
var _panel_layer: Control
var _transitioning := false
var _net = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_net = get_node_or_null("/root/NetSession")
	_font = LobbyTheme.make_font()
	_build_shell()
	_build_cards()
	_build_quick_bar()
	# Godot 4.7 Control GUI 命中测试按子节点树序倒序，忽略 z_index：
	# 面板层必须排在模式卡 / 快捷条之后，否则模式卡抢走 LAN 面板按钮点击。
	move_child(_panel_layer, -1)
	_net.match_started.connect(_on_match_started)
	resized.connect(_layout)
	_layout()
	_play_entrance()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			if _panel_layer.is_open():
				_panel_layer.close_current()
				get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_F11:
			var mode := DisplayServer.window_get_mode()
			if mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			else:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_F1:
			_quick_lan_host()
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_F2:
			_quick_lan_join()
			get_viewport().set_input_as_handled()
			return

	if _panel_layer.is_open():
		return
	if event.is_action_pressed("ui_down"):
		_focus_card(_focused_card + 1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_up"):
		_focus_card(_focused_card - 1)
		get_viewport().set_input_as_handled()


func _add_fading(node: Control, node_name: String) -> Control:
	node.name = node_name
	node.modulate.a = 0.0
	add_child(node)
	return node


func _build_shell() -> void:
	_background = _add_fading(Background.new(), "LobbyBackground")
	_title = _add_fading(LobbyTitle.new(), "Title")
	_hint = LobbyTheme.make_label(_font, "↑ ↓ 选择   ·   Enter 进入   ·   Esc 返回", 11,
		Color(LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.40))
	add_child(_hint)
	_footer = _add_fading(LobbyFooter.new(), "Footer")
	_quit_button = _add_fading(QuitButton.new(), "QuitButton")
	_panel_layer = PanelLayer.new()
	_panel_layer.name = "PanelLayer"
	add_child(_panel_layer)


func _build_cards() -> void:
	_section_label = LobbyTheme.make_label(_font, "入 局", 13, Color(LobbyTheme.GOLD.darkened(0.25), 0.95))
	add_child(_section_label)
	_section_rule = LobbyTheme.make_gold_rule()
	_section_rule.color = Color(LobbyTheme.GOLD.r, LobbyTheme.GOLD.g, LobbyTheme.GOLD.b, 0.38)
	add_child(_section_rule)

	for i in CARD_DEFINITIONS.size():
		var card = ModeCard.new()
		card.name = "ModeCard%d" % i
		card.setup(i, CARD_DEFINITIONS[i][0], CARD_DEFINITIONS[i][1], CARD_DEFINITIONS[i][2], _font)
		card.pressed.connect(_on_card_pressed.bind(i))
		card.focus_entered.connect(_on_card_focused.bind(i))
		card.modulate.a = 0.0
		add_child(card)
		_cards.append(card)

	for i in _cards.size():
		var card: Button = _cards[i]
		card.focus_neighbor_top = card.get_path_to(_cards[(i - 1 + _cards.size()) % _cards.size()])
		card.focus_neighbor_bottom = card.get_path_to(_cards[(i + 1) % _cards.size()])
	_cards[0].grab_focus()


func _build_quick_bar() -> void:
	_quick_bar = _add_fading(QuickBar.new(), "QuickLanBar")
	_quick_bar.host_requested.connect(_quick_lan_host)
	_quick_bar.join_requested.connect(_quick_lan_join)


func _layout() -> void:
	var s := size
	if s.x < 2.0 or s.y < 2.0:
		return
	var ui := clampf(minf(s.x / 1600.0, s.y / 1000.0), 0.62, 2.2)
	var content_w := minf(s.x * 0.86, 1380.0 * ui)
	var content_x := (s.x - content_w) * 0.5
	var content_y := maxf(24.0 * ui, (s.y - 720.0 * ui) * 0.42)

	_title.position = Vector2(content_x + 12.0 * ui, content_y + 18.0 * ui)
	_title.call("apply_ui", ui)

	# 5 卡时略收紧卡高与行距，保证提示行、快捷联机条与底部页脚不重叠；4 卡布局保持不变。
	var compact_cards := _cards.size() >= 5
	var card_w := content_w * 0.56
	var card_h := (108.0 if compact_cards else 116.0) * ui
	var card_gap := (14.0 if compact_cards else 18.0) * ui
	var card_x := content_x + content_w - card_w
	var card_y := content_y + 52.0 * ui

	_section_label.position = Vector2(card_x, card_y - 34.0 * ui)
	_section_label.size = Vector2(120.0 * ui, 24.0 * ui)
	_section_label.add_theme_font_size_override("font_size", maxi(1, int(round(13.0 * ui))))
	_section_rule.position = Vector2(card_x + 70.0 * ui, card_y - 23.0 * ui)
	_section_rule.size = Vector2(card_w - 70.0 * ui, maxf(1.0, 1.0 * ui))

	for i in _cards.size():
		var card: Control = _cards[i]
		card.position = Vector2(card_x, card_y + i * (card_h + card_gap))
		card.size = Vector2(card_w, card_h)
		card.call("apply_ui", ui)

	var rows := float(_cards.size())
	_hint.position = Vector2(card_x, card_y + rows * (card_h + card_gap) + 8.0 * ui)
	_hint.size = Vector2(card_w, 22.0 * ui)
	_hint.add_theme_font_size_override("font_size", maxi(1, int(round(11.0 * ui))))

	_quick_bar.position = Vector2(card_x, card_y + rows * (card_h + card_gap) + 32.0 * ui)
	_quick_bar.size = Vector2(card_w, 32.0 * ui)
	_quick_bar.call("apply_ui", ui)

	_footer.position = Vector2(content_x, s.y - 100.0 * ui)
	_footer.size = Vector2(content_w, 60.0 * ui)
	_footer.call("apply_ui", ui, content_w)

	var quit_size := Vector2(156.0 * ui, 42.0 * ui)
	_quit_button.size = quit_size
	_quit_button.position = Vector2(s.x - quit_size.x - 26.0 * ui, s.y - quit_size.y - 26.0 * ui)
	_quit_button.call("apply_ui", ui)


func _play_entrance() -> void:
	LobbyIntro.play(self, _background, _title, _footer, _hint, _quick_bar, _quit_button, _cards)


func _on_card_pressed(index: int) -> void:
	if _transitioning:
		return
	match index:
		0:
			_net.leave_session()
			_clear_active_economy()
			_net.set_local_match_mode("standard")
			_transition_to(MAIN_SCENE)
		1:
			_net.leave_session()
			_clear_active_economy()
			_net.set_local_match_mode("sandbox")
			_transition_to(MAIN_SCENE)
		2:
			LanPanel.configure_mode(LanPanel.MODE_STANDARD)
			_panel_layer.open(LanPanel)
		3:
			_panel_layer.open(SteamPanel)
		BG_LAN_CARD_INDEX:
			LanPanel.configure_mode(LanPanel.MODE_BG_ECONOMY)
			_panel_layer.open(LanPanel)


## 本地模式 / 经典快捷栏不继承此前酒馆联机房间的经济 id（随 NetSession 公开状态复位）。
func _clear_active_economy() -> void:
	if _net == null:
		return
	for prop in _net.get_property_list():
		if str(prop.get("name", "")) == "active_economy_id":
			_net.set("active_economy_id", "")
			return


func _on_card_focused(index: int) -> void:
	_focused_card = index


func _focus_card(index: int) -> void:
	if _cards.is_empty():
		return
	_focused_card = wrapi(index, 0, _cards.size())
	_cards[_focused_card].grab_focus()


## F1 / F2 始终指向经典 LAN；酒馆面板已打开时原地切回经典配置后执行快捷操作。
func _classic_lan_panel() -> Control:
	if _net != null and int(_net.mode) == 0:
		_clear_active_economy()
	if _panel_layer.is_open():
		var current: Control = _panel_layer.get_panel()
		if current != null and current.get_script() == LanPanel:
			current.call("reconfigure_mode", LanPanel.MODE_STANDARD)
			return current
		return null
	LanPanel.configure_mode(LanPanel.MODE_STANDARD)
	_panel_layer.open(LanPanel)
	return _panel_layer.get_panel()


func _quick_lan_host() -> void:
	if _transitioning:
		return
	var room_name := "%s 的快速房" % _net.get_profile_name()
	var panel := _classic_lan_panel()
	if panel != null:
		panel.call("quick_host", room_name)


func _quick_lan_join() -> void:
	if _transitioning:
		return
	var panel := _classic_lan_panel()
	if panel != null:
		panel.call("quick_join_local", LanPanel.STANDARD_GAME_PORT)


func _on_match_started(_info: Dictionary) -> void:
	_transition_to(MATCH_SCENE)


## 转场统一交给 /root 上的加载层（水墨盖场 → 宣纸加载页 + 真实进度 → 墨迹揭示 → 写回 current_scene）。
## 已有加载层在跑时 start 返回 false（幂等），保持 _transitioning 不重复触发；
## 加载层取消/中止（断线 / 超时 / 场景被改走 / 加载失败）时通过回调复位 _transitioning，避免大厅卡死。
func _transition_to(path: String) -> void:
	if _transitioning:
		return
	_transitioning = true
	if not MatchLoadingOverlay.start(get_tree(), path, _on_loading_cancelled):
		_transitioning = false


func _on_loading_cancelled(reason: String) -> void:
	_transitioning = false
	if reason != "":
		push_warning("[Lobby] 转场加载已取消：%s" % reason)
