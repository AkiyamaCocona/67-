class_name StarRules
extends RefCounted

## 三合一星级属性规则（纯逻辑）。
## 2026-12-09 用户确认：
## - 2★ 生命/攻击 ×2；3★ 生命/攻击 ×4（相对 1★）。
## - spd / mov / rng / rarity 不随星级变化。
## - 合成时保留三枚棋子的永久增益（未来 buff），相加后带到新棋子。
##
## 不碰场景树、输入、文件 IO。

const MAX_STAR := 3


## 默认成长（数据缺失时兜底）：1★ ×1、2★ ×2、3★ ×4。
static func default_scaling() -> Dictionary:
	return {"hp": [1.0, 2.0, 4.0], "atk": [1.0, 2.0, 4.0]}


## 某枚棋子在该星级下的基础属性（未计永久增益）。
static func base_stats_for(piece: Dictionary, star: int, star_scaling: Dictionary = {}) -> Dictionary:
	var stats: Dictionary = piece.get("stats", {})
	var base_hp := maxi(1, int(stats.get("hp", 1)))
	var base_atk := maxi(0, int(stats.get("atk", 0)))
	var scaling := star_scaling if not star_scaling.is_empty() else default_scaling()
	var index := clampi(star, 1, MAX_STAR) - 1
	var hp_mult := _multiplier(scaling.get("hp", []), index, 1.0)
	var atk_mult := _multiplier(scaling.get("atk", []), index, 1.0)
	return {
		"hp": maxi(1, int(floor(float(base_hp) * hp_mult))),
		"atk": maxi(0, int(floor(float(base_atk) * atk_mult))),
	}


## 计入永久增益后的最终属性。负增益不会把属性压到星级基础值以下。
static func stats_for(
	piece: Dictionary,
	star: int,
	star_scaling: Dictionary = {},
	bonuses: Dictionary = {}
) -> Dictionary:
	var result := base_stats_for(piece, star, star_scaling)
	result["hp"] = maxi(
		int(result["hp"]),
		int(result["hp"]) + int(bonuses.get("hp", 0))
	)
	result["atk"] = maxi(
		int(result["atk"]),
		int(result["atk"]) + int(bonuses.get("atk", 0))
	)
	return result


## 把星级属性写入一个普通单位（英雄不调用）。保持当前 HP 不高于新上限。
static func apply_to_unit(unit, piece: Dictionary, star_scaling: Dictionary = {}) -> void:
	if unit == null:
		return
	var stats := stats_for(piece, int(unit.star), star_scaling, unit.bonuses)
	unit.max_hp = maxi(1, int(stats["hp"]))
	unit.hp = unit.max_hp
	unit.atk = maxi(0, int(stats["atk"]))


## 三枚棋子的永久增益相加。
static func merge_bonuses(entries: Array) -> Dictionary:
	var result: Dictionary = {}
	for entry in entries:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var bonuses = entry.get("bonuses", {})
		if typeof(bonuses) != TYPE_DICTIONARY:
			continue
		for key in bonuses:
			var value = bonuses[key]
			if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
				continue
			var current = result.get(key, 0)
			if typeof(current) == TYPE_FLOAT or typeof(value) == TYPE_FLOAT:
				result[key] = float(current) + float(value)
			else:
				result[key] = int(current) + int(value)
	return result


static func _multiplier(values: Variant, index: int, fallback: float) -> float:
	if typeof(values) != TYPE_ARRAY:
		return fallback
	var array: Array = values
	if index < 0 or index >= array.size():
		return fallback
	var value = array[index]
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
		return fallback
	return maxf(0.0, float(value))
