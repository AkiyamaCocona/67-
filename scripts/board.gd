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
## 保护罩免疫伤害表现（荆棘打到罩内攻击者等）：只做罩面涟漪，不产生数值/受击。
signal shield_immune_pulse(unit_id: String)
## 公开状态里某单位定身从 >0 变为 0：只做到期墨屑淡出表现（本地/房主/客机同一路径）。
signal immobilize_state_ended(unit_id: String, cell: Vector2i)
## 法天象地单位在释放当回合（已耗行动）被左键尝试移动：只弹「本回合已行动」toast，不改规则。
signal fatian_press_blocked(unit_id: String)
## 悬停棋盘安检墙格（墙格无单位）：只驱动墙介绍栏等被动提示层，不拦点击。
signal wall_hovered(wall_id: String, cell: Vector2i)
signal wall_hover_ended(wall_id: String, cell: Vector2i)
## 悬停棋盘地面宝器格（非单位）：只驱动地面宝器介绍栏等被动提示层，不拦点击。
signal ground_treasure_hovered(cell: Vector2i)
signal ground_treasure_hover_ended(cell: Vector2i)

const BoardStyle := preload("res://scripts/board/board_style.gd")
const BoardCoordinates := preload("res://scripts/board/board_coordinates.gd")
const BoardPopups := preload("res://scripts/board/board_popups.gd")

## 样式/几何实现已迁到 board_style.gd；这里保留同名常量给外部视图（备战席等）。
const FRAME_SHADER := BoardStyle.FRAME_SHADER
const MURAL_FRAME_SHADER := BoardStyle.MURAL_FRAME_SHADER
const LOTUS_FRAME_SHADER := BoardStyle.LOTUS_FRAME_SHADER
const SPLASH_FRAME_SHADER := BoardStyle.SPLASH_FRAME_SHADER
const TILE_SCRIPT := preload("res://scripts/jade_tile.gd")
const ORNAMENT_SCRIPT := preload("res://scripts/board_ornaments.gd")
const MURAL_ORNAMENT_SCRIPT := preload("res://scripts/dunhuang_ornaments.gd")
const RIPPLE_SCRIPT := preload("res://scripts/ink_ripple.gd")
const UNIT_LAYER_SCRIPT := preload("res://scripts/board/board_unit_layer.gd")
const LAYOUT_SCRIPT := preload("res://scripts/board/board_layout.gd")
const INTERACTION_SCRIPT := preload("res://scripts/board/board_interaction.gd")
const ART_SCRIPT := preload("res://scripts/board/board_art.gd")
const BOARD_ORIENTATION := preload("res://scripts/board/board_orientation.gd")
const BoardCombatFx := preload("res://scripts/board/board_combat_fx.gd")
const GROUND_TREASURES_SCRIPT := preload("res://scripts/board/board_ground_treasures.gd")
const WALL_LAYER_SCRIPT := preload("res://scripts/board/wall_layer.gd")
const WALL_ART := preload("res://scripts/art/wall_art.gd")
const FATIAN_HIGHLIGHT_SCRIPT := preload("res://scripts/board/fatian_highlight_view.gd")
const FatianArtScript := preload("res://scripts/art/fatian_art.gd")
const FatianDataScript := preload("res://core/rules/fatian_rules_data.gd")
const ImmobilizeRulesScript := preload("res://core/rules/immobilize_rules.gd")
const FreezeRulesScript := preload("res://core/rules/freeze_rules.gd")

const DEFAULT_BOARD_ID := "standard_8x8"
const DEFAULT_MATCH_ID := "standard_match"
# Player starts on D1 and enemy on E8, so the two heroes are symmetric
# around the board centre.
const FALLBACK_HERO_CELLS := {"player": Vector2i(3, 7), "enemy": Vector2i(4, 0)}

# Mirrors jade_tile.gd's TileTheme enum; passed as an int to set_tile_theme().
const TILE_THEME_JADE := BoardStyle.TILE_THEME_JADE
const TILE_THEME_INK := BoardStyle.TILE_THEME_INK
const TILE_THEME_MURAL := BoardStyle.TILE_THEME_MURAL
const TILE_THEME_LOTUS := BoardStyle.TILE_THEME_LOTUS
const TILE_THEME_SPLASH := BoardStyle.TILE_THEME_SPLASH
const TILE_THEME_SPLASH_CLEAN := BoardStyle.TILE_THEME_SPLASH_CLEAN

# Display variants (driven by the Style enum).  FRAMED keeps the carved ink-stone border and coordinates;
# BARE drops both so the 8x8 playfield can fill the whole board rectangle;
# DUNHUANG swaps in the painted mural frame and mineral-pigment tiles;
# LOTUS uses a plain thin border and a cycle of monochrome ink-lotus tiles;
# SPLASH paints a dark-fantasy oil-impasto board with splattered pigment;
# SPLASH_CLEAN keeps the impasto but calms the noise and the splatter.
enum Style { FRAMED, BARE, DUNHUANG, LOTUS, SPLASH, SPLASH_CLEAN }


