extends RefCounted

## 快照应用叶子（format 36 · 峰哥「援盾」）：
## 破盾回盾公开事件镜像（divine_shield_seq/events）；
## 客机只做镜像回放，不本地执行规则 / 不掷骰 / 不预测 / 不回滚；
## 旧 format 35 缺字段 → seq 0 / [] 清残留；
## 事件 broken_cell/caster_cell 在房主核心与快照公开形态都是 {col,row} 字典，
## 客机镜像按 {col,row} 直接透传（与房主 state.divine_shield_events 同形，供 UI 状态驱动回放）。

const FENG_GE_FORMAT := preload("res://core/net/match_snapshot_format_feng_ge.gd")


static func apply(state, snapshot: Dictionary) -> void:
	if state == null:
		return
	var raw = snapshot.get("divine_shield_events", [])
	FENG_GE_FORMAT.set_divine_shield_events(
		state,
		maxi(0, int(snapshot.get("divine_shield_seq", 0))),
		convert_divine_shield_events(raw if typeof(raw) == TYPE_ARRAY else [])
	)


## 公开破盾回盾事件白名单镜像（恰好 8 字段；格保持公开 {col,row} 字典直传）。
static func convert_divine_shield_events(events: Array) -> Array:
	var out: Array = []
	for raw in events:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var info: Dictionary = raw
		var event_type := str(info.get("type", ""))
		if not FENG_GE_FORMAT.DIVINE_SHIELD_EVENT_TYPES.has(event_type):
			continue
		var broken_cell := FENG_GE_FORMAT.cell_to_public(info.get("broken_cell", null))
		var caster_cell := FENG_GE_FORMAT.cell_to_public(info.get("caster_cell", null))
		out.append({
			"type": event_type,
			"caster_id": str(info.get("caster_id", "")),
			"caster_side": str(info.get("caster_side", "")),
			"broken_unit_id": str(info.get("broken_unit_id", "")),
			"broken_side": str(info.get("broken_side", "")),
			"broken_cell": {"col": int(broken_cell.get("col", 0)), "row": int(broken_cell.get("row", 0))},
			"caster_cell": {"col": int(caster_cell.get("col", 0)), "row": int(caster_cell.get("row", 0))},
			"ability_id": str(info.get("ability_id", "")),
		})
	return out
