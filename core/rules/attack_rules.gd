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
const DamagePipelineScript := preload("res://core/rules/damage_pipeline.gd")
const StealthRulesScript := preload("res://core/rules/stealth_rules.gd")
const HuoyanRulesScript := preload("res://core/rules/huoyan_rules.gd")
const KeywordRulesScript := preload("res://core/rules/keyword_rules.gd")
const CombatResolutionScript := preload("res://core/rules/combat_resolution.gd")
const ProtectionShieldRulesScript := preload("res://core/rules/protection_shield_rules.gd")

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


## 当前可攻击目标：cell -> unit_id。
## 英雄可打敌方英雄/普通棋子；普通棋子只能打敌方普通棋子。
static func attack_targets(state, attacker, treasures := {}) -> Dictionary:
	return _apply_taunt(
		state, attacker, _legal_attack_targets(state, attacker, treasures), treasures
	)


## 攻击者射程覆盖的棋盘格（纯几何：不按目标、嘲讽、隐身过滤）。
## 供瞄准时的范围底色显示；与合法目标校验共用 TargetingRules 的形状/射程。
static func attack_range_cells(state, attacker, treasures := {}) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if state == null or state.board == null or attacker == null:
		return result
	for cell in TargetingRulesScript.attack_cells(attacker, treasures):
		if state.board.is_inside(cell):
			result.append(cell)
	return result


## 不考虑嘲讽时的合法攻击目标：cell -> unit_id。
static func _legal_attack_targets(state, attacker, treasures := {}) -> Dictionary:
	var result: Dictionary = {}
	if state == null or state.board == null or attacker == null:
		return result
	if not _can_act_now(state, attacker):
		return result

	for cell in TargetingRulesScript.attack_cells(attacker, treasures):
		if not state.board.is_inside(cell):
			continue
		var target_id: String = state.board.unit_at(cell)
		if target_id == "":
			continue
		var target = state.find_unit(target_id)
		if not _is_enemy_alive(attacker, target):
			continue
		# 画地为牢等保护罩：罩内单位不能被任何普攻/技能选中（真视/无视嘲讽不穿透）。
		if ProtectionShieldRulesScript.blocks_targeting(target):
			continue
		# 隐身法：不能被敌方直接指向；火眼金睛 truesight 例外。
		if StealthRulesScript.blocks_targeting(attacker.side, target, attacker):
			continue
		# 逐格判射程：多格法天象地目标的每个 footprint 格单独判定，1×1 单位 cell == target.pos。
		if not TargetingRulesScript.can_attack_unit(attacker, target, treasures, cell):
			continue
		result[cell] = target_id
	return result


## 射程内生效中的嘲讽者：cell -> unit_id。
## UI 在玩家试图绕过嘲讽时用它闪烁提示；taunt_immune 的攻击者不受限制。
static func taunt_targets(state, attacker, treasures := {}) -> Dictionary:
	if KeywordRulesScript.is_taunt_immune(attacker) \
		or TreasureRulesScript.attack_ignores_taunt(attacker, treasures):
		return {}
	return _taunt_cells_of(state, _legal_attack_targets(state, attacker, treasures))


## 目标本来合法，只因射程内存在生效嘲讽而不可选（UI 提示用）。
static func blocked_by_taunt(state, attacker, target, treasures := {}) -> bool:
	if state == null or attacker == null or target == null:
		return false
	if KeywordRulesScript.is_taunt_immune(attacker) \
		or TreasureRulesScript.attack_ignores_taunt(attacker, treasures):
		return false
	if KeywordRulesScript.taunt_active(target):
		return false
	var legal := _legal_attack_targets(state, attacker, treasures)
	if not legal.values().has(str(target.battle_unit_id)):
		return false
	return not _taunt_cells_of(state, legal).is_empty()


## 从合法目标里筛出生效中的嘲讽者。
static func _taunt_cells_of(state, targets: Dictionary) -> Dictionary:
	var taunt_cells: Dictionary = {}
	for cell in targets:
		var target = state.find_unit(str(targets[cell]))
		if KeywordRulesScript.taunt_active(target):
			taunt_cells[cell] = targets[cell]
	return taunt_cells


## 攻击是否合法。UI 的准星和房主的命令校验共用这一套。
## target_cell = Vector2i(-1,-1) 哨兵时回退旧的「单位是否有任一合法格」行为；
## 指定格时只认该 footprint 格（嘲讽/护罩/隐身已在 attack_targets 里过滤）。
static func can_attack(
	state, attacker, target, treasures := {}, target_cell := Vector2i(-1, -1)
) -> bool:
	if target == null:
		return false
	var allowed := attack_targets(state, attacker, treasures)
	if target_cell != Vector2i(-1, -1):
		return str(allowed.get(target_cell, "")) == str(target.battle_unit_id)
	return allowed.values().has(str(target.battle_unit_id))


## 嘲讽：射程内存在可攻击的嘲讽者时，普攻只能选嘲讽者。
## taunt_immune 或宝器 ignore_taunt 的攻击者不受限制；隐身中的嘲讽者不算生效。
static func _apply_taunt(state, attacker, targets: Dictionary, treasures := {}) -> Dictionary:
	if targets.is_empty() or KeywordRulesScript.is_taunt_immune(attacker) \
		or TreasureRulesScript.attack_ignores_taunt(attacker, treasures):
		return targets
	var taunt_cells := _taunt_cells_of(state, targets)
	if taunt_cells.is_empty():
		return targets
	var filtered: Dictionary = {}
	for cell in targets:
		if taunt_cells.has(cell):
			filtered[cell] = targets[cell]
	return filtered


