class_name TurnStartRules
extends RefCounted

## 己方回合开始被动（数据驱动，不按棋子 / 技能 id 判断）：
## - 胖子「减肥」self_damage_temp_gold（推荐默认，待用户拍板；见 docs/待确认机制.md）：
##   * type="passive" + trigger="on_turn_start"；仅棋盘存活单位（备战席不在 units_by_entry 内）。
##   * 回合开始（MatchFlow.begin_turn：状态重置 → 身外化身自动移动 → 金币重置之后）触发。
##   * 原子步骤：直接扣 unit.hp -= hp_cost（不是伤害：不走 take_damage / 护罩 / 圣盾 /
##     减伤 / 金刚不坏 / 闪避 / 毫毛 / 荆棘 / 反击 / 受击管线；护罩内照常扣血）。
##     hp <= 0 置 pending_death=true（不立即移除、不中断遍历）；同一原子步骤内仍给
##     player.gold 与 player.temp_turn_gold 加 gold_gain（即使因此死亡也照常获得金币）。
##   * 临时金币：只在本回合有效、不参与每回合金币上限、不封顶 999；结束方回合结束时
##     clear_temp_gold() 扣回。显示的金币数包含临时金币。
##   * 事件 self_damage_gold（恰好 13 字段）；返回数组由 MatchFlow 追加进
##     state.turn_start_events（全量累积，seq == size）。
## - 纯逻辑叶子：不碰场景树 / 输入 / 网络 / 文件 IO / 随机，不 preload 其它规则。

const EFFECT_SELF_DAMAGE_TEMP_GOLD := "self_damage_temp_gold"
const TRIGGER_TURN_START := "on_turn_start"
const EVENT_SELF_DAMAGE_GOLD := "self_damage_gold"
const EVENT_FIELDS := [
	"type", "side", "unit_id", "ability_id", "star", "hp_cost",
	"hp_before", "hp_after", "gold_gain", "gold_after", "temp_gold_after",
	"cell", "died",
]


static func effect_for(ability: Dictionary) -> Dictionary:
	if typeof(ability) != TYPE_DICTIONARY:
		return {}
	if str(ability.get("type", "")) != "passive":
		return {}
	var raw = ability.get("effects", [])
	if typeof(raw) != TYPE_ARRAY:
		return {}
	for item in raw:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		if str((item as Dictionary).get("type", "")) == EFFECT_SELF_DAMAGE_TEMP_GOLD:
			return item
	return {}


static func _star_map_value(raw: Variant, star: int) -> int:
	if typeof(raw) != TYPE_DICTIONARY:
		return 0
	var table: Dictionary = raw
	var key := str(clampi(star, 1, 3))
	var value = table.get(key, table.get(clampi(star, 1, 3), 0))
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
		return 0
	if float(value) != floor(float(value)):
		return 0
	return int(value)


## 回合开始结算：遍历当前方棋盘存活单位（entry_seq 顺序），返回 self_damage_gold 事件数组。
static func resolve_turn_start(state, side: String, abilities: Dictionary) -> Array:
	var events: Array = []
	if state == null or abilities.is_empty():
		return events
	var player = state.get_player(side)
	if player == null:
		return events
	for unit in state.units_by_entry(side):
		if unit == null or not unit.is_alive():
			continue
		for ability_id in unit.abilities:
			var raw = abilities.get(str(ability_id), null)
			if typeof(raw) != TYPE_DICTIONARY:
				continue
			_resolve_ability(events, player, unit, str(ability_id), raw)
	return events


static func _resolve_ability(
	events: Array, player, unit, ability_id: String, ability: Dictionary
) -> void:
	if str(ability.get("type", "")) != "passive":
		return
	if str(ability.get("trigger", "")) != TRIGGER_TURN_START:
		return
	var effect := effect_for(ability)
	if effect.is_empty():
		return
	var star := clampi(int(unit.star), 1, 3)
	var hp_cost := _star_map_value(effect.get("hp_cost_by_star", {}), star)
	var gold_gain := _star_map_value(effect.get("gold_by_star", {}), star)
	if hp_cost <= 0 or gold_gain <= 0:
		return
	var hp_before := int(unit.hp)
	unit.hp = hp_before - hp_cost
	var hp_after := int(unit.hp)
	var died := hp_after <= 0
	if died:
		unit.pending_death = true
	player.gold = maxi(0, int(player.gold)) + gold_gain
	player.temp_turn_gold = maxi(0, int(player.temp_turn_gold)) + gold_gain
	events.append({
		"type": EVENT_SELF_DAMAGE_GOLD,
		"side": str(unit.side),
		"unit_id": str(unit.battle_unit_id),
		"ability_id": ability_id,
		"star": int(unit.star),
		"hp_cost": int(hp_cost),
		"hp_before": int(hp_before),
		"hp_after": int(hp_after),
		"gold_gain": int(gold_gain),
		"gold_after": int(player.gold),
		"temp_gold_after": int(player.temp_turn_gold),
		"cell": {"col": int(unit.pos.x), "row": int(unit.pos.y)},
		"died": bool(died),
	})


## 结束方回合结束时清掉临时金币（不参与上限 / 不结转）。
static func clear_temp_gold(player) -> void:
	if player == null:
		return
	var temp := maxi(0, int(player.temp_turn_gold))
	player.gold = maxi(0, int(player.gold) - temp)
	player.temp_turn_gold = 0


## 全量累积公开事件：state.turn_start_events / state.turn_start_seq。
static func record_events(state, events: Array) -> void:
	if state == null or events.is_empty():
		return
	if not ("turn_start_events" in state):
		return
	var all: Array = state.turn_start_events
	for event in events:
		all.append(event)
	state.turn_start_events = all
	state.turn_start_seq = all.size()
