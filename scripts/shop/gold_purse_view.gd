extends Control

## 金币牌：显示当前金币 / 本回合金币上限，放在商店右下、备战席右上的空档里。
##
## 只做视图：main 从对局状态读出 gold 与 EconomyRules 的当回合上限后调用
## set_gold()。美术与商店面板一致：米白宣纸底 + 金色内框 + 朱印「金」，
## 右侧用方孔钱币记数；上限超过 12（测试模式 100 金）时改用一条金色进度线。

const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")
const ShopStyle := preload("res://scripts/shop/shop_style.gd")
const GoldPurseLayout := preload("res://scripts/shop/gold_purse_layout.gd")

const ENTRANCE_DELAY := 0.46
## 方孔钱中央的方孔透出纸色，与整块宣纸底保持一致。
const PAPER_TINT := Color("#efe5cc")
const SEAL_CREAM := Color("#f0e4c8")

var _font: SystemFont
var _built := false
var _ui := 1.0

var _panel: Panel
var _paper: ColorRect
var _plaque_style: StyleBoxFlat
var _inner_style: StyleBoxFlat
var _seal: Panel
var _seal_label: Label
var _value: Label
var _cap_label: Label

var _current := 0
var _cap := 0
var _uses_pips := false
var _text_area := Rect2()
var _pip_box := Rect2()
var _pip_diameter := 8.0
var _pip_gap := 3.0
var _entrance_tween: Tween


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	# 商店面板 z=1500；金币牌放在商店下沿之外，需要盖过商店的大范围投影，
	# 但仍在回合 HUD（2000）、拖拽层（3500）之下，所以取 1550。
	z_index = 1550
	_font = LobbyTheme.make_font()
	_build()
	play_entrance()


func _build() -> void:
	if _built:
		return
	_built = true

	# 宣纸底牌：样式与商店面板同一套（paper 底 + 金边 + 浮起阴影）。
	_plaque_style = LobbyTheme.make_paper_style()
	_inner_style = ShopStyle.make_inner_style()
	_panel = Panel.new()
	_panel.name = "GoldPlaque"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_theme_stylebox_override("panel", _plaque_style)
	# 让纸底绘制在本视图的 _draw（分栏线、钱币、进度线）之下。
	_panel.show_behind_parent = true
	add_child(_panel)

	_paper = LobbyTheme.make_paper_rect()
	_paper.name = "GoldPaper"
	var paper_material := _paper.material as ShaderMaterial
	if paper_material != null:
		paper_material.set_shader_parameter("paper_color", Color("#efe5cc"))
		paper_material.set_shader_parameter("paper_shadow", Color("#dbcca9"))
		paper_material.set_shader_parameter("wash_strength", 0.55)
	_panel.add_child(_paper)

	_seal = Panel.new()
	_seal.name = "GoldSeal"
	_seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_seal.rotation = -0.05
	_seal.add_theme_stylebox_override("panel", ShopStyle.make_seal_style())
	add_child(_seal)

	_seal_label = LobbyTheme.make_label(_font, "金", 13, SEAL_CREAM)
	_seal_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_seal_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_seal_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_seal.add_child(_seal_label)

	_value = LobbyTheme.make_label(_font, "0", 21, LobbyTheme.INK)
	_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_value)

	_cap_label = LobbyTheme.make_label(_font, "/ 0", 13, LobbyTheme.GOLD.darkened(0.18))
	_cap_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_cap_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_cap_label)

	_refresh_text()


