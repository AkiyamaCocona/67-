extends RefCounted

## 胖子 / 奶茶妹（format 35）公开事件与镜像读写叶子：
## - turn_start_events（回合开始被动，恰好 13 字段：type="self_damage_gold"）
## - heal_events（主动治疗，恰好 11 字段：type="heal_unit"）
## 全量累积、seq == events.size()、上限 4096、格 0..7、未知字段容忍。
## 全部是公开信息（棋盘坐标 / 单位 id / 技能 id / 星级 / 数值），无新隐藏信息、无随机。
## 另含 players[].temp_turn_gold（本回合临时金币）与 units[].free_ability_used
## （免费技能本回合已用记录）的字段常量与属性优先 / meta 兜底读写。
## 属性优先、meta 兜底（与核心规则写入的字段名一致）；纯数据，不碰场景树 / 输入 / 网络。

const TURN_START_EVENT_TYPE := "self_damage_gold"
const TURN_START_EVENT_TYPES := ["self_damage_gold"]
const TURN_START_STRING_FIELDS := ["unit_id", "ability_id"]
## 回合开始被动事件恰好 13 字段（顺序固定，与核心 TurnStartRules.EVENT_FIELDS 同口径）。
const TURN_START_EVENT_FIELDS := [
	"type", "side", "unit_id", "ability_id", "star", "hp_cost", "hp_before",
	"hp_after", "gold_gain", "gold_after", "temp_gold_after", "cell", "died",
]
const HEAL_EVENT_TYPE := "heal_unit"
const HEAL_EVENT_TYPES := ["heal_unit"]
const HEAL_STRING_FIELDS := ["caster_id", "ability_id", "target_id"]
## 主动治疗事件恰好 11 字段（顺序固定，与核心 HealUnitRules.EVENT_FIELDS 同口径）。
const HEAL_EVENT_FIELDS := [
	"type", "caster_id", "ability_id", "target_id", "target_cell", "star",
	"hp_before", "hp_after", "max_hp", "healed", "target_is_hero",
]
const EVENTS_MAX := 4096
const CELL_MAX := 7
const ID_MAX_LEN := 64
const STAR_MIN := 1
const STAR_MAX := 3
## 回合开始被动数值范围：自伤 hp_after 允许 <=0（自伤致死记录实际值）。
const HP_COST_MIN := 1
const HP_COST_MAX := 99
const HP_BEFORE_MIN := 1
const HP_AFTER_MIN := -9999
const HP_MAX := 999999
const GOLD_GAIN_MIN := 1
const GOLD_GAIN_MAX := 99
## gold_after 只有下界 0、不设上限（与 players[].gold 同口径：沙盒 / 调试金币可 >9999）；
## 仍要求严格 int。temp_gold_after 仍为 0..999。
const GOLD_AFTER_MIN := 0
const TEMP_GOLD_AFTER_MIN := 0
const TEMP_GOLD_AFTER_MAX := 999
## players[].temp_turn_gold（本回合临时金币，公开可选 int 0..999）。
const TEMP_TURN_GOLD_FIELD := "temp_turn_gold"
const TEMP_TURN_GOLD_MAX := 999
## units[].free_ability_used（免费技能本回合已用 ability_id -> true，公开可选，<=16 项）。
const FREE_ABILITY_USED_FIELD := "free_ability_used"
const FREE_ABILITY_USED_MAX := 16

const TURN_START_EVENTS_META := "turn_start_events"
const TURN_START_SEQ_META := "turn_start_seq"
const HEAL_EVENTS_META := "heal_events"
const HEAL_SEQ_META := "heal_seq"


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


## 写入镜像：真实属性存在时写属性（房主 / 客机镜像 UI 直接读），meta 同时写保证跨层一致。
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


static func turn_start_events_of(state) -> Array:
	return _events_of(state, TURN_START_EVENTS_META)


static func turn_start_seq_of(state) -> int:
	return _seq_of(state, TURN_START_SEQ_META)


