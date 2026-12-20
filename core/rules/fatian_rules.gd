class_name FatianRules
extends RefCounted

## 猴哥 3★ 强化「法天象地」（2026-12-19 用户逐条确认，定稿见台账 §0–§11）。
##
## - 释放：3 金 + 本回合行动；失败不扣不耗。中心格 C 的内圈 8 格（C+d，切比雪夫 1）
##   必须全为「可踩格」：完全空格，或有地面物（如定海神针）且猴哥可拾取；
##   前置还需己方棋盘存活可行动、未处于七十二变形态、召唤失调/定身按基线拒绝。
##   释放瞬间先把内圈地面宝器「先拾取再展开」（装备/继承强化、地面格清空），
##   再以原中心 C 展开 3×3 九宫（中心格不变）。
## - 变回：同一按钮按当前形态判定；落回九宫正中央 pos 格、周围 8 格释放；
##   0 金、耗行动、不触发换位/落盘/召唤失调；召唤失调/定身下不能变回；
##   不占三头六臂 action_skill 额度（恢复额度但已用类别不回退）。
## - 移动：绿格画内圈 8 格、中心平移 1 格（方案乙；新旧重叠轴 6 / 对角 4 自动可覆盖）；
##   目标 3×3 除自身占据格外须无其他单位/宝器且完整在棋盘内；耗行动算普通移动。
## - 护罩互斥：施法前已套罩 → 变法天象地时罩破裂结束（独立 reason fatian_form）；
##   画地为牢不能选法天象地单位为目标；变回后可重新套罩。
## - 纯逻辑：不碰场景树、输入、网络、文件 IO、随机。

const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const ActionRulesScript := preload("res://core/rules/action_rules.gd")
const DataScript := preload("res://core/rules/fatian_rules_data.gd")
const ProtectionShieldRulesScript := preload("res://core/rules/protection_shield_rules.gd")
const TreasureRulesScript := preload("res://core/rules/treasure_rules.gd")

const ERR_NO_MATCH := "ERR_NO_MATCH"
const ERR_PHASE := "ERR_PHASE"
const ERR_NOT_YOUR_TURN := "ERR_NOT_YOUR_TURN"
const ERR_PENDING_MERGE := "ERR_PENDING_MERGE"
const ERR_PENDING_CHEST := "ERR_PENDING_CHEST"
const ERR_NO_CASTER := "ERR_NO_CASTER"
const ERR_NO_EFFECT := "ERR_NO_EFFECT"
const ERR_NOT_ACTIVE := "ERR_NOT_ACTIVE"
const ERR_ALREADY_ACTIVE := "ERR_ALREADY_ACTIVE"
const ERR_ALREADY_TRANSFORMED := "ERR_ALREADY_TRANSFORMED"
const ERR_CANNOT_ACT := "ERR_CANNOT_ACT"
const ERR_NOT_ENOUGH_GOLD := "ERR_NOT_ENOUGH_GOLD"
const ERR_INVALID_CELL := "ERR_INVALID_CELL"
const ERR_OCCUPIED := "ERR_OCCUPIED"
const ERR_NO_CELL := "ERR_NO_CELL"

const EVENT_CAST := "fatian_cast"
const EVENT_REVERT := "fatian_revert"
const EVENT_MOVE := "fatian_move"
const SHIELD_REASON := "fatian_form"


static func is_fatian_ability(ability: Dictionary) -> bool:
	return DataScript.is_fatian_ability(ability)


static func is_active(unit) -> bool:
	return DataScript.is_active(unit)


# ---------------------------------------------------------------------------
# 释放前置（可踩内圈 8 格 / 状态 / 行动 / 金币）
# ---------------------------------------------------------------------------

## 单格是否「可踩」：空格，或地面物且猴哥可拾取（数据 landing.allow_pickup_ground 控制）。
static func is_stepable(state, caster, cell: Vector2i, effect: Dictionary = {}) -> bool:
	if state == null or state.board == null or not state.board.is_inside(cell):
		return false
	if state.board.has_ground_treasure(cell):
		var landing = effect.get("landing", {})
		var allow_pickup := true
		if typeof(landing) == TYPE_DICTIONARY:
			allow_pickup = bool((landing as Dictionary).get("allow_pickup_ground", true))
		return allow_pickup and TreasureRulesScript.can_pick_up_ground(caster)
	return not state.board.is_occupied(cell)


