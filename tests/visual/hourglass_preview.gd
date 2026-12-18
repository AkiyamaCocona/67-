extends SceneTree

## 召唤失调沙漏 3× 对照：旧位置/旧半径、新位置/新半径（缩小 10%）、紧贴金框，
## 以及与其他标记（2★/3★ 星级、关键词印章+上标、隐身烟雾、七十二变朱印）共存。
## 需要真实渲染（不要加 --headless）：
##   godot --path . -s tests/visual/hourglass_preview.gd
## 输出：preview/hourglass_old_vs_new_3x.png（1600×1000；每枚令牌按 330px = 110px×3 矢量绘制）

const PV := preload("res://scripts/art/piece_view.gd")
const CLOCK := preload("res://scripts/art/piece_art_marks.gd")
const OUT_PATH := "res://preview/hourglass_old_vs_new_3x.png"
const TOKEN := 330.0
const COLS := [60.0, 520.0, 980.0]
const ROWS := [40.0, 470.0]
const LABEL_GAP := 10.0
const LABEL_H := 60.0


class OldTokenView extends Control:
	const ART := preload("res://scripts/art/piece_art.gd")
	const MARKS := preload("res://scripts/art/piece_art_marks.gd")
	const OLD_CENTER := Vector2(0.815, 0.185)
	const OLD_RADIUS := 0.135

	var piece: Dictionary = {}
	var faction_color := Color("#6d9a80")
	var star := 2

	func _draw() -> void:
		var rect := Rect2(Vector2.ZERO, size)
		ART.draw_board_token(self, rect, piece, faction_color, {
			"sick": false, "star": star, "keywords": {},
		})
		var s := minf(rect.size.x, rect.size.y)
		var pal: Dictionary = ART.palette(piece, faction_color)
		MARKS.draw_hourglass(
			self, rect.position + OLD_CENTER * s, s * OLD_RADIUS, pal
		)


var _label_font: SystemFont
var _cells: Array = []


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1600, 1000)
	var host := Control.new()
	host.size = Vector2(1600, 1000)
	root.add_child(host)
	var bg := ColorRect.new()
	bg.color = Color("#2c2a25")
	bg.size = Vector2(1600, 1000)
	host.add_child(bg)
	_label_font = SystemFont.new()
	_label_font.font_names = PackedStringArray([
		"KaiTi", "STKaiti", "楷体", "Microsoft YaHei UI", "Microsoft YaHei",
	])
	_label_font.font_weight = 600
	_label_font.allow_system_fallback = true

	var config = root.get_node_or_null("ConfigDB")
	if config == null:
		var main = load("res://main.tscn").instantiate()
		host.add_child(main)
		await process_frame
		await process_frame
		config = root.get_node("ConfigDB")
		main.queue_free()
		await process_frame
	var jade: Dictionary = config.get_piece("jade_spirit")
	var munie: Dictionary = config.get_piece("mu_nie")
	var monkey: Dictionary = config.get_piece("monkey_king")
	var jade_color := Color("#6d9a80")
	var munie_color := Color("#3f493f")
	var monkey_color := Color("#b58a45")

	# 第一行：旧位置 / 新位置 / 新位置 + 2★ + 3 印 + 右格省略号（含反²上标）。
	var old := OldTokenView.new()
	old.piece = jade
	old.faction_color = jade_color
	old.star = 2
	_place(host, old, 0, 0, "旧：中心(0.815,0.185) 半径0.135")
	_add_piece(
		host, jade, jade_color, 1, 0, 2, {"thorns": 2},
		"新：中心(0.842,0.158) 半径0.1215（-10%）"
	)
	_add_piece(
		host, jade, jade_color, 2, 0, 2,
		{"divine_shield": 1, "taunt": 1, "windfury": 1, "lifesteal": 1, "thorns": 2},
		"新 + 2★ + 3 印 + 右格省略号（吸 / 反² 上标）"
	)
	# 第二行：3★ + 减⁶；隐身烟雾 + 印章；七十二变朱印 + 3 印 + 省略号。
	_add_piece(
		host, munie, munie_color, 0, 1, 3, {"damage_cut": 6},
		"新 + 3★ + 减⁶ 上标"
	)
	var stealth := _add_piece(
		host, monkey, monkey_color, 1, 1, 1,
		{"divine_shield": 1, "taunt": 1, "windfury": 1, "lifesteal": 1, "thorns": 2},
		"新 + 1★ + 隐身烟雾 + 3 印 + 省略号"
	)
	stealth.set_stealth(true, 3)
	var transformed := _add_piece(
		host, monkey, monkey_color, 2, 1, 3,
		{"divine_shield": 1, "taunt": 1, "windfury": 1, "lifesteal": 1, "thorns": 2},
		"新 + 3★ + 七十二变「变 3」+ 3 印 + 省略号"
	)
	transformed.set_transform(true, 3)

	await create_timer(0.5).timeout
	var image := root.get_texture().get_image()
	_save_image(image, OUT_PATH)
	quit(0)


func _place(host: Control, view: Control, col: int, row: int, label_text: String) -> void:
	var pos := Vector2(COLS[col], ROWS[row])
	view.position = pos
	view.size = Vector2(TOKEN, TOKEN)
	host.add_child(view)
	var label := Label.new()
	label.text = label_text
	label.position = Vector2(pos.x, pos.y + TOKEN + LABEL_GAP)
	label.size = Vector2(TOKEN, LABEL_H)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_override("font", _label_font)
	label.add_theme_font_size_override("font_size", 22)
	label.add_theme_color_override("font_color", Color(0.93, 0.89, 0.78))
	host.add_child(label)


func _add_piece(
	host: Control,
	piece: Dictionary,
	color: Color,
	col: int,
	row: int,
	star: int,
	keywords: Dictionary,
	label_text: String
) -> Control:
	var view = PV.new()
	_place(host, view, col, row, label_text)
	view.setup(piece, color, "", PV.Mode.TOKEN)
	view.set_interactive(false)
	view.set_star(star)
	view.set_sick(true)
	view.set_hp(70, 70)
	view.set_atk(12)
	view.set_keywords(keywords)
	return view


func _save_image(image: Image, res_path: String) -> void:
	var path := ProjectSettings.globalize_path(res_path)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var error := image.save_png(path)
	print("SNAPSHOT %s error=%s" % [path, str(error)])
