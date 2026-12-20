extends RefCounted

## 联机快照的共享格式常量与极小工具；不碰节点/RPC/文件。
## 捕获、校验、应用三个模块都从这里取同一份格式定义。

const FORMAT_VERSION := 26
## format 26 对 25 缺省兼容：旧快照（format 25）仍可通过校验并 apply。
## 本版只改 units[].fatian.attack_radius 语义（含宝器有效射程值），字段结构不变、无新隐藏信息；
## format 25 及更早的快照按缺省 attack_radius 回落，客机不重复叠加宝器加成。
const ACCEPTED_FORMATS := [25, 26]
const SIDES := ["player", "enemy"]
const PHASES := ["TURN_START", "TURN_ACTIONS", "TURN_END", "ROUND_END", "MATCH_END"]
const WINNERS := ["", "player", "enemy", "draw"]
## 独立行动额度类别（三头六臂等 action_quota 强化）；顺序固定，快照只公开这些键。
const ACTION_QUOTA_CATEGORIES := ["move", "attack", "action_skill"]
## 定身术公开事件类型（cast / expired / cleared，均为公开信息，无隐藏信息）。
const IMMOBILIZE_EVENT_TYPES := [
	"immobilize_cast", "immobilize_expired", "immobilize_cleared"
]
## 救命毫毛三态（公开；无技能 = none）。格式 23 新增，均非隐藏信息。
const HAOMAO_STATES := ["none", "valid", "invalid", "spent"]
## 救命毫毛公开事件类型（救回 = 致命拦截 → 移到备战席 → 满血）。
const HAOMAO_EVENT_TYPES := ["haomao_rescue"]
## 状态印章容器公开键（金刚不坏「金」/ 定身术「定」，固定顺序 ding < jin）。
const STATUS_SEAL_KEYS := ["ding", "jin"]
## 法天象地公开事件类型（cast / revert / move；均为公开信息，无隐藏信息）。
const FATIAN_EVENT_TYPES := ["fatian_cast", "fatian_revert", "fatian_move"]
## 法天象地公开字段（units[].fatian 与 board_cells[] 条目共用）。
const FATIAN_STATE_FIELDS := ["active", "center", "mult", "footprint_radius", "attack_radius"]
const BOARD_CELL_FIELDS := ["col", "row", "unit_id", "fatian"]
## 反伤公开事件字段分组（校验器从这里取，避免字段表漂移）。
const THORNS_STRING_FIELDS := ["source_id", "target_id"]
const THORNS_NUMERIC_FIELDS := ["value", "damage", "hp_lost"]
const THORNS_BOOL_FIELDS := ["jingang_halved", "blocked"]
const THORNS_CELL_FIELD := "cell"
const THORNS_EVENT_FIELDS := (
	THORNS_STRING_FIELDS + THORNS_NUMERIC_FIELDS
	+ THORNS_BOOL_FIELDS + [THORNS_CELL_FIELD]
)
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
