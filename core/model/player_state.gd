class_name PlayerState
extends RefCounted

## 一方的运行时状态：英雄、场上单位、备战席、金币、商店星级。
## 购买/部署由 DeploymentRules 维护；星级由 ShopRules 维护。

const LimitedSkillRulesScript := preload("res://core/rules/limited_skill_rules.gd")

const BENCH_SIZE := 8

var side := ""
var gold := 0
## 本回合临时金币（胖子「减肥」；仅本回合可用、不参与金币上限，回合结束清零）。
var temp_turn_gold := 0
var own_turn_index := 0  # 该方自己的第几个回合，从 1 开始；用于经济曲线
## 永久金币上限加成累计（肾王被动）；由 GoldCapBonusRules 写入；公开信息。
var gold_cap_bonus := 0
## 本回合该方已施放「画地为牢」类护罩的次数（按阵营计；己方回合开始重置）。
## 由 ProtectionShieldRules 读写；联机快照可公开/恢复。
var protection_shield_casts_this_turn := 0
## 定身术连续限制记录（按施法方、按 unit_id）：上一己方回合定过的目标 id 与回合序号。
## 由 ImmobilizeRules 读写；重赛 / setup 清零，快照公开无隐藏信息。
var last_immobilized_unit_id := ""
var last_immobilized_turn_index := 0
var shop_level := 1       # 商店星级 1–5
var shop_upgrade_discount := 0  # 当前星级升级价折扣，升星后清零
var shop_locked := false  # 整店锁定；回合开始保留一次后自动解锁
var shop_slots: Array = []  # 5 格；{} = 空/售罄，否则 {piece_id, star}
var shop_owned: Dictionary = {}  # piece_id -> 已购买/在场份数
var hero_id := ""
var hero_unit_id := ""

var units: Dictionary = {}   # battle_unit_id -> BattleUnit
## 备战席固定 8 格，{} 表示空格；否则 {piece_id, star, bonuses, enhancements}。
## 索引 = row * 4 + col（row 0 上排、row 1 下排）。
var bench: Array[Dictionary] = []
# 该方生成单位 id 的确定性序号（不使用随机数）。
var unit_serial := 0
## 棋盘普通棋子上限 = board_piece_cap_base + bench_unlocked_count。
## 默认 7；实际数值由 data/match/standard_match.json 的 board_piece_cap 覆盖。
var board_piece_cap_base := 7
## 已解锁的备战席格数；解锁顺序由 bench_unlock_order 决定（从下到上、从左到右）。
var bench_unlocked_count := 0
## 被锁住的备战格顺序与各步解锁费用；空数组 = 无锁（未配置的测试/旧状态）。
var bench_unlock_order: Array = []
var bench_unlock_costs: Array = []


func setup(p_side: String, p_hero_id: String, p_hero_unit_id: String) -> void:
	side = p_side
	hero_id = p_hero_id
	hero_unit_id = p_hero_unit_id
	temp_turn_gold = 0
	own_turn_index = 0
	gold_cap_bonus = 0
	protection_shield_casts_this_turn = 0
	last_immobilized_unit_id = ""
	last_immobilized_turn_index = 0
	shop_level = 1
	shop_upgrade_discount = 0
	shop_locked = false
	shop_slots.clear()
	shop_owned.clear()
	units.clear()
	bench.clear()
	ensure_bench()
	unit_serial = 0
	board_piece_cap_base = 7
	bench_unlocked_count = 0
	bench_unlock_order = []
	bench_unlock_costs = []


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
		bench.append({})
	if bench.size() > BENCH_SIZE:
		bench.resize(BENCH_SIZE)


func is_valid_bench_index(index: int) -> bool:
	return index >= 0 and index < bench.size()


## 应用对局数据里的上限/解锁配置；未配置时保留无锁 + 初始上限 7。
func configure_board_cap(base: int, order: Array, costs: Array) -> void:
	board_piece_cap_base = maxi(0, base)
	bench_unlock_order = []
	for value in order:
		var slot := int(value)
		if slot >= 0 and slot < BENCH_SIZE and not bench_unlock_order.has(slot):
			bench_unlock_order.append(slot)
	bench_unlock_costs = []
	for value in costs:
		bench_unlock_costs.append(maxi(0, int(value)))
	while bench_unlock_costs.size() < bench_unlock_order.size():
		bench_unlock_costs.append(0)
	if bench_unlock_costs.size() > bench_unlock_order.size():
		bench_unlock_costs.resize(bench_unlock_order.size())
	bench_unlocked_count = clampi(bench_unlocked_count, 0, bench_unlock_order.size())


