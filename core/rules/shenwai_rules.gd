class_name ShenwaiRules
extends RefCounted

## 猴哥 3★ 强化「身外化身」（2026-12-20，docs/decisions/0042）。
## 纯逻辑：数据驱动（效果类型 shenwai_clones），不按棋子 id 判机制；
## 不碰场景树 / 输入 / 网络 / 全局随机 / 文件 IO。所有随机来自房主注入的 BattleRNG。
## 数据读取 / 几何 / 事件构造在叶子模块 ShenwaiRulesData，公共 API 签名保持不变。

const DataScript := preload("res://core/rules/shenwai_rules_data.gd")
const FatianRulesDataScript := preload("res://core/rules/fatian_rules_data.gd")
const ActionRulesScript := preload("res://core/rules/action_rules.gd")
const ImmobilizeRulesScript := preload("res://core/rules/immobilize_rules.gd")
const ProtectionShieldRulesScript := preload("res://core/rules/protection_shield_rules.gd")
const StealthRulesScript := preload("res://core/rules/stealth_rules.gd")
const KeywordRulesScript := preload("res://core/rules/keyword_rules.gd")
const AttackRulesScript := preload("res://core/rules/attack_rules.gd")
const CombatResolutionScript := preload("res://core/rules/combat_resolution.gd")

const ENHANCEMENT_ID := DataScript.ENHANCEMENT_ID
const CLONE_DEF_ID := DataScript.CLONE_DEF_ID
const PHASE_TURN_ACTIONS := DataScript.PHASE_TURN_ACTIONS

const ERR_NO_MATCH := DataScript.ERR_NO_MATCH
const ERR_PHASE := DataScript.ERR_PHASE
const ERR_NOT_YOUR_TURN := DataScript.ERR_NOT_YOUR_TURN
const ERR_NO_CASTER := DataScript.ERR_NO_CASTER
const ERR_NO_EFFECT := DataScript.ERR_NO_EFFECT
const ERR_PENDING_MERGE := DataScript.ERR_PENDING_MERGE
const ERR_PENDING_CHEST := DataScript.ERR_PENDING_CHEST
const ERR_NOT_ENOUGH_GOLD := DataScript.ERR_NOT_ENOUGH_GOLD
const ERR_ALREADY_USED := DataScript.ERR_ALREADY_USED
const ERR_CANNOT_ACT := DataScript.ERR_CANNOT_ACT
const ERR_NOT_ENOUGH_ENEMIES := DataScript.ERR_NOT_ENOUGH_ENEMIES
const ERR_CLONES_ALIVE := DataScript.ERR_CLONES_ALIVE
const ERR_FATIAN_ACTIVE := DataScript.ERR_FATIAN_ACTIVE
const ERR_NO_EMPTY_CELL := DataScript.ERR_NO_EMPTY_CELL


# --- 数据读取（委托叶子模块） ---

static func is_shenwai_ability(ability: Dictionary) -> bool:
	return DataScript.is_shenwai_ability(ability)


## 分身识别只读公开绑定字段（与视图层 shenwai_art.is_clone 同一口径），不按 def_id 硬编码。
static func is_clone(unit) -> bool:
	if unit == null or not unit.has_method("is_alive"):
		return false
	return not str(unit.get("shenwai_caster_id")).is_empty()


static func clones_of(state, side := "", caster_id := "") -> Array:
	var result: Array = []
	if state == null:
		return result
	for unit in state.units_by_entry(side):
		if is_clone(unit) and unit.is_alive() \
			and (caster_id == "" or str(unit.shenwai_caster_id) == caster_id):
			result.append(unit)
	return result


# --- 释放校验 ---

