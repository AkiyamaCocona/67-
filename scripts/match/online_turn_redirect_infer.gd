extends RefCounted

## 客机「仅被迷途重定向的普攻」表现反推叶子（reviewer I1）：
## 当快照新增 confusion_redirect(action=="attack") 且无 misdirect_attack 事件时，攻击仍只有
## attack_events 三字段；旧 HP 差反推会因同阵营 / 射程外 / 隐身 / 被嘲讽等被重定向目标跳过。
## 本叶子按 attack_events 的 attacker / target / target_cell 强制目标反推：HP 差 + 攻击者
## proxy 的射程表现 / 宝器攻击表现 / 真伤 / 火眼加成；不校验同阵营与射程；格原样保真
## （缺省回退目标 pos）。只读公开信息，不改 state、不执行规则、不预测；无新命令/signal/隐藏信息。

const AttackInferScript := preload("res://scripts/match/online_turn_attack_infer.gd")
const TreasureRulesScript := preload("res://core/rules/treasure_rules.gd")


## 新增切片里是否有攻击类迷途重定向（action=="attack"）。
static func has_attack_redirect(events: Array) -> bool:
	for raw in events:
		if typeof(raw) == TYPE_DICTIONARY \
			and str((raw as Dictionary).get("type", "")) == "confusion_redirect" \
			and str((raw as Dictionary).get("action", "")) == "attack":
			return true
	return false


## 公开攻击事件的 target_cell（{"col":int,"row":int}）→ Vector2i；缺省/非法回退哨兵。
static func event_target_cell(event: Dictionary) -> Vector2i:
	var raw = event.get("target_cell", null)
	if typeof(raw) != TYPE_DICTIONARY:
		return Vector2i(-1, -1)
	var cell: Dictionary = raw
	var col = cell.get("col", null)
	var row = cell.get("row", null)
	if typeof(col) != TYPE_INT and typeof(col) != TYPE_FLOAT:
		return Vector2i(-1, -1)
	if typeof(row) != TYPE_INT and typeof(row) != TYPE_FLOAT:
		return Vector2i(-1, -1)
	return Vector2i(int(col), int(row))


## 强制目标反推（重定向普攻）：不校验同阵营 / 射程 / footprint；目标不在 units_before → {}。
static func infer_forced_attack_visual(
	state, units_before: Dictionary, attacker_id: String, target_id: String,
	target_cell: Vector2i, treasures: Dictionary
) -> Dictionary:
	var target_raw = units_before.get(target_id, null)
	if target_id == "" or typeof(target_raw) != TYPE_DICTIONARY:
		return {}
	var target_info: Dictionary = target_raw
	var attacker = state.find_unit(attacker_id)
	if attacker == null:
		var attacker_raw = units_before.get(attacker_id, null)
		if typeof(attacker_raw) != TYPE_DICTIONARY:
			return {}
		attacker = AttackInferScript.before_unit(attacker_id, attacker_raw)
	var attacker_info: Dictionary = units_before.get(attacker_id, {})
	var after = state.find_unit(target_id)
	var before_hp := int(target_info.get("hp", 0))
	var after_hp := int(after.hp) if after != null else 0
	var bonus := 0
	if not bool(attacker.is_hero) and not bool(target_info.get("is_hero", false)) \
		and int(attacker_info.get("mark_turns", 0)) > 0 \
		and str(attacker_info.get("mark_target", "")) == target_id:
		bonus = 2
	var profile: Dictionary = TreasureRulesScript.effective_attack(attacker, treasures)
	var shield_immune: Array = []
	if bool(target_info.get("shielded", false)):
		shield_immune.append(target_id)
	var target_pos: Vector2i = target_info.get("pos", Vector2i.ZERO)
	var cell: Vector2i = target_cell if target_cell != Vector2i(-1, -1) else target_pos
	return {
		"attacker": attacker_id,
		"target": target_id,
		"damage": maxi(0, before_hp - maxi(0, after_hp)),
		"ranged": int(profile.get("rng", attacker.rng)) > 1,
		"huoyan_bonus": bonus,
		"attack_fx": AttackInferScript.inferred_attack_fx(
			attacker, attacker_id, units_before, treasures
		),
		"true_damage": AttackInferScript.inferred_true_damage(
			attacker, attacker_id, units_before, treasures
		),
		"shield_immune": shield_immune,
		"target_cell": cell,
	}


## 重定向普攻表现入口：优先强制目标反推；目标不在 units_before 时回退旧 HP 差反推。
static func infer_redirect_attack_visual(
	state, units_before: Dictionary, acted_before: Dictionary,
	attacker_id: String, target_id: String, target_cell: Vector2i, treasures: Dictionary
) -> Dictionary:
	var forced := infer_forced_attack_visual(
		state, units_before, attacker_id, target_id, target_cell, treasures
	)
	if not forced.is_empty():
		return forced
	var inferred: Dictionary = AttackInferScript.infer_attack_visual(
		state, units_before, acted_before, target_cell, treasures
	)
	if inferred.is_empty():
		return {}
	var fallback := inferred.duplicate()
	if attacker_id != "":
		fallback["attacker"] = attacker_id
	if target_id != "":
		fallback["target"] = target_id
	return fallback
