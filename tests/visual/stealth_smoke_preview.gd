extends Control

## 隐身烟雾预览：不同尺寸的普通 / 隐身猴哥对照，供人工验收。
## 打开方式：godot --path . tests/visual/stealth_smoke_preview.tscn
## 截图模式：加 `-- --snapshot`，0.5 秒后保存 PNG 并退出。

const PIECE_VIEW := preload("res://scripts/art/piece_view.gd")
const PIECE := {
	"id": "monkey_king",
	"rarity": 3,
	"visual": {"theme": "wukong", "motif": "monkey"},
	"stats": {"hp": 70, "atk": 12},
}
const SIZES := [64.0, 86.0, 120.0, 160.0]

var _stealth_views: Array = []


func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color("#20251f")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var title := Label.new()
	title.text = "Stealth smoke preview  -  left: normal / right: stealthed"
	title.position = Vector2(40, 24)
	add_child(title)

	var toggle := CheckBox.new()
	toggle.text = "Stealth on"
	toggle.button_pressed = true
	toggle.position = Vector2(40, 52)
	toggle.toggled.connect(_on_stealth_toggled)
	add_child(toggle)

	var x := 40.0
	for side in SIZES:
		var size_label := Label.new()
		size_label.text = "%dpx" % int(side)
		size_label.position = Vector2(x, 96)
		add_child(size_label)
		_add_view(Vector2(x, 124), side, false)
		_add_view(Vector2(x + side + 16.0, 124), side, true)
		x += side * 2.0 + 56.0

	if "--snapshot" in OS.get_cmdline_user_args():
		await get_tree().create_timer(0.5).timeout
		var image := get_viewport().get_texture().get_image()
		var path := ProjectSettings.globalize_path("user://stealth_smoke_preview.png")
		image.save_png(path)
		print("STEALTH_PREVIEW_SNAPSHOT %s" % path)
		get_tree().quit()


func _add_view(at: Vector2, side: float, stealthed: bool) -> void:
	var view = PIECE_VIEW.new()
	view.position = at
	view.size = Vector2(side, side)
	add_child(view)
	view.setup(PIECE, Color("#3f493f"), "monkey_%d_%s" % [int(side), str(stealthed)])
	view.set_hp(70, 70)
	view.set_atk(12)
	view.set_star(3)
	if stealthed:
		view.set_stealth(true, 3)
		_stealth_views.append(view)


func _on_stealth_toggled(pressed: bool) -> void:
	for view in _stealth_views:
		view.set_stealth(pressed, 3)
