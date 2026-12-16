class_name TreasureRules
extends RefCounted

## 宝器规则（2026-12-15 用户确认接口；2026-12-16 起接入效果）。
## 定海神针 effect（attack_modifier）：range_bonus 攻击范围+1、ignore_taunt 普攻无视嘲讽、
## damage_type=true 真伤标记（仅伤害数字白色高亮；真实伤害管线暂不改实际伤害）。
##
## - 普通棋子 1 个宝器槽（BattleUnit.treasure_id）；英雄不可装备。
## - 唯一同名宝器（treasure.unique=true）：全场（双方棋盘单位、备战席、待放置三合）
##   同一时间最多存在 1 把；持有者死亡/出售后宝器消失，可再次产生。
## - 猴哥筋斗云成功返回时，按数据里的 treasure_grants 概率判定自动装备；
##   测试期 chance = 1.0（100%）；判定走房主权威的 effect_rng，已无可装备时不再消耗随机数。
## - 三合保留宝器；出售/死亡随单位消失（不返金、不返池）。
## - 七十二变期间原宝器挂起（BattleUnit.active_treasure_id() 返回空），不复制目标宝器。
## - effects 里 type=attack_modifier 的宝器可给有效普攻 rng 加 range_bonus（形状不变）。
## - 纯逻辑：不碰场景树、输入、网络、文件 IO。

const SOURCE_CLOUD := "cloud"
const EFFECT_ATTACK_MODIFIER := "attack_modifier"


## 按宝器 id 取定义；找不到返回空字典。
static func treasure_def(treasures: Dictionary, treasure_id: String) -> Dictionary:
	if treasures.is_empty() or treasure_id == "":
		return {}
	var data = treasures.get(treasure_id, {})
	return data if typeof(data) == TYPE_DICTIONARY else {}


## 当前生效的普攻修正（effects 里 type=attack_modifier 的那条）。
## 七十二变期间 active_treasure_id() 为空，自动返回空字典（效果挂起）。
static func attack_modifier(unit, treasures: Dictionary) -> Dictionary:
	if unit == null:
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
## 另带 ignore_taunt / damage_type 供普攻过滤与真伤视觉使用。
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


## 普通攻击是否无视嘲讽（宝器 attack_modifier.ignore_taunt）。
static func attack_ignores_taunt(unit, treasures: Dictionary) -> bool:
	return bool(effective_attack(unit, treasures).get("ignore_taunt", false))


## 普通攻击是否带真伤标记（宝器 attack_modifier.damage_type == "true"）。
## 目前只用于伤害数字白色高亮，不改真实伤害数值管线。
static func attack_has_true_damage(unit, treasures: Dictionary) -> bool:
	return str(effective_attack(unit, treasures).get("damage_type", "physical")) == "true"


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


## 全场是否已有这把宝器（双方棋盘单位、备战席、待放置三合落点）。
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
	return false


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
