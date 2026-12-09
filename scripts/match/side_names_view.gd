extends Control

## 棋盘与商店之间窄缝里的双方竖排名：对手在上、自己在下的竖排名字。
## 只负责显示，不参与对局规则；名字过长时自动缩小/截断以适配窄缝。

const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")

const BASE_FONT_SIZE := 15.0
const BASE_LINE_SPACING := 8.0
const MIN_FONT_SIZE := 9.0
const MIN_LINE_SPACING := 2.0
## 两组名字之间至少空出的行数；己方名字还会按棋盘底部两行再往下放。
const GAP_LINES := 3
const ELLIPSIS := "…"

var _font: Font = null
var _enemy_label: Label
var _local_label: Label
var _enemy_name := "对手"
var _local_name := "棋手"
var _ui := 1.0
var _layout_size := Vector2.ZERO
var _bottom_band_top := -1.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()


## 由主场景传入楷体；和书法块保持同一套字体。
func setup(font: Font) -> void:
	_font = font
	if is_instance_valid(_enemy_label):
		_apply_font()
		_layout_labels()


func set_names(enemy_name: String, local_name: String) -> void:
	_enemy_name = clean_name(enemy_name)
	_local_name = clean_name(local_name)
	if is_instance_valid(_enemy_label):
		_layout_labels()


func enemy_name() -> String:
	return _enemy_name


func local_name() -> String:
	return _local_name


func _build() -> void:
	if is_instance_valid(_enemy_label):
		return
	_enemy_label = _make_label()
	add_child(_enemy_label)
	_local_label = _make_label()
	add_child(_local_label)
	_apply_font()
	_layout_labels()


func _make_label() -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.add_theme_color_override(
		"font_color",
		Color(LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.52)
	)
	label.add_theme_color_override("font_shadow_color", Color(0.92, 0.87, 0.73, 0.16))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	return label


func _apply_font() -> void:
	if _font == null:
		return
	_enemy_label.add_theme_font_override("font", _font)
	_local_label.add_theme_font_override("font", _font)


## 窄缝尺寸由主场景给出（宽高都是屏幕像素），ui 与其它外围装饰同一套缩放。
## bottom_band_top：棋盘底部两行（倒数第二行）在窄缝内的相对 y；己方名字优先放这里。
func layout_for(view_size: Vector2, ui: float, bottom_band_top := -1.0) -> void:
	_ui = maxf(0.1, ui)
	_layout_size = Vector2(maxf(1.0, view_size.x), maxf(1.0, view_size.y))
	_bottom_band_top = bottom_band_top
	size = _layout_size
	_layout_labels()


func _layout_labels() -> void:
	if not is_instance_valid(_enemy_label):
		return
	var view_w := _layout_size.x
	var view_h := _layout_size.y
	var font_px := BASE_FONT_SIZE * _ui
	var spacing := BASE_LINE_SPACING * _ui
	var enemy_name := _enemy_name
	var local_name := _local_name

	# 先压行距、再缩字号，最后才截断名字；正常 2–4 字的名字不会触发截断。
	while true:
		var line_h := _line_height(font_px, spacing)
		if float(_total_lines(enemy_name, local_name)) * line_h <= view_h:
			break
		if spacing > MIN_LINE_SPACING * _ui:
			spacing = maxf(MIN_LINE_SPACING * _ui, spacing - 1.0 * _ui)
			continue
		if font_px > MIN_FONT_SIZE * _ui:
			font_px = maxf(MIN_FONT_SIZE * _ui, font_px - 1.0 * _ui)
			continue
		var max_chars := _max_name_chars(view_h, line_h)
		enemy_name = fit_name(_enemy_name, max_chars)
		local_name = fit_name(_local_name, max_chars)
		break

	var line_h := _line_height(font_px, spacing)
	var enemy_lines := 1 + enemy_name.length()
	var local_lines := 1 + local_name.length()
	_enemy_label.text = vertical_text("敌", enemy_name)
	_local_label.text = vertical_text("你", local_name)

	var font_size_int := maxi(1, int(round(font_px)))
	var spacing_int := maxi(1, int(round(spacing)))
	for label in [_enemy_label, _local_label]:
		label.add_theme_font_size_override("font_size", font_size_int)
		label.add_theme_constant_override("line_spacing", spacing_int)

	_enemy_label.position = Vector2.ZERO
	_enemy_label.size = Vector2(view_w, line_h * float(enemy_lines))
	var band_top := _bottom_band_top
	if band_top < 0.0:
		band_top = view_h * 0.75
	var local_top := local_top_for(view_h, band_top, line_h * float(local_lines), spacing)
	_local_label.position = Vector2(0.0, local_top)
	_local_label.size = Vector2(view_w, line_h * float(local_lines))


## 己方名字的顶部：能放进棋盘底部两行时在带内居中；名字更长时底边贴着棋盘底边。
static func local_top_for(view_h: float, band_top: float, local_h: float, spacing: float) -> float:
	var visual_h := maxf(0.0, local_h - spacing)
	var top := clampf(band_top, 0.0, view_h)
	var band_h := maxf(0.0, view_h - top)
	if visual_h <= band_h:
		return top + (band_h - visual_h) * 0.5
	return view_h - visual_h


func _line_height(font_px: float, spacing: float) -> float:
	var font_h := font_px * 1.2
	if _font != null:
		font_h = _font.get_height(maxi(1, int(round(font_px))))
	return font_h + spacing


func _total_lines(enemy_name: String, local_name: String) -> int:
	return 2 + enemy_name.length() + local_name.length() + GAP_LINES


func _max_name_chars(view_h: float, line_h: float) -> int:
	var lines_fit := int(floor(view_h / maxf(1.0, line_h)))
	return maxi(1, int(floor(float(lines_fit - 2 - GAP_LINES) / 2.0)))


## 竖排文本：前缀（敌/你）单独一行，名字逐字一行。
static func vertical_text(prefix: String, name: String) -> String:
	var lines := PackedStringArray([prefix])
	for i in name.length():
		lines.append(name.substr(i, 1))
	return "\n".join(lines)


## 去掉换行与空白，避免竖排里出现纯空行。
static func clean_name(value: String) -> String:
	var cleaned := value.strip_edges().replace("\n", "").replace("\r", "")
	cleaned = cleaned.replace(" ", "").replace("\t", "")
	return cleaned


## 名字过长时保留前 max_chars-1 个字并以省略号收尾。
static func fit_name(name: String, max_chars: int) -> String:
	if max_chars <= 0:
		return ""
	if name.length() <= max_chars:
		return name
	if max_chars == 1:
		return ELLIPSIS
	return name.substr(0, max_chars - 1) + ELLIPSIS
