extends Control

signal tile_selected(index: int)
## 任意棋子在左键按下时立即发出；攻击手势用它判断是否进入 200ms 长按。
signal unit_press_started(unit_id: String)
## 当前方可行动单位被点击；由回合流程决定是否进入移动选择。
signal unit_pressed(unit_id: String)
## 移动选择中点击了绿色可达格。
signal move_target_pressed(cell: Vector2i)
## 移动选择中点击了其他位置（含棋子本身/不可达格）。
signal selection_cancelled()
## 指针进入/离开有棋子的格子（含棋子本体）：只用于介绍框等被动提示层。
signal unit_hovered(unit_id: String)
signal unit_hover_ended(unit_id: String)

const FRAME_SHADER := preload("res://shaders/board_frame.gdshader")
const MURAL_FRAME_SHADER := preload("res://shaders/dunhuang_frame.gdshader")
const LOTUS_FRAME_SHADER := preload("res://shaders/lotus_frame.gdshader")
const SPLASH_FRAME_SHADER := preload("res://shaders/splash_frame.gdshader")
const TILE_SCRIPT := preload("res://scripts/jade_tile.gd")
const ORNAMENT_SCRIPT := preload("res://scripts/board_ornaments.gd")
const MURAL_ORNAMENT_SCRIPT := preload("res://scripts/dunhuang_ornaments.gd")
const RIPPLE_SCRIPT := preload("res://scripts/ink_ripple.gd")
const HERO_PIECE_SCRIPT := preload("res://scripts/board/hero_piece_view.gd")
const PIECE_VIEW_SCRIPT := preload("res://scripts/art/piece_view.gd")
const STAR_RULES_SCRIPT := preload("res://core/rules/star_rules.gd")
const BOARD_ORIENTATION := preload("res://scripts/board/board_orientation.gd")
const UNIT_ATTACK_FX_SCRIPT := preload("res://scripts/board/unit_attack_fx.gd")
const INK_SLASH_FX_SCRIPT := preload("res://scripts/board/ink_slash_fx.gd")
const JADE_SKILL_FX_SCRIPT := preload("res://scripts/board/jade_skill_fx.gd")
const CLOUD_MOVE_FX_SCRIPT := preload("res://scripts/board/cloud_move_fx.gd")
const HERO_DEATH_FX_SCRIPT := preload("res://scripts/board/hero_death_fx.gd")
const HIT_FEEDBACK := preload("res://scripts/art/hit_feedback.gd")
const HERO_DEATH_DURATION := 0.72
## 技能命中后，阵亡棋子视图在受击表现播完前保留的时长（秒）。
const SKILL_HIT_HOLD := 0.24

const FRAME_RATIO := 0.0923
const LOTUS_PAD_RATIO := 0.040
const TILE_GAP_RATIO := 0.050
const BARE_GAP_RATIO := 0.058
const LOTUS_GAP_RATIO := 0.013
# 净涂 (SPLASH_CLEAN): a slim gold frame and tight grooves so the playfield
# reads as one big painted slab instead of a bordered inset.
const CLEAN_PAD_RATIO := 0.038
const CLEAN_GAP_RATIO := 0.030
const FILE_LETTERS := ["A", "B", "C", "D", "E", "F", "G", "H"]
const DEFAULT_BOARD_ID := "standard_8x8"
const DEFAULT_MATCH_ID := "standard_match"
# Player starts on D1 and enemy on E8, so the two heroes are symmetric
# around the board centre.
const FALLBACK_HERO_CELLS := {"player": Vector2i(3, 7), "enemy": Vector2i(4, 0)}

# Mirrors jade_tile.gd's TileTheme enum; passed as an int to set_tile_theme().
const TILE_THEME_JADE := 0
const TILE_THEME_INK := 1
const TILE_THEME_MURAL := 2
const TILE_THEME_LOTUS := 3
const TILE_THEME_SPLASH := 4
const TILE_THEME_SPLASH_CLEAN := 5

# Display variants (driven by the Style enum).  FRAMED keeps the carved ink-stone border and coordinates;
# BARE drops both so the 8x8 playfield can fill the whole board rectangle;
# DUNHUANG swaps in the painted mural frame and mineral-pigment tiles;
# LOTUS uses a plain thin border and a cycle of monochrome ink-lotus tiles;
# SPLASH paints a dark-fantasy oil-impasto board with splattered pigment;
# SPLASH_CLEAN keeps the impasto but calms the noise and the splatter.
enum Style { FRAMED, BARE, DUNHUANG, LOTUS, SPLASH, SPLASH_CLEAN }


## 盘面样式的公共几何/显示规则。备战席等外部视图复用这些函数，
## 保证「格子大小、间隙、是否有边框、用哪套瓷砖材质」与大棋盘一致。
static func has_frame_for_style(style_value: int) -> bool:
	return style_value != Style.BARE


static func frame_shader_for_style(style_value: int) -> Shader:
	match style_value:
		Style.DUNHUANG:
			return MURAL_FRAME_SHADER
		Style.LOTUS:
			return LOTUS_FRAME_SHADER
		Style.SPLASH, Style.SPLASH_CLEAN:
			return SPLASH_FRAME_SHADER
		_:
			return FRAME_SHADER


## 与 _apply_style 传给 shader 的 inner_pad 一致。
static func frame_pad_ratio_for_style(style_value: int) -> float:
	match style_value:
		Style.LOTUS:
			return LOTUS_PAD_RATIO
		Style.SPLASH_CLEAN:
			return CLEAN_PAD_RATIO
		_:
			return FRAME_RATIO


static func tile_theme_for_style(style_value: int) -> int:
	match style_value:
		Style.LOTUS:
			return TILE_THEME_LOTUS
		Style.DUNHUANG:
			return TILE_THEME_MURAL
		Style.SPLASH:
			return TILE_THEME_SPLASH
		Style.SPLASH_CLEAN:
			return TILE_THEME_SPLASH_CLEAN
		Style.BARE:
			return TILE_THEME_INK
		_:
			return TILE_THEME_JADE


## 8×8 棋盘格几何（尺寸 s 为棋盘边长）。_layout 与备战席共用。
static func tile_metrics(style_value: int, s: float) -> Dictionary:
	var pad := s * FRAME_RATIO
	var gap_ratio := TILE_GAP_RATIO
	if style_value == Style.BARE:
		pad = 0.0
		gap_ratio = BARE_GAP_RATIO
	elif style_value == Style.LOTUS:
		pad = s * LOTUS_PAD_RATIO
		gap_ratio = LOTUS_GAP_RATIO
	elif style_value == Style.SPLASH_CLEAN:
		pad = s * CLEAN_PAD_RATIO
		gap_ratio = CLEAN_GAP_RATIO
	var cell := (s - pad * 2.0) / 8.0
	var gap := cell * gap_ratio
	return {
		"pad": pad,
		"cell": cell,
		"gap": gap,
		"tile_size": cell - gap,
	}


var style := Style.FRAMED

var _orientation = BOARD_ORIENTATION.new()
var _locked := false
var _frame: ColorRect
var _ornaments: Control
var _mural_ornaments: Control
var _grid_layer: Control
var _coord_layer: Control
var _fx_layer: Control
var _tiles: Array = []
var _coord_labels: Array = []
var _coord_font: SystemFont
var _selected_index := -1