static func set_turn_start_events(state, seq: int, events: Array) -> void:
	_set_events(state, TURN_START_EVENTS_META, seq, events)


static func heal_events_of(state) -> Array:
	return _events_of(state, HEAL_EVENTS_META)


static func heal_seq_of(state) -> int:
	return _seq_of(state, HEAL_SEQ_META)


static func set_heal_events(state, seq: int, events: Array) -> void:
	_set_events(state, HEAL_EVENTS_META, seq, events)


## players[].temp_turn_gold：属性优先、meta 兜底（Dictionary / 对象两种 player 都认）。
static func temp_turn_gold_of(player) -> int:
	if player == null:
		return 0
	var value = null
	if typeof(player) == TYPE_DICTIONARY:
		value = (player as Dictionary).get(TEMP_TURN_GOLD_FIELD, 0)
	elif TEMP_TURN_GOLD_FIELD in player:
		value = player.get(TEMP_TURN_GOLD_FIELD)
	elif player.has_meta(TEMP_TURN_GOLD_FIELD):
		value = player.get_meta(TEMP_TURN_GOLD_FIELD)
	if value == null:
		return 0
	return maxi(0, int(value))


## 写入镜像：真实属性存在时写属性，meta 同时写保证跨层一致。
static func set_temp_turn_gold(player, value: int) -> void:
	if player == null:
		return
	var safe := clampi(int(value), 0, TEMP_TURN_GOLD_MAX)
	if typeof(player) == TYPE_DICTIONARY:
		(player as Dictionary)[TEMP_TURN_GOLD_FIELD] = safe
		return
	if TEMP_TURN_GOLD_FIELD in player:
		player.set(TEMP_TURN_GOLD_FIELD, safe)
	player.set_meta(TEMP_TURN_GOLD_FIELD, safe)


## units[].free_ability_used：核心属性为 free_ability_used_this_turn，meta 兜底。
static func free_ability_used_of(unit) -> Dictionary:
	if unit == null:
		return {}
	var value = null
	if typeof(unit) == TYPE_DICTIONARY:
		value = (unit as Dictionary).get(FREE_ABILITY_USED_FIELD, {})
	elif "free_ability_used_this_turn" in unit:
		value = unit.get("free_ability_used_this_turn")
	else:
		value = unit.get_meta(FREE_ABILITY_USED_FIELD, {})
	return value if typeof(value) == TYPE_DICTIONARY else {}


## 写入镜像：先清空再按公开字典写回（只认 true 值）；真实属性不存在时退回 meta。
static func set_free_ability_used(unit, entries: Dictionary) -> void:
	if unit == null:
		return
	var safe: Dictionary = {}
	for key in entries:
		var ability_id := str(key)
		if ability_id == "" or ability_id.length() > ID_MAX_LEN:
			continue
		if typeof(entries[key]) == TYPE_BOOL and bool(entries[key]):
			safe[ability_id] = true
		if safe.size() >= FREE_ABILITY_USED_MAX:
			break
	if typeof(unit) == TYPE_DICTIONARY:
		(unit as Dictionary)[FREE_ABILITY_USED_FIELD] = safe
		return
	if "free_ability_used_this_turn" in unit:
		var target = unit.get("free_ability_used_this_turn")
		if typeof(target) == TYPE_DICTIONARY:
			(target as Dictionary).clear()
			for key in safe:
				(target as Dictionary)[key] = true
	unit.set_meta(FREE_ABILITY_USED_FIELD, safe.duplicate(true))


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
	if typeof(raw) == TYPE_VECTOR2I:
		var cell: Vector2i = raw
		return {"col": cell.x, "row": cell.y}
	if typeof(raw) == TYPE_DICTIONARY:
		var info: Dictionary = raw
		return {"col": int(info.get("col", -1)), "row": int(info.get("row", -1))}
	return {"col": -1, "row": -1}
