extends Panel

## 沙盒调整面板本体：宣纸底金框 + 朱印「调」+ 攻击 / 生命两行增减按钮 + 重置。
## 只负责节点装配、数值显示与编辑状态切换；样式 / 布局落点 / 输入框为静态叶子。
## 调整是否合法 / 执行由核心与 main_sandbox_adjust 决定（视图不直接改状态）。

signal step_pressed(stat: String, delta: int)
signal value_submitted(stat: String, target: int)
signal reset_pressed

const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")
const ShopStyle := preload("res://scripts/shop/shop_style.gd")
const StatRules := preload("res://core/rules/sandbox_stat_rules.gd")
const STYLE := preload("res://scripts/sandbox/sandbox_stat_menu_style.gd")
const EDIT := preload("res://scripts/sandbox/sandbox_stat_menu_edit.gd")
const PLACE := preload("res://scripts/sandbox/sandbox_stat_menu_place.gd")

const ATK_LABEL := "攻 击"
const HP_LABEL := "生 命"
const RESET_LABEL := "重 置"
const SEAL_LABEL := "调"
const DEFAULT_TITLE := "沙 盒 调 整"
const FOOTER_TEXT := "点数值输入 · 右键关闭"

var _font: Font
var _ui := 1.0
var _title_text := DEFAULT_TITLE
var _atk := 0
var _hp := 0
var _max_hp := 0
var _editing_stat := ""

var _paper: ColorRect
var _inner: Panel
var _seal: Panel
var _seal_label: Label
var _title: Label
var _rule: ColorRect
var _atk_label: Label
var _hp_label: Label
var _atk_steps: Array = []
var _hp_steps: Array = []
var _atk_value: Button
var _hp_value: Button
var _reset_button: Button
var _footer: Label
var _edit: LineEdit
var _slots_rel := {}


func setup(font: Font) -> void:
	_font = font
	if _paper != null:
		return
	_build()


func _build() -> void:
	name = "SandboxStatPanel"
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	add_theme_stylebox_override("panel", LobbyTheme.make_paper_style())
	_build_chrome()
	_build_rows()
	_build_edit()


func _build_chrome() -> void:
	_paper = LobbyTheme.make_paper_rect()
	_paper.name = "StatPaper"
	_paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_paper)

	_inner = Panel.new()
	_inner.name = "StatInnerFrame"
	_inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_inner.add_theme_stylebox_override("panel", ShopStyle.make_inner_style())
	add_child(_inner)

	_seal = Panel.new()
	_seal.name = "StatSeal"
	_seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_seal.rotation = -0.055
	_seal.add_theme_stylebox_override("panel", ShopStyle.make_seal_style())
	add_child(_seal)
	_seal_label = LobbyTheme.make_label(_font, SEAL_LABEL, 15, Color("#f0e4c8"))
	_seal_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_seal_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_seal_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_seal.add_child(_seal_label)

	_title = LobbyTheme.make_label(_font, DEFAULT_TITLE, 17, LobbyTheme.INK)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title.clip_text = true
	add_child(_title)

	_rule = ColorRect.new()
	_rule.name = "StatRule"
	_rule.color = Color(STYLE.GOLD.r, STYLE.GOLD.g, STYLE.GOLD.b, 0.42)
	_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rule)


func _build_rows() -> void:
	_atk_label = STYLE.make_label(self, _font, "AtkLabel", ATK_LABEL, ShopStyle.ink(0.82))
	_hp_label = STYLE.make_label(self, _font, "HpLabel", HP_LABEL, ShopStyle.ink(0.82))
	_atk_steps = STYLE.make_steps(self, _font, "Atk", StatRules.STAT_ATK, _on_step_pressed)
	_hp_steps = STYLE.make_steps(self, _font, "Hp", StatRules.STAT_HP, _on_step_pressed)
	_atk_value = STYLE.make_value_button(
		self, _font, "AtkValue", StatRules.STAT_ATK, begin_edit
	)
	_hp_value = STYLE.make_value_button(
		self, _font, "HpValue", StatRules.STAT_HP, begin_edit
	)
	_reset_button = STYLE.make_button(self, _font, "ResetButton", RESET_LABEL)
	_reset_button.add_theme_color_override("font_color", STYLE.SEAL_RED)
	_reset_button.pressed.connect(_on_reset_pressed)
	_footer = LobbyTheme.make_label(_font, FOOTER_TEXT, 10, ShopStyle.ink(0.42))
	_footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_footer.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_footer)


