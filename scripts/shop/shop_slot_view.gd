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
const PIECE_ART_SCRIM := preload("res://scripts/art/piece_art_shop_scrim.gd")

const SLOT_INDEX_CHARS := ["壹", "贰", "叁", "肆", "伍"]

## 货位文字放大加粗（相对 ui 的逻辑字号；旧值：名称 14 / 副标题 10 / 价格 10）。
const NAME_FONT_SIZE := 18.0
const SUB_FONT_SIZE := 13.0
const COST_FONT_SIZE := 14.0
const DISC_FONT_SIZE := 16.0
## FontVariation 描边加粗量：仿宋笔画偏细，轻加粗保持清晰笔画
## （沿用 LobbyTheme.FANG_SONG_EMBOLDEN，比旧楷体 0.75 细一点）。
const BOLD_EMBOLDEN := LobbyTheme.FANG_SONG_EMBOLDEN
## 宽卡文字起点 / 卡高（与 PieceArt.SHOP_TEXT_X 保持一致，避开圆牌与月牙框；
## 2026-12-17 圆牌半径 0.62h、圆心 0.82h、轮廓 0.678h / 分隔线 1.558h 后，文字列保持 1.63h）。
const TEXT_X_RATIO := 1.63
## 文字列预留的右内边距 / ui（给朱砂价格牌留位，避开价格牌 + 右侧 3ui 边距；46 → 43）。
const TEXT_RIGHT_PAD := 43.0
## 朱砂价格牌距卡片左右缘的边距 / ui（6 → 4 → 3）。
const SEAL_RIGHT_MARGIN := 3.0
## 朱砂价格牌最大边长 / ui（38 → 36，腾出文字列宽度且保持 3ui 以上间距）。
const SEAL_MAX_SIZE := 36.0

var _index := 0
var _ui := 1.0
var _font: Font
var _bold_font: Font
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
## 该货位是否左右镜像（仅第 2/4 格；空位/售罄与宝箱候选卡不镜像）。
var _banner_mirror := false

const CHEST_LOCK_TOOLTIP := "请先选择宝箱中的奖励"


func setup(index: int, font: Font) -> void:
	_index = index
	_font = font
	_bold_font = _make_bold_font(font)
	_build()


func _make_bold_font(base: Font) -> Font:
	var bold := FontVariation.new()
	bold.base_font = base
	bold.variation_embolden = BOLD_EMBOLDEN
	return bold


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

	_disc_label = LobbyTheme.make_label(_bold_font, "虚", int(DISC_FONT_SIZE), ShopStyle.ink(0.56))
	_disc_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_disc_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_disc.add_child(_disc_label)

	_name_label = LobbyTheme.make_label(
		_bold_font, "虚 位", int(NAME_FONT_SIZE), ShopStyle.ink(0.92)
	)
	_name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# 裁到标签盒宽，避免 Label 最小尺寸按旧字号钳宽后向右溢出（镜像格右对齐时尤其
	# 会越过文字盒右缘压到分隔线/月牙），盒宽本身已按 13px/11px 保底字号算足。
	_name_label.clip_text = true
	_card.add_child(_name_label)

	_sub_label = LobbyTheme.make_label(
		_bold_font, "待 刷 新", int(SUB_FONT_SIZE), ShopStyle.ink(0.72)
	)
	_sub_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_sub_label.clip_text = true
	_card.add_child(_sub_label)

	_cost_seal = Panel.new()
	_cost_seal.name = "CostSeal"
	_cost_seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cost_seal.visible = false
	_cost_seal.add_theme_stylebox_override("panel", ShopStyle.make_seal_style())
	_card.add_child(_cost_seal)

	_index_label = LobbyTheme.make_label(
		_bold_font, _slot_char(), int(COST_FONT_SIZE), ShopStyle.gold(0.82)
	)
	_index_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_index_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_index_label.clip_text = true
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
	_apply_card_chrome(piece.is_empty())
	_disc.visible = piece.is_empty()
	_cost_seal.visible = not piece.is_empty()
	_index_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if not piece.is_empty() else HORIZONTAL_ALIGNMENT_RIGHT
	_index_label.add_theme_color_override(
		"font_color",
		Color(0.96, 0.90, 0.76, 0.98) if not piece.is_empty() else ShopStyle.gold(0.72)
	)
	_sync_banner_mirror()
	_relayout_if_ready()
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
	_apply_card_chrome(true)
	_disc.visible = true
	_cost_seal.visible = false
	_index_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_index_label.add_theme_color_override("font_color", ShopStyle.gold(0.72))
	_sync_banner_mirror()
	_relayout_if_ready()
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
	# 有真实棋子时由介绍框负责详情，关掉原生 tooltip 避免两层提示叠在一起；
	# 空货位没有可拖的棋子，也不显示拖拽提示（否则棋子买走后货位会留下误导性提示）。
	var tooltip := ""
	if not _has_piece and not _interactive and _hover_only:
		tooltip = CHEST_LOCK_TOOLTIP
	_hit.tooltip_text = tooltip
	if not enabled:
		_hover.visible = false
	elif _hovering:
		_hover.visible = true


## 货位是否左右镜像（仅第 2/4 格）；空位/售罄与宝箱候选卡保持原向。
func set_banner_mirror(value: bool) -> void:
	if _banner_mirror == value:
		return
	_banner_mirror = value
	_sync_banner_mirror()
	_relayout_if_ready()


## 只有镜像格且有棋子时，宽卡几何才镜像；空位/售罄一律恢复原向。
func _is_mirrored_layout() -> bool:
	return _banner_mirror and _has_piece


func _sync_banner_mirror() -> void:
	if is_instance_valid(_art):
		_art.set_banner_mirrored(_is_mirrored_layout())


