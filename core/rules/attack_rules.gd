class_name AttackRules
extends RefCounted

## 全单位攻击规则（2026-12-08 用户确认）：
## - 英雄 → 敌方英雄：伤害 = 攻击方左上角星级（当前商店等级）。
## - 英雄 → 敌方普通棋子：伤害 = 攻击方左上角星级（当前商店等级）。
## - 普通棋子 → 敌方普通棋子：伤害 = 普通伤害管线（以自身 ATK 为基础）；
##   持有定海神针（宝器 attack_modifier.damage_type=true）时按真实伤害结算：
##   跳过 damage_cut 关键词减伤与通用 damage_reduction，仍受易伤影响、不绕圣盾。
## - 普通棋子 → 英雄：伤害 = 普通棋子 rarity 点数，直接扣英雄 HP。
## - 攻击距离沿用单位数据的 rng + attack_pattern（可被宝器 TreasureRules.effective_attack 加 range_bonus）；本阶段不做视线阻挡。
## - 攻击消耗本回合四选一行动；英雄死亡立即结束对局；普通棋子死亡永久移除。
##
## 纯逻辑，不读输入、不碰视图、不执行网络。

const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const ActionRulesScript := preload("res://core/rules/action_rules.gd")
const TargetingRulesScript := preload("res://core/rules/targeting_rules.gd")
const TreasureRulesScript := preload("res://core/rules/treasure_rules.gd")
const AttackDamageRulesScript := preload("res://core/rules/attack_damage_rules.gd")
const StealthRulesScript := preload("res://core/rules/stealth_rules.gd")
const HuoyanRulesScript := preload("res://core/rules/huoyan_rules.gd")
const KeywordRulesScript := preload("res://core/rules/keyword_rules.gd")
const CombatResolutionScript := preload("res://core/rules/combat_resolution.gd")
const ProtectionShieldRulesScript := preload("res://core/rules/protection_shield_rules.gd")
const AttackTargetingRulesScript := preload("res://core/rules/attack_targeting_rules.gd")
const MisTargetRulesScript := preload("res://core/rules/mis_target_rules.gd")
const MisTargetRulesDataScript := preload("res://core/rules/mis_target_rules_data.gd")
const TargetConfusionRulesScript := preload("res://core/rules/target_confusion_rules.gd")
const TargetConfusionRulesDataScript := preload("res://core/rules/target_confusion_rules_data.gd")
const ThreePointRulesScript := preload("res://core/rules/three_point_rules.gd")
const ThreePointRulesDataScript := preload("res://core/rules/three_point_rules_data.gd")

const ERR_NO_MATCH := "ERR_NO_MATCH"
const ERR_PHASE := "ERR_PHASE"
const ERR_NOT_YOUR_TURN := "ERR_NOT_YOUR_TURN"
const ERR_NO_UNIT := "ERR_NO_UNIT"
const ERR_CANNOT_ACT := "ERR_CANNOT_ACT"
const ERR_WRONG_SIDE := "ERR_WRONG_SIDE"
const ERR_OUT_OF_RANGE := "ERR_OUT_OF_RANGE"
const ERR_NO_TARGET := "ERR_NO_TARGET"
const ERR_INVALID_TARGET := "ERR_INVALID_TARGET"
const ERR_TAUNT := "ERR_TAUNT"

## 攻击公开事件在 MatchState 上的存储键（set_meta / get_meta）。
## 用 meta 而非新增 MatchState 字段，是为遵守本轮文件边界（core/model 由他人维护）；
## match_snapshot_format / _capture / _apply 使用完全相同的字面值。
const ATTACK_EVENTS_META := "attack_events"
const ATTACK_SEQ_META := "attack_seq"


## 该单位现在能否开始一次攻击（不要求范围内一定存在目标）。
## 瞄准箭头即使没有目标也要能拉出来，因此这里只检查行动权。
static func can_start_attack(state, unit_id: String) -> bool:
	if state == null:
		return false
	var unit = state.find_unit(unit_id)
	return _can_act_now(state, unit)


## 当前可攻击目标：cell -> unit_id（实现见 AttackTargetingRules）。
## 英雄可打敌方英雄/普通棋子；普通棋子只能打敌方普通棋子。
static func attack_targets(state, attacker, treasures := {}) -> Dictionary:
	return AttackTargetingRulesScript.attack_targets(state, attacker, treasures)


## 攻击者射程覆盖的棋盘格（纯几何：不按目标、嘲讽、隐身过滤）。
static func attack_range_cells(state, attacker, treasures := {}) -> Array[Vector2i]:
	return AttackTargetingRulesScript.attack_range_cells(state, attacker, treasures)