## 棋盘上普通棋子（不含英雄）的数量。
func board_piece_count() -> int:
	var count := 0
	for unit in units.values():
		if unit == null or bool(unit.is_hero) or not unit.is_alive():
			continue
		count += 1
	return count


## 当前棋盘普通棋子上限：初始 7，每解锁一个备战格 +1。
func board_piece_cap() -> int:
	return board_piece_cap_base + bench_unlocked_count


## 这个备战格是否仍被锁住。不在解锁顺序里的格子永远可用。
func is_bench_locked(index: int) -> bool:
	if not is_valid_bench_index(index):
		return true
	var order_index := bench_unlock_order.find(index)
	if order_index < 0:
		return false
	return order_index >= bench_unlocked_count


## 下一个应解锁的格子；全部解锁返回 -1。
func next_bench_unlock_index() -> int:
	if bench_unlocked_count < 0 or bench_unlocked_count >= bench_unlock_order.size():
		return -1
	return int(bench_unlock_order[bench_unlocked_count])


## 下一个解锁费用；全部解锁返回 0。
func next_bench_unlock_cost() -> int:
	if bench_unlocked_count < 0 or bench_unlocked_count >= bench_unlock_costs.size():
		return 0
	return maxi(0, int(bench_unlock_costs[bench_unlocked_count]))


## 仍锁住的格子 -> 解锁费用（供视图显示锁图标/提示）。
func locked_bench_slots() -> Dictionary:
	var result: Dictionary = {}
	for i in range(bench_unlocked_count, bench_unlock_order.size()):
		var slot := int(bench_unlock_order[i])
		if is_valid_bench_index(slot):
			result[slot] = maxi(0, int(bench_unlock_costs[i])) if i < bench_unlock_costs.size() else 0
	return result


## 该格是否可以放棋子/宝箱：索引有效、未锁、且当前为空。
func is_bench_free(index: int) -> bool:
	return is_valid_bench_index(index) and not is_bench_locked(index) and is_bench_empty(index)


func bench_entry(index: int) -> Dictionary:
	if not is_valid_bench_index(index):
		return {}
	var entry = bench[index]
	return entry if typeof(entry) == TYPE_DICTIONARY else {}


func bench_piece(index: int) -> String:
	return str(bench_entry(index).get("piece_id", ""))


func bench_star(index: int) -> int:
	return maxi(1, int(bench_entry(index).get("star", 1)))


func bench_bonuses(index: int) -> Dictionary:
	var bonuses = bench_entry(index).get("bonuses", {})
	return bonuses.duplicate(true) if typeof(bonuses) == TYPE_DICTIONARY else {}


## 备战席棋子的筋斗云强化（去重、保持顺序）；非棋子/空格返回空。
func bench_enhancements(index: int) -> Array[String]:
	var result: Array[String] = []
	var values = bench_entry(index).get("enhancements", [])
	if not (values is Array):
		return result
	for value in values:
		var enhancement_id := str(value)
		if enhancement_id != "" and not result.has(enhancement_id):
			result.append(enhancement_id)
	return result


func is_bench_empty(index: int) -> bool:
	# 空格 = 空字典；宝箱条目也不是空格（2026-12-10 宝箱奖励）。
	return bench_entry(index).is_empty()


## 该备战格是否是宝箱。
func bench_is_chest(index: int) -> bool:
	return str(bench_entry(index).get("kind", "")) == "chest"


## 宝箱稀有度；非宝箱返回 0。
func bench_chest_rarity(index: int) -> int:
	if not bench_is_chest(index):
		return 0
	return clampi(int(bench_entry(index).get("rarity", 0)), 1, 5)


## 宝箱已生成的三选一候选（piece_id 数组）；未开箱/非宝箱返回空。
func bench_chest_choices(index: int) -> Array:
	if not bench_is_chest(index):
		return []
	var choices = bench_entry(index).get("choices", [])
	return (choices as Array).duplicate() if typeof(choices) == TYPE_ARRAY else []


## 放一个宝箱；choices 由房主开箱后写入。成功返回 true。
func set_bench_chest(index: int, rarity: int, choices: Array = []) -> bool:
	if not is_valid_bench_index(index):
		return false
	var stored: Array = []
	for choice in choices:
		var piece_id := str(choice)
		if piece_id != "":
			stored.append(piece_id)
	bench[index] = {
		"kind": "chest",
		"rarity": clampi(int(rarity), 1, 5),
		"choices": stored,
	}
	return true


## 第一个可用（未锁且空）的备战席（左上→右下）；没有返回 -1。
func first_empty_bench() -> int:
	for i in bench.size():
		if is_bench_free(i):
			return i
	return -1


