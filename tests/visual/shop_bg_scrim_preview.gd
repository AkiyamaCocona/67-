extends SceneTree

## 商店宽卡整卡背景（shop_bg.png）文字区自适应宣纸渐隐预览（真实渲染）：
## 卵神（深松枝）+ 猴哥（淡墨）+ 人造极暗压力图，普通格 + 镜像格（第 2/4 格），
## 1366×768 / 1600×1000 / 1920×1080，外加一张宝箱候选卡。
## 用法（需要真实渲染，不要加 --headless）：
##   F:\godot\Godot_v4.7-stable_win64_console.exe --path . -s tests/visual/shop_bg_scrim_preview.gd
## 产物：preview/shop_scrim_<WxH>.png（预览图不进仓库）

const OUT_DIR := "res://preview"
const ShopSlot := preload("res://scripts/shop/shop_slot_view.gd")
const ShopLayout := preload("res://scripts/shop/shop_layout.gd")
const PieceArtAssets := preload("res://scripts/art/piece_art_assets.gd")
const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")

const SCREEN_CASES := [
	{"tag": "1366x768", "screen": Vector2i(1366, 768), "left_x": 809.13},
	{"tag": "1600x1000", "screen": Vector2i(1600, 1000), "left_x": 1039.26},
	{"tag": "1920x1080", "screen": Vector2i(1920, 1080), "left_x": 1137.76},
]
const SYNTHETIC_PATH := "res://preview/_shop_scrim_synthetic_dark_bg.png"


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_install_synthetic_dark_bg()
	for cfg in SCREEN_CASES:
		await _capture_case(cfg)
	print("shop bg scrim preview: OK")
	quit(0)


func _install_synthetic_dark_bg() -> void:
	var img := Image.create(1024, 256, false, Image.FORMAT_RGBA8)
	img.fill(Color("#14110f"))
	for x in 1024:
		for y in 256:
			var c := Color("#14110f")
			if (x + y * 2) % 64 < 12:
				c = Color("#d9b24a") if int(x / 128) % 2 == 1 else Color("#8a2f22")
			elif int(x / 128) % 2 == 1:
				c = Color("#241d18")
			img.set_pixel(x, y, c)
	# 仅预览脚本注入内存纹理路径，不写盘、不改正式资源。
	PieceArtAssets._cache[SYNTHETIC_PATH] = ImageTexture.create_from_image(img)


func _piece_set() -> Array:
	var config = root.get_node_or_null("ConfigDB")
	var luan: Dictionary = config.get_piece("luan_shen") if config != null else {}
	var monkey: Dictionary = config.get_piece("monkey_king") if config != null else {}
	return [
		{"piece": luan, "name": "卵神", "sub": "稀有度 三 · 1 星", "caption": "卵神 · 深松枝"},
		{"piece": monkey, "name": "猴哥", "sub": "稀有度 一 · 1 星", "caption": "猴哥 · 淡墨"},
		{
			"piece": {
				"id": "synthetic_dark",
				"faction": "zoo",
				"rarity": 4,
				"visual": {"theme": "ink", "shop_bg": SYNTHETIC_PATH},
			},
			"name": "极暗压力",
			"sub": "稀有度 四 · 1 星",
			"caption": "人造极暗压力图",
		},
	]


func _faction_color(piece: Dictionary) -> Color:
	var config = root.get_node_or_null("ConfigDB")
	var faction_id := str(piece.get("faction", ""))
	if config != null and config.factions.has(faction_id):
		var color_text := str(config.factions[faction_id].get("color", ""))
		if Color.html_is_valid(color_text):
			return Color(color_text)
	return Color("#3f493f")


