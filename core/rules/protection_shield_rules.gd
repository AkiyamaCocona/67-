class_name ProtectionShieldRules
extends RefCounted

## 通用保护罩规则（2026-12-17 用户确认：猴哥 2★ 强化「画地为牢」首个使用者）。
##
## 规则（docs/decisions/0034，用户 2026-12-17 确认；数据驱动，不按强化 id 判断）：
## - 主动强化：消耗数据声明的金币（当前 5 金）与本回合行动；成功才扣金耗行动。
## - 目标：棋盘上任意存活友方棋子（含英雄），全图无射程/视线；不能选自己 /
##   敌方 / 备战席 / 待放置 / 死亡 / 空格；目标已行动、召唤失调、隐身、七十二变
##   变身中均可选（不受隐身影响）。被保护罩保护的单位不能被任何技能选中。
## - 每方每回合最多施放数据声明的次数（当前 1 次，按阵营/玩家计）；
##   即使罩提前结束，本回合也不能再放；下个己方回合开始重置。
## - 每方场上同时最多数据声明的护罩数（当前 1 个），敌方护罩不阻止己方。
## - 护罩只保护目标所在当前格：
##   · 目标无法被任何普攻/技能选中（敌我双方；真视/无视嘲讽不能穿罩）；罩内嘲讽失效；
##   · 目标免疫一切伤害（最终扣血 0；圣盾/减伤不消耗；反伤对罩内为 0）；
##   · 目标可正常行动（移动、普攻、放技能、筋斗云）；自身攻击与加成照常；
##   · 目标离开该格（普通移动/凌空/筋斗云/未来强制位移）、三合、死亡、出售或移除
##     时立即结束；七十二变/变回不换格不算离开；到期/离开后无额外冷却。
## - 持续计时走统一 DurationRules（拥有者=施法方，完整回合数：施放当回合算第 1 回合，
##   N 个己方回合 + N 个对方回合，第 N 次对方回合结束时到期）；普通棋子 5 回合、
##   英雄 2 回合（数据字段 duration_turns / hero_duration_turns）。
## - 施法者死亡/出售/三合/变身挂起不结束护罩；护罩仍算该方释放的罩，继续阻止再放。
## - 护罩不可被打破、驱散或主动取消。
## - 七十二变复制成带画地为牢的猴哥时，复制体拥有该强化并可正常释放（用户 2026-12-18 确认）；
##   变身挂起/变回恢复沿用通用强化规则（`has_enhancement` 判定）。
## - 数据字段真实生效（2026-12-18）：`action_cost`（仅支持 "action"）、
##   `target.selector`（仅支持 "friendly_board_any"）/ `target.global` / `target.exclude_self`、
##   5 个布尔 flags 在施放时写入护罩 payload 并在对应行为判断读取；旧数据 / 快照恢复缺字段
##   时按当前规则默认（action / friendly_board_any / global=true / exclude_self=true / flags=true）。
## - 纯逻辑：不碰场景树、输入、网络、文件 IO。

const ActionRulesScript := preload("res://core/rules/action_rules.gd")
const FatianRulesDataScript := preload("res://core/rules/fatian_rules_data.gd")

const EFFECT_KIND := "protection_shield"
const PHASE_TURN_ACTIONS := "TURN_ACTIONS"
const ACTION_COST_ACTION := "action"
const TARGET_SELECTOR_FRIENDLY_BOARD_ANY := "friendly_board_any"
const SHIELD_FLAGS := [
	"blocks_targeting",
	"immune_to_damage",
	"nullifies_taunt",
	"ends_on_leave_cell",
	"ends_on_merge",
]

const DEFAULT_TURNS := 5
const DEFAULT_HERO_TURNS := 2
const DEFAULT_MAX_PER_SIDE := 1
const DEFAULT_CASTS_PER_TURN := 1
const MAX_TURNS := 12

