extends SceneTree

## 临时视觉检查：模拟 Steam 房间（双方已准备），验证布局。
## 用法：godot --path . --resolution 1600x1000 -s tests/visual/steam_room_snapshot.gd

func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var scene: PackedScene = load("res://scenes/lobby/Lobby.tscn")
	var lobby := scene.instantiate()
	root.add_child(lobby)
	await process_frame
	await process_frame
	await create_timer(0.6).timeout

	var net := root.get_node("NetSession")
	net.mode = 2
	net.role = 1
	net.local_side = "player"
	net.remote_side = "enemy"
	net.player_name = "棋手"
	net.remote_name = "墨客"
	net.match_running = false
	net.lobby_state.setup_host(1, "棋手")
	net.lobby_state.add_player(2, "墨客", false)
	net.lobby_state.set_ready(1, true)
	net.lobby_state.set_ready(2, true)

	lobby._on_card_pressed(2)
	await create_timer(1.0).timeout

	var image := root.get_texture().get_image()
	var path := ProjectSettings.globalize_path("user://steam_room_snapshot.png")
	var error := image.save_png(path)
	print("SNAPSHOT %s error=%s" % [path, str(error)])
	net.leave_session()
	quit(0)
