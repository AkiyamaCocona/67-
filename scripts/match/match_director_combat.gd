extends RefCounted

## 导演的战斗域：移动、攻击、主动技能、筋斗云。
## 由 match_director.gd 持有并转发；校验与结算在 core/rules，信号由导演发出。

const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const ActionRulesScript := preload("res://core/rules/action_rules.gd")
const MovementRulesScript := preload("res://core/rules/movement_rules.gd")
const AttackRulesScript := preload("res://core/rules/attack_rules.gd")
const AbilityRulesScript := preload("res://core/rules/ability_rules.gd")
const CloudRulesScript := preload("res://core/rules/cloud_rules.gd")
const StealthRulesScript := preload("res://core/rules/stealth_rules.gd")
const HuoyanRulesScript := preload("res://core/rules/huoyan_rules.gd")
const QishierRulesScript := preload("res://core/rules/qishier_rules.gd")
const EnhancementRulesScript := preload("res://core/rules/enhancement_rules.gd")
const ProtectionShieldRulesScript := preload("res://core/rules/protection_shield_rules.gd")
const ImmobilizeRulesScript := preload("res://core/rules/immobilize_rules.gd")
const FatianRulesScript := preload("res://core/rules/fatian_rules.gd")
const MergeRulesScript := preload("res://core/rules/merge_rules.gd")
const ChestRulesScript := preload("res://core/rules/chest_rules.gd")
const TreasureRulesScript := preload("res://core/rules/treasure_rules.gd")
const AnjianWallRulesScript := preload("res://core/rules/anjian_wall_rules.gd")
const TargetConfusionRulesScript := preload("res://core/rules/target_confusion_rules.gd")
const SummonUnitRulesScript := preload("res://core/rules/summon_unit_rules.gd")
const HealUnitRulesScript := preload("res://core/rules/heal_unit_rules.gd")
const ThreePointRulesScript := preload("res://core/rules/three_point_rules.gd")
const DirectorCombatHelpersScript := preload("res://scripts/match/match_director_combat_helpers.gd")
## 身外化身规则由 coder-core 并行提供；用路径动态加载，缺失时静默跳过，避免影响其它强化分派。
## 约定接口（跨路共享契约，见 decisions/0042 §10.2）：
##   ShenwaiRules.is_shenwai_ability(ability) -> bool
##   ShenwaiRules.apply(state, caster_id, ability, rng, pieces) -> Dictionary
const SHENWAI_RULES_PATH := "res://core/rules/shenwai_rules.gd"

var _d = null


## director 是 match_director.gd 实例；规则状态读它的 state，表现信号由它发出。
func setup(director) -> void:
	_d = director


## 移动一枚当前方可行动的单位；成功后该单位本回合行动结束。
## 只校验、执行并标记，不碰视图/输入。
func move_unit(unit_id: String, target: Vector2i) -> Dictionary:
	var state = _d.state
	if state == null:
		return _fail("ERR_NO_MATCH")
	if state.is_match_over() or state.phase != MatchFlowScript.PHASE_TURN_ACTIONS:
		return _fail("ERR_PHASE")
	if state.is_pending_merge():
		return _fail(MergeRulesScript.ERR_PENDING_MERGE)
	if state.is_pending_chest():
		return _fail(ChestRulesScript.ERR_PENDING_CHEST)

	var unit = state.find_unit(unit_id)
	if unit == null:
		return _fail("ERR_NO_UNIT")
	if unit.side != state.active_side:
		return _fail("ERR_NOT_YOUR_TURN")
	if not ActionRulesScript.can_move(unit):
		return _fail("ERR_CANNOT_ACT")

	var from_cell: Vector2i = unit.pos
	var ground_before: Dictionary = state.board.ground_treasure_at(target)
	var enhancements_before: Array = unit.enhancements.duplicate()
	if not MovementRulesScript.move_unit(state.board, unit, target, _d.abilities, state):
		return _fail("ERR_INVALID_MOVE")

	unit.mark_moved()
	var picked_treasure := ""
	var picked_enhancements: Array = []
	if not ground_before.is_empty():
		picked_treasure = str(unit.treasure_id)
		for enhancement_id in unit.enhancements:
			if not enhancements_before.has(enhancement_id):
				picked_enhancements.append(str(enhancement_id))
	_d.unit_moved.emit(unit_id, from_cell, target)
	return {
		"ok": true,
		"error_code": "",
		"unit_id": unit_id,
		"from": from_cell,
		"to": target,
		"treasure_pickup": {
			"treasure_id": picked_treasure,
			"retained": (ground_before.get("enhancements", []) as Array).duplicate(),
			"gained": picked_enhancements,
		},
	}


