extends RefCounted

## 棋盘的单位视图层：英雄/棋子视图的生成、同步、移动与清理。
## 由 board.gd 持有；格子布局读它的 _tiles/_orientation，
## 阵亡/动画锁定字典仍与 board_combat_fx.gd 共享在 Board 上。

const HERO_PIECE_SCRIPT := preload("res://scripts/board/hero_piece_view.gd")
const PIECE_VIEW_SCRIPT := preload("res://scripts/art/piece_view.gd")
const STAR_RULES_SCRIPT := preload("res://core/rules/star_rules.gd")
const KEYWORD_RULES_SCRIPT := preload("res://core/rules/keyword_rules.gd")
const CLOUD_MOVE_FX_SCRIPT := preload("res://scripts/board/cloud_move_fx.gd")
const STATUS_SEAL_VIEW := preload("res://scripts/art/status_seal_view.gd")
const FATIAN_DATA := preload("res://core/rules/fatian_rules_data.gd")
const SHENWAI_ART := preload("res://scripts/art/shenwai_art.gd")

var _b = null

var hero_views: Dictionary = {}
var hero_cells: Dictionary = {}
## 英雄左上角展示星级（暂定等于己方商店等级）；只做显示，不参与规则。
var hero_stars: Dictionary = {"player": 1, "enemy": 1}
var unit_views: Dictionary = {}
var unit_cells: Dictionary = {}
## unit_id -> "player"/"enemy"；用于按当前视角区分敌我边框。
var unit_sides: Dictionary = {}
## 当前视角的己方（单机/热座固定 player，联机固定 local_side）。
var view_side := "player"
var unit_tweens: Dictionary = {}
## 上一帧同步时的单位属性 {unit_id: {hp: max_hp, atk}}，用于检测永久增益并播飘字。
var last_unit_stats: Dictionary = {}
## 身外化身分身 unit_id 集合：只做显示/输入门禁，不参与规则。分身永不接收点击、永不亮绿框，
## 但保留 hover 以便介绍框悬停（规格 §9「不可操控 UI」）。
var shenwai_clone_ids: Dictionary = {}


## board 是 board.gd 实例；布局与节点都借用它。
func setup(board) -> void:
	_b = board


## 设置当前视角的己方：视角另一侧的单位统一用红色边框区分。
## 只影响显示，不改坐标、归属或规则状态。
func set_view_side(side: String) -> void:
	var normalized := side if side == "player" or side == "enemy" else "player"
	if view_side == normalized:
		return
	view_side = normalized
	refresh_unit_borders()


## 高亮当前回合可行动的单位；传空数组则全部取消。
## highlight_ids 额外点亮「还有免费技能」的绿框（只显示、不接收点击）；
## 不传时与 unit_ids 相同。只做显示，不改变坐标或规则状态。
func set_actionable_units(unit_ids: Array, highlight_ids: Array = []) -> void:
	var highlighted: Array = highlight_ids if not highlight_ids.is_empty() else unit_ids
	for unit_id in unit_views:
		var view = unit_views[unit_id]
		if not is_instance_valid(view) or not view.has_method("set_active"):
			continue
		var reverting: bool = _b._transform_reverts.has(unit_id)
		# 分身 / 冻结单位不可操控：即使导演误把它列入可行动集合，也不亮绿框、不接收左键（Q13 B）。
		var clone: bool = shenwai_clone_ids.has(unit_id)
		var frozen: bool = view.get("frozen") == true
		var blocked: bool = reverting or clone or frozen
		view.set_active(false if blocked else unit_ids.has(unit_id))
		if view.has_method("set_highlighted"):
			view.set_highlighted(false if blocked else highlighted.has(unit_id))


## 宝箱强制选择期间：只保留 hover 放大，不点亮可行动边框、不接收点击。
func set_hoverable_units(unit_ids: Array) -> void:
	for unit_id in unit_views:
		var view = unit_views[unit_id]
		if not is_instance_valid(view) or not view.has_method("set_hoverable"):
			continue
		# 分身保留 hover（介绍框可悬停），但 active=false 使左键点击仍被 piece_input 拒绝。
		view.set_hoverable(shenwai_clone_ids.has(unit_id) or unit_ids.has(unit_id))


