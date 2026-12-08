extends SceneTree

## 临时视觉检查：普通棋子右下角 HP 徽记（满血白字 / 掉血红字）。
## 用法（不要加 --headless，需要真实渲染）：godot --path . -s tests/visual/main_piece_hp_snapshot.gd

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
	_add_piece(state, config, "player", "p_dragon", "ink_dragon", Vector2i(2, 6), 180)
	_add_piece(state, config, "enemy", "e_blade", "ink_blade", Vector2i(5, 1), 30)
	_add_piece(state, config, "enemy", "e_spirit", "jade_spirit", Vector2i(3, 1), 42)
	node._sync_all()

	await process_frame
	await create_timer(0.6).timeout
	var image := root.get_texture().get_image()
	var path := ProjectSettings.globalize_path("user://main_piece_hp_snapshot.png")
	var error := image.save_png(path)
	print("SNAPSHOT %s error=%s" % [path, str(error)])
	quit(0)


func _add_piece(
	state,
	config,
	side: String,
	unit_id: String,
	piece_id: String,
	cell: Vector2i,
	hp: int
) -> void:
	var data: Dictionary = config.get_piece(piece_id)
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, piece_id, data, side, cell)
	unit.hp = clampi(hp, 1, unit.max_hp)
	state.get_player(side).add_unit(unit)
	state.board.place(unit_id, cell)


func _fail(message: String) -> void:
	printerr("main piece hp snapshot FAIL: " + message)
	quit(1)
