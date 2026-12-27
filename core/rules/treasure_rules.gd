class_name TreasureRules
extends RefCounted

## 宝器规则（2026-12-15 用户确认接口；2026-12-16 起接入效果）。
## 定海神针 effect（attack_modifier）：range_bonus 攻击范围+1、ignore_taunt 普攻无视嘲讽、
## damage_type=true 真实伤害（2026-12-17 接入数值管线：仅持有者普通攻击走真伤，
## 跳过 damage_cut 关键词减伤与通用 damage_reduction，仍受易伤影响、不绕圣盾）。
##
## - 普通棋子 1 个宝器槽（BattleUnit.treasure_id）；英雄不可装备。
## - 唯一同名宝器（treasure.unique=true）：全场（双方棋盘单位、备战席、待放置三合）
##   同一时间最多存在 1 把；持有者死亡/出售后宝器消失，可再次产生。
## - 猴哥筋斗云成功返回时，按数据里的 treasure_grants 概率判定自动装备；
##   2026-12-27 用户确认当前数据 chance = 0.2（20%），只由数据驱动；
##   判定走房主权威的 effect_rng（BattleRNG.randf），已无可装备时不再消耗随机数。
## - 三合保留宝器；出售/死亡随单位消失（不返金、不返池）。
## - 七十二变期间原宝器挂起（BattleUnit.active_treasure_id() 返回空），不复制目标宝器。
## - effects 里 type=attack_modifier 的宝器可给有效普攻 rng 加 range_bonus（形状不变）。
## - 纯逻辑：不碰场景树、输入、网络、文件 IO。

const SOURCE_CLOUD := "cloud"
const EFFECT_ATTACK_MODIFIER := "attack_modifier"
const DEATHRATTLE_GROUND := "ground_treasure"
const EnhancementRulesScript := preload("res://core/rules/enhancement_rules.gd")


## 按宝器 id 取定义；找不到返回空字典。
static func treasure_def(treasures: Dictionary, treasure_id: String) -> Dictionary:
	if treasures.is_empty() or treasure_id == "":
		return {}
	var data = treasures.get(treasure_id, {})
	return data if typeof(data) == TYPE_DICTIONARY else {}


## 当前生效的普攻修正（effects 里 type=attack_modifier 的那条）。
## 七十二变期间 active_treasure_id() 为空，自动返回空字典（效果挂起）。
static func attack_modifier(unit, treasures: Dictionary) -> Dictionary:
	if unit == null or bool(unit.is_hero):
		return {}
	var data := treasure_def(treasures, unit.active_treasure_id())
	if data.is_empty():
		return {}
	var effects = data.get("effects", [])
	if typeof(effects) != TYPE_ARRAY:
		return {}
	for effect in effects:
		if typeof(effect) != TYPE_DICTIONARY:
			continue
		if str((effect as Dictionary).get("type", "")) != EFFECT_ATTACK_MODIFIER:
			continue
		return effect
	return {}


## 当前有效普攻参数：attack_pattern 不变，rng = 基础 rng + 宝器 range_bonus。
## 另带 ignore_taunt / damage_type 供普攻过滤、真伤数值管线与伤害数字高亮使用。
## 未装备 / 变身挂起 / 无修正时返回单位基础值。
static func effective_attack(unit, treasures: Dictionary) -> Dictionary:
	var pattern := "orthogonal"
	var radius := 1
	if unit != null:
		pattern = str(unit.attack_pattern)
		radius = maxi(1, int(unit.rng))
	var ignore_taunt := false
	var damage_type := "physical"
	var effect := attack_modifier(unit, treasures)
	if not effect.is_empty():
		radius = maxi(1, radius + maxi(0, int(effect.get("range_bonus", 0))))
		ignore_taunt = bool(effect.get("ignore_taunt", false))
		damage_type = str(effect.get("damage_type", "physical"))
	return {
		"attack_pattern": pattern,
		"rng": radius,
		"ignore_taunt": ignore_taunt,
		"damage_type": damage_type,
	}