func _capture_case(cfg: Dictionary) -> void:
	var screen_i: Vector2i = cfg["screen"]
	var screen := Vector2(screen_i)
	var tag := str(cfg["tag"])
	var viewport := SubViewport.new()
	viewport.size = screen_i
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var backdrop := ColorRect.new()
	backdrop.color = Color("#cfc6b2")
	backdrop.size = screen
	viewport.add_child(backdrop)

	var ui := ShopLayout.ui_for(screen)
	var layout_metrics := ShopLayout.metrics_for(screen, float(cfg["left_x"]))
	var panel: Rect2 = layout_metrics["panel"]
	var card_size := Vector2(panel.size.x - 32.0 * ui, ShopLayout.SLOT_HEIGHT * ui)
	var font := LobbyTheme.make_fang_song_font()
	var sets := _piece_set()
	var col_gap := 36.0
	var row_pitch := card_size.y * 1.62
	var origin := Vector2(40.0, 42.0)
	var index := 0
	for row in sets.size():
		var info: Dictionary = sets[row]
		for mirrored in [false, true]:
			var x := origin.x + (card_size.x + col_gap) * (1 if mirrored else 0)
			var y := origin.y + row_pitch * row
			_add_caption(viewport, font, str(info["caption"]) + (" · 镜像" if mirrored else " · 普通"), Vector2(x, y - 18.0 * maxf(ui, 0.8)), ui)
			var slot = ShopSlot.new()
			slot.setup(1 if mirrored else 0, font)
			slot.set_banner_mirror(mirrored)
			slot.set_piece_full(
				str(info["name"]), str(info["sub"]), "3 金", "货",
				info["piece"], _faction_color(info["piece"])
			)
			slot.position = Vector2(x, y)
			slot.layout_for(card_size, ui)
			viewport.add_child(slot)
			index += 1
			print("SCRIM %s %s mirror=%s band=%s" % [
				tag, str(info["caption"]), str(mirrored), str(slot._art.banner_text_band)
			])

	# 宝箱候选卡（复用 ShopSlot，索引 1 不镜像，2.35:1）。
	var chest_h := card_size.y * 1.6
	var chest_size := Vector2(chest_h * 2.35, chest_h)
	var luan_info: Dictionary = sets[0]
	var chest_y := origin.y + row_pitch * sets.size() + 22.0 * ui
	var chest_x := origin.x
	_add_caption(viewport, font, "宝箱候选卡 · 卵神", Vector2(chest_x, chest_y - 18.0 * maxf(ui, 0.8)), ui)
	var chest = ShopSlot.new()
	chest.setup(1, font)
	chest.set_piece_full(
		str(luan_info["name"]), str(luan_info["sub"]), "取", "宝",
		luan_info["piece"], _faction_color(luan_info["piece"])
	)
	chest.position = Vector2(chest_x, chest_y)
	chest.layout_for(chest_size, ui)
	viewport.add_child(chest)
	print("SCRIM %s chest band=%s size=%s" % [tag, str(chest._art.banner_text_band), str(chest_size)])

	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	_save_image(image, "shop_scrim_%s.png" % tag)
	if index > 0:
		_save_region(image, Rect2(Vector2(chest_x, chest_y), chest_size).grow(14.0), "shop_scrim_chest_%s.png" % tag)
	viewport.queue_free()
	await process_frame


func _add_caption(parent: Node, font: Font, text: String, pos: Vector2, ui: float) -> void:
	var label := LobbyTheme.make_label(font, text, maxi(11, int(round(13.0 * maxf(ui, 0.8)))), LobbyTheme.INK)
	label.position = pos
	parent.add_child(label)


func _save_image(image: Image, file_name: String) -> void:
	var path := ProjectSettings.globalize_path(OUT_DIR.path_join(file_name))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var error := image.save_png(path)
	print("SNAPSHOT %s error=%s" % [path, str(error)])


func _save_region(image: Image, region: Rect2, file_name: String) -> void:
	var crop := Rect2i(region).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	if crop.size.x <= 0 or crop.size.y <= 0:
		printerr("shop bg scrim preview FAIL: empty crop for %s" % file_name)
		return
	_save_image(image.get_region(crop), file_name)