func _fail(error_code: String) -> Dictionary:
	return {"ok": false, "error_code": error_code}


## 任意单位攻击任意合法目标：只校验/执行/发信号，不碰视图或网络。
## target_cell = 玩家悬停/点击的那枚 footprint 格；哨兵 Vector2i(-1,-1) 回退单位中心格。
## 英雄死亡会在这里立即触发 match_ended，不等结束回合。
func attack_unit(
	attacker_id: String, target_id: String, target_cell := Vector2i(-1, -1)
) -> Dictionary:
	var state = _d.state
	if state == null:
		return {"ok": false, "error_code": AttackRulesScript.ERR_NO_MATCH, "events": []}
	if state.is_pending_merge():
		return {"ok": false, "error_code": MergeRulesScript.ERR_PENDING_MERGE, "events": []}
	if state.is_pending_chest():
		return {"ok": false, "error_code": ChestRulesScript.ERR_PENDING_CHEST, "events": []}
	# 攻击者可能在 apply_attack 的同一批次里被荆棘打死并移出 state；
	# 宝器普攻表现 id 在结算前解析，避免事后回查拿不到。
	var attacker = state.find_unit(attacker_id)
	var attack_fx := ""
	if attacker != null:
		attack_fx = TreasureRulesScript.attack_fx_id(attacker, _d.treasures)
	var result: Dictionary = AttackRulesScript.apply_attack(
		state, attacker_id, target_id, _d.treasures, _d.abilities, _d.effect_rng, target_cell
	)
	if not bool(result.get("ok", false)):
		return result
	result["attack_fx"] = attack_fx
	# 表现层用：本次普攻中保护罩免疫了哪些伤害（如荆棘打到罩内攻击者）；
	# 核心结果已带 events/blocked/immune，脚本层只做只读提取，不改规则结果。
	_d.last_attack_immune_units = DirectorCombatHelpersScript.shield_immune_units_from_attack_result(
		result, attacker_id, state
	)

	_d.unit_attacked.emit(
		attacker_id,
		target_id,
		int(result.get("damage", 0)),
		int(result.get("target_hp", 0)),
		bool(result.get("ranged", false)),
		int(result.get("huoyan_bonus", 0)),
		bool(result.get("true_damage", false)),
		int(result.get("damage_cut", 0)),
		attack_fx
	)
	for event in result.get("events", []):
		if str(event.get("type", "")) == "match_end":
			_d.match_ended.emit(str(event.get("winner", "")))
	return result


