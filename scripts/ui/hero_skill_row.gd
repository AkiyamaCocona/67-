extends Button

## 英雄技能菜单的一行：深墨底金边按钮 + 技能名 + 方孔钱价签。
## 自己处理悬停轻推、入场错峰和按下回弹；菜单只负责数据与位置。

const COST_VIEW := preload("res://scripts/ui/skill_cost_view.gd")

const IVORY := Color("#f3ecd7")
const GOLD := Color("#b8975d")
const ROW_FILL := Color("#1e231e")
const ROW_FILL_HOVER := Color("#2b332a")
const ROW_FILL_PRESSED := Color("#3a3826")

var skill_id := ""
var skill_name := ""
var cost := 0
var detail := ""
var subtext := ""
## 纯被动行（如三头六臂）：隐藏价签、不可点击释放、不置灰。
var passive := false
## 已失效的被动行（救命毫毛触发后）：灰掉、不可点、不可进入选目标。
var dimmed := false

var _font: Font
var _ui := 1.0
var _name_label: Label
var _detail_label: Label
var _sub_label: Label
var _cost_view: Control
var _home := Vector2.ZERO
var _nudge_dir := 1.0
var _entrance_tween: Tween
var _hover_tween: Tween
var _press_tween: Tween


func setup(font: Font, skill: Dictionary, ui: float, row_size: Vector2) -> void:
	skill_id = str(skill.get("id", ""))
	skill_name = str(skill.get("name", ""))
	cost = maxi(0, int(skill.get("cost", 0)))
	detail = str(skill.get("detail", ""))
	subtext = str(skill.get("subtext", ""))
	passive = bool(skill.get("passive", false)) or str(skill.get("kind", "")) == "passive"
	dimmed = bool(skill.get("dimmed", false))
	_font = font
	_ui = maxf(0.5, ui)

	name = "SkillRow"
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_ARROW if passive or dimmed \
		else Control.CURSOR_POINTING_HAND
	size = row_size
	add_theme_stylebox_override("normal", _row_style(ROW_FILL, 0.42, 6))
	add_theme_stylebox_override("hover", _row_style(ROW_FILL_HOVER, 0.92, 10))
	add_theme_stylebox_override("pressed", _row_style(ROW_FILL_PRESSED, 1.0, 6))
	add_theme_stylebox_override("focus", _row_style(ROW_FILL, 0.42, 0))
	add_theme_stylebox_override("disabled", _row_style(ROW_FILL, 0.30, 0))

	_name_label = Label.new()
	_name_label.name = "SkillName"
	_name_label.text = skill_name
	_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name_label.clip_text = true
	_name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_name_label.add_theme_font_override("font", _font)
	_name_label.add_theme_font_size_override("font_size", maxi(11, int(round(16.0 * _ui))))
	_name_label.add_theme_color_override("font_color", IVORY)
	_name_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.45))
	_name_label.add_theme_constant_override("shadow_offset_x", 1)
	_name_label.add_theme_constant_override("shadow_offset_y", 1)
	add_child(_name_label)

	if detail != "":
		_detail_label = Label.new()
		_detail_label.name = "SkillDetail"
		_detail_label.text = detail
		_detail_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_detail_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_detail_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		# 长文案（如「本 回 合 已 用 过 主 动 技 能」「不能连续定身同一目标」）不能
		# 把 Label 撑到价签列：clip_text 让 size 固定在本列内，超长文字在列内换行；
		# 一行放不下的完整文字由悬停描述框补齐（见 hero_skill_menu_content.hover_row）。
		_detail_label.clip_text = true
		_detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_detail_label.add_theme_font_override("font", _font)
		_detail_label.add_theme_font_size_override("font_size", maxi(10, int(round(13.0 * _ui))))
		_detail_label.add_theme_color_override("font_color", GOLD)
		add_child(_detail_label)

	if subtext != "":
		_sub_label = Label.new()
		_sub_label.name = "SkillSubtext"
		_sub_label.text = subtext
		_sub_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_sub_label.clip_text = true
		_sub_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_sub_label.add_theme_font_override("font", _font)
		_sub_label.add_theme_font_size_override(
			"font_size", maxi(9, int(round(11.0 * _ui)))
		)
		_sub_label.add_theme_color_override("font_color", Color("#c8a45e"))
		add_child(_sub_label)

	_cost_view = COST_VIEW.new()
	_cost_view.name = "SkillCost"
	_cost_view.setup(_font, cost, _ui)
	add_child(_cost_view)

	_layout_children()
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)


func set_home(value: Vector2) -> void:
	_home = value


func set_nudge_direction(direction: float) -> void:
	_nudge_dir = 1.0 if direction >= 0.0 else -1.0


func set_context(affordable: bool, can_act: bool) -> void:
	if dimmed:
		# 已失效：灰掉整行文字（不可点、不进入选目标），仍保留悬停描述。
		if is_instance_valid(_cost_view):
			_cost_view.visible = false
		if is_instance_valid(_name_label):
			_name_label.add_theme_color_override(
				"font_color", Color(IVORY.r, IVORY.g, IVORY.b, 0.42)
			)
		if is_instance_valid(_detail_label):
			_detail_label.add_theme_color_override(
				"font_color", Color(GOLD.r, GOLD.g, GOLD.b, 0.42)
			)
		return
	if passive:
		# 被动行常驻：不随金币/行动置灰，也不显示价签。
		if is_instance_valid(_cost_view):
			_cost_view.visible = false
		if is_instance_valid(_name_label):
			_name_label.add_theme_color_override("font_color", IVORY)
		if is_instance_valid(_detail_label):
			_detail_label.add_theme_color_override("font_color", GOLD)
		return
	if is_instance_valid(_cost_view):
		_cost_view.set_state(affordable, not can_act)
	if is_instance_valid(_name_label):
		_name_label.add_theme_color_override(
			"font_color",
			IVORY if can_act else Color(IVORY.r, IVORY.g, IVORY.b, 0.62)
		)


