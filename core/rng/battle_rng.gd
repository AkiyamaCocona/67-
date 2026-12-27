class_name BattleRNG
extends RefCounted

## 核心可用的确定性随机源：记录种子，屏蔽全局 randi/randf。
## 只用于规则层随机；不碰场景树、输入、文件 IO。

var seed_value := 1
var _rng := RandomNumberGenerator.new()


func _init(p_seed := 1) -> void:
	seed_value = p_seed if p_seed != 0 else 1
	_rng.seed = seed_value


func randi_range(from: int, to: int) -> int:
	if to <= from:
		return from
	return _rng.randi_range(from, to)


## [0.0, 1.0) 均匀随机浮点；概率判定（如宝器掉落 chance）使用，保持确定性可复现。
func randf() -> float:
	return _rng.randf()


## 按整数权重抽一个 id；权重 <= 0 的项会被跳过。
func pick_weighted(ids: Array, weights: Array) -> String:
	if ids.is_empty() or ids.size() != weights.size():
		return ""
	var total := 0
	for weight in weights:
		total += maxi(0, int(weight))
	if total <= 0:
		return ""
	return pick_weighted_with_roll(ids, weights, randi_range(1, total))


## 给定 roll（1..总权重）的确定性版本；便于单测和复现。
func pick_weighted_with_roll(ids: Array, weights: Array, roll: int) -> String:
	if ids.is_empty() or ids.size() != weights.size():
		return ""
	var total := 0
	for weight in weights:
		total += maxi(0, int(weight))
	if total <= 0:
		return ""
	var clamped_roll := clampi(roll, 1, total)
	var cursor := 0
	for i in ids.size():
		cursor += maxi(0, int(weights[i]))
		if clamped_roll <= cursor:
			return str(ids[i])
	return str(ids[ids.size() - 1])
