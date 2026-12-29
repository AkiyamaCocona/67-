extends RefCounted

## 小雪（format 32）公开事件 / 状态常量与镜像读写叶子：
## - misdirect_events（误打误撞，恰好 15 字段）
## - confusion_events（雪中迷途：cast 6 / redirect 9 / expired 4 字段）
## - dodge_events（闪避，恰好 5 字段）
## 全量累积、seq == events.size()、上限 4096、格 0..7、未知字段容忍。
## 属性优先、meta 兜底（与核心规则写入的字段名一致）；纯数据，不碰场景树 / 输入 / 网络。

const MISDIRECT_EVENT_TYPE := "misdirect_attack"
const MISDIRECT_EVENT_TYPES := ["misdirect_attack"]
const MISDIRECT_STRING_FIELDS := [
	"type", "attacker_id", "chosen_target_id", "actual_target_id", "attack_fx",
]
const MISDIRECT_NUMERIC_FIELDS := ["damage", "hp_lost", "target_hp", "huoyan_bonus"]
const MISDIRECT_BOOL_FIELDS := ["ranged", "true_damage", "dodged", "immune"]
const MISDIRECT_CELL_FIELDS := ["chosen_cell", "actual_cell"]
## 公开事件恰好 15 字段（顺序固定，与 mis_target_rules_data.gd 一致）。
const MISDIRECT_EVENT_FIELDS := [
	"type", "attacker_id", "chosen_target_id", "chosen_cell",
	"actual_target_id", "actual_cell", "damage", "hp_lost", "target_hp",
	"ranged", "true_damage", "huoyan_bonus", "attack_fx", "dodged", "immune",
]

const CONFUSION_EVENT_CAST := "confusion_cast"
const CONFUSION_EVENT_REDIRECT := "confusion_redirect"
const CONFUSION_EVENT_EXPIRED := "confusion_expired"
const CONFUSION_EVENT_TYPES := [
	"confusion_cast", "confusion_redirect", "confusion_expired",
]
const CONFUSION_ACTIONS := ["attack", "ability", "enhancement"]
const CONFUSION_EXPIRED_REASONS := ["expired", "cleared"]
const CONFUSION_CAST_FIELDS := [
	"type", "caster_id", "caster_side", "target_side", "cell", "remaining_turns",
]
const CONFUSION_REDIRECT_FIELDS := [
	"type", "actor_id", "actor_side", "action", "ability_id",
	"chosen_target_id", "chosen_cell", "actual_target_id", "actual_cell",
]
const CONFUSION_EXPIRED_FIELDS := ["type", "target_side", "owner_side", "reason"]
const CONFUSION_EVENT_FIELDS := {
	"confusion_cast": CONFUSION_CAST_FIELDS,
	"confusion_redirect": CONFUSION_REDIRECT_FIELDS,
	"confusion_expired": CONFUSION_EXPIRED_FIELDS,
}

const DODGE_EVENT_TYPE := "dodge"
const DODGE_EVENT_TYPES := ["dodge"]
const DODGE_SOURCE_KINDS := ["attack", "counterattack", "thorns", "skill"]
const DODGE_EVENT_FIELDS := ["type", "unit_id", "source_id", "source_kind", "cell"]

const EVENTS_MAX := 4096
const CELL_MAX := 7
const ID_MAX_LEN := 64
const LIMITED_USED_MAX := 16
const LIMITED_USED_ID_MAX_LEN := 64
const CONFUSION_TURNS_MAX := 12
## 与核心 TargetConfusionRulesData.EFFECT_KIND / DEFAULT_CHANCE 同字面值。
const CONFUSION_EFFECT_KIND := "target_confusion"
const CONFUSION_DEFAULT_CHANCE := 0.5

const MISDIRECT_EVENTS_META := "misdirect_events"
const MISDIRECT_SEQ_META := "misdirect_seq"
const CONFUSION_EVENTS_META := "confusion_events"
const CONFUSION_SEQ_META := "confusion_seq"
const DODGE_EVENTS_META := "dodge_events"
const DODGE_SEQ_META := "dodge_seq"


## 属性优先、meta 兜底读取事件数组（Dictionary / 对象两种 state 都认）。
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


static func misdirect_events_of(state) -> Array:
	return _events_of(state, MISDIRECT_EVENTS_META)


static func misdirect_seq_of(state) -> int:
	return _seq_of(state, MISDIRECT_SEQ_META)


static func set_misdirect_events(state, seq: int, events: Array) -> void:
	_set_events(state, MISDIRECT_EVENTS_META, seq, events)


static func confusion_events_of(state) -> Array:
	return _events_of(state, CONFUSION_EVENTS_META)


static func confusion_seq_of(state) -> int:
	return _seq_of(state, CONFUSION_SEQ_META)


static func set_confusion_events(state, seq: int, events: Array) -> void:
	_set_events(state, CONFUSION_EVENTS_META, seq, events)


static func dodge_events_of(state) -> Array:
	return _events_of(state, DODGE_EVENTS_META)


static func dodge_seq_of(state) -> int:
	return _seq_of(state, DODGE_SEQ_META)


static func set_dodge_events(state, seq: int, events: Array) -> void:
	_set_events(state, DODGE_EVENTS_META, seq, events)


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
