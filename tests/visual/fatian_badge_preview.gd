extends SceneTree

## 法天象地徽记第三轮表现视觉验收：
## 1) 1366×768 / 1600×1000 真实主场景落定帧——两下角新徽记（圆盾+剑 / 血滴 + 数字 60 + 底衬）、
##    中心状态印章、左上关键词印章；
## 2) 3× 局部放大九宫（核对底衬不随徽记放大、剑尖不越外框、不压中心印章/关键词）；
## 3) 受伤态（HP 30 / 60，红色数字 + 图标 + 底衬）；
## 4) 180° 客机视角（只翻格位，图标文字不旋转、底衬不越界）。
## 用法（需要真实渲染，不要加 --headless）：
##   godot --path . -s tests/visual/fatian_badge_preview.gd
## 产物：preview/fatian_badge_*.png（图片不进 git）

const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const StarRulesScript := preload("res://core/rules/star_rules.gd")
const BadgeArtScript := preload("res://scripts/art/fatian_badge_art.gd")

const OUT_DIR := "res://preview"
const MONKEY_ID := "preview_fatian_monkey"
const CENTER := Vector2i(3, 5)
const FATIAN_ID := "monkey_enhance_fatiang"
const JINGANG_ID := "monkey_enhance_jingang"


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await _capture(Vector2i(1366, 768), "fatian_badge_1366x768.png", {}, false)
	await _capture(Vector2i(1600, 1000), "fatian_badge_1600x1000.png", {}, true)
	await _capture(Vector2i(1600, 1000), "fatian_badge_hurt.png", {"hurt": true}, false)
	await _capture(Vector2i(1600, 1000), "fatian_badge_flipped.png", {"flip": true}, false)
	quit(0)


func _capture(target: Vector2i, file_name: String, opts: Dictionary, save_zoom: bool) -> void:
	var main = await _build_scene(target, opts)
	var state = main._local_turn_flow.director.state
	var board = main._board
	var image := root.get_texture().get_image()

	_save_image(image, file_name)
	if save_zoom:
		var fp_cells: Array = state.board.footprint_of(MONKEY_ID)
		var fp_box: Rect2 = board.footprint_global_rect(fp_cells)
		var scale: Vector2 = Vector2(image.get_size()) / Vector2(main.size)
		var crop := Rect2(fp_box.position * scale, fp_box.size * scale).grow(10.0)
		crop = crop.intersection(Rect2(0, 0, target.x, target.y))
		_save_zoom(image, crop, 3, "fatian_badge_zoom3x.png")
		# 同时存一张九宫原尺寸裁切，便于核对底衬与数字相对位置。
		_save_region(image, crop, "fatian_badge_nine_cells.png")

	# 打印关键几何供人工核对（底衬外径 0.153 cell、图标外扩 0.154 cell、inset 0.16 cell）。
	var badge = _find_badge(board.get("_fatian_layer"))
	if is_instance_valid(badge):
		var cell := minf(badge.size.x, badge.size.y) / 3.0
		var centers: Dictionary = BadgeArtScript.badge_centers(
			Rect2(Vector2.ZERO, badge.size), cell
		)
		var vs: Vector2 = BadgeArtScript.badge_view_size(cell)
		print("FATIAN_BADGE %s cell=%.3f inset_center_atk=%s hp=%s badge_view=%.3f scale=%.2f" % [
			file_name, cell, str(centers["atk"]), str(centers["hp"]), vs.x,
			BadgeArtScript.BADGE_SCALE
		])

	main.queue_free()
	await process_frame
	await process_frame


