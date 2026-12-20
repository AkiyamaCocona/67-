extends RefCounted

## 客机：应用房主快照，并按事件序号变化请求播放三合/技能/筋斗云/攻击表现。
## 由 online_turn_flow.gd 持有，直接接 NetSession.match_snapshot_received。

const SNAPSHOT_SCRIPT := preload("res://core/net/match_snapshot.gd")
const TargetingRulesScript := preload("res://core/rules/targeting_rules.gd")
const TreasureRulesScript := preload("res://core/rules/treasure_rules.gd")
const KeywordRulesScript := preload("res://core/rules/keyword_rules.gd")

## 快照前单位的轻量只读代理：攻击者在同一批次被反伤打死并从快照移除后，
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


var _f = null


## flow 是 online_turn_flow.gd 实例。
func setup(flow) -> void:
	_f = flow


func on_snapshot_received(snapshot: Dictionary) -> void:
	if _f._host or _f.director == null or _f.director.state == null:
		return
	var state = _f.director.state

	# 快照前保存全部单位引用与 acted 标记；死亡单位会在 apply 时被移除，
	# 但仍可用这些引用反推它被谁攻击、伤害是多少。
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
			# 公开状态（用于反推保护罩免疫反伤的表现；不新增命令/隐藏信息）。
			"shielded": bool(unit.has_protection_shield()),
			"thorns": int(KeywordRulesScript.thorns_value(unit)),
		}
		acted_before[unit.battle_unit_id] = bool(unit.has_acted_this_turn)

	var merge_seq_before := int(state.merge_seq)
	var ability_seq_before := int(state.ability_seq)
	var cloud_seq_before := int(state.cloud_seq)
	var huoyan_seq_before := int(state.huoyan_seq)
	var transform_seq_before := int(state.transform_seq)
	var shield_seq_before := int(state.shield_seq)
	var immobilize_seq_before := int(state.immobilize_seq)
	# format 25 公开法天象地事件：旧快照/未落地字段缺省为 0，不报错、不回放（缺省兼容）。
	var fatian_seq_before := _snapshot_seq(state, "fatian_seq")
	# format 24 公开反伤事件：旧快照/未落地字段缺省为 0，不报错、不回放（缺省兼容）。
	var thorns_seq_before := _snapshot_seq(state, "thorns_seq")
	if not SNAPSHOT_SCRIPT.apply(snapshot, state):
		return
	_f._pending = false
	_f._clear_selection()

	var suppress_visual: bool = _f._suppress_rematch_visual
	_f._suppress_rematch_visual = false
	if not suppress_visual \
		and int(state.merge_seq) > merge_seq_before \
		and not state.merge_events.is_empty():
		_f.merge_visual_requested.emit(state.merge_events.duplicate(true))

	# 技能事件优先：技能也消耗行动并扣 HP，不能让攻击反推把它误判成普攻。
	var ability_played := false
	if not suppress_visual \
		and int(state.ability_seq) > ability_seq_before \
		and not state.ability_events.is_empty():
		ability_played = true
		_f.skill_visual_requested.emit(state.ability_events.duplicate(true))

	if not suppress_visual \
		and int(state.cloud_seq) > cloud_seq_before \
		and not state.cloud_events.is_empty():
		_f.cloud_visual_requested.emit(state.cloud_events.duplicate(true))

	if not suppress_visual \
		and int(state.huoyan_seq) > huoyan_seq_before \
		and not state.huoyan_events.is_empty():
		_f.huoyan_visual_requested.emit(state.huoyan_events.duplicate(true))

	if not suppress_visual \
		and int(state.transform_seq) > transform_seq_before \
		and not state.transform_events.is_empty():
		_f.transform_visual_requested.emit(state.transform_events.duplicate(true))

	if not suppress_visual \
		and int(state.shield_seq) > shield_seq_before \
		and not state.shield_events.is_empty():
		_f.shield_visual_requested.emit(state.shield_events.duplicate(true))

	# 定身术：只在 immobilize_seq 增长时按公开事件回放一次；重赛/新局的首次快照抑制。
	if not suppress_visual \
		and int(state.immobilize_seq) > immobilize_seq_before \
		and not state.immobilize_events.is_empty():
		_f.immobilize_visual_requested.emit(state.immobilize_events.duplicate(true))

	# 法天象地（format 25）：只在 fatian_seq 增长时按公开事件回放一次（cast/revert/move，
	# 含护罩破裂标记 shield_broken；护罩破裂本体的表现由 shield_events 单独回放）；
	# 重赛/新局的首次快照抑制。客机不本地算 ×5 / 当前血折算、不改九宫占位，全部读快照。
	var fatian_seq_after := _snapshot_seq(state, "fatian_seq")
	if not suppress_visual \
		and fatian_seq_after > fatian_seq_before \
		and not state.fatian_events.is_empty():
		_f.fatian_visual_requested.emit(state.fatian_events.duplicate(true))

	# 先反推并播放攻击动画，再 _refresh()；否则死亡普通棋子的视图会先被移除，
	# 弹道/伤害数字就找不到命中位置。
	if not suppress_visual and not ability_played:
		var inferred := _infer_attack_visual(state, units_before, acted_before)
		if not inferred.is_empty():
			_f.last_client_attack_immune_units = \
				(inferred.get("shield_immune", []) as Array).duplicate()
			_f.attack_visual_requested.emit(
				str(inferred.get("attacker", "")),
				str(inferred.get("target", "")),
				int(inferred.get("damage", 0)),
				bool(inferred.get("ranged", false)),
				int(inferred.get("huoyan_bonus", 0)),
				str(inferred.get("attack_fx", "")),
				bool(inferred.get("true_damage", false))
			)

	# format 24 反伤（含金刚不坏减半）：按 seq 增长逐条分发公开事件，排在攻击表现之后。
	# 每次攻击最多产出一条反伤事件、随快照按 seq 逐条到达客机（不按 unit_id 去重）；
	# 风怒两击 = 两次命令 / 两次广播，客机按 seq 各播一次，不漏播。
	# 旧快照无 thorns_seq/thorns_events → 前后都为 0，直接跳过，缺省行为正确。
	var thorns_seq_after := _snapshot_seq(state, "thorns_seq")
	if not suppress_visual and thorns_seq_after > thorns_seq_before:
		var raw_thorns = state.get("thorns_events")
		var thorns_events: Array = raw_thorns if typeof(raw_thorns) == TYPE_ARRAY else []
		for event in thorns_events:
			if typeof(event) == TYPE_DICTIONARY:
				_f.thorns_visual_requested.emit((event as Dictionary).duplicate(true))
	_f._refresh()