## 盘面样式的公共几何/显示规则。备战席等外部视图复用这些函数，
## 保证「格子大小、间隙、是否有边框、用哪套瓷砖材质」与大棋盘一致。
## 实现在 board_style.gd；这里保留 Board 上的同名入口。
static func has_frame_for_style(style_value: int) -> bool:
	return BoardStyle.has_frame(style_value == Style.BARE)


static func frame_shader_for_style(style_value: int) -> Shader:
	return BoardStyle.frame_shader(
		style_value == Style.DUNHUANG,
		style_value == Style.LOTUS,
		style_value == Style.SPLASH or style_value == Style.SPLASH_CLEAN
	)


## 与 _apply_style 传给 shader 的 inner_pad 一致。
static func frame_pad_ratio_for_style(style_value: int) -> float:
	return BoardStyle.frame_pad_ratio(
		style_value == Style.LOTUS, style_value == Style.SPLASH_CLEAN
	)


static func tile_theme_for_style(style_value: int) -> int:
	return BoardStyle.tile_theme(
		style_value == Style.BARE,
		style_value == Style.LOTUS,
		style_value == Style.DUNHUANG,
		style_value == Style.SPLASH,
		style_value == Style.SPLASH_CLEAN
	)


## 8×8 棋盘格几何（尺寸 s 为棋盘边长）。_layout 与备战席共用。
static func tile_metrics(style_value: int, s: float) -> Dictionary:
	return BoardStyle.tile_metrics(
		s,
		style_value == Style.BARE,
		style_value == Style.LOTUS,
		style_value == Style.SPLASH_CLEAN
	)


var style := Style.FRAMED

var _orientation = BOARD_ORIENTATION.new()
var _locked := false
var _frame: ColorRect
var _ornaments: Control
var _mural_ornaments: Control
var _grid_layer: Control
var _coord_layer: Control
## 地面特效层：贴地影子/冲击环/尘土，位于棋子视图（z 880/900）之下。
var _ground_fx_layer: Control
## 地面宝器层：定海神针亡语立绘（z 875），在贴地特效之上、棋子之下。
var _ground_treasure_layer: Control
## 安检墙层：程序绘制水墨长方墙（z 878 = WallArt.Z_LAYER），高于地面宝器、低于法天象地/棋子。
var _wall_layer: Control
## 安检墙视图层管理（新建/更新/移除/布局）。
var _wall_views = null
## 墙格查询：由 main 注入 state.board.wall_at（客机/本地均公开状态）；未注入时回退视图表。
var _wall_resolver: Callable = Callable()
## 法天象地层：整块法相令牌（z 879）+ 绿格/攻击高亮；当前形态单位 id（空串表示无）。
var _fatian_layer: Control
var _fatian_highlight: Control
var _fatian_active_id := ""
## 左键按 footprint 命中单位：由 main 注入 cell -> BattleUnit 解析器（公开 state.board.unit_at）。
## 未注入时回退到视图 unit_cells 单格表（不影响旧调用/单测）。
var _unit_resolver: Callable = Callable()
var _fx_layer: Control
var _tiles: Array = []
var _coordinates = null
var _selected_index := -1

## 单位视图层；阵亡/动画锁定字典与战斗表现共享。
var _units = null
## 布局与样式应用。
var _board_layout = null
## 目标高亮、格子查询与点击/悬停交互。
var _interaction = null
## 地面宝器视图同步/布局。
var _ground_treasures = null
## 地面宝器格查询：由 main 注入 state.board.ground_treasure_at（公开状态）；未注入按立绘视图回退。
var _ground_treasure_resolver: Callable = Callable()
## 阵亡动画期间保留视图：unit_id -> true，动画结束后才真正移除。
var _dying_units: Dictionary = {}
## 七十二变到期动画期间保留变身视图：unit_id -> transform_ended 事件；
## 动画播完前同步不覆盖外观/HP，也不移除已死亡的原身。
var _transform_reverts: Dictionary = {}
## 正在播放前冲/受击动画的单位：期间布局同步不要强行把 position 拉回格子。
var _animated_units: Dictionary = {}
## 数值表现锁定：命中表现播完前，状态同步不要覆盖 HP/ATK，也不要移除视图。
## unit_id -> 持有计数（同一单位可被多段表现同时持有）。
var _held_units: Dictionary = {}
## 救命毫毛救回：本批次致命拦截的单位在命中帧不出伤害数字/不红闪/不写 HP=0。
## 纯表现标记，由公开救回事件登记；落席表现结束后清除。
var _haomao_suppressed: Dictionary = {}
## 定身状态对账：unit_id -> 剩余完整回合数；用于识别到期/移除并只播一次解除表现。
var _immobilized_prev: Dictionary = {}
var _move_targets: Dictionary = {}
## 纯表现：当前移动落点归属单位 id（空串 = 无归属，如筋斗云/测试直设）。
## 法天象地特殊落点样式只在「归属单位 = 当前形态单位」时叠加，普通棋子不误叠。
var _move_target_owner_id: String = ""
var _place_targets: Dictionary = {}
var _skill_targets: Dictionary = {}
var _attack_range_cells: Dictionary = {}
## 纯表现：当前攻击瞄准范围归属单位 id；红色特殊攻击格同样按 owner 门控。
var _attack_range_owner_id: String = ""
var _popups = null
var _combat_fx = null