func _build_scene(target: Vector2i, opts: Dictionary):
	root.size = target
	var scene: PackedScene = load("res://main.tscn")
	var main = scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame

	var state = main._local_turn_flow.director.state
	var config = root.get_node_or_null("ConfigDB")
	if state == null or config == null:
		_fail("missing state / ConfigDB")
		return main
	var player = state.get_player("player")
	player.gold = 100
	player.shop_level = 5
	var piece: Dictionary = config.get_piece("monkey_king")
	var base: Dictionary = StarRulesScript.base_stats_for(piece, 3)
	var unit = BattleUnitScript.new()
	unit.setup_from_data(MONKEY_ID, "monkey_king", piece, "player", CENTER, 3)
	unit.max_hp = int(base.get("hp", 3))
	unit.hp = unit.max_hp
	unit.atk = int(base.get("atk", 3))
	unit.entered_board_this_turn = false
	unit.summoned_this_turn = false
	unit.has_acted_this_turn = false
	unit.entry_seq = state.next_entry_seq()
	unit.set_enhancements([FATIAN_ID, JINGANG_ID])
	unit.keyword_stacks["first_strike"] = 1
	unit.status_seal_order["jin"] = 1
	state.board.place(MONKEY_ID, CENTER)
	player.add_unit(unit)

	# 形态放大（3★ 面板 hp/atk 12 × 5 = 60）+ 9 格 footprint。
	var cells: Array[Vector2i] = []
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			cells.append(CENTER + Vector2i(dx, dy))
	state.board.place_footprint(MONKEY_ID, cells)
	unit.fatian_form = {
		"active": true, "center": CENTER, "mult": 5,
		"base_atk": int(unit.atk), "base_max_hp": int(unit.max_hp),
		"base_hp": int(unit.hp), "saved_quotas": {},
		"footprint_radius": 1, "attack_radius": 3, "move_radius": 1,
	}
	unit.fatian_active = true
	unit.atk = int(unit.atk) * 5
	unit.max_hp = int(unit.max_hp) * 5
	unit.hp = int(unit.hp) * 5
	if bool(opts.get("hurt", false)):
		unit.hp = maxi(1, int(unit.max_hp) / 2)

	state.fatian_seq = 1
	state.fatian_events = [{
		"type": "fatian_cast", "caster_id": MONKEY_ID, "side": "player",
		"center": {"col": CENTER.x, "row": CENTER.y},
		"cells": _cells_dict(), "mult": 5, "gold_cost": 3,
		"picked_treasures": [], "shield_broken": false,
	}]
	main._sync_all()

	# 展开动画走表现队列（2.4s）；等待其落定，再强制推进一次确保 phase=active。
	await create_timer(2.7).timeout
	var form = _find_form(main._board.get("_fatian_layer"))
	if is_instance_valid(form):
		form.advance(3.0)
	if bool(opts.get("flip", false)):
		main._board.set_board_flip(true)
		main._sync_all()
	elif bool(opts.get("hurt", false)):
		main._sync_all()
	await create_timer(0.4).timeout
	return main


func _cells_dict() -> Array:
	var out: Array = []
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			out.append({"col": CENTER.x + dx, "row": CENTER.y + dy})
	return out


func _find_form(node) -> Object:
	if node.name == "FatianForm":
		return node
	for child in node.get_children():
		var found = _find_form(child)
		if found != null:
			return found
	return null


func _find_badge(node) -> Object:
	if node.name == "FatianBadges":
		return node
	for child in node.get_children():
		var found = _find_badge(child)
		if found != null:
			return found
	return null


func _save_image(image: Image, file_name: String) -> void:
	var path := ProjectSettings.globalize_path(OUT_DIR.path_join(file_name))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var error := image.save_png(path)
	print("SNAPSHOT %s error=%s" % [path, str(error)])


func _save_region(image: Image, region: Rect2, file_name: String) -> void:
	var crop := Rect2i(region).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	if crop.size.x <= 0 or crop.size.y <= 0:
		_fail("empty crop for %s" % file_name)
		return
	_save_image(image.get_region(crop), file_name)


func _save_zoom(image: Image, region: Rect2, factor: int, file_name: String) -> void:
	var crop := Rect2i(region).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	if crop.size.x <= 0 or crop.size.y <= 0:
		_fail("empty zoom crop for %s" % file_name)
		return
	var part := image.get_region(crop)
	part.resize(part.get_width() * factor, part.get_height() * factor, Image.INTERPOLATE_NEAREST)
	_save_image(part, file_name)


func _fail(message: String) -> void:
	printerr("fatian badge preview FAIL: " + message)
	quit(1)
