extends RefCounted

## 战斗表现事件：三合动画、攻击/技能命中表现、客机事件回放与攻击手势。
## 由 main.gd 持有；信号从 main 的导演/联机流程接到这里，只做表现。

const AttackRulesScript := preload("res://core/rules/attack_rules.gd")

var _m = null


## main 是 main.gd 实例；棋盘、备战席与各流程都借用它。
func setup(main) -> void:
	_m = main


func on_merge_events(events: Array) -> void:
	if events.is_empty():
		return
	_m._pending_merge_events.append_array(events.duplicate(true))
	if _m._merge_animation_scheduled:
		return
	_m._merge_animation_scheduled = true
	call_deferred("flush_merge_animations")


## 延迟到本帧末尾统一播放，一帧内多次三合只留最后一合。
func flush_merge_animations() -> void:
	_m._merge_animation_scheduled = false
	if _m._pending_merge_events.is_empty() or not is_instance_valid(_m._merge_animation):
		_m._pending_merge_events.clear()
		return
	var events: Array = _m._pending_merge_events
	_m._pending_merge_events = []
	# 一次操作最多展示最后一合；3★ 的最终形态更重要。
	var event = events.back()
	if typeof(event) != TYPE_DICTIONARY:
		return
	var item := build_merge_animation_item(event)
	if item.is_empty():
		return
	_m._merge_animation.play([item])


func build_merge_animation_item(event: Dictionary) -> Dictionary:
	var piece_id := str(event.get("piece_id", ""))
	var config = _m.get_node_or_null("/root/ConfigDB")
	var piece: Dictionary = config.get_piece(piece_id) if config != null else {}
	if piece.is_empty():
		return {}
	var event_side := str(event.get("side", ""))
	var bench_visible := merge_bench_visible(event_side)
	var sources: Array = event.get("sources", [])
	var source_positions: Array = []
	var source_stars: Array = []
	for source in sources:
		if typeof(source) != TYPE_DICTIONARY:
			continue
		var kind := str(source.get("kind", ""))
		if kind == "board" and is_instance_valid(_m._board):
			var cell = source.get("cell", Vector2i(-1, -1))
			if typeof(cell) == TYPE_VECTOR2I and cell != Vector2i(-1, -1):
				source_positions.append(_m._board.cell_global_rect(cell).get_center())
				source_stars.append(int(source.get("star", 1)))
		elif kind == "bench" and bench_visible and is_instance_valid(_m._bench):
			var index := int(source.get("index", -1))
			if index >= 0:
				source_positions.append(_m._bench.slot_global_center(index))
				source_stars.append(int(source.get("star", 1)))

	var kind := str(event.get("kind", ""))
	var target := merge_animation_center(source_positions)
	var target_view = null
	if kind == "bench" and bench_visible and is_instance_valid(_m._bench):
		var bench_index := int(event.get("index", -1))
		target = _m._bench.slot_global_center(bench_index)
		target_view = _m._bench.piece_view_at(bench_index)
	elif kind == "board" and is_instance_valid(_m._board):
		var cell = event.get("cell", Vector2i(-1, -1))
		if typeof(cell) == TYPE_VECTOR2I:
			target = _m._board.cell_global_rect(cell).get_center()
			var state = _m._current_match_state()
			if state != null and state.board != null:
				target_view = _m._board.unit_view(state.board.unit_at(cell))

	return {
		"sources": source_positions,
		"source_stars": source_stars,
		"target": target,
		"target_view": target_view,
		"piece": piece,
		"color": _m._faction_color(piece),
		"token_size": _m._piece_token_size(),
		"new_star": int(event.get("to_star", 2)),
		"recycled": kind == "recycled",
		"pending": kind == "pending",
	}


## 联机时只显示 local_side 的备战席；对手的备战席合成退化为棋盘中心动画。
func merge_bench_visible(event_side: String) -> bool:
	if not _m._online:
		return true
	return event_side == _m._display_side()


func merge_animation_center(points: Array) -> Vector2:
	if points.is_empty():
		if is_instance_valid(_m._board):
			return _m._board.get_global_rect().get_center()
		return _m.size * 0.5
	var total := Vector2.ZERO
	for point in points:
		total += point
	return total / float(points.size())


## 本地/热座/房主：先播攻击动画，再同步 HP/死亡/可行动状态。
func on_unit_attacked(
	attacker_id: String,
	target_id: String,
	damage: int,
	_target_hp: int,
	ranged: bool,
	huoyan_bonus := 0
) -> void:
	_m._cancel_result_wait()
	if is_instance_valid(_m._board):
		_m._last_attack_duration = _m._board.play_attack(
			attacker_id, target_id, damage, ranged, _target_hp, huoyan_bonus
		)
	_m._sync_all()


## 客机：快照确认后先播攻击动画，再同步 HP/死亡/可行动状态。
func on_client_attack_visual(
	attacker_id: String,
	target_id: String,
	damage: int,
	ranged: bool,
	huoyan_bonus := 0
) -> void:
	_m._cancel_result_wait()
	var target_hp := -1
	if is_instance_valid(_m._board):
		var target_view = _m._board.unit_view(target_id)
		if target_view != null:
			var before_hp = target_view.get("hp")
			if typeof(before_hp) == TYPE_INT or typeof(before_hp) == TYPE_FLOAT:
				target_hp = maxi(0, int(before_hp) - damage)
		_m._last_attack_duration = _m._board.play_attack(
			attacker_id, target_id, damage, ranged, target_hp, huoyan_bonus
		)
	_m._sync_all()


