extends RefCounted

## 贝宁 / 犀玉（format 34）公开召唤事件与三合排队常量 + 镜像读写叶子：
## - summon_events（召唤，恰好 8 字段：type/caster_id/ability_id/unit_id/def_id/star/side/cell）
## - pending_merge_queue（三合排队，元素形状与 pending_merge 相同）
## 全量累积、seq == events.size()、上限 4096、格 0..7、未知字段容忍。
## 全部是公开信息（棋盘坐标 / 单位 id / 定义 id / 星级），无新隐藏信息。
## 属性优先、meta 兜底（与核心规则写入的字段名一致）；纯数据，不碰场景树 / 输入 / 网络。

const SUMMON_EVENT_TYPE := "summon"
const SUMMON_EVENT_TYPES := ["summon"]
const SUMMON_STRING_FIELDS := ["caster_id", "ability_id", "unit_id", "def_id"]
## 公开召唤事件恰好 8 字段（顺序固定，与核心 SummonUnitRules 事件同口径）。
const SUMMON_EVENT_FIELDS := [
	"type", "caster_id", "ability_id", "unit_id", "def_id", "star", "side", "cell",
]
const SUMMON_EVENTS_MAX := 4096
const CELL_MAX := 7
const ID_MAX_LEN := 64
const STAR_MIN := 1
const STAR_MAX := 3
## 三合排队长度上限（防御性；正常对局远低于此）。
const PENDING_MERGE_QUEUE_MAX := 32

const SUMMON_EVENTS_META := "summon_events"
const SUMMON_SEQ_META := "summon_seq"
const PENDING_MERGE_QUEUE_META := "pending_merge_queue"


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


static func summon_events_of(state) -> Array:
	return _events_of(state, SUMMON_EVENTS_META)


static func summon_seq_of(state) -> int:
	return _seq_of(state, SUMMON_SEQ_META)


static func set_summon_events(state, seq: int, events: Array) -> void:
	_set_events(state, SUMMON_EVENTS_META, seq, events)


## 三合排队：真实属性 / Dictionary / meta 三种镜像都认。
static func pending_merge_queue_of(state) -> Array:
	return _events_of(state, PENDING_MERGE_QUEUE_META)


static func set_pending_merge_queue(state, queue: Array) -> void:
	if state == null:
		return
	var copy := queue.duplicate(true)
	if typeof(state) == TYPE_DICTIONARY:
		(state as Dictionary)[PENDING_MERGE_QUEUE_META] = copy
		return
	if PENDING_MERGE_QUEUE_META in state:
		state.set(PENDING_MERGE_QUEUE_META, copy)
	state.set_meta(PENDING_MERGE_QUEUE_META, copy)


## 公开格 {col,row}（或 Vector2i）→ 内部 Vector2i；非法回落哨兵 (-1,-1)。
static func cell_to_vec(raw) -> Vector2i:
	if typeof(raw) == TYPE_VECTOR2I:
		return raw
	if typeof(raw) != TYPE_DICTIONARY:
		return Vector2i(-1, -1)
	var cell: Dictionary = raw
	var col = cell.get("col", null)
	var row = cell.get("row", null)
	if typeof(col) != TYPE_INT and typeof(col) != TYPE_FLOAT:
		return Vector2i(-1, -1)
	if typeof(row) != TYPE_INT and typeof(row) != TYPE_FLOAT:
		return Vector2i(-1, -1)
	return Vector2i(int(col), int(row))


## 内部格（Vector2i 或 {col,row}）→ 公开 {col,row}（缺省 -1,-1 由校验拒绝）。
static func cell_to_public(raw) -> Dictionary:
	if typeof(raw) == TYPE_DICTIONARY:
		var info: Dictionary = raw
		return {"col": int(info.get("col", -1)), "row": int(info.get("row", -1))}
	var cell: Vector2i = raw if typeof(raw) == TYPE_VECTOR2I else Vector2i(-1, -1)
	return {"col": cell.x, "row": cell.y}