## 只读委托给单位视图层（测试/外部检查用）。
var _unit_views: Dictionary:
	get:
		return _units.unit_views if _units != null else {}
var _hero_views: Dictionary:
	get:
		return _units.hero_views if _units != null else {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_frame = ColorRect.new()
	_frame.name = "InkStoneFrame"
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var frame_material := ShaderMaterial.new()
	frame_material.shader = FRAME_SHADER
	frame_material.set_shader_parameter("inner_pad", BoardStyle.FRAME_RATIO)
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

	_ground_fx_layer = Control.new()
	_ground_fx_layer.name = "GroundEffects"
	_ground_fx_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ground_fx_layer.z_index = 870
	_ground_fx_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_ground_fx_layer)

	_ground_treasure_layer = Control.new()
	_ground_treasure_layer.name = "GroundTreasures"
	_ground_treasure_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ground_treasure_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_ground_treasure_layer)

	_wall_layer = Control.new()
	_wall_layer.name = "Walls"
	_wall_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wall_layer.z_index = WALL_ART.Z_LAYER
	_wall_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_wall_layer)

	# 法天象地层：整块法相令牌（z 879，低于棋子 880、高于地面物 875）与其绿格/攻击高亮。
	_fatian_layer = Control.new()
	_fatian_layer.name = "FatianLayer"
	_fatian_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fatian_layer.z_index = 879
	_fatian_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_fatian_layer)
	_fatian_highlight = FATIAN_HIGHLIGHT_SCRIPT.new()
	_fatian_highlight.name = "FatianHighlight"
	_fatian_highlight.setup(self)
	# decisions/0040：绿格描边提到整块法相大图（Z_FORM=0）之上、中心徽记层（Z_BADGES=2）之下。
	_fatian_highlight.z_index = FatianArtScript.Z_HIGHLIGHT
	_fatian_layer.add_child(_fatian_highlight)

	_fx_layer = Control.new()
	_fx_layer.name = "TileEffects"
	_fx_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx_layer.z_index = 1000
	_fx_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_fx_layer)

	_coordinates = BoardCoordinates.new()
	_coordinates.setup()
	_popups = BoardPopups.new()
	_combat_fx = BoardCombatFx.new()
	_combat_fx.setup(self)

	_units = UNIT_LAYER_SCRIPT.new()
	_units.setup(self)
	_board_layout = LAYOUT_SCRIPT.new()
	_board_layout.setup(self)
	_interaction = INTERACTION_SCRIPT.new()
	_interaction.setup(self)
	_ground_treasures = GROUND_TREASURES_SCRIPT.new()
	_ground_treasures.setup(self)
	_wall_views = WALL_LAYER_SCRIPT.new()
	_wall_views.setup(self)

	_board_layout.build_tiles()
	_units.build_heroes()
	_coordinates.build(_coord_layer)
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
		clear_attack_range_cells()


func is_locked() -> bool:
	return _locked


## 设置当前视角的己方：视角另一侧的单位与安检墙统一用红色边框区分。
## 只影响显示，不改坐标、归属或规则状态。
func set_view_side(side: String) -> void:
	_units.set_view_side(side)
	if _wall_views != null:
		_wall_views.set_view_side(side)


## 高亮当前回合可行动的单位；传空数组则全部取消。
## highlight_ids 额外点亮「还有免费技能」的绿框（只显示、不接收点击）。
func set_actionable_units(unit_ids: Array, highlight_ids: Array = []) -> void:
	_units.set_actionable_units(unit_ids, highlight_ids)


## 宝箱强制选择期间：只保留 hover 放大，不点亮可行动边框、不接收点击。
func set_hoverable_units(unit_ids: Array) -> void:
	_units.set_hoverable_units(unit_ids)


## 兼容旧调用：英雄单位 id 固定为 <side>_hero。
func set_actionable_heroes(unit_ids: Array) -> void:
	_units.set_actionable_heroes(unit_ids)


## 设置双方英雄左上角展示星级；只改变显示，不影响规则。
func set_hero_stars(stars_by_side: Dictionary) -> void:
	_units.set_hero_stars(stars_by_side)


## 显示一组可移动目标格（逻辑坐标）；绿色覆盖只做显示。
## owner_id 为发起该次移动选择的单位（纯表现门控用，不改规则/坐标）；缺省空串表示无归属。
func set_move_targets(cells: Array, owner_id := "") -> void:
	_move_target_owner_id = owner_id
	_interaction.set_move_targets(cells)
	refresh_fatian_highlight()