## 宝器提供的普攻射程加成（attack_modifier.range_bonus）；无宝器 / 七十二变挂起 / 英雄返回 0。
## 供法天象地等形态按「形态基础射程 + 宝器加成」算有效攻击半径（数据驱动，不写死数值）。
static func attack_range_bonus(unit, treasures: Dictionary) -> int:
	return maxi(0, int(attack_modifier(unit, treasures).get("range_bonus", 0)))


## 普通攻击是否无视嘲讽（宝器 attack_modifier.ignore_taunt）。
static func attack_ignores_taunt(unit, treasures: Dictionary) -> bool:
	return bool(effective_attack(unit, treasures).get("ignore_taunt", false))


## 普通攻击的伤害类型（宝器 attack_modifier.damage_type；缺省 "physical"）。
## 七十二变挂起 / 无宝器 / 英雄返回 "physical"。
static func attack_damage_type(unit, treasures: Dictionary) -> String:
	return str(effective_attack(unit, treasures).get("damage_type", "physical"))


## 普通攻击是否按真实伤害结算（宝器 attack_modifier.damage_type == "true"）。
## 用于普通攻击数值管线（DamagePipeline / CombatResolution）与伤害数字白色高亮。
static func attack_has_true_damage(unit, treasures: Dictionary) -> bool:
	return attack_damage_type(unit, treasures) == "true"


## 指定宝器的普攻表现 id（visual.attack_fx）；无此字段返回空字符串。
## 纯表现数据，不参与伤害/范围结算。
static func attack_fx_for_treasure(treasure_id: String, treasures: Dictionary) -> String:
	var data := treasure_def(treasures, treasure_id)
	if data.is_empty():
		return ""
	var visual = data.get("visual", {})
	if typeof(visual) != TYPE_DICTIONARY:
		return ""
	return str((visual as Dictionary).get("attack_fx", ""))


## 单位当前生效宝器的普攻表现 id；七十二变挂起时 active_treasure_id() 为空，返回空字符串。
static func attack_fx_id(unit, treasures: Dictionary) -> String:
	if unit == null:
		return ""
	return attack_fx_for_treasure(unit.active_treasure_id(), treasures)


## 全场是否已有这把宝器（双方棋盘单位、备战席、待放置三合落点、地面宝器）。
## 变身中的棋子仍算持有（宝器只是挂起）；已死亡但未移除的单位仍持有。
static func treasure_exists_on_field(state, treasure_id: String) -> bool:
	if state == null or treasure_id == "":
		return false
	for side in ["player", "enemy"]:
		var player = state.get_player(side)
		if player == null:
			continue
		for unit in player.units.values():
			if unit != null and str(unit.treasure_id) == treasure_id:
				return true
		for i in player.bench.size():
			if player.bench_treasure(i) == treasure_id:
				return true
	var pending = state.pending_merge
	if typeof(pending) == TYPE_DICTIONARY \
		and str((pending as Dictionary).get("treasure_id", "")) == treasure_id:
		return true
	if state.board != null:
		var grounds: Dictionary = state.board.ground_treasures()
		for cell in grounds:
			var entry = grounds[cell]
			if typeof(entry) == TYPE_DICTIONARY \
				and str((entry as Dictionary).get("treasure_id", "")) == treasure_id:
				return true
	return false


## 宝器亡语定义（data/treasures/*.json 的 deathrattle）；没有返回空字典。
static func deathrattle_def(treasures: Dictionary, treasure_id: String) -> Dictionary:
	var data := treasure_def(treasures, treasure_id)
	if data.is_empty():
		return {}
	var raw = data.get("deathrattle", {})
	return raw if typeof(raw) == TYPE_DICTIONARY else {}


static func has_ground_deathrattle(treasures: Dictionary, treasure_id: String) -> bool:
	var raw := deathrattle_def(treasures, treasure_id)
	return not raw.is_empty() and str(raw.get("type", "")) == DEATHRATTLE_GROUND


## 亡语最多保留的强化数量；缺省 0。
static func max_retained_enhancements(treasures: Dictionary, treasure_id: String) -> int:
	var raw := deathrattle_def(treasures, treasure_id)
	if raw.is_empty():
		return 0
	return clampi(int(raw.get("max_retained_enhancements", 0)), 0, 32)


