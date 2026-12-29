extends RefCounted

## 客机攻击表现反推叶子（2026-12-29 从 online_turn_snapshot.gd 等价抽取，控制其行数）：
## 旧路径 = 用公开快照前后 HP / attacks_made / acted 差反推本次普攻表现（format 26 及更早缺省兼容）；
## 新路径（format 32）= 直接读误打误撞公开事件 misdirect_attack 的表现字段，跳过 HP 差反推。
## 只读公开信息，不改 state、不执行规则、不预测；180° 视角翻转由表现层处理。

const TargetingRulesScript := preload("res://core/rules/targeting_rules.gd")
const TreasureRulesScript := preload("res://core/rules/treasure_rules.gd")
const KeywordRulesScript := preload("res://core/rules/keyword_rules.gd")


## 快照前单位的轻量只读代理：攻击者在同一批次被荆棘打死并从快照移除后，
## 仍可用公开的射程/宝器信息做表现反推（不执行规则、不改 state）。
class BeforeUnit:
	var battle_unit_id := ""
	var side := ""
	var is_hero := false
	var pos := Vector2i.ZERO
	var attack_pattern := "orthogonal"
	var rng := 1
	var treasure_id := ""
	var transformed := false
	# 法天象地公开形态（format 25/26）：攻击者同批阵亡被快照移除后的兜底反推，
	# is_in_attack_range_to_cell → FatianRulesData.is_active / effective_attack_radius
	# 会读这两个字段；缺字段时 unit.get 返回 null、bool(null) 报 SCRIPT ERROR。
	# 从 before_info 捕获真值（客机镜像 form.center 是 Vector2i、attack_radius 是含宝器有效值，
	# 无 base_attack_radius → effective_attack_radius 直接用、不本地双算）。
	var fatian_active := false
	var fatian_form: Dictionary = {}

	func active_treasure_id() -> String:
		if transformed:
			return ""
		return treasure_id

	func is_transformed() -> bool:
		return transformed


## 快照前保存全部单位引用与 acted 标记（死亡单位会在 apply 时被移除，仍可用这些引用反推）。
static func capture_before_state(state) -> Dictionary:
	var units_before: Dictionary = {}
	var acted_before: Dictionary = {}
	for unit in state.get_units():
		if unit == null:
			continue
		# 法天象地公开形态兜底：同批阵亡的攻击者被 apply 移除后，其 fatian 状态
		# 只能来自这份快照前记录；deep copy 避免 apply 重建 form 时影响反推。
		var fatian_form = unit.get("fatian_form")
		units_before[unit.battle_unit_id] = {
			"fatian_active": bool(unit.get("fatian_active")),
			"fatian_form": (
				fatian_form.duplicate(true) if typeof(fatian_form) == TYPE_DICTIONARY else {}
			),
			"side": str(unit.side),
			"is_hero": bool(unit.is_hero),
			"pos": unit.pos,
			"hp": int(unit.hp),
			"mark_target": str(unit.mark_target_id()),
			"mark_turns": int(unit.mark_remaining_turns()),
			"treasure_id": str(unit.active_treasure_id()),
			"attack_pattern": str(unit.attack_pattern),
			"rng": int(unit.rng),
			"transformed": bool(unit.is_transformed()),
			"attacks_made": int(unit.attacks_made_this_turn),
			# 公开状态（用于反推保护罩免疫荆棘的表现；不新增命令/隐藏信息）。
			"shielded": bool(unit.has_protection_shield()),
			"thorns": int(KeywordRulesScript.thorns_value(unit)),
		}
		acted_before[unit.battle_unit_id] = bool(unit.has_acted_this_turn)
	return {"units_before": units_before, "acted_before": acted_before}


