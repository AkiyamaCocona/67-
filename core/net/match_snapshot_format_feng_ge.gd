extends RefCounted

## 峰哥 `feng_ge`（format 36）被动「援盾」`feng_ge_yundun` 公开事件常量 + 镜像读写叶子：
## - divine_shield_events（恰好 8 字段，type="divine_shield_echo"）
## 全量累积、seq == events.size()、上限 4096、格 0..7、未知字段容忍。
## 全部是公开信息（棋盘坐标 / 单位 id / 阵营 / 技能 id），无新隐藏信息、无随机。
## 属性优先、meta 兜底（与核心 MatchState 写入的字段名一致）；纯数据，不碰场景树 / 输入 / 网络。

const DIVINE_SHIELD_EVENT_TYPE := "divine_shield_echo"
const DIVINE_SHIELD_EVENT_TYPES := ["divine_shield_echo"]
const DIVINE_SHIELD_STRING_FIELDS := [
	"caster_id", "caster_side", "broken_unit_id", "broken_side", "ability_id",
]
const DIVINE_SHIELD_CELL_FIELDS := ["broken_cell", "caster_cell"]
## 公开破盾回盾事件恰好 8 字段（顺序固定，与核心 FengGeYundun 事件同口径）。
const DIVINE_SHIELD_EVENT_FIELDS := (
	["type"] + DIVINE_SHIELD_STRING_FIELDS + DIVINE_SHIELD_CELL_FIELDS
)
const DIVINE_SHIELD_EVENTS_MAX := 4096
const CELL_MAX := 7
const ID_MAX_LEN := 64

const DIVINE_SHIELD_EVENTS_META := "divine_shield_events"
const DIVINE_SHIELD_SEQ_META := "divine_shield_seq"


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


static func divine_shield_events_of(state) -> Array:
	return _events_of(state, DIVINE_SHIELD_EVENTS_META)


static func divine_shield_seq_of(state) -> int:
	return _seq_of(state, DIVINE_SHIELD_SEQ_META)


static func set_divine_shield_events(state, seq: int, events: Array) -> void:
	_set_events(state, DIVINE_SHIELD_EVENTS_META, seq, events)


## 内部格（Vector2i 或 {col,row}）→ 公开 {col,row}（缺省 -1,-1 由校验拒绝）。
static func cell_to_public(raw) -> Dictionary:
	if typeof(raw) == TYPE_DICTIONARY:
		var info: Dictionary = raw
		return {"col": int(info.get("col", -1)), "row": int(info.get("row", -1))}
	var cell: Vector2i = raw if typeof(raw) == TYPE_VECTOR2I else Vector2i(-1, -1)
	return {"col": cell.x, "row": cell.y}
