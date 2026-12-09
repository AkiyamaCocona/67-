class_name BattleUnit
extends RefCounted

## 战斗单位的运行时模型。纯数据，不依赖场景树。
## 英雄的 hp/max_hp 是点数（默认 30）；普通单位是普通 HP。

var battle_unit_id := ""
var def_id := ""
var side := ""
var faction := ""
var is_hero := false
var pos := Vector2i.ZERO

var hp := 0
var max_hp := 0
var atk := 0
var spd := 1  # 保留但不用；不决定行动顺序（N15）
var mov := 0
var rng := 1
var rarity := 1
var star := 1  # 三合一级别 1–3；不影响 rarity/英雄伤害
## 永久属性增益（未来 buff 在这里累加）：{"hp": +N, "atk": +N, ...}。
var bonuses: Dictionary = {}
var attack_pattern := "orthogonal"
var move_pattern := "orthogonal"
var damage_bonus := 0.0
var damage_reduction := 0.0
var damage_taken_multiplier := 1.0
var crit_chance := 0.0
var crit_multiplier := 1.5

var tags: Array[String] = []
var abilities: Array[String] = []

var alive := true
var has_acted_this_turn := false
var entered_board_this_turn := false
var summoned_this_turn := false


func setup_from_data(
	p_battle_unit_id: String,
	p_def_id: String,
	data: Dictionary,
	p_side: String,
	p_pos: Vector2i,
	p_star := 1,
	p_bonuses: Dictionary = {}
) -> void:
	battle_unit_id = p_battle_unit_id
	def_id = p_def_id
	side = p_side
	pos = p_pos
	is_hero = bool(data.get("is_hero", false))
	faction = str(data.get("faction", ""))
	rarity = int(data.get("rarity", 1))
	star = clampi(int(p_star), 1, 3)
	bonuses = p_bonuses.duplicate(true) if typeof(p_bonuses) == TYPE_DICTIONARY else {}
	attack_pattern = str(data.get("attack_pattern", "orthogonal"))
	move_pattern = str(data.get("move_pattern", "orthogonal"))
	damage_bonus = float(data.get("damage_bonus", 0.0))
	damage_reduction = float(data.get("damage_reduction", 0.0))
	damage_taken_multiplier = float(data.get("damage_taken_multiplier", 1.0))
	crit_chance = float(data.get("crit_chance", 0.0))
	crit_multiplier = float(data.get("crit_multiplier", 1.5))

	var stats: Dictionary = data.get("stats", {})
	max_hp = int(stats.get("hp", 1))
	hp = max_hp
	atk = int(stats.get("atk", 0))
	spd = maxi(1, int(stats.get("spd", 1)))
	mov = maxi(0, int(stats.get("mov", 0)))
	rng = maxi(1, int(stats.get("rng", 1)))

	tags = _to_string_array(data.get("tags", []))
	abilities = _to_string_array(data.get("abilities", []))

	alive = true
	has_acted_this_turn = false
	entered_board_this_turn = false
	summoned_this_turn = false


func is_alive() -> bool:
	return alive and hp > 0


func take_damage(amount: int) -> int:
	var applied := maxi(0, amount)
	hp -= applied
	if hp <= 0:
		alive = false
	return applied


func heal(amount: int) -> int:
	if not alive:
		return 0
	var applied := clampi(amount, 0, max_hp - hp)
	hp += applied
	return applied


func begin_turn() -> void:
	has_acted_this_turn = false
	entered_board_this_turn = false
	summoned_this_turn = false


func mark_acted() -> void:
	has_acted_this_turn = true


func _to_string_array(values: Variant) -> Array[String]:
	var result: Array[String] = []
	if values is Array:
		for value in values:
			result.append(str(value))
	return result