## 主动技能：英雄走既有英雄技能路径（忽略 target_cell）；
## 普通棋子按当前 abilities + active + wall_placement 效果分发（安检，target_cell 必填）。
func use_ability(
	caster_id: String, ability_id: String, target_id: String,
	target_cell := Vector2i(-1, -1)
) -> Dictionary:
	var state = _d.state
	if state == null:
		return {"ok": false, "error_code": AbilityRulesScript.ERR_NO_MATCH, "events": []}
	if state.is_pending_merge():
		return {"ok": false, "error_code": MergeRulesScript.ERR_PENDING_MERGE, "events": []}
	if state.is_pending_chest():
		return {"ok": false, "error_code": ChestRulesScript.ERR_PENDING_CHEST, "events": []}

	var caster = state.find_unit(caster_id)
	if caster == null:
		return {"ok": false, "error_code": AbilityRulesScript.ERR_NO_CASTER, "events": []}
	var config = _d.get_node_or_null("/root/ConfigDB")
	if config == null:
		return {"ok": false, "error_code": AbilityRulesScript.ERR_NO_ABILITY, "events": []}
	if bool(caster.is_hero):
		return _use_hero_ability(state, caster, ability_id, target_id, config)

	var piece_ability: Dictionary = config.get_ability(ability_id)
	if piece_ability.is_empty() or not caster.abilities.has(ability_id) \
		or str(piece_ability.get("type", "")) != "active":
		return AnjianWallRulesScript.fail(AnjianWallRulesScript.ERR_NO_ABILITY)
	if AnjianWallRulesScript.is_anjian_ability(piece_ability):
		return AnjianWallRulesScript.apply(state, caster_id, piece_ability, target_cell)
	if TargetConfusionRulesScript.is_target_confusion_ability(piece_ability):
		return TargetConfusionRulesScript.apply(state, caster_id, piece_ability)
	if SummonUnitRulesScript.is_summon_ability(piece_ability):
		var summon_result: Dictionary = SummonUnitRulesScript.apply(
			state, caster_id, piece_ability, _d.pieces, _d.abilities
		)
		# 召唤触发三合时与 merge_seq 对齐：成功即补发 units_merged（本地/房主表现）。
		if bool(summon_result.get("ok", false)):
			_d.emit_merge_if_any()
		return summon_result
	if HealUnitRulesScript.is_heal_ability(piece_ability):
		return HealUnitRulesScript.apply(state, caster_id, target_id, piece_ability)
	if ThreePointRulesScript.is_active_ability(piece_ability):
		return ThreePointRulesScript.apply_cast(state, caster_id, piece_ability)
	return AnjianWallRulesScript.fail(AnjianWallRulesScript.ERR_NO_EFFECT)


## 英雄主动技能：校验技能确实属于该英雄，再由核心执行。
func _use_hero_ability(state, caster, ability_id: String, target_id: String, config) -> Dictionary:
	var hero_data: Dictionary = config.get_hero(str(caster.def_id))
	if not _hero_has_skill(hero_data, ability_id):
		return {"ok": false, "error_code": AbilityRulesScript.ERR_NO_ABILITY, "events": []}
	var ability: Dictionary = config.get_ability(ability_id)
	if ability.is_empty() or str(ability.get("type", "")) != "active":
		return {"ok": false, "error_code": AbilityRulesScript.ERR_NO_ABILITY, "events": []}

	var result: Dictionary = AbilityRulesScript.apply_ability(
		state, str(caster.battle_unit_id), target_id, ability,
		_d.treasures, _d.abilities, _d.effect_rng
	)
	if not bool(result.get("ok", false)):
		return result

	_d.unit_skill_used.emit(
		str(caster.battle_unit_id),
		ability_id,
		target_id,
		int(result.get("damage", 0)),
		int(result.get("target_hp", 0)),
		result.get("target_cell", Vector2i.ZERO),
		bool(result.get("honorable", false)),
		int(result.get("damage_bonus_after", 0)),
		int(result.get("damage_bonus_delta", 0))
	)
	for event in result.get("events", []):
		if str(event.get("type", "")) == "match_end":
			_d.match_ended.emit(str(event.get("winner", "")))
	return result


## 普通攻击安检墙：只改墙层/写 wall_events，不写 attack_events、不调 check_match_end。
func attack_wall(
	attacker_id: String, wall_id: String, target_cell := Vector2i(-1, -1)
) -> Dictionary:
	var state = _d.state
	if state == null:
		return AnjianWallRulesScript.fail(AnjianWallRulesScript.ERR_NO_MATCH)
	if state.is_pending_merge():
		return AnjianWallRulesScript.fail(MergeRulesScript.ERR_PENDING_MERGE)
	if state.is_pending_chest():
		return AnjianWallRulesScript.fail(ChestRulesScript.ERR_PENDING_CHEST)
	return AnjianWallRulesScript.attack_wall(
		state, attacker_id, wall_id, target_cell, _d.treasures
	)


