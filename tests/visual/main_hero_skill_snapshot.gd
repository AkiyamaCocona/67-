extends SceneTree

## 临时视觉检查：右键玩家英雄打开技能菜单（不扣金、不消耗行动）。
## 用法（不要加 --headless，需要真实渲染）：
##   godot --path . -s tests/visual/main_hero_skill_snapshot.gd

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

	node._skill_menu_wiring.open_menu({"kind": "hero", "side": "player", "unit_id": "player_hero"})
	await create_timer(0.65).timeout
	var image := root.get_texture().get_image()
	var path := ProjectSettings.globalize_path("user://main_hero_skill_snapshot.png")
	var error := image.save_png(path)
	print("SNAPSHOT %s error=%s" % [path, str(error)])
	quit(0)