## 返回 "" 或错误码。失败不扣金、不耗行动、不产事件。
static func check(state, caster, ability: Dictionary) -> String:
	if state == null:
		return ERR_NO_MATCH
	if not DataScript.is_shenwai_ability(ability):
		return ERR_NO_EFFECT
	var effect := DataScript.clone_effect(ability)
	if str(ability.get("action_cost", "action")) != "action":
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
	if not ActionRulesScript.can_use_action_skill(caster):
		return ERR_CANNOT_ACT
	var player = state.get_player(str(caster.side))
	if player == null:
		return ERR_NOT_YOUR_TURN
	if int(player.gold) < maxi(0, int(ability.get("gold_cost", 0))):
		return ERR_NOT_ENOUGH_GOLD
	if DataScript.once_per_turn(effect) \
		and DataScript.used_this_turn(state, player, caster):
		return ERR_ALREADY_USED
	if DataScript.forbid_fatian(effect) and FatianRulesDataScript.is_active(caster):
		return ERR_FATIAN_ACTIVE
	if DataScript.enemy_count(state, caster, DataScript.count_radius(effect)) \
		< DataScript.enemy_threshold(effect):
		return ERR_NOT_ENOUGH_ENEMIES
	if DataScript.one_batch_per_side(effect) and not clones_of(state, str(caster.side)).is_empty():
		return ERR_CLONES_ALIVE
	var pools := DataScript.summon_pools(state, Vector2i(caster.pos), str(caster.side), effect)
	if DataScript.summon_count(state, caster, effect, pools) <= 0:
		return ERR_NO_EMPTY_CELL
	return ""


static func can_cast(state, caster, ability: Dictionary) -> bool:
	return check(state, caster, ability) == ""


# --- 施放 ---

## rng 为房主注入的 BattleRNG；pieces 为 ConfigDB.pieces（提供分身 def）。
static func apply(
	state, caster_id: String, ability: Dictionary, rng = null, pieces: Dictionary = {}
) -> Dictionary:
	if state == null:
		return fail(ERR_NO_MATCH)
	var caster = state.find_unit(caster_id)
	var code := check(state, caster, ability)
	if code != "":
		return fail(code)
	var effect := DataScript.clone_effect(ability)
	var clone_def: Dictionary = DataScript.clone_def(pieces, DataScript.clone_def_id(effect))
	if clone_def.is_empty():
		return fail(ERR_NO_EFFECT)
	var pools := DataScript.summon_pools(state, Vector2i(caster.pos), str(caster.side), effect)
	var count := DataScript.summon_count(state, caster, effect, pools)
	if count <= 0:
		return fail(ERR_NO_EMPTY_CELL)
	var chosen := DataScript.pick_summon_cells(pools, count, rng)
	var ordered := DataScript.order_entry_seq(chosen, str(caster.side), effect)
	var infos: Array = []
	for i in ordered.size():
		infos.append(DataScript.summon_clone(state, caster, clone_def, effect, ordered[i], i + 1))

	var player = state.get_player(str(caster.side))
	player.gold = maxi(0, int(player.gold) - maxi(0, int(ability.get("gold_cost", 0))))
	if str(ability.get("action_cost", "action")) == "action":
		caster.mark_action_skill_used()
	if DataScript.once_per_turn(effect):
		DataScript.cast_records(state)[str(caster.side)] = int(player.own_turn_index)
	state.shenwai_clone_seq = int(state.shenwai_clone_seq) + infos.size()
	var event := DataScript.summon_event(caster_id, infos, infos.size())
	record_events(state, [event])
	return {
		"ok": true,
		"error_code": "",
		"caster_id": caster_id,
		"clone_ids": DataScript.clone_ids(infos),
		"count": infos.size(),
		"events": [event],
	}


# --- 己方回合开始：自动前进 ---

static func auto_move(state, side: String, abilities: Dictionary = {}, rng = null) -> Array:
	var events: Array = []
	if state == null or state.board == null or state.is_match_over():
		return events
	var effect := DataScript.clone_effect(abilities.get(ENHANCEMENT_ID, {}))
	var blockers := DataScript.move_blockers(effect)
	var step := DataScript.forward_step(effect, side)
	if step == 0:
		return events
	var dirs: Array[Vector2i] = [Vector2i(-1, step), Vector2i(0, step), Vector2i(1, step)]
	for clone in state.units_by_entry(side):
		if not is_clone(clone) or not clone.is_alive():
			continue
		if ImmobilizeRulesScript.blocks(clone, "move"):
			continue
		var from := Vector2i(clone.pos)
		var open: Array[Vector2i] = []
		for delta in dirs:
			var to := from + delta
			if not DataScript.cell_blocked(state, to, blockers):
				open.append(to)
		if open.is_empty():
			continue
		var to: Vector2i = open[0 if rng == null else int(rng.randi_range(0, open.size() - 1))]
		state.board.remove_at(from)
		state.board.place(clone.battle_unit_id, to)
		clone.pos = to
		ProtectionShieldRulesScript.end_on_leave_cell(state, clone, from, "moved")
		events.append(DataScript.move_event(clone.battle_unit_id, from, to))
	return events