const ERR_NO_MATCH := "ERR_NO_MATCH"
const ERR_PHASE := "ERR_PHASE"
const ERR_NOT_YOUR_TURN := "ERR_NOT_YOUR_TURN"
const ERR_PENDING_MERGE := "ERR_PENDING_MERGE"
const ERR_PENDING_CHEST := "ERR_PENDING_CHEST"
const ERR_NO_CASTER := "ERR_NO_CASTER"
const ERR_NO_EFFECT := "ERR_NO_EFFECT"
const ERR_CANNOT_ACT := "ERR_CANNOT_ACT"
const ERR_NOT_ENOUGH_GOLD := "ERR_NOT_ENOUGH_GOLD"
const ERR_ALREADY_USED := "ERR_ALREADY_USED"
const ERR_SHIELD_EXISTS := "ERR_SHIELD_EXISTS"
const ERR_NO_TARGET := "ERR_NO_TARGET"
const ERR_INVALID_TARGET := "ERR_INVALID_TARGET"


## 数据里是否有 protection_shield 效果；带则返回效果字典，否则空。
static func shield_effect(ability: Dictionary) -> Dictionary:
	if ability.is_empty() or typeof(ability) != TYPE_DICTIONARY:
		return {}
	var effects = ability.get("effects", [])
	if typeof(effects) != TYPE_ARRAY:
		return {}
	for effect in effects:
		if typeof(effect) == TYPE_DICTIONARY \
			and str((effect as Dictionary).get("type", "")) == EFFECT_KIND:
			return effect
	return {}


static func is_shield_ability(ability: Dictionary) -> bool:
	return not shield_effect(ability).is_empty()


## 目标对应的护罩完整回合数：普通棋子 duration_turns（默认 5）；
## 英雄 hero_duration_turns（默认 2）。
static func turns_for(ability: Dictionary, target = null) -> int:
	var effect := shield_effect(ability)
	if effect.is_empty():
		return 0
	var is_hero := target != null and bool(target.is_hero)
	var turns := DEFAULT_HERO_TURNS if is_hero else DEFAULT_TURNS
	if is_hero:
		if effect.has("hero_duration_turns"):
			turns = int(effect.get("hero_duration_turns", DEFAULT_HERO_TURNS))
	else:
		if effect.has("duration_turns"):
			turns = int(effect.get("duration_turns", DEFAULT_TURNS))
	return clampi(turns, 1, MAX_TURNS)


## 每方同时最多护罩数（默认 1）。
static func max_per_side(ability: Dictionary) -> int:
	var effect := shield_effect(ability)
	if effect.is_empty():
		return 0
	return maxi(1, int(effect.get("max_per_side", DEFAULT_MAX_PER_SIDE)))


## 每方每回合最多施放次数（默认 1）。
static func casts_per_turn(ability: Dictionary) -> int:
	var effect := shield_effect(ability)
	if effect.is_empty():
		return 0
	return maxi(1, int(effect.get("casts_per_turn", DEFAULT_CASTS_PER_TURN)))


## 数据里的 action_cost（缺省按 "action" 兼容旧/最小数据）。
## 保护罩是消耗行动的强化；仅支持 "action"，其它值在 check 中拒绝。
static func action_cost_for(ability: Dictionary) -> String:
	var raw := str(ability.get("action_cost", ACTION_COST_ACTION))
	return ACTION_COST_ACTION if raw == "" else raw


static func is_supported_action_cost(ability: Dictionary) -> bool:
	return action_cost_for(ability) == ACTION_COST_ACTION


## 数据里的目标配置：selector / global / exclude_self。
static func _target_config(ability: Dictionary) -> Dictionary:
	var value = ability.get("target", {})
	return value if typeof(value) == TYPE_DICTIONARY else {}


## 目标选择器（缺省 "friendly_board_any" 兼容旧/最小数据）。
static func target_selector(ability: Dictionary) -> String:
	var selector := str(_target_config(ability).get("selector", ""))
	return TARGET_SELECTOR_FRIENDLY_BOARD_ANY if selector == "" else selector