func refresh_unit_borders() -> void:
	for unit_id in unit_views:
		var view = unit_views[unit_id]
		if not is_instance_valid(view) or not view.has_method("set_enemy"):
			continue
		var unit_side := str(unit_sides.get(unit_id, ""))
		view.set_enemy(unit_side != "" and unit_side != view_side)


## 兼容旧调用：英雄单位 id 固定为 <side>_hero。
func set_actionable_heroes(unit_ids: Array) -> void:
	set_actionable_units(unit_ids)


## 设置双方英雄左上角展示星级；星数暂定等于各自商店等级。
## 只改变显示，不写回单位数据，也不影响任何规则。
func set_hero_stars(stars_by_side: Dictionary) -> void:
	for side in ["player", "enemy"]:
		if stars_by_side.has(side):
			hero_stars[side] = maxi(0, int(stars_by_side[side]))
	for side in hero_views:
		var view = hero_views.get(side, null)
		if is_instance_valid(view) and view.has_method("set_stars"):
			view.set_stars(int(hero_stars.get(side, 1)))


## 单位视图中心的全局坐标（红色箭头起点）。
func unit_global_center(unit_id: String) -> Vector2:
	var view = unit_views.get(unit_id, null)
	if not is_instance_valid(view):
		return Vector2.ZERO
	return view.get_global_transform() * (view.size * 0.5)


## 单位圆形边缘半径（显示坐标）；箭头从朝向目标的边缘出发。
func unit_edge_radius(unit_id: String) -> float:
	var view = unit_views.get(unit_id, null)
	if not is_instance_valid(view):
		return 0.0
	var radius := minf(view.size.x, view.size.y) * 0.36
	if view.has_method("edge_radius"):
		radius = float(view.edge_radius())
	return radius * view.get_global_transform().get_scale().x


## 朝向 direction_global 的单位边缘点（全局坐标）。
func unit_edge_point(unit_id: String, direction_global: Vector2) -> Vector2:
	var view = unit_views.get(unit_id, null)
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
	return unit_views.get(unit_id, null)


## 攻击/受击动画期间锁住单位坐标，避免快照同步把前冲位置立刻拉回格子。
func begin_unit_animation(unit_id: String) -> void:
	_b._animated_units[unit_id] = true


func end_unit_animation(unit_id: String) -> void:
	_b._animated_units.erase(unit_id)
	var view = unit_views.get(unit_id, null)
	if is_instance_valid(view):
		layout_unit_view(unit_id, view)


## 数值表现锁定（带持有计数）：命中表现播完前，同步不覆盖 HP/ATK，也不移除视图。
func hold_unit(unit_id: String) -> void:
	if unit_id == "":
		return
	_b._held_units[unit_id] = int(_b._held_units.get(unit_id, 0)) + 1


func release_unit(unit_id: String) -> void:
	if unit_id == "" or not _b._held_units.has(unit_id):
		return
	var count := int(_b._held_units[unit_id]) - 1
	if count <= 0:
		_b._held_units.erase(unit_id)
	else:
		_b._held_units[unit_id] = count


func clear_unit_holds() -> void:
	_b._held_units.clear()


## 命中帧直接更新生命徽记；最大生命沿用视图当前值（伤害事件不改最大生命）。
func apply_unit_hp(unit_id: String, value: int) -> void:
	var view = unit_views.get(unit_id, null)
	if not is_instance_valid(view) or not view.has_method("set_hp"):
		return
	view.set_hp(maxi(0, value), int(view.get("max_hp")))


## 取消英雄视图的按下缩放；攻击手势接管长按后调用。
func cancel_unit_press(unit_id: String) -> void:
	var view = unit_views.get(unit_id, null)
	if is_instance_valid(view) and view.has_method("cancel_press"):
		view.cancel_press()


func hero_cell(side: String) -> Vector2i:
	return hero_cells.get(side, Vector2i(-1, -1))


func unit_cell(unit_id: String) -> Vector2i:
	return unit_cells.get(unit_id, Vector2i(-1, -1))