## 快照里的公开 seq；Object.get 对缺失属性返回 null，旧快照/未落地字段回落 0。
func _snapshot_seq(state, field: String) -> int:
	if state == null:
		return 0
	var raw = state.get(field)
	return int(raw) if raw != null else 0


func _infer_attack_visual(state, units_before: Dictionary, acted_before: Dictionary) -> Dictionary:
	var treasures: Dictionary = _f.director.treasures if _f != null and _f.director != null else {}
	var live_ids: Dictionary = {}
	for attacker in state.get_units():
		if attacker == null:
			continue
		var live_id := str(attacker.battle_unit_id)
		live_ids[live_id] = true
		if not _attacked_this_snapshot(attacker, live_id, units_before, acted_before):
			continue
		var inferred := _infer_attack_from(
			attacker, live_id, state, units_before, treasures, false
		)
		if not inferred.is_empty():
			return inferred
	# 攻击者被反伤等同一批次效果打死并被快照移除：退回快照前记录的公开信息反推。
	# 此时拿不到移除后的 attacks_made，不再按 acted 过滤（风怒第二击前 acted 已是 true）。
	for before_id in units_before:
		var before_info = units_before[before_id]
		if typeof(before_info) != TYPE_DICTIONARY:
			continue
		var attacker_id := str(before_id)
		if live_ids.has(attacker_id):
			continue
		var proxy = _before_unit(attacker_id, before_info)
		var inferred := _infer_attack_from(
			proxy, attacker_id, state, units_before, treasures, true
		)
		if not inferred.is_empty():
			return inferred
	return {}


## 本快照是否发生了一次新的普通攻击：优先按公开 attacks_made 的前后变化判断，
## 风怒第二击时 has_acted_this_turn 早已是 true，只看 acted 变化会漏掉；
## 缺少 attacks_made 的旧调用/旧数据退回 acted 变化。
func _attacked_this_snapshot(
	attacker, attacker_id: String, units_before: Dictionary, acted_before: Dictionary
) -> bool:
	var before_info: Dictionary = units_before.get(attacker_id, {})
	if before_info.has("attacks_made"):
		return int(attacker.attacks_made_this_turn) > int(before_info.get("attacks_made", 0))
	return bool(attacker.has_acted_this_turn) and not bool(acted_before.get(attacker_id, false))


## 单个候选攻击者找本次掉血的敌方目标；require_live_target=true 只用于已移除攻击者兜底，
## 避免把同时消失的目标误当初攻击者反向配对。
func _infer_attack_from(
	attacker, attacker_id: String, state, units_before: Dictionary, treasures: Dictionary,
	require_live_target: bool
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
		var target_pos: Vector2i = target_info.get("pos", Vector2i.ZERO)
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
			"attack_fx": _inferred_attack_fx(attacker, attacker_id, units_before, treasures),
			"true_damage": _inferred_true_damage(attacker, attacker_id, units_before, treasures),
			"shield_immune": shield_immune,
		}
	return {}


func _before_unit(unit_id: String, info: Dictionary) -> BeforeUnit:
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


## 客机攻击反推的宝器普攻表现：优先读攻击后状态；攻击者被反伤打死移出状态时，
## 退回快照前记录的公开 treasure_id，保证仍能播对应表现。
func _inferred_attack_fx(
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
func _inferred_true_damage(
	attacker, attacker_id: String, units_before: Dictionary, treasures: Dictionary
) -> bool:
	if TreasureRulesScript.attack_has_true_damage(attacker, treasures):
		return true
	var before_info: Dictionary = units_before.get(attacker_id, {})
	return _treasure_has_true_damage(str(before_info.get("treasure_id", "")), treasures)


func _treasure_has_true_damage(treasure_id: String, treasures: Dictionary) -> bool:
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
