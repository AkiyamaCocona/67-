class_name ImmobilizeRules
extends RefCounted

## 通用定身规则（2026-12-18 用户确认：猴哥 2★ 强化「定身术」首个使用者）。
##
## 规则（docs/decisions/0036，数据驱动，不按强化 id 判断）：
## - 主动强化：消耗数据声明的金币（当前 3 金）与本回合行动；成功才扣金耗行动。
## - 每方每回合至多施放 1 次（按 PlayerState 计，不按猴哥个体）。
## - 施法者：棋盘存活、可行动；隐身可放且不破隐；召唤失调 / 冻结按通用规则；
##   七十二变按当前形态是否拥有该强化判定；施法者自身被定身不能放。
## - 目标：棋盘上存活敌方单位（含英雄），全图无射程 / 视线；隐身目标需火眼金睛
##   真视；护罩内目标不可选；备战席 / 三合待放置 / 空格排除。目标已行动 /
##   召唤失调 / 变身中 / 已被定身都可选。
## - 效果：目标在紧接着的下一个完整回合无法行动（由 payload.blocks 驱动四类：
##   move / attack / action_skill / free_skill，缺省全封锁），该回合结束后恢复。
## - 连续限制：按 unit_id + 施法方相邻己方回合（跨度读 consecutive_turns，
##   缺省 1）；三合 / 出售 / 死亡重上 / 重赛重置记录；七十二变不重置。
## - 时长：统一 DurationRules（owner_side = 施法方，完整 1 回合，目标方回合结束到期）。
## - 状态只存目标 BattleUnit.timed_effects 的 kind="immobilize"，不新增持久字段；
##   三合结果（新 unit_id）不继承。
## - 纯逻辑：不碰场景树、输入、网络、随机、文件 IO。
## 数据读取 / 事件构造细项在叶子模块 ImmobilizeRulesData，公共 API 签名不变。

const ActionRulesScript := preload("res://core/rules/action_rules.gd")
const StealthRulesScript := preload("res://core/rules/stealth_rules.gd")
const ProtectionShieldRulesScript := preload("res://core/rules/protection_shield_rules.gd")
const DataScript := preload("res://core/rules/immobilize_rules_data.gd")
const StatusSealRulesScript := preload("res://core/rules/status_seal_rules.gd")
const TargetConfusionRulesScript := preload("res://core/rules/target_confusion_rules.gd")
const TargetConfusionRulesDataScript := preload("res://core/rules/target_confusion_rules_data.gd")

const EFFECT_KIND := DataScript.EFFECT_KIND
const PHASE_TURN_ACTIONS := DataScript.PHASE_TURN_ACTIONS
const ACTION_COST_ACTION := DataScript.ACTION_COST_ACTION
const TARGET_SELECTOR_ENEMY_BOARD_ANY := DataScript.TARGET_SELECTOR_ENEMY_BOARD_ANY
const DEFAULT_BLOCKS := DataScript.DEFAULT_BLOCKS
const DEFAULT_TURNS := DataScript.DEFAULT_TURNS
const MAX_TURNS := DataScript.MAX_TURNS

const ERR_NO_MATCH := DataScript.ERR_NO_MATCH
const ERR_PHASE := DataScript.ERR_PHASE
const ERR_NOT_YOUR_TURN := DataScript.ERR_NOT_YOUR_TURN
const ERR_PENDING_MERGE := DataScript.ERR_PENDING_MERGE
const ERR_PENDING_CHEST := DataScript.ERR_PENDING_CHEST
const ERR_NO_CASTER := DataScript.ERR_NO_CASTER
const ERR_NO_EFFECT := DataScript.ERR_NO_EFFECT
const ERR_CANNOT_ACT := DataScript.ERR_CANNOT_ACT
const ERR_NOT_ENOUGH_GOLD := DataScript.ERR_NOT_ENOUGH_GOLD
const ERR_ALREADY_USED := DataScript.ERR_ALREADY_USED
const ERR_CONSECUTIVE_TARGET := DataScript.ERR_CONSECUTIVE_TARGET
const ERR_NO_TARGET := DataScript.ERR_NO_TARGET
const ERR_INVALID_TARGET := DataScript.ERR_INVALID_TARGET


