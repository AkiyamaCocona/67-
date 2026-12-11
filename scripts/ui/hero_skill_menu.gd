extends Control

## 英雄技能菜单（纯视图）。
##
## 右键英雄棋子/所在格后，在棋子右侧展开技能按钮：名称 + 金币价签。
## 只负责显示、定位和入场/退场动画；是否允许打开、金币是否足够、技能效果
## 全部由 main 与核心规则判断。菜单本身不读取对局状态，也不修改任何状态。

signal skill_chosen(skill_id: String)
## 按住技能行超过阈值：main 应立即进入瞄准，并沿用手上这次左键按压。
signal skill_held(skill_id: String)

## 与攻击长按一致：按住 0.2 秒即拉出箭头。
const HOLD_SECONDS := 0.2

const LAYOUT := preload("res://scripts/ui/hero_skill_menu_layout.gd")
const ROWS := preload("res://scripts/ui/hero_skill_menu_rows.gd")
const CONNECTOR_SCRIPT := preload("res://scripts/ui/hero_skill_connector.gd")
const PANEL_SCRIPT := preload("res://scripts/ui/hero_skill_panel.gd")
const DESC_TOOLTIP_SCRIPT := preload("res://scripts/ui/skill_desc_tooltip.gd")

var _font: Font
var _ui := 1.0
var _screen := Vector2(1600.0, 1000.0)
var _hero_rect := Rect2()
var _panel_side := "right"
var _panel_home := Vector2.ZERO
var _reveal := 0.0
var _anim_time := 0.0
var _shown := false
var _closing := false
var _skills: Array = []
var _gold := 0
var _can_act := true
var _hold_index := -1
var _hold_elapsed := 0.0

var _connector: Control
var _panel_view: Panel
var _rows_root: Control
var _rows: Array = []
var _desc_tooltip: Control

var _reveal_tween: Tween
var _row_tweens: Array = []


func setup(font: Font) -> void:
	_font = font
	_build()


func _build() -> void:
	if _panel_view != null:
		return
	name = "HeroSkillMenu"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 3000
	visible = false
	set_process(false)

	_connector = CONNECTOR_SCRIPT.new()
	_connector.name = "SkillConnector"
	add_child(_connector)

	_panel_view = PANEL_SCRIPT.new()
	_panel_view.name = "SkillPanel"
	add_child(_panel_view)
	_panel_view.setup(_font)
	_rows_root = _panel_view.rows_root()

	# 被动提示层：最后添加，画在面板与技能行之上；不拦截鼠标。
	_desc_tooltip = DESC_TOOLTIP_SCRIPT.new()
	add_child(_desc_tooltip)
	_desc_tooltip.setup(_font)


## 打开菜单。hero_rect 为英雄所在格的全局矩形；skills 由 main 从 data 组装：
## [{ "id": String, "name": String, "cost": int, "desc": String }]。
func show_for(
	hero_rect: Rect2,
	hero_name: String,
	skills: Array,
	gold: int,
	can_act: bool,
	screen_size: Vector2,
	ui: float
) -> void:
	if _panel_view == null:
		return
	_hero_rect = hero_rect
	_screen = screen_size
	_ui = clampf(ui, 0.72, 2.6)
	_skills = skills.duplicate(true)
	_gold = maxi(0, gold)
	_can_act = can_act
	_hold_index = -1
	_hold_elapsed = 0.0
	_shown = true
	_closing = false
	visible = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = Vector2.ZERO
	size = _screen
	_hide_desc(false)
	_panel_view.visible = true
	_panel_view.kill_tweens()
	_kill_tweens()
	_apply_layout()
	_panel_view.set_title("%s · 技 能" % hero_name)
	_rebuild_rows()
	_apply_context()
	_play_show()
	set_process(true)


func update_context(gold: int, can_act: bool) -> void:
	_gold = maxi(0, gold)
	_can_act = can_act
	if _shown:
		_apply_context()


