extends TestCase

## 定身术交互反馈单测（纯视图/UI，不加载主场景）：
## - 目标聚焦层赭金框 + 四角短枷纹 +「请选择一个敌方目标」；
## - 技能栏条目按核心 check 显示 3 金/不可用原因/连续限制；
## - 连续定身 toast 3 秒冷却，失败不进表现队列、不锁输入；
## - 施放按公开事件入队（kind=immobilize / immobilize_end），reset 静默清空。

const TargetingFocus := preload("res://scripts/ui/targeting_focus_overlay.gd")
const SkillEntries := preload("res://scripts/main_skill_entries.gd")
const CombatVisuals := preload("res://scripts/main_combat_visuals.gd")
const MatchStateScript := preload("res://core/model/match_state.gd")
const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const ImmobilizeRulesScript := preload("res://core/rules/immobilize_rules.gd")

const DINGSHEN_ID := "monkey_enhance_dingshen"


class FakeConfig extends RefCounted:
	var ability: Dictionary = {}

	func get_ability(_id: String) -> Dictionary:
		return ability


class FakeBoard extends Control:
	var cells: Dictionary = {}
	var toasts: Array = []
	var casts: Array = []
	var ends: Array = []

	func unit_cell(unit_id: String) -> Vector2i:
		return cells.get(unit_id, Vector2i(-1, -1))

	func cell_global_center(cell: Vector2i) -> Vector2:
		return Vector2(float(cell.x) * 80.0 + 40.0, float(cell.y) * 80.0 + 40.0)

	func set_locked(_value: bool) -> void:
		pass

	func play_immobilize(caster_id: String, target_id: String, cell: Vector2i) -> float:
		casts.append([caster_id, target_id, cell])
		return 1.15

	func play_immobilize_end(unit_id: String, cell: Vector2i) -> float:
		ends.append([unit_id, cell])
		return 0.25

	func clear_transform_reverts() -> void:
		pass

	func clear_immobilize_state() -> void:
		pass

	func clear_attack_fx() -> void:
		pass

	func clear_unit_holds() -> void:
		pass

	func unit_view(_unit_id: String):
		return null


class FakeMain extends RefCounted:
	var state_stub = null
	var config_stub = null
	var _board = null
	var _online_turn_flow = null
	var _local_turn_flow = null
	var _rematch_in_progress := false
	var toasts: Array = []
	var syncs := 0
	var _last_attack_duration := 0.0

	func get_node_or_null(path: String):
		return config_stub if path == "/root/ConfigDB" else null

	func _current_match_state():
		return state_stub

	func _piece_display_name(_piece: Dictionary, fallback_id: String) -> String:
		return fallback_id

	func _show_toast(text: String) -> void:
		toasts.append(text)

	func _show_toast_at(text: String, _pos: Vector2) -> void:
		toasts.append(text)

	func _cancel_result_wait() -> void:
		pass

	func _sync_all() -> void:
		syncs += 1

	func get_global_transform() -> Transform2D:
		return Transform2D.IDENTITY

	func create_tween() -> Tween:
		return Tween.new()

	func set_board(value) -> void:
		_board = value

	func _current_hud():
		return null


func _dingshen_ability() -> Dictionary:
	return {
		"id": DINGSHEN_ID,
		"type": "enhancement",
		"name_key": "ability.monkey_enhance_dingshen.name",
		"description_key": "ability.monkey_enhance_dingshen.desc",
		"gold_cost": 3,
		"action_cost": "action",
		"target": {"selector": "enemy_board_any", "global": true, "include_hero": true},
		"effects": [{"type": "immobilize", "duration_turns": 1, "consecutive_turns": 1}],
	}


func _hero_def() -> Dictionary:
	return {
		"is_hero": true, "rarity": 0, "attack_pattern": "any", "move_pattern": "any",
		"stats": {"hp": 30, "atk": 1, "mov": 1, "rng": 1},
	}


func _monkey_def() -> Dictionary:
	return {
		"id": "monkey_king", "is_hero": false, "rarity": 1, "cost": 3,
		"attack_pattern": "forward_arc", "move_pattern": "airwalk",
		"abilities": ["basic_attack"], "traits": [],
		"stats": {"hp": 3, "atk": 3, "mov": 2, "rng": 1},
	}


func _blade_def() -> Dictionary:
	return {
		"id": "ink_blade", "is_hero": false, "rarity": 1, "cost": 3,
		"attack_pattern": "any", "move_pattern": "orthogonal",
		"abilities": ["basic_attack"], "traits": [],
		"stats": {"hp": 10, "atk": 4, "mov": 2, "rng": 1},
	}


func _state():
	var state = MatchStateScript.new()
	state.setup(
		{
			"first_side": "player", "max_rounds": 30,
			"heroes": {"player": "h_p", "enemy": "h_e"},
			"star_scaling": {"hp": [1.0, 2.0, 4.0], "atk": [1.0, 2.0, 4.0]},
		},
		{"h_p": _hero_def(), "h_e": _hero_def()},
		{
			"cols": 8, "rows": 8,
			"deployment": {"player": {"rows": [6, 7]}, "enemy": {"rows": [0, 1]}},
			"hero_start": {"player": {"col": 0, "row": 7}, "enemy": {"col": 7, "row": 0}},
		}
	)
	MatchFlowScript.start_match(state)
	return state


