class_name GoldCapBonusRules
extends RefCounted

## 肾王被动「补肾」（2026-12-29 用户下单；2026-12-30 被动名改为「补肾」；数据驱动，不按棋子 id 判断）：
## - 触发时机：拥有者自己的回合结束（TURN_END）；只对棋盘上存活的己方棋子，备战席不触发。
## - 判定：按当前星级读取 min_atk_by_star 阈值，比较单位**当前** ATK（含永久/三合/临时加成）。
## - 效果：达到阈值则把「该棋子所属方」的每回合金币上限永久 +bonus_by_star（可累加、无一次性限制）。
## - 多只肾王（含七十二变复制体）各自独立触发、效果叠加；无随机、无 per-turn 上限。
## - 累计存储上限：与联机快照校验上界同值 999（`GOLD_CAP_BONUS_MAX`，超出钳制）；该常量只钳制 bonus 存储值，
##   实际每回合金币总上限由 `EconomyRules.GOLD_CAP_TOTAL_MAX`（999）封顶（2026-12-30 用户确认）。
## - 以下行为为推荐默认、待用户拍板，见 `docs/待确认机制.md §27`（不得视为用户已确认）。
## - 纯逻辑叶子：不碰场景树、输入、网络、文件 IO，不 preload 其它规则；不 preload core/net。

const EFFECT_GOLD_CAP_BONUS := "gold_cap_bonus"
const TRIGGER_TURN_END := "on_turn_end"
## 玩家 gold_cap_bonus 存储值上限；须与 `core/net/match_snapshot_format.gd` 的
## `GOLD_CAP_BONUS_MAX`（=999）保持同步（core/rules 不 preload core/net，独立常量）。
## 只钳制 bonus 累计存储值；实际每回合金币总上限由 `EconomyRules.GOLD_CAP_TOTAL_MAX`（999）封顶。
const GOLD_CAP_BONUS_MAX := 999


## 取被动的 gold_cap_bonus 效果；仅 type=passive 且 effects[] 内 type 匹配才返回，否则空字典。
static func effect_for(ability: Dictionary) -> Dictionary:
	if typeof(ability) != TYPE_DICTIONARY:
		return {}
	if str(ability.get("type", "")) != "passive":
		return {}
	var raw = ability.get("effects", [])
	if not (raw is Array):
		return {}
	for item in (raw as Array):
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var effect: Dictionary = item
		if str(effect.get("type", "")) == EFFECT_GOLD_CAP_BONUS:
			return effect
	return {}


## 该能力是否为金币上限被动（供核心 / UI 复用）。
static func is_gold_cap_bonus_passive(ability: Dictionary) -> bool:
	return not effect_for(ability).is_empty()


## 按星级读取阈值 / 加成表（键 "1"/"2"/"3"；缺失或非法返回 0）。
static func _star_map_value(raw: Variant, star: int) -> int:
	if typeof(raw) != TYPE_DICTIONARY:
		return 0
	var table: Dictionary = raw
	var key := str(clampi(star, 1, 3))
	var value = table.get(key, table.get(clampi(star, 1, 3), 0))
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
		return 0
	return int(value)


## 某星级达到返还金币上限所需的 ATK 阈值；缺失返回 0（判为不满足）。
static func min_atk_for(effect: Dictionary, star: int) -> int:
	return maxi(0, _star_map_value(effect.get("min_atk_by_star", {}), star))


## 某星级达标时每回合结束增加的金币上限；缺失返回 0。
static func bonus_for(effect: Dictionary, star: int) -> int:
	return maxi(0, _star_map_value(effect.get("bonus_by_star", {}), star))


## 当前单位是否满足该效果的阈值：存活且当前 ATK >= 对应星级阈值（阈值必须 >= 1）。
static func qualifies(unit, effect: Dictionary) -> bool:
	if unit == null or not unit.is_alive():
		return false
	var threshold := min_atk_for(effect, int(unit.star))
	if threshold < 1:
		return false
	return int(unit.atk) >= threshold


## 回合结束结算：遍历当前方棋盘单位（entry_seq 顺序、备战席天然不含），
## 对每个拥有该被动的存活单位按当前星级判定并永久累加所属方 gold_cap_bonus。
## 返回公开事件数组（每只达标肾王一条，独立累加、无随机）。
static func resolve_turn_end(state, side: String, abilities: Dictionary) -> Array:
	var events: Array = []
	if state == null or abilities.is_empty():
		return events
	for unit in state.units_by_entry(side):
		if unit == null or not unit.is_alive():
			continue
		for ability_id in unit.abilities:
			var ability = abilities.get(str(ability_id), {})
			if typeof(ability) != TYPE_DICTIONARY:
				continue
			var ability_dict: Dictionary = ability
			if str(ability_dict.get("type", "")) != "passive":
				continue
			var trigger := str(ability_dict.get("trigger", TRIGGER_TURN_END))
			if trigger != TRIGGER_TURN_END:
				continue
			var effect := effect_for(ability_dict)
			if effect.is_empty() or not qualifies(unit, effect):
				continue
			var star := clampi(int(unit.star), 1, 3)
			var bonus := bonus_for(effect, star)
			if bonus <= 0:
				continue
			var player = state.get_player(str(unit.side))
			if player == null:
				continue
			var threshold := min_atk_for(effect, star)
			player.gold_cap_bonus = mini(
				GOLD_CAP_BONUS_MAX, maxi(0, int(player.gold_cap_bonus)) + bonus
			)
			events.append({
				"type": EFFECT_GOLD_CAP_BONUS,
				"side": str(unit.side),
				"unit_id": str(unit.battle_unit_id),
				"ability_id": str(ability_id),
				"star": int(unit.star),
				"atk": int(unit.atk),
				"threshold": threshold,
				"bonus": bonus,
				"gold_cap_bonus": int(player.gold_cap_bonus),
			})
	return events
