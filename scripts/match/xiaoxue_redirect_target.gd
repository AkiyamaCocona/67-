extends RefCounted

## 本地/房主表现解析（只读公开事件，不改状态/不判定规则）：
## 从 state 新增的 confusion_redirect / misdirect_attack 事件解析本次动作的实际目标 id 与格位，
## 供 main_combat_visuals 在 unit_attacked / unit_skill_used / huoyan_used 等信号到达时
## 纠正动画指向（导演信号带的是玩家原选定目标；实际目标写在公开事件里）。
## 客机不走这里的覆盖（net 的 attack_visual_requested / ability_events 已携带实际目标）。

static func begin_events(state) -> Dictionary:
	return {
		"confusion": _events(state, "confusion_events").size(),
		"misdirect": _events(state, "misdirect_events").size(),
	}


## actions: ["attack"] / ["ability"] / ["enhancement"]（按事件 action 字段过滤）；
## misdirect 仅普攻生效。返回 {}（未重定向）或 {redirected, target_id, target_cell}。
static func consume(state, marks: Dictionary, actor_id: String, actions: Array) -> Dictionary:
	if state == null or actor_id == "":
		return {}
	var result := {}
	var confusion := _events(state, "confusion_events")
	var c_start := clampi(int(marks.get("confusion", 0)), 0, confusion.size())
	for i in range(c_start, confusion.size()):
		var ev = confusion[i]
		if typeof(ev) != TYPE_DICTIONARY:
			continue
		if str(ev.get("type", "")) != "confusion_redirect":
			continue
		if str(ev.get("actor_id", "")) != actor_id:
			continue
		if not actions.has(str(ev.get("action", ""))):
			continue
		result = _hit(ev, "actual_target_id", "actual_cell")
	if actions.has("attack"):
		var mis := _events(state, "misdirect_events")
		var m_start := clampi(int(marks.get("misdirect", 0)), 0, mis.size())
		for i in range(m_start, mis.size()):
			var ev = mis[i]
			if typeof(ev) != TYPE_DICTIONARY:
				continue
			if str(ev.get("type", "")) != "misdirect_attack":
				continue
			if str(ev.get("attacker_id", "")) != actor_id:
				continue
			result = _hit(ev, "actual_target_id", "actual_cell")
	if result.is_empty() or str(result.get("target_id", "")) == "":
		return {}
	return result


static func _hit(event: Dictionary, id_field: String, cell_field: String) -> Dictionary:
	return {
		"redirected": true,
		"target_id": str(event.get(id_field, "")),
		"target_cell": public_cell(event.get(cell_field)),
	}


static func _events(state, field: String) -> Array:
	if state == null:
		return []
	var raw = state.get(field)
	return raw if typeof(raw) == TYPE_ARRAY else []


static func public_cell(raw) -> Vector2i:
	if typeof(raw) == TYPE_VECTOR2I:
		return raw
	if raw is Array and (raw as Array).size() >= 2:
		return Vector2i(int(raw[0]), int(raw[1]))
	if typeof(raw) == TYPE_DICTIONARY:
		return Vector2i(int(raw.get("col", -1)), int(raw.get("row", -1)))
	return Vector2i(-1, -1)
