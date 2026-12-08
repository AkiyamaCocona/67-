extends SceneTree

## 临时视觉检查：普通远程棋子（rng > 1）的简单弹道动画。
## 用法（不要加 --headless，需要真实渲染）：godot --path . -s tests/visual/main_ranged_attack_snapshot.gd

const BattleUnitScript = preload("res://core/model/battle_unit.gd")


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1600, 1000)
	var scene: PackedScene = load("res://main.tscn")
	var node := scene.instantiate()
	root.add_child(node)
	await process_frame
	await process_frame

	var state = node._current_match_state()
	var config = root.get_node_or_null("ConfigDB")
	if state == null or config == null:
		_fail("missing state/config")
		return
	_add_piece(state, config, "player", "p_scribe", "ink_scribe", Vector2i(0, 0))
	_add_piece(state, config, "enemy", "e_dummy", "ink_blade", Vector2i(3, 0))
	node._sync_all()
	await process_frame

	var board = node._board
	board.unit_press_started.emit("p_scribe")
	node._attack_gesture._begin_aim()
	if not node._attack_gesture.is_aiming():
		_fail("ranged aiming did not start")
		return
	var target_center: Vector2 = board.cell_global_center(Vector2i(3, 0))
	if not node._attack_gesture.finish_aim_at(target_center):
		_fail("ranged attack did not commit")
		return

	# 弹道约 0.30s；在飞行中截一张图。
	await create_timer(0.10).timeout
	var image := root.get_texture().get_image()
	var path := ProjectSettings.globalize_path("user://main_ranged_attack_snapshot.png")
	var error := image.save_png(path)
	print("SNAPSHOT %s error=%s" % [path, str(error)])
	quit(0)


func _add_piece(state, config, side: String, unit_id: String, piece_id: String, cell: Vector2i) -> void:
	var data: Dictionary = config.get_piece(piece_id)
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, piece_id, data, side, cell)
	state.get_player(side).add_unit(unit)
	state.board.place(unit_id, cell)


func _fail(message: String) -> void:
	printerr("main ranged attack snapshot FAIL: " + message)
	quit(1)
