extends SceneTree

## 关键词印章视觉验收：1366×768 与 1600×1000 两个真实主场景窗口尺寸下，
## 截取棋盘实际令牌（菱形朱砂印 / 单字印 / 上标数值 反2、减3、减6 /
## 有沙漏 4 印满 + 5 印右格省略号 / 无沙漏 5 印满 + 6 印右下省略号）、
## 介绍框预览令牌 + 词条行，并另存局部放大图与 3× 对照表。
## 用法（需要真实渲染，不要加 --headless）：
##   godot --path . -s tests/visual/keyword_stamp_showcase.gd

const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const StarRulesScript := preload("res://core/rules/star_rules.gd")
const KeywordRulesScript := preload("res://core/rules/keyword_rules.gd")

const OUT_DIR := "res://preview"
const SIZES := [Vector2i(1366, 768), Vector2i(1600, 1000)]
## 每个展示令牌：{cell, piece_id, star, keywords: [[id, stacks], ...]}
const SHOWCASE := [
	{
		"cell": Vector2i(0, 6), "piece_id": "ink_blade", "star": 1,
		"keywords": [["divine_shield", 1]],
	},
	{
		"cell": Vector2i(1, 6), "piece_id": "mu_nie", "star": 2,
		"keywords": [["damage_cut", 3]],
	},
	{
		"cell": Vector2i(2, 6), "piece_id": "mu_nie", "star": 1,
		"keywords": [["damage_cut", 6]],
	},
	{
		"cell": Vector2i(3, 6), "piece_id": "jade_spirit", "star": 1,
		"keywords": [["thorns", 2]],
	},
	{
		# 有沙漏 + 恰好 4 个关键词：左 3 右 1 全显示，验证右单印避开沙漏。
		"cell": Vector2i(4, 6), "piece_id": "monkey_king", "star": 2, "sick": true,
		"keywords": [
			["divine_shield", 1], ["taunt", 1], ["windfury", 1], ["lifesteal", 1],
		],
	},
	{
		# 有沙漏 + 5 个关键词：左 3 + 右列第 1 格省略号（不显示第 5 个印花）。
		"cell": Vector2i(5, 6), "piece_id": "monkey_king", "star": 1, "sick": true,
		"keywords": [
			["divine_shield", 1], ["taunt", 1], ["windfury", 1],
			["lifesteal", 1], ["thorns", 2],
		],
	},
	{
		# 无沙漏 + 恰好 5 个关键词：左 3 右 2 全显示，右列已上移到 0.34 / 0.60。
		"cell": Vector2i(1, 5), "piece_id": "monkey_king", "star": 2,
		"keywords": [
			["divine_shield", 1], ["taunt", 1], ["windfury", 1],
			["lifesteal", 1], ["thorns", 2],
		],
	},
	{
		# 无沙漏 + 6 个关键词：左 3 右 1 + 右下列省略号（保持上一轮做法）。
		"cell": Vector2i(2, 5), "piece_id": "monkey_king", "star": 1,
		"keywords": [
			["divine_shield", 1], ["taunt", 1], ["windfury", 1],
			["lifesteal", 1], ["thorns", 2], ["first_strike", 1],
		],
	},
	{
		# 有沙漏 + 3 个关键词：左 3 右 1 全显示，右单印不与沙漏重叠。
		"cell": Vector2i(3, 5), "piece_id": "jade_spirit", "star": 1, "sick": true,
		"keywords": [["divine_shield", 1], ["taunt", 1], ["windfury", 1]],
	},
]
const BENCH_KEYWORDS := {
	"divine_shield": 1, "taunt": 1, "windfury": 1,
	"lifesteal": 1, "thorns": 2, "damage_cut": 4,
}


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	for target in SIZES:
		await _capture_size(target)
	quit(0)