## 射程内生效中的嘲讽者：cell -> unit_id（不消耗行动，始终返回候选）。
static func taunt_targets(state, attacker, treasures := {}) -> Dictionary:
	return AttackTargetingRulesScript.taunt_targets(state, attacker, treasures)


## 目标本来合法，只因射程内存在生效嘲讽而不可选（UI 提示用）。
static func blocked_by_taunt(state, attacker, target, treasures := {}) -> bool:
	return AttackTargetingRulesScript.blocked_by_taunt(state, attacker, target, treasures)


## 攻击是否合法。UI 的准星和房主的命令校验共用这一套。
## target_cell = Vector2i(-1,-1) 哨兵时回退旧的「单位是否有任一合法格」行为；
## 指定格时只认该 footprint 格（嘲讽/护罩/隐身已在 attack_targets 里过滤）。
static func can_attack(
	state, attacker, target, treasures := {}, target_cell := Vector2i(-1, -1)
) -> bool:
	return AttackTargetingRulesScript.can_attack(state, attacker, target, treasures, target_cell)


## 本次攻击造成的伤害（不含死亡结算）。
## 普通棋子→普通棋子：伤害类型取宝器 attack_modifier.damage_type（定海神针 = "true"）；
## 英雄攻击与普通棋子→英雄伤害规则不变（不受宝器影响）。
## 计算统一委托 AttackDamageRules（与反击普攻共用同一 raw 口径）。
static func damage_for(state, attacker, target, treasures := {}) -> int:
	return AttackDamageRulesScript.attack_damage_for(state, attacker, target, treasures)


## 英雄攻击的点数伤害：左上角展示星级 = 当前商店等级。
static func hero_damage_for(state, attacker) -> int:
	return AttackDamageRulesScript.hero_damage_for(state, attacker)


