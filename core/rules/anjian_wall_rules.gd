class_name AnjianWallRules
extends RefCounted

## 保安 2★/3★ 主动技能「安检」与安检墙规则（decisions/0046）：
## - 数据驱动：类型来自 ability effects `wall_placement`（不按技能/棋子 id 判断）；
## - 施放：消耗行动技能额度 + 金币，失败零副作用；中格完全空格，左右邻格各自独立（1×3/1×2/1×1）；
## - 墙不是单位（独立 board 墙层），整面墙共用血池（每格 30），hp<=0 整面摧毁；
## - 只有敌方普通攻击可打墙（按格判射程、不套嘲讽），技能不能选墙，己方无法攻击；
## - 不写 attack_events 等其它事件数组、不调 check_match_end、不触发任何单位联动。
## 纯逻辑：不碰场景树、输入、网络、文件 IO、随机。
const Data := preload("res://core/rules/anjian_wall_rules_data.gd")
const ActionRulesScript := preload("res://core/rules/action_rules.gd")
const AttackRulesScript := preload("res://core/rules/attack_rules.gd")
const PHASE_TURN_ACTIONS := "TURN_ACTIONS"
const ERR_NO_MATCH := Data.ERR_NO_MATCH
const ERR_PHASE := Data.ERR_PHASE
const ERR_NOT_YOUR_TURN := Data.ERR_NOT_YOUR_TURN
const ERR_PENDING_MERGE := Data.ERR_PENDING_MERGE
const ERR_PENDING_CHEST := Data.ERR_PENDING_CHEST
const ERR_NO_CASTER := Data.ERR_NO_CASTER
const ERR_NO_ABILITY := Data.ERR_NO_ABILITY
const ERR_NO_EFFECT := Data.ERR_NO_EFFECT
const ERR_CANNOT_ACT := Data.ERR_CANNOT_ACT
const ERR_NOT_ENOUGH_GOLD := Data.ERR_NOT_ENOUGH_GOLD
const ERR_WALL_EXISTS := Data.ERR_WALL_EXISTS
const ERR_INVALID_CELL := Data.ERR_INVALID_CELL
const ERR_OCCUPIED := Data.ERR_OCCUPIED
const ERR_NO_EMPTY_CELL := Data.ERR_NO_EMPTY_CELL
const ERR_WALL_NOT_FOUND := Data.ERR_WALL_NOT_FOUND
const ERR_FRIENDLY_WALL := Data.ERR_FRIENDLY_WALL
const ERR_OUT_OF_RANGE := Data.ERR_OUT_OF_RANGE
const ERR_INVALID_TARGET := Data.ERR_INVALID_TARGET
const ERR_CANNOT_ATTACK := Data.ERR_CANNOT_ATTACK


static func fail(error_code: String) -> Dictionary:
	return {"ok": false, "error_code": error_code, "events": []}


static func is_anjian_ability(ability: Dictionary) -> bool:
	return Data.is_anjian_ability(ability)


## 合法选点（UI 高亮/技能栏）：需基础状态/存活/当前方/技能/可行动/无自有墙（不要求金币）。
static func target_cells(state, caster, ability: Dictionary) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if _check_context(state, caster, ability, false) != "":
		return result
	var range_value := Data.target_range(ability)
	var center: Vector2i = caster.pos
	for dy in range(-range_value, range_value + 1):
		for dx in range(-range_value, range_value + 1):
			if dx == 0 and dy == 0:
				continue
			if maxi(absi(dx), absi(dy)) > range_value:
				continue
			var cell: Vector2i = center + Vector2i(dx, dy)
			if not state.board.is_inside(cell) or state.board.is_occupied(cell):
				continue
			result.append(cell)
	return result


static func can_target_cell(state, caster, ability: Dictionary, cell: Vector2i) -> bool:
	return check_cast(state, caster, ability, cell) == ""


## 施放完整校验（校验先行、零副作用）；返回 "" 或错误码（顺序固定）。
static func check_cast(state, caster, ability: Dictionary, cell: Vector2i) -> String:
	var code := _check_context(state, caster, ability, true)
	if code != "":
		return code
	var board = state.board
	if not board.is_inside(cell) or cell == caster.pos:
		return Data.ERR_INVALID_CELL
	var delta: Vector2i = cell - caster.pos
	var dist := maxi(absi(delta.x), absi(delta.y))
	if dist < 1 or dist > Data.target_range(ability):
		return Data.ERR_INVALID_CELL
	if board.is_occupied(cell):
		return Data.ERR_OCCUPIED
	return ""