## 行上短状态的完整文字（列内放不下时供悬停描述框展示）。
func full_detail() -> String:
	return detail


## 本行的短状态是否在列内一行放不下（用于决定描述框是否补全文）。
func detail_is_truncated() -> bool:
	if not is_instance_valid(_detail_label) or detail == "":
		return false
	var font_size := maxi(10, int(round(13.0 * _ui)))
	var measured := _font.get_string_size(
		detail, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size
	).x
	return measured > _detail_label.size.x + 0.5


## 入场：从面板外侧偏移 + 透明，错峰淡入并归位。返回的 Tween 由菜单保存。
func play_entrance(delay: float, from_offset: float) -> Tween:
	kill_motion()
	modulate.a = 0.0
	position = _home + Vector2(from_offset, 0.0)
	_entrance_tween = create_tween()
	_entrance_tween.tween_interval(maxf(0.0, delay))
	_entrance_tween.tween_property(self, "modulate:a", 1.0, 0.16) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_entrance_tween.parallel().tween_property(self, "position", _home, 0.24) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return _entrance_tween


func show_instant() -> void:
	kill_motion()
	modulate.a = 1.0
	position = _home


func play_press() -> void:
	pivot_offset = size * 0.5
	if is_instance_valid(_press_tween) and _press_tween.is_valid():
		_press_tween.kill()
	_press_tween = create_tween()
	_press_tween.tween_property(self, "scale", Vector2(0.97, 0.97), 0.06) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_press_tween.tween_property(self, "scale", Vector2.ONE, 0.14) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func kill_motion() -> void:
	for tween in [_entrance_tween, _hover_tween, _press_tween]:
		if is_instance_valid(tween) and tween.is_valid():
			tween.kill()
	scale = Vector2.ONE


func _layout_children() -> void:
	var row_w := size.x
	var row_h := size.y
	if passive:
		_cost_view.visible = false
		var detail_w_p := 46.0 * _ui if detail != "" else 0.0
		var detail_x_p := row_w - 14.0 * _ui - detail_w_p
		var text_w_p := maxf(1.0, detail_x_p - 17.0 * _ui)
		_name_label.position = Vector2(13.0 * _ui, 0.0)
		_name_label.size = Vector2(text_w_p, row_h)
		_name_label.add_theme_font_size_override(
			"font_size", maxi(11, int(round(16.0 * _ui)))
		)
		if is_instance_valid(_detail_label):
			_detail_label.position = Vector2(detail_x_p, 0.0)
			_detail_label.size = Vector2(detail_w_p, row_h)
		return
	# 价签列只需容纳方孔钱（半径约 0.22h）+ 一位金币数字，54ui 留白过多；
	# 收回 10ui 给状态列，长文案在固定的状态列内换行，不再越界压住铜钱。
	var cost_w := 44.0 * _ui
	var cost_x := row_w - cost_w - 8.0 * _ui
	var detail_w := 56.0 * _ui if detail != "" else 0.0
	var detail_x := cost_x - detail_w - 4.0 * _ui
	var text_w := maxf(1.0, detail_x - 17.0 * _ui)
	if is_instance_valid(_sub_label):
		_name_label.position = Vector2(13.0 * _ui, 1.0 * _ui)
		_name_label.size = Vector2(text_w, row_h * 0.56)
		_sub_label.position = Vector2(13.0 * _ui, row_h * 0.54)
		_sub_label.size = Vector2(text_w, row_h * 0.40)
	else:
		_name_label.position = Vector2(13.0 * _ui, 0.0)
		_name_label.size = Vector2(text_w, row_h)
	_name_label.add_theme_font_size_override("font_size", maxi(11, int(round(16.0 * _ui))))
	if is_instance_valid(_detail_label):
		_detail_label.position = Vector2(detail_x, 0.0)
		_detail_label.size = Vector2(detail_w, row_h)
	_cost_view.position = Vector2(cost_x, 0.0)
	_cost_view.size = Vector2(cost_w, row_h)
	_cost_view.setup(_font, cost, _ui)


func _on_mouse_entered() -> void:
	if dimmed:
		return
	if is_instance_valid(_entrance_tween) and _entrance_tween.is_valid() \
		and _entrance_tween.is_running():
		return
	_nudge(true)


func _on_mouse_exited() -> void:
	_nudge(false)


func _nudge(entered: bool) -> void:
	if is_instance_valid(_hover_tween) and _hover_tween.is_valid():
		_hover_tween.kill()
	var target := _home + (Vector2(3.0 * _ui * _nudge_dir, 0.0) if entered else Vector2.ZERO)
	_hover_tween = create_tween()
	_hover_tween.tween_property(self, "position", target, 0.11) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _row_style(fill: Color, border_alpha: float, shadow_size: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = Color(GOLD.r, GOLD.g, GOLD.b, border_alpha)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	var radius := maxi(2, int(round(3.0 * _ui)))
	style.corner_radius_top_left = radius
	style.corner_radius_top_right = radius
	style.corner_radius_bottom_left = radius
	style.corner_radius_bottom_right = radius
	if shadow_size > 0:
		style.shadow_color = Color(0.02, 0.03, 0.02, 0.32)
		style.shadow_size = maxi(1, int(round(float(shadow_size) * _ui)))
		style.shadow_offset = Vector2(0.0, 2.0 * _ui)
	return style
