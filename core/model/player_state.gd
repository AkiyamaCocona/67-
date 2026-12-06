class_name PlayerState
extends RefCounted

## 一方的运行时状态：英雄、场上单位、金币、等级/经验。
## v0.5 还没有商店/备战席逻辑，先保留字段。

var side := ""
var gold := 0
var level := 1
var xp := 0
var own_turn_index := 0  # 该方自己的第几个回合，从 1 开始；用于经济曲线
var hero_id := ""
var hero_unit_id := ""

var units: Dictionary = {}   # battle_unit_id -> BattleUnit
var bench: Array[String] = []
var population := 1


func setup(p_side: String, p_hero_id: String, p_hero_unit_id: String) -> void:
	side = p_side
	hero_id = p_hero_id
	hero_unit_id = p_hero_unit_id
	own_turn_index = 0
	units.clear()
	bench.clear()


func add_unit(unit) -> void:
	if unit != null:
		units[unit.battle_unit_id] = unit


func remove_unit(unit_id: String) -> void:
	units.erase(unit_id)


func get_unit(unit_id: String):
	return units.get(unit_id, null)


func get_hero():
	return units.get(hero_unit_id, null)


func hero_alive() -> bool:
	var hero = get_hero()
	return hero != null and hero.is_alive()


func non_hero_count() -> int:
	var count := 0
	for unit_id in units:
		var unit = units[unit_id]
		if not unit.is_hero:
			count += 1
	return count


func board_units() -> Array:
	var result: Array = []
	for unit_id in units:
		result.append(units[unit_id])
	return result