## 技能栏可用性：完整校验（含金币与无自有墙）+ 4C 内至少有一个合法中格。
static func can_cast_any(state, caster, ability: Dictionary) -> String:
	var code := _check_context(state, caster, ability, true)
	if code != "":
		return code
	if target_cells(state, caster, ability).is_empty():
		return Data.ERR_NO_EMPTY_CELL
	return ""


## 施放安检：成功才扣金、耗行动、生成墙并追加 spawn 事件。
static func apply(state, caster_id: String, ability: Dictionary, cell: Vector2i) -> Dictionary:
	if state == null:
		return fail(Data.ERR_NO_MATCH)
	var caster = state.find_unit(caster_id)
	var code := check_cast(state, caster, ability, cell)
	if code != "":
		return fail(code)
	var board = state.board
	var effect: Dictionary = Data.wall_effect(ability)
	var cells: Array[Vector2i] = Data.wall_cells_at(board, cell, effect, int(caster.star))
	if cells.is_empty():
		return fail(Data.ERR_NO_EMPTY_CELL)
	var serial := int(state.next_wall_serial)
	var wall_id := Data.wall_id_for(serial, effect)
	var hp := Data.wall_hp_for(cells.size(), effect, int(caster.star))
	var flags: Dictionary = Data.wall_movement_flags(effect)
	var placed: bool = board.place_wall(
		wall_id, str(caster.battle_unit_id), str(caster.side), cells, hp, hp,
		bool(flags.get("blocks_enemy_movement", true)),
		bool(flags.get("ally_pass_through", true))
	)
	if not placed:
		return fail(Data.ERR_OCCUPIED)
	var player = state.get_player(str(caster.side))
	state.next_wall_serial = serial + 1
	player.gold = maxi(0, int(player.gold) - Data.gold_cost_for(ability))
	caster.mark_action_skill_used()
	var event := Data.make_spawn_event(
		wall_id, str(caster.battle_unit_id), str(caster.side), cells, hp, hp
	)
	_append_events(state, [event])
	return {
		"ok": true,
		"error_code": "",
		"wall_id": wall_id,
		"owner_id": str(caster.battle_unit_id),
		"owner_side": str(caster.side),
		"cells": cells.duplicate(true),
		"hp": hp,
		"max_hp": hp,
		"events": [event],
		"wall_event": event,
	}


static func owner_wall_ids(state, owner_id: String) -> Array[String]:
	if state == null or state.board == null or owner_id == "":
		var empty: Array[String] = []
		return empty
	return state.board.walls_owner_walls(owner_id)


static func active_wall_for_owner(state, owner_id: String) -> Dictionary:
	if state == null or state.board == null:
		return {}
	var ids := owner_wall_ids(state, owner_id)
	if ids.is_empty():
		return {}
	return state.board.wall_info(ids[0])


## 该 owner 是否已达同时墙数上限（默认 max_active_per_caster = 1）。
static func has_owner_wall(state, owner_id: String, ability: Dictionary = {}) -> bool:
	var limit := Data.DEFAULT_MAX_ACTIVE_PER_CASTER
	if not ability.is_empty():
		limit = Data.max_active_per_caster(Data.wall_effect(ability))
	return owner_wall_ids(state, owner_id).size() >= maxi(1, limit)


## 攻击墙目标：射程内属于敌方墙的格 -> wall_id（不套嘲讽；不要求任何单位目标存在）。
static func attackable_wall_targets(
	state, attacker, treasures: Dictionary = {}
) -> Dictionary:
	var result: Dictionary = {}
	if state == null or state.board == null or attacker == null:
		return result
	if state.is_match_over() or str(state.phase) != PHASE_TURN_ACTIONS:
		return result
	if state.is_pending_merge() or state.is_pending_chest():
		return result
	if not attacker.is_alive() or str(attacker.side) != str(state.active_side):
		return result
	if not _can_attack_now(attacker):
		return result
	for cell in AttackRulesScript.attack_range_cells(state, attacker, treasures):
		var wall_id: String = state.board.wall_at(cell)
		if wall_id == "":
			continue
		var info: Dictionary = state.board.wall_info(wall_id)
		if info.is_empty() or str(info.get("owner_side", "")) == str(attacker.side):
			continue
		result[cell] = wall_id
	return result