var _hero_views: Dictionary = {}
var _hero_cells: Dictionary = {}
## 英雄左上角展示星级（暂定等于己方商店等级）；只做显示，不参与规则。
var _hero_stars: Dictionary = {"player": 1, "enemy": 1}
var _unit_views: Dictionary = {}
var _unit_cells: Dictionary = {}
## 阵亡动画期间保留视图：unit_id -> true，动画结束后才真正移除。
var _dying_units: Dictionary = {}
## unit_id -> "player"/"enemy"；用于按当前视角区分敌我边框。
var _unit_sides: Dictionary = {}
## 当前视角的己方（单机/热座固定 player，联机固定 local_side）。
var _view_side := "player"
var _unit_tweens: Dictionary = {}
## 正在播放前冲/受击动画的单位：期间布局同步不要强行把 position 拉回格子。
var _animated_units: Dictionary = {}
var _move_targets: Dictionary = {}
var _place_targets: Dictionary = {}
var _skill_targets: Dictionary = {}
var _damage_font: SystemFont
## 上一帧同步时的单位属性 {unit_id: {hp: max_hp, atk}}，用于检测永久增益并播飘字。
var _last_unit_stats: Dictionary = {}
var _stat_gain_font: SystemFont


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_frame = ColorRect.new()
	_frame.name = "InkStoneFrame"
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var frame_material := ShaderMaterial.new()
	frame_material.shader = FRAME_SHADER
	frame_material.set_shader_parameter("inner_pad", FRAME_RATIO)
	_frame.material = frame_material
	add_child(_frame)

	_ornaments = ORNAMENT_SCRIPT.new()
	_ornaments.name = "CarvedOrnaments"
	_ornaments.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_ornaments)

	_mural_ornaments = MURAL_ORNAMENT_SCRIPT.new()
	_mural_ornaments.name = "MuralOrnaments"
	_mural_ornaments.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_mural_ornaments.visible = false
	add_child(_mural_ornaments)

	_coord_layer = Control.new()
	_coord_layer.name = "Coordinates"
	_coord_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_coord_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_coord_layer)

	_grid_layer = Control.new()
	_grid_layer.name = "JadeGrid"
	_grid_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_grid_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_grid_layer)

	_fx_layer = Control.new()
	_fx_layer.name = "TileEffects"
	_fx_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx_layer.z_index = 1000
	_fx_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_fx_layer)

	_coord_font = SystemFont.new()
	_coord_font.font_names = PackedStringArray(["Georgia", "Times New Roman", "Palatino Linotype"])

	_build_tiles()
	_build_heroes()
	_build_coordinates()
	_apply_style()
	resized.connect(_layout)
	_layout()


func set_style(new_style: int) -> void:
	if style == new_style:
		return
	style = new_style as Style
	_apply_style()
	_layout()
	queue_redraw()


func set_board_flip(value: bool) -> void:
	if _orientation.flip == value:
		return
	_orientation.setup(8, 8, value)
	_layout()


func is_flipped() -> bool:
	return _orientation.flip


func set_locked(value: bool) -> void:
	if _locked == value:
		return
	_locked = value
	if _locked:
		clear_move_targets()
		clear_place_targets()
		clear_skill_targets()


## 设置当前视角的己方：视角另一侧的单位统一用红色边框区分。
## 只影响显示，不改坐标、归属或规则状态。
func set_view_side(side: String) -> void:
	var normalized := side if side == "player" or side == "enemy" else "player"
	if _view_side == normalized:
		return
	_view_side = normalized
	_refresh_unit_borders()


## 高亮当前回合可行动的单位；传空数组则全部取消。
## 只做显示，不改变坐标或规则状态。
func set_actionable_units(unit_ids: Array) -> void:
	for unit_id in _unit_views:
		var view = _unit_views[unit_id]
		if not is_instance_valid(view) or not view.has_method("set_active"):
			continue
		view.set_active(unit_ids.has(unit_id))


## 宝箱强制选择期间：只保留 hover 放大，不点亮可行动边框、不接收点击。
func set_hoverable_units(unit_ids: Array) -> void:
	for unit_id in _unit_views:
		var view = _unit_views[unit_id]
		if not is_instance_valid(view) or not view.has_method("set_hoverable"):
			continue
		view.set_hoverable(unit_ids.has(unit_id))


func _refresh_unit_borders() -> void:
	for unit_id in _unit_views:
		var view = _unit_views[unit_id]
		if not is_instance_valid(view) or not view.has_method("set_enemy"):
			continue
		var unit_side := str(_unit_sides.get(unit_id, ""))
		view.set_enemy(unit_side != "" and unit_side != _view_side)


## 兼容旧调用：英雄单位 id 固定为 <side>_hero。
func set_actionable_heroes(unit_ids: Array) -> void:
	set_actionable_units(unit_ids)


## 设置双方英雄左上角展示星级；星数暂定等于各自商店等级。
## 只改变显示，不写回单位数据，也不影响任何规则。
func set_hero_stars(stars_by_side: Dictionary) -> void:
	for side in ["player", "enemy"]:
		if stars_by_side.has(side):
			_hero_stars[side] = maxi(0, int(stars_by_side[side]))
	for side in _hero_views:
		var view = _hero_views.get(side, null)
		if is_instance_valid(view) and view.has_method("set_stars"):
			view.set_stars(int(_hero_stars.get(side, 1)))


## 显示一组可移动目标格（逻辑坐标）；绿色覆盖只做显示。
func set_move_targets(cells: Array) -> void:
	clear_move_targets()
	if _locked:
		return
	if _selected_index >= 0 and _selected_index < _tiles.size():
		_tiles[_selected_index].set_selected(false)
		_selected_index = -1
	for cell in cells:
		var pos := Vector2i(cell)
		var index := _cell_index(pos)
		if index < 0 or index >= _tiles.size():
			continue
		_move_targets[pos] = true
		_tiles[index].set_move_highlight(true)


func clear_move_targets() -> void:
	for cell in _move_targets:
		var index := _cell_index(cell)
		if index >= 0 and index < _tiles.size():
			_tiles[index].set_move_highlight(false)
	_move_targets.clear()


func has_move_targets() -> bool:
	return not _move_targets.is_empty()


## 拖拽放置高亮：金色描边标出可落子的友方空格。
func set_place_targets(cells: Array) -> void:
	clear_place_targets()
	if _locked:
		return
	for cell in cells:
		var index := _cell_index(Vector2i(cell))
		if index < 0 or index >= _tiles.size():
			continue
		var key := Vector2i(cell)
		_place_targets[key] = true
		_tiles[index].set_place_highlight(true)


func clear_place_targets() -> void:
	for cell in _place_targets:
		var index := _cell_index(cell)
		if index >= 0 and index < _tiles.size():
			_tiles[index].set_place_highlight(false)
	_place_targets.clear()


## 技能瞄准高亮：红色准星框标出合法目标格。
func set_skill_targets(cells: Array) -> void:
	clear_skill_targets()
	if _locked:
		return
	for cell in cells:
		var pos := Vector2i(cell)
		var index := _cell_index(pos)
		if index < 0 or index >= _tiles.size():
			continue
		_skill_targets[pos] = true
		_tiles[index].set_skill_highlight(true)


