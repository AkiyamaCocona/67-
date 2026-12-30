class_name HpAuraRules
extends RefCounted

## 犀玉回合结束被动「玉润」friendly_stat_buff（数据驱动，不按棋子 / 技能 id 判断）：
## - 触发：拥有者自己回合结束（MatchFlow.end_turn；GoldCapBonusRules 之后、
##   ShenwaiRules.auto_attack 之前）。每回合每只源单位触发一次；无随机。
## - 范围：以源单位 pos 为中心的切比雪夫半径（1★/2★ = 1C 8 邻格；3★ = 2C 24 格）。
## - 目标：state.units_by_entry(side) 中存活、非英雄、非自身（exclude_self）、
##   max(|dx|, |dy|) <= radius 的同方棋盘普通棋子（含分身 / 七十二变复制体 / 其它犀玉 /
##   刚召唤犀玉 / 法天象地目标按 pos 中心算）。备战席不在 units_by_entry 内。
## - 效果：max_hp 与 hp 同步 +amount（不是回血：不走治疗 / 受伤 / 护盾 / 死亡管线，
##   满血照加；不触发 pending_death 变化）；bonuses["hp"] += amount（三合继承 /
##   绿字基准自动生效）；永久累加、无封顶。
## - 法天象地：走 FatianRulesData.add_panel_bonus（对齐 PassiveRules.apply_option），
##   底层 +amount 后整体 ×mult。
## - 多只源单位按 units_by_entry 顺序逐个结算、叠加生效（后结算事件读到含前序加成的值）。
## - 召唤失调 / 定身 / 隐身 / 护罩内 / 已行动 均照常触发；七十二变复制体按当前形态触发；
##   变身目标加成加在当前形态上、变回按既有规则丢弃（已知边缘）。
## - 事件 hp_aura_buff（恰好 10 字段）只在 end_turn 返回列表中，不写入快照、不新增事件数组：
##   {type, side, source_id, ability_id, star, amount, target_id, target_hp, target_max_hp,
##    cell:{col,row}}（side = 源单位所属方；cell 为目标 pos；HP 为加成后值）。
## - 纯逻辑叶子：不碰场景树 / 输入 / 网络 / 文件 IO / 随机。

const FatianRulesDataScript := preload("res://core/rules/fatian_rules_data.gd")

const EFFECT_FRIENDLY_STAT_BUFF := "friendly_stat_buff"
const TRIGGER_TURN_END := "on_turn_end"
const STAT_MAX_HP := "max_hp"
const PATTERN_CHEBYSHEV := "chebyshev"
const TARGET_FRIENDLY_NORMAL := "friendly_normal"
const EVENT_HP_AURA_BUFF := "hp_aura_buff"
const EVENT_FIELDS := [
	"type", "side", "source_id", "ability_id", "star", "amount",
	"target_id", "target_hp", "target_max_hp", "cell",
]


## 取被动的 friendly_stat_buff 效果；仅 type=passive 且 effects[] 内 type 匹配才返回。
static func effect_for(ability: Dictionary) -> Dictionary:
	if typeof(ability) != TYPE_DICTIONARY:
		return {}
	if str(ability.get("type", "")) != "passive":
		return {}
	var raw = ability.get("effects", [])
	if typeof(raw) != TYPE_ARRAY:
		return {}
	for item in raw:
		if typeof(item) == TYPE_DICTIONARY \
			and str((item as Dictionary).get("type", "")) == EFFECT_FRIENDLY_STAT_BUFF:
			return item
	return {}


static func is_hp_aura_passive(ability: Dictionary) -> bool:
	return not effect_for(ability).is_empty()


static func _star_map_value(raw: Variant, star: int) -> int:
	if typeof(raw) != TYPE_DICTIONARY:
		return 0
	var table: Dictionary = raw
	var key := str(clampi(star, 1, 3))
	var value = table.get(key, table.get(clampi(star, 1, 3), 0))
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
		return 0
	return int(value)


## 某星级单次生命上限加成（缺失 / 非法返回 0）。
static func amount_for(star: int, effect: Dictionary) -> int:
	return maxi(0, _star_map_value(effect.get("amount_by_star", {}), star))


## 某星级作用半径（只支持 chebyshev；其它 pattern 返回 0）。
static func radius_for(star: int, pattern: String, effect: Dictionary) -> int:
	if pattern != PATTERN_CHEBYSHEV:
		return 0
	return maxi(0, _star_map_value(effect.get("radius_by_star", {}), star))


## 回合结束结算：返回 hp_aura_buff 事件数组（按源 / 目标 entry_seq 升序）。
static func resolve_turn_end(state, side: String, abilities: Dictionary) -> Array:
	var events: Array = []
	if state == null or abilities.is_empty():
		return events
	var targets: Array = state.units_by_entry(side)
	for source in state.units_by_entry(side):
		if source == null or not source.is_alive():
			continue
		for ability_id in source.abilities:
			var ability = abilities.get(str(ability_id), {})
			if typeof(ability) != TYPE_DICTIONARY:
				continue
			var ability_dict: Dictionary = ability
			var effect := effect_for(ability_dict)
			if effect.is_empty():
				continue
			if str(ability_dict.get("trigger", TRIGGER_TURN_END)) != TRIGGER_TURN_END:
				continue
			var star := clampi(int(source.star), 1, 3)
			var amount := amount_for(star, effect)
			var radius := radius_for(star, str(effect.get("pattern", "")), effect)
			if amount <= 0 or radius <= 0:
				continue
			if str(effect.get("stat", "")) != STAT_MAX_HP:
				continue
			if str(effect.get("target", "")) != TARGET_FRIENDLY_NORMAL:
				continue
			var exclude_self := bool(effect.get("exclude_self", true))
			_apply_to_targets(
				events, source, targets, ability_id, star, amount, radius, exclude_self
			)
	return events


static func _apply_to_targets(
	events: Array, source, targets: Array, ability_id: String,
	star: int, amount: int, radius: int, exclude_self: bool
) -> void:
	for target in targets:
		if target == null or not target.is_alive() or bool(target.is_hero):
			continue
		if exclude_self \
			and str(target.battle_unit_id) == str(source.battle_unit_id):
			continue
		var delta: Vector2i = target.pos - source.pos
		if maxi(absi(delta.x), absi(delta.y)) > radius:
			continue
		_apply_amount(target, amount)
		events.append({
			"type": EVENT_HP_AURA_BUFF,
			"side": str(source.side),
			"source_id": str(source.battle_unit_id),
			"ability_id": str(ability_id),
			"star": int(star),
			"amount": int(amount),
			"target_id": str(target.battle_unit_id),
			"target_hp": int(target.hp),
			"target_max_hp": int(target.max_hp),
			"cell": {"col": int(target.pos.x), "row": int(target.pos.y)},
		})


## +N 生命上限与当前生命（不是治疗）；同步写 bonuses["hp"]；法天象地走面板增益。
static func _apply_amount(target, amount: int) -> void:
	if target == null or amount <= 0:
		return
	target.bonuses["hp"] = int(target.bonuses.get("hp", 0)) + amount
	if FatianRulesDataScript.is_active(target):
		FatianRulesDataScript.add_panel_bonus(target, amount, 0)
	else:
		target.max_hp += amount
		target.hp += amount
