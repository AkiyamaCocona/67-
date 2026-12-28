extends SceneTree

## 安检墙敌我边框预览（真实渲染，供肉眼核对；纯生成物）：
## - 上排：己方（金黄框）1×3 / 1×2 / 1×1（满血白字）；
## - 下排：敌方（朱红框）1×3 / 1×2 / 1×1（未满血红字，核对红框与 HP 红字可区分）。
## 用法（需要真实渲染，不要加 --headless）：
##   F:\godot\Godot_v4.7-stable_win64_console.exe --path . -s tests/visual/wall_side_frames_preview.gd
## 产物：preview/wall_side_frames_1600x900.png（预览图不进 git）

const WallArt := preload("res://scripts/art/wall_art.gd")
const OUT_DIR := "res://preview"
const SCREEN := Vector2i(1600, 900)
const CELL := 120.0


class WallCanvas extends Control:
	var font: Font
	var label_font: Font

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("#e9dfc6"))
		var rows := [
			{"enemy": false, "title": "己方（金黄框）", "y": 70.0},
			{"enemy": true, "title": "敌方（朱红框）", "y": 480.0},
		]
		for row in rows:
			var enemy: bool = bool(row["enemy"])
			var y: float = float(row["y"])
			draw_string(label_font, Vector2(64.0, y - 26.0), str(row["title"]),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color("#2a2620"))
			var x := 64.0
			for count in [3, 2, 1]:
				var cell_count := int(count)
				var rects: Array = []
				for i in cell_count:
					rects.append(Rect2(x + float(i) * CELL, y, CELL, CELL))
				var block: Rect2 = WallArt.block_rect(rects)
				var max_hp := 30 * cell_count
				var hp := max_hp if not enemy else max_hp - 2 * cell_count
				WallArt.draw(self, block, {
					"hp": hp, "max_hp": max_hp, "enemy": enemy,
					"appear": 1.0, "flash": 0.0, "destroy": 0.0,
					"shake": Vector2.ZERO, "cell_count": cell_count,
				}, font)
				x += float(cell_count) * CELL + 90.0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = SCREEN
	var host := Control.new()
	host.size = Vector2(SCREEN)
	root.add_child(host)
	var canvas := WallCanvas.new()
	canvas.size = Vector2(SCREEN)
	var hp_font := SystemFont.new()
	hp_font.font_names = PackedStringArray(["Arial", "Segoe UI", "Verdana"])
	hp_font.font_weight = 700
	var label_font := SystemFont.new()
	label_font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "SimHei"])
	label_font.font_weight = 700
	canvas.font = hp_font
	canvas.label_font = label_font
	host.add_child(canvas)
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var path := ProjectSettings.globalize_path(OUT_DIR.path_join("wall_side_frames_1600x900.png"))
	var error := image.save_png(path)
	print("SNAPSHOT %s error=%s" % [path, str(error)])
	print("wall side frames preview: OK")
	quit(0)