func clear_skill_targets() -> void:
	for cell in _skill_targets:
		var index := _cell_index(cell)
		if index >= 0 and index < _tiles.size():
			_tiles[index].set_skill_highlight(false)
	_skill_targets.clear()


func has_skill_targets() -> bool:
	return not _skill_targets.is_empty()


## 全局坐标 → 棋盘逻辑格；不在任何格子上返回 (-1, -1)。
## 走 tile.position 而不是自己反算，翻转视角时也正确。
func cell_at_global(global_pos: Vector2) -> Vector2i:
	var local := get_global_transform().affine_inverse() * global_pos
	for tile in _tiles:
		if Rect2(tile.position, tile.size).has_point(local):
			return tile.grid_position
	return Vector2i(-1, -1)


## 逻辑格 → 该格瓷砖的全局矩形（拖拽目标框/调试用）。
func cell_global_rect(cell: Vector2i) -> Rect2:
	var index := _cell_index(cell)
	if index < 0 or index >= _tiles.size():
		return Rect2()
	var tile = _tiles[index]
	var origin: Vector2 = get_global_transform() * tile.position
	return Rect2(origin, tile.size * get_global_transform().get_scale())


## 格子中心的全局坐标（箭头准星、攻击方向共用）。
func cell_global_center(cell: Vector2i) -> Vector2:
	var index := _cell_index(cell)
	if index < 0 or index >= _tiles.size():
		return Vector2.ZERO
	var tile = _tiles[index]
	return get_global_transform() * (tile.position + tile.size * 0.5)


## 单位视图中心的全局坐标（红色箭头起点）。
func unit_global_center(unit_id: String) -> Vector2:
	var view = _unit_views.get(unit_id, null)
	if not is_instance_valid(view):
		return Vector2.ZERO
	return view.get_global_transform() * (view.size * 0.5)


## 单位圆形边缘半径（显示坐标）；箭头从朝向目标的边缘出发。
func unit_edge_radius(unit_id: String) -> float:
	var view = _unit_views.get(unit_id, null)
	if not is_instance_valid(view):
		return 0.0
	var radius := minf(view.size.x, view.size.y) * 0.36
	if view.has_method("edge_radius"):
		radius = float(view.edge_radius())
	return radius * view.get_global_transform().get_scale().x


## 朝向 direction_global 的单位边缘点（全局坐标）。
func unit_edge_point(unit_id: String, direction_global: Vector2) -> Vector2:
	var view = _unit_views.get(unit_id, null)
	if not is_instance_valid(view):
		return unit_global_center(unit_id)
	var dir := direction_global.normalized()
	if dir == Vector2.ZERO:
		return unit_global_center(unit_id)
	if view.has_method("edge_point"):
		var local_dir: Vector2 = view.get_global_transform().affine_inverse().basis_xform(dir)
		var local_point: Vector2 = view.edge_point(local_dir)
		return view.get_global_transform() * local_point
	return unit_global_center(unit_id) + dir * unit_edge_radius(unit_id)


func unit_view(unit_id: String):
	return _unit_views.get(unit_id, null)


## 攻击/受击动画期间锁住单位坐标，避免快照同步把前冲位置立刻拉回格子。
func begin_unit_animation(unit_id: String) -> void:
	_animated_units[unit_id] = true


func end_unit_animation(unit_id: String) -> void:
	_animated_units.erase(unit_id)
	var view = _unit_views.get(unit_id, null)
	if is_instance_valid(view):
		_layout_unit_view(unit_id, view)


## 取消英雄视图的按下缩放；攻击手势接管长按后调用。
func cancel_unit_press(unit_id: String) -> void:
	var view = _unit_views.get(unit_id, null)
	if is_instance_valid(view) and view.has_method("cancel_press"):
		view.cancel_press()


## 播放一次攻击动画：近战前冲/远程弹道，并在命中时闪红 + 伤害数字。
## target_hp < 0 表示未知；== 0 且目标是英雄时，先标记为阵亡，避免同步提前移除视图。
## 返回攻击表现总时长（含阵亡动画），供结算层延迟使用。
func play_attack(
	attacker_id: String,
	target_id: String,
	damage: int,
	ranged: bool,
	target_hp := -1
) -> float:
	return UNIT_ATTACK_FX_SCRIPT.play(
		self, attacker_id, target_id, damage, ranged, target_hp
	)


## 播放一次技能表现。visual_id 来自技能数据（ink_slash / jade_chime）。
## target_cell 由权威事件给出，目标已被移除时仍能在正确位置显示。
## target_hp == 0 时暂时保留阵亡棋子视图，等受击表现播完再移除。
## 返回表现时长。
func play_skill(
	caster_id: String,
	target_id: String,
	damage: int,
	target_cell: Vector2i,
	visual_id := "ink_slash",
	honorable := false,
	bonus_after := 0,
	bonus_delta := 0,
	target_hp := -1
) -> float:
	var target_global := cell_global_center(target_cell)
	var from := unit_global_center(caster_id)
	if is_instance_valid(unit_view(caster_id)):
		from = unit_edge_point(caster_id, target_global - from)

	var held_id := ""
	var target_view = unit_view(target_id)
	if target_hp == 0 and is_instance_valid(target_view) \
		and not target_view.has_method("play_death"):
		held_id = target_id
		_dying_units[target_id] = true
		begin_unit_animation(target_id)

	if visual_id == "jade_chime":
		var cell_rect := cell_global_rect(target_cell)
		var cell_size := cell_rect.size.x if cell_rect.size.x > 0.0 else 64.0
		var jade_fx = JADE_SKILL_FX_SCRIPT.new()
		add_fx(jade_fx)
		jade_fx.play(
			self, from, target_global, cell_size, target_id,
			damage, honorable, bonus_after, bonus_delta
		)
		return float(jade_fx.duration())

	var fx = INK_SLASH_FX_SCRIPT.new()
	add_fx(fx)
	fx.play(from, target_global)
	play_unit_hit(target_id, damage, target_hp == 0)
	spawn_damage_number_at(target_global, damage, 72.0, hit_intensity(target_id, damage, target_hp == 0))
	if held_id != "":
		_release_held_unit_later(held_id)
	return float(fx.duration())


## 受击强度：伤害占目标最大生命的比例；lethal 时至少进入最高档。
func hit_intensity(unit_id: String, damage: int, lethal := false) -> float:
	var target_view = unit_view(unit_id)
	var max_hp := 0
	if is_instance_valid(target_view):
		max_hp = int(target_view.get("max_hp"))
	return HIT_FEEDBACK.intensity_for(damage, max_hp, lethal)


## 受击表现：红闪 + 短促抖动，强度按伤害占最大生命的比例；若目标正被保留（阵亡），等表现播完再释放。
func play_unit_hit(unit_id: String, damage := 0, lethal := false) -> void:
	var target_view = unit_view(unit_id)
	if not is_instance_valid(target_view):
		return
	if target_view.has_method("play_hit"):
		target_view.play_hit(hit_intensity(unit_id, damage, lethal))
	# 英雄阵亡走自己的死亡动画，不在这里提前释放。
	if _dying_units.has(unit_id) and not target_view.has_method("play_death"):
		_release_held_unit_later(unit_id)


