extends RefCounted

## 哲宇·炎之男 `zhe_yu` + 通用冻结（format 37）公开事件常量 + 镜像读写叶子：
## - three_point_seq / three_point_events（统一 17 字段，type = three_point_cast / three_point_shot）
## - freeze_seq / freeze_events（统一 9 字段，type = freeze_applied / freeze_expired / freeze_cleared）
## - units[].next_shot_buff (bool) / units[].frozen_turns (int 0..12)
## 两组事件全量累积、seq == events.size()、上限 4096、格 0..7；
## 全部为公开信息（棋盘坐标 / 单位 id / 命中判定结果），无新隐藏信息、无随机。
## 属性优先、meta 兜底（与核心 ThreePointEventsRules / FreezeRules 同字段名）；
## 纯数据，不碰场景树 / 输入 / 网络。

const THREE_POINT_EVENT_TYPES := ["three_point_cast", "three_point_shot"]
const THREE_POINT_STRING_FIELDS := ["caster_id", "target_id"]
const THREE_POINT_CELL_FIELDS := ["cell", "target_cell"]
const THREE_POINT_BOOL_FIELDS := ["hit", "buffed", "chase", "dodged", "immune"]
const THREE_POINT_FLOAT_FIELDS := ["chance", "roll", "multiplier"]
const THREE_POINT_INT_FIELDS := ["damage", "hp_lost", "target_hp", "frozen_turns"]
## 公开三分球事件恰好 17 字段（顺序固定，与核心 ThreePointRulesData.EVENT_FIELDS 同口径）。
const THREE_POINT_EVENT_FIELDS := (
	["type"] + THREE_POINT_STRING_FIELDS + THREE_POINT_CELL_FIELDS
	+ THREE_POINT_BOOL_FIELDS + THREE_POINT_FLOAT_FIELDS + THREE_POINT_INT_FIELDS
)
const THREE_POINT_EVENTS_MAX := 4096

const FREEZE_EVENT_TYPES := [
	"freeze_applied", "freeze_expired", "freeze_cleared"
]
const FREEZE_STRING_FIELDS := ["caster_id", "unit_id", "side", "owner_side", "reason"]
const FREEZE_INT_FIELDS := ["remaining_turns", "effect_id"]
const FREEZE_CELL_FIELD := "cell"
## 公开冻结事件恰好 9 字段（顺序固定，与核心 FreezeRules.EVENT_FIELDS 同口径）。
const FREEZE_EVENT_FIELDS := (
	["type"] + FREEZE_STRING_FIELDS + FREEZE_INT_FIELDS + [FREEZE_CELL_FIELD]
)
## reason 枚举白名单：施加（自冻）/ 到期 / 清除来源；"" 为缺省兼容。
const FREEZE_REASONS := [
	"three_point_kill", "expired", "target_died", "removed",
	"merged", "sold", "haomao_rescue", ""
]
const FREEZE_EVENTS_MAX := 4096

const THREE_POINT_EVENTS_META := "three_point_events"
const THREE_POINT_SEQ_META := "three_point_seq"
const FREEZE_EVENTS_META := "freeze_events"
const FREEZE_SEQ_META := "freeze_seq"

const CELL_MAX := 7
const ID_MAX_LEN := 64
const FROZEN_TURNS_MAX := 12
const CHANCE_MAX := 100.0
const EFFECT_ID_MIN := -1
const UNIT_NEXT_SHOT_BUFF := "next_shot_buff"
const UNIT_FROZEN_TURNS := "frozen_turns"


## 属性优先、meta 兜底读取数组（Dictionary / 对象两种 state 都认）。
static func _events_of(state, attr_name: String) -> Array:
	if state == null:
		return []
	var value = null
	if typeof(state) == TYPE_DICTIONARY:
		value = (state as Dictionary).get(attr_name, [])
	elif attr_name in state:
		value = state.get(attr_name)
	else:
		value = state.get_meta(attr_name, [])
	return value if value is Array else []


static func _seq_of(state, attr_name: String) -> int:
	if state == null:
		return 0
	var value = null
	if typeof(state) == TYPE_DICTIONARY:
		value = (state as Dictionary).get(attr_name, 0)
	elif attr_name in state:
		value = state.get(attr_name)
	else:
		value = state.get_meta(attr_name, 0)
	if value == null:
		return 0
	return maxi(0, int(value))


## 写入镜像：真实属性存在时写属性（客机镜像 UI 直接读），meta 同时写保证跨层一致。
static func _set_events(state, attr_name: String, seq: int, events: Array) -> void:
	if state == null:
		return
	var copy := events.duplicate(true)
	var safe_seq := maxi(0, int(seq))
	var seq_name := attr_name.replace("_events", "_seq")
	if typeof(state) == TYPE_DICTIONARY:
		(state as Dictionary)[attr_name] = copy
		(state as Dictionary)[seq_name] = safe_seq
		return
	if attr_name in state:
		state.set(attr_name, copy)
	if seq_name in state:
		state.set(seq_name, safe_seq)
	state.set_meta(attr_name, copy)
	state.set_meta(seq_name, safe_seq)


static func three_point_events_of(state) -> Array:
	return _events_of(state, THREE_POINT_EVENTS_META)


static func three_point_seq_of(state) -> int:
	return _seq_of(state, THREE_POINT_SEQ_META)


static func set_three_point_events(state, seq: int, events: Array) -> void:
	_set_events(state, THREE_POINT_EVENTS_META, seq, events)


static func freeze_events_of(state) -> Array:
	return _events_of(state, FREEZE_EVENTS_META)


static func freeze_seq_of(state) -> int:
	return _seq_of(state, FREEZE_SEQ_META)


static func set_freeze_events(state, seq: int, events: Array) -> void:
	_set_events(state, FREEZE_EVENTS_META, seq, events)


## 内部格（Vector2i 或 {col,row}）→ 公开 {col,row}（缺省 -1,-1 由校验拒绝）。
static func cell_to_public(raw) -> Dictionary:
	if typeof(raw) == TYPE_DICTIONARY:
		var info: Dictionary = raw
		return {"col": int(info.get("col", -1)), "row": int(info.get("row", -1))}
	var cell: Vector2i = raw if typeof(raw) == TYPE_VECTOR2I else Vector2i(-1, -1)
	return {"col": cell.x, "row": cell.y}
