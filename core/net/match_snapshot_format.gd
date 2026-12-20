extends RefCounted

## 联机快照的共享格式常量与极小工具；不碰节点/RPC/文件。
## 捕获、校验、应用三个模块都从这里取同一份格式定义。

const FORMAT_VERSION := 27
## format 27 对 26 缺省兼容：旧快照（format 26 及更早）仍可通过校验并 apply。
## 本版只新增顶层公开 attack_seq / attack_events[]（每次攻击一条，带 target_cell 公开坐标），
## 字段结构其余不变、无新隐藏信息；format 26 及更早无该字段时按 seq 0 / 空事件回落，
## 客机对旧快照回退 HP 差反推（由表现层实现）。
const ACCEPTED_FORMATS := [26, 27]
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
## 攻击公开事件（format 27）：每条 {attacker_id, target_id, target_cell:{col,row}}；
## 均为公开信息（棋盘坐标 / 单位 id），无隐藏信息。字段表由 capture/validate/apply 共用。
const ATTACK_STRING_FIELDS := ["attacker_id", "target_id"]
const ATTACK_CELL_FIELD := "target_cell"
## 攻击事件在 MatchState 上的存储键（set_meta/get_meta，与 AttackRules 同字面值）。
const ATTACK_EVENTS_META := "attack_events"
const ATTACK_SEQ_META := "attack_seq"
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


## 攻击公开事件镜像读写（逻辑层存在 MatchState 的 meta 上；与 AttackRules 同一套键）。
## 缺省 / 非法形状回落空事件 / seq 0，兼容 format 26 及更早快照。
static func attack_events_of(state) -> Array:
	if state == null:
		return []
	var value = state.get_meta(ATTACK_EVENTS_META, [])
	return value if value is Array else []


static func attack_seq_of(state) -> int:
	if state == null:
		return 0
	return maxi(0, int(state.get_meta(ATTACK_SEQ_META, 0)))


static func set_attack_events(state, seq: int, events: Array) -> void:
	if state == null:
		return
	state.set_meta(ATTACK_EVENTS_META, events.duplicate(true))
	state.set_meta(ATTACK_SEQ_META, maxi(0, seq))