## 本地/房主：先播技能表现，再同步 HP/死亡/可行动状态。
func on_unit_skill_used(
	caster_id: String,
	ability_id: String,
	target_id: String,
	damage: int,
	target_hp: int,
	target_cell: Vector2i,
	honorable := false,
	damage_bonus_after := 0,
	damage_bonus_delta := 0
) -> void:
	_m._cancel_result_wait()
	var visual_id := ability_visual_id(ability_id)
	if is_instance_valid(_m._board):
		_m._last_attack_duration = _m._board.play_skill(
			caster_id, target_id, damage, target_cell,
			visual_id, honorable, damage_bonus_after, damage_bonus_delta, target_hp
		)
	_m._sync_all()


## 火眼金睛：本地/房主释放后播放金光与显形表现，再同步状态。
func on_huoyan_used(
	caster_id: String, target_id: String, revealed: bool, _mark_half_turns: int
) -> void:
	_m._cancel_result_wait()
	if is_instance_valid(_m._board):
		_m._board.play_huoyan(caster_id, target_id, revealed)
	_m._sync_all()


## 客机：快照里的公开火眼金睛事件 → 本地播放同一套表现。
func on_client_huoyan_visual(events: Array) -> void:
	for event in events:
		if typeof(event) != TYPE_DICTIONARY:
			continue
		on_huoyan_used(
			str(event.get("caster_id", "")),
			str(event.get("target_id", "")),
			bool(event.get("revealed", false)),
			int(event.get("mark_half_turns", 0))
		)


## 技能 JSON 的 visual.skill → 表现 id；缺省沿用墨锋的水墨残影。
func ability_visual_id(ability_id: String) -> String:
	var config = _m.get_node_or_null("/root/ConfigDB")
	if config == null:
		return "ink_slash"
	var ability: Dictionary = config.get_ability(ability_id)
	var visual = ability.get("visual", {})
	if typeof(visual) == TYPE_DICTIONARY:
		var skill := str(visual.get("skill", ""))
		if skill != "":
			return skill
	return "ink_slash"


## 客机：快照里的公开技能事件 → 本地播放同一套表现。
func on_client_skill_visual(events: Array) -> void:
	for event in events:
		if typeof(event) != TYPE_DICTIONARY:
			continue
		on_unit_skill_used(
			str(event.get("caster_id", "")),
			str(event.get("ability_id", "")),
			str(event.get("target_id", "")),
			int(event.get("damage", 0)),
			int(event.get("target_hp", 0)),
			event.get("target_cell", Vector2i.ZERO),
			bool(event.get("honorable", false)),
			int(event.get("damage_bonus_after", 0)),
			int(event.get("damage_bonus_delta", 0))
		)


## 攻击手势：200ms 长按、箭头瞄准、松手提交都走这里。
func setup_attack_gesture() -> void:
	if is_instance_valid(_m._attack_gesture):
		return
	var state = _m._current_match_state()
	if state == null or not is_instance_valid(_m._board) \
		or not is_instance_valid(_m._attack_arrow):
		return
	_m._attack_gesture = _m.ATTACK_GESTURE_SCRIPT.new()
	_m._attack_gesture.name = "AttackGesture"
	_m.add_child(_m._attack_gesture)
	_m._attack_gesture.setup(
		_m._board,
		state,
		_m._attack_arrow,
		Callable(self, "can_attack_now"),
		Callable(_m, "_clear_board_selection")
	)
	_m._attack_gesture.attack_requested.connect(on_attack_requested)


func can_attack_now() -> bool:
	if _m._settings.is_open():
		return false
	if _m._skill_targeting_active():
		return false
	return _m._can_place_now()


func on_attack_requested(attacker_id: String, target_id: String) -> void:
	if not can_attack_now():
		return
	commit_unit_attack(attacker_id, target_id)


func commit_unit_attack(attacker_id: String, target_id: String) -> bool:
	if _m._online:
		if not is_instance_valid(_m._online_turn_flow):
			return false
		return _m._online_turn_flow.request_attack_unit(attacker_id, target_id)
	if not is_instance_valid(_m._local_turn_flow):
		return false
	var result: Dictionary = _m._local_turn_flow.attack_unit(attacker_id, target_id)
	if not bool(result.get("ok", false)):
		_m._show_toast(attack_error_text(str(result.get("error_code", ""))))
		_m._sync_all()
		return false
	return true


func attack_error_text(code: String) -> String:
	match code:
		AttackRulesScript.ERR_OUT_OF_RANGE:
			return "目 标 不 在 攻 击 范 围"
		AttackRulesScript.ERR_NOT_YOUR_TURN, AttackRulesScript.ERR_PHASE:
			return "现 在 不 是 你 的 回 合"
		AttackRulesScript.ERR_CANNOT_ACT:
			return "该 棋 子 本 回 合 已 行 动"
		_:
			return "无 法 攻 击"


func cancel_attack() -> void:
	if is_instance_valid(_m._attack_gesture):
		_m._attack_gesture.cancel()