## 执行一次攻击。返回 ok / error_code / damage / target_hp / ranged / winner / events，
## 以及 misdirect 相关（misdirected / chosen_target_id / chosen_target_cell / misdirect_event）
## 与 dodged。原目标校验通过后先 3★ 迷途重定向、再被动误打误撞；之后按实际目标走完整普攻管线。
static func apply_attack(
	state,
	attacker_id: String,
	target_id: String,
	treasures := {},
	abilities := {},
	rng = null,
	target_cell := Vector2i(-1, -1),
	coin_flip_rng = null,
	three_point_rng = null
) -> Dictionary:
	if state == null:
		return _fail(ERR_NO_MATCH)
	if state.is_match_over() or state.phase != MatchFlowScript.PHASE_TURN_ACTIONS:
		return _fail(ERR_PHASE)

	var attacker = state.find_unit(attacker_id)
	if attacker == null:
		return _fail(ERR_NO_UNIT)
	if attacker.side != state.active_side:
		return _fail(ERR_NOT_YOUR_TURN)
	if not _can_act_now(state, attacker):
		return _fail(ERR_CANNOT_ACT)

	var target = state.find_unit(target_id)
	if target == null:
		return _fail(ERR_NO_TARGET)
	if not target.is_alive():
		return _fail(ERR_INVALID_TARGET)
	if attacker.side == target.side:
		return _fail(ERR_WRONG_SIDE)
	if ProtectionShieldRulesScript.blocks_targeting(target):
		return _fail(ERR_INVALID_TARGET)
	# 射程 / 悬停格校验：指定 target_cell 时逐格判定（必须属于目标 footprint 且在攻击者射程内，
	# 不抹中心、不吸附最近格）；哨兵时回退旧的「单位中心格」行为，1×1 与内部调用不变。
	var has_cell := target_cell != Vector2i(-1, -1)
	if has_cell:
		if not TargetingRulesScript.can_attack_cell(
			state, attacker, target, target_cell, treasures
		):
			return _fail(ERR_OUT_OF_RANGE)
	elif not TargetingRulesScript.can_attack_unit(attacker, target, treasures):
		return _fail(ERR_OUT_OF_RANGE)
	# 嘲讽：射程内有可攻击的嘲讽者时不能打别人；指定格时只认该格的合法集合。
	var allowed := attack_targets(state, attacker, treasures)
	if has_cell:
		if str(allowed.get(target_cell, "")) != str(target.battle_unit_id):
			return _fail(ERR_TAUNT)
	elif not allowed.values().has(target.battle_unit_id):
		return _fail(ERR_TAUNT)
	# 本次事件所记的格：指定格保真；未指定时取目标中心格（1×1 即自身所在格）。
	var event_cell: Vector2i = target_cell if has_cell else Vector2i(target.pos)

	# 3★ 雪中迷途：指定棋子目标重定向（正常校验通过之后、被动误打之前；绕过原目标限制）。
	var redirect := TargetConfusionRulesScript.maybe_redirect(
		state, attacker, TargetConfusionRulesDataScript.ACTION_ATTACK, "", target_id, event_cell
	)
	if bool(redirect.get("redirected", false)):
		var redirected = redirect.get("actual_target", null)
		if redirected == null or not redirected.is_alive():
			return _fail(ERR_INVALID_TARGET)
		target = redirected
		target_id = str(target.battle_unit_id)
		event_cell = Vector2i(target.pos)

	# 被迷途/误打替换前的「当前选定目标」（misdirect 事件的 chosen_*）。
	var chosen_target_id := target_id
	var chosen_target_cell := event_cell
	# 被动「误打误撞」：候选=除当前目标外全部敌方存活单位；空候选不掷骰不产事件。
	var misdirected := false
	var misdirect_found: Dictionary = MisTargetRulesScript.resolve(state, attacker, target, abilities)
	if bool(misdirect_found.get("triggered", false)) and misdirect_found.get("target", null) != null:
		misdirected = true
		target = misdirect_found.get("target")
		target_id = str(target.battle_unit_id)
		event_cell = Vector2i(target.pos)

	var profile: Dictionary = TreasureRulesScript.effective_attack(attacker, treasures)
	# 真伤：持有定海神针的普通棋子普通攻击（七十二变挂起时为 false）；
	# 只影响普通攻击数值管线与伤害数字高亮，不绕圣盾，打英雄仍按 rarity。
	var true_damage: bool = str(profile.get("damage_type", "physical")) == "true"
	var huoyan_bonus := HuoyanRulesScript.bonus_for(attacker, target)
	var damage := damage_for(state, attacker, target, treasures)
	# 三分球命中判定：全部目标合法性校验（含迷途/误打）之后、伤害计算之前；
	# 命中成功才进入既有伤害管线；打铁算一次攻击尝试但零伤害/零联动。
	var shot: Dictionary = ThreePointRulesScript.resolve_shot(
		state, attacker, target, abilities, three_point_rng
	)
	if not shot.is_empty():
		damage = int(floor(float(damage) * float(shot.get("multiplier", 1.0))))
		if not bool(shot.get("hit", false)):
			return ThreePointRulesScript.finish_miss(
				state, attacker, target, target_id, event_cell,
				chosen_target_id, chosen_target_cell, misdirected, shot
			)
	# 战斗批次：闪避（护罩/圣盾优先）→ 伤害（圣盾优先；真伤跳过减伤，否则减伤）→ 荆棘 → 吸血 → 反击；
	# 死亡检查在批次末尾统一做。
	var resolution: Dictionary = CombatResolutionScript.resolve_basic_attack(
		state, attacker, target, damage, true_damage, abilities, coin_flip_rng,
		true, treasures
	)
	var hp_lost := int(resolution.get("damage", 0))
	var blocked := bool(resolution.get("blocked", false))
	var immune := bool(resolution.get("immune", false))
	var dodged := bool(resolution.get("dodged", false))
	var reported := int(resolution.get("reported_damage", 0))
	var damage_cut := int(resolution.get("damage_cut", 0))
	var ranged: bool = int(profile.get("rng", attacker.rng)) > 1
	var events: Array[Dictionary] = [{
		"type": "unit_attack",
		"attacker_id": attacker_id,
		"target_id": target_id,
		"target_cell": Vector2i(event_cell),
		"damage": reported,
		"hp_lost": hp_lost,
		"blocked": blocked,
		"immune": immune,
		"dodged": dodged,
		"damage_cut": damage_cut,
		"reflected": int(resolution.get("reflected", 0)),
		"healed": int(resolution.get("healed", 0)),
		"target_hp": maxi(0, int(target.hp)),
		"ranged": ranged,
		"true_damage": true_damage,
		"huoyan_bonus": huoyan_bonus,
	}]
	for effect_event in resolution.get("events", []):
		events.append(effect_event)
	# 误打误撞公开事件（15 字段）：在伤害结算后补全；全量累积到 state.misdirect_events。
	var misdirect_event: Dictionary = {}
	if misdirected:
		misdirect_event = MisTargetRulesDataScript.build_event(
			attacker_id, chosen_target_id, chosen_target_cell,
			target_id, Vector2i(target.pos), reported, hp_lost,
			maxi(0, int(target.hp)), ranged, true_damage, huoyan_bonus,
			TreasureRulesScript.attack_fx_id(attacker, treasures), dodged, immune
		)
		MisTargetRulesScript.record_event(state, misdirect_event)
	# 荆棘公开事件：房主唯一权威，每次攻击产出一个 thorns_batch，
	# 以 state.thorns_events 覆盖 + thorns_seq 递增的方式供快照 / 表现层消费。
	# 一批最多两条：外层荆棘 + 嵌套反击内荆棘，各自自带正确 cell，字段形状不变（8 字段）。
	_record_thorns_batch(state, resolution, attacker)
	var counterattack_events: Array = resolution.get("counterattack_events", [])
	# 3★ 炎之三分自冻：写入在目标 pending_death 之后、统一 DEATH_CHECK 之前；
	# is_match_over 后不触发（由 ThreePointRules.maybe_self_freeze 守卫）。
	var frozen_turns := 0
	var three_point_event: Dictionary = {}
	if not shot.is_empty():
		var freeze_event := ThreePointRulesScript.maybe_self_freeze(
			state, attacker, target, shot
		)
		if not freeze_event.is_empty():
			frozen_turns = int(freeze_event.get("remaining_turns", 0))
			events.append(freeze_event)
		three_point_event = ThreePointRulesScript.build_shot_event(
			attacker, target, shot, reported, hp_lost,
			maxi(0, int(target.hp)), dodged, immune, frozen_turns
		)
		ThreePointRulesScript.record_events(state, [three_point_event])
	var winner: String = MatchFlowScript.check_match_end(state, abilities, treasures, rng)
	if winner != "":
		events.append({"type": "match_end", "winner": winner})

	# 火眼金睛：普攻命中实际目标后消耗标记（英雄目标也消耗，但不加伤害）。
	HuoyanRulesScript.consume_mark(attacker, target)
	# 隐身法：攻击后立即破隐（攻击本体照常结算；被闪避也算攻击）。
	attacker.break_stealth()
	# 记录本次普攻；风怒的第二次攻击靠 attacks_made 判定（被闪避也算一次攻击）。
	attacker.mark_attack()

	# 攻击公开事件（format 27）：房主唯一权威，每次攻击命令记一条（风怒两击 = 两次命令 / 两条事件），
	# 沿用 thorns 的「覆盖 + seq 递增」纪律供快照 / 客机逐条回放。
	# target_cell 全程保真（误打/迷途时写实际目标格）：逻辑层 Vector2i → capture 时转公开 {col,row}。
	state.set_meta(ATTACK_EVENTS_META, [{
		"attacker_id": attacker_id,
		"target_id": target_id,
		"target_cell": Vector2i(event_cell),
	}])
	state.set_meta(ATTACK_SEQ_META, maxi(0, int(state.get_meta(ATTACK_SEQ_META, 0))) + 1)

	return {
		"ok": true,
		"error_code": "",
		"attacker_id": attacker_id,
		"target_id": target_id,
		"target_cell": Vector2i(event_cell),
		"chosen_target_id": chosen_target_id,
		"chosen_target_cell": Vector2i(chosen_target_cell),
		"misdirected": misdirected,
		"misdirect_event": misdirect_event,
		"damage": reported,
		"hp_lost": hp_lost,
		"blocked": blocked,
		"immune": immune,
		"dodged": dodged,
		"damage_cut": damage_cut,
		"reflected": int(resolution.get("reflected", 0)),
		"healed": int(resolution.get("healed", 0)),
		"target_hp": maxi(0, int(target.hp)),
		"ranged": ranged,
		"true_damage": true_damage,
		"huoyan_bonus": huoyan_bonus,
		"winner": winner,
		"events": events,
		"counterattack_events": counterattack_events,
		"three_point_hit": bool(shot.get("hit", true)) if not shot.is_empty() else null,
		"three_point_event": three_point_event,
	}


