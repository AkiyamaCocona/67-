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
## 词条层数/数值：id -> N（反伤 = 数值，其余默认 1）。
## 与 traits 保持同步：traits 有 id 时这里至少 1。
var keyword_stacks: Dictionary = {}
## 本回合已经普攻了几次（风怒最多 2 次）。
var attacks_made_this_turn := 0
## 本回合是否移动过；供「可移动+普攻」类棋子的额外攻击判定。
var moved_this_turn := false
## 该棋子是否允许「移动后仍可普攻」（数据开关，默认关闭）。
var move_then_attack := false
## HP 已降到 0 以下、但本批次尚未统一死亡检查；吸血可以把它救回来。
var pending_death := false
var abilities: Array[String] = []
## 筋斗云获得的强化（技能 id，已去重；效果尚未接入，只用于按钮/持久化）。
var enhancements: Array[String] = []

var alive := true
var has_acted_this_turn := false
var entered_board_this_turn := false
var summoned_this_turn := false
## 筋斗云本回合是否已用（每回合 1 次；不消耗行动，独立于 has_acted）。
var cloud_used_this_turn := false
## 隐身法剩余「半回合」数（0 = 未隐身）。每进入任意一方的回合 -1；
## 施放时 6 = 3 己方 + 3 敌方回合（当回合算己方①），归 0 时解除。
var stealth_half_turns := 0
## 火眼金睛：当前被这只猴哥标记的目标 unit_id（"" = 无标记）。
## 标记记在施法者身上，每个猴哥独立；目标死亡/离场/改标记时清除。
var mark_target := ""
## 火眼金睛标记剩余「半回合」数（0 = 无标记）；6 = 3 己方 + 3 敌方。
var mark_half_turns := 0
## 火眼金睛本回合是否已用（不消耗行动，但每个己方回合最多 1 次）。
var huoyan_used_this_turn := false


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
	move_then_attack = bool(data.get("move_then_attack", false))

	keyword_stacks.clear()
	var keyword_values: Dictionary = data.get("keyword_values", {}) \
		if typeof(data.get("keyword_values", {})) == TYPE_DICTIONARY else {}
	for trait_id in traits:
		keyword_stacks[trait_id] = maxi(1, int(keyword_values.get(trait_id, 1)))

	alive = true
	has_acted_this_turn = false
	entered_board_this_turn = false
	summoned_this_turn = false
	cloud_used_this_turn = false
	stealth_half_turns = 0
	mark_target = ""
	mark_half_turns = 0
	huoyan_used_this_turn = false
	attacks_made_this_turn = 0
	moved_this_turn = false
	pending_death = false


func is_alive() -> bool:
	return alive and hp > 0


## 扣血但不在本批次立即判定死亡：HP≤0 只标记 pending_death，
## 由批次结束的死亡检查统一移除；期间吸血仍可回复（可救回）。
func take_damage(amount: int) -> int:
	var applied := maxi(0, amount)
	hp -= applied
	if hp <= 0:
		pending_death = true
	return applied


func heal(amount: int) -> int:
	if not alive:
		return 0
	var applied := clampi(amount, 0, max_hp - hp)
	hp += applied
	if hp > 0:
		pending_death = false
	return applied


func begin_turn() -> void:
	has_acted_this_turn = false
	entered_board_this_turn = false
	summoned_this_turn = false
	cloud_used_this_turn = false
	huoyan_used_this_turn = false
	attacks_made_this_turn = 0
	moved_this_turn = false


func mark_acted() -> void:
	has_acted_this_turn = true


## 完成一次普攻：累计次数并消耗本回合行动。
func mark_attack() -> void:
	attacks_made_this_turn += 1
	mark_acted()


## 完成一次移动：记录移动并消耗本回合行动。
func mark_moved() -> void:
	moved_this_turn = true
	mark_acted()


## 隐身法：是否处于隐身。
func is_stealthed() -> bool:
	return stealth_half_turns > 0


## 剩余「回合数」供 UI：每 2 个半回合计 1（3 → 2 → 1）。
func stealth_remaining_turns() -> int:
	return (stealth_half_turns + 1) / 2


## 开始/续上隐身倒计时；已隐身时取较大值（三合保留剩余回合）。
func begin_stealth(half_turns: int) -> void:
	stealth_half_turns = maxi(stealth_half_turns, maxi(0, half_turns))


## 新半回合开始：倒计 1；返回是否在本步到期。
func tick_stealth() -> bool:
	if stealth_half_turns <= 0:
		return false
	stealth_half_turns -= 1
	return stealth_half_turns == 0


## 攻击或使用筋斗云后立即破隐。
func break_stealth() -> void:
	stealth_half_turns = 0


## 火眼金睛：标记剩余「回合数」供 UI（3 → 2 → 1）。
func mark_remaining_turns() -> int:
	return (mark_half_turns + 1) / 2


## 火眼金睛：开始/刷新标记；已有标记会被替换。
func begin_mark(target_id: String, half_turns: int) -> void:
	mark_target = target_id
	mark_half_turns = maxi(0, half_turns)


## 火眼金睛：清除标记。
func clear_mark() -> void:
	mark_target = ""
	mark_half_turns = 0


## 火眼金睛：标记是否仍有效（目标 id 与剩余时间都非空）。
func has_mark() -> bool:
	return mark_target != "" and mark_half_turns > 0


## 是否拥有某个通用词条。
func has_trait(trait_id: String) -> bool:
	return trait_id != "" and traits.has(trait_id)


## 词条层数/数值；没有为 0。
func keyword_value(keyword_id: String) -> int:
	return maxi(0, int(keyword_stacks.get(keyword_id, 0)))


## 直接设置词条层数；<=0 时同时从 traits 移除。
func set_keyword(keyword_id: String, value: int) -> bool:
	if keyword_id == "":
		return false
	var next := maxi(0, int(value))
	if next <= 0:
		keyword_stacks.erase(keyword_id)
		traits.erase(keyword_id)
		return false
	if not traits.has(keyword_id):
		traits.append(keyword_id)
	keyword_stacks[keyword_id] = next
	return true


## 添加通用词条；重复/空 id 不改变列表。返回是否真正加入。
func add_trait(trait_id: String) -> bool:
	if trait_id == "" or traits.has(trait_id):
		return false
	traits.append(trait_id)
	if not keyword_stacks.has(trait_id):
		keyword_stacks[trait_id] = 1
	return true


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
