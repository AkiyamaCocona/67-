extends Control

## 商店单个货位：默认显示「虚位」，等商店逻辑接入后在这里放棋子图标/名称/费用。
## 只负责外观与点击转发，不持有商店规则或玩家金币。

signal pressed(index: int)
signal drag_started(index: int)
## 指针进入/离开货位：介绍框等被动提示层用。
signal hovered(index: int)
signal unhovered(index: int)

const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")
const ShopStyle := preload("res://scripts/shop/shop_style.gd")
const PIECE_VIEW_SCRIPT := preload("res://scripts/art/piece_view.gd")

const SLOT_INDEX_CHARS := ["壹", "贰", "叁", "肆", "伍"]

var _index := 0
var _ui := 1.0
var _font: Font
var _built := false

var _card: Panel
var _art: Control
var _disc: Panel
var _cost_seal: Panel
var _disc_label: Label
var _name_label: Label
var _sub_label: Label
var _index_label: Label
var _hover: Panel
var _hit: Control
var _interactive := true
var _hover_only := false
var _hovering := false
## 货位上是否有真实棋子；有棋子时关掉原生 tooltip，改由介绍框显示详情。
var _has_piece := false

const DEFAULT_DRAG_TOOLTIP := "按住左键拖到友方区域（最下两行）或备战席"
const CHEST_LOCK_TOOLTIP := "请先选择宝箱中的奖励"


func setup(index: int, font: Font) -> void:
	_index = index
	_font = font
	_build()


func _build() -> void:
	if _built:
		return
	_built = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_card = Panel.new()
	_card.name = "Card"
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_theme_stylebox_override("panel", ShopStyle.make_card_style())
	add_child(_card)

	_art = PIECE_VIEW_SCRIPT.new()
	_art.name = "PieceBanner"
	_art.setup({}, Color("#3f493f"), "", PIECE_VIEW_SCRIPT.Mode.BANNER)
	_art.set_interactive(false)
	_art.visible = false
	_card.add_child(_art)

	_disc = Panel.new()
	_disc.name = "Disc"
	_disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_disc.add_theme_stylebox_override("panel", ShopStyle.make_disc_style())
	_card.add_child(_disc)

	_disc_label = LobbyTheme.make_label(_font, "虚", 14, ShopStyle.ink(0.40))
	_disc_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_disc_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_disc.add_child(_disc_label)

	_name_label = LobbyTheme.make_label(_font, "虚 位", 14, ShopStyle.ink(0.72))
	_name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_card.add_child(_name_label)

	_sub_label = LobbyTheme.make_label(_font, "待 刷 新", 10, ShopStyle.ink(0.34))
	_sub_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_card.add_child(_sub_label)

	_cost_seal = Panel.new()
	_cost_seal.name = "CostSeal"
	_cost_seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cost_seal.visible = false
	_cost_seal.add_theme_stylebox_override("panel", ShopStyle.make_seal_style())
	_card.add_child(_cost_seal)

	_index_label = LobbyTheme.make_label(_font, _slot_char(), 10, ShopStyle.gold(0.72))
	_index_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_index_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_card.add_child(_index_label)

	# 透明点击层：hover 给一点金色纸光，不改变货位内容。
	# 用普通 Control 而不是 Button：拖拽松手会被拖拽层消费，Button 会一直
	# 停留在“按住”状态，导致下一次按下不再触发 button_down。
	_hover = Panel.new()
	_hover.name = "HoverGlow"
	_hover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hover.visible = false
	_hover.add_theme_stylebox_override("panel", ShopStyle.make_hover_style())
	_card.add_child(_hover)

	_hit = Control.new()
	_hit.name = "Hit"
	_hit.mouse_filter = Control.MOUSE_FILTER_STOP
	_hit.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_hit.tooltip_text = DEFAULT_DRAG_TOOLTIP
	_hit.gui_input.connect(_on_hit_input)
	_hit.mouse_entered.connect(_on_hit_mouse_entered)
	_hit.mouse_exited.connect(_on_hit_mouse_exited)
	add_child(_hit)


func _on_hit_input(event: InputEvent) -> void:
	if not _interactive:
		return
	if not (event is InputEventMouseButton) or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if event.pressed:
		_hover.visible = true
		drag_started.emit(_index)
	else:
		_hover.visible = _hovering
		pressed.emit(_index)
	accept_event()


func _on_hit_mouse_entered() -> void:
	_hovering = true
	hovered.emit(_index)
	if _interactive or _hover_only:
		_hover.visible = true


func _on_hit_mouse_exited() -> void:
	_hovering = false
	unhovered.emit(_index)
	_hover.visible = false


## 未来接入具体棋子时使用；当前只保留确定性入口。
func set_piece(display_name: String, subtitle: String, cost_text: String, disc_text := "货") -> void:
	if not _built:
		return
	_name_label.text = display_name
	_sub_label.text = subtitle
	_index_label.text = cost_text
	_disc_label.text = disc_text