## 把单位视图移动到新格子；逻辑坐标不变，仅更新显示。
func move_unit(unit_id: String, cell: Vector2i, animated := true) -> void:
	if not unit_views.has(unit_id):
		return
	_b._animated_units.erase(unit_id)
	unit_cells[unit_id] = cell
	var hero_side := hero_side_for_unit(unit_id)
	if hero_side != "":
		hero_cells[hero_side] = cell
	_b.clear_move_targets()

	var view = unit_views[unit_id]
	if not is_instance_valid(view):
		return
	var rect := unit_rect(cell, view)
	if rect.size == Vector2.ZERO:
		return
	kill_unit_tween(unit_id)
	view.size = rect.size
	view.pivot_offset = rect.size * 0.5
	if not animated:
		view.position = rect.position
		return
	var tween: Tween = _b.create_tween()
	tween.tween_property(view, "position", rect.position, 0.20) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	unit_tweens[unit_id] = tween


func move_hero(side: String, cell: Vector2i, animated := true) -> void:
	move_unit("%s_hero" % side, cell, animated)


## 猴哥筋斗云：沿轻微弧线腾云移动，并留下云雾轨迹。
## 动画期间锁住单位视图；结束前把逻辑格记录为目标格，快照同步不会把位置拉回。
func play_cloud_move(
	unit_id: String,
	from_cell: Vector2i,
	to_cell: Vector2i,
	duration := 0.46,
	learned_text := "",
	extra_learned_text := ""
) -> float:
	var view = unit_views.get(unit_id, null)
	if not is_instance_valid(view):
		return 0.0
	var start_rect := unit_rect(from_cell, view)
	var end_rect := unit_rect(to_cell, view)
	if start_rect.size == Vector2.ZERO or end_rect.size == Vector2.ZERO:
		return 0.0
	kill_unit_tween(unit_id)
	begin_unit_animation(unit_id)
	unit_cells[unit_id] = to_cell
	var hero_side := hero_side_for_unit(unit_id)
	if hero_side != "":
		hero_cells[hero_side] = to_cell
	_b.clear_move_targets()

	view.size = start_rect.size
	view.pivot_offset = start_rect.size * 0.5
	view.position = start_rect.position

	var fx = CLOUD_MOVE_FX_SCRIPT.new()
	_b.add_fx(fx)
	var to_local: Transform2D = _b.get_global_transform().affine_inverse()
	fx.play(
		to_local * _b.cell_global_center(from_cell),
		to_local * _b.cell_global_center(to_cell),
		start_rect.size,
		duration
	)

	var arc := Vector2(0.0, -maxf(22.0, start_rect.size.y * 0.55))
	var tween: Tween = _b.create_tween()
	tween.tween_method(
		Callable(self, "_step_cloud_view").bind(
			view, start_rect.position, end_rect.position, arc
		),
		0.0,
		1.0,
		duration
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_callback(
		Callable(self, "_finish_cloud_move").bind(
			unit_id, view, learned_text, extra_learned_text
		)
	)
	unit_tweens[unit_id] = tween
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


func _finish_cloud_move(
	unit_id: String, view, learned_text := "", extra_learned_text := ""
) -> void:
	_b._animated_units.erase(unit_id)
	layout_unit_view(unit_id, view)
	if learned_text != "" or extra_learned_text != "":
		_b.spawn_enhancement_learned_at(unit_id, learned_text, extra_learned_text)


## 用权威状态（或快照）覆盖棋盘上所有单位视图的坐标。
func sync_unit_cells(cells: Dictionary) -> void:
	for unit_id in unit_views.keys():
		if not cells.has(unit_id):
			if not _b._dying_units.has(unit_id) and not _b._transform_reverts.has(unit_id):
				remove_unit_view(unit_id)
			continue
		var cell := Vector2i(cells[unit_id])
		if cell == unit_cells.get(unit_id, Vector2i(-1, -1)):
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
	var next_clones: Dictionary = {}
	for unit in units:
		if unit == null:
			continue
		var unit_id := str(unit.battle_unit_id)
		if unit_id == "":
			continue
		seen[unit_id] = true
		# 身外化身分身：只读公开 shenwai_caster_id 判定，令牌画「分」印。
		var is_clone: bool = SHENWAI_ART.is_clone(unit)
		if is_clone:
			next_clones[unit_id] = true
		if _b._dying_units.has(unit_id) or _b._transform_reverts.has(unit_id):
			continue
		# 数值表现锁定期间只同步非数值信息；HP/ATK 由命中帧的表现写入。
		var held: bool = _b._held_units.has(unit_id)
		unit_sides[unit_id] = str(unit.side)
		var view = unit_views.get(unit_id, null)
		var existed := is_instance_valid(view)
		if not existed:
			view = spawn_unit_view(unit, star_scaling)
			if view == null:
				continue
		elif view.has_method("set_sick"):
			view.set_sick(bool(unit.entered_board_this_turn))
		# 七十二变：def_id 变了就切换令牌外观（仍是同一个 unit_id 视图）。
		if existed and not bool(unit.is_hero) and view.has_method("set_piece"):
			var def_id := str(unit.def_id)
			if str(view.piece.get("id", "")) != def_id:
				var new_data := piece_config(def_id)
				if not new_data.is_empty():
					view.set_piece(
						new_data,
						_faction_color_for(new_data, str(new_data.get("faction", unit.faction)))
					)
		if view.has_method("set_fatian_form"):
			view.set_fatian_form(FATIAN_DATA.is_active(unit))
		if view.has_method("set_transform"):
			view.set_transform(unit.is_transformed(), unit.transform_remaining_turns())
		if view.has_method("set_shenwai"):
			view.set_shenwai(is_clone)
		if is_clone:
			# 分身不受召唤失调约束，不画右上沙漏（与右上「分」印让位）。
			if view.has_method("set_sick"):
				view.set_sick(false)
			if view.has_method("set_interactive"):
				view.set_interactive(false)
		if view.has_method("set_first_strike_ready"):
			view.set_first_strike_ready(
				KEYWORD_RULES_SCRIPT.has_first_strike(unit)
					and bool(unit.summoned_this_turn)
					and not bool(unit.has_acted_this_turn)
			)
		if view.has_method("set_star"):
			view.set_star(int(unit.star))
		if view.has_method("set_stat_baseline") and not bool(unit.is_hero):
			var piece_config := piece_config(str(unit.def_id))
			if not piece_config.is_empty():
				var base_stats := STAR_RULES_SCRIPT.base_stats_for(
					piece_config, int(unit.star), star_scaling
				)
				view.set_stat_baseline(int(base_stats["hp"]), int(base_stats["atk"]))
		if view.has_method("set_hp") and not held:
			view.set_hp(int(unit.hp), int(unit.max_hp))
		if view.has_method("set_atk") and not held:
			view.set_atk(int(unit.atk))
		if view.has_method("set_stealth"):
			view.set_stealth(unit.is_stealthed(), unit.stealth_remaining_turns())
		if view.has_method("set_keywords"):
			view.set_keywords(unit.keyword_stacks)
		# 金刚不坏「金」印 + 状态印章获得顺序：只读公开字段，英雄视图无这些方法。
		if view.has_method("set_jingang"):
			view.set_jingang(STATUS_SEAL_VIEW.has_jingang(unit))
			view.set_status_seal_order(STATUS_SEAL_VIEW.status_order(unit))
		if view.has_method("set_enemy"):
			view.set_enemy(str(unit.side) != view_side)
		var cell: Vector2i = unit.pos
		if cell != unit_cells.get(unit_id, Vector2i(-1, -1)):
			move_unit(unit_id, cell, false)
		else:
			layout_unit_view(unit_id, view)

		# 已存在的单位属性变大（如硕根「内卷」）：飘 +N/+N。新上阵/三合新棋子不飘。
		# 数值被锁定时先不比较，等命中表现结束后的同步再补飘字。
		if held:
			continue
		var stats := {"hp": int(unit.max_hp), "atk": int(unit.atk)}
		if existed and last_unit_stats.has(unit_id):
			var delta: Dictionary = _b.stat_gain_delta(last_unit_stats[unit_id], stats)
			var atk_gain := int(delta.get("atk", 0))
			var hp_gain := int(delta.get("hp", 0))
			if atk_gain > 0 or hp_gain > 0:
				_b.spawn_stat_gain_at(unit_id, atk_gain, hp_gain)
		last_unit_stats[unit_id] = stats

	for unit_id in unit_views.keys():
		if not seen.has(unit_id) and not _b._dying_units.has(unit_id) \
			and not _b._transform_reverts.has(unit_id) and not _b._held_units.has(unit_id):
			remove_unit_view(unit_id)
	for unit_id in last_unit_stats.keys():
		if not seen.has(unit_id):
			last_unit_stats.erase(unit_id)
	shenwai_clone_ids = next_clones


## 重赛时清空增益检测缓存，避免复用的单位 id 误飘字。
func clear_stat_gain_cache() -> void:
	last_unit_stats.clear()
	shenwai_clone_ids.clear()


func piece_config(def_id: String) -> Dictionary:
	var config_db = _b.get_node_or_null("/root/ConfigDB")
	if config_db == null:
		return {}
	return config_db.get_piece(def_id)


func _faction_color_for(def_data: Dictionary, fallback_id: String) -> Color:
	var config_db = _b.get_node_or_null("/root/ConfigDB")
	var color := Color("#3f493f")
	var faction_id := str(def_data.get("faction", fallback_id))
	if config_db != null and config_db.factions.has(faction_id):
		var color_text := str(config_db.factions[faction_id].get("color", ""))
		if Color.html_is_valid(color_text):
			color = Color(color_text)
	return color


func spawn_unit_view(unit, star_scaling: Dictionary = {}):
	var unit_id := str(unit.battle_unit_id)
	var def_data: Dictionary = piece_config(str(unit.def_id))
	var config_db = _b.get_node_or_null("/root/ConfigDB")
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
		hero_view.set_stars(int(hero_stars.get(unit.side, 1)))
		hero_view.z_index = 900
		hero_view.hero_press_started.connect(_b._on_hero_press_started)
		hero_view.hero_pressed.connect(_b._on_hero_pressed)
		hero_view.hover_started.connect(func() -> void: _b.unit_hovered.emit(unit_id))
		hero_view.hover_ended.connect(func() -> void: _b.unit_hover_ended.emit(unit_id))
		_b.add_child(hero_view)
		unit_views[unit_id] = hero_view
		unit_cells[unit_id] = unit.pos
		unit_sides[unit_id] = str(unit.side)
		hero_view.set_enemy(str(unit.side) != view_side)
		hero_views[unit.side] = hero_view
		hero_cells[unit.side] = unit.pos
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
	view.set_first_strike_ready(
		KEYWORD_RULES_SCRIPT.has_first_strike(unit)
			and bool(unit.summoned_this_turn)
			and not bool(unit.has_acted_this_turn)
	)
	view.set_enemy(str(unit.side) != view_side)
	view.set_keywords(unit.keyword_stacks)
	view.z_index = 880
	view.press_started.connect(_b._on_piece_press_started)
	view.unit_pressed.connect(_b._on_unit_view_pressed)
	view.hover_started.connect(func() -> void: _b.unit_hovered.emit(unit_id))
	view.hover_ended.connect(func() -> void: _b.unit_hover_ended.emit(unit_id))
	_b.add_child(view)
	unit_views[unit_id] = view
	unit_cells[unit_id] = unit.pos
	return view


func layout_unit_view(unit_id: String, view) -> void:
	if not is_instance_valid(view):
		return
	if _b._dying_units.has(unit_id) or _b._transform_reverts.has(unit_id) \
		or bool(_b._animated_units.get(unit_id, false)):
		return
	var rect := unit_rect(unit_cells.get(unit_id, Vector2i(-1, -1)), view)
	if rect.size == Vector2.ZERO:
		return
	view.size = rect.size
	view.pivot_offset = rect.size * 0.5
	view.position = rect.position


## 建立双方英雄视图与初始格子。
func build_heroes() -> void:
	hero_views.clear()
	hero_cells.clear()
	unit_views.clear()
	unit_cells.clear()
	unit_sides.clear()
	_b._animated_units.clear()
	_b._dying_units.clear()
	_b._transform_reverts.clear()

	var config_db = _b.get_node_or_null("/root/ConfigDB")
	var match_data: Dictionary = {}
	var board_data: Dictionary = {}
	if config_db != null:
		match_data = config_db.get_match(_b.DEFAULT_MATCH_ID)
		var board_id = str(match_data.get("board_id", _b.DEFAULT_BOARD_ID))
		board_data = config_db.get_board(board_id)

	var starts: Dictionary = board_data.get("hero_start", {})
	var hero_map: Dictionary = match_data.get("heroes", {})

	for side in ["player", "enemy"]:
		var start: Dictionary = starts.get(side, {})
		var fallback: Vector2i = _b.FALLBACK_HERO_CELLS[side]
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
		view.set_stars(int(hero_stars.get(side, 1)))
		view.z_index = 900
		view.hero_press_started.connect(_b._on_hero_press_started)
		view.hero_pressed.connect(_b._on_hero_pressed)
		view.hover_started.connect(func() -> void: _b.unit_hovered.emit(unit_id))
		view.hover_ended.connect(func() -> void: _b.unit_hover_ended.emit(unit_id))
		_b.add_child(view)
		hero_views[side] = view
		hero_cells[side] = cell
		unit_views[unit_id] = view
		unit_cells[unit_id] = cell
		unit_sides[unit_id] = side
		view.set_enemy(side != view_side)


func layout_units() -> void:
	for unit_id in unit_views:
		if _b._dying_units.has(unit_id) or _b._transform_reverts.has(unit_id) \
			or bool(_b._animated_units.get(unit_id, false)):
			continue
		var view = unit_views[unit_id]
		if not is_instance_valid(view):
			continue
		var rect := unit_rect(unit_cells[unit_id], view)
		if rect.size == Vector2.ZERO:
			continue
		kill_unit_tween(unit_id)
		view.size = rect.size
		view.pivot_offset = rect.size * 0.5
		view.position = rect.position


func hero_rect(cell: Vector2i) -> Rect2:
	return unit_rect(cell, null)


## 单位在格子里的显示矩形。英雄近整格；普通棋子略小，留出格线。
func unit_rect(cell: Vector2i, view) -> Rect2:
	var index := cell_index(cell)
	if index < 0 or index >= _b._tiles.size():
		return Rect2()
	var tile = _b._tiles[index]
	var fill := HERO_PIECE_SCRIPT.CELL_FILL_RATIO
	if view != null and view.has_method("is_actionable"):
		fill = 0.96
	var target_size: Vector2 = tile.size * fill
	return Rect2(tile.position + (tile.size - target_size) * 0.5, target_size)


func cell_index(cell: Vector2i) -> int:
	if cell.x < 0 or cell.y < 0 or cell.x >= _b._orientation.cols or cell.y >= _b._orientation.rows:
		return -1
	return cell.y * _b._orientation.cols + cell.x


func kill_unit_tween(unit_id: String) -> void:
	var tween = unit_tweens.get(unit_id, null)
	if tween != null and is_instance_valid(tween) and tween.is_valid():
		tween.kill()
	unit_tweens.erase(unit_id)


func hero_side_for_unit(unit_id: String) -> String:
	for side in ["player", "enemy"]:
		if unit_id == "%s_hero" % side:
			return side
	return ""


func remove_unit_view(unit_id: String) -> void:
	kill_unit_tween(unit_id)
	var view = unit_views.get(unit_id, null)
	if is_instance_valid(view):
		view.queue_free()
	unit_views.erase(unit_id)
	unit_cells.erase(unit_id)
	unit_sides.erase(unit_id)
	_b._animated_units.erase(unit_id)
	_b._dying_units.erase(unit_id)
	var hero_side := hero_side_for_unit(unit_id)
	if hero_side != "":
		hero_views.erase(hero_side)
		hero_cells.erase(hero_side)
