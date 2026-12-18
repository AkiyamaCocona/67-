extends SceneTree

## 定身术新动画视觉验收：巨大「定」自目标格上方缓缓压落；
## 含「连续两个己方回合、两个不同目标、两次完整施放」的对照 / 时序截图。
## 用法（需要真实渲染，不要加 --headless）：
##   godot --path . -s tests/visual/immobilize_glyph_preview.gd
## 输出（preview/）：
##   immobilize_glyph_turn1.png  —— 回合 1 / 目标 A 的 5 帧
##   immobilize_glyph_turn2.png  —— 回合 2 / 目标 B 的 5 帧（effect_id 仍为 1）
##   immobilize_glyph_two_turns.png —— 两行对照总图（上=回合1，下=回合2）
## 帧顺序：结印 0.10s → 墨绳 0.36s → 巨定下降 0.68s → 将落 0.90s → 命中 1.06s。

const FX := preload("res://scripts/board/immobilize_fx.gd")
const ART := preload("res://scripts/art/immobilize_art.gd")
const PIECE_ART := preload("res://scripts/art/piece_art.gd")

const LANE := Vector2(320, 320)
const FRAMES := [0.10, 0.36, 0.68, 0.90, 1.06]
const OUT_DIR := "res://preview"


class CastLane extends Control:
	var fx = null
	var target_view: Control

	func setup(target_piece: Dictionary, color: Color, cell: float) -> void:
		if is_instance_valid(fx):
			fx.queue_free()
		if is_instance_valid(target_view):
			target_view.queue_free()
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip_contents = true
		var bg := ColorRect.new()
		bg.color = Color("#efe5cc")
		bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(bg)
		target_view = Control.new()
		target_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
		target_view.position = Vector2(LANE.x * 0.5 - cell * 0.5, LANE.y * 0.5 - cell * 0.5)
		target_view.size = Vector2.ONE * cell
		target_view.draw.connect(draw_token.bind(target_piece, color))
		add_child(target_view)
		fx = FX.new()
		fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(fx)
		fx.set_process(false)
		fx._from = Vector2(LANE.x * 0.30, LANE.y * 0.5)
		fx._to = Vector2(LANE.x * 0.5, LANE.y * 0.5)
		fx._cell = cell
		fx._ensure_glyph_node()
		fx._glyph_node.position = fx._to - Vector2.ONE * cell * 0.5
		fx._glyph_node.size = Vector2.ONE * cell

	func draw_token(piece: Dictionary, color: Color) -> void:
		PIECE_ART.draw_board_token(
			target_view, Rect2(Vector2.ZERO, target_view.size), piece, color,
			{"star": 1, "enemy": true}
		)

	func set_time(t: float) -> void:
		fx._time = t
		target_view.queue_redraw()
		fx.queue_redraw()
		if is_instance_valid(fx._glyph_node):
			fx._glyph_node.queue_redraw()


func _piece(id: String, motif: String) -> Dictionary:
	return {
		"id": id, "name_key": "", "faction": "ink_court", "rarity": 1, "cost": 3,
		"stats": {"hp": 10, "atk": 4, "mov": 2, "rng": 1},
		"abilities": ["basic_attack"], "traits": [], "visual": {"motif": motif},
	}


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1600, 1000)
	var lane := CastLane.new()
	lane.size = LANE
	root.add_child(lane)
	# 回合 1：目标 A = 墨刀客；回合 2：目标 B = 墨笔客（不同 unit_id，effect_id 均=1）。
	lane.setup(_piece("ink_blade", "blade"), Color("#3f493f"), LANE.y * 0.86)
	await process_frame
	var row1: Array = await _capture(lane)

	lane.setup(_piece("ink_scribe", "brush"), Color("#3f493f"), LANE.y * 0.86)
	await process_frame
	var row2: Array = await _capture(lane)

	_save_row(row1, "turn1")
	_save_row(row2, "turn2")
	var path := ProjectSettings.globalize_path(OUT_DIR + "/immobilize_glyph_two_turns.png")
	var err := _compose(row1, row2).save_png(path)
	print("SNAPSHOT %s error=%s" % [path, str(err)])
	lane.free()
	quit(0)


func _capture(lane: CastLane) -> Array:
	var out: Array = []
	for t in FRAMES:
		lane.set_time(float(t))
		await process_frame
		await process_frame
		out.append(_grab(lane))
	return out


func _grab(lane: Control) -> Image:
	var img := root.get_texture().get_image()
	var p := lane.global_position
	var region := img.get_region(Rect2i(int(p.x), int(p.y), int(LANE.x), int(LANE.y)))
	region.convert(Image.FORMAT_RGBA8)
	return region


func _save_row(row: Array, name: String) -> void:
	var w := int(LANE.x) * row.size()
	var out := Image.create(w, int(LANE.y), false, Image.FORMAT_RGBA8)
	for i in row.size():
		out.blit_rect(
			row[i], Rect2i(0, 0, int(LANE.x), int(LANE.y)),
			Vector2i(int(LANE.x) * i, 0)
		)
	var path := ProjectSettings.globalize_path(OUT_DIR + "/immobilize_glyph_%s.png" % name)
	var err := out.save_png(path)
	print("SNAPSHOT %s error=%s" % [path, str(err)])


func _compose(row1: Array, row2: Array) -> Image:
	var out := Image.create(
		int(LANE.x) * FRAMES.size(), int(LANE.y) * 2, false, Image.FORMAT_RGBA8
	)
	out.fill(Color("#2c2a25"))
	for i in FRAMES.size():
		out.blit_rect(
			row1[i], Rect2i(0, 0, int(LANE.x), int(LANE.y)),
			Vector2i(int(LANE.x) * i, 0)
		)
		out.blit_rect(
			row2[i], Rect2i(0, 0, int(LANE.x), int(LANE.y)),
			Vector2i(int(LANE.x) * i, int(LANE.y))
		)
	return out
