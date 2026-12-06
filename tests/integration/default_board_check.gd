extends SceneTree

## Headless check: the main scene must open on the 「净涂」 (SPLASH_CLEAN) board.

func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	var host := Control.new()
	host.size = Vector2(1600, 1000)
	root.add_child(host)

	var main = load("res://scripts/main.gd").new()
	main.size = Vector2(1600, 1000)
	host.add_child(main)
	await process_frame
	await process_frame

	print("style_index=%d board_style=%d subtitle=%s" % [
		main._style_index,
		main._board.style,
		main._subtitle.text,
	])
	if main._style_index != 5:
		printerr("default style index is not SPLASH_CLEAN(5)")
		quit(1)
		return
	if main._board.style != 5:
		printerr("board did not apply SPLASH_CLEAN(5)")
		quit(1)
		return
	if main._subtitle.text != "净 涂 棋 局":
		printerr("subtitle does not match 净涂")
		quit(1)
		return

	print("default board check: OK")
	quit(0)
