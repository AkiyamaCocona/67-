extends RefCounted

## 快照捕获叶子（format 34 · 贝宁 / 犀玉）：召唤公开事件 summon_seq/summon_events
## 与三合排队 pending_merge_queue。全部公开信息（棋盘坐标 / 单位 id / 定义 id / 星级 /
## 三合待放置队列），无隐藏信息；捕获只读权威状态，不执行规则、不掷骰。

const XFORMAT := preload("res://core/net/match_snapshot_format_xiyu.gd")
const XiaoxueCaptureScript := preload("res://core/net/match_snapshot_capture_xiaoxue.gd")


## 公开事件 block（顶层 3 个字段；seq 按捕获后数组长度写，契约 seq == events.size()）。
static func capture_event_block(state) -> Dictionary:
	var summon_events := capture_summon_events(state)
	return {
		"summon_seq": summon_events.size(),
		"summon_events": summon_events,
		"pending_merge_queue": capture_pending_merge_queue(state),
	}


## 召唤公开事件（format 34）：白名单恰好 8 字段；cell Vector2i → 公开 {col,row}；
## 未知类型 / 非字典条目跳过。
static func capture_summon_events(state) -> Array:
	var out: Array = []
	for raw in XFORMAT.summon_events_of(state):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var info: Dictionary = raw
		var event_type := str(info.get("type", ""))
		if not XFORMAT.SUMMON_EVENT_TYPES.has(event_type):
			continue
		out.append({
			"type": event_type,
			"caster_id": str(info.get("caster_id", "")),
			"ability_id": str(info.get("ability_id", "")),
			"unit_id": str(info.get("unit_id", "")),
			"def_id": str(info.get("def_id", "")),
			"star": int(info.get("star", 1)),
			"side": str(info.get("side", "")),
			"cell": XFORMAT.cell_to_public(info.get("cell", null)),
		})
	return out


## 三合排队：逐项走 pending_merge 公开化（limited_used 规范化）；非字典条目跳过。
static func capture_pending_merge_queue(state) -> Array:
	var out: Array = []
	for raw in XFORMAT.pending_merge_queue_of(state):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = XiaoxueCaptureScript.pending_merge_public(raw)
		if entry.is_empty():
			continue
		out.append(entry)
	return out
