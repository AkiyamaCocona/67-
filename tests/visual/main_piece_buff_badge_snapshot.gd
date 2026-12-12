extends SceneTree

## 临时视觉检查：棋子属性高于星级默认值时，HP/ATK 数字显示水墨翠绿。
## 用法（不要加 --headless，需要真实渲染）：
## godot --path . -s tests/visual/main_piece_buff_badge_snapshot.gd

const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const StarRulesScript = preload("res://core/rules/star_rules.gd")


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
	# 默认值：白。
	_add_piece(state, config, "player", "p_plain", "ink_dragon", Vector2i(2, 6), {})
	# 生命/攻击都有加成：两处都绿。
	_add_piece(
		state, config, "player", "p_buffed", "ink_dragon", Vector2i(3, 6),
		{"hp": 40, "atk": 8}
	)
	# 有加成但掉了血：生命红、攻击绿（红色优先）。
	_add_piece(
		state, config, "player", "p_hurt", "ink_dragon", Vector2i(4, 6),
		{"hp": 40, "atk": 8}, 12
	)
	# 2★ 无额外加成：仍按星级默认值显示白色。
	_add_piece(
		state, config, "player", "p_star2", "ink_dragon", Vector2i(5, 6),
		{}, -1, 2
	)
	node._sync_all()

	await process_frame
	await create_timer(0.6).timeout
	var image := root.get_texture().get_image()
	var path := ProjectSettings.globalize_path("user://main_piece_buff_badge_snapshot.png")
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
	bonuses: Dictionary,
	hp := -1,
	star := 1
) -> void:
	var data: Dictionary = config.get_piece(piece_id)
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, piece_id, data, side, cell, star, bonuses)
	StarRulesScript.apply_to_unit(unit, data, state.star_scaling)
	if hp >= 0:
		unit.hp = clampi(hp, 1, unit.max_hp)
	state.get_player(side).add_unit(unit)
	state.board.place(unit_id, cell)


func _fail(message: String) -> void:
	printerr("main piece buff badge snapshot FAIL: " + message)
	quit(1)