## 攻击墙校验（"" 或错误码）；target_cell 哨兵 (-1,-1) 回退墙中间格；按格判射程。
static func check_attack_wall(
	state, attacker, wall_id: String, target_cell: Vector2i,
	treasures: Dictionary = {}
) -> String:
	if state == null:
		return Data.ERR_NO_MATCH
	if state.is_match_over() or str(state.phase) != PHASE_TURN_ACTIONS:
		return Data.ERR_PHASE
	if state.is_pending_merge():
		return Data.ERR_PENDING_MERGE
	if state.is_pending_chest():
		return Data.ERR_PENDING_CHEST
	if state.board == null:
		return Data.ERR_NO_MATCH
	if attacker == null or not attacker.is_alive():
		return Data.ERR_NO_CASTER
	if str(attacker.side) != str(state.active_side):
		return Data.ERR_NOT_YOUR_TURN
	if not _can_attack_now(attacker):
		return Data.ERR_CANNOT_ATTACK
	var info: Dictionary = state.board.wall_info(wall_id)
	if info.is_empty():
		return Data.ERR_WALL_NOT_FOUND
	if str(info.get("owner_side", "")) == str(attacker.side):
		return Data.ERR_FRIENDLY_WALL
	var cells: Array = info.get("cells", [])
	if cells.is_empty():
		return Data.ERR_WALL_NOT_FOUND
	var resolved := _resolve_target_cell(target_cell, cells)
	if resolved == Vector2i(-1, -1):
		return Data.ERR_INVALID_TARGET
	if not AttackRulesScript.attack_range_cells(state, attacker, treasures).has(resolved):
		return Data.ERR_OUT_OF_RANGE
	return ""


## 普通攻击安检墙：只改墙血/墙层、写 wall_events，并让攻击者照常破隐 + mark_attack。
## 不写其它事件数组、不调 check_match_end、不触碰任何单位 HP/关键词/被动/护盾/反击。
static func attack_wall(
	state, attacker_id: String, wall_id: String, target_cell: Vector2i,
	treasures: Dictionary = {}
) -> Dictionary:
	if state == null:
		return fail(Data.ERR_NO_MATCH)
	var attacker = state.find_unit(attacker_id)
	var code := check_attack_wall(state, attacker, wall_id, target_cell, treasures)
	if code != "":
		return fail(code)
	var board = state.board
	var info: Dictionary = board.wall_info(wall_id)
	var cells: Array = info.get("cells", [])
	var resolved := _resolve_target_cell(target_cell, cells)
	var raw := maxi(1, Data.wall_damage_for(state, attacker, treasures))
	var old_hp := maxi(0, int(info.get("hp", 0)))
	var applied := maxi(0, mini(raw, old_hp))
	var new_hp := maxi(0, old_hp - applied)
	board.set_wall_hp(wall_id, new_hp)
	var owner_id := str(info.get("owner_id", ""))
	var owner_side := str(info.get("owner_side", ""))
	var max_hp := maxi(0, int(info.get("max_hp", 0)))
	var damaged := Data.make_damaged_event(
		wall_id, owner_id, owner_side, str(attacker.battle_unit_id), resolved,
		cells, applied, new_hp, max_hp, Data.wall_damaged_ranged(attacker, treasures)
	)
	var events: Array = [damaged]
	var destroyed := new_hp <= 0
	var result_cells: Array = cells
	if destroyed:
		var removed: Dictionary = board.remove_wall(wall_id)
		if not removed.is_empty():
			result_cells = removed.get("cells", cells)
		events.append(Data.make_destroyed_event(wall_id, owner_id, owner_side, result_cells))
	attacker.break_stealth()
	attacker.mark_attack()
	_append_events(state, events)
	return {
		"ok": true,
		"error_code": "",
		"wall_id": wall_id,
		"damage": applied,
		"hp": new_hp,
		"max_hp": max_hp,
		"destroyed": destroyed,
		"cells": result_cells.duplicate(true),
		"target_cell": resolved,
		"events": events,
		"wall_event": damaged,
	}


## 三合来源旧 unit_id 列表（棋盘副本 unit / 备战席副本保留的 unit_id；去重保序）。
static func merge_source_unit_ids(player, selected: Array) -> Array:
	var ids: Array = []
	if player == null or typeof(selected) != TYPE_ARRAY:
		return ids
	for copy in selected:
		if typeof(copy) != TYPE_DICTIONARY:
			continue
		var data: Dictionary = copy
		var unit_id := ""
		if str(data.get("kind", "")) == "board":
			var unit = data.get("unit", null)
			if unit != null:
				unit_id = str(unit.battle_unit_id)
		else:
			unit_id = str(player.bench_unit_id(int(data.get("index", -1))))
		if unit_id != "" and not ids.has(unit_id):
			ids.append(unit_id)
	return ids
