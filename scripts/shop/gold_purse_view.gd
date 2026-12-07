extends Control

## 金币牌：显示当前金币 / 本回合金币上限，放在商店右下、备战席右上的空档里。
##
## 只做视图：main 从对局状态读出 gold 与 EconomyRules 的当回合上限后调用
## set_gold()。美术沿用商店的墨漆 + 金线 + 朱印，右侧用方孔钱币记数；
## 上限超过 12（测试模式 100 金）时改用一条金色进度线。

const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")
const ShopStyle := preload("res://scripts/shop/shop_style.gd")
const GoldPurseLayout := preload("res://scripts/shop/gold_purse_layout.gd")

const ENTRANCE_DELAY := 0.46
const INK_WASH := Color("#222820")
const INK_WASH_DEEP := Color("#181d17")
const PAPER_LIGHT := Color("#f2e7cc")
const SEAL_CREAM := Color("#f0e4c8")

var _font: SystemFont
var _built := false
var _ui := 1.0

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
	z_index = 1250
	_font = LobbyTheme.make_font()
	_build()
	play_entrance()


func _build() -> void:
	if _built:
		return
	_built = true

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

	_value = LobbyTheme.make_label(_font, "0", 21, PAPER_LIGHT)
	_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_value)

	_cap_label = LobbyTheme.make_label(_font, "/ 0", 13, ShopStyle.gold(0.68))
	_cap_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_cap_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_cap_label)

	_plaque_style = _make_plaque_style()
	_inner_style = _make_inner_style()
	_refresh_text()


## rect 由 GoldPurseLayout.rect_for() 给出（屏幕坐标）。
func layout_for(rect: Rect2) -> void:
	if not _built:
		return
	position = rect.position
	size = rect.size
	pivot_offset = size * 0.5
	_ui = clampf(size.y / 38.0, 0.62, 1.7)

	var radius := maxi(2, int(round(size.y * 0.24)))
	_plaque_style.corner_radius_top_left = radius
	_plaque_style.corner_radius_top_right = radius
	_plaque_style.corner_radius_bottom_left = radius
	_plaque_style.corner_radius_bottom_right = radius
	var inner_radius := maxi(1, radius - maxi(1, int(round(2.0 * _ui))))
	_inner_style.corner_radius_top_left = inner_radius
	_inner_style.corner_radius_top_right = inner_radius
	_inner_style.corner_radius_bottom_left = inner_radius
	_inner_style.corner_radius_bottom_right = inner_radius
	_plaque_style.shadow_size = maxi(4, int(round(9.0 * _ui)))
	_plaque_style.shadow_offset = Vector2(0.0, 3.0 * _ui)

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

	draw_style_box(_plaque_style, Rect2(Vector2.ZERO, size))
	var inset := maxf(1.5, 2.4 * _ui)
	draw_style_box(
		_inner_style,
		Rect2(Vector2(inset, inset), size - Vector2(inset * 2.0, inset * 2.0))
	)

	# 文字区与钱币区之间的短金线，让牌面有「钱牌」分栏感。
	var divider_x := _pip_box.position.x - 6.0 * _ui
	if divider_x > _text_area.position.x + 8.0 * _ui:
		draw_line(
			Vector2(divider_x, size.y * 0.30),
			Vector2(divider_x, size.y * 0.70),
			ShopStyle.gold(0.26),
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
		draw_circle(center - Vector2(radius * 0.20, radius * 0.22), radius * 0.48, Color(0.88, 0.74, 0.44, 0.38))
		draw_rect(hole_rect, INK_WASH_DEEP)
		draw_arc(center, radius, 0.0, TAU, 20, Color(0.94, 0.81, 0.52, 0.72), 1.0, true)
	else:
		draw_arc(center, radius, 0.0, TAU, 20, ShopStyle.gold(0.30), 1.0, true)
		draw_rect(hole_rect, Color(INK_WASH.r, INK_WASH.g, INK_WASH.b, 0.85))
		draw_rect(hole_rect, ShopStyle.gold(0.22), false, 1.0)


## 上限过大时（例如测试模式 100 金）用一条进度金线代替几十枚钱币。
func _draw_bar() -> void:
	var track := _pip_box
	var center_y := track.position.y + track.size.y * 0.5
	draw_line(
		Vector2(track.position.x, center_y),
		Vector2(track.end.x, center_y),
		Color(ShopStyle.gold(0.20).r, ShopStyle.gold(0.20).g, ShopStyle.gold(0.20).b, 0.60),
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
		ShopStyle.gold(0.82),
		track.size.y,
		true
	)


func _make_plaque_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(INK_WASH.r, INK_WASH.g, INK_WASH.b, 0.93)
	style.border_color = ShopStyle.gold(0.56)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.shadow_color = Color(0.012, 0.018, 0.013, 0.34)
	style.shadow_size = 10
	style.shadow_offset = Vector2(0, 3)
	style.anti_aliasing = true
	style.anti_aliasing_size = 1.0
	return style


func _make_inner_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0)
	style.border_color = ShopStyle.gold(0.18)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.anti_aliasing = true
	style.anti_aliasing_size = 1.0
	return style