## 受击表现结束后再移除被保留的阵亡视图，避免命中帧同帧消失。
func _release_held_unit_later(unit_id: String) -> void:
	var tween := create_tween()
	tween.tween_interval(SKILL_HIT_HOLD)
	tween.tween_callback(func() -> void: release_held_unit(unit_id))


## 技能动画结束时释放被暂时保留的阵亡棋子视图。
func release_held_unit(unit_id: String) -> void:
	if unit_id == "" or not _dying_units.has(unit_id):
		return
	_dying_units.erase(unit_id)
	_animated_units.erase(unit_id)
	_remove_unit_view(unit_id)


## 目标若是英雄且即将死亡，先锁住视图；真正的死亡动画在命中时播放。
func mark_hero_dying(unit_id: String) -> bool:
	var view = _unit_views.get(unit_id, null)
	if not is_instance_valid(view) or not view.has_method("play_death"):
		return false
	_dying_units[unit_id] = true
	begin_unit_animation(unit_id)
	return true


func hero_death_duration() -> float:
	return HERO_DEATH_DURATION


## 命中时播放英雄阵亡动画，并在 duration 后移除视图。
func play_hero_death(
	unit_id: String,
	global_pos: Vector2,
	target_hp: int,
	base_size: float
) -> float:
	var view = _unit_views.get(unit_id, null)
	if not is_instance_valid(view) or not view.has_method("play_death"):
		return 0.0
	if not _dying_units.has(unit_id):
		_dying_units[unit_id] = true
		begin_unit_animation(unit_id)
	if view.has_method("set_hp"):
		view.set_hp(maxi(0, target_hp), int(view.max_hp))
	if view.has_method("play_death"):
		view.play_death()

	var fx = HERO_DEATH_FX_SCRIPT.new()
	fx.name = "HeroDeathFX"
	fx.setup(HERO_DEATH_DURATION, base_size)
	fx.position = get_global_transform().affine_inverse() * global_pos
	add_fx(fx)

	var tween: Tween = create_tween()
	tween.tween_interval(HERO_DEATH_DURATION)
	tween.tween_callback(func() -> void: _finish_hero_death(unit_id, view))
	return HERO_DEATH_DURATION


func is_unit_dying(unit_id: String) -> bool:
	return _dying_units.has(unit_id)


func _finish_hero_death(unit_id: String, view) -> void:
	_dying_units.erase(unit_id)
	if _unit_views.get(unit_id, null) != view:
		return
	_remove_unit_view(unit_id)


func add_fx(node: Node) -> void:
	if is_instance_valid(_fx_layer) and is_instance_valid(node):
		_fx_layer.add_child(node)


func hero_cell(side: String) -> Vector2i:
	return _hero_cells.get(side, Vector2i(-1, -1))


func unit_cell(unit_id: String) -> Vector2i:
	return _unit_cells.get(unit_id, Vector2i(-1, -1))


## 把单位视图移动到新格子；逻辑坐标不变，仅更新显示。
func move_unit(unit_id: String, cell: Vector2i, animated := true) -> void:
	if not _unit_views.has(unit_id):
		return
	_animated_units.erase(unit_id)
	_unit_cells[unit_id] = cell
	var hero_side := _hero_side_for_unit(unit_id)
	if hero_side != "":
		_hero_cells[hero_side] = cell
	clear_move_targets()

	var view = _unit_views[unit_id]
	if not is_instance_valid(view):
		return
	var rect := _unit_rect(cell, view)
	if rect.size == Vector2.ZERO:
		return
	_kill_unit_tween(unit_id)
	view.size = rect.size
	view.pivot_offset = rect.size * 0.5
	if not animated:
		view.position = rect.position
		return
	var tween := create_tween()
	tween.tween_property(view, "position", rect.position, 0.20) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_unit_tweens[unit_id] = tween


func move_hero(side: String, cell: Vector2i, animated := true) -> void:
	move_unit("%s_hero" % side, cell, animated)


