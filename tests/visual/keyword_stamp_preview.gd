extends Control

## 关键词印章预览：勾选任意关键词，实时查看令牌左右两列的朱砂小印。
## 打开方式：godot --path . tests/visual/keyword_stamp_preview.tscn
## 截图模式：加 `-- --snapshot`，0.8 秒后保存 PNG 并退出。

const PIECE_VIEW := preload("res://scripts/art/piece_view.gd")
const KEYWORD_STAMPS := preload("res://scripts/art/keyword_stamps.gd")

const PIECE := {
	"id": "monkey_king",
	"rarity": 3,
	"visual": {"theme": "wukong", "motif": "monkey"},
	"stats": {"hp": 70, "atk": 12},
}
const SIZES := [64.0, 86.0, 120.0, 168.0, 220.0]
const GALLERY_SIZE := 86.0
const GALLERY_GAP := 18.0
const LABELS := {
	"divine_shield": "圣盾",
	"taunt": "嘲讽",
	"dodge": "闪避",
	"windfury": "风怒",
	"lifesteal": "吸血",
	"thorns": "荆棘",
	"damage_cut": "减伤",
	"counterattack": "反击",
	"first_strike": "先攻",
}
const TOKEN_X := 330.0
const TOKEN_Y := 150.0
const GALLERY_Y := 430.0

var _acquired: Array = []
var _thorns := 2
var _damage_cut := 2
var _star := 2
var _sick := true
var _stealth := false
var _views: Array = []
var _gallery_views: Array = []
var _order_label: Label


func _ready() -> void:
	# 默认全员拥有 8 个关键词；先攻作为固有词条最旧，8 个都在时它先被挤出；
	# 默认 sick=true（沙漏）时 8 个触发省略号，只展示最近若干枚（3 枚）。
	_acquired = [
		"first_strike", "divine_shield", "taunt", "dodge",
		"windfury", "lifesteal", "thorns", "damage_cut", "counterattack",
	]
	_apply_ui_font()
	_build_background()
	_build_controls()
	_build_tokens()
	_build_gallery()
	_refresh()
	if "--snapshot" in OS.get_cmdline_user_args():
		await get_tree().create_timer(0.8).timeout
		var image := get_viewport().get_texture().get_image()
		var path := ProjectSettings.globalize_path("user://keyword_stamp_preview.png")
		image.save_png(path)
		print("KEYWORD_PREVIEW_SNAPSHOT %s" % path)
		get_tree().quit()


## 中文标签用楷体优先的系统字体；Godot 默认字体不含 CJK 字形。
func _apply_ui_font() -> void:
	var font := SystemFont.new()
	font.font_names = PackedStringArray([
		"KaiTi", "STKaiti", "楷体", "Microsoft YaHei UI", "Microsoft YaHei",
	])
	font.font_weight = 500
	font.allow_system_fallback = true
	var preview_theme := Theme.new()
	preview_theme.default_font = font
	theme = preview_theme


func _build_background() -> void:
	var bg := ColorRect.new()
	bg.color = Color("#33302a")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var title := Label.new()
	title.text = "关键词印章预览  ·  Keyword stamps"
	title.position = Vector2(40, 22)
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(0.94, 0.90, 0.80))
	add_child(title)

	var hint := Label.new()
	hint.text = "勾选关键词，实时查看令牌左/右两列的朱砂小印（有沙漏最多 4 枚，无沙漏最多 5 枚）。"
	hint.position = Vector2(40, 58)
	hint.add_theme_color_override("font_color", Color(0.78, 0.74, 0.64))
	add_child(hint)