# --- 数据读取（委托叶子模块，保持公共 API 不变） ---

static func immobilize_effect(ability: Dictionary) -> Dictionary:
	return DataScript.immobilize_effect(ability)


static func is_immobilize_ability(ability: Dictionary) -> bool:
	return DataScript.is_immobilize_ability(ability)


static func turns_for(ability: Dictionary) -> int:
	return DataScript.turns_for(ability)


static func action_cost_for(ability: Dictionary) -> String:
	return DataScript.action_cost_for(ability)


static func is_supported_action_cost(ability: Dictionary) -> bool:
	return DataScript.is_supported_action_cost(ability)


static func target_selector(ability: Dictionary) -> String:
	return DataScript.target_selector(ability)


static func is_global_target(ability: Dictionary) -> bool:
	return DataScript.is_global_target(ability)


static func include_hero(ability: Dictionary) -> bool:
	return DataScript.include_hero(ability)


static func blocks_for(data: Variant) -> Array:
	return DataScript.blocks_for(data)


## 当前行动方能否准备释放（不要求目标）；返回 "" 或错误码。
static func check(state, caster, ability: Dictionary) -> String:
	if state == null:
		return ERR_NO_MATCH
	if not is_immobilize_ability(ability):
		return ERR_NO_EFFECT
	if not is_supported_action_cost(ability):
		return ERR_NO_EFFECT
	if target_selector(ability) != TARGET_SELECTOR_ENEMY_BOARD_ANY \
		or not is_global_target(ability):
		return ERR_NO_EFFECT
	if state.is_match_over() or state.phase != PHASE_TURN_ACTIONS:
		return ERR_PHASE
	if state.is_pending_merge():
		return ERR_PENDING_MERGE
	if state.is_pending_chest():
		return ERR_PENDING_CHEST
	if caster == null or not caster.is_alive() or bool(caster.is_hero):
		return ERR_NO_CASTER
	if str(caster.side) != str(state.active_side):
		return ERR_NOT_YOUR_TURN
	var enhancement_id := str(ability.get("id", ""))
	if enhancement_id != "" and not caster.has_enhancement(enhancement_id):
		return ERR_NO_EFFECT
	var player = state.get_player(str(caster.side))
	if player == null:
		return ERR_NOT_YOUR_TURN
	var cur := int(player.own_turn_index)
	var last_index := int(player.last_immobilized_turn_index)
	# own_turn_index 从 1 起；0 表示尚未开始任何己方回合（测试/最小状态），不拦。
	# 目标消失只清 last_id、保留 last_index，因此本回合仍拦「已施放」。
	if last_index > 0 and last_index == cur:
		return ERR_ALREADY_USED
	if not ActionRulesScript.can_use_action_skill(caster):
		return ERR_CANNOT_ACT
	if int(player.gold) < maxi(0, int(ability.get("gold_cost", 0))):
		return ERR_NOT_ENOUGH_GOLD
	return ""


static func can_cast(state, caster, ability: Dictionary) -> bool:
	return check(state, caster, ability) == ""


## 单位当前是否处于定身（只读自身持续效果；挂起条目不算）。
static func is_immobilized(unit) -> bool:
	if unit == null or not unit.has_method("has_timed_effect"):
		return false
	return bool(unit.has_timed_effect(EFFECT_KIND))


## 单位当前定身剩余完整回合数；没有返回 0。
static func immobilized_turns(unit) -> int:
	if unit == null or not unit.has_method("get_timed_effect"):
		return 0
	var effect = unit.get_timed_effect(EFFECT_KIND)
	if typeof(effect) != TYPE_DICTIONARY or (effect as Dictionary).is_empty():
		return 0
	return maxi(0, int((effect as Dictionary).get("remaining_turns", 0)))