## rect 由 GoldPurseLayout.rect_for() 给出（屏幕坐标）。
func layout_for(rect: Rect2) -> void:
	if not _built:
		return
	position = rect.position
	size = rect.size
	pivot_offset = size * 0.5
	_ui = clampf(size.y / 38.0, 0.62, 1.7)

	# 与商店一致：纸底几乎铺满牌面，金框向内收一圈。
	var paper_inset := maxf(1.0, 1.0 * _ui)
	_panel.position = Vector2.ZERO
	_panel.size = size
	_paper.position = Vector2(paper_inset, paper_inset)
	_paper.size = size - Vector2(paper_inset * 2.0, paper_inset * 2.0)
	_plaque_style.shadow_size = maxi(4, int(round(9.0 * _ui)))
	_plaque_style.shadow_offset = Vector2(0.0, 3.0 * _ui)

	var frame_radius := maxi(1, int(round(2.0 * _ui)))
	_inner_style.corner_radius_top_left = frame_radius
	_inner_style.corner_radius_top_right = frame_radius
	_inner_style.corner_radius_bottom_left = frame_radius
	_inner_style.corner_radius_bottom_right = frame_radius

	var pad := 9.0 * _ui
	var seal_size := 24.0 * _ui
	_seal.position = Vector2(pad, (size.y - seal_size) * 0.5)
	_seal.size = Vector2(seal_size, seal_size)
	_seal.pivot_offset = _seal.size * 0.5
	_seal_label.add_theme_font_size_override("font_size", maxi(8, int(round(14.0 * _ui))))

	var text_x := pad + seal_size + 7.0 * _ui
	var right_pad := 9.0 * _ui
	var divider_gap := 10.0 * _ui
	var min_text := 88.0 * _ui
	var pips_mode := GoldPurseLayout.uses_pips(_cap)
	_pip_gap = clampf(3.0 * _ui, 2.0, 6.0)
	_pip_diameter = clampf(9.0 * _ui, 5.0, 15.0)
	var avail := size.x - text_x - right_pad - divider_gap

	if pips_mode:
		var pips_w := _cap * _pip_diameter + maxi(0, _cap - 1) * _pip_gap
		if pips_w > avail - min_text:
			var fit_diameter := (
				avail - min_text - maxi(0, _cap - 1) * _pip_gap
			) / float(maxi(1, _cap))
			if fit_diameter >= 5.0 * _ui:
				_pip_diameter = fit_diameter
			else:
				pips_mode = false
	_uses_pips = pips_mode

	if _uses_pips:
		var pips_w := _cap * _pip_diameter + maxi(0, _cap - 1) * _pip_gap
		_pip_box = Rect2(
			Vector2(size.x - right_pad - pips_w, size.y * 0.5 - _pip_diameter * 0.5),
			Vector2(pips_w, _pip_diameter)
		)
		_text_area = Rect2(
			Vector2(text_x, 0.0),
			Vector2(maxf(1.0, _pip_box.position.x - divider_gap - text_x), size.y)
		)
	else:
		var text_space := size.x - text_x - right_pad - divider_gap
		var bar_w := minf(132.0 * _ui, size.x * 0.34)
		bar_w = minf(bar_w, maxf(24.0 * _ui, text_space - min_text))
		var bar_h := maxf(1.5, 2.2 * _ui)
		_pip_box = Rect2(
			Vector2(size.x - right_pad - bar_w, size.y * 0.5 - bar_h * 0.5),
			Vector2(bar_w, bar_h)
		)
		_text_area = Rect2(
			Vector2(text_x, 0.0),
			Vector2(maxf(1.0, _pip_box.position.x - divider_gap - text_x), size.y)
		)

	_layout_labels()
	queue_redraw()


func set_gold(current: int, cap: int) -> void:
	_current = maxi(0, current)
	_cap = maxi(0, cap)
	tooltip_text = "本回合金币 %d / %d" % [_current, _cap]
	_refresh_text()
	if _built:
		layout_for(Rect2(position, size))
	else:
		queue_redraw()


func play_entrance() -> void:
	modulate.a = 0.0
	if is_instance_valid(_entrance_tween) and _entrance_tween.is_valid():
		_entrance_tween.kill()
	_entrance_tween = create_tween()
	_entrance_tween.tween_property(self, "modulate:a", 1.0, 0.42) \
		.set_delay(ENTRANCE_DELAY).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func finish_entrance() -> void:
	if is_instance_valid(_entrance_tween) and _entrance_tween.is_valid():
		_entrance_tween.kill()
	modulate.a = 1.0


func _refresh_text() -> void:
	if not is_instance_valid(_value):
		return
	_value.text = str(_current)
	_cap_label.text = "/ " + str(_cap)