## 猴哥筋斗云：沿轻微弧线腾云移动，并留下云雾轨迹。
## 动画期间锁住单位视图；结束前把逻辑格记录为目标格，快照同步不会把位置拉回。
func play_cloud_move(
	unit_id: String,
	from_cell: Vector2i,
	to_cell: Vector2i,
	duration := 0.46
) -> float:
	var view = _unit_views.get(unit_id, null)
	if not is_instance_valid(view):
		return 0.0
	var start_rect := _unit_rect(from_cell, view)
	var end_rect := _unit_rect(to_cell, view)
	if start_rect.size == Vector2.ZERO or end_rect.size == Vector2.ZERO:
		return 0.0
	_kill_unit_tween(unit_id)
	begin_unit_animation(unit_id)
	_unit_cells[unit_id] = to_cell
	var hero_side := _hero_side_for_unit(unit_id)
	if hero_side != "":
		_hero_cells[hero_side] = to_cell
	clear_move_targets()

	view.size = start_rect.size
	view.pivot_offset = start_rect.size * 0.5
	view.position = start_rect.position

	var fx = CLOUD_MOVE_FX_SCRIPT.new()
	add_fx(fx)
	var to_local := get_global_transform().affine_inverse()
	fx.play(
		to_local * cell_global_center(from_cell),
		to_local * cell_global_center(to_cell),
		start_rect.size,
		duration
	)

	var arc := Vector2(0.0, -maxf(22.0, start_rect.size.y * 0.55))
	var tween := create_tween()
	tween.tween_method(
		Callable(self, "_step_cloud_view").bind(
			view, start_rect.position, end_rect.position, arc
		),
		0.0,
		1.0,
		duration
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_callback(
		Callable(self, "_finish_cloud_move").bind(unit_id, view)
	)
	_unit_tweens[unit_id] = tween
	return duration


func _step_cloud_view(
	t: float,
	view,
	from: Vector2,
	to: Vector2,
	arc: Vector2
) -> void:
	if not is_instance_valid(view):
		return
	view.position = from.lerp(to, t) + arc * sin(PI * t)


func _finish_cloud_move(unit_id: String, view) -> void:
	_animated_units.erase(unit_id)
	_layout_unit_view(unit_id, view)


## 用权威状态（或快照）覆盖棋盘上所有单位视图的坐标。
func sync_unit_cells(cells: Dictionary) -> void:
	for unit_id in _unit_views.keys():
		if not cells.has(unit_id):
			if not _dying_units.has(unit_id):
				_remove_unit_view(unit_id)
			continue
		var cell := Vector2i(cells[unit_id])
		if cell == _unit_cells.get(unit_id, Vector2i(-1, -1)):
			continue
		move_unit(unit_id, cell, false)


func sync_hero_cells(cells: Dictionary) -> void:
	var mapped: Dictionary = {}
	for side in cells:
		mapped["%s_hero" % side] = cells[side]
	sync_unit_cells(mapped)


## 用权威状态覆盖棋盘上所有单位视图：新单位补视图，消失的单位移除。
## 英雄沿用英雄视图；普通棋子用矢量令牌视图。只改显示，不碰规则状态。
func sync_units(units: Array, star_scaling: Dictionary = {}) -> void:
	var seen: Dictionary = {}
	for unit in units:
		if unit == null:
			continue
		var unit_id := str(unit.battle_unit_id)
		if unit_id == "":
			continue
		seen[unit_id] = true
		if _dying_units.has(unit_id):
			continue
		_unit_sides[unit_id] = str(unit.side)
		var view = _unit_views.get(unit_id, null)
		var existed := is_instance_valid(view)
		if not existed:
			view = _spawn_unit_view(unit, star_scaling)
			if view == null:
				continue
		elif view.has_method("set_sick"):
			view.set_sick(bool(unit.entered_board_this_turn))
		if view.has_method("set_star"):
			view.set_star(int(unit.star))
		if view.has_method("set_stat_baseline") and not bool(unit.is_hero):
			var piece_config := _piece_config(str(unit.def_id))
			if not piece_config.is_empty():
				var base_stats := STAR_RULES_SCRIPT.base_stats_for(
					piece_config, int(unit.star), star_scaling
				)
				view.set_stat_baseline(int(base_stats["hp"]), int(base_stats["atk"]))
		if view.has_method("set_hp"):
			view.set_hp(int(unit.hp), int(unit.max_hp))
		if view.has_method("set_atk"):
			view.set_atk(int(unit.atk))
		if view.has_method("set_enemy"):
			view.set_enemy(str(unit.side) != _view_side)
		var cell: Vector2i = unit.pos
		if cell != _unit_cells.get(unit_id, Vector2i(-1, -1)):
			move_unit(unit_id, cell, false)
		else:
			_layout_unit_view(unit_id, view)

		# 已存在的单位属性变大（如硕根「内卷」）：飘 +N/+N。新上阵/三合新棋子不飘。
		var stats := {"hp": int(unit.max_hp), "atk": int(unit.atk)}
		if existed and _last_unit_stats.has(unit_id):
			var delta := stat_gain_delta(_last_unit_stats[unit_id], stats)
			var atk_gain := int(delta.get("atk", 0))
			var hp_gain := int(delta.get("hp", 0))
			if atk_gain > 0 or hp_gain > 0:
				spawn_stat_gain_at(unit_id, atk_gain, hp_gain)
		_last_unit_stats[unit_id] = stats

	for unit_id in _unit_views.keys():
		if not seen.has(unit_id) and not _dying_units.has(unit_id):
			_remove_unit_view(unit_id)
	for unit_id in _last_unit_stats.keys():
		if not seen.has(unit_id):
			_last_unit_stats.erase(unit_id)


## 重赛时清空增益检测缓存，避免复用的单位 id 误飘字。
func clear_stat_gain_cache() -> void:
	_last_unit_stats.clear()


## 属性增量：只取正增长；缺省键视为无变化（首次同步不飘字）。
static func stat_gain_delta(prev: Dictionary, now: Dictionary) -> Dictionary:
	var result := {}
	for key in ["hp", "atk"]:
		var before := int(prev.get(key, now.get(key, 0)))
		var after := int(now.get(key, before))
		result[key] = maxi(0, after - before)
	return result


## 飘字文本：+攻击/+生命；都为正时合并为 +A/H。
static func stat_gain_text(atk_gain: int, hp_gain: int) -> String:
	if atk_gain > 0 and hp_gain > 0:
		return "+%d/+%d" % [atk_gain, hp_gain]
	if atk_gain > 0:
		return "+%d 攻" % atk_gain
	if hp_gain > 0:
		return "+%d 命" % hp_gain
	return ""


## 在指定全局位置飘出伤害数字；攻击动画在命中时调用。
## 默认朱红；玉鸣等技能可传入自己的字色/描边；intensity 控制字号。
func spawn_damage_number_at(
	global_pos: Vector2,
	amount: int,
	base_size := 72.0,
	intensity := 1.0,
	color := Color("#ff6a55"),
	outline := Color(0.16, 0.02, 0.01, 0.95)
) -> void:
	if amount <= 0:
		return
	var strength := clampf(intensity, HIT_FEEDBACK.INTENSITY_MIN, HIT_FEEDBACK.INTENSITY_MAX)
	var number_scale := 0.85 + 0.25 * strength
	var label := Label.new()
	label.name = "DamageNumber"
	label.text = "-%d" % amount
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", _damage_number_font())
	label.add_theme_font_size_override(
		"font_size", maxi(14, int(round(base_size * 0.24 * number_scale)))
	)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", outline)
	label.add_theme_constant_override("outline_size", 4)
	label.size = Vector2(maxf(64.0, base_size * 0.9), maxf(28.0, base_size * 0.35))
	var local_center: Vector2 = get_global_transform().affine_inverse() * global_pos
	label.position = local_center - label.size * 0.5 + Vector2(0.0, -base_size * 0.15)
	label.modulate.a = 0.0
	add_fx(label)

	var tween := label.create_tween()
	tween.tween_property(label, "modulate:a", 1.0, 0.06)
	tween.parallel().tween_property(
		label, "position:y", label.position.y - base_size * 0.55, 0.55
	).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(label, "modulate:a", 0.0, 0.38).set_delay(0.18)
	tween.tween_callback(label.queue_free)


func _damage_number_font() -> SystemFont:
	if _damage_font == null:
		_damage_font = SystemFont.new()
		_damage_font.font_names = PackedStringArray(["Arial", "Segoe UI", "Verdana"])
		_damage_font.font_weight = 700
	return _damage_font


## 永久增益飘字（如硕根「内卷」）：绿色 +N/+N，轻微放大后上浮淡出；
## 同时让棋子视图播放金色光晕 + 墨环（BuffFeedback 第 3、4 层）。
## 纯表现：数值已由规则层结算，这里只读结果。
func spawn_stat_gain_at(
	unit_id: String,
	atk_gain: int,
	hp_gain: int,
	base_size := 72.0
) -> void:
	var text := stat_gain_text(atk_gain, hp_gain)
	if text == "" or not is_inside_tree():
		return
	var view = _unit_views.get(unit_id, null)
	if is_instance_valid(view) and view.has_method("play_buff"):
		view.play_buff(atk_gain + hp_gain)
	var global_pos: Vector2 = unit_global_center(unit_id)
	var label := Label.new()
	label.name = "StatGainNumber"
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", _ensure_stat_gain_font())
	label.add_theme_font_size_override("font_size", maxi(14, int(round(base_size * 0.26))))
	label.add_theme_color_override("font_color", Color("#8fe08a"))
	label.add_theme_color_override("font_outline_color", Color(0.05, 0.12, 0.05, 0.95))
	label.add_theme_constant_override("outline_size", 4)
	label.size = Vector2(maxf(80.0, base_size), maxf(28.0, base_size * 0.35))
	var local_center: Vector2 = get_global_transform().affine_inverse() * global_pos
	label.position = local_center - label.size * 0.5 + Vector2(0.0, base_size * 0.05)
	label.pivot_offset = label.size * 0.5
	label.scale = Vector2(0.7, 0.7)
	label.modulate.a = 0.0
	add_fx(label)

	var tween := label.create_tween()
	tween.tween_property(label, "modulate:a", 1.0, 0.05)
	tween.parallel().tween_property(label, "scale", Vector2(1.14, 1.14), 0.12) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(
		label, "position:y", label.position.y - base_size * 0.5, 0.6
	).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "scale", Vector2.ONE, 0.10)
	tween.parallel().tween_property(label, "modulate:a", 0.0, 0.32).set_delay(0.22)
	tween.tween_callback(label.queue_free)