## 把 resolution.events 里的荆棘事件写入 state.thorns_events（最新一批覆盖 + seq+1）。
static func _record_thorns_batch(state, resolution: Dictionary, attacker) -> void:
	var batch: Array = CombatResolutionScript.public_thorns_events(
		resolution.get("events", []), attacker
	)
	if batch.is_empty():
		return
	state.thorns_events = batch
	state.thorns_seq = int(state.thorns_seq) + 1


static func _can_act_now(state, unit) -> bool:
	if state == null or unit == null:
		return false
	if state.is_match_over() or state.phase != MatchFlowScript.PHASE_TURN_ACTIONS:
		return false
	if unit.side != state.active_side:
		return false
	# 类别化校验：默认“每回合一种行动”；独立额度（三头六臂）下普攻有自己的额度，
	# 且仍受风怒上限约束；风怒第二击 / 「移动后仍可普攻」由 can_attack_extra 覆盖。
	if ActionRulesScript.can_attack(unit):
		return true
	return ActionRulesScript.can_attack_extra(unit)


static func _is_enemy_alive(attacker, target) -> bool:
	if attacker == null or target == null:
		return false
	if attacker.side == target.side:
		return false
	return attacker.is_alive() and target.is_alive()


static func _fail(error_code: String) -> Dictionary:
	return {
		"ok": false,
		"error_code": error_code,
		"events": [],
	}