func clear_move_targets() -> void:
	_move_target_owner_id = ""
	_interaction.clear_move_targets()
	refresh_fatian_highlight()


func has_move_targets() -> bool:
	return _interaction.has_move_targets()


func set_place_targets(cells: Array) -> void:
	_interaction.set_place_targets(cells)


func clear_place_targets() -> void:
	_interaction.clear_place_targets()


## 攻击瞄准范围：给射程内的格子铺一层淡红底色（只做显示，位于棋子下层）。
## owner_id 为攻击者（纯表现门控用），缺省空串表示无归属。
func set_attack_range_cells(cells: Array, owner_id := "") -> void:
	_attack_range_owner_id = owner_id
	_interaction.set_attack_range_cells(cells)
	refresh_fatian_highlight()


func clear_attack_range_cells() -> void:
	_attack_range_owner_id = ""
	_interaction.clear_attack_range_cells()
	refresh_fatian_highlight()


func has_attack_range_cells() -> bool:
	return _interaction.has_attack_range_cells()


func set_skill_targets(cells: Array, show_tile := true) -> void:
	_interaction.set_skill_targets(cells, show_tile)


func clear_skill_targets() -> void:
	_interaction.clear_skill_targets()


func has_skill_targets() -> bool:
	return _interaction.has_skill_targets()


## 嘲讽拦截提示：短暂闪烁射程内生效中的嘲讽棋子格。
func flash_taunt_cells(cells: Array) -> void:
	_interaction.flash_taunt_cells(cells)


## 全局坐标 → 棋盘逻辑格；不在任何格子上返回 (-1, -1)。
func cell_at_global(global_pos: Vector2) -> Vector2i:
	return _interaction.cell_at_global(global_pos)


## 逻辑格 → 该格瓷砖的全局矩形（拖拽目标框/调试用）。
func cell_global_rect(cell: Vector2i) -> Rect2:
	return _interaction.cell_global_rect(cell)


## 多格单位占格（法天象地 3×3 等）的全局包围盒；介绍框 / 技能栏 / 宝器栏锚点共用。
## 纯视图坐标映射：遍历 cell_global_rect 求并集，跳过空矩形；空数组返回空 Rect2。
func footprint_global_rect(cells: Array) -> Rect2:
	var box := Rect2()
	var has_cell := false
	for c in cells:
		if not (c is Vector2i):
			continue
		var r := cell_global_rect(c)
		if r.size.x <= 0.0 or r.size.y <= 0.0:
			continue
		if not has_cell:
			box = r
			has_cell = true
		else:
			box = box.merge(r)
	return box


## 格子中心的全局坐标（箭头准星、攻击方向共用）。
func cell_global_center(cell: Vector2i) -> Vector2:
	return _interaction.cell_global_center(cell)


## 逻辑格 → 该格瓷砖在棋盘本地坐标系的矩形（法相跨格拼接/高亮用，翻转后位置自动正确）。
func cell_local_rect(cell: Vector2i) -> Rect2:
	var index: int = _cell_index(cell)
	if index < 0 or index >= _tiles.size():
		return Rect2()
	var tile = _tiles[index]
	return Rect2(tile.position, tile.size)


## 注入 cell -> 单位解析器（由 main 绑定 state.board.unit_at + find_unit，仅供显示/命中）。
func set_unit_resolver(resolver: Callable) -> void:
	_unit_resolver = resolver


## 逻辑格上的单位（走 footprint：法天象地 9 格都返回同一单位）；未注入解析器返回 null。
func unit_for_cell(cell: Vector2i):
	if _unit_resolver.is_valid():
		return _unit_resolver.call(cell)
	return null


## 逻辑格上的单位 id（优先 footprint 解析，回退视图单格表；实现在 interaction 里）。
func unit_id_for_cell(cell: Vector2i) -> String:
	return _interaction.unit_id_at_cell(cell) if _interaction != null else ""


## 释放法天象地当回合尝试移动：只提示已行动，不改规则、不消耗任何资源。
func maybe_notify_fatian_blocked(unit_id: String, cell: Vector2i) -> void:
	var unit = unit_for_cell(cell)
	if unit == null or str(unit.battle_unit_id) != unit_id:
		return
	if not FatianDataScript.is_active(unit) or not bool(unit.get("has_acted_this_turn")):
		return
	fatian_press_blocked.emit(unit_id)


## 法天象地高亮层：当前形态单位 id（空串 = 无形态，不画绿格/攻击格）。
func set_fatian_active_id(unit_id: String) -> void:
	if _fatian_active_id == unit_id:
		return
	_fatian_active_id = unit_id
	if is_instance_valid(_fatian_highlight):
		_fatian_highlight.refresh()


