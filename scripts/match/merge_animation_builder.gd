extends RefCounted

## 三合动画条目构建（从 main_combat_visuals.gd 等价抽出以控制文件行数）：
## 一帧内多次三合只展示最后一合；棋盘/备战席来源位置、星级与目标中心均由公开事件算出。

static func flush(host) -> void:
	host._merge_animation_scheduled = false
	if host._pending_merge_events.is_empty() or not is_instance_valid(host._merge_animation):
		host._pending_merge_events.clear()
		return
	var events: Array = host._pending_merge_events
	host._pending_merge_events = []
	# 一次操作最多展示最后一合；3★ 的最终形态更重要。
	var event = events.back()
	if typeof(event) != TYPE_DICTIONARY:
		return
	var item := build_item(host, event)
	if item.is_empty():
		return
	host._merge_animation.play([item])


static func build_item(host, event: Dictionary) -> Dictionary:
	var piece_id := str(event.get("piece_id", ""))
	var config = host.get_node_or_null("/root/ConfigDB")
	var piece: Dictionary = config.get_piece(piece_id) if config != null else {}
	if piece.is_empty():
		return {}
	var event_side := str(event.get("side", ""))
	var bench_visible := bench_visible_for(host, event_side)
	var collected := _collection_points(host, event, bench_visible)
	var source_positions: Array = collected["positions"]
	var kind := str(event.get("kind", ""))
	var resolved := _target_and_view(host, event, kind, bench_visible, source_positions)
	return {
		"sources": source_positions,
		"source_stars": collected["stars"],
		"target": resolved["target"],
		"target_view": resolved["view"],
		"piece": piece,
		"color": host._faction_color(piece),
		"token_size": host._piece_token_size(),
		"new_star": int(event.get("to_star", 2)),
		"recycled": kind == "recycled",
		"pending": kind == "pending",
	}


## 三合素材来源位置与星级（棋盘格心 / 可见备战席格心）。
static func _collection_points(host, event: Dictionary, bench_visible: bool) -> Dictionary:
	var source_positions: Array = []
	var source_stars: Array = []
	var sources: Array = event.get("sources", [])
	for source in sources:
		if typeof(source) != TYPE_DICTIONARY:
			continue
		var kind := str(source.get("kind", ""))
		if kind == "board" and is_instance_valid(host._board):
			var cell = source.get("cell", Vector2i(-1, -1))
			if typeof(cell) == TYPE_VECTOR2I and cell != Vector2i(-1, -1):
				source_positions.append(host._board.cell_global_rect(cell).get_center())
				source_stars.append(int(source.get("star", 1)))
		elif kind == "bench" and bench_visible and is_instance_valid(host._bench):
			var index := int(source.get("index", -1))
			if index >= 0:
				source_positions.append(host._bench.slot_global_center(index))
				source_stars.append(int(source.get("star", 1)))
	return {"positions": source_positions, "stars": source_stars}


## 落点与目标视图（备战席格 / 棋盘格 / 多来源中心兜底）。
static func _target_and_view(
	host, event: Dictionary, kind: String, bench_visible: bool, source_positions: Array
) -> Dictionary:
	var target := center_of(host, source_positions)
	var target_view = null
	if kind == "bench" and bench_visible and is_instance_valid(host._bench):
		var bench_index := int(event.get("index", -1))
		target = host._bench.slot_global_center(bench_index)
		target_view = host._bench.piece_view_at(bench_index)
	elif kind == "board" and is_instance_valid(host._board):
		var cell = event.get("cell", Vector2i(-1, -1))
		if typeof(cell) == TYPE_VECTOR2I:
			target = host._board.cell_global_rect(cell).get_center()
			var state = host._current_match_state()
			if state != null and state.board != null:
				target_view = host._board.unit_view(state.board.unit_at(cell))
	return {"target": target, "view": target_view}


## 联机时只显示 local_side 的备战席；对手的备战席合成退化为棋盘中心动画。
static func bench_visible_for(host, event_side: String) -> bool:
	if not host._online:
		return true
	return event_side == host._display_side()


static func center_of(host, points: Array) -> Vector2:
	if points.is_empty():
		if host != null and is_instance_valid(host._board):
			return host._board.get_global_rect().get_center()
		return Vector2.ZERO
	var total := Vector2.ZERO
	for point in points:
		total += point
	return total / float(points.size())
