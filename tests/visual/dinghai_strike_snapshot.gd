extends SceneTree

## 视觉检查：定海神针普攻砸击动画，按阶段保存 PNG 截图。
## 用法（不要加 --headless，需要真实渲染）：
##   godot --path . -s tests/visual/dinghai_strike_snapshot.gd

const BattleUnitScript = preload("res://core/model/battle_unit.gd")

const MONKEY_ID := "player_monkey_dinghai_snapshot"
const TARGET_ID := "enemy_target_dinghai_snapshot"
const MONKEY_CELL := Vector2i(3, 5)
const TARGET_CELL := Vector2i(3, 3)
const FRAMES := [
	["aloft", 0.18],
	["slam", 0.265],
	["hit", 0.335],
	["recover", 0.48],
]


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
	var monkey = _add_piece(state, config, "player", MONKEY_ID, "monkey_king", MONKEY_CELL)
	var _target = _add_piece(state, config, "enemy", TARGET_ID, "ink_blade", TARGET_CELL)
	monkey.treasure_id = "dinghai_shenzhen"
	node._sync_all()
	await process_frame
	await process_frame

	Engine.time_scale = 0.12
	if not node._combat_visuals.commit_unit_attack(MONKEY_ID, TARGET_ID):
		Engine.time_scale = 1.0
		_fail("dinghai attack did not commit")
		return
	var board = node._board
	var fx = null
	for child in board._fx_layer.get_children():
		if str(child.name).begins_with("DinghaiStrikeFX"):
			fx = child
			break
	if fx == null:
		_fail("missing DinghaiStrikeFX")
		return
	for entry in FRAMES:
		var label := str(entry[0])
		var at := float(entry[1])
		await _wait_elapsed(fx, at)
		await process_frame
		var image := root.get_texture().get_image()
		var path := ProjectSettings.globalize_path("user://dinghai_strike_%s.png" % label)
		var error := image.save_png(path)
		print("SNAPSHOT %s error=%s" % [path, str(error)])
	Engine.time_scale = 1.0
	quit(0)


func _wait_elapsed(fx, at: float) -> void:
	var start := Time.get_ticks_msec()
	while is_instance_valid(fx) and float(fx._elapsed) < at \
		and Time.get_ticks_msec() - start < 12000:
		await process_frame


func _add_piece(state, config, side: String, unit_id: String, piece_id: String, cell: Vector2i):
	var data: Dictionary = config.get_piece(piece_id)
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, piece_id, data, side, cell, 1)
	unit.entered_board_this_turn = false
	unit.summoned_this_turn = false
	unit.has_acted_this_turn = false
	state.get_player(side).add_unit(unit)
	state.board.place(unit_id, cell)
	return unit


func _fail(message: String) -> void:
	printerr("dinghai strike snapshot FAIL: " + message)
	quit(1)