## 转发绿格/攻击格变化给法天象地高亮层（半透明金描边 / 红色细框准星）。
func refresh_fatian_highlight() -> void:
	if is_instance_valid(_fatian_highlight):
		_fatian_highlight.refresh()


func unit_global_center(unit_id: String) -> Vector2:
	return _units.unit_global_center(unit_id)


## 单位圆形边缘半径（显示坐标）；箭头从朝向目标的边缘出发。
func unit_edge_radius(unit_id: String) -> float:
	return _units.unit_edge_radius(unit_id)


## 朝向 direction_global 的单位边缘点（全局坐标）。
func unit_edge_point(unit_id: String, direction_global: Vector2) -> Vector2:
	return _units.unit_edge_point(unit_id, direction_global)


func unit_view(unit_id: String):
	return _units.unit_view(unit_id)


## 移除单位视图（死亡动画结束后由 board_combat_fx 调用）。
func remove_unit_view(unit_id: String) -> void:
	_units.remove_unit_view(unit_id)


## 攻击/受击动画期间锁住单位坐标，避免快照同步把前冲位置立刻拉回格子。
func begin_unit_animation(unit_id: String) -> void:
	_units.begin_unit_animation(unit_id)


func end_unit_animation(unit_id: String) -> void:
	_units.end_unit_animation(unit_id)


## 数值表现锁定：命中表现播完前，状态同步不覆盖该单位的 HP/ATK 与移除。
func hold_unit(unit_id: String) -> void:
	_units.hold_unit(unit_id)


func release_unit(unit_id: String) -> void:
	_units.release_unit(unit_id)


func clear_unit_holds() -> void:
	_units.clear_unit_holds()


## 救命毫毛：登记/查询「命中帧抑制伤害数字与红闪」的单位（纯表现，不改规则）。
func mark_haomao_suppressed(unit_id: String) -> void:
	if unit_id != "":
		_haomao_suppressed[unit_id] = true


func is_haomao_suppressed(unit_id: String) -> bool:
	return bool(_haomao_suppressed.has(unit_id))


## 落席/重赛时清除抑制标记，后续攻击恢复正常命中表现。
func clear_haomao_suppressed(unit_id := "") -> void:
	if unit_id == "":
		_haomao_suppressed.clear()
	else:
		_haomao_suppressed.erase(unit_id)


## 命中帧直接更新单位生命徽记；权威数值由表现事件携带。
func apply_unit_hp(unit_id: String, value: int) -> void:
	_units.apply_unit_hp(unit_id, value)


## 七十二变到期：登记待播的变回动画，并在动画结束前锁住该单位视图。
func mark_transform_revert(event: Dictionary) -> void:
	var unit_id := str(event.get("unit_id", ""))
	if unit_id == "":
		return
	_transform_reverts[unit_id] = event.duplicate(true)


func has_transform_revert(unit_id: String) -> bool:
	return _transform_reverts.has(unit_id)


## 变回动画时长估算（供战斗表现队列与结算延迟使用）。
func transform_revert_duration(event: Dictionary) -> float:
	return _combat_fx.transform_revert_duration(event)


## 播放变回原身（以及死亡时后续阵亡）动画；返回总时长。
func play_transform_revert(unit_id: String) -> float:
	return _combat_fx.play_transform_revert(unit_id)


func clear_transform_revert(unit_id: String) -> void:
	_transform_reverts.erase(unit_id)
	_combat_fx.forget_transform_revert_tween(unit_id)


func clear_transform_reverts() -> void:
	_combat_fx.cancel_transform_reverts()
	_transform_reverts.clear()


## 取消英雄视图的按下缩放；攻击手势接管长按后调用。
func cancel_unit_press(unit_id: String) -> void:
	_units.cancel_unit_press(unit_id)


# ---------------------------------------------------------------------------
# 战斗表现（实现见 board_combat_fx.gd）
# ---------------------------------------------------------------------------

## 播放一次攻击动画；返回表现总时长（含阵亡动画）。
func play_attack(
	attacker_id: String,
	target_id: String,
	damage: int,
	ranged: bool,
	target_hp := -1,
	bonus_damage := 0,
	true_damage := false,
	attack_fx := "",
	shield_immune: Array = []
) -> float:
	return _combat_fx.play_attack(
		attacker_id, target_id, damage, ranged, target_hp, bonus_damage,
		true_damage, attack_fx, shield_immune
	)


## 金刚不坏受击表现：亮字延迟查询 / 统一落点 / 总时长，全部转发给 combat_fx。
func jingang_flash_delay() -> float:
	return _combat_fx.JINGANG_FLASH_DELAY


func jingang_hit_delayed(target_id: String, damage: int, shield_immune: Array = []) -> bool:
	return _combat_fx.jingang_hit_delayed(target_id, damage, shield_immune)


func run_jingang_impact(
	target_id: String, damage: int, shield_immune: Array, settle: Callable
) -> void:
	_combat_fx.run_jingang_impact(target_id, damage, shield_immune, settle)


