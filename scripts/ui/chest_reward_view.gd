extends Control

## 宝箱浮层：先显示「打开」按钮，打开后显示 1–3 张候选。
## 关闭候选浮层后不真正隐藏：留下一个带光环的「打开」按钮；
## 浮层/挡板放行 hover，左右键由 main._input 统一拦截并显示红色提示。

signal open_pressed
signal choice_pressed(index: int)
signal close_pressed
signal reopen_pressed

const CHEST_BUILD := preload("res://scripts/ui/chest_reward_build.gd")
const CHEST_LAYOUT := preload("res://scripts/ui/chest_reward_layout.gd")

var _font: Font
var _ui := 1.0
var _dim: ColorRect
var _panel: Panel
var _paper: ColorRect
var _title: Label
var _subtitle: Label
var _hint: Label
var _open_button: Button
var _close_button: Button
var _blocker: Control
var _reopen_halo = null
var _reopen_button: Button
var _cards_root: Control
var _cards: Array = []
var _mode := ""
var _shown := false
var _tween: Tween
var _card_tween: Tween
var _reopen_pulse_tween: Tween
var _layout = null


func setup(font: Font) -> void:
	_font = font
	_layout = CHEST_LAYOUT.new()
	_layout.setup(self)
	_build()


func _build() -> void:
	CHEST_BUILD.build(self)


func show_prompt(rarity: int) -> void:
	if _panel == null:
		return
	_mode = "prompt"
	_shown = true
	visible = true
	modulate.a = 1.0
	_set_panel_visible(true)
	_title.text = "宝 箱"
	_subtitle.text = "稀有度 %s" % _rarity_text(int(rarity))
	_hint.text = "打 开 后 必 须 选 择 一 项 奖 励"
	_open_button.visible = true
	_close_button.visible = true
	for card in _cards:
		card.visible = false
	_layout_local()
	_play_reveal(false)


func show_choices(rarity: int, choices: Array, pieces: Dictionary) -> void:
	if _panel == null:
		return
	_mode = "choices"
	_shown = true
	visible = true
	modulate.a = 1.0
	_set_panel_visible(true)
	_title.text = "宝 箱"
	_subtitle.text = "稀有度 %s · 选 择 一 枚" % _rarity_text(int(rarity))
	_hint.text = "点 击 一 张 牌 选 取"
	_open_button.visible = false
	_close_button.visible = true
	for i in _cards.size():
		var card = _cards[i]
		if i >= choices.size():
			card.visible = false
			continue
		var piece_id := str(choices[i])
		var piece: Dictionary = pieces.get(piece_id, {})
		card.visible = true
		card.set_piece_full(
			_piece_name(piece, piece_id),
			"稀有度 %s · 1 星" % _rarity_text(int(piece.get("rarity", rarity))),
			"取",
			"宝",
			piece,
			_faction_color(piece)
		)
	_layout_local()
	_play_reveal(true)


## 关闭候选浮层后：保留全屏挡板 + 带光环的「打开」按钮，提示必须先选奖励。
func show_reopen() -> void:
	if _panel == null:
		return
	_mode = "reopen"
	_shown = true
	visible = true
	# 放行鼠标移动，让棋盘/商店等 hover 继续工作；左右键由 main._input 拦截。
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	modulate.a = 1.0
	_kill_tweens()
	_panel.visible = false
	_dim.visible = false
	_blocker.visible = true
	_reopen_button.visible = true
	_reopen_button.scale = Vector2.ONE
	_reopen_halo.set_active(true)
	_layout_local()
	if is_instance_valid(_reopen_button) and _reopen_button.is_inside_tree():
		_reopen_button.grab_focus()


func hide_overlay() -> void:
	_shown = false
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_kill_tweens()
	_dim.visible = false
	_panel.visible = false
	_blocker.visible = false
	_reopen_button.visible = false
	_reopen_halo.set_active(false)


func is_showing() -> bool:
	return _shown


func mode() -> String:
	return _mode


## 常驻「打开」按钮的全局矩形；main 用它判断点击是否放行给按钮。
func reopen_button_global_rect() -> Rect2:
	if is_instance_valid(_reopen_button) and _reopen_button.visible:
		return _reopen_button.get_global_rect()
	return Rect2()


