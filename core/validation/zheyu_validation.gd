class_name ZheyuValidation
extends RefCounted

## 哲宇·炎之男三分球能力的 ConfigDB 校验叶子（decisions/0055 §2）：
## 仅校验数据形状与值域，不执行玩法判定、不碰场景树 / 随机 / 文件 IO。

const DataScript := preload("res://core/rules/three_point_rules_data.gd")


static func validate_shot_effects(data: Dictionary, label: String) -> Array[String]:
	var errors: Array[String] = []
	if str(data.get("type", "")) != "passive" \
		or str(data.get("trigger", "")) != DataScript.TRIGGER_BASIC_ATTACK:
		return errors
	var effect := DataScript.find_effect(data, DataScript.EFFECT_SHOT)
	if effect.is_empty():
		return errors
	var bands = effect.get("chance_bands", [])
	if typeof(bands) != TYPE_ARRAY or (bands as Array).size() < 1:
		errors.append("%s: three_point_shot requires non-empty chance_bands" % label)
		return errors
	var last_threshold := 101.0
	var last_chance := 0.0
	for raw in bands:
		if typeof(raw) != TYPE_DICTIONARY:
			errors.append("%s: chance_bands entries must be objects" % label)
			return errors
		var band: Dictionary = raw
		var threshold := float(band.get("hp_gt_percent", -1.0))
		var chance := float(band.get("chance", -1.0))
		if threshold < 0.0 or threshold > 100.0 or threshold >= last_threshold:
			errors.append("%s: chance_bands hp_gt_percent must descend within 0..100" % label)
		if chance < 0.0 or chance > 1.0:
			errors.append("%s: chance_bands chance must be 0..1" % label)
		last_threshold = threshold
		last_chance = chance
	if last_chance <= 0.0:
		errors.append("%s: chance_bands fallback chance must be > 0" % label)
	_require_unit_range(effect, "extra_chance_when_hero_behind", 0.0, 1.0, label, errors)
	_require_unit_range(effect, "damage_multiplier_when_hero_behind", 1.0, 100.0, label, errors)
	return errors


static func validate_chase_effects(data: Dictionary, label: String) -> Array[String]:
	var errors: Array[String] = []
	if str(data.get("type", "")) != "passive" \
		or str(data.get("trigger", "")) != DataScript.TRIGGER_BASIC_ATTACK:
		return errors
	var effect := DataScript.find_effect(data, DataScript.EFFECT_CHASE)
	if effect.is_empty():
		return errors
	if str(effect.get("condition", "")) != DataScript.CONDITION_HERO_BEHIND:
		errors.append("%s: three_point_chase condition must be %s" % [
			label, DataScript.CONDITION_HERO_BEHIND
		])
	_require_unit_range(effect, "chance_bonus", 0.0, 1.0, label, errors)
	_require_unit_range(effect, "damage_multiplier", 1.0, 100.0, label, errors)
	return errors


static func validate_yanzhisanfen_effects(data: Dictionary, label: String) -> Array[String]:
	var errors: Array[String] = []
	var buff := DataScript.find_effect(data, DataScript.EFFECT_NEXT_SHOT_BUFF)
	var strike := DataScript.find_effect(data, DataScript.EFFECT_STRIKE)
	var freeze := DataScript.find_effect(data, DataScript.EFFECT_FREEZE_ON_KILL)
	if buff.is_empty() and strike.is_empty() and freeze.is_empty():
		return errors
	if str(data.get("type", "")) != "active" \
		or str(data.get("action_cost", "")) != "none":
		errors.append("%s: active three-point ability must be active with action_cost none" % label)
		return errors
	if buff.is_empty() or strike.is_empty() or freeze.is_empty():
		errors.append("%s: active three-point ability requires next_shot_buff, three_point_strike and freeze_on_kill" % label)
		return errors
	var target = data.get("target", null)
	if target != null and str(target) != "":
		errors.append("%s: active three-point ability must be self-cast (no target)" % label)
	_require_int_range(data, "gold_cost", 0, 99, label, errors)
	_require_unit_range(buff, "chance", 0.0, 1.0, label, errors)
	_require_unit_range(buff, "damage_multiplier", 1.0, 100.0, label, errors)
	_require_int_range(buff, "own_hero_hp_lte", 1, 999, label, errors)
	_require_unit_range(buff, "self_hp_percent_lte", 1.0, 100.0, label, errors)
	if not bool(buff.get("once_per_turn", false)):
		errors.append("%s: next_shot_buff.once_per_turn must be true" % label)
	if str(freeze.get("target", "")) != "caster":
		errors.append("%s: freeze_on_kill.target must be caster" % label)
	if str(freeze.get("trigger", "")) != "enemy_board_unit_pending_death":
		errors.append("%s: freeze_on_kill.trigger must be enemy_board_unit_pending_death" % label)
	_require_int_range(freeze, "remaining_turns", 1, 12, label, errors)
	return errors


static func _require_unit_range(
	effect: Dictionary, key: String, lo: float, hi: float,
	label: String, errors: Array[String]
) -> void:
	var value = effect.get(key, null)
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
		errors.append("%s: %s must be numeric" % [label, key])
		return
	if float(value) < lo or float(value) > hi:
		errors.append("%s: %s must be %.2f..%.2f" % [label, key, lo, hi])


static func _require_int_range(
	effect: Dictionary, key: String, lo: int, hi: int,
	label: String, errors: Array[String]
) -> void:
	var value = effect.get(key, null)
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
		errors.append("%s: %s must be numeric" % [label, key])
		return
	if int(value) < lo or int(value) > hi:
		errors.append("%s: %s must be %d..%d" % [label, key, lo, hi])
