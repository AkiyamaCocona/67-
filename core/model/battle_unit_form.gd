class_name BattleUnitForm
extends RefCounted

## 七十二变形态快照（BattleUnit.snapshot_form / apply_form_snapshot 的等价抽取实现）。
## 纯数据：不改身份 / 位置 / 入场序号 / 每回合行动标记；只读写 unit 的形态字段。
## 2026-12-29 加入 limited_used（限定技已用列表随形态复制 / 还原）。

const StatusSealRulesScript := preload("res://core/rules/status_seal_rules.gd")
const LimitedSkillRulesScript := preload("res://core/rules/limited_skill_rules.gd")


## 记录当前有效形态的完整快照（值拷贝）。
static func snapshot_form(unit) -> Dictionary:
	return {
		"def_id": unit.def_id,
		"faction": unit.faction,
		"copyable": bool(unit.copyable),
		"hp": unit.hp,
		"max_hp": unit.max_hp,
		"atk": unit.atk,
		"mov": unit.mov,
		"rng": unit.rng,
		"rarity": unit.rarity,
		"star": unit.star,
		"bonuses": unit.bonuses.duplicate(true),
		"ability_bonuses": unit.ability_bonuses.duplicate(true),
		"attack_pattern": unit.attack_pattern,
		"move_pattern": unit.move_pattern,
		"damage_bonus": unit.damage_bonus,
		"damage_reduction": unit.damage_reduction,
		"damage_taken_multiplier": unit.damage_taken_multiplier,
		"crit_chance": unit.crit_chance,
		"crit_multiplier": unit.crit_multiplier,
		"tags": unit.tags.duplicate(),
		"traits": unit.traits.duplicate(),
		"keyword_stacks": unit.keyword_stacks.duplicate(true),
		"abilities": unit.abilities.duplicate(),
		"enhancements": unit.enhancements.duplicate(),
		"enhancement_origins": unit.enhancement_origins.duplicate(true),
		"haomao_spent": bool(unit.haomao_spent),
		"move_then_attack": unit.move_then_attack,
		"action_quotas": unit.action_quotas.duplicate(true),
		# 状态印章：复制到目标形态时，目标已登记的印章按进入形态时追加。
		"status_seal_order": unit.status_seal_order.duplicate(true),
		# 分身绑定随形态复制 / 还原（分身本身不可作七十二变目标，普通猴哥为空串）。
		"shenwai_caster_id": str(unit.shenwai_caster_id),
		"shenwai_born_turn": int(unit.shenwai_born_turn),
		# 限定技已用列表随形态复制 / 还原（整局一次，复制/变身不重置）。
		"limited_used": LimitedSkillRulesScript.normalize(unit.limited_used),
	}


## 把一份形态快照覆盖到当前单位上（不动身份、位置、入场序号和每回合行动标记）。
static func apply_form_snapshot(unit, snap: Dictionary) -> void:
	unit.def_id = str(snap.get("def_id", unit.def_id))
	unit.faction = str(snap.get("faction", unit.faction))
	unit.copyable = bool(snap.get("copyable", unit.copyable))
	unit.hp = int(snap.get("hp", unit.hp))
	unit.max_hp = maxi(1, int(snap.get("max_hp", unit.max_hp)))
	unit.atk = int(snap.get("atk", unit.atk))
	unit.mov = maxi(0, int(snap.get("mov", unit.mov)))
	unit.rng = maxi(1, int(snap.get("rng", unit.rng)))
	unit.rarity = int(snap.get("rarity", unit.rarity))
	unit.star = clampi(int(snap.get("star", unit.star)), 1, 3)
	var raw_bonuses = snap.get("bonuses", {})
	unit.bonuses = raw_bonuses.duplicate(true) if typeof(raw_bonuses) == TYPE_DICTIONARY else {}
	var raw_ability_bonuses = snap.get("ability_bonuses", {})
	unit.ability_bonuses = raw_ability_bonuses.duplicate(true) \
		if typeof(raw_ability_bonuses) == TYPE_DICTIONARY else {}
	unit.attack_pattern = str(snap.get("attack_pattern", unit.attack_pattern))
	unit.move_pattern = str(snap.get("move_pattern", unit.move_pattern))
	unit.damage_bonus = float(snap.get("damage_bonus", unit.damage_bonus))
	unit.damage_reduction = float(snap.get("damage_reduction", unit.damage_reduction))
	unit.damage_taken_multiplier = float(snap.get("damage_taken_multiplier", unit.damage_taken_multiplier))
	unit.crit_chance = float(snap.get("crit_chance", unit.crit_chance))
	unit.crit_multiplier = float(snap.get("crit_multiplier", unit.crit_multiplier))
	unit.tags = _to_string_array(snap.get("tags", unit.tags))
	unit.traits = _to_string_array(snap.get("traits", unit.traits))
	var raw_stacks = snap.get("keyword_stacks", {})
	unit.keyword_stacks = raw_stacks.duplicate(true) if typeof(raw_stacks) == TYPE_DICTIONARY else {}
	unit.abilities = _to_string_array(snap.get("abilities", unit.abilities))
	unit.set_enhancements(snap.get("enhancements", unit.enhancements))
	var raw_origins = snap.get("enhancement_origins", unit.enhancement_origins)
	unit.enhancement_origins = raw_origins.duplicate(true) \
		if typeof(raw_origins) == TYPE_DICTIONARY else {}
	unit.haomao_spent = bool(snap.get("haomao_spent", unit.haomao_spent))
	unit.move_then_attack = bool(snap.get("move_then_attack", unit.move_then_attack))
	var raw_quotas = snap.get("action_quotas", unit.action_quotas)
	unit.action_quotas = raw_quotas.duplicate(true) \
		if typeof(raw_quotas) == TYPE_DICTIONARY else {}
	unit.shenwai_caster_id = str(snap.get("shenwai_caster_id", unit.shenwai_caster_id))
	unit.shenwai_born_turn = int(snap.get("shenwai_born_turn", unit.shenwai_born_turn))
	unit.limited_used = LimitedSkillRulesScript.normalize(
		snap.get("limited_used", unit.limited_used)
	)
	# 状态印章顺序表跟真实 unit_id：不因变身清空 / 重置；复制来的按序号追加，
	# 变回时原身快照里已有的键幂等跳过，当前形态没有的状态仍保留序号。
	var incoming_seals = snap.get("status_seal_order", {})
	if typeof(incoming_seals) == TYPE_DICTIONARY:
		for key in (incoming_seals as Dictionary):
			StatusSealRulesScript.register(unit, str(key))


static func _to_string_array(values: Variant) -> Array[String]:
	var result: Array[String] = []
	if values is Array:
		for value in values:
			result.append(str(value))
	return result