func _layout_labels() -> void:
	var value_size := maxi(9, int(round(21.0 * _ui)))
	var cap_size := maxi(8, int(round(13.0 * _ui)))
	_value.add_theme_font_size_override("font_size", value_size)
	_cap_label.add_theme_font_size_override("font_size", cap_size)

	var value_w := _font.get_string_size(
		_value.text, HORIZONTAL_ALIGNMENT_LEFT, -1, value_size
	).x
	var cap_w := _font.get_string_size(
		_cap_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, cap_size
	).x
	var gap := 3.0 * _ui
	var group_w := value_w + gap + cap_w
	var group_x := _text_area.position.x \
		+ maxf(0.0, (_text_area.size.x - group_w) * 0.5)

	_value.position = Vector2(group_x, 0.0)
	_value.size = Vector2(value_w, size.y)
	_cap_label.position = Vector2(group_x + value_w + gap, 0.0)
	_cap_label.size = Vector2(cap_w, size.y)


func _draw() -> void:
	if size.x < 8.0 or size.y < 8.0:
		return

	# 纸底由 _panel 绘制；这里只补一圈内金框、分栏线与钱币/进度线。
	var inset := maxf(2.0, 4.0 * _ui)
	draw_style_box(
		_inner_style,
		Rect2(Vector2(inset, inset), size - Vector2(inset * 2.0, inset * 2.0))
	)

	# 文字区与钱币区之间的短线，让牌面有「钱牌」分栏感。
	var divider_x := _pip_box.position.x - 6.0 * _ui
	if divider_x > _text_area.position.x + 8.0 * _ui:
		draw_line(
			Vector2(divider_x, size.y * 0.30),
			Vector2(divider_x, size.y * 0.70),
			ShopStyle.ink(0.20),
			maxf(1.0, 1.0 * _ui),
			true
		)

	if _uses_pips:
		_draw_pips()
	else:
		_draw_bar()


func _draw_pips() -> void:
	var n := mini(_cap, GoldPurseLayout.MAX_PIPS)
	var radius := _pip_diameter * 0.5
	var center_y := size.y * 0.5
	var x := _pip_box.position.x
	for i in n:
		var center := Vector2(x + radius, center_y)
		_draw_coin(center, radius, i < mini(_current, n))
		x += _pip_diameter + _pip_gap


## 方孔钱：外圆 + 内方孔。未获得的金币只描淡金色圆环。
func _draw_coin(center: Vector2, radius: float, filled: bool) -> void:
	var hole := maxf(1.0, radius * 0.42)
	var hole_rect := Rect2(center - Vector2(hole, hole) * 0.5, Vector2(hole, hole))
	if filled:
		draw_circle(center, radius, Color("#c7a25c"))
		draw_circle(center - Vector2(radius * 0.20, radius * 0.22), radius * 0.48, Color(0.96, 0.88, 0.66, 0.42))
		draw_rect(hole_rect, PAPER_TINT)
		draw_rect(hole_rect, Color(0.38, 0.30, 0.14, 0.55), false, maxf(1.0, radius * 0.14))
		draw_arc(center, radius, 0.0, TAU, 20, Color(0.41, 0.32, 0.14, 0.58), 1.0, true)
	else:
		draw_arc(center, radius, 0.0, TAU, 20, ShopStyle.gold(0.34), 1.0, true)
		draw_rect(hole_rect, ShopStyle.gold(0.24), false, 1.0)


## 上限过大时（例如测试模式 100 金）用一条进度金线代替几十枚钱币。
func _draw_bar() -> void:
	var track := _pip_box
	var center_y := track.position.y + track.size.y * 0.5
	draw_line(
		Vector2(track.position.x, center_y),
		Vector2(track.end.x, center_y),
		ShopStyle.ink(0.14),
		track.size.y,
		true
	)
	if _cap <= 0:
		return
	var ratio := clampf(float(_current) / float(_cap), 0.0, 1.0)
	if ratio <= 0.0:
		return
	var fill_end := track.position.x + maxf(1.0, track.size.x * ratio)
	draw_line(
		Vector2(track.position.x, center_y),
		Vector2(fill_end, center_y),
		ShopStyle.gold(0.88),
		track.size.y,
		true
	)

