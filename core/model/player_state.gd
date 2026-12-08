class_name PlayerState
extends RefCounted

## 一方的运行时状态：英雄、场上单位、备战席、金币、商店星级。
## 购买/部署由 DeploymentRules 维护；星级由 ShopRules 维护。

const BENCH_SIZE := 8

var side := ""
var gold := 0
var own_turn_index := 0  # 该方自己的第几个回合，从 1 开始；用于经济曲线
var shop_level := 1       # 商店星级 1–5
var shop_upgrade_discount := 0  # 当前星级升级价折扣，升星后清零
var shop_locked := false  # 整店锁定；回合开始保留一次后自动解锁
var shop_slots: Array = []  # 5 格；{} = 空/售罄，否则 {piece_id, star}
var shop_owned: Dictionary = {}  # piece_id -> 已购买/在场份数
var hero_id := ""
var hero_unit_id := ""

var units: Dictionary = {}   # battle_unit_id -> BattleUnit
## 备战席固定 8 格，"" 表示空格；已购买未上阵的棋子只记 piece_id。
var bench: Array[String] = []
# 该方生成单位 id 的确定性序号（不使用随机数）。
var unit_serial := 0


func setup(p_side: String, p_hero_id: String, p_hero_unit_id: String) -> void:
	side = p_side
	hero_id = p_hero_id
	hero_unit_id = p_hero_unit_id
	own_turn_index = 0
	shop_level = 1
	shop_upgrade_discount = 0
	shop_locked = false
	shop_slots.clear()
	shop_owned.clear()
	units.clear()
	bench.clear()
	ensure_bench()
	unit_serial = 0


## 把商店格补到指定数量；多出的截掉，缺的补空字典。
func ensure_shop_slots(count: int) -> void:
	var target := maxi(0, count)
	while shop_slots.size() < target:
		shop_slots.append({})
	if shop_slots.size() > target:
		shop_slots.resize(target)


## 备战席固定 8 格；缺的补空。
func ensure_bench() -> void:
	while bench.size() < BENCH_SIZE:
		bench.append("")
	if bench.size() > BENCH_SIZE:
		bench.resize(BENCH_SIZE)


func is_valid_bench_index(index: int) -> bool:
	return index >= 0 and index < bench.size()


func bench_piece(index: int) -> String:
	if not is_valid_bench_index(index):
		return ""
	return str(bench[index])


func is_bench_empty(index: int) -> bool:
	return bench_piece(index) == ""


## 第一个空备战席；没有返回 -1。
func first_empty_bench() -> int:
	for i in bench.size():
		if str(bench[i]) == "":
			return i
	return -1


func bench_count() -> int:
	var count := 0
	for value in bench:
		if str(value) != "":
			count += 1
	return count


func set_bench_piece(index: int, piece_id: String) -> bool:
	if not is_valid_bench_index(index):
		return false
	bench[index] = piece_id
	return true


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


func board_units() -> Array:
	var result: Array = []
	for unit_id in units:
		result.append(units[unit_id])
	return result
