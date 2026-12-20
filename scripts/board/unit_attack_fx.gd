extends RefCounted

## 单位攻击表现：
## - 近战：攻击者向目标方向前冲再回位，目标轻微抖动。
## - 远程（rng > 1）：从攻击者边缘向目标射出一道简单红色弹道。
## - 命中时：目标闪红 + 伤害数字；即使目标在同步中被移除，伤害数字仍会留在命中位置。

const DINGHAI_STRIKE_FX_SCRIPT := preload("res://scripts/board/dinghai_strike_fx.gd")
const ATTACK_FX_DINGHAI_STRIKE := "dinghai_strike"

const RED := Color("#e04a34")
const RED_GLOW := Color(0.88, 0.20, 0.12, 0.24)
const HUOYAN_GOLD := Color("#f2dda0")
const HUOYAN_OUTLINE := Color(0.26, 0.16, 0.04, 0.95)
## 真伤伤害数字：白色高亮（仅表现；真实伤害数值管线暂未接入）。
const TRUE_DAMAGE_WHITE := Color("#ffffff")
const TRUE_DAMAGE_OUTLINE := Color(1.0, 0.96, 0.80, 0.95)

const LUNGE_TIME := 0.09
const RETURN_TIME := 0.18
const SHAKE_DELAY := 0.07
const SHAKE_STEP := 0.035
const SHAKE_OFFSET := 3.0
const MELEE_IMPACT_TIME := 0.09


## 命中落点格：指定格有效就用它（法天象地 footprint 里玩家点的那格，保真），
## 哨兵 (-1,-1) 回退单位中心 —— 普通 1×1 与所有旧调用路径零回归。
static func resolved_target_cell(target_cell, fallback := Vector2i(-1, -1)) -> Vector2i:
	if target_cell is Vector2i and target_cell != Vector2i(-1, -1):
		return target_cell
	return fallback


static func play(
	board,
	attacker_id: String,
	target_id: String,
	damage: int,
	ranged: bool,
	target_hp := -1,
	bonus_damage := 0,
	true_damage := false,
	attack_fx := "",
	shield_immune: Array = [],
	target_cell := Vector2i(-1, -1)
) -> float:
	if board == null:
		return 0.0
	var attacker = board.unit_view(attacker_id)
	if not is_instance_valid(attacker):
		return 0.0
	var target = board.unit_view(target_id)
	var impact_cell := resolved_target_cell(target_cell)
	var target_global: Vector2 = board.unit_global_center(target_id)
	# 多格单位（法天象地）按玩家点击的 footprint 格落点，不吸附到单位中心。
	if impact_cell != Vector2i(-1, -1):
		var cell_center: Vector2 = board.cell_global_center(impact_cell)
		if cell_center != Vector2.ZERO:
			target_global = cell_center
	if target_global == Vector2.ZERO:
		return 0.0
	var target_local: Vector2 = board.get_global_transform().affine_inverse() * target_global
	var attacker_center: Vector2 = attacker.position + attacker.size * 0.5
	var direction := (target_local - attacker_center).normalized()
	if direction == Vector2.ZERO:
		direction = Vector2.RIGHT
	var target_size := minf(target.size.x, target.size.y) if is_instance_valid(target) else 72.0
	# 命中格尺寸取该格矩形；没有指定格时完全沿用单位视图，保证 1×1 零回归。
	if impact_cell != Vector2i(-1, -1) and board.has_method("cell_global_rect"):
		var cell_rect: Rect2 = board.cell_global_rect(impact_cell)
		if cell_rect.size.x > 0.0 and cell_rect.size.y > 0.0:
			target_size = minf(cell_rect.size.x, cell_rect.size.y)
	var death: bool = target_hp == 0 \
		and is_instance_valid(target) \
		and target.has_method("play_death")
	var death_duration: float = float(board.hero_death_duration()) if death else 0.0
	if death:
		# 先锁住英雄视图，防止紧随其后的状态同步把死亡动画正要用的节点移除。
		board.mark_hero_dying(target_id)

	# 金刚不坏命中帧先亮金印 0.12s 再落数值包：计入表现总时长，输入锁不会提前解除。
	var delayed: bool = board.has_method("jingang_hit_delayed") \
		and board.jingang_hit_delayed(target_id, damage, shield_immune)
	var extra: float = board.jingang_flash_delay() if delayed else 0.0
	if attack_fx == ATTACK_FX_DINGHAI_STRIKE:
		return _play_dinghai_strike(
			board, attacker_id, attacker, target_id, target_global, target_local,
			damage, target_size, direction, target_hp, death, death_duration,
			bonus_damage, true_damage, shield_immune
		) + extra
	if ranged:
		return _play_projectile(
			board,
			attacker_id,
			target_id,
			target_global,
			target_local,
			damage,
			target_size,
			target_hp,
			death,
			death_duration,
			bonus_damage,
			true_damage,
			shield_immune
		) + extra
	return _play_melee(
		board,
		attacker_id,
		attacker,
		target,
		target_id,
		target_global,
		damage,
		target_size,
		direction,
		target_hp,
		death,
		death_duration,
		bonus_damage,
		true_damage,
		shield_immune
	) + extra


