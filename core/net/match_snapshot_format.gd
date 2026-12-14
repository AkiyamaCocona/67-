extends RefCounted

## 联机快照的共享格式常量与极小工具；不碰节点/RPC/文件。
## 捕获、校验、应用三个模块都从这里取同一份格式定义。

const FORMAT_VERSION := 16
const SIDES := ["player", "enemy"]
const PHASES := ["TURN_START", "TURN_ACTIONS", "TURN_END", "ROUND_END", "MATCH_END"]
const WINNERS := ["", "player", "enemy", "draw"]
const UNIT_NUMERIC_FIELDS := [
	"hp", "max_hp", "atk", "mov", "rng", "rarity", "star", "stealth", "mark_turns",
	"attacks_made"
]
const UNIT_FLOAT_FIELDS := [
	"damage_bonus",
	"damage_reduction",
	"damage_taken_multiplier",
	"crit_chance",
	"crit_multiplier",
]


## 只保留非空字符串项；非数组返回空数组。
static func string_array(value: Variant) -> Array:
	var out: Array = []
	if typeof(value) != TYPE_ARRAY:
		return out
	for item in value:
		var text := str(item)
		if text != "":
			out.append(text)
	return out