## 玩家在挡板上点击（试图操作棋子/商店/结束回合等）时，让「打开」按钮再弹一下。
func pulse_reopen() -> void:
	if not _shown or _mode != "reopen" or not is_instance_valid(_reopen_button):
		return
	if is_instance_valid(_reopen_pulse_tween) and _reopen_pulse_tween.is_valid():
		_reopen_pulse_tween.kill()
	_reopen_button.pivot_offset = _reopen_button.size * 0.5
	_reopen_button.scale = Vector2.ONE
	_reopen_pulse_tween = create_tween()
	_reopen_pulse_tween.tween_property(_reopen_button, "scale", Vector2(1.07, 1.07), 0.11) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_reopen_pulse_tween.tween_property(_reopen_button, "scale", Vector2.ONE, 0.22) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## 选中的候选卡中心（全局坐标）；不可用时退回浮层面板中心。
func choice_global_center(index: int) -> Vector2:
	if index >= 0 and index < _cards.size() and _cards[index].visible:
		return _cards[index].get_global_rect().get_center()
	if is_instance_valid(_panel):
		return _panel.get_global_rect().get_center()
	return get_global_rect().get_center()


## 候选卡尺寸；不可用时给一个合理的默认值。
func choice_card_size(index: int) -> Vector2:
	if index >= 0 and index < _cards.size() and _cards[index].visible:
		return _cards[index].size
	return Vector2(320.0, 140.0)


func layout_for(screen_size: Vector2, ui: float) -> void:
	_ui = maxf(0.5, ui)
	size = screen_size
	_layout_local()


func _set_panel_visible(value: bool) -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP if value else Control.MOUSE_FILTER_IGNORE
	_dim.visible = value
	_panel.visible = value
	_blocker.visible = false
	_reopen_button.visible = false
	_reopen_halo.set_active(false)


func _kill_tweens() -> void:
	if is_instance_valid(_tween) and _tween.is_valid():
		_tween.kill()
	if is_instance_valid(_card_tween) and _card_tween.is_valid():
		_card_tween.kill()
	if is_instance_valid(_reopen_pulse_tween) and _reopen_pulse_tween.is_valid():
		_reopen_pulse_tween.kill()
	if is_instance_valid(_reopen_button):
		_reopen_button.scale = Vector2.ONE


func _layout_local() -> void:
	_layout.layout_local()


func _play_reveal(with_cards: bool) -> void:
	if is_instance_valid(_tween) and _tween.is_valid():
		_tween.kill()
	modulate.a = 0.0
	_panel.scale = Vector2(0.96, 0.96)
	_tween = create_tween()
	_tween.set_parallel(true)
	_tween.tween_property(self, "modulate:a", 1.0, 0.16)
	_tween.tween_property(_panel, "scale", Vector2.ONE, 0.22) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if not with_cards:
		return
	if is_instance_valid(_card_tween) and _card_tween.is_valid():
		_card_tween.kill()
	var visible_cards: Array = []
	for card in _cards:
		if card.visible:
			visible_cards.append(card)
	for i in visible_cards.size():
		var card = visible_cards[i]
		card.modulate.a = 0.0
		card.scale = Vector2(0.92, 0.92)
		card.pivot_offset = card.size * 0.5
	_card_tween = create_tween()
	for i in visible_cards.size():
		_card_tween.tween_interval(0.07 if i > 0 else 0.0)
		var card = visible_cards[i]
		_card_tween.set_parallel(true)
		_card_tween.tween_property(card, "modulate:a", 1.0, 0.18)
		_card_tween.tween_property(card, "scale", Vector2.ONE, 0.22) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_card_tween.set_parallel(false)


func _piece_name(piece: Dictionary, fallback_id: String) -> String:
	var key := str(piece.get("name_key", ""))
	if key != "":
		var translated := tr(key)
		if translated != "" and translated != key:
			return translated
	return fallback_id


func _faction_color(piece: Dictionary) -> Color:
	var config = get_node_or_null("/root/ConfigDB") if is_inside_tree() else null
	var faction_id := str(piece.get("faction", ""))
	if config != null and config.factions.has(faction_id):
		var text := str(config.factions[faction_id].get("color", ""))
		if Color.html_is_valid(text):
			return Color(text)
	return Color("#3f493f")


func _rarity_text(rarity: int) -> String:
	return ["", "壹", "贰", "叁", "肆", "伍"][clampi(rarity, 1, 5)]
