class_name AbilityCostRules
extends RefCounted

## 技能金币费用解析（按星级，数据驱动；参考 bao_an_anjian 的 *_by_star 惯例）：
## - ability.gold_cost_by_star[star] 优先（键 "1"/"2"/"3"，兼容 int 键；允许仅配置部分星级）；
## - 该星级缺失 / 表缺失 / 值非法（非数值、非整数、越界）回退 base ability.gold_cost；
## - 返回值恒为整数 0..99；gold_cost 缺省或非法按 0。
## - 说明：Godot JSON 把整数解析为 float（如 3 -> 3.0），因此「整数」按
##   「数值且 float(v) == floor(v)」判定（与 ConfigDB 既有整数校验同口径），
##   非整数 float（如 2.5）判为非法。
## - 纯叶子：不碰场景树 / 输入 / 网络 / 文件 IO / 随机；不 preload 其它规则。

const MIN_COST := 0
const MAX_COST := 99
const DEFAULT_COST := 0
const STAR_KEYS := ["1", "2", "3"]


## 合法费用 -> 0..99；非法返回 -1。
static func _valid_cost(value) -> int:
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
		return -1
	if float(value) != floor(float(value)):
		return -1
	var cost := int(value)
	if cost < MIN_COST or cost > MAX_COST:
		return -1
	return cost


static func _base_cost(ability: Dictionary) -> int:
	var base := _valid_cost(ability.get("gold_cost", DEFAULT_COST))
	return base if base >= 0 else DEFAULT_COST


## 某星级的技能金币费用（0..99）；表 / 星级缺失或值非法时回退 base gold_cost。
## 与 `SummonUnitRules.gold_cost_for` / UI helper 双入口同源（均委托本函数）。
static func gold_cost_for(ability: Dictionary, star := 1) -> int:
	if typeof(ability) != TYPE_DICTIONARY:
		return DEFAULT_COST
	var base := _base_cost(ability)
	var raw = ability.get("gold_cost_by_star", null)
	if typeof(raw) != TYPE_DICTIONARY:
		return base
	var table: Dictionary = raw
	var star_index := clampi(int(star), 1, 3)
	var key := str(star_index)
	var value = null
	if table.has(key):
		value = table[key]
	elif table.has(star_index):
		value = table[star_index]
	else:
		return base
	var resolved := _valid_cost(value)
	return resolved if resolved >= 0 else base