func play_jingang_flash(unit_id: String) -> void:
	var view = unit_view(unit_id)
	if is_instance_valid(view) and view.has_method("play_jingang_flash"):
		view.play_jingang_flash()


## 命中帧：给罩内被免疫伤害的单位播淡金涟漪（不飘 -0、不播红闪/横向轻震）。
func pulse_shield_immune(unit_id: String) -> void:
	if unit_id != "":
		shield_immune_pulse.emit(unit_id)


## 火眼金睛表现：眼睛金光 + 金色视线 + 目标金环；返回时长。
func play_huoyan(caster_id: String, target_id: String, revealed: bool) -> float:
	return _combat_fx.play_huoyan(caster_id, target_id, revealed)


## 定身术施放表现：结印 + 墨绳飞行 + 命中缠绕；返回时长。
func play_immobilize(
	caster_id: String, target_id: String, target_cell := Vector2i(-1, -1)
) -> float:
	return _combat_fx.play_immobilize(caster_id, target_id, target_cell)


## 定身到期表现：墨屑淡出；返回时长。
func play_immobilize_end(unit_id: String, cell := Vector2i(-1, -1)) -> float:
	return _combat_fx.play_immobilize_end(unit_id, cell)


## 救命毫毛救回表现：致命拦截 → 金毛单弧腾移 → 落席回血；返回总时长。
## bench_center_global 为备战席目标格中心的屏幕坐标（由主场景提供，棋盘不读备战席）。
func play_haomao_rescue(
	unit_id: String,
	from_cell: Vector2i,
	full_hp: int,
	bench_center_global: Vector2
) -> float:
	return _combat_fx.play_haomao_rescue(unit_id, from_cell, full_hp, bench_center_global)


## 播放一次技能表现（ink_slash / jade_chime）；返回表现时长。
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
	return _combat_fx.play_skill(
		caster_id, target_id, damage, target_cell,
		visual_id, honorable, bonus_after, bonus_delta, target_hp
	)


## 受击强度：伤害占目标最大生命的比例；lethal 时至少进入最高档。
func hit_intensity(unit_id: String, damage: int, lethal := false) -> float:
	return _combat_fx.hit_intensity(unit_id, damage, lethal)


## 受击表现：红闪 + 短促抖动；阵亡视图等表现播完再释放。
func play_unit_hit(unit_id: String, damage := 0, lethal := false) -> void:
	_combat_fx.play_unit_hit(unit_id, damage, lethal)


## 目标若是英雄且即将死亡，先锁住视图；真正的死亡动画在命中时播放。
func mark_hero_dying(unit_id: String) -> bool:
	return _combat_fx.mark_hero_dying(unit_id)


func hero_death_duration() -> float:
	return _combat_fx.hero_death_duration()


## 命中时播放英雄阵亡动画，并在 duration 后移除视图。
func play_hero_death(
	unit_id: String,
	global_pos: Vector2,
	target_hp: int,
	base_size: float
) -> float:
	return _combat_fx.play_hero_death(unit_id, global_pos, target_hp, base_size)


func is_unit_dying(unit_id: String) -> bool:
	return _combat_fx.is_unit_dying(unit_id)


func add_fx(node: Node) -> void:
	if is_instance_valid(_fx_layer) and is_instance_valid(node):
		_fx_layer.add_child(node)


## 贴地特效（影子/冲击环/尘土）：位于棋子视图之下、地块之上。
func add_ground_fx(node: Node) -> void:
	if is_instance_valid(_ground_fx_layer) and is_instance_valid(node):
		_ground_fx_layer.add_child(node)


## 重赛/返回大厅：取消仍在播放的攻击特效并恢复被它带动的棋子视图。
func clear_attack_fx() -> void:
	_haomao_suppressed.clear()
	for unit_id in _unit_views:
		var view = _unit_views[unit_id]
		if is_instance_valid(view) and view.has_method("reset_jingang_flash"):
			view.reset_jingang_flash()
	for layer in [_fx_layer, _ground_fx_layer]:
		if not is_instance_valid(layer):
			continue
		for child in layer.get_children():
			if child.has_method("cancel_play"):
				child.cancel_play()


func hero_cell(side: String) -> Vector2i:
	return _units.hero_cell(side)


func unit_cell(unit_id: String) -> Vector2i:
	return _units.unit_cell(unit_id)


## 把单位视图移动到新格子；逻辑坐标不变，仅更新显示。
func move_unit(unit_id: String, cell: Vector2i, animated := true) -> void:
	_units.move_unit(unit_id, cell, animated)


func move_hero(side: String, cell: Vector2i, animated := true) -> void:
	_units.move_hero(side, cell, animated)


## 猴哥筋斗云：沿轻微弧线腾云移动，并留下云雾轨迹；返回动画时长。
func play_cloud_move(
	unit_id: String,
	from_cell: Vector2i,
	to_cell: Vector2i,
	duration := 0.46,
	learned_text := "",
	extra_learned_text := ""
) -> float:
	return _units.play_cloud_move(
		unit_id, from_cell, to_cell, duration, learned_text, extra_learned_text
	)