## 旧路径：HP 差反推本次普攻表现（与抽取前等价）。
static func infer_attack_visual(
	state, units_before: Dictionary, acted_before: Dictionary,
	target_cell := Vector2i(-1, -1), treasures: Dictionary = {}
) -> Dictionary:
	var live_ids: Dictionary = {}
	for attacker in state.get_units():
		if attacker == null:
			continue
		var live_id := str(attacker.battle_unit_id)
		live_ids[live_id] = true
		if not _attacked_this_snapshot(attacker, live_id, units_before, acted_before):
			continue
		var inferred := _infer_attack_from(
			attacker, live_id, state, units_before, treasures, false, target_cell
		)
		if not inferred.is_empty():
			return inferred
	# 攻击者被荆棘等同一批次效果打死并被快照移除：退回快照前记录的公开信息反推。
	# 此时拿不到移除后的 attacks_made，不再按 acted 过滤（风怒第二击前 acted 已是 true）。
	for before_id in units_before:
		var before_info = units_before[before_id]
		if typeof(before_info) != TYPE_DICTIONARY:
			continue
		var attacker_id := str(before_id)
		if live_ids.has(attacker_id):
			continue
		var proxy = before_unit(attacker_id, before_info)
		var inferred := _infer_attack_from(
			proxy, attacker_id, state, units_before, treasures, true, target_cell
		)
		if not inferred.is_empty():
			return inferred
	return {}


## 误打误撞公开事件（misdirect_attack）→ 攻击表现参数（跳过 HP 差反推 / 射程 / 阵营过滤）。
static func misdirect_visual_params(event: Dictionary) -> Dictionary:
	return {
		"attacker": str(event.get("attacker_id", "")),
		"target": str(event.get("actual_target_id", "")),
		"damage": maxi(0, int(event.get("damage", 0))),
		"ranged": bool(event.get("ranged", false)),
		"huoyan_bonus": maxi(0, int(event.get("huoyan_bonus", 0))),
		"attack_fx": str(event.get("attack_fx", "")),
		"true_damage": bool(event.get("true_damage", false)),
		"target_cell": event.get("actual_cell", Vector2i(-1, -1)),
		"immune": bool(event.get("immune", false)),
	}


## 全量累积事件数组切片 [from_seq, to_seq)：只取新增、深拷贝；索引越界自动收敛。
static func slice_new_events(all_raw, from_seq: int, to_seq: int) -> Array:
	var all: Array = all_raw if typeof(all_raw) == TYPE_ARRAY else []
	var start := clampi(from_seq, 0, all.size())
	var end := clampi(to_seq, start, all.size())
	var out: Array = []
	for i in range(start, end):
		if typeof(all[i]) == TYPE_DICTIONARY:
			out.append((all[i] as Dictionary).duplicate(true))
	return out


## 本快照是否发生了一次新的普通攻击：优先按公开 attacks_made 的前后变化判断，
## 风怒第二击时 has_acted_this_turn 早已是 true，只看 acted 变化会漏掉；
## 缺少 attacks_made 的旧调用/旧数据退回 acted 变化。
static func _attacked_this_snapshot(
	attacker, attacker_id: String, units_before: Dictionary, acted_before: Dictionary
) -> bool:
	var before_info: Dictionary = units_before.get(attacker_id, {})
	if before_info.has("attacks_made"):
		return int(attacker.attacks_made_this_turn) > int(before_info.get("attacks_made", 0))
	return bool(attacker.has_acted_this_turn) and not bool(acted_before.get(attacker_id, false))