## 定身是否封锁某一行动类别（读 payload.blocks，缺省全封锁）。
static func blocks(unit, category: String) -> bool:
	if category == "" or not is_immobilized(unit):
		return false
	var effect = unit.get_timed_effect(EFFECT_KIND)
	if typeof(effect) != TYPE_DICTIONARY:
		return true
	return blocks_for((effect as Dictionary).get("payload", {})).has(category)


## 目标是否合法：棋盘上存活敌方单位（含英雄），全图；隐身需真视、护罩内不可选。
## 已行动 / 召唤失调 / 变身中 / 已被定身的目标都可选。
static func can_target(state, caster, target, ability: Dictionary) -> bool:
	if state == null or caster == null or target == null or not target.is_alive():
		return false
	if check(state, caster, ability) != "":
		return false
	if target_selector(ability) != TARGET_SELECTOR_ENEMY_BOARD_ANY:
		return false
	if not is_global_target(ability):
		return false
	if str(target.side) == str(caster.side):
		return false
	if bool(target.is_hero) and not include_hero(ability):
		return false
	if state.board == null or state.board.unit_at(target.pos) != str(target.battle_unit_id):
		return false
	if ProtectionShieldRulesScript.blocks_targeting(target):
		return false
	if StealthRulesScript.blocks_targeting(str(caster.side), target, caster):
		return false
	return true