func spawn_enhancement_learned_at(
	unit_id: String, text: String, extra_text := ""
) -> void:
	_popups.spawn_enhancement_learned_at(self, unit_id, text, extra_text)


## 用权威状态（或快照）覆盖棋盘上所有单位视图的坐标。
func sync_unit_cells(cells: Dictionary) -> void:
	_units.sync_unit_cells(cells)


func sync_hero_cells(cells: Dictionary) -> void:
	_units.sync_hero_cells(cells)


## 用权威状态覆盖棋盘上所有单位视图：新单位补视图，消失的单位移除。
func sync_units(units: Array, star_scaling: Dictionary = {}) -> void:
	_units.sync_units(units, star_scaling)
	_sync_immobilized(units)
	sync_frozen_units(units)


## 从公开 immobilized_turns 同步黄框；到期/移除时触发一次 0.25s 墨屑淡出。
## 只读公开状态，不执行规则；不修改坐标，180° 翻转只影响显示格位。
func _sync_immobilized(units: Array) -> void:
	var now: Dictionary = {}
	for unit in units:
		if unit == null:
			continue
		var unit_id := str(unit.battle_unit_id)
		if unit_id == "" or _dying_units.has(unit_id) or _transform_reverts.has(unit_id):
			continue
		var turns: int = ImmobilizeRulesScript.immobilized_turns(unit)
		if turns <= 0:
			continue
		now[unit_id] = turns
		var view = unit_view(unit_id)
		if is_instance_valid(view) and view.has_method("set_immobilized"):
			view.set_immobilized(true)
	for unit_id in _immobilized_prev.keys():
		if now.has(unit_id):
			continue
		var view = unit_view(unit_id)
		var cell := unit_cell(unit_id)
		if is_instance_valid(view) and view.has_method("play_immobilize_clear"):
			view.play_immobilize_clear()
		if cell != Vector2i(-1, -1):
			immobilize_state_ended.emit(unit_id, cell)
	_immobilized_prev = now


## 重赛/返回大厅：静默清空黄框与状态对账，不播解除动画。
func clear_immobilize_state() -> void:
	_immobilized_prev.clear()
	for unit_id in _unit_views.keys():
		var view = _unit_views[unit_id]
		if is_instance_valid(view) and view.has_method("reset_immobilize"):
			view.reset_immobilize()


## 从公开 units[].frozen_turns 同步通用冻结冰蓝霜框与小「冻」印（Q13 B）；
## 只读公开状态，英雄与普通棋子同一套；到期 / 三合 / 出售 / 死亡 / 救回后自动清除。
func sync_frozen_units(units) -> void:
	for unit in units:
		if unit == null:
			continue
		var unit_id := str(unit.battle_unit_id)
		var turns: int = maxi(0, FreezeRulesScript.frozen_turns(unit))
		var view = unit_view(unit_id)
		if is_instance_valid(view) and view.has_method("set_frozen"):
			view.set_frozen(turns > 0, turns)


## 重赛 / 返回大厅：静默清空全部冻结霜框。
func clear_freeze_state() -> void:
	for unit_id in _unit_views.keys():
		var view = _unit_views[unit_id]
		if is_instance_valid(view) and view.has_method("set_frozen"):
			view.set_frozen(false, 0)
	for side in _hero_views.keys():
		var hero_view = _hero_views[side]
		if is_instance_valid(hero_view) and hero_view.has_method("set_frozen"):
			hero_view.set_frozen(false, 0)


## 同步地面宝器（定海神针亡语）立绘：entries 为 Vector2i -> {treasure_id, enhancements}。
func sync_ground_treasures(entries: Dictionary) -> void:
	if _ground_treasures != null:
		_ground_treasures.sync(entries)


## 某格地面宝器视图（测试/调试用）。
func ground_treasure_view(cell: Vector2i):
	if _ground_treasures == null:
		return null
	return _ground_treasures.view_at(cell)


## 地面宝器格查询：注入 state.board.ground_treasure_at（公开状态）；未注入时按已有立绘视图回退。
func set_ground_treasure_resolver(resolver: Callable) -> void:
	_ground_treasure_resolver = resolver


func ground_treasure_at(cell: Vector2i) -> Dictionary:
	if _ground_treasure_resolver.is_valid():
		var raw = _ground_treasure_resolver.call(cell)
		return raw if typeof(raw) == TYPE_DICTIONARY else {}
	if _ground_treasures != null:
		var view = _ground_treasures.view_at(cell)
		if is_instance_valid(view) and str(view.treasure_id) != "":
			return {
				"treasure_id": str(view.treasure_id),
				"enhancements": view.enhancements.duplicate(),
			}
	return {}


