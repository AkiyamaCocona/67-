extends SceneTree

## 手动/CI 用的棋盘样式检查：
## 实例化 board.gd，切换 6 种样式，确认 1 星棋子仍然有有效尺寸/位置。
## 运行：godot --headless --path . -s tests/integration/board_style_check.gd

func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	var host := Control.new()
	host.size = Vector2(800, 800)
	root.add_child(host)

	var board = load("res://scripts/board.gd").new()
	board.size = Vector2(800, 800)
	host.add_child(board)
	await process_frame

	var piece_view = board.get_node_or_null("BoardPiece")
	if piece_view == null:
		printerr("BoardPiece missing")
		quit(1)
		return

	for style_index in range(6):
		board.set_style(style_index)
		board._layout()
		print("style %d: pos=%s size=%s" % [style_index, str(piece_view.position), str(piece_view.size)])
		if piece_view.size.x <= 20.0:
			printerr("piece size broken for style %d" % style_index)
			quit(1)
			return
		if piece_view.position.x < 0.0 or piece_view.position.y < 0.0:
			printerr("piece out of board for style %d" % style_index)
			quit(1)
			return

	print("board style check: OK")
	quit(0)
