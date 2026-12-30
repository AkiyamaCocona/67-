extends RefCounted

## 快照应用叶子（format 34 · 贝宁 / 犀玉）：召唤公开事件镜像与三合排队恢复。
## 客机只做镜像回放，不本地执行规则 / 不掷骰 / 不预测 / 不回滚；
## 旧 format 33 缺字段 → summon_seq 0 / summon_events [] / pending_merge_queue [] 清残留；
## 召唤事件 cell 在房主核心（SummonUnitRules.build_event）与快照公开形态都是 {col,row} 字典，
## 客机镜像按 {col,row} 直接透传（与房主 state.summon_events 同形，供 UI 状态驱动回放）。

const XFORMAT := preload("res://core/net/match_snapshot_format_xiyu.gd")
const XiaoxueApplyScript := preload("res://core/net/match_snapshot_apply_xiaoxue.gd")


## 应用入口：apply.gd 在单位 / 棋盘 / 保护罩 / 小雪恢复完成后调用。
static func apply(state, snapshot: Dictionary) -> void:
	if state == null:
		return
	apply_summon_events(state, snapshot)
	apply_pending_merge_queue(state, snapshot)


## 召唤公开事件镜像（缺失字段 → seq 0 / 空事件，覆盖即清残留）。
static func apply_summon_events(state, snapshot: Dictionary) -> void:
	var raw = snapshot.get("summon_events", [])
	XFORMAT.set_summon_events(
		state,
		maxi(0, int(snapshot.get("summon_seq", 0))),
		convert_summon_events(raw if typeof(raw) == TYPE_ARRAY else [])
	)


## 公开召唤事件白名单镜像（恰好 8 字段；cell 保持公开 {col,row} 字典直传，与房主同形）；
## 未知类型 / 非法条目跳过。
static func convert_summon_events(events: Array) -> Array:
	var out: Array = []
	for raw in events:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var info: Dictionary = raw
		var event_type := str(info.get("type", ""))
		if not XFORMAT.SUMMON_EVENT_TYPES.has(event_type):
			continue
		var cell := XFORMAT.cell_to_public(info.get("cell", null))
		out.append({
			"type": event_type,
			"caster_id": str(info.get("caster_id", "")),
			"ability_id": str(info.get("ability_id", "")),
			"unit_id": str(info.get("unit_id", "")),
			"def_id": str(info.get("def_id", "")),
			"star": int(info.get("star", 1)),
			"side": str(info.get("side", "")),
			"cell": {"col": int(cell.get("col", 0)), "row": int(cell.get("row", 0))},
		})
	return out


## 三合排队恢复：缺失（旧 33）/ 空 → 清空；每项规范化 limited_used 后写回镜像。
## 防御性不变量（G1）：校验层已拒绝「head 空 + 队列非空」快照；若镜像仍出现孤儿队列
## （head 为空而队列非空，仅内部兜底路径可能出现），把队首晋升为 state.pending_merge 并移出队列，
## 保证 is_pending_merge()==true 时 pending_merge_side() 永不为空（避免客机软锁）。
static func apply_pending_merge_queue(state, snapshot: Dictionary) -> void:
	var raw = snapshot.get("pending_merge_queue", [])
	var queue: Array = []
	if typeof(raw) == TYPE_ARRAY:
		for item in raw:
			if typeof(item) != TYPE_DICTIONARY:
				continue
			var entry: Dictionary = (item as Dictionary).duplicate(true)
			if entry.is_empty():
				continue
			var used := XiaoxueApplyScript.limited_used_public(entry.get("limited_used", []))
			if used.is_empty():
				entry.erase("limited_used")
			else:
				entry["limited_used"] = used
			queue.append(entry)
	if "pending_merge" in state:
		var head = state.pending_merge
		if typeof(head) == TYPE_DICTIONARY and (head as Dictionary).is_empty() \
			and not queue.is_empty():
			state.pending_merge = queue.pop_front()
	XFORMAT.set_pending_merge_queue(state, queue)