## 是否全图（当前仅支持全图，无射程/视线；缺省 true）。
static func is_global_target(ability: Dictionary) -> bool:
	return bool(_target_config(ability).get("global", true))


## 是否排除施法者自己（缺省 true）。
static func excludes_self(ability: Dictionary) -> bool:
	return bool(_target_config(ability).get("exclude_self", true))


## 读取数据/效果/护罩 payload 中的布尔字段；缺省返回 default_value（旧数据/恢复默认 true）。
static func flag_value(data: Variant, key: String, default_value := true) -> bool:
	if typeof(data) != TYPE_DICTIONARY:
		return default_value
	var dict: Dictionary = data
	if not dict.has(key):
		return default_value
	var value = dict[key]
	if typeof(value) == TYPE_BOOL:
		return bool(value)
	if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
		return int(value) != 0
	return default_value


## 当前行动方能否准备释放（不要求目标）；返回 "" 或错误码。
static func check(state, caster, ability: Dictionary) -> String:
	if state == null:
		return ERR_NO_MATCH
	if not is_shield_ability(ability):
		return ERR_NO_EFFECT
	if not is_supported_action_cost(ability):
		return ERR_NO_EFFECT
	if state.is_match_over() or state.phase != PHASE_TURN_ACTIONS:
		return ERR_PHASE
	if state.is_pending_merge():
		return ERR_PENDING_MERGE
	if state.is_pending_chest():
		return ERR_PENDING_CHEST
	if caster == null or not caster.is_alive():
		return ERR_NO_CASTER
	if bool(caster.is_hero):
		return ERR_NO_CASTER
	if str(caster.side) != str(state.active_side):
		return ERR_NOT_YOUR_TURN
	var enhancement_id := str(ability.get("id", ""))
	if enhancement_id != "" and not caster.has_enhancement(enhancement_id):
		return ERR_NO_EFFECT
	var player = state.get_player(str(caster.side))
	if player == null:
		return ERR_NOT_YOUR_TURN
	# 每方场上同时最多 N 个护罩（敌方护罩不阻止己方）。
	if active_shields_of_side(state, str(caster.side)).size() >= max_per_side(ability):
		return ERR_SHIELD_EXISTS
	# 每方每回合最多施放 N 次；罩提前结束也不返还本次次数。
	if side_casts_this_turn(state, str(caster.side)) >= casts_per_turn(ability):
		return ERR_ALREADY_USED
	# 消耗行动（数据 action_cost == "action"）：召唤失调（先攻词条除外）/ 已行动 /
	# 独立额度（三头六臂）技能额度已用由 ActionRules 拒绝；冻结/眩晕（N16）实装后在 ActionRules 预留。
	if action_cost_for(ability) == ACTION_COST_ACTION \
		and not ActionRulesScript.can_use_action_skill(caster):
		return ERR_CANNOT_ACT
	if int(player.gold) < maxi(0, int(ability.get("gold_cost", 0))):
		return ERR_NOT_ENOUGH_GOLD
	return ""


static func can_cast(state, caster, ability: Dictionary) -> bool:
	return check(state, caster, ability) == ""


## 目标是否合法：棋盘上存活友方棋子（含英雄），全图；不能选自己，
## 不能选被护罩保护的单位。已行动/召唤失调/隐身/七十二变变身中均可选。
static func can_target(state, caster, target, ability: Dictionary) -> bool:
	if state == null or caster == null or target == null:
		return false
	if not target.is_alive():
		return false
	if check(state, caster, ability) != "":
		return false
	# 目标筛选读取数据：当前仅支持 friendly_board_any + 全图；其它配置拒绝/不支持。
	if target_selector(ability) != TARGET_SELECTOR_FRIENDLY_BOARD_ANY:
		return false
	if not is_global_target(ability):
		return false
	if excludes_self(ability) and (target == caster \
		or str(target.battle_unit_id) == str(caster.battle_unit_id)):
		return false
	if str(target.side) != str(caster.side):
		return false
	# B9：画地为牢无法选法天象地猴哥为目标（3×3 即状态标识，形态期间不可套罩）。
	if FatianRulesDataScript.is_active(target):
		return false
	if state.board == null \
		or state.board.unit_at(target.pos) != str(target.battle_unit_id):
		return false
	if blocks_targeting(target):
		return false
	return true