## 定海神针普攻：棋子微微腾空、金箍棒从天上砸向目标格；命中帧复用 _impact。
## 覆盖近战前冲与远程弹道（含射程 +1 后被判定为 ranged 的普攻）。
static func _play_dinghai_strike(
	board,
	attacker_id: String,
	attacker,
	target_id: String,
	target_global: Vector2,
	target_local: Vector2,
	damage: int,
	target_size: float,
	direction: Vector2,
	target_hp: int,
	death: bool,
	death_duration: float,
	bonus_damage: int,
	true_damage: bool,
	shield_immune: Array = []
) -> float:
	var token := minf(attacker.size.x, attacker.size.y)
	if token <= 1.0:
		token = 64.0
	board.begin_unit_animation(attacker_id)
	var attacker_center: Vector2 = attacker.position + attacker.size * 0.5
	var impact_cb := func() -> void:
		_impact(
			board, target_id, target_global, damage, target_size,
			target_hp, death, bonus_damage, true_damage, shield_immune
		)
	var fx = DINGHAI_STRIKE_FX_SCRIPT.new()
	fx.name = "DinghaiStrikeFX"
	board.add_fx(fx)
	fx.play(
		board, attacker_id, attacker, attacker_center, target_local,
		token, direction, impact_cb
	)
	var total: float = DINGHAI_STRIKE_FX_SCRIPT.TOTAL_TIME
	if death:
		total = maxf(total, DINGHAI_STRIKE_FX_SCRIPT.HIT_TIME + death_duration)
	return total


static func _play_melee(
	board,
	attacker_id: String,
	attacker,
	target,
	target_id: String,
	target_global: Vector2,
	damage: int,
	target_size: float,
	direction: Vector2,
	target_hp: int,
	death: bool,
	death_duration: float,
	bonus_damage: int,
	true_damage: bool,
	shield_immune: Array = []
) -> float:
	board.begin_unit_animation(attacker_id)
	var base_position: Vector2 = attacker.position
	var offset := direction * minf(attacker.size.x, attacker.size.y) * 0.24

	var lunge: Tween = attacker.create_tween()
	lunge.tween_property(attacker, "position", base_position + offset, LUNGE_TIME) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	lunge.tween_property(attacker, "position", base_position, RETURN_TIME) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	lunge.tween_callback(func() -> void: board.end_unit_animation(attacker_id))

	if is_instance_valid(target):
		board.begin_unit_animation(target_id)
		var target_base: Vector2 = target.position
		var shake: Tween = target.create_tween()
		shake.tween_interval(SHAKE_DELAY)
		shake.tween_property(target, "position", target_base + Vector2(SHAKE_OFFSET, 0.0), SHAKE_STEP)
		shake.tween_property(target, "position", target_base - Vector2(SHAKE_OFFSET, 0.0), SHAKE_STEP)
		shake.tween_property(target, "position", target_base, SHAKE_STEP * 2.0)
		shake.tween_callback(func() -> void: board.end_unit_animation(target_id))

	var impact: Tween = board.create_tween()
	impact.tween_interval(MELEE_IMPACT_TIME)
	impact.tween_callback(func() -> void:
		_impact(
			board, target_id, target_global, damage, target_size,
			target_hp, death, bonus_damage, true_damage, shield_immune
		)
	)
	var total := LUNGE_TIME + RETURN_TIME
	if death:
		total = maxf(total, MELEE_IMPACT_TIME + death_duration)
	return total