# --- 己方回合结束：自动攻击 ---

static func auto_attack(state, side: String, rng = null, abilities: Dictionary = {}) -> Array:
	var events: Array = []
	if state == null or state.board == null or state.is_match_over():
		return events
	var effect := DataScript.clone_effect(abilities.get(ENHANCEMENT_ID, {}))
	# 反伤公开事件：跨所有分身累积一批，本命令末尾一次性写入（与 attack_rules 同一字段映射）。
	# 分身本身不带吸血关键词，吸血忽略；cell 取受反伤的攻击者（分身）所在格。
	var thorns_batch: Array = []
	for clone in state.units_by_entry(side):
		if not is_clone(clone) or not clone.is_alive():
			continue
		if ImmobilizeRulesScript.blocks(clone, "attack"):
			continue
		var targets := attack_targets(state, clone, effect)
		if targets.is_empty():
			continue
		var cells: Array[Vector2i] = []
		for cell in targets:
			cells.append(cell)
		var index := 0 if rng == null else int(rng.randi_range(0, cells.size() - 1))
		var target_cell: Vector2i = DataScript.sorted_cells(cells)[index]
		var target = state.find_unit(str(targets[target_cell]))
		if target == null or not target.is_alive():
			continue
		events.append(_resolve_attack(state, clone, target, target_cell, thorns_batch, abilities))
	if not thorns_batch.is_empty():
		state.thorns_events = thorns_batch
		state.thorns_seq = int(state.thorns_seq) + 1
	return events


## 以分身为中心 5×5 的合法自动攻击目标：cell(Vector2i) -> unit_id。
static func attack_targets(state, clone, effect: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	if state == null or state.board == null or clone == null:
		return result
	var center := Vector2i(clone.pos)
	for cell in DataScript.square_cells(center, DataScript.attack_radius(effect)):
		if cell == center or not state.board.is_inside(cell):
			continue
		var target = state.find_unit(str(state.board.unit_at(cell)))
		if not _attackable(clone, target, effect):
			continue
		result[cell] = str(target.battle_unit_id)
	if result.is_empty() or not DataScript.flag(effect, "honor_taunt", true):
		return result
	var taunts: Dictionary = {}
	for cell in result:
		var target = state.find_unit(str(result[cell]))
		if target != null and KeywordRulesScript.taunt_active(target):
			taunts[cell] = result[cell]
	return taunts if not taunts.is_empty() else result


static func _attackable(clone, target, effect: Dictionary) -> bool:
	if target == null or not target.is_alive() or str(target.side) == str(clone.side):
		return false
	if DataScript.flag(effect, "attack_exclude_shield", true) \
		and ProtectionShieldRulesScript.blocks_targeting(target):
		return false
	if is_clone(target) and not DataScript.flag(effect, "attack_include_clone", true):
		return false
	if DataScript.flag(effect, "attack_exclude_stealth", true) \
		and StealthRulesScript.blocks_targeting(str(clone.side), target, clone):
		return false
	if bool(target.is_hero) and not DataScript.flag(effect, "attack_include_hero", true):
		return false
	return true


static func _resolve_attack(
	state, clone, target, cell: Vector2i, thorns_batch: Array, abilities: Dictionary = {}
) -> Dictionary:
	var raw := AttackRulesScript.damage_for(state, clone, target, {})
	# abilities 透传：分身普攻命中卵神时，受击方被动2 按数据生效；
	# coin_flip_rng 留空 → resolve_basic_attack 从对局种子派生独立流（不消耗 effect_rng）。
	var resolution := CombatResolutionScript.resolve_basic_attack(
		state, clone, target, raw, false, abilities
	)
	# 反伤事件字段映射与 attack_rules.gd 一致；cell 取分身（反伤承受者）所在格。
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
			"cell": {"col": clone.pos.x, "row": clone.pos.y},
		})
	var damage := int(resolution.get("reported_damage", 0))
	var died: bool = target.hp <= 0
	return DataScript.attack_event(
		str(clone.battle_unit_id), str(target.battle_unit_id), cell, damage, died
	)


