extends Control

## 对局结算层：一轴水墨立轴，胜/负/平 + 再来一局 + 返回大厅。
## 只做展示和按钮信号，不直接改对局状态；重赛由 main / turn flow 处理。
## 节点搭建在 match_result_build.gd，文案在 match_result_text.gd。

signal rematch_pressed()
signal return_pressed()

const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")
const UiLayers := preload("res://scripts/ui/ui_layers.gd")
const MATCH_RESULT_BUILD := preload("res://scripts/ui/match_result_build.gd")
const MATCH_RESULT_TEXT := preload("res://scripts/ui/match_result_text.gd")

const PANEL_WIDTH := 660.0
const PANEL_HEIGHT := 446.0

var _font: SystemFont
var _dim: ColorRect
var _scroll: Control
var _shadow: Panel
var _paper: ColorRect
var _frame_outer: Panel
var _frame_inner: Panel
var _top_roller: Panel
var _bottom_roller: Panel
var _roller_caps: Array[Panel] = []
var _watermark: Label
var _side_text: Label
var _side_rule: ColorRect
var _seal: Panel
var _seal_label: Label
var _title: Label
var _divider: ColorRect
var _divider_dot: Panel
var _subtitle: Label
var _status: Label
var _button_rule: ColorRect
var _rematch_button: Button
var _return_button: Button
var _showing := false
var _tween: Tween


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = UiLayers.MATCH_RESULT
	_font = LobbyTheme.make_font()
	_build()
	visible = false


func _build() -> void:
	var refs: Dictionary = MATCH_RESULT_BUILD.build(self, _font)
	_dim = refs["dim"]
	_scroll = refs["scroll"]
	_shadow = refs["shadow"]
	_paper = refs["paper"]
	_frame_outer = refs["frame_outer"]
	_frame_inner = refs["frame_inner"]
	_top_roller = refs["top_roller"]
	_bottom_roller = refs["bottom_roller"]
	_roller_caps.assign(refs["roller_caps"])
	_watermark = refs["watermark"]
	_side_text = refs["side_text"]
	_side_rule = refs["side_rule"]
	_seal = refs["seal"]
	_seal_label = refs["seal_label"]
	_title = refs["title"]
	_divider = refs["divider"]
	_divider_dot = refs["divider_dot"]
	_subtitle = refs["subtitle"]
	_status = refs["status"]
	_button_rule = refs["button_rule"]
	_rematch_button = refs["rematch_button"]
	_return_button = refs["return_button"]


func is_showing() -> bool:
	return _showing


func show_result(data: Dictionary) -> void:
	var winner := str(data.get("winner", ""))
	var online := bool(data.get("online", false))
	var local_side := str(data.get("local_side", "player"))
	var round_value := int(data.get("round", 1))
	var max_rounds := int(data.get("max_rounds", 30))
	var mark := MATCH_RESULT_TEXT.mark(winner, online, local_side)

	_title.text = MATCH_RESULT_TEXT.title(winner, online, local_side)
	_subtitle.text = MATCH_RESULT_TEXT.subtitle(winner, round_value, max_rounds)
	_watermark.text = mark
	_seal_label.text = mark
	_side_text.text = "胜\n负\n已\n分" if winner != "draw" else "胜\n负\n未\n分"
	_status.text = ""
	_rematch_button.text = "再 来 一 局"
	_rematch_button.disabled = false
	_showing = true
	visible = true
	_play_entrance()
	_rematch_button.grab_focus()


func hide_result() -> void:
	_showing = false
	visible = false
	_status.text = ""
	modulate.a = 1.0
	if is_instance_valid(_scroll):
		_scroll.scale = Vector2.ONE
	if is_instance_valid(_tween) and _tween.is_valid():
		_tween.kill()


func set_rematch_status(status: Dictionary) -> void:
	if not _showing:
		return
	if status.has("error"):
		_status.text = str(status.get("error", "重赛失败"))
		_rematch_button.disabled = false
		_rematch_button.text = "再 来 一 局"
		return

	var local_want := bool(status.get("local_want", false))
	var remote_want := bool(status.get("remote_want", false))
	_rematch_button.disabled = local_want
	_rematch_button.text = "已 准 备" if local_want else "再 来 一 局"
	if local_want and remote_want:
		_status.text = "双方已准备，正在开始…"
	elif local_want:
		_status.text = "已准备 · 等待对手"
	elif remote_want:
		_status.text = "对手已准备"
	else:
		_status.text = ""


