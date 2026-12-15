extends SceneTree

## 视觉检查：把五枚棋子放进商店、备战席和棋盘，截一张图。
## 用法（需要渲染，不要加 --headless）：
##   godot --path . -s tests/visual/piece_art_snapshot.gd

const PIECES := ["ink_blade", "jade_spirit", "ink_scribe", "jade_warden", "ink_dragon"]
const BOARD_CELLS := [
	Vector2i(0, 6), Vector2i(1, 6), Vector2i(2, 6), Vector2i(5, 6), Vector2i(6, 6),
]


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var scene: PackedScene = load("res://main.tscn")
	var main = scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame

	var state = main._local_turn_flow.director.state
	var player = state.get_player("player")
	player.gold = 100
	player.shop_level = 5
	player.shop_slots = []
	for piece_id in PIECES:
		player.shop_slots.append({"piece_id": piece_id, "star": 1})
	main._sync_all()
	await process_frame

	for i in PIECES.size():
		var result: Dictionary = main._local_turn_flow.buy_piece(
			i, {"kind": "board", "cell": BOARD_CELLS[i]}
		)
		if not result.ok:
			printerr("place failed: ", result)
	player.gold = 100
	# 备战席顺便展示 2★/3★ 顶部金星与 3★ 淡金环。
	player.set_bench_piece(0, "ink_scribe", 2)
	player.set_bench_piece(1, "ink_dragon", 3)
	player.shop_slots = []
	for piece_id in PIECES:
		player.shop_slots.append({"piece_id": piece_id, "star": 1})
	main._sync_all()
	# 拖拽影子也截一张，检查宽卡/令牌两种形态。
	main._drag_wiring.on_shop_drag_started(4)
	var drop_pos: Vector2 = main._board.cell_global_rect(Vector2i(2, 7)).get_center() + Vector2(30, -40)
	main._drop_wiring.on_drag_moved(drop_pos)
	await create_timer(0.8).timeout

	var image := root.get_texture().get_image()
	var path := ProjectSettings.globalize_path("user://piece_art_snapshot.png")
	var error := image.save_png(path)
	print("SNAPSHOT %s error=%s" % [path, str(error)])
	quit(0)
