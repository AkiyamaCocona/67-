class_name DamagePipeline
extends RefCounted

## 普通单位伤害管线（02 §9）。
## 英雄星级伤害暂不在这里实现（H1a 细节未定）；target.is_hero 时直接返回 0。

static func compute_damage(
	source,
	target,
	power := 1.0,
	flat := 0,
	damage_type := "physical",
	can_crit := false,
	crit_chance := 0.0,
	crit_multiplier := 1.5,
	crit_roll := 1.0
) -> int:
	if target == null:
		return 0
	if target.is_hero:
		# H1a：英雄按星级受伤；在细节确认前不实现。
		push_warning("DamagePipeline: hero damage is not implemented (H1a)")
		return 0

	var attack_value := 0
	if source != null:
		attack_value = source.atk

	var base := float(flat) + float(attack_value) * power
	if source != null:
		base *= 1.0 + source.damage_bonus

	if damage_type != "true":
		var defense_value: int = target.defense if damage_type == "physical" else target.res
		base *= 100.0 / (100.0 + maxf(0.0, float(defense_value)))
		var reduction := clampf(target.damage_reduction, 0.0, 0.9)
		base *= 1.0 - reduction

	base *= maxf(0.0, target.damage_taken_multiplier)

	if can_crit and crit_roll < crit_chance:
		base *= crit_multiplier

	return maxi(1, int(floor(base)))


static func apply_damage(
	source,
	target,
	power := 1.0,
	flat := 0,
	damage_type := "physical",
	can_crit := false,
	crit_chance := 0.0,
	crit_multiplier := 1.5,
	crit_roll := 1.0
) -> int:
	var amount := compute_damage(
		source,
		target,
		power,
		flat,
		damage_type,
		can_crit,
		crit_chance,
		crit_multiplier,
		crit_roll
	)
	if amount > 0 and target != null:
		target.take_damage(amount)
	return amount
