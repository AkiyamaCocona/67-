extends SceneTree

## 视觉检查：对局结束结算层（水墨立轴）。
## 需要真实渲染，不要加 --headless：
##   godot --path . -s tests/visual/main_result_snapshot.gd

const SCREEN := Vector2(1600, 1000)


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var host := Control.new()
	host.size = SCREEN
	root.add_child(host)

	var main = load("res://scripts/main.gd").new()
	main.size = SCREEN
	host.add_child(main)
	await process_frame
	await process_frame
	await create_timer(0.4).timeout

	var state = main._local_turn_flow.director.state
	state.winner = "player"
	state.phase = "MATCH_END"
	state.hero_dead["enemy"] = true
	state.get_hero("enemy").hp = 0
	main._sync_all()
	await create_timer(0.8).timeout
	_save("user://main_result_win.png")

	main._result_view.hide_result()
	state.winner = "draw"
	state.phase = "MATCH_END"
	state.round = state.max_rounds
	main._sync_all()
	await create_timer(0.6).timeout
	_save("user://main_result_draw.png")
	quit(0)


func _save(name: String) -> void:
	var image := root.get_texture().get_image()
	var path := ProjectSettings.globalize_path(name)
	var error := image.save_png(path)
	print("SNAPSHOT %s error=%s" % [path, str(error)])