func _capture_size(target: Vector2i) -> void:
	var tag := "%dx%d" % [target.x, target.y]
	root.size = target
	var scene: PackedScene = load("res://main.tscn")
	var main = scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame

	var state = main._local_turn_flow.director.state
	var config = root.get_node_or_null("ConfigDB")
	if state == null or config == null:
		_fail("missing state/config")
		return
	var player = state.get_player("player")
	player.gold = 100
	player.shop_level = 5
	player.shop_slots = []
	player.set_bench_piece(0, "mu_nie", 3)
	player.set_bench_piece(
		1, "monkey_king", 2, {}, [], 0, BENCH_KEYWORDS.duplicate()
	)

	for spec in SHOWCASE:
		var piece: Dictionary = config.get_piece(str(spec["piece_id"]))
		var unit = BattleUnitScript.new()
		var unit_id := "show_%s_%d" % [str(spec["cell"].x), int(spec["cell"].y)]
		unit.setup_from_data(unit_id, str(spec["piece_id"]), piece, "player", spec["cell"], int(spec["star"]))
		StarRulesScript.apply_to_unit(unit, piece, state.star_scaling)
		unit.keyword_stacks.clear()
		unit.traits.clear()
		for entry in spec["keywords"]:
			unit.set_keyword(str(entry[0]), int(entry[1]))
		player.add_unit(unit)
		state.board.place(unit_id, spec["cell"])
	main._sync_all()
	# 带 sick 标记的展示令牌开启召唤失调沙漏，验证右列单印/省略号不压沙漏。
	for spec in SHOWCASE:
		if not bool(spec.get("sick", false)):
			continue
		var view = main._board._unit_views.get(
			"show_%s_%d" % [str(spec["cell"].x), int(spec["cell"].y)], null
		)
		if is_instance_valid(view):
			view.set_sick(true)
	await create_timer(0.5).timeout

	var image := root.get_texture().get_image()
	_save_image(image, "keyword_stamps_%s.png" % tag)
	var logical_scale: Vector2 = Vector2(image.get_size()) / main.size

	var cell_rects: Array = []
	var board_crop := Rect2()
	for spec in SHOWCASE:
		var cell_rect: Rect2 = _to_image_rect(
			main._board.cell_global_rect(spec["cell"]), logical_scale
		)
		cell_rects.append(cell_rect)
		board_crop = cell_rect if board_crop.size.x <= 0.0 else board_crop.merge(cell_rect)
	board_crop = board_crop.grow(6.0).intersection(Rect2(0, 0, target.x, target.y))
	_save_region(image, board_crop, "keyword_stamps_%s_board.png" % tag)
	_save_token_sheet(image, cell_rects, 3, "keyword_stamps_%s_tokens_3x.png" % tag)

	# 介绍框 A：3★ 目涅（无大图遮挡，直接看预览令牌上的「减6」上标 + 词条行「减伤 6」）。
	main._bench._hits[0].mouse_entered.emit()
	await create_timer(0.9).timeout
	var munie_image := root.get_texture().get_image()
	_save_info_crops(main, munie_image, target, "keyword_stamps_%s_info_munie" % tag)
	main._bench._hits[0].mouse_exited.emit()
	await create_timer(0.2).timeout

	# 介绍框 B：2★ 猴哥（6 个词条 → 预览令牌 4 印 + 省略号，词条行列出全部）。
	main._bench._hits[1].mouse_entered.emit()
	await create_timer(0.9).timeout
	var info_image := root.get_texture().get_image()
	_save_image(info_image, "keyword_stamps_%s_info_full.png" % tag)
	_save_info_crops(main, info_image, target, "keyword_stamps_%s_info" % tag)
	main._bench._hits[1].mouse_exited.emit()
	await create_timer(0.2).timeout

	main.queue_free()
	await process_frame
	await process_frame


func _save_info_crops(main, image: Image, target: Vector2i, prefix: String) -> void:
	var panel := Rect2(main._piece_info.global_position, main._piece_info.size)
	var info_scale: Vector2 = Vector2(image.get_size()) / main.size
	panel = _to_image_rect(panel, info_scale).grow(12.0)
	panel = panel.intersection(Rect2(0, 0, target.x, target.y))
	_save_region(image, panel, "%s.png" % prefix)
	_save_zoom(image, panel, 2, "%s_2x.png" % prefix)


func _to_image_rect(rect: Rect2, logical_scale: Vector2) -> Rect2:
	return Rect2(rect.position * logical_scale, rect.size * logical_scale)


## 把各令牌格裁出并放大拼成 3 列对照表（第一行：单字/减3/减6；第二行：反2/沙漏4印/沙漏5印省略号；
## 第三行：无沙漏5印/无沙漏6印省略号/沙漏3印）。
func _save_token_sheet(image: Image, cell_rects: Array, factor: int, file_name: String) -> void:
	var tile := Vector2i.ZERO
	for rect in cell_rects:
		tile.x = maxi(tile.x, int(rect.size.x))
		tile.y = maxi(tile.y, int(rect.size.y))
	var gap := 8
	var cols := 3
	var rows := int(ceil(float(cell_rects.size()) / float(cols)))
	var sheet := Image.create(
		cols * (tile.x * factor + gap) + gap,
		rows * (tile.y * factor + gap) + gap,
		false, image.get_format()
	)
	sheet.fill(Color("#33302a"))
	for i in cell_rects.size():
		var rect: Rect2 = cell_rects[i]
		var crop := Rect2i(rect).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
		var part := image.get_region(crop)
		part.resize(part.get_width() * factor, part.get_height() * factor, Image.INTERPOLATE_NEAREST)
		var col := i % cols
		var row := i / cols
		sheet.blit_rect(
			part, Rect2i(Vector2i.ZERO, part.get_size()),
			Vector2i(gap + col * (tile.x * factor + gap), gap + row * (tile.y * factor + gap))
		)
	_save_image(sheet, file_name)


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
	printerr("keyword stamp showcase FAIL: " + message)
	quit(1)
