extends SceneTree

## 金刚不坏「金」印视觉验收（需要真实渲染，不要加 --headless）：
##   godot --path . -s tests/visual/jingang_seal_preview.gd
## 输出：
##   preview/jingang_seal_layout.png —— [单金印][定+金][金+定(金先获)][三印+省略号][金印+关键词+沙漏]
##   preview/jingang_seal_flash.png  —— [常态金印][亮字峰值(1.15× + 辉光)]
## 只画表现层，无规则/隐藏信息；180° 翻转只翻格位，文字不旋转。

const ART := preload("res://scripts/art/piece_art.gd")
const IMMOBILIZE_ART := preload("res://scripts/art/immobilize_art.gd")
const STATUS := preload("res://scripts/art/status_seal_view.gd")
const KEYWORDS := preload("res://scripts/art/keyword_stamps.gd")
const MARKS := preload("res://scripts/art/piece_art_marks.gd")
const HP_BADGE := preload("res://scripts/art/hp_badge.gd")
const ATK_BADGE := preload("res://scripts/art/atk_badge.gd")

const PANEL := Vector2(320, 320)
const TOKEN := 280.0
const OUT_LAYOUT := "res://preview/jingang_seal_layout.png"
const OUT_FLASH := "res://preview/jingang_seal_flash.png"


class TokenView extends Control:
	var piece: Dictionary = {}
	var color := Color("#b58a45")
	var keys: Array = []
	var keywords: Dictionary = {}
	var star := 2
	var sick := false
	var immobilized := false
	var flash_progress := -1.0
	var font: Font

	func _draw() -> void:
		var rect := Rect2(Vector2.ZERO, size)
		var s := minf(size.x, size.y)
		ART.draw_board_token(self, rect, piece, color, {
			"sick": sick, "star": star, "keywords": {}, "draw_keywords": false,
			"font": font,
		})
		if immobilized:
			IMMOBILIZE_ART.draw_token_frame(self, size, 1.0, 1.0)
			IMMOBILIZE_ART.draw_token_chains(self, size, 1.0, 1.0)
		STATUS.draw(self, size, keys, font, 1.0, flash_progress)
		if not keywords.is_empty():
			var pal: Dictionary = ART.palette(piece, color)
			KEYWORDS.draw(self, rect, s, keywords, pal, sick)
		if sick:
			var pal: Dictionary = ART.palette(piece, color)
			MARKS.draw_hourglass(self, rect.position + Vector2(0.842, 0.158) * s, s * 0.1215, pal)
		HP_BADGE.draw(self, size, 6, 10, font, 10)
		ATK_BADGE.draw(self, size, 4, font, 4)


func _piece() -> Dictionary:
	return {
		"id": "monkey_king", "name_key": "", "faction": "zoo", "rarity": 1, "cost": 3,
		"stats": {"hp": 10, "atk": 4, "mov": 2, "rng": 1},
		"abilities": ["basic_attack"], "traits": [],
		"visual": {"motif": "monkey"},
	}


func _make_panel(index: int) -> Control:
	var panel := Control.new()
	panel.position = Vector2(PANEL.x * index, 0.0)
	panel.size = PANEL
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.clip_contents = true
	var bg := ColorRect.new()
	bg.color = Color("#efe5cc")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.add_child(bg)
	root.add_child(panel)
	return panel


func _token(panel: Control) -> TokenView:
	var view := TokenView.new()
	view.size = Vector2.ONE * TOKEN
	view.position = (PANEL - view.size) * 0.5
	view.piece = _piece()
	view.font = KEYWORDS.seal_font()
	panel.add_child(view)
	return view


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1600, 1000)
	var panels: Array = []

	var single := _make_panel(0)
	var v1 := _token(single)
	v1.keys = ["jin"]

	var both := _make_panel(1)
	var v2 := _token(both)
	v2.keys = ["ding", "jin"]
	v2.immobilized = true

	var jin_first := _make_panel(2)
	var v3 := _token(jin_first)
	v3.keys = ["jin", "ding"]
	v3.immobilized = true

	var overflow := _make_panel(3)
	var v4 := _token(overflow)
	v4.keys = ["ding", "jin", "x", "y"]

	var coexist := _make_panel(4)
	var v5 := _token(coexist)
	v5.keys = ["ding", "jin"]
	v5.immobilized = true
	v5.sick = true
	v5.keywords = {
		"divine_shield": 1, "taunt": 1, "windfury": 1,
		"thorns": 2, "damage_cut": 4,
	}
	panels.append_array([single, both, jin_first, overflow, coexist])
	await process_frame
	await process_frame
	_save(panels, OUT_LAYOUT)

	for panel in panels:
		panel.queue_free()
	await process_frame

	var flash_panels: Array = []
	var normal := _make_panel(0)
	var vn := _token(normal)
	vn.keys = ["jin"]
	flash_panels.append(normal)
	var peak := _make_panel(1)
	var vp := _token(peak)
	vp.keys = ["jin"]
	vp.flash_progress = STATUS.FLASH_PEAK / STATUS.FLASH_TOTAL
	flash_panels.append(peak)
	await process_frame
	await process_frame
	_save(flash_panels, OUT_FLASH)

	for panel in flash_panels:
		panel.queue_free()
	await process_frame
	quit(0)


func _save(panels: Array, out_path: String) -> void:
	var img := root.get_texture().get_image()
	var out := Image.create(
		int(PANEL.x) * panels.size(), int(PANEL.y), false, Image.FORMAT_RGBA8
	)
	for i in panels.size():
		var panel: Control = panels[i]
		var pos: Vector2 = panel.global_position
		var region := img.get_region(
			Rect2i(int(pos.x), int(pos.y), int(PANEL.x), int(PANEL.y))
		)
		region.convert(Image.FORMAT_RGBA8)
		out.blit_rect(
			region, Rect2i(0, 0, int(PANEL.x), int(PANEL.y)),
			Vector2i(int(PANEL.x) * i, 0)
		)
	var path := ProjectSettings.globalize_path(out_path)
	var err := out.save_png(path)
	print("SNAPSHOT %s error=%s" % [path, str(err)])