func _add(state, side: String, unit_id: String, def: Dictionary, pos: Vector2i):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, str(def.get("id", "x")), def, side, pos, 1)
	unit.entry_seq = state.next_entry_seq()
	state.get_player(side).add_unit(unit)
	state.board.place(unit_id, pos)
	return unit


func test_immobilize_focus_kind_and_prompt() -> void:
	var overlay := TargetingFocus.new()
	overlay.setup(SystemFont.new())
	var board := Control.new()
	overlay.begin(
		TargetingFocus.PROMPT_IMMOBILIZE_TEXT, board, [Vector2i(2, 2)], "immobilize"
	)
	assert_true(overlay.is_active(), "focus active")
	assert_eq(overlay.highlight_kind(), "immobilize", "immobilize highlight kind")
	assert_eq(overlay._border, TargetingFocus.IMMOBILIZE_BORDER, "ochre gold border")
	assert_ne(overlay._border, TargetingFocus.SKILL_BORDER, "distinct from red")
	assert_ne(overlay._border, TargetingFocus.ALLY_BORDER, "distinct from ally gold")
	assert_eq(overlay._prompt.text, "请选择一个敌方目标", "enemy target prompt")
	overlay.end()
	overlay.free()
	board.free()


func test_skill_entry_shows_cost_and_blocked_details() -> void:
	var state = _state()
	var caster = _add(state, "player", "caster", _monkey_def(), Vector2i(2, 5))
	var target = _add(state, "enemy", "target", _blade_def(), Vector2i(4, 2))
	caster.set_enhancements([DINGSHEN_ID])
	var config := FakeConfig.new()
	config.ability = _dingshen_ability()
	var main := FakeMain.new()
	main.state_stub = state
	main.config_stub = config
	var entries := SkillEntries.new()
	entries.setup(main)
	state.get_player("player").gold = 0
	var entry: Dictionary = entries.piece_skill_entries(caster)[0]
	assert_eq(int(entry.get("cost", -1)), 3, "dingshen costs 3 gold")
	assert_eq(str(entry.get("kind", "")), "immobilize", "dingshen kind")
	assert_eq(str(entry.get("detail", "")), "金币不足", "poor caster detail")
	assert_false(bool(entry.get("available", true)), "disabled when poor")

	state.get_player("player").gold = 100
	entry = entries.piece_skill_entries(caster)[0]
	assert_eq(str(entry.get("detail", "")), "", "available detail when legal")
	assert_true(bool(entry.get("available", false)), "available when legal")
	assert_false(str(entry.get("detail", "")).contains("未接入"), "never shows placeholder")

	var enemy_hero = state.get_hero("enemy")
	if enemy_hero != null:
		state.board.remove_at(enemy_hero.pos)
	state.get_player("player").own_turn_index = 2
	state.get_player("player").last_immobilized_unit_id = target.battle_unit_id
	state.get_player("player").last_immobilized_turn_index = 1
	entry = entries.piece_skill_entries(caster)[0]
	assert_eq(
		str(entry.get("detail", "")), "不能连续定身同一目标",
		"only consecutive target hint"
	)
	assert_true(bool(entry.get("available", false)), "still enters targeting for toast feedback")


func test_consecutive_span_is_data_driven_and_one_matches_legacy() -> void:
	# reviewer 收尾：UI 连续判定改读 effect.consecutive_turns（缺省 1）。
	# 值=1 时必须与旧公式 last_index == cur - 1 完全等价；跨度>1 时按数据放宽。
	var state = _state()
	var caster = _add(state, "player", "caster", _monkey_def(), Vector2i(2, 5))
	var target = _add(state, "enemy", "target", _blade_def(), Vector2i(4, 2))
	caster.set_enhancements([DINGSHEN_ID])
	var config := FakeConfig.new()
	var main := FakeMain.new()
	main.state_stub = state
	main.config_stub = config
	var entries := SkillEntries.new()
	entries.setup(main)
	var enemy_hero = state.get_hero("enemy")
	if enemy_hero != null:
		state.board.remove_at(enemy_hero.pos)
	var player = state.get_player("player")
	player.gold = 100
	player.last_immobilized_unit_id = target.battle_unit_id

	# 缺省 / 显式 1：遍历多组 (cur, last)，逐项对照旧逻辑。
	for span_value in [null, 1]:
		var ability := _dingshen_ability()
		var effect: Dictionary = ability["effects"][0]
		if span_value == null:
			effect.erase("consecutive_turns")
		else:
			effect["consecutive_turns"] = span_value
		config.ability = ability
		for cur in range(1, 7):
			for last in range(0, 7):
				player.own_turn_index = cur
				player.last_immobilized_turn_index = last
				var legacy := last > 0 and last == cur - 1
				assert_eq(
					entries.immobilize_only_consecutive_target(state, caster, ability),
					legacy,
					"span=%s must match legacy (cur=%d last=%d)" % [
						str(span_value), cur, last
					]
				)

	# 跨度=2：相差 2 个己方回合的同一目标也应被判定为连续（证明读的是数据字段）。
	var ability_span2 := _dingshen_ability()
	ability_span2["effects"][0]["consecutive_turns"] = 2
	config.ability = ability_span2
	player.own_turn_index = 3
	player.last_immobilized_turn_index = 1
	assert_true(
		entries.immobilize_only_consecutive_target(state, caster, ability_span2),
		"span=2 flags the same target two own-turns later"
	)
	player.own_turn_index = 4
	player.last_immobilized_turn_index = 1
	assert_false(
		entries.immobilize_only_consecutive_target(state, caster, ability_span2),
		"span=2 stops flagging once outside the window"
	)


