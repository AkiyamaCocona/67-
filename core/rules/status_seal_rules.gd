class_name StatusSealRules
extends RefCounted

## 状态印章容器规则（2026-12-19，金刚不坏「金」+ 定身术「定」）。
##
## BattleUnit 上只存两个公开字段：
##   status_seal_order : Dictionary  # key -> 登记序号（单调递增）
##   status_seal_seq   : int         # 单调递增分配器
## 本模块只登记 / 注销 / 排序，不画、不碰场景树、不执行规则、不掷随机。
##
## key 字典序固定「定」左「金」右：ding < jin。ordered_keys 先按序号升序，
## 同序号再按 key 字典序（提供表现层直接消费；表现层自行按当前形态决定是否显示）。
##
## 变身语义：顺序表跟真实 unit_id，七十二变不重置；当前形态没有的状态仍保留序号，
## 复制来的按进入形态时追加（adopt_from），变回恢复。

const JingangRulesDataScript := preload("res://core/rules/jingang_rules_data.gd")

const KEY_DING := "ding"
const KEY_JIN := "jin"
## 定身印章对应的持续效果 kind（模型层只读 kind，不依赖规则模块）。
const DING_EFFECT_KIND := "immobilize"


## 登记一个印章。已存在 / 无效参数返回 false（幂等）。
static func register(unit, key: String) -> bool:
	if unit == null or key == "":
		return false
	var order: Dictionary = _order(unit)
	if order.has(key):
		return false
	var next := maxi(int(unit.status_seal_seq), _max_seq(order)) + 1
	order[key] = next
	unit.status_seal_order = order
	unit.status_seal_seq = next
	return true


## 注销一个印章。不存在返回 false；分配器保持单调递增，不回退。
static func unregister(unit, key: String) -> bool:
	if unit == null or key == "":
		return false
	var order: Dictionary = _order(unit)
	if not order.has(key):
		return false
	order.erase(key)
	unit.status_seal_order = order
	return true


## 按序号升序、同序号按 key 字典序返回（ding < jin）。
static func ordered_keys(unit) -> Array[String]:
	var result: Array[String] = []
	if unit == null:
		return result
	var order: Dictionary = _order(unit)
	for key in order:
		result.append(str(key))
	result.sort_custom(func(a: String, b: String) -> bool:
		var sa := int(order.get(a, 0))
		var sb := int(order.get(b, 0))
		if sa != sb:
			return sa < sb
		return a < b
	)
	return result


## 强化数据 effect 声明的 status_seal：筋斗云获得金刚不坏时调用（数据驱动，不按 id 判断）。
static func register_for_enhancement(unit, ability: Dictionary) -> bool:
	if unit == null or typeof(ability) != TYPE_DICTIONARY:
		return false
	var added := false
	var effects = ability.get("effects", [])
	if not (effects is Array):
		return false
	for effect in effects:
		if typeof(effect) != TYPE_DICTIONARY:
			continue
		var key := str(effect.get("status_seal", ""))
		if key != "" and register(unit, key):
			added = true
	return added


## 七十二变进入形态时：把来源单位已登记的印章追加到当前单位（不重置、不覆盖原序号）。
static func adopt_from(unit, source) -> bool:
	if unit == null or source == null:
		return false
	var added := false
	for key in ordered_keys(source):
		if register(unit, str(key)):
			added = true
	return added


## 当前形态该印章是否仍有对应状态（变回时判定「复制期间追加但原身没有」的键是否保留）。
## 只查当前形态的公开字段 / 持续效果 kind，不判定过期、不执行规则；表现层 resolved_keys
## 用同样的「状态是否活跃」口径过滤，这里只给 core 内部复用。
static func is_active(unit, key: String) -> bool:
	if unit == null or key == "":
		return false
	if key == KEY_DING:
		return unit.has_method("has_timed_effect") \
			and bool(unit.has_timed_effect(DING_EFFECT_KIND))
	if key == KEY_JIN:
		return JingangRulesDataScript.has_jingang(unit)
	return false


## 快照恢复后对齐分配器（公开字段只有 status_seal_order；seq 是内部单调计数）。
static func sync_seq(unit) -> void:
	if unit == null:
		return
	unit.status_seal_seq = _max_seq(_order(unit))


static func _order(unit) -> Dictionary:
	var raw = unit.status_seal_order
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	return raw


static func _max_seq(order: Dictionary) -> int:
	var result := 0
	for key in order:
		result = maxi(result, int(order[key]))
	return result