func _play_entrance() -> void:
	modulate.a = 0.0
	_scroll.scale = Vector2(0.955, 0.955)
	_scroll.pivot_offset = _scroll.size * 0.5
	if is_instance_valid(_tween) and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.set_parallel(true)
	_tween.tween_property(self, "modulate:a", 1.0, 0.28) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_scroll, "scale", Vector2.ONE, 0.42) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func layout_for(screen_size: Vector2) -> void:
	if not is_instance_valid(_scroll):
		return
	var ui := clampf(minf(screen_size.x / 1600.0, screen_size.y / 1000.0), 0.62, 2.2)
	var panel_size := Vector2(
		minf(PANEL_WIDTH * ui, screen_size.x * 0.88),
		minf(PANEL_HEIGHT * ui, screen_size.y * 0.82)
	)
	var panel_w := panel_size.x
	var panel_h := panel_size.y

	_scroll.position = (screen_size - panel_size) * 0.5
	_scroll.size = panel_size
	_scroll.pivot_offset = panel_size * 0.5

	_shadow.position = Vector2.ZERO
	_shadow.size = panel_size
	_paper.position = Vector2.ZERO
	_paper.size = panel_size

	var inset := 10.0 * ui
	_frame_outer.position = Vector2(inset, inset)
	_frame_outer.size = panel_size - Vector2(inset, inset) * 2.0
	_frame_inner.position = Vector2(inset * 2.0, inset * 2.0)
	_frame_inner.size = panel_size - Vector2(inset * 4.0, inset * 4.0)

	var roller_w := panel_w + 40.0 * ui
	var roller_h := 13.0 * ui
	_top_roller.position = Vector2(-20.0 * ui, -19.0 * ui)
	_top_roller.size = Vector2(roller_w, roller_h)
	_bottom_roller.position = Vector2(-20.0 * ui, panel_h + 6.0 * ui)
	_bottom_roller.size = Vector2(roller_w, roller_h)

	var cap_size := Vector2(5.0 * ui, 21.0 * ui)
	var cap_y := [-23.0 * ui, panel_h + 2.0 * ui]
	for i in _roller_caps.size():
		var cap := _roller_caps[i]
		var cap_row := 0 if i < 2 else 1
		cap.size = cap_size
		cap.position = Vector2(
			-22.0 * ui if i % 2 == 0 else panel_w + 17.0 * ui,
			cap_y[cap_row]
		)

	_watermark.position = Vector2(-10.0 * ui, 12.0 * ui)
	_watermark.size = Vector2(panel_w + 20.0 * ui, panel_h * 0.58)
	_watermark.pivot_offset = _watermark.size * 0.5
	_watermark.add_theme_font_size_override(
		"font_size", maxi(1, int(round(minf(300.0 * ui, panel_h * 0.56))))
	)

	_side_rule.position = Vector2(54.0 * ui, panel_h * 0.12)
	_side_rule.size = Vector2(1.0 * ui, panel_h * 0.34)
	_side_text.position = Vector2(22.0 * ui, panel_h * 0.12)
	_side_text.size = Vector2(28.0 * ui, panel_h * 0.34)
	_side_text.add_theme_font_size_override(
		"font_size", maxi(1, int(round(13.0 * ui)))
	)

	var seal_size := 58.0 * ui
	_seal.position = Vector2(panel_w - seal_size - 32.0 * ui, panel_h * 0.105)
	_seal.size = Vector2(seal_size, seal_size)
	_seal.pivot_offset = Vector2(seal_size, seal_size) * 0.5
	_seal.rotation = deg_to_rad(-5.0)
	_seal_label.position = Vector2.ZERO
	_seal_label.size = _seal.size
	_seal_label.add_theme_font_size_override(
		"font_size", maxi(1, int(round(24.0 * ui)))
	)

	_title.position = Vector2(70.0 * ui, panel_h * 0.065)
	_title.size = Vector2(
		panel_w - 70.0 * ui - seal_size - 42.0 * ui,
		panel_h * 0.22
	)
	_title.add_theme_font_size_override(
		"font_size", maxi(1, int(round(minf(64.0 * ui, panel_h * 0.17))))
	)

	var rule_w := minf(220.0 * ui, panel_w * 0.42)
	_divider.position = Vector2((panel_w - rule_w) * 0.5, panel_h * 0.335)
	_divider.size = Vector2(rule_w, 1.0 * ui)
	_divider_dot.size = Vector2(7.0 * ui, 7.0 * ui)
	_divider_dot.pivot_offset = _divider_dot.size * 0.5
	_divider_dot.position = Vector2(
		panel_w * 0.5 - _divider_dot.size.x * 0.5,
		panel_h * 0.335 - _divider_dot.size.y * 0.5 + 0.5 * ui
	)

	_subtitle.position = Vector2(0.0, panel_h * 0.365)
	_subtitle.size = Vector2(panel_w, panel_h * 0.065)
	_subtitle.add_theme_font_size_override(
		"font_size", maxi(1, int(round(16.0 * ui)))
	)

	_status.position = Vector2(0.0, panel_h * 0.435)
	_status.size = Vector2(panel_w, panel_h * 0.06)
	_status.add_theme_font_size_override(
		"font_size", maxi(1, int(round(13.0 * ui)))
	)

	var button_w := 190.0 * ui
	var button_h := clampf(44.0 * ui, 34.0, 64.0)
	var gap := 20.0 * ui
	_button_rule.position = Vector2(
		(panel_w - minf(300.0 * ui, panel_w * 0.5)) * 0.5,
		panel_h * 0.715
	)
	_button_rule.size = Vector2(minf(300.0 * ui, panel_w * 0.5), 1.0 * ui)

	var buttons_y := panel_h * 0.775
	_rematch_button.position = Vector2(panel_w * 0.5 - button_w - gap * 0.5, buttons_y)
	_rematch_button.size = Vector2(button_w, button_h)
	_rematch_button.add_theme_font_size_override(
		"font_size", maxi(1, int(round(15.0 * ui)))
	)

	_return_button.position = Vector2(panel_w * 0.5 + gap * 0.5, buttons_y)
	_return_button.size = Vector2(button_w, button_h)
	_return_button.add_theme_font_size_override(
		"font_size", maxi(1, int(round(15.0 * ui)))
	)