## 内圈 8 格是否全为可踩格（失败返回第一个非法格，供 UI 提示）。
static func precondition_fail_cell(state, caster, effect: Dictionary = {}) -> Vector2i:
	if state == null or state.board == null or caster == null:
		return Vector2i(-1, -1)
	for cell in DataScript.ring_cells(
		Vector2i(caster.pos), maxi(1, int(effect.get("move_radius", DataScript.DEFAULT_MOVE_RADIUS)))
	):
		if not is_stepable(state, caster, cell, effect):
			return cell
	return Vector2i(-1, -1)


## 施法者能否现在释放。返回 "" 或错误码。
static func check(state, caster, ability: Dictionary) -> String:
	if state == null:
		return ERR_NO_MATCH
	var effect := DataScript.form_effect(ability)
	if effect.is_empty():
		return ERR_NO_EFFECT
	if state.is_match_over() or state.phase != MatchFlowScript.PHASE_TURN_ACTIONS:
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
	# 七十二变互斥①：释放前提未变身（无同回合硬锁，靠行动次数自然约束）。
	if caster.is_transformed():
		return ERR_ALREADY_TRANSFORMED
	if is_active(caster):
		return ERR_ALREADY_ACTIVE
	# 消耗行动：召唤失调 / 已行动 / 定身封锁耗行动技能 / 独立额度已用由 ActionRules 拒绝。
	if not ActionRulesScript.can_use_action_skill(caster):
		return ERR_CANNOT_ACT
	var player = state.get_player(str(caster.side))
	if player == null:
		return ERR_NOT_YOUR_TURN
	if int(player.gold) < maxi(0, int(ability.get("gold_cost", 0))):
		return ERR_NOT_ENOUGH_GOLD
	# 释放前置：内圈 8 格全为可踩格。
	if precondition_fail_cell(state, caster, effect) != Vector2i(-1, -1):
		return ERR_OCCUPIED
	return ""


static func can_cast(state, caster, ability: Dictionary) -> bool:
	return check(state, caster, ability) == ""


# ---------------------------------------------------------------------------
# 释放
# ---------------------------------------------------------------------------

static func apply(state, caster_id: String, ability: Dictionary, treasures: Dictionary = {}) -> Dictionary:
	if state == null:
		return fail(ERR_NO_MATCH)
	var caster = state.find_unit(caster_id)
	var code := check(state, caster, ability)
	if code != "":
		return fail(code)
	var effect := DataScript.form_effect(ability)
	var radius := maxi(1, int(effect.get("footprint_radius", DataScript.DEFAULT_FOOTPRINT_RADIUS)))
	var cells := DataScript.square_cells(Vector2i(caster.pos), radius)

	# I1：校验先行、副作用在后。内圈可拾取宝器格列入白名单（前置已确认可踩），
	# 校验通过后才拾取/破罩/展开/扣金耗行动；校验失败零副作用（失败不扣金不耗行动）。
	if not state.board.can_occupy_cells(
		caster_id, cells, true, _pickable_ground(state, caster, effect)
	):
		return fail(ERR_OCCUPIED)

	var side: Dictionary = _cast_side_effects(state, caster, effect)
	var picked: Array = side["picked"]
	var events: Array = side["events"]

	# 展开瞬间先拾取内圈宝器（_cast_side_effects 已在上方执行），再按当前宝器算有效攻击半径。
	DataScript.activate(caster, effect, treasures)
	state.board.place_footprint(caster_id, cells)
	var gold_cost := _spend_gold(state, caster, ability)
	var event := _build_cast_event(
		caster_id, caster, cells, effect, gold_cost, picked, not events.is_empty()
	)
	events.append(event)
	DataScript.record_events(state, [event])
	return {
		"ok": true,
		"error_code": "",
		"caster_id": caster_id,
		"enhancement_id": str(ability.get("id", "")),
		"center": Vector2i(caster.pos),
		"cells": cells,
		"mult": DataScript.amplifier(effect),
		"picked_treasures": picked,
		"events": events,
	}