func _build_edit() -> void:
	var value_edit: LineEdit = EDIT.new()
	value_edit.setup(_font)
	_edit = value_edit
	add_child(_edit)
	_edit.committed.connect(_on_edit_committed)
	_edit.cancelled.connect(cancel_edit)


func apply_layout(metrics: Dictionary) -> void:
	PLACE.apply(self, metrics)


func set_content(title: String, atk: int, hp: int, max_hp: int) -> void:
	_title_text = title if title != "" else DEFAULT_TITLE
	_title.text = _title_text
	_atk = atk
	_hp = hp
	_max_hp = max_hp
	_refresh_value_buttons()


func sync_values(atk: int, hp: int, max_hp: int) -> void:
	_atk = atk
	_hp = hp
	_max_hp = max_hp
	_refresh_value_buttons()


static func format_value(stat: String, atk: int, hp: int, max_hp: int) -> String:
	if stat == StatRules.STAT_ATK:
		return str(atk)
	if hp == max_hp:
		return str(hp)
	return "%d/%d" % [hp, max_hp]


func _refresh_value_buttons() -> void:
	if is_instance_valid(_atk_value):
		_atk_value.text = format_value(StatRules.STAT_ATK, _atk, _hp, _max_hp)
	if is_instance_valid(_hp_value):
		_hp_value.text = format_value(StatRules.STAT_HP, _atk, _hp, _max_hp)


func _on_step_pressed(stat: String, delta: int) -> void:
	if _editing_stat != "":
		commit_edit()
	step_pressed.emit(stat, delta)


func _on_reset_pressed() -> void:
	if _editing_stat != "":
		cancel_edit()
	reset_pressed.emit()


# ---------------------------------------------------------------------------
# Inline value editing
# ---------------------------------------------------------------------------

func begin_edit(stat: String) -> void:
	if stat != StatRules.STAT_ATK and stat != StatRules.STAT_HP:
		return
	if _editing_stat == stat:
		return
	if _editing_stat != "":
		commit_edit()
	_editing_stat = stat
	var button := _value_button_for(stat)
	if is_instance_valid(button):
		button.visible = false
	_edit.begin(_edit_value_for(stat))
	place_edit(stat)


## 回车 / 失焦提交：合法数字发 value_submitted；空 / 非法恢复原值不发信号。
func commit_edit() -> bool:
	if _editing_stat == "":
		return false
	var raw: String = _edit.sanitized()
	var stat := _finish_edit()
	if raw == "":
		return false
	value_submitted.emit(stat, clampi(int(raw), 0, StatRules.STAT_MAX))
	return true


## ESC 取消：恢复原值，不发信号。
func cancel_edit() -> void:
	if _editing_stat == "":
		return
	_finish_edit()


func _finish_edit() -> String:
	var stat := _editing_stat
	_editing_stat = ""
	_edit.close_edit()
	_show_value_button(stat)
	_refresh_value_buttons()
	return stat


func _edit_value_for(stat: String) -> int:
	return _atk if stat == StatRules.STAT_ATK else maxi(0, _max_hp)


func place_edit(stat: String) -> void:
	if _slots_rel.has(stat):
		var rel: Rect2 = _slots_rel[stat]
		_edit.position = rel.position
		_edit.size = rel.size


func _show_value_button(stat: String) -> void:
	var button := _value_button_for(stat)
	if is_instance_valid(button):
		button.visible = true


func _on_edit_committed(_raw_digits: String) -> void:
	commit_edit()


# ---------------------------------------------------------------------------
# Accessors / animation
# ---------------------------------------------------------------------------

func value_text(stat: String) -> String:
	return format_value(stat, _atk, _hp, _max_hp)


func title_text() -> String:
	return _title_text


func is_editing() -> bool:
	return _editing_stat != ""


func editing_stat() -> String:
	return _editing_stat


func line_edit() -> LineEdit:
	return _edit


func value_button(stat: String) -> Button:
	return _value_button_for(stat)


func _value_button_for(stat: String) -> Button:
	if stat == StatRules.STAT_ATK:
		return _atk_value
	if stat == StatRules.STAT_HP:
		return _hp_value
	return null


func step_button(stat: String, delta: int) -> Button:
	var index := STYLE.STEP_DELTAS.find(delta)
	if index < 0:
		return null
	var buttons: Array = _atk_steps if stat == StatRules.STAT_ATK \
		else _hp_steps if stat == StatRules.STAT_HP else []
	if index >= buttons.size():
		return null
	return buttons[index]


func reset_button() -> Button:
	return _reset_button