func test_consecutive_toast_has_cooldown_and_no_queue() -> void:
	var board := FakeBoard.new()
	board.cells["target"] = Vector2i(4, 2)
	var main := FakeMain.new()
	main.set_board(board)
	var visuals := CombatVisuals.new()
	visuals.setup(main)
	visuals._queue.setup(null, func(_duration: float, _cb: Callable) -> Variant: return null)
	visuals.on_immobilize_blocked("target")
	visuals.on_immobilize_blocked("target")
	assert_eq(main.toasts.size(), 1, "three-second cooldown suppresses duplicate toast")
	assert_eq(
		main.toasts[0], "不 能 连 续 定 身 同 一 目 标", "consecutive toast text"
	)
	assert_false(visuals.is_busy(), "failed cast does not lock input or enter queue")


func test_consecutive_turns_different_targets_both_play_cast_fx() -> void:
	# 回归：effect_id 是「每单位」自增序号（battle_unit._timed_effect_serial），
	# 连续两个己方回合定不同目标时两者都可能拿到 effect_id==1。
	# 旧逻辑只按 effect_id 去重 → 第二次 cast 被误判为重复事件，墨绳弧线丢失。
	# 正确行为：两次施放都要播放完整 cast FX；同一事件的重复投递仍只播一次。
	var board := FakeBoard.new()
	board.cells["target_a"] = Vector2i(4, 2)
	board.cells["target_b"] = Vector2i(5, 2)
	var main := FakeMain.new()
	main.set_board(board)
	var visuals := CombatVisuals.new()
	visuals.setup(main)
	# 立即完成的调度器：让入队的 play 回调同步执行，便于直接断言播放次数。
	visuals._queue.setup(null, func(_d: float, cb: Callable) -> Variant: cb.call(); return null)
	var cast_a := {
		"type": "immobilize_cast", "caster_id": "caster", "target_id": "target_a",
		"target_cell": Vector2i(4, 2), "effect_id": 1,
	}
	var cast_b := {
		"type": "immobilize_cast", "caster_id": "caster", "target_id": "target_b",
		"target_cell": Vector2i(5, 2), "effect_id": 1,
	}
	visuals.on_immobilize_cast(cast_a)
	visuals.on_immobilize_cast(cast_b)
	assert_eq(
		board.casts.size(), 2,
		"two casts on different targets both play full cast FX even when effect_id repeats"
	)
	assert_eq(board.casts[0][1], "target_a", "first cast FX targets A")
	assert_eq(board.casts[1][1], "target_b", "second cast FX targets B")

	# 同一事件重复投递（客机/房主两路同时到达）仍只播一次。
	visuals.reset()
	board.casts.clear()
	visuals.on_immobilize_cast(cast_a)
	visuals.on_immobilize_cast(cast_a.duplicate(true))
	assert_eq(board.casts.size(), 1, "duplicate delivery of the same event still plays once")
	visuals.reset()
	board.free()


func test_cast_and_end_events_use_presentation_queue() -> void:
	var board := FakeBoard.new()
	board.cells["target"] = Vector2i(4, 2)
	var main := FakeMain.new()
	main.set_board(board)
	var visuals := CombatVisuals.new()
	visuals.setup(main)
	visuals._queue.setup(null, func(_duration: float, _cb: Callable) -> Variant: return null)
	var event := {
		"type": "immobilize_cast",
		"caster_id": "caster",
		"target_id": "target",
		"target_cell": Vector2i(4, 2),
		"effect_id": 7,
	}
	visuals.on_immobilize_cast(event)
	visuals.on_immobilize_cast(event.duplicate(true))
	assert_true(visuals.is_busy(), "cast enters queue and locks input")
	assert_eq(board.casts.size(), 1, "duplicate effect id replayed once")
	visuals.reset()
	assert_false(visuals.is_busy(), "reset clears queue silently")
	assert_true(board.casts.is_empty() or board.casts.size() == 1, "no duplicate cast on reset")
	visuals.on_immobilize_state_ended("target", Vector2i(4, 2))
	assert_true(visuals.is_busy(), "expiry also uses the queue")
	visuals.reset()
	board.free()