## 阵亡猴哥的原始强化：变身中取原身快照里的强化（不取复制目标的变化）。
static func original_enhancements_for_death(unit) -> Array[String]:
	var result: Array[String] = []
	if unit == null:
		return result
	var source = unit.enhancements
	if unit.is_transformed():
		var effect: Dictionary = unit.get_timed_effect("transform")
		var payload: Dictionary = effect.get("payload", {})
		var base: Dictionary = payload.get("base_snapshot", {})
		if typeof(base.get("enhancements", null)) == TYPE_ARRAY:
			source = base.get("enhancements")
	if not (source is Array):
		return result
	for value in source:
		var enhancement_id := str(value)
		if enhancement_id != "" and not result.has(enhancement_id):
			result.append(enhancement_id)
	return result


## 可作为可习得技能保留的强化（排除筋斗云等非 enhancement 技能；有定义表时按类型过滤）。
static func retainable_enhancements(unit, abilities: Dictionary = {}) -> Array[String]:
	var result: Array[String] = []
	for enhancement_id in original_enhancements_for_death(unit):
		if not abilities.is_empty() and abilities.has(enhancement_id):
			var ability = abilities.get(enhancement_id, {})
			if typeof(ability) != TYPE_DICTIONARY:
				continue
			if str((ability as Dictionary).get("type", "")) != "enhancement":
				continue
		if not result.has(enhancement_id):
			result.append(enhancement_id)
	return result


## 从候选里随机保留至多 max_count 个；rng 为空时按原顺序取前 max_count 个。
static func pick_retained_enhancements(
	candidates: Array, max_count: int, rng = null
) -> Array[String]:
	var result: Array[String] = []
	var pool: Array = []
	for value in candidates:
		var enhancement_id := str(value)
		if enhancement_id != "" and not pool.has(enhancement_id):
			pool.append(enhancement_id)
	var count := clampi(max_count, 0, pool.size())
	for i in count:
		var index := 0
		if rng != null and pool.size() > 1:
			index = rng.randi_range(0, pool.size() - 1)
		result.append(str(pool[index]))
		pool.remove_at(index)
	return result


## 单位阵亡时计算亡语掉落内容（不修改棋盘；由 MatchFlow.resolve_deaths 移除单位后放置）。
## 返回 {treasure_id, cell, enhancements}；没有亡语或无需掉落返回空字典。
static func deathrattle_drop(
	unit, abilities: Dictionary, treasures: Dictionary, rng = null
) -> Dictionary:
	if unit == null or bool(unit.is_hero):
		return {}
	var treasure_id := str(unit.treasure_id)
	if treasure_id == "" or not has_ground_deathrattle(treasures, treasure_id):
		return {}
	var max_kept := max_retained_enhancements(treasures, treasure_id)
	var kept := pick_retained_enhancements(
		retainable_enhancements(unit, abilities), max_kept, rng
	)
	return {
		"treasure_id": treasure_id,
		"cell": unit.pos,
		"enhancements": kept,
	}


## 猴哥（data tags 含 "monkey"）是唯一能拾取地面宝器的单位。
static func is_monkey_unit(unit) -> bool:
	return unit != null and not bool(unit.is_hero) and unit.tags.has("monkey")


static func can_pick_up_ground(unit) -> bool:
	return unit != null and unit.is_alive() and is_monkey_unit(unit)


## 猴哥走到地面宝器格：拾取并装备宝器、继承保留的强化（同名跳过）、清空地面。
## 返回 {ok, treasure_id, equipped, retained, gained, cell}；失败 ok=false。
static func pickup_ground_treasure(
	board, unit, cell: Vector2i, abilities: Dictionary = {}
) -> Dictionary:
	if board == null or unit == null or not can_pick_up_ground(unit):
		return {"ok": false, "error_code": "ERR_CANNOT_PICKUP"}
	var entry: Dictionary = board.ground_treasure_at(cell)
	if entry.is_empty():
		return {"ok": false, "error_code": "ERR_NO_GROUND_TREASURE"}
	var moved: Dictionary = board.move_onto_ground_treasure(unit.pos, cell)
	if moved.is_empty():
		return {"ok": false, "error_code": "ERR_OCCUPIED"}
	unit.pos = cell
	var treasure_id := str(moved.get("treasure_id", ""))
	var equipped := false
	if treasure_id != "" and str(unit.treasure_id) == "":
		unit.equip_treasure(treasure_id)
		equipped = true
	var retained: Array[String] = []
	for value in moved.get("enhancements", []):
		var enhancement_id := str(value)
		if enhancement_id != "":
			retained.append(enhancement_id)
	var gained: Array[String] = []
	for enhancement_id in retained:
		if unit.add_enhancement(enhancement_id):
			gained.append(enhancement_id)
	EnhancementRulesScript.apply_traits(unit, unit.enhancements, abilities)
	return {
		"ok": true,
		"error_code": "",
		"treasure_id": treasure_id,
		"equipped": equipped,
		"retained": retained,
		"gained": gained,
		"cell": cell,
	}