func _ensure_stat_gain_font() -> SystemFont:
	if _stat_gain_font == null:
		_stat_gain_font = SystemFont.new()
		_stat_gain_font.font_names = PackedStringArray([
			"KaiTi", "STKaiti", "楷体", "Microsoft YaHei UI", "Microsoft YaHei",
			"Segoe UI", "Arial",
		])
		_stat_gain_font.font_weight = 700
	return _stat_gain_font


func _piece_config(def_id: String) -> Dictionary:
	var config_db = get_node_or_null("/root/ConfigDB")
	if config_db == null:
		return {}
	return config_db.get_piece(def_id)


func _spawn_unit_view(unit, star_scaling: Dictionary = {}):
	var unit_id := str(unit.battle_unit_id)
	var def_data: Dictionary = _piece_config(str(unit.def_id))
	var config_db = get_node_or_null("/root/ConfigDB")
	var faction_color := Color("#3f493f")
	var faction_id := str(def_data.get("faction", unit.faction))
	if config_db != null and config_db.factions.has(faction_id):
		var color_text := str(config_db.factions[faction_id].get("color", ""))
		if Color.html_is_valid(color_text):
			faction_color = Color(color_text)

	if bool(unit.is_hero):
		var hero_view = HERO_PIECE_SCRIPT.new()
		hero_view.name = "Hero" + unit.side.capitalize()
		var theme := str(def_data.get("visual", {}).get("theme", "ink" if unit.side == "player" else "jade"))
		hero_view.setup(unit.side, theme, faction_color)
		hero_view.set_hp(int(unit.hp), int(unit.max_hp))
		hero_view.set_stars(int(_hero_stars.get(unit.side, 1)))
		hero_view.z_index = 900
		hero_view.hero_press_started.connect(_on_hero_press_started)
		hero_view.hero_pressed.connect(_on_hero_pressed)
		hero_view.hover_started.connect(func() -> void: unit_hovered.emit(unit_id))
		hero_view.hover_ended.connect(func() -> void: unit_hover_ended.emit(unit_id))
		add_child(hero_view)
		_unit_views[unit_id] = hero_view
		_unit_cells[unit_id] = unit.pos
		_unit_sides[unit_id] = str(unit.side)
		hero_view.set_enemy(str(unit.side) != _view_side)
		_hero_views[unit.side] = hero_view
		_hero_cells[unit.side] = unit.pos
		return hero_view

	if def_data.is_empty():
		return null
	var view = PIECE_VIEW_SCRIPT.new()
	view.name = "Unit_" + unit_id
	view.setup(def_data, faction_color, unit_id, PIECE_VIEW_SCRIPT.Mode.TOKEN)
	view.set_star(int(unit.star))
	var base_stats := STAR_RULES_SCRIPT.base_stats_for(
		def_data, int(unit.star), star_scaling
	)
	view.set_stat_baseline(int(base_stats["hp"]), int(base_stats["atk"]))
	view.set_hp(int(unit.hp), int(unit.max_hp))
	view.set_atk(int(unit.atk))
	view.set_sick(bool(unit.entered_board_this_turn))
	view.set_enemy(str(unit.side) != _view_side)
	view.z_index = 880
	view.press_started.connect(_on_piece_press_started)
	view.unit_pressed.connect(_on_unit_view_pressed)
	view.hover_started.connect(func() -> void: unit_hovered.emit(unit_id))
	view.hover_ended.connect(func() -> void: unit_hover_ended.emit(unit_id))
	add_child(view)
	_unit_views[unit_id] = view
	_unit_cells[unit_id] = unit.pos
	return view


func _layout_unit_view(unit_id: String, view) -> void:
	if not is_instance_valid(view):
		return
	if _dying_units.has(unit_id) or bool(_animated_units.get(unit_id, false)):
		return
	var rect := _unit_rect(_unit_cells.get(unit_id, Vector2i(-1, -1)), view)
	if rect.size == Vector2.ZERO:
		return
	view.size = rect.size
	view.pivot_offset = rect.size * 0.5
	view.position = rect.position


## 左键按下：只转发给攻击手势计时，不改变移动选择。
func _on_piece_press_started(unit_id: String) -> void:
	if _locked:
		return
	unit_press_started.emit(unit_id)


## 左键松开：短按才选中棋子并显示绿色移动格。
func _on_unit_view_pressed(unit_id: String) -> void:
	if _locked:
		return
	if not _move_targets.is_empty():
		selection_cancelled.emit()
		return
	unit_pressed.emit(unit_id)


## 指针停在有棋子的格子上（棋子本体不接收事件时由瓷砖转发）。
func _on_tile_hovered(cell: Vector2i) -> void:
	var unit_id := _unit_id_at_cell(cell)
	if unit_id != "":
		unit_hovered.emit(unit_id)


func _on_tile_unhovered(cell: Vector2i) -> void:
	var unit_id := _unit_id_at_cell(cell)
	if unit_id != "":
		unit_hover_ended.emit(unit_id)


## 该格上的单位 id（英雄/普通棋子）；空格返回空串。只读显示数据。
func _unit_id_at_cell(cell: Vector2i) -> String:
	for unit_id in _unit_cells:
		if _unit_cells[unit_id] == cell:
			return str(unit_id)
	return ""


func _apply_style() -> void:
	var framed := style == Style.FRAMED
	var mural := style == Style.DUNHUANG
	var lotus := style == Style.LOTUS
	var splash := style == Style.SPLASH
	var splash_clean := style == Style.SPLASH_CLEAN
	if is_instance_valid(_frame):
		_frame.visible = has_frame_for_style(style)
		var frame_material := _frame.material as ShaderMaterial
		if frame_material:
			var target_shader := frame_shader_for_style(style)
			if frame_material.shader != target_shader:
				frame_material.shader = target_shader
			frame_material.set_shader_parameter("inner_pad", frame_pad_ratio_for_style(style))
			if target_shader == SPLASH_FRAME_SHADER:
				frame_material.set_shader_parameter("clean_amount", 1.0 if splash_clean else 0.0)
	if is_instance_valid(_ornaments):
		_ornaments.visible = framed
	if is_instance_valid(_mural_ornaments):
		_mural_ornaments.visible = mural
	if is_instance_valid(_coord_layer):
		_coord_layer.visible = framed or mural or splash or splash_clean

	var coord_color := Color(0.800, 0.675, 0.425, 0.50)
	var coord_shadow := Color(0.02, 0.03, 0.02, 0.30)
	var coord_outline := Color(0, 0, 0, 0)
	var outline_size := 0
	if mural:
		coord_color = Color(0.965, 0.900, 0.730, 0.94)
		coord_shadow = Color(0.090, 0.030, 0.018, 0.75)
		coord_outline = Color(0.110, 0.038, 0.022, 0.90)
		outline_size = 3
	elif splash or splash_clean:
		coord_color = Color(0.860, 0.740, 0.500, 0.82)
		coord_shadow = Color(0.050, 0.040, 0.030, 0.70)
		coord_outline = Color(0.070, 0.055, 0.040, 0.80)
		outline_size = 2
	for entry in _coord_labels:
		var first: Label = entry[0]
		var second: Label = entry[1]
		first.add_theme_color_override("font_color", coord_color)
		second.add_theme_color_override("font_color", coord_color)
		first.add_theme_color_override("font_shadow_color", coord_shadow)
		second.add_theme_color_override("font_shadow_color", coord_shadow)
		first.add_theme_color_override("font_outline_color", coord_outline)
		second.add_theme_color_override("font_outline_color", coord_outline)
		first.add_theme_constant_override("outline_size", outline_size)
		second.add_theme_constant_override("outline_size", outline_size)

	var tile_theme := tile_theme_for_style(style)
	for tile in _tiles:
		tile.set_tile_theme(tile_theme)