## 当前合法友方目标：cell -> unit_id（全图）。
static func targets(state, caster, ability: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	if state == null or caster == null or state.board == null:
		return result
	if check(state, caster, ability) != "":
		return result
	var units: Array = state.units_by_entry(str(caster.side)) \
		if state.has_method("units_by_entry") else state.get_units()
	for unit in units:
		if unit == null:
			continue
		if can_target(state, caster, unit, ability):
			result[unit.pos] = unit.battle_unit_id
	return result


static func can_use(state, caster, ability: Dictionary) -> bool:
	return check(state, caster, ability) == "" and not targets(state, caster, ability).is_empty()


## 带目标的完整校验；返回 "" 或错误码。
static func check_target(
	state, caster, ability: Dictionary, target_id: String
) -> String:
	var code := check(state, caster, ability)
	if code != "":
		return code
	if target_id == "":
		return ERR_NO_TARGET
	var target = state.find_unit(target_id)
	if target == null:
		return ERR_NO_TARGET
	if not can_target(state, caster, target, ability):
		return ERR_INVALID_TARGET
	return ""


## 施放画地为牢：扣金、消耗行动、记入本回合施放次数、在目标上注册护罩持续效果。
static func apply(
	state, caster_id: String, target_id: String, ability: Dictionary
) -> Dictionary:
	if state == null:
		return fail(ERR_NO_MATCH)
	var caster = state.find_unit(caster_id)
	var code := check_target(state, caster, ability, target_id)
	if code != "":
		return fail(code)
	var target = state.find_unit(target_id)
	var player = state.get_player(str(caster.side))
	if player == null:
		return fail(ERR_NOT_YOUR_TURN)

	var enhancement_id := str(ability.get("id", ""))
	var gold_cost := maxi(0, int(ability.get("gold_cost", 0)))
	var turns := turns_for(ability, target)
	var side := str(caster.side)
	var payload := {
		"caster_id": caster_id,
		"caster_side": side,
		"target_id": target_id,
		"cell": target.pos,
		"max_turns": turns,
		"is_hero_shield": bool(target.is_hero),
		"enhancement_id": enhancement_id,
	}
	# 5 个布尔 flags 写入护罩 payload，由对应行为判断读取（旧数据/恢复缺字段默认 true）。
	var ability_effect := shield_effect(ability)
	for key in SHIELD_FLAGS:
		payload[key] = flag_value(ability_effect, key, true)
	var effect: Dictionary = target.add_timed_effect(EFFECT_KIND, side, turns, payload)
	player.gold = maxi(0, int(player.gold) - gold_cost)
	player.protection_shield_casts_this_turn = \
		int(player.protection_shield_casts_this_turn) + 1
	if action_cost_for(ability) == ACTION_COST_ACTION:
		caster.mark_action_skill_used()

	var info := public_info(target, effect)
	var event := {
		"type": "shield_cast",
		"caster_id": caster_id,
		"enhancement_id": enhancement_id,
		"target_id": target_id,
		"target_cell": target.pos,
		"side": side,
		"owner_side": side,
		"target_side": str(target.side),
		"remaining_turns": turns,
		"max_turns": turns,
		"is_hero_shield": bool(target.is_hero),
		"effect_id": int(effect.get("id", -1)),
	}
	record_events(state, [event])
	return {
		"ok": true,
		"error_code": "",
		"caster_id": caster_id,
		"enhancement_id": enhancement_id,
		"target_id": target_id,
		"target_cell": target.pos,
		"side": side,
		"remaining_turns": turns,
		"max_turns": turns,
		"is_hero_shield": bool(target.is_hero),
		"effect_id": int(effect.get("id", -1)),
		"shield": info,
		"events": [event],
	}


## 某单位是否处于护罩内（只读单位自身持续效果；被挂起的条目不算）。
static func is_shielded(unit) -> bool:
	if unit == null or not unit.has_method("has_protection_shield"):
		return false
	return bool(unit.has_protection_shield())


## 读取活跃护罩的 payload 布尔字段；无护罩返回 false。
static func _unit_flag(unit, key: String, default_value := true) -> bool:
	var effect := _active_effect(unit)
	if effect.is_empty():
		return false
	return flag_value(effect.get("payload", {}), key, default_value)


static func _active_effect(unit) -> Dictionary:
	if unit == null or not unit.has_method("protection_shield_effect"):
		return {}
	var value = unit.protection_shield_effect()
	return value if typeof(value) == TYPE_DICTIONARY else {}


## 能否被普攻/技能选中：读取 payload.blocks_targeting（缺省 true）；
## 护罩内一律不能被选中（敌我双方；真视等不能穿）。
static func blocks_targeting(target) -> bool:
	if not is_shielded(target):
		return false
	return _unit_flag(target, "blocks_targeting", true)


## 是否免疫伤害：读取 payload.immune_to_damage（缺省 true；护罩内一切最终扣血 0）。
static func blocks_damage(target) -> bool:
	if not is_shielded(target):
		return false
	return _unit_flag(target, "immune_to_damage", true)


## 罩内嘲讽是否失效：读取 payload.nullifies_taunt（缺省 true）。
static func nullifies_taunt(unit) -> bool:
	if not is_shielded(unit):
		return false
	return _unit_flag(unit, "nullifies_taunt", true)


## 某方本回合已施放的护罩次数（回合开始重置）。
static func side_casts_this_turn(state, side: String) -> int:
	if state == null:
		return 0
	var player = state.get_player(side)
	if player == null:
		return 0
	return maxi(0, int(player.protection_shield_casts_this_turn))


## 某单位当前的护罩公开信息；没有返回空字典。
static func public_info(unit, effect: Dictionary) -> Dictionary:
	if unit == null or effect == null or typeof(effect) != TYPE_DICTIONARY \
		or (effect as Dictionary).is_empty():
		return {}
	var payload_raw = effect.get("payload", {})
	var payload: Dictionary = payload_raw if typeof(payload_raw) == TYPE_DICTIONARY else {}
	var owner_side := str(effect.get("owner_side", payload.get("caster_side", unit.side)))
	var remaining := int(effect.get("remaining_turns", 0))
	var max_turns := maxi(remaining, int(payload.get("max_turns", remaining)))
	var cell_raw = payload.get("cell", unit.pos)
	var cell: Vector2i = cell_raw if typeof(cell_raw) == TYPE_VECTOR2I else unit.pos
	# ends_on_leave_cell=true（默认）为绑格护罩；false 时护罩随单位所在格。
	if not flag_value(payload, "ends_on_leave_cell", true):
		cell = unit.pos
	return {
		"caster_id": str(payload.get("caster_id", "")),
		"side": owner_side,
		"owner_side": owner_side,
		"target_id": str(unit.battle_unit_id),
		"target_side": str(unit.side),
		"cell": cell,
		"remaining_turns": remaining,
		"max_turns": max_turns,
		"is_hero_shield": bool(payload.get("is_hero_shield", bool(unit.is_hero))),
		"enhancement_id": str(payload.get("enhancement_id", "")),
		"effect_id": int(effect.get("id", -1)),
	}


## 某方当前所有活跃护罩（按单位入场顺序，公开可序列化字段）。
static func active_shields_of_side(state, side: String) -> Array:
	var result: Array = []
	if state == null or side == "":
		return result
	for unit in _iter_units(state):
		if not _unit_shield_scan_valid(state, unit):
			continue
		for effect in unit.timed_effects:
			if not _effect_active(effect):
				continue
			if str(effect.get("owner_side", "")) != side:
				continue
			result.append(public_info(unit, effect))
	return result


## 某方当前活跃护罩（每方最多 1 个；没有返回空字典）。
static func active_shield(state, side: String) -> Dictionary:
	var shields := active_shields_of_side(state, side)
	if shields.is_empty():
		return {}
	return shields[0]


## 双方当前所有活跃护罩（公开可序列化字段数组；按单位入场顺序）。
static func all_active_shields(state) -> Array:
	var result: Array = []
	if state == null:
		return result
	for unit in _iter_units(state):
		if not _unit_shield_scan_valid(state, unit):
			continue
		for effect in unit.timed_effects:
			if not _effect_active(effect):
				continue
			result.append(public_info(unit, effect))
	return result


## 某单位当前的护罩公开信息；没有返回空字典。
static func active_shield_on(state, unit) -> Dictionary:
	if not _unit_shield_scan_valid(state, unit):
		return {}
	for effect in unit.timed_effects:
		if _effect_active(effect):
			return public_info(unit, effect)
	return {}


## 快照恢复：按公开信息把护罩挂回目标单位（原有则失败）。
## info 字段与 active_shield(s) 输出相同；每回合施放次数由调用方另行恢复。
static func restore_shield(state, info: Dictionary) -> bool:
	if state == null or info.is_empty():
		return false
	var target_id := str(info.get("target_id", ""))
	if target_id == "":
		return false
	var target = state.find_unit(target_id)
	if target == null or not target.is_alive():
		return false
	if is_shielded(target):
		return false
	var side := str(info.get("side", info.get("owner_side", "")))
	if side == "":
		return false
	var remaining := maxi(0, int(info.get("remaining_turns", 0)))
	if remaining <= 0:
		return false
	var max_turns := maxi(remaining, int(info.get("max_turns", remaining)))
	var payload := {
		"caster_id": str(info.get("caster_id", "")),
		"caster_side": side,
		"target_id": target_id,
		"cell": target.pos,
		"max_turns": max_turns,
		"is_hero_shield": bool(info.get("is_hero_shield", bool(target.is_hero))),
		"enhancement_id": str(info.get("enhancement_id", "")),
	}
	# 快照 format 20 不携带 flags；恢复缺字段默认 true，与当前规则一致。
	for key in SHIELD_FLAGS:
		payload[key] = flag_value(info, key, true)
	target.add_timed_effect(EFFECT_KIND, side, remaining, payload)
	return true


## 立即结束某个单位身上的护罩（离开/三合/出售/死亡/移除等）；返回结束事件数组。
static func end_shield_on_unit(state, unit, reason := "ended") -> Array:
	var events: Array = []
	if unit == null:
		return events
	var remove_ids: Array = []
	for effect in unit.timed_effects:
		if typeof(effect) != TYPE_DICTIONARY:
			continue
		if str(effect.get("kind", "")) != EFFECT_KIND:
			continue
		events.append(end_event(unit, effect, reason))
		remove_ids.append(int(effect.get("id", -1)))
	for effect_id in remove_ids:
		unit.remove_timed_effect_by_id(effect_id)
	if state != null and not events.is_empty():
		record_events(state, events)
	return events


## 单位换格后调用：离开了原格且 payload.ends_on_leave_cell（缺省 true）时结束护罩
## （普通移动/凌空/筋斗云/强制位移共用）。
static func end_on_leave_cell(state, unit, from_cell: Vector2i, reason := "moved") -> Array:
	if unit == null:
		return []
	if unit.pos == from_cell:
		return []
	if _active_effect(unit).is_empty():
		return []
	if not _unit_flag(unit, "ends_on_leave_cell", true):
		return []
	return end_shield_on_unit(state, unit, reason)


## 三合入口：读取 payload.ends_on_merge（缺省 true）；为 true 时立即结束护罩。
static func end_on_merge(state, unit) -> Array:
	if _active_effect(unit).is_empty():
		return []
	if not _unit_flag(unit, "ends_on_merge", true):
		return []
	return end_shield_on_unit(state, unit, "merged")


## 护罩统一的结束事件（供 DurationRules 到期 / 各移除入口共用）。
static func end_event(unit, effect: Dictionary, reason: String) -> Dictionary:
	var payload_raw = effect.get("payload", {})
	var payload: Dictionary = payload_raw if typeof(payload_raw) == TYPE_DICTIONARY else {}
	var owner_side := str(effect.get("owner_side", payload.get("caster_side", "")))
	var cell_raw = payload.get("cell", unit.pos if unit != null else Vector2i.ZERO)
	var cell: Vector2i = cell_raw if typeof(cell_raw) == TYPE_VECTOR2I \
		else (unit.pos if unit != null else Vector2i.ZERO)
	if not flag_value(payload, "ends_on_leave_cell", true) and unit != null:
		cell = unit.pos
	return {
		"type": "shield_ended",
		"target_id": str(unit.battle_unit_id) if unit != null else "",
		"unit_id": str(unit.battle_unit_id) if unit != null else "",
		"caster_id": str(payload.get("caster_id", "")),
		"side": owner_side,
		"owner_side": owner_side,
		"cell": cell,
		"remaining_turns": 0,
		"max_turns": int(payload.get("max_turns", 0)),
		"is_hero_shield": bool(payload.get("is_hero_shield", unit != null and bool(unit.is_hero))),
		"enhancement_id": str(payload.get("enhancement_id", "")),
		"reason": reason,
	}


## 持续效果合法性：目标存活、仍在原格且仍占该格；否则返回原因，合法返回 ""。
static func shield_invalid_reason(state, unit, effect: Dictionary) -> String:
	if unit == null or not unit.is_alive():
		return "target_died"
	if state == null or state.board == null:
		return ""
	var payload_raw = effect.get("payload", {})
	var payload: Dictionary = payload_raw if typeof(payload_raw) == TYPE_DICTIONARY else {}
	var cell_raw = payload.get("cell", unit.pos)
	var cell: Vector2i = cell_raw if typeof(cell_raw) == TYPE_VECTOR2I else unit.pos
	if unit.pos != cell and flag_value(payload, "ends_on_leave_cell", true):
		return "left_cell"
	if state.board.unit_at(unit.pos) != str(unit.battle_unit_id):
		return "removed"
	return ""


## 写入最近一次护罩事件（公开；供联机快照/表现层使用，不改变规则）。
static func record_events(state, events: Array) -> void:
	if state == null or events.is_empty():
		return
	state.shield_events = events.duplicate(true)
	state.shield_seq = int(state.shield_seq) + 1


static func fail(error_code: String) -> Dictionary:
	return {
		"ok": false,
		"error_code": error_code,
		"events": [],
	}


static func _iter_units(state) -> Array:
	if state == null:
		return []
	if state.has_method("units_by_entry"):
		return state.units_by_entry()
	if state.has_method("get_units"):
		return state.get_units()
	return []


static func _unit_shield_scan_valid(state, unit) -> bool:
	if unit == null or not unit.is_alive():
		return false
	if state == null or state.board == null:
		return false
	return state.board.unit_at(unit.pos) == str(unit.battle_unit_id)


static func _effect_active(effect: Variant) -> bool:
	if typeof(effect) != TYPE_DICTIONARY:
		return false
	var data: Dictionary = effect
	if str(data.get("kind", "")) != EFFECT_KIND:
		return false
	if bool(data.get("suspended", false)):
		return false
	return int(data.get("remaining_turns", 0)) > 0