## 本次攻击造成的伤害（不含死亡结算）。
## 普通棋子→普通棋子：伤害类型取宝器 attack_modifier.damage_type（定海神针 = "true"）；
## 英雄攻击与普通棋子→英雄伤害规则不变（不受宝器影响）。
static func damage_for(state, attacker, target, treasures := {}) -> int:
	if attacker == null or target == null:
		return 0
	if attacker.is_hero:
		return hero_damage_for(state, attacker)
	if target.is_hero:
		return maxi(0, int(attacker.rarity))
	var damage_type: String = TreasureRulesScript.attack_damage_type(attacker, treasures)
	return DamagePipelineScript.compute_damage(attacker, target, 1.0, 0, damage_type) \
		+ HuoyanRulesScript.bonus_for(attacker, target)


## 英雄攻击的点数伤害：左上角展示星级 = 当前商店等级。
static func hero_damage_for(state, attacker) -> int:
	if state == null or attacker == null:
		return 0
	var player = state.get_player(attacker.side)
	if player == null:
		return 0
	return maxi(0, int(player.shop_level))


## 执行一次攻击。返回 ok / error_code / damage / target_hp / ranged / winner / events。
static func apply_attack(
	state,
	attacker_id: String,
	target_id: String,
	treasures := {},
	abilities := {},
	rng = null,
	target_cell := Vector2i(-1, -1),
	coin_flip_rng = null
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

	var profile: Dictionary = TreasureRulesScript.effective_attack(attacker, treasures)
	# 真伤：持有定海神针的普通棋子普通攻击（七十二变挂起时为 false）；
	# 只影响普通攻击数值管线与伤害数字高亮，不绕圣盾，打英雄仍按 rarity。
	var true_damage: bool = str(profile.get("damage_type", "physical")) == "true"
	var huoyan_bonus := HuoyanRulesScript.bonus_for(attacker, target)
	var damage := damage_for(state, attacker, target, treasures)
	# 战斗批次：伤害（圣盾优先；真伤跳过减伤，否则减伤）→ 反伤 → 吸血；
	# 死亡检查在批次末尾统一做。
	var resolution: Dictionary = CombatResolutionScript.resolve_basic_attack(
		state, attacker, target, damage, true_damage, abilities, coin_flip_rng
	)
	var hp_lost := int(resolution.get("damage", 0))
	var blocked := bool(resolution.get("blocked", false))
	var immune := bool(resolution.get("immune", false))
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
	# 反伤公开事件：房主唯一权威，每次攻击产出一个 thorns_batch（单条事件），
	# 以 state.thorns_events 覆盖 + thorns_seq 递增的方式供快照 / 表现层消费。
	# 风怒两击是两次攻击命令 / 两次广播，客机按 seq 逐条到达各播一次，并非同批两条。
	# cell 取反伤承受者（攻击者）所在格；value = 原始反伤 N，damage = 减半后结算值。
	var thorns_batch: Array = []
	for effect_event in resolution.get("events", []):
		if typeof(effect_event) != TYPE_DICTIONARY \
			or str((effect_event as Dictionary).get("type", "")) != "thorns_triggered":
			continue
		var thorn: Dictionary = effect_event
		thorns_batch.append({
			"source_id": str(thorn.get("source_id", "")),
			"target_id": str(thorn.get("target_id", "")),
			"value": int(thorn.get("value", 0)),
			"damage": int(thorn.get("damage", 0)),
			"jingang_halved": bool(thorn.get("jingang_halved", false)),
			"blocked": bool(thorn.get("blocked", false)),
			"hp_lost": int(thorn.get("hp_lost", 0)),
			"cell": {"col": attacker.pos.x, "row": attacker.pos.y},
		})
	if not thorns_batch.is_empty():
		state.thorns_events = thorns_batch
		state.thorns_seq = int(state.thorns_seq) + 1
	var winner: String = MatchFlowScript.check_match_end(state, abilities, treasures, rng)
	if winner != "":
		events.append({"type": "match_end", "winner": winner})

	# 火眼金睛：普攻命中标记目标后消耗标记（英雄目标也消耗，但不加伤害）。
	HuoyanRulesScript.consume_mark(attacker, target)
	# 隐身法：攻击后立即破隐（攻击本体照常结算）。
	attacker.break_stealth()
	# 记录本次普攻；风怒的第二次攻击靠 attacks_made 判定。
	attacker.mark_attack()

	# 攻击公开事件（format 27）：房主唯一权威，每次攻击命令记一条（风怒两击 = 两次命令 / 两条事件），
	# 沿用 thorns 的「覆盖 + seq 递增」纪律供快照 / 客机逐条回放。
	# target_cell 全程保真：逻辑层 Vector2i → capture 时转公开 {col,row}，不抹中心、不吸附最近格。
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
		"damage": reported,
		"hp_lost": hp_lost,
		"blocked": blocked,
		"immune": immune,
		"damage_cut": damage_cut,
		"reflected": int(resolution.get("reflected", 0)),
		"healed": int(resolution.get("healed", 0)),
		"target_hp": maxi(0, int(target.hp)),
		"ranged": ranged,
		"true_damage": true_damage,
		"huoyan_bonus": huoyan_bonus,
		"winner": winner,
		"events": events,
	}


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