func _build_tiles() -> void:
	for row in range(8):
		for col in range(8):
			var tile = TILE_SCRIPT.new()
			tile.name = "Tile_%d_%d" % [row, col]
			tile.index = row * 8 + col
			tile.grid_position = Vector2i(col, row)
			tile.dark_tile = (row + col) % 2 == 1
			tile.clicked.connect(_on_tile_clicked)
			tile.mouse_entered.connect(_on_tile_hovered.bind(tile.grid_position))
			tile.mouse_exited.connect(_on_tile_unhovered.bind(tile.grid_position))
			_grid_layer.add_child(tile)
			_tiles.append(tile)


func _build_heroes() -> void:
	_hero_views.clear()
	_hero_cells.clear()
	_unit_views.clear()
	_unit_cells.clear()
	_unit_sides.clear()
	_animated_units.clear()
	_dying_units.clear()

	var config_db = get_node_or_null("/root/ConfigDB")
	var match_data: Dictionary = {}
	var board_data: Dictionary = {}
	if config_db != null:
		match_data = config_db.get_match(DEFAULT_MATCH_ID)
		var board_id := str(match_data.get("board_id", DEFAULT_BOARD_ID))
		board_data = config_db.get_board(board_id)

	var starts: Dictionary = board_data.get("hero_start", {})
	var hero_map: Dictionary = match_data.get("heroes", {})

	for side in ["player", "enemy"]:
		var start: Dictionary = starts.get(side, {})
		var fallback: Vector2i = FALLBACK_HERO_CELLS[side]
		var cell := Vector2i(
			int(start.get("col", fallback.x)),
			int(start.get("row", fallback.y))
		)
		var hero_id := str(hero_map.get(side, ""))
		var hero_data: Dictionary = {}
		if config_db != null:
			hero_data = config_db.get_hero(hero_id)

		# The vector crest follows the hero's data theme; the token color
		# follows the faction color.  Both stay presentation-only.
		var visual: Dictionary = hero_data.get("visual", {})
		var theme := str(visual.get("theme", "ink" if side == "player" else "jade"))
		var faction_color := Color("#3f493f") if side == "player" else Color("#6d9a80")
		var faction_id := str(hero_data.get("faction", ""))
		if config_db != null and config_db.factions.has(faction_id):
			var color_text := str(config_db.factions[faction_id].get("color", ""))
			if Color.html_is_valid(color_text):
				faction_color = Color(color_text)

		var unit_id := "%s_hero" % side
		var view = HERO_PIECE_SCRIPT.new()
		view.name = "Hero" + side.capitalize()
		view.setup(side, theme, faction_color)
		var hero_hp := int(hero_data.get("stats", {}).get("hp", 0))
		view.set_hp(hero_hp, hero_hp)
		view.set_stars(int(_hero_stars.get(side, 1)))
		view.z_index = 900
		view.hero_press_started.connect(_on_hero_press_started)
		view.hero_pressed.connect(_on_hero_pressed)
		view.hover_started.connect(func() -> void: unit_hovered.emit(unit_id))
		view.hover_ended.connect(func() -> void: unit_hover_ended.emit(unit_id))
		add_child(view)
		_hero_views[side] = view
		_hero_cells[side] = cell
		_unit_views[unit_id] = view
		_unit_cells[unit_id] = cell
		_unit_sides[unit_id] = side
		view.set_enemy(side != _view_side)


func _layout_units() -> void:
	for unit_id in _unit_views:
		if _dying_units.has(unit_id) or bool(_animated_units.get(unit_id, false)):
			continue
		var view = _unit_views[unit_id]
		if not is_instance_valid(view):
			continue
		var rect := _unit_rect(_unit_cells[unit_id], view)
		if rect.size == Vector2.ZERO:
			continue
		_kill_unit_tween(unit_id)
		view.size = rect.size
		view.pivot_offset = rect.size * 0.5
		view.position = rect.position


func _hero_rect(cell: Vector2i) -> Rect2:
	return _unit_rect(cell, null)


## 单位在格子里的显示矩形。英雄近整格；普通棋子略小，留出格线。
func _unit_rect(cell: Vector2i, view) -> Rect2:
	var index := _cell_index(cell)
	if index < 0 or index >= _tiles.size():
		return Rect2()
	var tile = _tiles[index]
	var fill := HERO_PIECE_SCRIPT.CELL_FILL_RATIO
	if view != null and view.has_method("is_actionable"):
		fill = 0.96
	var target_size: Vector2 = tile.size * fill
	return Rect2(tile.position + (tile.size - target_size) * 0.5, target_size)


func _cell_index(cell: Vector2i) -> int:
	if cell.x < 0 or cell.y < 0 or cell.x >= _orientation.cols or cell.y >= _orientation.rows:
		return -1
	return cell.y * _orientation.cols + cell.x


func _kill_unit_tween(unit_id: String) -> void:
	var tween = _unit_tweens.get(unit_id, null)
	if tween != null and is_instance_valid(tween) and tween.is_valid():
		tween.kill()
	_unit_tweens.erase(unit_id)


func _hero_side_for_unit(unit_id: String) -> String:
	for side in ["player", "enemy"]:
		if unit_id == "%s_hero" % side:
			return side
	return ""


func _remove_unit_view(unit_id: String) -> void:
	_kill_unit_tween(unit_id)
	var view = _unit_views.get(unit_id, null)
	if is_instance_valid(view):
		view.queue_free()
	_unit_views.erase(unit_id)
	_unit_cells.erase(unit_id)
	_unit_sides.erase(unit_id)
	_animated_units.erase(unit_id)
	_dying_units.erase(unit_id)
	var hero_side := _hero_side_for_unit(unit_id)
	if hero_side != "":
		_hero_views.erase(hero_side)
		_hero_cells.erase(hero_side)


func _build_coordinates() -> void:
	for i in range(8):
		var letter: String = FILE_LETTERS[i]
		var top_label := _make_coord_label(letter)
		var bottom_label := _make_coord_label(letter)
		_coord_layer.add_child(top_label)
		_coord_layer.add_child(bottom_label)
		_coord_labels.append([top_label, bottom_label, "letter", i])

		var rank := str(8 - i)
		var left_label := _make_coord_label(rank)
		var right_label := _make_coord_label(rank)
		_coord_layer.add_child(left_label)
		_coord_layer.add_child(right_label)
		_coord_labels.append([left_label, right_label, "rank", i])


func _make_coord_label(text_value: String) -> Label:
	var label := Label.new()
	label.text = text_value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", _coord_font)
	label.add_theme_color_override("font_color", Color(0.800, 0.675, 0.425, 0.50))
	label.add_theme_color_override("font_shadow_color", Color(0.02, 0.03, 0.02, 0.30))
	label.add_theme_constant_override("shadow_offset_x", 0)
	label.add_theme_constant_override("shadow_offset_y", 1)
	return label