## 英雄移动/窗口缩放后重新定位；不重播入场动画。
func reposition(hero_rect: Rect2, screen_size: Vector2, ui: float) -> void:
	_hero_rect = hero_rect
	_screen = screen_size
	var next_ui := clampf(ui, 0.72, 2.6)
	var ui_changed := absf(next_ui - _ui) > 0.001
	_ui = next_ui
	if not _shown:
		return
	_hide_desc(false)
	position = Vector2.ZERO
	size = _screen
	_apply_layout()
	if ui_changed:
		_rebuild_rows()
		_apply_context()
		_show_rows_instant()


func hide_menu(animate := true) -> void:
	if not _shown:
		return
	_shown = false
	_closing = true
	_hold_index = -1
	_hold_elapsed = 0.0
	_hide_desc(false)
	_kill_tweens()
	_panel_view.kill_tweens()
	ROWS.kill_motion(_rows)
	if not animate:
		_visible_off()
		return

	_reveal_tween = create_tween()
	_reveal_tween.tween_method(_set_reveal, _reveal, 0.0, 0.14) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_panel_view.play_exit(_panel_side, _ui, Callable(self, "_visible_off"))


func is_showing() -> bool:
	return _shown


## 全局坐标是否落在面板上；main 用它区分「点菜单」与「点其他区域」。
func contains_global_point(point: Vector2) -> bool:
	if not _shown or not is_instance_valid(_panel_view):
		return false
	return _panel_view.get_global_rect().has_point(point)


func skill_button_count() -> int:
	return _skills.size()


func skill_name_at(index: int) -> String:
	if index < 0 or index >= _skills.size():
		return ""
	return str(_skills[index].get("name", ""))


func skill_cost_at(index: int) -> int:
	if index < 0 or index >= _skills.size():
		return 0
	return int(_skills[index].get("cost", 0))


func skill_affordable_at(index: int) -> bool:
	return index >= 0 and index < _skills.size() \
		and _gold >= int(_skills[index].get("cost", 0))


func row_global_rect(index: int) -> Rect2:
	if index < 0 or index >= _rows.size():
		return Rect2()
	return _rows[index].get_global_rect()


func footer_text() -> String:
	return _panel_view.footer_text() if is_instance_valid(_panel_view) else ""


## 测试/外部触发用：等同于点击第 index 个技能按钮。
func press_skill(index: int) -> void:
	_on_row_pressed(index)


## 测试/外部触发用：等同于在技能按钮上按住超过长按阈值。
func hold_skill(index: int) -> void:
	_on_row_held(index)


# ---------------------------------------------------------------------------
# Layout
# ---------------------------------------------------------------------------

func _apply_layout() -> void:
	var metrics: Dictionary = LAYOUT.metrics(
		_hero_rect, _screen, _ui, _skills.size()
	)
	var panel_rect: Rect2 = metrics["panel"]
	_panel_side = str(metrics["side"])
	_panel_home = panel_rect.position
	_panel_view.apply_layout(metrics)

	_connector.position = Vector2.ZERO
	_connector.size = _screen
	_connector.set_geometry(_hero_rect, panel_rect, _panel_side, _ui)
	_connector.set_reveal(_reveal)


func _rebuild_rows() -> void:
	_rows.clear()
	_row_tweens.clear()
	var metrics: Dictionary = LAYOUT.metrics(
		_hero_rect, _screen, _ui, _skills.size()
	)
	_rows = ROWS.rebuild(
		_rows_root, _font, _skills, metrics, _panel_side, _ui,
		Callable(self, "_on_row_pressed")
	)
	for i in _rows.size():
		var row = _rows[i]
		if is_instance_valid(row):
			row.mouse_entered.connect(_on_row_hover.bind(i))
			row.button_down.connect(_on_row_down.bind(i))
			row.button_up.connect(_on_row_up.bind(i))


func _apply_context() -> void:
	_panel_view.set_footer("右 键 关 闭" if _can_act else "本 回 合 已 行 动", _can_act)
	ROWS.apply_context(_rows, _skills, _gold, _can_act)