# ---------------------------------------------------------------------------
# 安检墙视图层（实现见 wall_layer.gd / wall_view.gd；只做显示与悬停识别）
# ---------------------------------------------------------------------------

## 墙格查询：注入 state.board.wall_at（公开状态）；未注入时按已有墙视图回退。
func set_wall_resolver(resolver: Callable) -> void:
	_wall_resolver = resolver


func wall_id_for_cell(cell: Vector2i) -> String:
	if _wall_resolver.is_valid():
		return str(_wall_resolver.call(cell))
	if _wall_views != null:
		var view = _wall_views.view_at(cell)
		if is_instance_valid(view):
			return str(view.wall_id)
	return ""


func wall_manager():
	return _wall_views


func wall_view(wall_id: String):
	if _wall_views == null:
		return null
	return _wall_views.view(wall_id)


func wall_view_at(cell: Vector2i):
	if _wall_views == null:
		return null
	return _wall_views.view_at(cell)


func wall_view_count() -> int:
	return _wall_views.view_count() if _wall_views != null else 0


## 以状态墙条目对账墙视图（skip_hp_ids/keep_ids 供事件回放保留命中帧血量与销毁动画）。
func sync_walls(
	entries: Array, skip_hp_ids: Dictionary = {}, keep_ids: Dictionary = {}
) -> void:
	if _wall_views != null:
		_wall_views.sync_entries(entries, skip_hp_ids, keep_ids)


func clear_wall_views() -> void:
	if _wall_views != null:
		_wall_views.clear()


## 重赛时清空增益检测缓存，避免复用的单位 id 误飘字。
func clear_stat_gain_cache() -> void:
	_units.clear_stat_gain_cache()


static func stat_gain_delta(prev: Dictionary, now: Dictionary) -> Dictionary:
	var result := {}
	for key in ["hp", "atk"]:
		var before := int(prev.get(key, now.get(key, 0)))
		var after := int(now.get(key, before))
		result[key] = maxi(0, after - before)
	return result


## 飘字文本：+攻击/+生命；实现在 board_popups.gd。
static func stat_gain_text(atk_gain: int, hp_gain: int) -> String:
	return BoardPopups.stat_gain_text(atk_gain, hp_gain)


## 在指定全局位置飘出伤害数字；实现在 board_popups.gd。
func spawn_damage_number_at(
	global_pos: Vector2,
	amount: int,
	base_size := 72.0,
	intensity := 1.0,
	color := Color("#ff6a55"),
	outline := Color(0.16, 0.02, 0.01, 0.95)
) -> void:
	_popups.spawn_damage_number_at(
		self, global_pos, amount, base_size, intensity, color, outline
	)


## 永久增益飘字；实现在 board_popups.gd。
func spawn_stat_gain_at(
	unit_id: String,
	atk_gain: int,
	hp_gain: int,
	base_size := 72.0
) -> void:
	_popups.spawn_stat_gain_at(self, unit_id, atk_gain, hp_gain, base_size)


func _on_piece_press_started(unit_id: String) -> void:
	_interaction.on_piece_press_started(unit_id)


func _on_unit_view_pressed(unit_id: String) -> void:
	_interaction.on_unit_view_pressed(unit_id)


func _on_tile_hovered(cell: Vector2i) -> void:
	_interaction.on_tile_hovered(cell)


func _on_tile_unhovered(cell: Vector2i) -> void:
	_interaction.on_tile_unhovered(cell)


func _apply_style() -> void:
	_board_layout.apply_style(
		style == Style.FRAMED,
		style == Style.DUNHUANG,
		style == Style.LOTUS,
		style == Style.SPLASH,
		style == Style.SPLASH_CLEAN
	)


func _cell_index(cell: Vector2i) -> int:
	return _units.cell_index(cell)


func _layout() -> void:
	_board_layout.layout(
		style == Style.SPLASH_CLEAN,
		style == Style.FRAMED or style == Style.DUNHUANG \
			or style == Style.SPLASH or style == Style.SPLASH_CLEAN
	)
	# 翻转/缩放/换样式后按逻辑格重算墙块位置；只换位置/尺寸，不旋转墙图与数字。
	if _wall_views != null:
		_wall_views.layout_views()


## 移动选择中，点击棋盘以外的空白区域也取消选择。
## 棋盘格/棋子/按钮会先消费点击，因此这里只处理未被消费的左键按下。
func _unhandled_input(event: InputEvent) -> void:
	_interaction.on_unhandled_input(event)


func _on_hero_press_started(side: String) -> void:
	_interaction.on_hero_press_started(side)


func _on_hero_pressed(side: String) -> void:
	_interaction.on_hero_pressed(side)


func _on_tile_press_started(index: int) -> void:
	_interaction.on_tile_press_started(index)


func _on_tile_clicked(index: int) -> void:
	_interaction.on_tile_clicked(index)


func selected_index() -> int:
	return _interaction.selected_index()


func _draw() -> void:
	ART_SCRIPT.draw(self, style == Style.BARE)
