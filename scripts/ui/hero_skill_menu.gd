extends Control

## 英雄技能菜单（纯视图）。
##
## 右键英雄棋子/所在格后，在棋子右侧展开技能按钮：名称 + 金币价签。
## 只负责显示、定位和入场/退场动画；是否允许打开、金币是否足够、技能效果
## 全部由 main 与核心规则判断。菜单本身不读取对局状态，也不修改任何状态。

signal skill_chosen(skill_id: String)
## 按住技能行超过阈值：main 应立即进入瞄准，并沿用手上这次左键按压。
signal skill_held(skill_id: String)

const ROWS := preload("res://scripts/ui/hero_skill_menu_rows.gd")
const MOTION := preload("res://scripts/ui/hero_skill_menu_motion.gd")
const CONTENT := preload("res://scripts/ui/hero_skill_menu_content.gd")
const CONNECTOR_SCRIPT := preload("res://scripts/ui/hero_skill_connector.gd")
const PANEL_SCRIPT := preload("res://scripts/ui/hero_skill_panel.gd")
const DESC_TOOLTIP_SCRIPT := preload("res://scripts/ui/skill_desc_tooltip.gd")
const UiLayers := preload("res://scripts/ui/ui_layers.gd")

var _font: Font
var _ui := 1.0
var _screen := Vector2(1600.0, 1000.0)
var _hero_rect := Rect2()
var _panel_side := "right"
var _panel_home := Vector2.ZERO
var _shown := false
var _closing := false
var _skills: Array = []
var _gold := 0
var _can_act := true
## 动画、帧驱动与长按计时组件。
var _motion := MOTION.new()

var _connector: Control
var _panel_view: Panel
var _rows_root: Control
var _rows: Array = []
var _desc_tooltip: Control


func setup(font: Font) -> void:
	_font = font
	_build()


func _build() -> void:
	if _panel_view != null:
		return
	name = "HeroSkillMenu"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 主动上下文面板：层级从 UiLayers 取（高于铲子/悬停提示，低于宝箱与设置）。
	z_index = UiLayers.SKILL_MENU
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
	_motion.reset_hold()
	_shown = true
	_closing = false
	visible = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = Vector2.ZERO
	size = _screen
	_hide_desc(false)
	_panel_view.visible = true
	_panel_view.kill_tweens()
	_motion.kill_tweens()
	CONTENT.apply_layout(self)
	_panel_view.set_title("%s · 技 能" % hero_name)
	CONTENT.rebuild_rows(self)
	CONTENT.apply_context(self)
	_play_show()
	set_process(true)


func update_context(gold: int, can_act: bool) -> void:
	_gold = maxi(0, gold)
	_can_act = can_act
	if _shown:
		CONTENT.apply_context(self)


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
	CONTENT.apply_layout(self)
	if ui_changed:
		CONTENT.rebuild_rows(self)
		CONTENT.apply_context(self)
		_motion.show_rows_instant(_rows)


func hide_menu(animate := true) -> void:
	if not _shown:
		return
	_shown = false
	_closing = true
	_motion.reset_hold()
	_hide_desc(false)
	_motion.kill_tweens()
	_panel_view.kill_tweens()
	ROWS.kill_motion(_rows)
	if not animate:
		_visible_off()
		return

	_motion.play_hide(
		self, _panel_view, _panel_side, _ui,
		Callable(self, "_set_reveal"), Callable(self, "_visible_off")
	)


func is_showing() -> bool:
	return _shown


## 全局坐标是否落在面板上；main 用它区分「点菜单」与「点其他区域」。
func contains_global_point(point: Vector2) -> bool:
	if not _shown or not is_instance_valid(_panel_view):
		return false
	return _panel_view.get_global_rect().has_point(point)


## 面板当前全局矩形（供宝器栏避让/叠放布局用）。
func panel_global_rect() -> Rect2:
	if not is_instance_valid(_panel_view):
		return Rect2()
	return _panel_view.get_global_rect()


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

# ---------------------------------------------------------------------------
# Animation
# ---------------------------------------------------------------------------

func _play_show() -> void:
	_motion.play_show(
		self, _connector, _panel_view, _rows, _panel_side, _ui,
		Callable(self, "_set_reveal")
	)


## 悬停技能行：在行外侧展开描述框；移到另一行时原地换内容。
func _on_row_hover(index: int) -> void:
	CONTENT.hover_row(self, index)


func _hide_desc(animate := true) -> void:
	if is_instance_valid(_desc_tooltip):
		_desc_tooltip.hide_tip(animate)


func _is_passive_row(index: int) -> bool:
	if index < 0 or index >= _skills.size():
		return false
	var entry: Dictionary = _skills[index]
	return bool(entry.get("passive", false)) or str(entry.get("kind", "")) == "passive"


func _on_row_pressed(index: int) -> void:
	if _closing or not _shown:
		return
	if index < 0 or index >= _skills.size():
		return
	# 纯被动行（三头六臂）：不可点击释放，也不触发任何信号。
	if _is_passive_row(index):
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
	_motion.down(index)


func _on_row_up(index: int) -> void:
	_motion.up(index)


func _on_row_held(index: int) -> void:
	if _closing or not _shown:
		return
	if index < 0 or index >= _skills.size():
		return
	if _is_passive_row(index):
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
	_motion.reveal = value
	if is_instance_valid(_connector):
		_connector.set_reveal(value)


func _process(delta: float) -> void:
	if not _shown:
		set_process(false)
		return
	_motion.tick(self, delta, _connector)


func _visible_off() -> void:
	if _shown:
		return
	if is_instance_valid(_panel_view):
		_panel_view.visible = false
	visible = false
	_motion.reveal = 0.0
	queue_redraw()
	set_process(false)
