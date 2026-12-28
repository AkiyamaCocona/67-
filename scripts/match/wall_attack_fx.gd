extends RefCounted

## 普通攻击安检墙的纯表现（由 wall_presentation 的 damaged 事件在表现队列中调用）：
## - 近战：攻击者向墙格方向前冲再回位；远程：攻击者边缘射出简单红色弹道；
## - 命中帧：墙 HP 数字更新为事件 hp + 红闪（视图 play_hit）+ 轻震 + 飘伤害数字；
## - 不播定海神针砸击 / 真伤白字（按普通普攻表现）；不触发任何单位联动。
## 只做表现，不改规则状态、不本地判定合法性。

const HIT_FEEDBACK := preload("res://scripts/art/hit_feedback.gd")

const LUNGE_TIME := 0.09
const RETURN_TIME := 0.18
const FALLBACK_IMPACT_DELAY := 0.10
const FALLBACK_ESTIMATE := 0.22
const PROJECTILE_COLOR := Color("#e04a34")
const PROJECTILE_GLOW := Color(0.88, 0.20, 0.12, 0.24)


## 命中落点：哨兵 (-1,-1) 按 target_cell 显式判定并回退墙视图中心；
## 正常 target_cell 用玩家点中的格保真定位（不拿 global 坐标是否为零当哨兵）。
static func resolve_target_global(board, view, target_cell: Vector2i) -> Vector2:
	if target_cell == Vector2i(-1, -1):
		return view.get_global_transform() * (view.size * 0.5)
	return board.cell_global_center(target_cell)


## 命中格矩形：哨兵返回空 Rect2（后续回退墙块高度）；正常 target_cell 取该格矩形。
static func resolve_cell_rect(board, target_cell: Vector2i) -> Rect2:
	if target_cell == Vector2i(-1, -1):
		return Rect2()
	return board.cell_global_rect(target_cell)


## 播放一次攻墙表现；返回持续时长（秒）。view 已被释放时返回 0。
static func play_hit(
	board, attacker_id: String, view, target_cell: Vector2i,
	damage: int, hp: int, max_hp: int, ranged: bool
) -> float:
	if not is_instance_valid(board) or not is_instance_valid(view):
		return 0.0
	var target_global: Vector2 = resolve_target_global(board, view, target_cell)
	if target_global == Vector2.ZERO:
		return 0.0
	var target_local: Vector2 = board.get_global_transform().affine_inverse() * target_global
	var cell_rect: Rect2 = resolve_cell_rect(board, target_cell)
	var target_size := minf(cell_rect.size.x, cell_rect.size.y) \
		if cell_rect.size.x > 0.0 else minf(view.size.x, view.size.y)
	if target_size <= 1.0:
		target_size = 72.0
	var impact := func() -> void:
		if not is_instance_valid(view):
			return
		view.set_hp(hp)
		view.play_hit()
		if damage > 0:
			var intensity := HIT_FEEDBACK.intensity_for(damage, max_hp, hp <= 0)
			board.spawn_damage_number_at(target_global, damage, target_size, intensity)
	var attacker = board.unit_view(attacker_id) if attacker_id != "" else null
	if is_instance_valid(attacker):
		if ranged:
			return _play_projectile(board, attacker_id, target_global, target_local, impact)
		return _play_lunge(board, attacker, attacker_id, target_local, impact)
	var tween: Tween = board.create_tween()
	tween.tween_interval(FALLBACK_IMPACT_DELAY)
	tween.tween_callback(impact)
	return FALLBACK_ESTIMATE


static func _play_lunge(
	board, attacker, attacker_id: String, target_local: Vector2, impact: Callable
) -> float:
	board.begin_unit_animation(attacker_id)
	var base_position: Vector2 = attacker.position
	var center: Vector2 = attacker.position + attacker.size * 0.5
	var direction := (target_local - center).normalized()
	if direction == Vector2.ZERO:
		direction = Vector2.RIGHT
	var offset := direction * minf(attacker.size.x, attacker.size.y) * 0.24
	var tween: Tween = attacker.create_tween()
	tween.tween_property(attacker, "position", base_position + offset, LUNGE_TIME) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(attacker, "position", base_position, RETURN_TIME) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_callback(func() -> void: board.end_unit_animation(attacker_id))
	var impact_tween: Tween = board.create_tween()
	impact_tween.tween_interval(LUNGE_TIME)
	impact_tween.tween_callback(impact)
	return LUNGE_TIME + RETURN_TIME


static func _play_projectile(
	board, attacker_id: String, target_global: Vector2, target_local: Vector2, impact: Callable
) -> float:
	var attacker_center: Vector2 = board.unit_global_center(attacker_id)
	var direction_global := (target_global - attacker_center).normalized()
	if direction_global == Vector2.ZERO:
		direction_global = Vector2.RIGHT
	var start_global: Vector2 = board.unit_edge_point(attacker_id, direction_global)
	var start_local: Vector2 = board.get_global_transform().affine_inverse() * start_global
	var projectile := Node2D.new()
	projectile.name = "WallAttackProjectile"
	projectile.position = start_local
	projectile.rotation = (target_local - start_local).angle()
	var glow := Line2D.new()
	glow.width = 15.0
	glow.default_color = PROJECTILE_GLOW
	glow.antialiased = true
	glow.points = PackedVector2Array([Vector2(-26, 0), Vector2.ZERO])
	projectile.add_child(glow)
	var core := Line2D.new()
	core.width = 6.0
	core.default_color = PROJECTILE_COLOR
	core.antialiased = true
	core.points = PackedVector2Array([Vector2(-22, 0), Vector2.ZERO])
	projectile.add_child(core)
	board.add_fx(projectile)
	var distance := start_local.distance_to(target_local)
	var travel := clampf(distance / 900.0, 0.12, 0.30)
	var tween: Tween = projectile.create_tween()
	tween.tween_property(projectile, "position", target_local, travel) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(impact)
	tween.tween_callback(projectile.queue_free)
	return travel + 0.05