## 三合一优先落位：最左、最下开始，先下排从左到右，再上排从左到右；跳过锁格。
func first_empty_bench_for_merge() -> int:
	for i in [4, 5, 6, 7, 0, 1, 2, 3]:
		if is_valid_bench_index(i) and is_bench_free(i):
			return i
	return -1


func bench_count() -> int:
	var count := 0
	for i in bench.size():
		if not is_bench_empty(i):
			count += 1
	return count


func set_bench_piece(
	index: int,
	piece_id: String,
	star := 1,
	bonuses: Dictionary = {},
	enhancements: Array = [],
	stealth := 0,
	keywords: Dictionary = {},
	treasure_id := "",
	unit_id := "",
	entry_seq := 0,
	enhancement_origins: Dictionary = {},
	haomao_spent := false,
	limited_used: Array = []
) -> bool:
	if not is_valid_bench_index(index):
		return false
	if piece_id == "":
		bench[index] = {}
		return true
	var stored: Array = []
	for value in enhancements:
		var enhancement_id := str(value)
		if enhancement_id != "" and not stored.has(enhancement_id):
			stored.append(enhancement_id)
	var entry := {
		"piece_id": piece_id,
		"star": clampi(int(star), 1, 3),
		"bonuses": bonuses.duplicate(true) if typeof(bonuses) == TYPE_DICTIONARY else {},
		"enhancements": stored,
	}
	# 三合保留的隐身剩余半回合数；0 时不写入，保持旧条目形状。
	if int(stealth) > 0:
		entry["stealth"] = int(stealth)
	# 关键词层数（荆棘数值等）；空时不写入，保持旧条目形状。
	if typeof(keywords) == TYPE_DICTIONARY and not (keywords as Dictionary).is_empty():
		entry["keywords"] = (keywords as Dictionary).duplicate(true)
	# 宝器（装备 id）；未装备时不写入。
	if str(treasure_id) != "":
		entry["treasure_id"] = str(treasure_id)
	# 救命毫毛救回：保留原 unit_id / entry_seq 与原持有者绑定/已失效状态，
	# 使再上阵后绑定不断（普通商店棋子不带这些字段）。
	if str(unit_id) != "":
		entry["unit_id"] = str(unit_id)
	if int(entry_seq) > 0:
		entry["entry_seq"] = int(entry_seq)
	if typeof(enhancement_origins) == TYPE_DICTIONARY \
		and not (enhancement_origins as Dictionary).is_empty():
		entry["enhancement_origins"] = (enhancement_origins as Dictionary).duplicate(true)
	if bool(haomao_spent):
		entry["haomao_spent"] = true
	# 限定技已用列表（整局一次）；空时不写入，保持旧条目形状。
	var stored_limited := LimitedSkillRulesScript.normalize(limited_used)
	if not stored_limited.is_empty():
		entry["limited_used"] = stored_limited
	bench[index] = entry
	return true


## 备战席棋子的限定技已用列表；非棋子/无记录返回空。
func bench_limited_used(index: int) -> Array[String]:
	return LimitedSkillRulesScript.normalize(bench_entry(index).get("limited_used", []))


## 备战席棋子的宝器 id；非棋子/未装备返回空。
func bench_treasure(index: int) -> String:
	return str(bench_entry(index).get("treasure_id", ""))


## 备战席棋子的关键词层数；非棋子/没有记录返回空。
func bench_keywords(index: int) -> Dictionary:
	var value = bench_entry(index).get("keywords", {})
	return value.duplicate(true) if typeof(value) == TYPE_DICTIONARY else {}


## 备战席棋子的隐身剩余半回合数；非棋子/无记录为 0。
func bench_stealth(index: int) -> int:
	return maxi(0, int(bench_entry(index).get("stealth", 0)))


## 备战席棋子的原 unit_id（救命毫毛救回保留）；普通商店棋子为空。
func bench_unit_id(index: int) -> String:
	return str(bench_entry(index).get("unit_id", ""))


## 备战席棋子的原入场序号（救命毫毛救回保留）；0 = 未记录。
func bench_entry_seq(index: int) -> int:
	return maxi(0, int(bench_entry(index).get("entry_seq", 0)))


## 备战席棋子的原持有者绑定：技能 id -> origin unit_id；无记录为空。
func bench_enhancement_origins(index: int) -> Dictionary:
	var value = bench_entry(index).get("enhancement_origins", {})
	return value.duplicate(true) if typeof(value) == TYPE_DICTIONARY else {}


## 备战席棋子的救命毫毛是否已失效；无记录为 false。
func bench_haomao_spent(index: int) -> bool:
	return bool(bench_entry(index).get("haomao_spent", false))


func clear_bench() -> void:
	for i in bench.size():
		bench[i] = {}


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