# ---------------------------------------------------------------------------
# Animation
# ---------------------------------------------------------------------------

func _play_show() -> void:
	var dir := 1.0 if _panel_side == "right" else -1.0
	_reveal = 0.0
	_connector.set_reveal(0.0)
	_panel_view.play_enter(_panel_side, _ui)

	_reveal_tween = create_tween()
	_reveal_tween.tween_method(_set_reveal, 0.0, 1.0, 0.26) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	_row_tweens.clear()
	for i in _rows.size():
		var row = _rows[i]
		var tween: Tween = row.play_entrance(0.06 + float(i) * 0.055, dir * -16.0 * _ui)
		_row_tweens.append(tween)


func _show_rows_instant() -> void:
	ROWS.show_instant(_rows)


## 悬停技能行：在行外侧展开描述框；移到另一行时原地换内容。
func _on_row_hover(index: int) -> void:
	if _closing or not _shown or not is_instance_valid(_desc_tooltip):
		return
	if index < 0 or index >= _rows.size() or index >= _skills.size():
		return
	var row = _rows[index]
	if not is_instance_valid(row):
		return
	var skill: Dictionary = _skills[index]
	_desc_tooltip.show_for(
		str(skill.get("name", "")),
		str(skill.get("desc", "")),
		row.get_global_rect(),
		_screen,
		_ui,
		_panel_side
	)


func _hide_desc(animate := true) -> void:
	if is_instance_valid(_desc_tooltip):
		_desc_tooltip.hide_tip(animate)


func _on_row_pressed(index: int) -> void:
	if _closing or not _shown:
		return
	if index < 0 or index >= _skills.size():
		return
	_hide_desc(false)
	var skill_id := str(_skills[index].get("id", ""))
	if skill_id == "":
		return
	var row = _rows[index]
	row.play_press()
	var tween := create_tween()
	tween.tween_interval(0.20)
	tween.tween_callback(func() -> void: skill_chosen.emit(skill_id))


## 按下技能行：开始累计按住时长；松开前超过阈值就走长按。
func _on_row_down(index: int) -> void:
	if _closing or not _shown:
		return
	_hold_index = index
	_hold_elapsed = 0.0


func _on_row_up(index: int) -> void:
	if _hold_index == index:
		_hold_index = -1
		_hold_elapsed = 0.0


## 阈值到点：确认左键仍按着才触发，避免刚好在阈值前松开被误判。
func _tick_hold(delta: float) -> void:
	if _hold_index < 0:
		return
	_hold_elapsed += delta
	if _hold_elapsed < HOLD_SECONDS:
		return
	var index := _hold_index
	_hold_index = -1
	_hold_elapsed = 0.0
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		return
	_on_row_held(index)


func _on_row_held(index: int) -> void:
	if _closing or not _shown:
		return
	if index < 0 or index >= _skills.size():
		return
	_hide_desc(false)
	var skill_id := str(_skills[index].get("id", ""))
	if skill_id == "":
		return
	var row = _rows[index]
	if is_instance_valid(row):
		row.play_press()
	skill_held.emit(skill_id)


func _set_reveal(value: float) -> void:
	_reveal = value
	if is_instance_valid(_connector):
		_connector.set_reveal(value)


func _process(delta: float) -> void:
	if not _shown:
		set_process(false)
		return
	_anim_time += delta
	if is_instance_valid(_connector):
		_connector.set_time(_anim_time)
	_tick_hold(delta)


func _visible_off() -> void:
	if _shown:
		return
	if is_instance_valid(_panel_view):
		_panel_view.visible = false
	visible = false
	_reveal = 0.0
	queue_redraw()
	set_process(false)


func _kill_tweens() -> void:
	if is_instance_valid(_reveal_tween) and _reveal_tween.is_valid():
		_reveal_tween.kill()
	for tween in _row_tweens:
		if is_instance_valid(tween) and tween.is_valid():
			tween.kill()
	_row_tweens.clear()