func _layout() -> void:
	var s := minf(size.x, size.y)
	if s < 120.0 or _tiles.is_empty():
		return

	queue_redraw()
	var metrics := tile_metrics(style, s)
	var pad: float = metrics["pad"]
	var cell: float = metrics["cell"]
	var gap: float = metrics["gap"]
	var tile_size: float = metrics["tile_size"]
	var font_size := maxi(10, int(s * 0.0155))

	for tile in _tiles:
		var view_cell: Vector2i = _orientation.to_view(tile.grid_position)
		var col: int = view_cell.x
		var row: int = view_cell.y
		tile.position = Vector2(pad + col * cell + gap * 0.5, pad + row * cell + gap * 0.5)
		tile.size = Vector2(tile_size, tile_size)
		tile.set_wash_rect(Vector2(pad + col * cell, pad + row * cell) / s, cell / s)

	_layout_units()

	if style != Style.FRAMED and style != Style.DUNHUANG and style != Style.SPLASH and style != Style.SPLASH_CLEAN:
		return

	for entry in _coord_labels:
		var first: Label = entry[0]
		var second: Label = entry[1]
		var kind: String = entry[2]
		var index: int = entry[3]
		var view_index := _view_coord_index(kind, index)
		first.add_theme_font_size_override("font_size", font_size)
		second.add_theme_font_size_override("font_size", font_size)
		if style == Style.SPLASH_CLEAN:
			# The slim frame band is too shallow for the default offsets, so
			# centre the coordinates inside it instead of hanging them beside
			# the playfield.
			var band := pad
			var band_label_h := maxf(12.0, minf(font_size + 4.0, band * 0.80))
			if kind == "letter":
				var bx := pad + view_index * cell
				first.position = Vector2(bx, (band - band_label_h) * 0.5)
				first.size = Vector2(cell, band_label_h)
				second.position = Vector2(bx, s - pad + (band - band_label_h) * 0.5)
				second.size = Vector2(cell, band_label_h)
			else:
				var by := pad + view_index * cell
				var band_w := minf(cell, band * 0.72)
				first.position = Vector2((band - band_w) * 0.5, by)
				first.size = Vector2(band_w, cell)
				second.position = Vector2(s - pad + (band - band_w) * 0.5, by)
				second.size = Vector2(band_w, cell)
			continue
		var label_w := cell
		var label_h := maxf(font_size + 4.0, 14.0)
		if kind == "letter":
			var x := pad + view_index * cell
			first.position = Vector2(x, pad - label_h - maxf(3.0, pad * 0.18))
			first.size = Vector2(cell, label_h)
			second.position = Vector2(x, s - pad + maxf(3.0, pad * 0.10))
			second.size = Vector2(cell, label_h)
		else:
			var y := pad + view_index * cell
			var rank_w := pad * 0.5
			first.position = Vector2(pad * 0.24, y)
			first.size = Vector2(rank_w, cell)
			second.position = Vector2(s - pad * 0.74, y)
			second.size = Vector2(rank_w, cell)


func _view_coord_index(kind: String, core_index: int) -> int:
	if kind == "letter":
		return _orientation.to_view(Vector2i(core_index, 0)).x
	return _orientation.to_view(Vector2i(0, core_index)).y


## 移动选择中，点击棋盘以外的空白区域也取消选择。
## 棋盘格/棋子/按钮会先消费点击，因此这里只处理未被消费的左键按下。
func _unhandled_input(event: InputEvent) -> void:
	if _locked or _move_targets.is_empty():
		return
	if not (event is InputEventMouseButton) or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if not event.pressed:
		return
	selection_cancelled.emit()
	get_viewport().set_input_as_handled()


## 左键按下：只转发给攻击手势计时，不立即显示移动格。
func _on_hero_press_started(side: String) -> void:
	if _locked:
		return
	unit_press_started.emit("%s_hero" % side)


## 左键松开：短按才选中英雄并显示绿色移动格。
func _on_hero_pressed(side: String) -> void:
	if _locked:
		return
	# 移动选择中再松开棋子本身（或另一枚棋子）视为取消。
	if not _move_targets.is_empty():
		selection_cancelled.emit()
		return
	unit_pressed.emit("%s_hero" % side)


func _on_tile_clicked(index: int) -> void:
	if _locked:
		return

	# 移动选择中：绿色格执行移动，其他格取消选择；不进入普通格子选中。
	if not _move_targets.is_empty():
		var cell := Vector2i(index % _orientation.cols, index / _orientation.cols)
		if _move_targets.has(cell):
			move_target_pressed.emit(cell)
		else:
			selection_cancelled.emit()
		return

	# Clicking the already-selected tile toggles it off; clicking another tile
	# moves the selection across.  Pieces are display-only for now.
	if _selected_index == index:
		_tiles[index].set_selected(false)
		_selected_index = -1
		tile_selected.emit(-1)
		return

	if _selected_index >= 0 and _selected_index < _tiles.size():
		_tiles[_selected_index].set_selected(false)

	_selected_index = index
	_tiles[index].set_selected(true)
	_spawn_ripple(index)
	tile_selected.emit(index)


func _spawn_ripple(index: int) -> void:
	var tile = _tiles[index]
	var tile_size: float = tile.size.x
	var diameter := tile_size * 2.7
	var ripple = RIPPLE_SCRIPT.new()
	ripple.size = Vector2(diameter, diameter)
	ripple.position = tile.position + tile.size * 0.5 - ripple.size * 0.5
	_fx_layer.add_child(ripple)
	ripple.play(tile_size * 1.15, 0.70)


func selected_index() -> int:
	return _selected_index


func _make_shadow_box(color: Color, radius: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.corner_radius_top_left = radius
	box.corner_radius_top_right = radius
	box.corner_radius_bottom_left = radius
	box.corner_radius_bottom_right = radius
	box.anti_aliasing = true
	box.anti_aliasing_size = 1.0
	return box


func _draw() -> void:
	var s := minf(size.x, size.y)
	if s < 120.0:
		return

	# Wide, soft contact shadow.  Tight enough to survive the board now filling
	# almost the entire vertical canvas, including on 16:9 displays.
	var base := Rect2(Vector2.ZERO, size)
	var radius := int(s * 0.032)
	var layers := 9
	for i in range(layers - 1, -1, -1):
		var grow := float(i) * s * 0.0035 + s * 0.0025
		var falloff := 1.0 - float(i) / float(layers)
		var alpha := 0.075 * falloff * falloff
		var rect := base.grow(grow)
		rect.position.y += s * 0.008 + grow * 0.20
		draw_style_box(_make_shadow_box(Color(0.012, 0.018, 0.013, alpha), radius + i * 2), rect)

	# The bare board has no lacquer slab, so the shadow layers above also become
	# the dark grooves between tiles.  There is nothing else to draw.
	if style == Style.BARE:
		return

	draw_style_box(
		_make_shadow_box(Color(0.010, 0.016, 0.012, 0.24), radius + 1),
		Rect2(Vector2(1.0, 1.0), size - Vector2(2.0, 2.0)).grow(s * 0.002)
	)

	# Warm reflected light at the very edge of the lacquer.
	draw_style_box(_make_shadow_box(Color(0.82, 0.67, 0.36, 0.030), radius + 5), base.grow(s * 0.006))
