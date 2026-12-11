extends SceneTree

## 玉鸣动画的临时视觉检查：直接播一次「恰好击杀」分支，并按时间点截帧。
## 用法（不要加 --headless，需要真实渲染）：
##   godot --path . -s tests/visual/jade_skill_snapshot.gd

const BattleUnitScript := preload("res://core/model/battle_unit.gd")

var _shots := [0.28, 0.62, 0.86, 1.02, 1.18, 1.55, 1.85]


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1600, 1000)
	var scene: PackedScene = load("res://main.tscn")
	var node := scene.instantiate()
	root.add_child(node)
	await process_frame
	await process_frame
	await create_timer(1.0).timeout

	var config = root.get_node_or_null("ConfigDB")
	var state = node._current_match_state()
	if config == null or state == null:
		print("SNAPSHOT missing config/state")
		quit(1)
		return

	var hero = state.get_hero("enemy")
	var cell: Vector2i = hero.pos + Vector2i(1, 2)
	var target = BattleUnitScript.new()
	target.setup_from_data(
		"p_target", "jade_spirit", config.get_piece("jade_spirit"),
		"player", cell
	)
	state.get_player("player").add_unit(target)
	state.board.place("p_target", cell)
	node._sync_all()
	await process_frame

	node._on_unit_skill_used(
		"enemy_hero", "hero_jade_sovereign_skill", "p_target",
		3, 0, cell, true, 1, 1
	)

	var elapsed := 0.0
	var index := 0
	for shot in _shots:
		var wait: float = maxf(0.0, float(shot) - elapsed)
		if wait > 0.0:
			await create_timer(wait).timeout
		elapsed = float(shot)
		var image := root.get_texture().get_image()
		var path := ProjectSettings.globalize_path(
			"user://jade_skill_%02d.png" % index
		)
		image.save_png(path)
		print("SNAPSHOT %s" % path)
		index += 1
	quit(0)
