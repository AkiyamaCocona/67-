class_name StarRules
extends RefCounted

## 三合一星级属性规则（纯逻辑）。
## 2026-12-09 用户确认：
## - 2★ 生命/攻击 ×2；3★ 生命/攻击 ×4（相对 1★）。
## - mov / rng / rarity 不随星级变化。
## - 合成时保留三枚棋子的永久增益（未来 buff），相加后带到新棋子。
##
## 不碰场景树、输入、文件 IO。

const MAX_STAR := 3


## 默认成长（数据缺失时兜底）：1★ ×1、2★ ×2、3★ ×4。
static func default_scaling() -> Dictionary:
	return {"hp": [1.0, 2.0, 4.0], "atk": [1.0, 2.0, 4.0]}


## 某枚棋子在该星级下的基础属性（未计永久增益）。
## 棋子数据可用 `stats_by_star` 显式覆盖默认值（键 "1"/"2"/"3"），
## 用于默认值不再是简单「数据属性 × 星级倍率」的棋子；缺失时回退倍率。
## 覆盖条目可额外含可选 mov / rng（按星级覆盖移动 / 射程；缺省不返回该键）。
## 该值同时是规则层星级基础属性与徽记“高于默认值变绿”的判断基准。
static func base_stats_for(piece: Dictionary, star: int, star_scaling: Dictionary = {}) -> Dictionary:
	var index := clampi(star, 1, MAX_STAR)
	var override := _stats_by_star_entry(piece, index)
	if not override.is_empty():
		var result := {
			"hp": maxi(1, int(override.get("hp", 1))),
			"atk": maxi(0, int(override.get("atk", 0))),
		}
		if override.has("mov"):
			result["mov"] = maxi(0, int(override.get("mov", 0)))
		if override.has("rng"):
			result["rng"] = maxi(1, int(override.get("rng", 1)))
		return result

	var stats: Dictionary = piece.get("stats", {})
	var base_hp := maxi(1, int(stats.get("hp", 1)))
	var base_atk := maxi(0, int(stats.get("atk", 0)))
	var scaling := star_scaling if not star_scaling.is_empty() else default_scaling()
	var scaling_index := index - 1
	var hp_mult := _multiplier(scaling.get("hp", []), scaling_index, 1.0)
	var atk_mult := _multiplier(scaling.get("atk", []), scaling_index, 1.0)
	return {
		"hp": maxi(1, int(floor(float(base_hp) * hp_mult))),
		"atk": maxi(0, int(floor(float(base_atk) * atk_mult))),
	}


## 读取棋子可选的 `stats_by_star[star]`；JSON 键是字符串，也兼容 int 键。
static func _stats_by_star_entry(piece: Dictionary, star: int) -> Dictionary:
	var raw_table = piece.get("stats_by_star", {})
	if typeof(raw_table) != TYPE_DICTIONARY:
		return {}
	var table: Dictionary = raw_table
	for key in [star, str(star)]:
		if not table.has(key):
			continue
		var entry = table[key]
		if typeof(entry) == TYPE_DICTIONARY:
			return entry
	return {}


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
## 覆盖条目含 mov / rng 时一并写入（旧棋子无字段行为不变）。
static func apply_to_unit(unit, piece: Dictionary, star_scaling: Dictionary = {}) -> void:
	if unit == null:
		return
	var stats := stats_for(piece, int(unit.star), star_scaling, unit.bonuses)
	unit.max_hp = maxi(1, int(stats["hp"]))
	unit.hp = unit.max_hp
	unit.atk = maxi(0, int(stats["atk"]))
	if stats.has("mov"):
		unit.mov = maxi(0, int(stats["mov"]))
	if stats.has("rng"):
		unit.rng = maxi(1, int(stats["rng"]))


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
