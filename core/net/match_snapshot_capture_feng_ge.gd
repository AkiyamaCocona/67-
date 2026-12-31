extends RefCounted

## 快照捕获叶子（format 36 · 峰哥「援盾」）：破盾回盾公开事件
## divine_shield_seq/divine_shield_events（divine_shield_echo，恰好 8 字段）。
## 全部公开信息、无随机、无隐藏信息；捕获只读权威状态，不执行规则、不掷骰。

const FENG_GE_FORMAT := preload("res://core/net/match_snapshot_format_feng_ge.gd")


## 公开事件 block（顶层 2 个字段；seq 按捕获后数组长度写，契约 seq == events.size()）。
static func capture_event_block(state) -> Dictionary:
	var events := capture_divine_shield_events(state)
	return {
		"divine_shield_seq": events.size(),
		"divine_shield_events": events,
	}


## 破盾回盾公开事件：白名单恰好 8 字段；broken_cell/caster_cell 归一为公开 {col,row}。
## 未知类型 / 非字典条目跳过。
static func capture_divine_shield_events(state) -> Array:
	var out: Array = []
	for raw in FENG_GE_FORMAT.divine_shield_events_of(state):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var info: Dictionary = raw
		var event_type := str(info.get("type", ""))
		if not FENG_GE_FORMAT.DIVINE_SHIELD_EVENT_TYPES.has(event_type):
			continue
		out.append({
			"type": event_type,
			"caster_id": str(info.get("caster_id", "")),
			"caster_side": str(info.get("caster_side", "")),
			"broken_unit_id": str(info.get("broken_unit_id", "")),
			"broken_side": str(info.get("broken_side", "")),
			"broken_cell": FENG_GE_FORMAT.cell_to_public(info.get("broken_cell", null)),
			"caster_cell": FENG_GE_FORMAT.cell_to_public(info.get("caster_cell", null)),
			"ability_id": str(info.get("ability_id", "")),
		})
	return out
