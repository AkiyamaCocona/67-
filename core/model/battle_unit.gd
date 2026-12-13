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
var mov := 0
var rng := 1
var rarity := 1
var star := 1  # 三合一级别 1–3；不影响 rarity/英雄伤害
## 永久属性增益（未来 buff 在这里累加）：{"hp": +N, "atk": +N, ...}。
var bonuses: Dictionary = {}
## 主动技能的永久伤害加值：ability_id -> +N（如玉鸣每次「恰好击杀」+1）。
## 与属性 bonuses 分开，避免被三合/属性计算误读；随单位快照公开同步。
var ability_bonuses: Dictionary = {}
var attack_pattern := "orthogonal"
var move_pattern := "orthogonal"
var damage_bonus := 0.0
var damage_reduction := 0.0
var damage_taken_multiplier := 1.0
var crit_chance := 0.0
var crit_multiplier := 1.5

var tags: Array[String] = []
## 通用词条 id（如先攻 "first_strike"）；规则效果由 KeywordRules 解释。
var traits: Array[String] = []
var abilities: Array[String] = []
## 筋斗云获得的强化（技能 id，已去重；效果尚未接入，只用于按钮/持久化）。
var enhancements: Array[String] = []

var alive := true
var has_acted_this_turn := false
var entered_board_this_turn := false
var summoned_this_turn := false
## 筋斗云本回合是否已用（每回合 1 次；不消耗行动，独立于 has_acted）。
var cloud_used_this_turn := false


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
	ability_bonuses = {}
	enhancements = []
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
	mov = maxi(0, int(stats.get("mov", 0)))
	rng = maxi(1, int(stats.get("rng", 1)))

	tags = _to_string_array(data.get("tags", []))
	traits = _to_string_array(data.get("traits", []))
	abilities = _to_string_array(data.get("abilities", []))

	alive = true
	has_acted_this_turn = false
	entered_board_this_turn = false
	summoned_this_turn = false
	cloud_used_this_turn = false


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
	cloud_used_this_turn = false


func mark_acted() -> void:
	has_acted_this_turn = true


## 是否拥有某个通用词条。
func has_trait(trait_id: String) -> bool:
	return trait_id != "" and traits.has(trait_id)


## 是否已经拥有某个强化。
func has_enhancement(enhancement_id: String) -> bool:
	return enhancement_id != "" and enhancements.has(enhancement_id)


## 获得一个强化；重复/空 id 不改变列表。返回是否真正加入。
func add_enhancement(enhancement_id: String) -> bool:
	if enhancement_id == "" or enhancements.has(enhancement_id):
		return false
	enhancements.append(enhancement_id)
	return true


## 批量恢复强化（三合/部署/快照），自动去重并保持顺序。
func set_enhancements(values) -> void:
	enhancements.clear()
	if not (values is Array):
		return
	for value in values:
		add_enhancement(str(value))


## 某主动技能的永久伤害加值；没有记录时为 0。
func ability_bonus(ability_id: String) -> int:
	return maxi(0, int(ability_bonuses.get(ability_id, 0)))


## 累加主动技能伤害并返回新值；0 或负数不改变。
func add_ability_bonus(ability_id: String, amount: int) -> int:
	if ability_id == "" or amount <= 0:
		return ability_bonus(ability_id)
	var next := ability_bonus(ability_id) + amount
	ability_bonuses[ability_id] = next
	return next


func _to_string_array(values: Variant) -> Array[String]:
	var result: Array[String] = []
	if values is Array:
		for value in values:
			result.append(str(value))
	return result