## 猴哥筋斗云：校验单位确实拥有 cloud_move 技能，再由 CloudRules 执行。
## 不消耗行动；随机强化使用独立 effect_rng（房主权威）。
func use_cloud(caster_id: String, cell: Vector2i) -> Dictionary:
	var state = _d.state
	if state == null:
		return CloudRulesScript.fail(CloudRulesScript.ERR_NO_MATCH)
	if state.is_pending_merge():
		return CloudRulesScript.fail(CloudRulesScript.ERR_PENDING_MERGE)
	if state.is_pending_chest():
		return CloudRulesScript.fail(CloudRulesScript.ERR_PENDING_CHEST)

	var caster = state.find_unit(caster_id)
	if caster == null:
		return CloudRulesScript.fail(CloudRulesScript.ERR_NO_CASTER)
	var ability := _cloud_ability_for(caster)
	if ability.is_empty():
		return CloudRulesScript.fail(CloudRulesScript.ERR_NO_ABILITY)

	var result: Dictionary = CloudRulesScript.apply(
		state, caster_id, cell, ability, _d.effect_rng, _d.treasures, _d.abilities
	)
	if not bool(result.get("ok", false)):
		return result

	# 强化数据里的通用词条（如火眼金睛 truesight）挂到单位上。
	var config = _d.get_node_or_null("/root/ConfigDB")
	if caster != null and config != null:
		EnhancementRulesScript.apply_traits(
			caster, caster.enhancements, config.abilities
		)

	_d.cloud_used.emit(
		caster_id,
		result.get("from", Vector2i.ZERO),
		result.get("to", Vector2i.ZERO),
		str(result.get("enhancement_id", "")),
		str(result.get("treasure_id", ""))
	)
	return result