## 带矢量宽卡的货位；piece 为空时退回「虚位」样式。
func set_piece_full(
	display_name: String,
	subtitle: String,
	cost_text: String,
	disc_text: String,
	piece: Dictionary,
	faction_color: Color
) -> void:
	set_piece(display_name, subtitle, cost_text, disc_text)
	if not _built:
		return
	_has_piece = not piece.is_empty()
	_art.setup(piece, faction_color, "", PIECE_VIEW_SCRIPT.Mode.BANNER)
	_art.visible = not piece.is_empty()
	_disc.visible = piece.is_empty()
	_cost_seal.visible = not piece.is_empty()
	_index_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if not piece.is_empty() else HORIZONTAL_ALIGNMENT_RIGHT
	_index_label.add_theme_color_override(
		"font_color",
		Color(0.96, 0.90, 0.76, 0.98) if not piece.is_empty() else ShopStyle.gold(0.72)
	)
	_update_hit_state()


func set_empty(label := "虚 位", subtitle := "待 刷 新", disc := "虚") -> void:
	if not _built:
		return
	_has_piece = false
	_name_label.text = label
	_sub_label.text = subtitle
	_index_label.text = _slot_char()
	_disc_label.text = disc
	_art.setup({}, Color("#3f493f"), "", PIECE_VIEW_SCRIPT.Mode.BANNER)
	_art.visible = false
	_disc.visible = true
	_cost_seal.visible = false
	_index_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_index_label.add_theme_color_override("font_color", ShopStyle.gold(0.72))
	_update_hit_state()


func set_sold_out() -> void:
	# 已购买的空货位与池中暂时无货都用这个样式；下次回合开始会自动补货。
	set_empty("空 位", "下 回 合 补 货", "空")


func set_hit_tooltip(text: String) -> void:
	if is_instance_valid(_hit):
		_hit.tooltip_text = text


func set_interactive(value: bool) -> void:
	if not is_instance_valid(_hit):
		return
	_interactive = value
	_update_hit_state()


## 宝箱强制选择期间：保留 hover 金光与提示，但不允许拖拽/点击。
func set_hover_only(value: bool) -> void:
	if not is_instance_valid(_hit):
		return
	_hover_only = value
	_update_hit_state()


func _update_hit_state() -> void:
	if not is_instance_valid(_hit):
		return
	var enabled := _interactive or _hover_only
	_hit.mouse_filter = Control.MOUSE_FILTER_STOP if enabled else Control.MOUSE_FILTER_IGNORE
	_hit.mouse_default_cursor_shape = (
		Control.CURSOR_POINTING_HAND if enabled else Control.CURSOR_ARROW
	)
	# 有真实棋子时由介绍框负责详情，关掉原生 tooltip 避免两层提示叠在一起。
	var tooltip := DEFAULT_DRAG_TOOLTIP
	if _has_piece:
		tooltip = ""
	elif not _interactive and _hover_only:
		tooltip = CHEST_LOCK_TOOLTIP
	_hit.tooltip_text = tooltip
	if not enabled:
		_hover.visible = false
	elif _hovering:
		_hover.visible = true


func layout_for(rect_size: Vector2, ui: float) -> void:
	_ui = ui
	size = rect_size
	_card.position = Vector2.ZERO
	_card.size = rect_size

	var h := rect_size.y
	var pad := 8.0 * ui
	var disc_size := clampf(minf(h - pad * 2.0, 34.0 * ui), 20.0 * ui, 42.0 * ui)
	_disc.position = Vector2(pad, (h - disc_size) * 0.5)
	_disc.size = Vector2(disc_size, disc_size)
	_disc_label.add_theme_font_size_override("font_size", maxi(12, int(round(14.0 * ui))))

	_art.position = Vector2.ZERO
	_art.size = rect_size

	var text_x := _disc.position.x + disc_size + 10.0 * ui
	if _art.visible:
		# 宽卡左侧是徽记圆牌 + 金线，文字从金线右侧开始。
		text_x = maxf(text_x, h * 1.34)
	var text_w := rect_size.x - text_x - 50.0 * ui
	_name_label.position = Vector2(text_x, h * 0.14)
	_name_label.size = Vector2(text_w, h * 0.44)
	_name_label.add_theme_font_size_override("font_size", maxi(12, int(round(14.0 * ui))))

	_sub_label.position = Vector2(text_x, h * 0.55)
	_sub_label.size = Vector2(text_w, h * 0.34)
	_sub_label.add_theme_font_size_override("font_size", maxi(9, int(round(10.0 * ui))))

	_index_label.position = Vector2(rect_size.x - 48.0 * ui, 0.0)
	_index_label.size = Vector2(40.0 * ui, h)
	_index_label.add_theme_font_size_override("font_size", maxi(9, int(round(10.0 * ui))))

	if is_instance_valid(_cost_seal):
		var seal_size := minf(h * 0.62, 34.0 * ui)
		_cost_seal.size = Vector2(seal_size, seal_size)
		_cost_seal.position = Vector2(
			rect_size.x - seal_size - 6.0 * ui,
			(h - seal_size) * 0.5
		)
		if _cost_seal.visible:
			_index_label.position = _cost_seal.position
			_index_label.size = _cost_seal.size

	_hit.position = Vector2.ZERO
	_hit.size = rect_size
	_hover.position = Vector2.ZERO
	_hover.size = rect_size


func _slot_char() -> String:
	if _index >= 0 and _index < SLOT_INDEX_CHARS.size():
		return String(SLOT_INDEX_CHARS[_index])
	return str(_index + 1)