## 真实主场景里 set_slots 刷新内容时不重跑面板 layout；已有尺寸时随状态重排一次，
## 避免镜像格从有棋子切到空位/售罄后残留右对齐与贴左价格牌位置。
func _relayout_if_ready() -> void:
	if size.x > 0.0 and size.y > 0.0:
		layout_for(size, _ui)


## 有棋子的宽卡用月牙描边，底板/hover 不再画直边框；空位保留原有圆角金框。
func _apply_card_chrome(show_border: bool) -> void:
	if not is_instance_valid(_card):
		return
	_card.add_theme_stylebox_override("panel", ShopStyle.make_card_style(show_border))
	if is_instance_valid(_hover):
		_hover.add_theme_stylebox_override("panel", ShopStyle.make_hover_style(0.10, show_border))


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
	_disc_label.add_theme_font_size_override(
		"font_size", maxi(12, int(round(DISC_FONT_SIZE * ui)))
	)

	_art.position = Vector2.ZERO
	_art.size = rect_size

	# 有棋子时底板与 hover 的直边框交给月牙描边，只在空位保留底板金框。
	_apply_card_chrome(not _has_piece)

	var mirrored := _is_mirrored_layout()
	_sync_banner_mirror()

	var text_x := _disc.position.x + disc_size + 10.0 * ui
	if _art.visible:
		# 宽卡左侧是徽记圆牌 + 金线，文字从金线右侧开始。
		text_x = maxf(text_x, h * TEXT_X_RATIO)
	var text_w := rect_size.x - text_x - TEXT_RIGHT_PAD * ui
	# 镜像格：文字盒宽不变、整体移到卡片左侧（左缘 TEXT_RIGHT_PAD*ui，右缘 w - 1.63h），
	# 名称/副题右对齐贴向圆牌一侧；空位/售罄每次显式恢复左对齐与原位置。
	var text_box_x := rect_size.x - text_x - text_w if mirrored else text_x
	var text_align := (
		HORIZONTAL_ALIGNMENT_RIGHT if mirrored else HORIZONTAL_ALIGNMENT_LEFT
	)
	# 先应用字号再设置盒宽：避免 Label 最小尺寸按旧字号钳宽，挤到镜像/价格牌一侧。
	_name_label.add_theme_font_size_override(
		"font_size", maxi(13, int(round(NAME_FONT_SIZE * ui)))
	)
	_name_label.position = Vector2(text_box_x, h * 0.13)
	_name_label.size = Vector2(text_w, h * 0.44)
	_name_label.horizontal_alignment = text_align

	_sub_label.add_theme_font_size_override(
		"font_size", maxi(11, int(round(SUB_FONT_SIZE * ui)))
	)
	_sub_label.position = Vector2(text_box_x, h * 0.56)
	_sub_label.size = Vector2(text_w, h * 0.34)
	_sub_label.horizontal_alignment = text_align
	_sync_banner_text_band(h, text_box_x, text_w, mirrored)

	_index_label.add_theme_font_size_override(
		"font_size", maxi(11, int(round(COST_FONT_SIZE * ui)))
	)
	_index_label.position = Vector2(rect_size.x - 48.0 * ui, 0.0)
	_index_label.size = Vector2(40.0 * ui, h)
	_index_label.horizontal_alignment = (
		HORIZONTAL_ALIGNMENT_CENTER
		if (is_instance_valid(_cost_seal) and _cost_seal.visible)
		else HORIZONTAL_ALIGNMENT_RIGHT
	)

	if is_instance_valid(_cost_seal):
		var seal_size := minf(h * 0.62, SEAL_MAX_SIZE * ui)
		_cost_seal.size = Vector2(seal_size, seal_size)
		# 镜像格朱砂价格牌贴卡片左侧 SEAL_RIGHT_MARGIN*ui（y/尺寸不变）。
		var seal_x := (
			SEAL_RIGHT_MARGIN * ui if mirrored
			else rect_size.x - seal_size - SEAL_RIGHT_MARGIN * ui
		)
		_cost_seal.position = Vector2(seal_x, (h - seal_size) * 0.5)
		if _cost_seal.visible:
			_index_label.position = _cost_seal.position
			_index_label.size = _cost_seal.size

	_hit.position = Vector2.ZERO
	_hit.size = rect_size
	_hover.position = Vector2.ZERO
	_hover.size = rect_size


## 整卡背景（shop_bg.png）宣纸渐隐的自适应文字带：按仿宋加粗实测名称/副题字宽
## （clip_text 截断时取文字盒宽），左右各加 0.10h 留白；镜像格文字右对齐贴文字盒右侧。
## 经 PieceView.banner_text_band 透传到 PieceArt.draw_shop_banner；纯表现、无 shop_bg 不生效。
func _sync_banner_text_band(
	h: float, text_box_x: float, text_w: float, mirrored: bool
) -> void:
	if not is_instance_valid(_art):
		return
	var name_fs := int(_name_label.get_theme_font_size("font_size"))
	var sub_fs := int(_sub_label.get_theme_font_size("font_size"))
	var name_w := _bold_font.get_string_size(
		_name_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, name_fs
	).x
	var sub_w := _bold_font.get_string_size(
		_sub_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, sub_fs
	).x
	var box_w := maxf(0.0, text_w)
	var occ_w := clampf(maxf(name_w, sub_w), 0.0, box_w)
	var occ_left := text_box_x + (box_w - occ_w if mirrored else 0.0)
	var pad := h * PIECE_ART_SCRIM.BAND_PAD
	_art.set_banner_text_band(occ_left - pad, occ_left + occ_w + pad)


func _slot_char() -> String:
	if _index >= 0 and _index < SLOT_INDEX_CHARS.size():
		return String(SLOT_INDEX_CHARS[_index])
	return str(_index + 1)