## 内圈中「可被猴哥拾取」的地面宝器格白名单，供展开校验放行（拾取后即清空）。
static func _pickable_ground(state, caster, effect: Dictionary) -> Dictionary:
	var allowed: Dictionary = {}
	for cell in DataScript.sorted_ring(
		Vector2i(caster.pos),
		maxi(1, int(effect.get("move_radius", DataScript.DEFAULT_MOVE_RADIUS)))
	):
		if state.board.has_ground_treasure(cell) and is_stepable(state, caster, cell, effect):
			allowed[cell] = true
	return allowed


## G1：拾取内圈宝器 + 破裂护罩（护罩互斥 B9，独立 reason）。
static func _cast_side_effects(state, caster, effect: Dictionary) -> Dictionary:
	var events: Array = []
	var picked: Array = _pickup_ring_treasures(state, caster, effect)
	for shield_event in ProtectionShieldRulesScript.end_shield_on_unit(
		state, caster, SHIELD_REASON
	):
		events.append(shield_event)
	return {"picked": picked, "events": events}


## G1：组装 cast 公开事件。
static func _build_cast_event(
	caster_id: String, caster, cells: Array[Vector2i], effect: Dictionary,
	gold_cost: int, picked: Array, shield_broken: bool
) -> Dictionary:
	return {
		"type": EVENT_CAST,
		"caster_id": caster_id,
		"side": str(caster.side),
		"center": {"col": caster.pos.x, "row": caster.pos.y},
		"cells": DataScript.cells_to_public(cells),
		"mult": DataScript.amplifier(effect),
		"gold_cost": gold_cost,
		"picked_treasures": picked,
		"shield_broken": shield_broken,
	}


static func _spend_gold(state, caster, ability: Dictionary) -> int:
	var gold_cost := maxi(0, int(ability.get("gold_cost", 0)))
	var player = state.get_player(str(caster.side))
	if player != null and gold_cost > 0:
		player.gold = maxi(0, int(player.gold) - gold_cost)
	caster.mark_action_skill_used()
	return gold_cost


# ---------------------------------------------------------------------------
# 变回（同一按钮，房主按当前形态判定）
# ---------------------------------------------------------------------------

static func check_revert(state, caster) -> String:
	if state == null:
		return ERR_NO_MATCH
	if state.is_match_over() or state.phase != MatchFlowScript.PHASE_TURN_ACTIONS:
		return ERR_PHASE
	if state.is_pending_merge():
		return ERR_PENDING_MERGE
	if state.is_pending_chest():
		return ERR_PENDING_CHEST
	if caster == null or not caster.is_alive() or bool(caster.is_hero):
		return ERR_NO_CASTER
	if str(caster.side) != str(state.active_side):
		return ERR_NOT_YOUR_TURN
	if not is_active(caster):
		return ERR_NOT_ACTIVE
	# 召唤失调 / 定身 / 已耗行动不能变回（耗行动、不耗金）。
	# 定身按整枚单位判定：无论 blocks 是否含 action_skill 都不可变回（定稿 §6）。
	if ActionRulesScript.is_immobilized(caster):
		return ERR_CANNOT_ACT
	if not ActionRulesScript.can_use_action_skill(caster):
		return ERR_CANNOT_ACT
	return ""


static func can_revert(state, caster) -> bool:
	return check_revert(state, caster) == ""


static func revert(state, caster_id: String) -> Dictionary:
	if state == null:
		return fail(ERR_NO_MATCH)
	var caster = state.find_unit(caster_id)
	var code := check_revert(state, caster)
	if code != "":
		return fail(code)
	return _revert_internal(state, caster, EVENT_REVERT)


## 七十二变互斥③：法天象地期间放七十二变则放大层撤销（非硬锁，靠行动次数自然约束）。
static func cancel_for_transform(state, caster) -> void:
	if state == null or caster == null or not is_active(caster):
		return
	_revert_internal(state, caster, EVENT_REVERT, "transform")


