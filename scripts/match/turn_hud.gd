extends Control

## 对局顶部 HUD：右上「结束回合」按钮、回合标签、屏幕中央的回合提示横幅。
## 只负责显示与转发点击，不持有对局状态。

signal end_turn_pressed()

const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")
const UiLayers := preload("res://scripts/ui/ui_layers.gd")

const BUTTON_WIDTH := 150.0
const BUTTON_HEIGHT := 40.0
const RIGHT_MARGIN := 28.0
const BANNER_HOLD := 0.85

var _font: SystemFont
var _button: Button
var _round_label: Label
var _banner: Label
var _banner_tween: Tween
var _local_side := ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = UiLayers.TURN_HUD
	_font = LobbyTheme.make_font()
	_build()


func _build() -> void:
	_button = LobbyTheme.make_flat_button(_font)
	_button.name = "EndTurnButton"
	_button.text = "结 束 回 合"
	_button.focus_mode = Control.FOCUS_NONE
	LobbyTheme.apply_action_style(_button)
	_button.add_theme_color_override("font_color", Color(LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.86))
	_button.add_theme_color_override("font_hover_color", LobbyTheme.GOLD.darkened(0.14))
	_button.pressed.connect(func() -> void: end_turn_pressed.emit())
	add_child(_button)

	_round_label = LobbyTheme.make_label(_font, "", 13, Color(LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.62))
	_round_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_round_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_round_label)

	_banner = LobbyTheme.make_label(_font, "", 54, LobbyTheme.INK)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_banner.add_theme_color_override("font_shadow_color", Color(0.92, 0.87, 0.73, 0.30))
	_banner.add_theme_constant_override("shadow_offset_x", 2)
	_banner.add_theme_constant_override("shadow_offset_y", 3)
	# 纸色描边：横幅会压在深色棋格上，不描边会看不清。
	_banner.add_theme_color_override("font_outline_color", Color(LobbyTheme.PAPER.r, LobbyTheme.PAPER.g, LobbyTheme.PAPER.b, 0.92))
	_banner.add_theme_constant_override("outline_size", 9)
	_banner.modulate.a = 0.0
	add_child(_banner)


## 本地对局：local_side 为空表示同一屏控制双方，永远显示「你的回合」。
func set_local_side(side: String) -> void:
	_local_side = side


func set_turn(side: String, round: int) -> void:
	visible = true
	var yours := _local_side == "" or side == _local_side
	_round_label.text = "第 %d 回合 · %s" % [round, "你的回合" if yours else "对手回合"]


## 临时状态文案（例如客机已提交命令、等待房主）。
func set_status(text_value: String) -> void:
	_round_label.text = text_value


## 中央提示：淡入 → 停留 → 淡出。
func show_banner(text_value: String) -> void:
	_banner.text = text_value
	_banner.modulate.a = 0.0
	_banner.scale = Vector2(0.94, 0.94)
	if is_instance_valid(_banner_tween) and _banner_tween.is_valid():
		_banner_tween.kill()

	_banner_tween = create_tween()
	_banner_tween.tween_property(_banner, "modulate:a", 1.0, 0.22) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_banner_tween.parallel().tween_property(_banner, "scale", Vector2.ONE, 0.34) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_banner_tween.tween_interval(BANNER_HOLD)
	_banner_tween.tween_property(_banner, "modulate:a", 0.0, 0.45) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)


func show_result(winner: String) -> void:
	var text_value := "平局"
	if winner == "player":
		text_value = "玩家胜"
	elif winner == "enemy":
		text_value = "敌方胜"
	_round_label.text = "对局结束 · " + text_value
	# 胜负由结算层统一展示；这里只留小字，避免大横幅盖住最后一击/阵亡动画。
	if is_instance_valid(_banner_tween) and _banner_tween.is_valid():
		_banner_tween.kill()
	_banner.modulate.a = 0.0
	set_enabled(false)
	visible = false


func set_enabled(value: bool) -> void:
	if not is_instance_valid(_button):
		return
	_button.disabled = not value


## 屏幕尺寸 -> HUD 几何。抽成静态函数，让 main 的「ESC 设置 + 齿轮」
## 始终贴在「结束回合」按钮下方，并与按钮共用同一套缩放。
static func metrics_for(screen_size: Vector2) -> Dictionary:
	var ui := clampf(minf(screen_size.x / 1600.0, screen_size.y / 1000.0), 0.62, 2.2)
	var button_w := BUTTON_WIDTH * ui
	var button_h := BUTTON_HEIGHT * ui
	var button := Rect2(
		Vector2(screen_size.x - button_w - RIGHT_MARGIN, 22.0 * ui),
		Vector2(button_w, button_h)
	)
	var round_label := Rect2(
		Vector2(screen_size.x - 320.0 * ui - RIGHT_MARGIN, button.position.y + button_h + 4.0 * ui),
		Vector2(320.0 * ui, 20.0 * ui)
	)
	var hint_row := Rect2(
		Vector2(button.position.x, round_label.position.y + round_label.size.y + 6.0 * ui),
		Vector2(button_w, 20.0 * ui)
	)
	return {
		"ui": ui,
		"button": button,
		"round_label": round_label,
		"hint_row": hint_row,
	}


func layout_for(screen_size: Vector2) -> void:
	if not is_instance_valid(_button):
		return
	var metrics := metrics_for(screen_size)
	var ui: float = metrics["ui"]
	var button_rect: Rect2 = metrics["button"]

	_button.position = button_rect.position
	_button.size = button_rect.size
	_button.add_theme_font_size_override("font_size", maxi(1, int(round(15.0 * ui))))

	var round_rect: Rect2 = metrics["round_label"]
	_round_label.position = round_rect.position
	_round_label.size = round_rect.size
	_round_label.add_theme_font_size_override("font_size", maxi(1, int(round(13.0 * ui))))

	var banner_h := 90.0 * ui
	_banner.position = Vector2(0.0, screen_size.y * 0.5 - banner_h * 0.5)
	_banner.size = Vector2(screen_size.x, banner_h)
	_banner.pivot_offset = _banner.size * 0.5
	_banner.add_theme_font_size_override("font_size", maxi(1, int(round(54.0 * ui))))
