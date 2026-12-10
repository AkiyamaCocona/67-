extends SceneTree

## 临时视觉检查：让棋盘上的棋子处于可行动状态，截取绿框持续动画的一帧。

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
		main._local_turn_flow.buy_piece(i, {"kind": "board", "cell": BOARD_CELLS[i]})
	player.gold = 100
	main._sync_all()
	await process_frame

	var actionable: Array = ["player_hero"]
	for unit_id in main._board._unit_views.keys():
		if str(unit_id) != "player_hero" and str(unit_id) != "enemy_hero":
			actionable.append(unit_id)
	main._board.set_actionable_units(actionable)
	await create_timer(0.65).timeout

	var image := root.get_texture().get_image()
	var path := ProjectSettings.globalize_path("user://active_glow_snapshot.png")
	var error := image.save_png(path)
	print("SNAPSHOT %s error=%s" % [path, str(error)])
	quit(0)