## 法天象地展开前「先踏入宝器格拾取」用：只把地面格清空并装备/继承强化，
## 不移动施法者（中心格保持原位，随后按中心展开 3×3）。与 pickup_ground_treasure
## 的装备/继承逻辑共用同一口径（英雄/非猴哥拒绝）。返回结构同 pickup_ground_treasure。
static func pickup_ground_no_move(board, unit, cell: Vector2i, abilities: Dictionary = {}) -> Dictionary:
	if board == null or unit == null or not can_pick_up_ground(unit):
		return {"ok": false, "error_code": "ERR_CANNOT_PICKUP"}
	var entry: Dictionary = board.remove_ground_treasure_at(cell)
	if entry.is_empty():
		return {"ok": false, "error_code": "ERR_NO_GROUND_TREASURE"}
	var treasure_id := str(entry.get("treasure_id", ""))
	var equipped := false
	if treasure_id != "" and str(unit.treasure_id) == "":
		unit.equip_treasure(treasure_id)
		equipped = true
	var retained: Array[String] = []
	for value in entry.get("enhancements", []):
		var enhancement_id := str(value)
		if enhancement_id != "":
			retained.append(enhancement_id)
	var gained: Array[String] = []
	for enhancement_id in retained:
		if unit.add_enhancement(enhancement_id):
			gained.append(enhancement_id)
	EnhancementRulesScript.apply_traits(unit, unit.enhancements, abilities)
	return {
		"ok": true,
		"error_code": "",
		"treasure_id": treasure_id,
		"equipped": equipped,
		"retained": retained,
		"gained": gained,
		"cell": cell,
	}


## 该单位此刻能否装备指定宝器（英雄 / 已有宝器 / 未知宝器 / 唯一宝器已存在 → false）。
static func can_equip(state, unit, treasure_id: String, treasures: Dictionary) -> bool:
	if state == null or unit == null or not unit.is_alive() or bool(unit.is_hero):
		return false
	if treasure_id == "" or str(unit.treasure_id) != "":
		return false
	var data := treasure_def(treasures, treasure_id)
	if data.is_empty():
		return false
	if bool(data.get("unique", false)) and treasure_exists_on_field(state, treasure_id):
		return false
	return true


## 筋斗云成功落地后调用：按技能数据的 treasure_grants 依次判定，成功则装备到施法者。
## 返回 {treasure_id, equipped}；未获得时 treasure_id=""、equipped=false。
## 先做资格/唯一性检查，再掷概率（已不可获得时不消耗 rng）。
static func grant_from_cloud(
	state, caster, cloud_ability: Dictionary, treasures: Dictionary, rng = null
) -> Dictionary:
	var empty := {"treasure_id": "", "equipped": false}
	if state == null or caster == null or cloud_ability.is_empty():
		return empty
	var raw = cloud_ability.get("treasure_grants", [])
	if typeof(raw) != TYPE_ARRAY:
		return empty
	for item in raw:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var treasure_id := str((item as Dictionary).get("treasure_id", ""))
		if treasure_id == "":
			continue
		if not can_equip(state, caster, treasure_id, treasures):
			continue
		var chance := clampf(float((item as Dictionary).get("chance", 1.0)), 0.0, 1.0)
		if chance <= 0.0:
			continue
		if chance < 1.0:
			if rng == null or rng.randf() >= chance:
				continue
		caster.equip_treasure(treasure_id)
		return {"treasure_id": treasure_id, "equipped": true}
	return empty