static func _play_projectile(
	board,
	attacker_id: String,
	target_id: String,
	target_global: Vector2,
	target_local: Vector2,
	damage: int,
	target_size: float,
	target_hp: int,
	death: bool,
	death_duration: float,
	bonus_damage: int,
	true_damage: bool,
	shield_immune: Array = []
) -> float:
	var attacker_center: Vector2 = board.unit_global_center(attacker_id)
	var direction_global := (target_global - attacker_center).normalized()
	if direction_global == Vector2.ZERO:
		direction_global = Vector2.RIGHT
	var start_global: Vector2 = board.unit_edge_point(attacker_id, direction_global)
	var start_local: Vector2 = board.get_global_transform().affine_inverse() * start_global

	var projectile := Node2D.new()
	projectile.name = "AttackProjectile"
	projectile.position = start_local
	projectile.rotation = (target_local - start_local).angle()

	var glow := Line2D.new()
	glow.width = 15.0
	glow.default_color = RED_GLOW
	glow.antialiased = true
	glow.points = PackedVector2Array([Vector2(-26, 0), Vector2.ZERO])
	projectile.add_child(glow)

	var core := Line2D.new()
	core.width = 6.0
	core.default_color = RED
	core.antialiased = true
	core.points = PackedVector2Array([Vector2(-22, 0), Vector2.ZERO])
	projectile.add_child(core)
	board.add_fx(projectile)

	var distance := start_local.distance_to(target_local)
	var travel := clampf(distance / 900.0, 0.12, 0.30)
	var tween: Tween = projectile.create_tween()
	tween.tween_property(projectile, "position", target_local, travel) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(func() -> void:
		_impact(
			board, target_id, target_global, damage, target_size,
			target_hp, death, bonus_damage, true_damage, shield_immune
		)
	)
	tween.tween_callback(projectile.queue_free)
	return travel + (death_duration if death else 0.0)


static func _impact(
	board,
	target_id: String,
	target_global: Vector2,
	damage: int,
	target_size: float,
	target_hp: int,
	death: bool,
	bonus_damage: int,
	true_damage := false,
	shield_immune: Array = []
) -> void:
	# 命中帧先给罩内免疫伤害的单位播淡金涟漪（不产生伤害数字/受击）。
	for immune_id in shield_immune:
		if board.has_method("pulse_shield_immune"):
			board.pulse_shield_immune(str(immune_id))
	# 救命毫毛致命拦截：本次伤害被抹掉，命中帧不出伤害数字、不红闪、不写 HP=0。
	var rescued: bool = board.has_method("is_haomao_suppressed") \
		and board.is_haomao_suppressed(target_id)
	# 金刚不坏：命中帧先亮「金」印，0.12s 后才落数值包（统一走 board_combat_fx helper）。
	var delayed := false
	if target_id != "" and not rescued and damage > 0 \
		and board.has_method("jingang_hit_delayed"):
		delayed = board.jingang_hit_delayed(target_id, damage, shield_immune)
	var settle := func() -> void:
		# 命中帧才更新 HP 徽记：与红闪/伤害数字同帧，避免松手瞬间先掉血。
		if target_id != "" and target_hp >= 0 and not rescued:
			board.apply_unit_hp(target_id, target_hp)
		var intensity := 1.0
		if target_id != "" and not rescued:
			intensity = board.hit_intensity(target_id, damage, target_hp == 0)
			var target = board.unit_view(target_id)
			if death and is_instance_valid(target) and target.has_method("play_death"):
				board.play_hero_death(target_id, target_global, target_hp, target_size)
			elif is_instance_valid(target) and target.has_method("play_hit"):
				target.play_hit(intensity)
		if not rescued:
			if delayed:
				# 金刚不坏：飘减半后的数字，普通墨色，不白字。
				board.spawn_damage_number_at(target_global, damage, target_size, intensity)
			elif true_damage:
				board.spawn_damage_number_at(
					target_global, damage, target_size, intensity,
					TRUE_DAMAGE_WHITE, TRUE_DAMAGE_OUTLINE
				)
			elif bonus_damage > 0:
				board.spawn_damage_number_at(
					target_global, damage, target_size, intensity,
					HUOYAN_GOLD, HUOYAN_OUTLINE
				)
			else:
				board.spawn_damage_number_at(target_global, damage, target_size, intensity)
		if target_id != "":
			board.release_unit(target_id)
	if delayed and board.has_method("run_jingang_impact"):
		board.run_jingang_impact(target_id, damage, shield_immune, settle)
	else:
		settle.call()
