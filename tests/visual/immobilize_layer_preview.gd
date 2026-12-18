extends SceneTree

## 定身术层级视觉验收：黄框/锁链在令牌底图之上，关键词印章与 HP/ATK 徽记在黄框之上。
## 用法（需要真实渲染，不要加 --headless）：
##   godot --path . -s tests/visual/immobilize_layer_preview.gd
## 输出 preview/immobilize_layer_two_turns.png：
##   [未定身对照] [定身黄框 + 印章/徽记] [定身 + 巨「定」命中帧] [英雄定身 + HP 徽记]

const PV := preload("res://scripts/art/piece_view.gd")
const HV := preload("res://scripts/board/hero_piece_view.gd")
const FX := preload("res://scripts/board/immobilize_fx.gd")

const PANEL := Vector2(320, 320)
const OUT := "res://preview/immobilize_layer_two_turns.png"


func _piece() -> Dictionary:
	return {
		"id": "monkey_king", "name_key": "", "faction": "zoo", "rarity": 1, "cost": 3,
		"stats": {"hp": 10, "atk": 4, "mov": 2, "rng": 1},
		"abilities": ["basic_attack"], "traits": [],
		"visual": {"motif": "monkey"},
	}


func _make_panel(index: int) -> Control:
	var p := Control.new()
	p.position = Vector2(PANEL.x * index, 0.0)
	p.size = PANEL
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.clip_contents = true
	var bg := ColorRect.new()
	bg.color = Color("#efe5cc")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	p.add_child(bg)
	root.add_child(p)
	return p


func _piece_view(panel: Control, immobilized: bool) -> PV:
	var v := PV.new()
	v.size = Vector2(280, 280)
	v.position = (PANEL - v.size) * 0.5
	v.setup(_piece(), Color("#b58a45"), "monkey_1")
	v.set_keywords({
		"divine_shield": 1, "taunt": 1, "windfury": 1, "thorns": 2, "damage_cut": 4,
	})
	v.set_hp(6, 10)
	v.set_atk(4)
	v.set_stat_baseline(10, 4)
	v.set_star(2)
	if immobilized:
		v.set_immobilized(true)
		v._immobilize_time = 1.0
	panel.add_child(v)
	return v


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1600, 1000)
	var panel1 := _make_panel(0)
	_piece_view(panel1, false)
	var panel2 := _make_panel(1)
	_piece_view(panel2, true)
	var panel3 := _make_panel(2)
	_piece_view(panel3, true)
	var fx := FX.new()
	fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel3.add_child(fx)
	fx.set_process(false)
	fx._from = Vector2(PANEL.x * 0.5, PANEL.y * 0.5)
	fx._to = Vector2(PANEL.x * 0.5, PANEL.y * 0.5)
	fx._cell = 280.0
	fx._time = 0.92
	fx._ensure_glyph_node()
	fx._glyph_node.position = fx._to - Vector2.ONE * fx._cell * 0.5
	fx._glyph_node.size = Vector2.ONE * fx._cell
	var panel4 := _make_panel(3)
	var hero := HV.new()
	hero.size = Vector2(280, 280)
	hero.position = (PANEL - hero.size) * 0.5
	hero.setup("player", "ink", Color("#b58a45"))
	hero.set_hp(9, 30)
	hero.set_stars(2)
	hero.set_immobilized(true)
	hero._immobilize_time = 1.0
	panel4.add_child(hero)
	await process_frame
	await process_frame

	var shots: Array = []
	for p in [panel1, panel2, panel3, panel4]:
		var img := root.get_texture().get_image()
		var pos: Vector2 = p.global_position
		var region := img.get_region(Rect2i(int(pos.x), int(pos.y), int(PANEL.x), int(PANEL.y)))
		region.convert(Image.FORMAT_RGBA8)
		shots.append(region)
	var out := Image.create(int(PANEL.x) * shots.size(), int(PANEL.y), false, Image.FORMAT_RGBA8)
	for i in shots.size():
		out.blit_rect(
			shots[i], Rect2i(0, 0, int(PANEL.x), int(PANEL.y)),
			Vector2i(int(PANEL.x) * i, 0)
		)
	var path := ProjectSettings.globalize_path(OUT)
	var err := out.save_png(path)
	print("SNAPSHOT %s error=%s" % [path, str(err)])
	quit(0)
