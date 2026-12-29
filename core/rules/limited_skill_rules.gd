class_name LimitedSkillRules
extends RefCounted

## 限定技持久状态（每单位整局一次；跨备战席 / 重新出场 / 三合 / 七十二变保留）。
## 状态存在 BattleUnit.limited_used（已用过的限定技 ability_id 数组）；
## 本叶子只提供数组读写 helper，不 preload 任何规则、不碰场景树 / 网络。

const MAX_IDS := 16


## 规范化 id 列表：去空、去重、保序。
static func normalize(values) -> Array[String]:
	var result: Array[String] = []
	if not (values is Array):
		return result
	for value in values:
		var ability_id := str(value)
		if ability_id != "" and not result.has(ability_id):
			result.append(ability_id)
	return result


## 合并多份已用列表（三合并集；保持原顺序、去重）。
static func merge(entries: Array) -> Array[String]:
	var result: Array[String] = []
	for values in entries:
		if not (values is Array):
			continue
		for value in values:
			var ability_id := str(value)
			if ability_id != "" and not result.has(ability_id):
				result.append(ability_id)
	return result


## 单位当前已用的限定技 id（副本）。
static func used_ids(unit) -> Array[String]:
	if unit == null:
		return []
	return normalize(unit.get("limited_used"))


static func is_used(unit, ability_id: String) -> bool:
	if unit == null or ability_id == "":
		return false
	return used_ids(unit).has(ability_id)


## 标记某限定技已用；返回是否为本次新标记。
static func mark_used(unit, ability_id: String) -> bool:
	if unit == null or ability_id == "":
		return false
	var current := used_ids(unit)
	if current.has(ability_id):
		return false
	current.append(ability_id)
	unit.set("limited_used", current)
	return true


## 覆盖写回（快照恢复 / 三合 / 部署）；先清后写。
static func set_used(unit, values) -> void:
	if unit == null:
		return
	unit.set("limited_used", normalize(values))