func _build_controls() -> void:
	var box := VBoxContainer.new()
	box.position = Vector2(40, 100)
	box.add_theme_constant_override("separation", 4)
	add_child(box)

	for keyword_id in KEYWORD_STAMPS.ORDER:
		var check := CheckBox.new()
		check.text = "%s  %s" % [
			KEYWORD_STAMPS.GLYPHS[keyword_id], LABELS.get(keyword_id, keyword_id)
		]
		check.button_pressed = true
		check.toggled.connect(func(pressed: bool) -> void:
			_acquired.erase(keyword_id)
			if pressed:
				_acquired.append(keyword_id)
			_refresh()
		)
		box.add_child(check)

	var thorns_row := HBoxContainer.new()
	var thorns_label := Label.new()
	thorns_label.text = "荆棘数值"
	thorns_row.add_child(thorns_label)
	var thorns_spin := SpinBox.new()
	thorns_spin.min_value = 1
	thorns_spin.max_value = 99
	thorns_spin.value = _thorns
	thorns_spin.value_changed.connect(func(value: float) -> void:
		_thorns = int(value)
		_refresh()
	)
	thorns_row.add_child(thorns_spin)
	box.add_child(thorns_row)

	var cut_row := HBoxContainer.new()
	var cut_label := Label.new()
	cut_label.text = "减伤数值"
	cut_row.add_child(cut_label)
	var cut_spin := SpinBox.new()
	cut_spin.min_value = 1
	cut_spin.max_value = 99
	cut_spin.value = _damage_cut
	cut_spin.value_changed.connect(func(value: float) -> void:
		_damage_cut = int(value)
		_refresh()
	)
	cut_row.add_child(cut_spin)
	box.add_child(cut_row)

	var star_row := HBoxContainer.new()
	var star_label := Label.new()
	star_label.text = "三合星级"
	star_row.add_child(star_label)
	var star_pick := OptionButton.new()
	for star in [1, 2, 3]:
		star_pick.add_item("%d 星" % star)
	star_pick.selected = _star - 1
	star_pick.item_selected.connect(func(index: int) -> void:
		_star = index + 1
		_refresh()
	)
	star_row.add_child(star_pick)
	box.add_child(star_row)

	var sick_check := CheckBox.new()
	sick_check.text = "召唤失调（右上沙漏）"
	sick_check.button_pressed = _sick
	sick_check.toggled.connect(func(pressed: bool) -> void:
		_sick = pressed
		_refresh()
	)
	box.add_child(sick_check)

	var stealth_check := CheckBox.new()
	stealth_check.text = "隐身烟雾（印章仍在上层）"
	stealth_check.button_pressed = _stealth
	stealth_check.toggled.connect(func(pressed: bool) -> void:
		_stealth = pressed
		_refresh()
	)
	box.add_child(stealth_check)

	_order_label = Label.new()
	_order_label.add_theme_color_override("font_color", Color(0.78, 0.74, 0.64))
	_order_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_order_label.custom_minimum_size = Vector2(270, 0)
	box.add_child(_order_label)


func _build_tokens() -> void:
	var x := TOKEN_X
	for side in SIZES:
		var label := Label.new()
		label.text = "%d px" % int(side)
		label.position = Vector2(x, TOKEN_Y - 26)
		add_child(label)

		var view = PIECE_VIEW.new()
		view.position = Vector2(x, TOKEN_Y)
		view.size = Vector2(side, side)
		add_child(view)
		view.setup(PIECE, Color("#3f493f"), "", PIECE_VIEW.Mode.TOKEN)
		view.set_interactive(false)
		view.set_hp(70, 70)
		view.set_atk(12)
		_views.append(view)
		x += side + 26.0


## 单枚印章对照：每枚令牌只带一个关键词，方便逐个看印面。
func _build_gallery() -> void:
	var header := Label.new()
	header.text = "单枚对照（固定显示）"
	header.position = Vector2(TOKEN_X, GALLERY_Y)
	add_child(header)

	var x := TOKEN_X
	for keyword_id in KEYWORD_STAMPS.ORDER:
		var view = PIECE_VIEW.new()
		view.position = Vector2(x, GALLERY_Y + 28)
		view.size = Vector2(GALLERY_SIZE, GALLERY_SIZE)
		add_child(view)
		view.setup(PIECE, Color("#3f493f"), "", PIECE_VIEW.Mode.TOKEN)
		view.set_interactive(false)
		view.set_hp(70, 70)
		view.set_atk(12)
		view.set_keywords({keyword_id: 1})

		var label := Label.new()
		label.text = "%s\n%s" % [
			KEYWORD_STAMPS.GLYPHS[keyword_id], LABELS.get(keyword_id, keyword_id)
		]
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.position = Vector2(x, GALLERY_Y + 28 + GALLERY_SIZE + 4)
		label.size = Vector2(GALLERY_SIZE, 40)
		add_child(label)

		_gallery_views.append(view)
		x += GALLERY_SIZE + GALLERY_GAP


func _keywords() -> Dictionary:
	var result: Dictionary = {}
	for keyword_id in _acquired:
		if keyword_id == "thorns":
			result[keyword_id] = _thorns
		elif keyword_id == "damage_cut":
			result[keyword_id] = _damage_cut
		else:
			result[keyword_id] = 1
	return result


func _keyword_label(keyword_id: String) -> String:
	return "%s%s" % [
		KEYWORD_STAMPS.GLYPHS.get(keyword_id, "?"),
		LABELS.get(keyword_id, keyword_id),
	]


func _refresh() -> void:
	var keywords := _keywords()
	for view in _views:
		if not is_instance_valid(view):
			continue
		view.set_star(_star)
		view.set_sick(_sick)
		view.set_stealth(_stealth, 3)
		view.set_keywords(keywords)
	if is_instance_valid(_order_label):
		var acquired_text: Array = []
		for keyword_id in _acquired:
			acquired_text.append(_keyword_label(keyword_id))
		var shown_text: Array = []
		for keyword_id in KEYWORD_STAMPS.visible_keywords(keywords, _sick):
			shown_text.append(_keyword_label(keyword_id))
		if KEYWORD_STAMPS.has_overflow(keywords, _sick):
			shown_text.append("⋮")
		_order_label.text = "获得顺序（旧 → 新）：%s\n令牌显示：%s" % [
			" → ".join(PackedStringArray(acquired_text)),
			"、".join(PackedStringArray(shown_text)),
		]