# --- 生命周期：消散 / 清理 ---

## 施法者离场（死亡 / 出售 / 三合等）时消散其名下分身。
static func dispel_for_caster(state, caster_id: String, reason := "caster_left") -> Array:
	var events: Array = []
	if state == null or caster_id == "":
		return events
	for clone in state.units_by_entry():
		if is_clone(clone) and str(clone.shenwai_caster_id) == caster_id:
			events.append(DataScript.dispel_event(clone.battle_unit_id, reason))
			_remove_clone(state, clone)
	if not events.is_empty():
		record_events(state, events)
	return events


## 施法者是否仍「存在」：棋盘单位，或救命毫毛救回后保留原 unit_id 的备战席棋子。
## find_unit 只查 player.units（不含 bench），毫毛救回会把猴哥移入 bench[] 保留同 unit_id，
## 此时分身不能被当成孤儿消散；真正死亡 / 出售 / 三合才由 caster_death/sell/merge 钩子消散。
static func _caster_present(state, caster_id: String) -> bool:
	if caster_id == "":
		return false
	if state.find_unit(caster_id) != null:
		return true
	for side in ["player", "enemy"]:
		var player = state.get_player(side)
		if player == null:
			continue
		player.ensure_bench()
		for i in player.bench.size():
			if player.bench_is_chest(i):
				continue
			if player.bench_unit_id(i) == caster_id and not player.bench_piece(i).is_empty():
				return true
	return false


## 兜底：清理施法者 unit_id 已不存在的孤儿分身（出售 / 三合等入口调用）。
static func dispel_orphans(state) -> Array:
	var events: Array = []
	if state == null:
		return events
	var orphan_ids: Array = []
	for clone in state.units_by_entry():
		if not is_clone(clone) or not clone.is_alive():
			continue
		if not _caster_present(state, str(clone.shenwai_caster_id)):
			orphan_ids.append(clone.battle_unit_id)
	for clone_id in orphan_ids:
		var clone = state.find_unit(clone_id)
		if clone == null:
			continue
		events.append(DataScript.dispel_event(clone_id, "caster_left"))
		_remove_clone(state, clone)
	if not events.is_empty():
		record_events(state, events)
	return events


## 重赛 / 返回大厅：清空所有分身。
static func clear_all(state, reason := "rematch") -> Array:
	var events: Array = []
	if state == null:
		return events
	for clone in state.units_by_entry():
		if not is_clone(clone):
			continue
		events.append(DataScript.dispel_event(clone.battle_unit_id, reason))
		_remove_clone(state, clone)
	if not events.is_empty():
		record_events(state, events)
	return events


static func _remove_clone(state, clone) -> void:
	if state.board != null and state.board.unit_at(clone.pos) == clone.battle_unit_id:
		state.board.remove_at(clone.pos)
	ProtectionShieldRulesScript.end_shield_on_unit(state, clone, "clone_dispelled")
	state.clear_marks_targeting(clone.battle_unit_id)
	var player = state.get_player(str(clone.side))
	if player != null:
		player.remove_unit(clone.battle_unit_id)
	clone.alive = false
	clone.pending_death = false


## 公开事件入账（房主唯一权威）：本局全量公开事件按发生顺序累积；
## shenwai_seq == shenwai_events.size()（每条 +1，单调递增），客机按事件回放、不本地掷骰。
static func record_events(state, events: Array) -> void:
	if state == null or events.is_empty():
		return
	state.shenwai_events.append_array(events.duplicate(true))
	state.shenwai_seq = int(state.shenwai_events.size())


static func fail(error_code: String) -> Dictionary:
	return {"ok": false, "error_code": error_code, "events": []}