## 猴哥强化：隐身法直接施放；火眼金睛 / 七十二变需要目标。
## 校验单位确实拥有该强化，再按数据里的效果类型分发。
func use_enhancement(
	unit_id: String, enhancement_id: String, target_id := ""
) -> Dictionary:
	var state = _d.state
	if state == null:
		return StealthRulesScript.fail(StealthRulesScript.ERR_NO_MATCH)
	if state.is_pending_merge():
		return StealthRulesScript.fail(MergeRulesScript.ERR_PENDING_MERGE)
	if state.is_pending_chest():
		return StealthRulesScript.fail(ChestRulesScript.ERR_PENDING_CHEST)

	var unit = state.find_unit(unit_id)
	if unit == null:
		return StealthRulesScript.fail(StealthRulesScript.ERR_NO_CASTER)
	var config = _d.get_node_or_null("/root/ConfigDB")
	if config == null:
		return StealthRulesScript.fail(StealthRulesScript.ERR_NO_EFFECT)
	var ability: Dictionary = config.get_ability(enhancement_id)
	if ability.is_empty():
		return StealthRulesScript.fail(StealthRulesScript.ERR_NO_EFFECT)

	if QishierRulesScript.is_transform_ability(ability):
		# 变身中的单位不能再次释放（即使复制体强化里带七十二变）。
		if unit.is_transformed() or not unit.has_enhancement(enhancement_id):
			return QishierRulesScript.fail(QishierRulesScript.ERR_ALREADY_TRANSFORMED) \
				if unit.is_transformed() else QishierRulesScript.fail(QishierRulesScript.ERR_NO_EFFECT)
		var result: Dictionary = QishierRulesScript.apply(
			state, unit_id, target_id, ability
		)
		if bool(result.get("ok", false)):
			_d.transform_used.emit(
				unit_id,
				target_id,
				str(result.get("target_def_id", "")),
				int(result.get("remaining_turns", 0))
			)
		return result

	if not unit.has_enhancement(enhancement_id):
		return StealthRulesScript.fail(StealthRulesScript.ERR_NO_EFFECT)

	# 法天象地（猴哥 3★）：同一按钮、无 target，房主按当前形态分派展开 / 变回。
	# 3 金 + 行动、内圈 8 格可踩前置、七十二变互斥、护罩破裂 reason=fatian_form、
	# ×5 面板与当前血折算等合法性全由 FatianRules 权威校验；成功记录公开
	# fatian_seq / fatian_events（cast/revert/move），失败不扣金不耗行动。
	# 客机只发命令、不本地执行规则；伪造 gold / 直接改形态字段不进入此分支。
	if FatianRulesScript.is_fatian_ability(ability):
		if FatianRulesScript.is_active(unit):
			return FatianRulesScript.revert(state, unit_id)
		# 传宝器配置让展开瞬间的有效攻击半径吃到定海神针射程加成（快照带有效值）。
		return FatianRulesScript.apply(state, unit_id, ability, _d.treasures)

	# 身外化身（猴哥 3★，format 28）：无 target，房主按数据效果分派召唤；随机格只用房主
	# effect_rng（客机不本地掷骰 / 不预测 / 不回滚）。规则本体由 ShenwaiRules 权威校验执行，
	# 这里只做薄接线；核心规则缺失时本分支不命中，走末尾 ERR_NO_EFFECT、不影响其它强化。
	# 通过 load + 动态调用避免核心文件并行落地前的 parse 错误。
	if ResourceLoader.exists(SHENWAI_RULES_PATH):
		var shenwai_rules = load(SHENWAI_RULES_PATH)
		if bool(shenwai_rules.call("is_shenwai_ability", ability)):
			var shenwai_result: Dictionary = shenwai_rules.call(
				"apply", state, unit_id, ability, _d.effect_rng, _d.pieces
			)
			return shenwai_result

	# 画地为牢等通用保护罩强化：带 target（友方单位 id）；扣金/耗行动/合法性与事件由核心负责。
	if ProtectionShieldRulesScript.is_shield_ability(ability):
		return ProtectionShieldRulesScript.apply(state, unit_id, target_id, ability)

	# 定身术（猴哥 2★）：带 target（敌方棋盘单位 id，含英雄）；3 金 + 行动、
	# 每方每回合 1 次、连续目标限制、隐身真视与护罩拦截由 ImmobilizeRules 权威校验；
	# 成功时核心记录 immobilize_seq / immobilize_events（cast），失败不扣金不耗行动。
	if ImmobilizeRulesScript.is_immobilize_ability(ability):
		return ImmobilizeRulesScript.apply(state, unit_id, target_id, ability)

	if HuoyanRulesScript.is_mark_ability(ability):
		var result: Dictionary = HuoyanRulesScript.apply(
			state, unit_id, target_id, ability
		)
		if bool(result.get("ok", false)):
			_d.huoyan_used.emit(
				unit_id,
				target_id,
				bool(result.get("revealed", false)),
				int(result.get("mark_turns", 0))
			)
		return result

	if StealthRulesScript.has_stealth_effect(ability):
		return StealthRulesScript.apply(state, unit_id, ability)

	return StealthRulesScript.fail(StealthRulesScript.ERR_NO_EFFECT)


## 单位自带技能里第一个 cloud_move 技能；没有返回空字典。
func _cloud_ability_for(unit) -> Dictionary:
	var config = _d.get_node_or_null("/root/ConfigDB")
	if config == null or unit == null:
		return {}
	for ability_id in unit.abilities:
		var ability: Dictionary = config.get_ability(str(ability_id))
		if CloudRulesScript.is_cloud_ability(ability):
			return ability
	return {}


static func _hero_has_skill(hero_data: Dictionary, ability_id: String) -> bool:
	var raw = hero_data.get("skills", [])
	if typeof(raw) != TYPE_ARRAY:
		return false
	for item in raw:
		var id := ""
		if typeof(item) == TYPE_DICTIONARY:
			id = str(item.get("id", ""))
		else:
			id = str(item)
		if id == ability_id:
			return true
	return false