## 单个候选攻击者找本次掉血的敌方目标；require_live_target=true 只用于已移除攻击者兜底，
## 避免把同时消失的目标误当初攻击者反向配对。
static func _infer_attack_from(
	attacker, attacker_id: String, state, units_before: Dictionary, treasures: Dictionary,
	require_live_target: bool, target_cell := Vector2i(-1, -1)
) -> Dictionary:
	var attacker_info: Dictionary = units_before.get(attacker_id, {})
	for target_id in units_before:
		var target_info = units_before[target_id]
		if typeof(target_info) != TYPE_DICTIONARY:
			continue
		if str(target_info.get("side", "")) == str(attacker.side):
			continue
		var after = state.find_unit(str(target_id))
		if require_live_target and after == null:
			continue
		var before_hp := int(target_info.get("hp", 0))
		var after_hp := int(after.hp) if after != null else 0
		if after != null and after_hp >= before_hp:
			continue
		# 多格单位（法天象地）：公开事件给了玩家点的 footprint 格，射程按该格判；
		# 缺省哨兵时退回单位中心格（旧行为）。
		var target_pos: Vector2i = target_cell if target_cell != Vector2i(-1, -1) \
			else target_info.get("pos", Vector2i.ZERO)
		if not TargetingRulesScript.is_in_attack_range_to_cell(attacker, target_pos, treasures):
			continue
		var damage := maxi(0, before_hp - maxi(0, after_hp))
		if damage <= 0:
			continue
		var bonus := 0
		if not bool(attacker.is_hero) and not bool(target_info.get("is_hero", false)) \
			and int(attacker_info.get("mark_turns", 0)) > 0 \
			and str(attacker_info.get("mark_target", "")) == str(target_id):
			bonus = 2
		var profile: Dictionary = TreasureRulesScript.effective_attack(attacker, treasures)
		var shield_immune: Array = []
		if bool(attacker_info.get("shielded", false)) \
			and int(target_info.get("thorns", 0)) > 0:
			shield_immune.append(attacker_id)
		return {
			"attacker": attacker_id,
			"target": str(target_id),
			"damage": damage,
			"ranged": int(profile.get("rng", attacker.rng)) > 1,
			"huoyan_bonus": bonus,
			"attack_fx": inferred_attack_fx(attacker, attacker_id, units_before, treasures),
			"true_damage": inferred_true_damage(attacker, attacker_id, units_before, treasures),
			"shield_immune": shield_immune,
		}
	return {}


static func before_unit(unit_id: String, info: Dictionary) -> BeforeUnit:
	var proxy := BeforeUnit.new()
	proxy.battle_unit_id = unit_id
	proxy.side = str(info.get("side", ""))
	proxy.is_hero = bool(info.get("is_hero", false))
	proxy.pos = info.get("pos", Vector2i.ZERO)
	proxy.attack_pattern = str(info.get("attack_pattern", "orthogonal"))
	proxy.rng = maxi(1, int(info.get("rng", 1)))
	proxy.treasure_id = str(info.get("treasure_id", ""))
	proxy.transformed = bool(info.get("transformed", false))
	proxy.fatian_active = bool(info.get("fatian_active", false))
	var form = info.get("fatian_form", {})
	proxy.fatian_form = form if typeof(form) == TYPE_DICTIONARY else {}
	return proxy


## 客机攻击反推的宝器普攻表现：优先读攻击后状态；攻击者被荆棘打死移出状态时，
## 退回快照前记录的公开 treasure_id，保证仍能播对应表现。
static func inferred_attack_fx(
	attacker, attacker_id: String, units_before: Dictionary, treasures: Dictionary
) -> String:
	var fx := TreasureRulesScript.attack_fx_id(attacker, treasures)
	if fx != "":
		return fx
	var before_info: Dictionary = units_before.get(attacker_id, {})
	return TreasureRulesScript.attack_fx_for_treasure(
		str(before_info.get("treasure_id", "")), treasures
	)


## 客机攻击反推的真伤标记（只做数字白字高亮）：存活攻击者按当前公开宝器/变身挂起判定；
## 攻击者已被移除时退回快照前记录的公开 treasure_id。英雄/无宝器/挂起一律 false。
static func inferred_true_damage(
	attacker, attacker_id: String, units_before: Dictionary, treasures: Dictionary
) -> bool:
	if TreasureRulesScript.attack_has_true_damage(attacker, treasures):
		return true
	var before_info: Dictionary = units_before.get(attacker_id, {})
	return _treasure_has_true_damage(str(before_info.get("treasure_id", "")), treasures)


static func _treasure_has_true_damage(treasure_id: String, treasures: Dictionary) -> bool:
	if treasure_id == "":
		return false
	var data: Dictionary = TreasureRulesScript.treasure_def(treasures, treasure_id)
	var effects = data.get("effects", [])
	if typeof(effects) != TYPE_ARRAY:
		return false
	for effect in effects:
		if typeof(effect) != TYPE_DICTIONARY:
			continue
		if str(effect.get("type", "")) != TreasureRulesScript.EFFECT_ATTACK_MODIFIER:
			continue
		return str(effect.get("damage_type", "physical")) == "true"
	return false