## 当前合法目标：cell -> unit_id（全图）。
static func targets(state, caster, ability: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	if state == null or caster == null or state.board == null:
		return result
	if check(state, caster, ability) != "":
		return result
	for unit in state.units_by_entry():
		if unit != null and can_target(state, caster, unit, ability):
			result[unit.pos] = unit.battle_unit_id
	return result


static func can_use(state, caster, ability: Dictionary) -> bool:
	return check(state, caster, ability) == "" and not targets(state, caster, ability).is_empty()


## 带目标的完整校验；返回 "" 或错误码。跨度由 effect.consecutive_turns 驱动。
static func check_target(state, caster, ability: Dictionary, target_id: String) -> String:
	var code := check(state, caster, ability)
	if code != "":
		return code
	if target_id == "":
		return ERR_NO_TARGET
	var target = state.find_unit(target_id)
	if target == null:
		return ERR_NO_TARGET
	var player = state.get_player(str(caster.side))
	if player != null:
		var last_id := str(player.last_immobilized_unit_id)
		var last_index := int(player.last_immobilized_turn_index)
		var gap := int(player.own_turn_index) - last_index
		var span := DataScript.consecutive_turns_for(immobilize_effect(ability))
		if last_id != "" and target_id == last_id and last_index > 0 \
			and gap >= 1 and gap <= span:
			return ERR_CONSECUTIVE_TARGET
	if not can_target(state, caster, target, ability):
		return ERR_INVALID_TARGET
	return ""


## 施放定身术：扣金、消耗行动、在目标上注册 immobilize 持续效果、记录连续目标与事件。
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
	# 3★ 雪中迷途：目标重定向（check_target 通过之后；绕过原目标侧限制，仅要求存活 + 在棋盘）。
	var redirect := TargetConfusionRulesScript.maybe_redirect(
		state, caster, TargetConfusionRulesDataScript.ACTION_ENHANCEMENT,
		str(ability.get("id", "")), target_id, Vector2i(target.pos)
	)
	if bool(redirect.get("redirected", false)):
		target = redirect.get("actual_target", null)
		if target == null or not target.is_alive():
			return fail(ERR_INVALID_TARGET)
		target_id = str(target.battle_unit_id)
	var player = state.get_player(str(caster.side))
	if player == null:
		return fail(ERR_NOT_YOUR_TURN)

	var turns := turns_for(ability)
	var side := str(caster.side)
	var payload := DataScript.build_payload(caster, target, ability, turns)
	var effect: Dictionary = target.add_timed_effect(EFFECT_KIND, side, turns, payload)
	# 状态印章「定」：成功施放即登记（顺序由 StatusSealRules 分配）。
	StatusSealRulesScript.register(target, StatusSealRulesScript.KEY_DING)
	player.gold = maxi(0, int(player.gold) - maxi(0, int(ability.get("gold_cost", 0))))
	player.last_immobilized_unit_id = target_id
	player.last_immobilized_turn_index = int(player.own_turn_index)
	if action_cost_for(ability) == ACTION_COST_ACTION:
		caster.mark_action_skill_used()

	var effect_id := int(effect.get("id", -1))
	var event := DataScript.build_cast_event(caster, target, effect_id, turns)
	record_events(state, [event])
	return _apply_result(caster, target, event, effect_id, turns)


## 施放成功结果（与旧公共返回字段一致）。
static func _apply_result(
	caster, target, event: Dictionary, effect_id: int, turns: int
) -> Dictionary:
	return {
		"ok": true,
		"error_code": "",
		"caster_id": str(caster.battle_unit_id),
		"enhancement_id": str(event.get("enhancement_id", "")),
		"target_id": str(target.battle_unit_id),
		"target_cell": target.pos,
		"target_side": str(target.side),
		"side": str(caster.side),
		"remaining_turns": turns,
		"is_hero": bool(target.is_hero),
		"effect_id": effect_id,
		"events": [event],
	}


## 立即结束某单位身上的定身（三合 / 出售 / 死亡 / 移除等）；返回公开事件数组。
static func end_on_unit(state, unit, reason := "removed") -> Array:
	var events: Array = []
	if unit == null:
		return events
	var remove_ids: Array = []
	for effect in unit.timed_effects:
		if typeof(effect) != TYPE_DICTIONARY:
			continue
		if str((effect as Dictionary).get("kind", "")) != EFFECT_KIND:
			continue
		events.append(end_event(unit, effect, reason))
		remove_ids.append(int((effect as Dictionary).get("id", -1)))
	for effect_id in remove_ids:
		unit.remove_timed_effect_by_id(effect_id)
	if not remove_ids.is_empty():
		# 定身被清理（三合 / 出售 / 死亡 / 移除）：注销状态印章「定」。
		StatusSealRulesScript.unregister(unit, StatusSealRulesScript.KEY_DING)
	if not events.is_empty():
		# 只清目标 id（连续判定按 unit_id 归属）；保留 turn_index，
		# 否则同回合击杀目标后可绕过「每己方回合至多 1 次」再施放。
		for side in ["player", "enemy"]:
			var player = state.get_player(side) if state != null else null
			if player != null \
				and str(player.last_immobilized_unit_id) == str(unit.battle_unit_id):
				player.last_immobilized_unit_id = ""
		record_events(state, events)
	return events


static func end_event(unit, effect: Dictionary, reason: String) -> Dictionary:
	return DataScript.end_event(unit, effect, reason)


## 快照恢复：按公开信息把定身挂回目标单位（已有则失败）。
static func restore(state, info: Dictionary) -> bool:
	if state == null or info.is_empty():
		return false
	var target_id := str(info.get("target_id", info.get("unit_id", "")))
	if target_id == "":
		return false
	var target = state.find_unit(target_id)
	if target == null or not target.is_alive() or is_immobilized(target):
		return false
	var owner_side := str(info.get("owner_side", info.get("caster_side", "")))
	if owner_side == "":
		return false
	var remaining := clampi(int(info.get("remaining_turns", DEFAULT_TURNS)), 1, MAX_TURNS)
	target.add_timed_effect(
		EFFECT_KIND, owner_side, remaining, DataScript.restore_payload(info, target)
	)
	return true


## 写入最近一次定身事件（公开；供联机快照 / 表现层使用，不改变规则）。
static func record_events(state, events: Array) -> void:
	if state == null or events.is_empty():
		return
	state.immobilize_events = events.duplicate(true)
	state.immobilize_seq = int(state.immobilize_seq) + 1


static func fail(error_code: String) -> Dictionary:
	return {
		"ok": false,
		"error_code": error_code,
		"events": [],
	}