## 三合结果预留新 unit_id：仅当旧 unit_ids 名下确有活跃墙时生成新 id 并转绑（不消散/不产事件）；
## 无墙返回 ""（不占 serial、不加 bench/pending 字段，旧路径行为不变）。
static func reserve_merge_unit_id(state, player, old_ids: Array, piece_id: String) -> String:
	if state == null or state.board == null or player == null or old_ids.is_empty():
		return ""
	var owner_ids: Dictionary = {}
	for value in old_ids:
		if str(value) != "": owner_ids[str(value)] = true
	var has_wall := false
	for wall_id in state.board.wall_ids():
		var info: Dictionary = state.board.wall_info(wall_id)
		if owner_ids.has(str(info.get("owner_id", ""))):
			has_wall = true
			break
	if not has_wall:
		return ""
	# 避让待放置（head + 队列）已预留的 unit_id，防重号。
	var unit_id := Data.reserve_unique_unit_id(player, piece_id, Data.pending_reserved_ids(state))
	rebind_owner(state, old_ids, unit_id)
	return unit_id


## 三合转绑：被合并旧 unit_ids 名下的所有活跃墙 owner_id 改为 new_unit_id（不消散、不产事件）。
static func rebind_owner(state, old_unit_ids: Array, new_unit_id: String) -> void:
	if state == null or state.board == null or new_unit_id == "":
		return
	var old_ids: Dictionary = {}
	for value in old_unit_ids:
		var text := str(value)
		if text != "":
			old_ids[text] = true
	if old_ids.is_empty():
		return
	for wall_id in state.board.wall_ids():
		var info: Dictionary = state.board.wall_info(wall_id)
		if info.is_empty():
			continue
		if old_ids.has(str(info.get("owner_id", ""))):
			state.board.rebind_wall_owner(wall_id, new_unit_id)


## 施放上下文校验（不含选点）；check_gold=false 供 UI 高亮。
static func _check_context(
	state, caster, ability: Dictionary, check_gold := true
) -> String:
	if state == null:
		return Data.ERR_NO_MATCH
	if not Data.is_supported_cast_ability(ability):
		return Data.ERR_NO_EFFECT
	if state.is_match_over() or str(state.phase) != PHASE_TURN_ACTIONS:
		return Data.ERR_PHASE
	if state.is_pending_merge():
		return Data.ERR_PENDING_MERGE
	if state.is_pending_chest():
		return Data.ERR_PENDING_CHEST
	if state.board == null:
		return Data.ERR_NO_MATCH
	if caster == null or not caster.is_alive() or bool(caster.is_hero):
		return Data.ERR_NO_CASTER
	if str(state.board.unit_at(caster.pos)) != str(caster.battle_unit_id):
		return Data.ERR_NO_CASTER
	if str(caster.side) != str(state.active_side):
		return Data.ERR_NOT_YOUR_TURN
	var ability_id := str(ability.get("id", ""))
	if ability_id == "" or not caster.abilities.has(ability_id):
		return Data.ERR_NO_ABILITY
	if not ActionRulesScript.can_use_action_skill(caster):
		return Data.ERR_CANNOT_ACT
	var player = state.get_player(str(caster.side))
	if player == null:
		return Data.ERR_NOT_YOUR_TURN
	if check_gold and int(player.gold) < Data.gold_cost_for(ability):
		return Data.ERR_NOT_ENOUGH_GOLD
	if has_owner_wall(state, str(caster.battle_unit_id), ability):
		return Data.ERR_WALL_EXISTS
	return ""


## 可普攻口径：与 AttackRules 一致（含风怒第二击 / 移动后普攻的 can_attack_extra）。
static func _can_attack_now(attacker) -> bool:
	if ActionRulesScript.can_attack(attacker):
		return true
	return ActionRulesScript.can_attack_extra(attacker)


static func _resolve_target_cell(target_cell: Vector2i, cells: Array) -> Vector2i:
	if cells.is_empty():
		return Vector2i(-1, -1)
	if target_cell == Vector2i(-1, -1):
		return cells[cells.size() / 2]
	if not cells.has(target_cell):
		return Vector2i(-1, -1)
	return target_cell


static func _append_events(state, events: Array) -> void:
	if state == null or events.is_empty():
		return
	state.wall_events.append_array(events)
	state.wall_seq = state.wall_events.size()
