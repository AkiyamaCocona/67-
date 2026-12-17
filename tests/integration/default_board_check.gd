extends SceneTree

## Headless check: 主场景默认打开「净涂」(SPLASH_CLEAN) 盘面；
## 右侧背景书法块文字/印章/金线菱形已删除（空占位保留），右上角 ESC 设置 + 齿轮仍存在可点。

const REMOVED_FIELDS := [
	"_title_char_a", "_title_char_b", "_subtitle", "_poem",
	"_seal_panel", "_seal_label", "_title_rule", "_title_rule_dot",
]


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

	print("style_index=%d board_style=%d calligraphy_children=%d hint=%s" % [
		main._style_index,
		main._board.style,
		main._left_group.get_child_count() if is_instance_valid(main._left_group) else -1,
		str(main._hint.text) if is_instance_valid(main._hint) else "<null>",
	])
	if main._style_index != 5:
		printerr("default style index is not SPLASH_CLEAN(5)")
		quit(1)
		return
	if main._board.style != 5:
		printerr("board did not apply SPLASH_CLEAN(5)")
		quit(1)
		return

	if not is_instance_valid(main._left_group):
		printerr("calligraphy placeholder node is missing")
		quit(1)
		return
	if main._left_group.get_child_count() != 0:
		printerr("calligraphy block should have no text/ornament children, got %d" % main._left_group.get_child_count())
		quit(1)
		return
	for field in REMOVED_FIELDS:
		if main.get(field) != null:
			printerr("removed calligraphy field still exists: %s" % field)
			quit(1)
			return

	if not is_instance_valid(main._hint) or not main._hint.text.contains("设 置"):
		printerr("ESC settings hint is missing")
		quit(1)
		return
	if not is_instance_valid(main._hint_group) or not main._hint_group.visible:
		printerr("ESC settings hint group should be visible")
		quit(1)
		return
	if not is_instance_valid(main._gear_button) or not main._gear_button.is_visible_in_tree():
		printerr("settings gear button should exist and be visible")
		quit(1)
		return
	main._gear_button.pressed.emit()
	if not main._settings.is_open():
		printerr("pressing the gear button should open settings")
		quit(1)
		return

	print("default board check: OK")
	quit(0)
