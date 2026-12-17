extends SceneTree

## 视觉检查：猴哥令牌放大后的面部 + 火眼金睛双眼爆光。
## 用法（需要渲染，不要加 --headless）：
##   godot --path . -s tests/visual/huoyan_eye_snapshot.gd

const PIECE_VIEW := preload("res://scripts/art/piece_view.gd")
const HUOYAN_FX := preload("res://scripts/board/huoyan_fx.gd")


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var layer := Control.new()
	layer.size = Vector2(root.size)
	root.add_child(layer)
	var bg := ColorRect.new()
	bg.color = Color("#241b12")
	bg.size = layer.size
	layer.add_child(bg)

	var cfg = root.get_node_or_null("/root/ConfigDB")
	var piece: Dictionary = cfg.get_piece("monkey_king") if cfg != null else {}
	var token_size := 150.0
	var center := layer.size * 0.5
	var token = PIECE_VIEW.new()
	token.setup(piece, Color("#3f493f"), "", PIECE_VIEW.Mode.TOKEN)
	token.size = Vector2(token_size, token_size)
	token.position = center - token.size * 0.5
	layer.add_child(token)

	await process_frame
	await process_frame
	var path1 := ProjectSettings.globalize_path("user://monkey_token.png")
	root.get_texture().get_image().save_png(path1)
	print("SNAPSHOT ", path1)

	var fx = HUOYAN_FX.new()
	layer.add_child(fx)
	fx.play(layer, center, center + Vector2(330, -150), token_size, true, piece)
	await create_timer(0.16).timeout
	var path2 := ProjectSettings.globalize_path("user://huoyan_glow.png")
	root.get_texture().get_image().save_png(path2)
	print("SNAPSHOT ", path2)
	quit(0)