static func _revert_internal(state, caster, event_type: String, reason := "revert") -> Dictionary:
	var center := DataScript.center_of(caster)
	state.board.collapse_footprint(caster.battle_unit_id, center)
	DataScript.revert(caster)
	# 变回耗行动、不耗金；不占三头六臂 action_skill 额度（mark_acted 即可）。
	caster.mark_acted()
	var event := {
		"type": event_type,
		"caster_id": str(caster.battle_unit_id),
		"side": str(caster.side),
		"center": {"col": center.x, "row": center.y},
		"reason": reason,
	}
	DataScript.record_events(state, [event])
	return {
		"ok": true,
		"error_code": "",
		"caster_id": str(caster.battle_unit_id),
		"center": center,
		"events": [event],
	}


# ---------------------------------------------------------------------------
# 移动（绿格 = 内圈 8 格；中心平移 1 格；方案乙）
# ---------------------------------------------------------------------------

static func move_cells(state, unit) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if state == null or state.board == null or not is_active(unit):
		return result
	var form := DataScript.form_of(unit)
	var radius := maxi(1, int(form.get("footprint_radius", DataScript.DEFAULT_FOOTPRINT_RADIUS)))
	for candidate in DataScript.inner_ring_for(unit):
		var cells := DataScript.square_cells(candidate, radius)
		if state.board.can_occupy_cells(unit.battle_unit_id, cells, true):
			result.append(candidate)
	return result


static func can_move_to(state, unit, candidate: Vector2i) -> bool:
	return is_active(unit) and move_cells(state, unit).has(candidate)


static func move(state, caster_id: String, candidate: Vector2i) -> Dictionary:
	if state == null:
		return fail(ERR_NO_MATCH)
	var unit = state.find_unit(caster_id)
	if unit == null or not is_active(unit):
		return fail(ERR_NOT_ACTIVE)
	if str(unit.side) != str(state.active_side):
		return fail(ERR_NOT_YOUR_TURN)
	if not ActionRulesScript.can_move(unit):
		return fail(ERR_CANNOT_ACT)
	if not can_move_to(state, unit, candidate):
		return fail(ERR_OCCUPIED if state.board.is_occupied(candidate) else ERR_INVALID_CELL)

	var old_center := DataScript.center_of(unit)
	var form := DataScript.form_of(unit)
	var radius := maxi(1, int(form.get("footprint_radius", DataScript.DEFAULT_FOOTPRINT_RADIUS)))
	var cells := DataScript.square_cells(candidate, radius)
	if not state.board.move_footprint(caster_id, cells):
		return fail(ERR_OCCUPIED)
	unit.pos = candidate
	form["center"] = candidate
	unit.fatian_form = form
	ProtectionShieldRulesScript.end_on_leave_cell(state, unit, old_center, "moved")
	unit.mark_moved()
	var event := {
		"type": EVENT_MOVE,
		"caster_id": caster_id,
		"side": str(unit.side),
		"from": {"col": old_center.x, "row": old_center.y},
		"to": {"col": candidate.x, "row": candidate.y},
	}
	DataScript.record_events(state, [event])
	return {
		"ok": true,
		"error_code": "",
		"caster_id": caster_id,
		"from": old_center,
		"to": candidate,
		"events": [event],
	}


# ---------------------------------------------------------------------------
# 内部工具
# ---------------------------------------------------------------------------

## 释放瞬间内圈地面宝器的「先拾取再展开」（确定性 row/col 顺序，不移动中心格）。
static func _pickup_ring_treasures(state, caster, effect: Dictionary) -> Array:
	var picked: Array = []
	for cell in DataScript.sorted_ring(
		Vector2i(caster.pos),
		maxi(1, int(effect.get("move_radius", DataScript.DEFAULT_MOVE_RADIUS)))
	):
		if not state.board.has_ground_treasure(cell):
			continue
		var result: Dictionary = TreasureRulesScript.pickup_ground_no_move(
			state.board, caster, cell, DataScript.abilities_of(state)
		)
		if bool(result.get("ok", false)):
			picked.append({
				"cell": {"col": cell.x, "row": cell.y},
				"treasure_id": str(result.get("treasure_id", "")),
				"equipped": bool(result.get("equipped", false)),
				"gained": (result.get("gained", []) as Array).duplicate(),
			})
	return picked


static func fail(error_code: String) -> Dictionary:
	return {
		"ok": false,
		"error_code": error_code,
		"caster_id": "",
		"center": Vector2i.ZERO,
		"cells": [],
		"events": [],
	}
