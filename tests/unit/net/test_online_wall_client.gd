extends "res://tests/test_case.gd"

## 客机「安检墙」公开状态/事件消费链路（format 31）+ 命令载荷/解析/房主转发：
## - 快照 apply 写入客机镜像 state.board 墙层 + state.wall_events / wall_seq（内部 Vector2i）；
## - 全量累积切片：追加只取新增、同 seq 不重播、重赛/旧 format 30 清残留；
## - request_use_ability 扩展 target_cell 载荷（安检 target 为空串）；request_attack_wall 新命令；
## - parse_ability / parse_attack_wall 形状收窄（旧 3 字段载荷兼容、非法 target_cell 丢弃命令）；
## - 房主命令转发透传 target_cell / attack_wall 给 director、越权与失败回权威快照（resync）。
## 客机只读公开状态 / 不本地判定 / 不预测 / 不回滚；无新 signal、无隐藏信息、无随机。

const SnapshotScript := preload("res://core/net/match_snapshot.gd")
const FormatScript := preload("res://core/net/match_snapshot_format.gd")
const MatchStateScript := preload("res://core/model/match_state.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const AnjianWallRulesScript := preload("res://core/rules/anjian_wall_rules.gd")
const ParsersScript := preload("res://scripts/match/online_command_parsers.gd")
const HostCommandsScript := preload("res://scripts/match/online_turn_host_commands.gd")
const RequestsScript := preload("res://scripts/match/online_turn_requests.gd")

const CASTER_ID := "p_bao"
const CASTER_CELL := Vector2i(3, 6)
const WALL_CENTER := Vector2i(3, 5)
const WALL_CELLS := [Vector2i(2, 5), Vector2i(3, 5), Vector2i(4, 5)]
const ENEMY_ID := "e_probe"
const ENEMY_CELL := Vector2i(3, 4)
const ABILITY_ID := "bao_an_anjian"


class FakeNet:
	var sent: Array = []

	func send_match_command(command: String, payload: Dictionary = {}) -> bool:
		sent.append({"command": command, "payload": payload.duplicate(true)})
		return true


class FakeHud:
	var enabled := true
	var status := ""

	func set_enabled(value: bool) -> void:
		enabled = value

	func set_status(text: String) -> void:
		status = text


## 联机请求层的最小 flow 替身：_get 把 COMMAND_* 映射成小写命令名。
class FakeFlow extends RefCounted:
	var _host := false
	var _pending := false
	var _local_side := "enemy"
	var director = null
	var hud = FakeHud.new()
	var _net = FakeNet.new()
	var broadcasts := 0

	func _get(property: StringName):
		var name := String(property)
		if name.begins_with("COMMAND_"):
			return name.substr(8).to_lower()
		return null

	func _can_request(_command: String, _arg := -1) -> bool:
		return true

	func _clear_selection() -> void:
		pass

	func _broadcast_snapshot() -> void:
		broadcasts += 1

	func _refresh() -> void:
		pass


class SpyDirector extends RefCounted:
	var state = null
	var ability_calls: Array = []
	var wall_calls: Array = []
	var attack_wall_result: Dictionary = {"ok": true, "error_code": ""}

	func use_ability(
		caster: String, ability: String, target: String, cell := Vector2i(-1, -1)
	) -> Dictionary:
		ability_calls.append({
			"caster": caster, "ability": ability, "target": target, "target_cell": cell,
		})
		return {"ok": true, "error_code": ""}

	func attack_wall(attacker: String, wall: String, cell := Vector2i(-1, -1)) -> Dictionary:
		wall_calls.append({"attacker": attacker, "wall": wall, "target_cell": cell})
		return attack_wall_result


class FakeHostFlow extends RefCounted:
	var _host := true
	var director = null
	var _net = RefCounted.new()
	var broadcasts := 0

	func _get(property: StringName):
		var name := String(property)
		if name.begins_with("COMMAND_"):
			return name.substr(8).to_lower()
		return null

	func _clear_selection() -> void:
		pass

	func _broadcast_snapshot() -> void:
		broadcasts += 1

	func _refresh() -> void:
		pass


func _hero_def() -> Dictionary:
	return {
		"is_hero": true,
		"rarity": 0,
		"stats": {"hp": 30, "atk": 1, "mov": 1, "rng": 1},
	}


func _state():
	var state = MatchStateScript.new()
	var ok: bool = state.setup(
		{
			"first_side": "player",
			"max_rounds": 5,
			"heroes": {"player": "h_p", "enemy": "h_e"},
		},
		{"h_p": _hero_def(), "h_e": _hero_def()},
		{
			"cols": 8,
			"rows": 8,
			"hero_start": {
				"player": {"col": 3, "row": 7},
				"enemy": {"col": 4, "row": 0},
			},
		}
	)
	assert_true(ok, "state setup")
	return state


func _anjian_ability() -> Dictionary:
	return {
		"id": ABILITY_ID,
		"type": "active",
		"gold_cost": 1,
		"action_cost": "action",
		"target": {
			"selector": "empty_cell", "pattern": "chebyshev", "range": 4, "exclude_self": true,
		},
		"effects": [{
			"type": "wall_placement",
			"wall_cells": 3,
			"hp_per_cell": 30,
			"wall_cells_by_star": {"2": 3, "3": 5},
			"hp_per_cell_by_star": {"2": 30, "3": 60},
			"max_active_per_caster": 1,
			"blocks_enemy_movement": true,
			"ally_pass_through": true,
		}],
	}


func _add_unit(state, unit_id: String, def_id: String, data: Dictionary, side: String, cell: Vector2i, star := 1) -> void:
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, def_id, data, side, cell, star)
	unit.entry_seq = state.next_entry_seq()
	unit.entered_board_this_turn = false
	unit.summoned_this_turn = false
	unit.has_acted_this_turn = false
	state.get_player(side).add_unit(unit)
	assert_true(state.board.place(unit_id, cell), "place %s" % unit_id)


## 真实核心链路：2★ 保安施放安检 → 1×3 墙（90 血）；换手敌方后 50 攻风怒探针两次普攻墙。
## 返回三份快照：after_cast / after_first_hit / after_destroy。
func _host_snapshots() -> Array:
	var state = _state()
	MatchFlowScript.start_match(state)
	state.get_player("player").gold = 10
	_add_unit(state, CASTER_ID, "bao_an", {
		"rarity": 2,
		"stats": {"hp": 12, "atk": 2, "mov": 1, "rng": 2},
		"abilities": ["basic_attack", ABILITY_ID],
	}, "player", CASTER_CELL, 2)
	_add_unit(state, ENEMY_ID, "ink_blade", {
		"rarity": 2,
		"stats": {"hp": 40, "atk": 50, "mov": 1, "rng": 1},
		"attack_pattern": "any",
		"traits": ["windfury"],
		"abilities": ["basic_attack"],
	}, "enemy", ENEMY_CELL)

	var cast: Dictionary = AnjianWallRulesScript.apply(
		state, CASTER_ID, _anjian_ability(), WALL_CENTER
	)
	assert_true(bool(cast.get("ok", false)), "host cast ok")
	assert_eq(str(cast.get("wall_id", "")), "wall_1", "wall id wall_1")
	assert_eq(int(cast.get("hp", 0)), 90, "1x3 wall hp 90")
	var after_cast := SnapshotScript.capture(state)
	assert_true(SnapshotScript.is_valid(after_cast), "after_cast snapshot valid")

	MatchFlowScript.end_turn(state, "player")
	assert_eq(str(state.active_side), "enemy", "enemy turn after end_turn")
	var hit1: Dictionary = AnjianWallRulesScript.attack_wall(
		state, ENEMY_ID, "wall_1", Vector2i(3, 5)
	)
	assert_true(bool(hit1.get("ok", false)), "first wall hit ok")
	assert_eq(int(hit1.get("hp", 0)), 40, "wall hp 90-50=40")
	assert_false(bool(hit1.get("destroyed", true)), "wall alive after first hit")
	var after_first_hit := SnapshotScript.capture(state)
	assert_true(SnapshotScript.is_valid(after_first_hit), "after_first_hit snapshot valid")

	var hit2: Dictionary = AnjianWallRulesScript.attack_wall(
		state, ENEMY_ID, "wall_1", Vector2i(3, 5)
	)
	assert_true(bool(hit2.get("ok", false)), "second wall hit (windfury) ok")
	assert_eq(int(hit2.get("hp", 0)), 0, "wall hp 0")
	assert_true(bool(hit2.get("destroyed", false)), "wall destroyed on second hit")
	var after_destroy := SnapshotScript.capture(state)
	assert_true(SnapshotScript.is_valid(after_destroy), "after_destroy snapshot valid")
	return [after_cast, after_first_hit, after_destroy]


const STAR3_WALL_CELLS := [
	Vector2i(1, 5), Vector2i(2, 5), Vector2i(3, 5), Vector2i(4, 5), Vector2i(5, 5),
]


## 真实核心链路（3★）：3★ 保安施放安检 → 连续 1×5 墙（每格 60，满 300）；
## 换手敌方后 160 攻风怒探针两次普攻墙格 (4,5)（160→140，随后 140→0 摧毁）。
## 返回三份快照：after_cast / after_first_hit / after_destroy。
func _star3_wall_snapshots() -> Array:
	var state = _state()
	MatchFlowScript.start_match(state)
	state.get_player("player").gold = 10
	_add_unit(state, CASTER_ID, "bao_an", {
		"rarity": 3,
		"stats": {"hp": 48, "atk": 8, "mov": 1, "rng": 2},
		"abilities": ["basic_attack", ABILITY_ID],
	}, "player", CASTER_CELL, 3)
	_add_unit(state, ENEMY_ID, "ink_blade", {
		"rarity": 2,
		"stats": {"hp": 40, "atk": 160, "mov": 1, "rng": 1},
		"attack_pattern": "any",
		"traits": ["windfury"],
		"abilities": ["basic_attack"],
	}, "enemy", ENEMY_CELL)

	var cast: Dictionary = AnjianWallRulesScript.apply(
		state, CASTER_ID, _anjian_ability(), WALL_CENTER
	)
	assert_true(bool(cast.get("ok", false)), "3★ host cast ok")
	assert_eq(cast.get("cells", []), STAR3_WALL_CELLS, "3★ wall 5 cells col order")
	assert_eq(int(cast.get("hp", 0)), 300, "3★ wall hp 300")
	var after_cast := SnapshotScript.capture(state)
	assert_true(SnapshotScript.is_valid(after_cast), "3★ after_cast snapshot valid")

	MatchFlowScript.end_turn(state, "player")
	assert_eq(str(state.active_side), "enemy", "3★ enemy turn after end_turn")
	var hit1: Dictionary = AnjianWallRulesScript.attack_wall(
		state, ENEMY_ID, "wall_1", Vector2i(4, 5)
	)
	assert_true(bool(hit1.get("ok", false)), "3★ first wall hit ok")
	assert_eq(int(hit1.get("hp", 0)), 140, "3★ wall hp 300-160=140")
	assert_false(bool(hit1.get("destroyed", true)), "3★ wall alive after first hit")
	var after_first_hit := SnapshotScript.capture(state)
	assert_true(SnapshotScript.is_valid(after_first_hit), "3★ after_first_hit snapshot valid")

	var hit2: Dictionary = AnjianWallRulesScript.attack_wall(
		state, ENEMY_ID, "wall_1", Vector2i(4, 5)
	)
	assert_true(bool(hit2.get("ok", false)), "3★ second wall hit ok")
	assert_eq(int(hit2.get("hp", 0)), 0, "3★ wall hp 0")
	assert_true(bool(hit2.get("destroyed", false)), "3★ wall destroyed on second hit")
	var after_destroy := SnapshotScript.capture(state)
	assert_true(SnapshotScript.is_valid(after_destroy), "3★ after_destroy snapshot valid")
	return [after_cast, after_first_hit, after_destroy]


## 3★ 1×5 / 每格 60（满 300）：format 仍 31；capture→validate→apply 客机镜像、
## 全量事件切片（damaged hp 140 → damaged hp 0 + destroyed）、同 seq 不重播。
func test_star3_wall_five_cells_capture_apply_and_slice_replay() -> void:
	var parts := _star3_wall_snapshots()
	var snapshot1: Dictionary = parts[0]
	var snapshot2: Dictionary = parts[1]
	var snapshot3: Dictionary = parts[2]
	var expected_public: Array = []
	for cell in STAR3_WALL_CELLS:
		expected_public.append({"col": cell.x, "row": cell.y})

	assert_eq(int(snapshot1.get("format", 0)), 35, "3★ snapshot format stays 33")
	assert_eq(int(snapshot1.get("wall_seq", 0)), 1, "3★ cast wall_seq 1")
	var walls: Array = snapshot1.get("walls", [])
	assert_eq(walls.size(), 1, "one 3★ public wall")
	var wall_public: Dictionary = walls[0]
	assert_eq(wall_public.size(), 6, "3★ wall still 6 public fields")
	assert_eq(wall_public.get("cells", []), expected_public, "3★ public 5 cells in order")
	assert_eq(int(wall_public.get("hp", 0)), 300, "3★ public hp 300")
	assert_eq(int(wall_public.get("max_hp", 0)), 300, "3★ public max_hp 300")
	var spawn_public: Dictionary = (snapshot1.get("wall_events", []) as Array)[0]
	assert_eq(spawn_public.size(), 7, "3★ spawn 7 public fields")
	assert_eq(spawn_public.get("cells", []), expected_public, "3★ spawn public 5 cells")
	assert_eq(int(spawn_public.get("hp", 0)), 300, "3★ spawn hp 300")
	assert_eq(int(spawn_public.get("max_hp", 0)), 300, "3★ spawn max_hp 300")

	# use_ability 载荷仍以中格 (3,5) 为 target_cell（5 格墙由房主 core 按 3★ 展开）。
	var parsed: Dictionary = ParsersScript.parse_ability({
		"caster": CASTER_ID, "ability": ABILITY_ID, "target": "",
		"target_cell": {"col": 3, "row": 5},
	})
	assert_eq(parsed.get("target_cell"), Vector2i(3, 5), "3★ center target_cell parsed")

	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot1, mirror), "apply 3★ cast snapshot")
	var wall_info: Dictionary = mirror.board.wall_info("wall_1")
	assert_eq(wall_info.get("cells", []), STAR3_WALL_CELLS, "mirror 3★ 5 cells Vector2i")
	assert_eq(int(wall_info.get("hp", 0)), 300, "mirror 3★ hp 300")
	assert_eq(int(wall_info.get("max_hp", 0)), 300, "mirror 3★ max_hp 300")
	for cell in STAR3_WALL_CELLS:
		assert_true(mirror.board.is_occupied(cell), "mirror 3★ occupies %s" % str(cell))
		assert_eq(str(mirror.board.unit_at(cell)), "", "3★ wall cell has no unit id")
	var seen := 0
	var new_events := _slice_since(mirror, seen)
	assert_eq(new_events.size(), 1, "3★ first slice 1 event")
	seen += new_events.size()
	assert_true(SnapshotScript.apply(snapshot1, mirror), "re-apply 3★ cast snapshot")
	assert_eq(_slice_since(mirror, seen).size(), 0, "3★ same seq no replay")

	assert_eq(int(snapshot2.get("wall_seq", 0)), 2, "3★ first hit seq 2")
	assert_true(SnapshotScript.apply(snapshot2, mirror), "apply 3★ first hit snapshot")
	new_events = _slice_since(mirror, seen)
	assert_eq(new_events.size(), 1, "3★ slice adds one damaged")
	seen += new_events.size()
	var damaged: Dictionary = new_events[0]
	assert_eq(str(damaged.get("type", "")), "damaged", "3★ damaged type")
	assert_eq(str(damaged.get("attacker_id", "")), ENEMY_ID, "3★ damaged attacker")
	assert_eq(damaged.get("target_cell"), Vector2i(4, 5), "3★ damaged target_cell kept")
	assert_eq(damaged.get("cells", []), STAR3_WALL_CELLS, "3★ damaged cells Vector2i")
	assert_eq(int(damaged.get("damage", 0)), 160, "3★ damaged damage 160")
	assert_eq(int(damaged.get("hp", 0)), 140, "3★ damaged hp 140")
	assert_eq(int(damaged.get("max_hp", 0)), 300, "3★ damaged max_hp 300")
	assert_eq(int(mirror.board.wall_info("wall_1").get("hp", 0)), 140, "mirror 3★ hp 140")

	assert_eq(int(snapshot3.get("wall_seq", 0)), 4, "3★ destroy seq 4")
	assert_true(SnapshotScript.apply(snapshot3, mirror), "apply 3★ destroy snapshot")
	new_events = _slice_since(mirror, seen)
	assert_eq(new_events.size(), 2, "3★ slice adds damaged + destroyed")
	seen += new_events.size()
	assert_eq(str((new_events[0] as Dictionary).get("type", "")), "damaged", "3★ lethal damaged")
	assert_eq(int((new_events[0] as Dictionary).get("damage", -1)), 140, "3★ lethal damage 140")
	assert_eq(int((new_events[0] as Dictionary).get("hp", -1)), 0, "3★ lethal hp 0")
	assert_eq(str((new_events[1] as Dictionary).get("type", "")), "destroyed", "3★ destroyed")
	assert_eq((new_events[1] as Dictionary).get("cells", []), STAR3_WALL_CELLS,
		"3★ destroyed cells 5")
	assert_true(mirror.board.wall_ids().is_empty(), "mirror 3★ wall removed after destroy")
	assert_true(SnapshotScript.apply(snapshot3, mirror), "re-apply 3★ destroy snapshot")
	assert_eq(_slice_since(mirror, seen).size(), 0, "3★ same seq still no replay")


## ---- format 31 快照消费 / 切片回放 ----

func test_apply_wall_state_events_and_slice_replay() -> void:
	var parts := _host_snapshots()
	var snapshot1: Dictionary = parts[0]
	var snapshot2: Dictionary = parts[1]
	var snapshot3: Dictionary = parts[2]
	var mirror = _state()

	# 1) 施放后：walls[] 1 面 1×3 墙、wall_seq=1、spawn 事件；apply 后镜像墙体/事件/seq 正确。
	assert_eq(int(snapshot1.get("format", 0)), 35, "snapshot format 33")
	assert_eq(int(snapshot1.get("wall_seq", 0)), 1, "cast snapshot wall_seq=1")
	assert_true(SnapshotScript.apply(snapshot1, mirror), "apply cast snapshot")
	assert_eq(mirror.wall_seq, 1, "mirror wall_seq 1")
	assert_eq(mirror.wall_events.size(), 1, "mirror events 1")
	var wall_info: Dictionary = mirror.board.wall_info("wall_1")
	assert_true(not wall_info.is_empty(), "mirror wall restored")
	assert_eq(str(wall_info.get("owner_id", "")), CASTER_ID, "mirror wall owner public")
	assert_eq(str(wall_info.get("owner_side", "")), "player", "mirror wall side")
	assert_eq(wall_info.get("cells", []), WALL_CELLS, "mirror wall cells Vector2i")
	assert_eq(int(wall_info.get("hp", 0)), 90, "mirror wall hp 90")
	assert_eq(int(wall_info.get("max_hp", 0)), 90, "mirror wall max_hp 90")
	assert_eq(int(mirror.next_wall_serial), 2, "mirror serial 2")
	var spawn: Dictionary = mirror.wall_events[0]
	assert_eq(str(spawn.get("type", "")), "spawn", "mirror spawn event")
	assert_eq(spawn.get("cells", []), WALL_CELLS, "mirror spawn cells Vector2i")
	for cell in WALL_CELLS:
		assert_true(mirror.board.is_occupied(cell), "mirror wall occupies cell")
		assert_eq(str(mirror.board.unit_at(cell)), "", "wall cell has no unit id")

	# 切片：首帧只消费 [0:1]；同 seq 重投不重播。
	var seen := 0
	var new_events := _slice_since(mirror, seen)
	assert_eq(new_events.size(), 1, "first slice has 1 event")
	seen += new_events.size()
	assert_true(SnapshotScript.apply(snapshot1, mirror), "re-apply same snapshot")
	assert_eq(_slice_since(mirror, seen).size(), 0, "same seq does not replay")

	# 2) 第一次打墙：全量累积追加 damaged（hp 40），只取新增 [1:2]。
	assert_eq(int(snapshot2.get("wall_seq", 0)), 2, "first hit seq=2")
	assert_true(SnapshotScript.apply(snapshot2, mirror), "apply first hit snapshot")
	new_events = _slice_since(mirror, seen)
	assert_eq(new_events.size(), 1, "slice adds exactly one damaged event")
	seen += new_events.size()
	var damaged: Dictionary = new_events[0]
	assert_eq(str(damaged.get("type", "")), "damaged", "new event is damaged")
	assert_eq(str(damaged.get("attacker_id", "")), ENEMY_ID, "damaged attacker public")
	assert_eq(damaged.get("target_cell"), Vector2i(3, 5), "damaged target_cell Vector2i")
	assert_eq(int(damaged.get("damage", 0)), 50, "damaged damage 50")
	assert_eq(int(damaged.get("hp", 0)), 40, "damaged hp 40")
	assert_eq(int(damaged.get("max_hp", 0)), 90, "damaged max_hp 90")
	assert_false(bool(damaged.get("ranged", true)), "damaged ranged false")
	assert_eq(int(mirror.board.wall_info("wall_1").get("hp", 0)), 40, "mirror wall hp 40")
	assert_eq(int(mirror.wall_seq), 2, "mirror seq 2")
	assert_eq(mirror.wall_events.size(), 2, "mirror keeps full accumulated events")

	# 3) 第二次打墙摧毁：同批追加 damaged(hp 0) + destroyed；只取新增 [2:4]。
	assert_eq(int(snapshot3.get("wall_seq", 0)), 4, "destroy snapshot seq=4")
	assert_true(SnapshotScript.apply(snapshot3, mirror), "apply destroy snapshot")
	new_events = _slice_since(mirror, seen)
	assert_eq(new_events.size(), 2, "slice adds damaged + destroyed")
	seen += new_events.size()
	assert_eq(str((new_events[0] as Dictionary).get("type", "")), "damaged", "destructive hit event")
	assert_eq(int((new_events[0] as Dictionary).get("hp", -1)), 0, "destructive hit hp 0")
	assert_eq(str((new_events[1] as Dictionary).get("type", "")), "destroyed", "destroyed event")
	assert_eq((new_events[1] as Dictionary).get("cells", []), WALL_CELLS,
		"destroyed cells Vector2i")
	assert_true(mirror.board.wall_ids().is_empty(), "mirror wall removed after destroy")
	assert_eq(mirror.wall_events.size(), 4, "mirror keeps 4 accumulated events")
	assert_eq(int(mirror.wall_seq), 4, "mirror seq 4")
	# 同一 seq 再投 → 不重播。
	assert_true(SnapshotScript.apply(snapshot3, mirror), "re-apply destroy snapshot")
	assert_eq(_slice_since(mirror, seen).size(), 0, "same seq still no replay")


func test_legacy_format30_and_rematch_clear_wall_residue() -> void:
	var parts := _host_snapshots()
	var snapshot1: Dictionary = parts[0]
	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot1, mirror), "seed mirror with wall")
	assert_eq(mirror.wall_seq, 1, "seeded seq")
	assert_eq(int(mirror.next_wall_serial), 2, "seeded serial")

	# 旧 format 31 快照（无 format 32 新事件字段）→ 清残留、无新事件。
	var legacy := snapshot1.duplicate(true)
	legacy["format"] = 34
	legacy.erase("walls")
	legacy.erase("wall_seq")
	legacy.erase("wall_events")
	assert_true(SnapshotScript.is_valid(legacy), "format 31 snapshot valid")
	assert_true(SnapshotScript.apply(legacy, mirror), "format 31 snapshot applies")
	assert_true(mirror.board.wall_ids().is_empty(), "legacy snapshot clears mirror walls")
	assert_eq(mirror.wall_seq, 0, "legacy snapshot clears wall_seq")
	assert_eq(mirror.wall_events.size(), 0, "legacy snapshot clears wall_events")
	assert_eq(int(mirror.next_wall_serial), 1, "legacy snapshot resets serial")
	assert_eq(_slice_since(mirror, 0).size(), 0, "legacy snapshot produces no replay")

	# 重赛首帧：房主把 walls/seq/events 清零，镜像清残留且不重播。
	assert_true(SnapshotScript.apply(snapshot1, mirror), "seed mirror before rematch")
	assert_true(not mirror.board.wall_ids().is_empty(), "mirror wall present before rematch")
	var rematch := snapshot1.duplicate(true)
	rematch["walls"] = []
	rematch["wall_seq"] = 0
	rematch["wall_events"] = []
	assert_true(SnapshotScript.apply(rematch, mirror), "apply rematch snapshot")
	assert_true(mirror.board.wall_ids().is_empty(), "rematch clears mirror walls")
	assert_eq(mirror.wall_seq, 0, "rematch clears wall_seq")
	assert_eq(mirror.wall_events.size(), 0, "rematch clears wall_events")
	assert_eq(_slice_since(mirror, 0).size(), 0, "rematch snapshot produces no replay")


func test_client_mirror_never_resolves_wall_locally() -> void:
	var parts := _host_snapshots()
	var snapshot1: Dictionary = parts[0]
	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot1, mirror), "apply wall snapshot")
	# 镜像墙血/事件只来自公开快照，不在客机本地计算。
	assert_eq(int(mirror.board.wall_info("wall_1").get("hp", 0)), 90, "hp from snapshot")
	assert_eq(mirror.wall_seq, 1, "seq from snapshot")
	# 按客机视角裁剪的联机快照仍带同一份公开 walls/事件，池余量仍私有。
	var fresh = _state()
	MatchFlowScript.start_match(fresh)
	var online := SnapshotScript.capture(fresh, "enemy")
	assert_true(online.has("walls") and online.has("wall_seq") and online.has("wall_events"),
		"online snapshot carries wall fields")
	assert_false(online.has("shop_pool_remaining"), "online snapshot hides pool counts")


## 切片工具（与 coder-ui 状态驱动回放同口径）：只取 [seen:wall_events.size()]。
func _slice_since(state, seen: int) -> Array:
	var all: Array = state.wall_events
	var out: Array = []
	if int(state.wall_seq) != all.size():
		return out
	for i in range(seen, all.size()):
		if typeof(all[i]) == TYPE_DICTIONARY:
			out.append((all[i] as Dictionary).duplicate(true))
	return out


## ---- 解析器：parse_ability / parse_attack_wall ----

func test_parse_ability_with_and_without_target_cell() -> void:
	var parsed: Dictionary = ParsersScript.parse_ability({
		"caster": CASTER_ID, "ability": ABILITY_ID, "target": "",
		"target_cell": {"col": 3, "row": 5},
	})
	assert_false(parsed.is_empty(), "anjian ability payload parsed")
	assert_eq(str(parsed.get("caster", "")), CASTER_ID, "caster parsed")
	assert_eq(str(parsed.get("ability", "")), ABILITY_ID, "ability parsed")
	assert_eq(str(parsed.get("target", "x")), "", "empty target allowed")
	assert_eq(parsed.get("target_cell"), Vector2i(3, 5), "target_cell parsed to Vector2i")

	# 旧 3 字段载荷（英雄技能）仍可解析：target 保留、target_cell 回退哨兵。
	var legacy: Dictionary = ParsersScript.parse_ability({
		"caster": "p_hero", "ability": "ink_slash", "target": "e_x",
	})
	assert_false(legacy.is_empty(), "legacy 3-field ability payload parsed")
	assert_eq(str(legacy.get("target", "")), "e_x", "legacy target kept")
	assert_eq(legacy.get("target_cell"), Vector2i(-1, -1), "missing target_cell -> sentinel")

	# 缺省 target 也允许（兼容旧客户端 / 选格技能）。
	var no_target: Dictionary = ParsersScript.parse_ability({
		"caster": CASTER_ID, "ability": ABILITY_ID,
	})
	assert_false(no_target.is_empty(), "missing target allowed")
	assert_eq(str(no_target.get("target", "x")), "", "missing target defaults empty")
	assert_eq(no_target.get("target_cell"), Vector2i(-1, -1), "missing cell sentinel")

	# 非法 target_cell 形状 / 缺 caster/ability / 自指目标 → 丢弃整条命令。
	assert_true(ParsersScript.parse_ability({
		"caster": CASTER_ID, "ability": ABILITY_ID, "target": "",
		"target_cell": {"col": "x", "row": 5},
	}).is_empty(), "malformed target_cell rejected")
	assert_true(ParsersScript.parse_ability({
		"caster": CASTER_ID, "ability": ABILITY_ID, "target_cell": {"col": 3},
	}).is_empty(), "missing row rejected")
	assert_true(ParsersScript.parse_ability({
		"caster": CASTER_ID, "ability": ABILITY_ID, "target_cell": "3,5",
	}).is_empty(), "non-dict target_cell rejected")
	assert_true(ParsersScript.parse_ability({
		"caster": "", "ability": ABILITY_ID, "target": "",
	}).is_empty(), "empty caster rejected")
	assert_true(ParsersScript.parse_ability({
		"caster": CASTER_ID, "ability": "", "target": "",
	}).is_empty(), "empty ability rejected")
	# format 35 起解析层允许 target == caster（奶茶妹「续杯」可治疗自己）；非法技能目标由
	# 房主核心权威拒绝并 resync，解析层只保留 caster / ability 非空与 target_cell 形状校验。
	var self_target: Dictionary = ParsersScript.parse_ability({
		"caster": CASTER_ID, "ability": ABILITY_ID, "target": CASTER_ID,
	})
	assert_false(self_target.is_empty(), "self target allowed (host core validates)")
	assert_eq(str(self_target.get("target", "")), CASTER_ID, "self target kept verbatim")


func test_parse_attack_wall_shape_and_fallback() -> void:
	var parsed: Dictionary = ParsersScript.parse_attack_wall({
		"attacker": ENEMY_ID, "wall": "wall_1",
		"target_cell": {"col": 3, "row": 5},
	})
	assert_false(parsed.is_empty(), "attack_wall payload parsed")
	assert_eq(str(parsed.get("attacker", "")), ENEMY_ID, "attacker parsed")
	assert_eq(str(parsed.get("wall", "")), "wall_1", "wall parsed")
	assert_eq(parsed.get("target_cell"), Vector2i(3, 5), "target_cell Vector2i")

	var legacy: Dictionary = ParsersScript.parse_attack_wall({
		"attacker": ENEMY_ID, "wall": "wall_1",
	})
	assert_false(legacy.is_empty(), "missing target_cell allowed")
	assert_eq(legacy.get("target_cell"), Vector2i(-1, -1), "missing cell -> sentinel")

	var forged: Dictionary = ParsersScript.parse_attack_wall({
		"attacker": ENEMY_ID, "wall": "wall_1",
		"target_cell": {"col": 3, "row": 5}, "gold": 9999, "damage": 999,
	})
	assert_eq(forged.keys().size(), 3, "extra forged fields are dropped")
	assert_false(forged.has("gold"), "forged gold dropped")
	assert_false(forged.has("damage"), "forged damage dropped")

	assert_true(ParsersScript.parse_attack_wall({
		"attacker": "", "wall": "wall_1",
	}).is_empty(), "empty attacker rejected")
	assert_true(ParsersScript.parse_attack_wall({
		"attacker": ENEMY_ID, "wall": "",
	}).is_empty(), "empty wall rejected")
	assert_true(ParsersScript.parse_attack_wall({
		"attacker": ENEMY_ID, "wall": "wall_1", "target_cell": {"col": "x", "row": 5},
	}).is_empty(), "malformed target_cell rejected")
	assert_true(ParsersScript.parse_attack_wall({
		"attacker": ENEMY_ID, "wall": "wall_1", "target_cell": 3,
	}).is_empty(), "non-dict target_cell rejected")


## ---- 请求层：request_use_ability / request_attack_wall ----

func test_client_requests_build_expected_payloads() -> void:
	var flow := FakeFlow.new()
	var requests = RequestsScript.new()
	requests.setup(flow)

	assert_true(requests.request_use_ability(CASTER_ID, ABILITY_ID, "", Vector2i(3, 5)),
		"client use_ability request ok")
	assert_eq(flow._net.sent.size(), 1, "one command sent")
	var first: Dictionary = flow._net.sent[0]
	assert_eq(str(first.get("command", "")), "use_ability", "command name")
	var payload: Dictionary = first.get("payload", {})
	assert_eq(str(payload.get("caster", "")), CASTER_ID, "caster in payload")
	assert_eq(str(payload.get("ability", "")), ABILITY_ID, "ability in payload")
	assert_eq(str(payload.get("target", "x")), "", "empty target still sent")
	assert_eq(payload.get("target_cell", {}), {"col": 3, "row": 5}, "target_cell encoded")

	# 旧英雄技能（无格）→ 省略 target_cell 字段，target 仍为字符串。
	flow._pending = false
	assert_true(requests.request_use_ability("p_hero", "ink_slash", "e_x"),
		"legacy hero ability request ok")
	var second: Dictionary = flow._net.sent[1]
	var hero_payload: Dictionary = second.get("payload", {})
	assert_eq(str(hero_payload.get("target", "")), "e_x", "hero target sent")
	assert_false(hero_payload.has("target_cell"), "no target_cell for legacy request")

	flow._pending = false
	assert_true(requests.request_attack_wall(ENEMY_ID, "wall_1", Vector2i(3, 5)),
		"client attack_wall request ok")
	var third: Dictionary = flow._net.sent[2]
	assert_eq(str(third.get("command", "")), "attack_wall", "attack_wall command name")
	var wall_payload: Dictionary = third.get("payload", {})
	assert_eq(str(wall_payload.get("attacker", "")), ENEMY_ID, "attacker in payload")
	assert_eq(str(wall_payload.get("wall", "")), "wall_1", "wall in payload")
	assert_eq(wall_payload.get("target_cell", {}), {"col": 3, "row": 5},
		"attack_wall target_cell encoded")

	flow._pending = false
	assert_true(requests.request_attack_wall(ENEMY_ID, "wall_1"),
		"attack_wall sentinel request ok")
	var fourth: Dictionary = flow._net.sent[3]
	assert_eq((fourth.get("payload", {}) as Dictionary).get("target_cell", {}),
		{"col": -1, "row": -1}, "sentinel encoded for core fallback")

	assert_false(requests.request_use_ability("", ABILITY_ID, "", Vector2i(3, 5)),
		"empty caster request rejected")
	assert_false(requests.request_attack_wall("", "wall_1", Vector2i(3, 5)),
		"empty attacker request rejected")
	assert_false(requests.request_attack_wall(ENEMY_ID, "", Vector2i(3, 5)),
		"empty wall request rejected")


func test_host_requests_forward_target_cell_and_attack_wall() -> void:
	var flow := FakeFlow.new()
	flow._host = true
	flow._local_side = "player"
	var spy := SpyDirector.new()
	flow.director = spy
	var requests = RequestsScript.new()
	requests.setup(flow)

	assert_true(requests.request_use_ability(CASTER_ID, ABILITY_ID, "", Vector2i(3, 5)),
		"host use_ability ok")
	assert_eq(spy.ability_calls.size(), 1, "director.use_ability called once")
	var call: Dictionary = spy.ability_calls[0]
	assert_eq(str(call.get("target", "x")), "", "empty target forwarded")
	assert_eq(call.get("target_cell"), Vector2i(3, 5), "target_cell forwarded to director")
	assert_eq(flow.broadcasts, 1, "host broadcasts snapshot after success")
	assert_true(flow._net.sent.is_empty(), "host executes directly without sending command")

	assert_true(requests.request_attack_wall(ENEMY_ID, "wall_1", Vector2i(4, 5)),
		"host attack_wall ok")
	assert_eq(spy.wall_calls.size(), 1, "director.attack_wall called once")
	var wall_call: Dictionary = spy.wall_calls[0]
	assert_eq(str(wall_call.get("attacker", "")), ENEMY_ID, "attacker forwarded")
	assert_eq(str(wall_call.get("wall", "")), "wall_1", "wall id forwarded")
	assert_eq(wall_call.get("target_cell"), Vector2i(4, 5), "wall target_cell forwarded")
	assert_eq(flow.broadcasts, 2, "host broadcasts snapshot after wall attack")

	spy.attack_wall_result = {"ok": false, "error_code": "ERR_OUT_OF_RANGE"}
	assert_false(requests.request_attack_wall(ENEMY_ID, "wall_1", Vector2i(7, 0)),
		"failed wall attack returns false")
	assert_eq(flow.broadcasts, 2, "failed wall attack does not broadcast")


## ---- 房主命令分发：use_ability 带格 / attack_wall / 越权与失败 resync ----

func test_host_command_use_ability_forwards_cell_and_resyncs_on_failure() -> void:
	var host = _state()
	MatchFlowScript.start_match(host)
	var spy := SpyDirector.new()
	spy.state = host
	var flow := FakeHostFlow.new()
	flow.director = spy
	var cmd = HostCommandsScript.new()
	cmd.setup(flow)

	# 越权：enemy 不是当前行动方 → 拒绝、resync、不调用 director。
	cmd.on_command_received("enemy", "use_ability", {
		"caster": CASTER_ID, "ability": ABILITY_ID, "target": "",
		"target_cell": {"col": 3, "row": 5},
	})
	assert_eq(spy.ability_calls.size(), 0, "non-active side use_ability rejected")
	assert_gt(flow.broadcasts, 0, "rejection resyncs snapshot")

	# 合法：当前方 player → target_cell 透传；空 target 允许；伪造额外字段不进入执行。
	var base := flow.broadcasts
	cmd.on_command_received("player", "use_ability", {
		"caster": CASTER_ID, "ability": ABILITY_ID, "target": "",
		"target_cell": {"col": 3, "row": 5}, "gold": 9999, "wall_seq": 99,
	})
	assert_eq(spy.ability_calls.size(), 1, "valid side use_ability forwarded")
	var call: Dictionary = spy.ability_calls[0]
	assert_eq(str(call.get("target", "x")), "", "empty target forwarded")
	assert_eq(call.get("target_cell"), Vector2i(3, 5), "target_cell forwarded")
	assert_eq(flow.broadcasts, base + 1, "success broadcasts snapshot")

	# 旧载荷（无 target_cell）→ 哨兵透传。
	cmd.on_command_received("player", "use_ability", {
		"caster": "p_hero", "ability": "ink_slash", "target": "e_x",
	})
	assert_eq(spy.ability_calls.size(), 2, "legacy hero ability forwarded")
	assert_eq((spy.ability_calls[1] as Dictionary).get("target_cell"), Vector2i(-1, -1),
		"missing target_cell -> sentinel")

	# 非法 target_cell 形状 → parse 返回空 → resync、不调用 director。
	var before := flow.broadcasts
	cmd.on_command_received("player", "use_ability", {
		"caster": CASTER_ID, "ability": ABILITY_ID, "target": "",
		"target_cell": {"col": "x", "row": 5},
	})
	assert_eq(spy.ability_calls.size(), 2, "malformed target_cell not forwarded")
	assert_gt(flow.broadcasts, before, "parse failure resyncs snapshot")


func test_host_command_attack_wall_forwards_and_rejects_forged() -> void:
	var host = _state()
	MatchFlowScript.start_match(host)
	var spy := SpyDirector.new()
	spy.state = host
	var flow := FakeHostFlow.new()
	flow.director = spy
	var cmd = HostCommandsScript.new()
	cmd.setup(flow)

	# 越权：enemy 非当前行动方 → 拒绝 + resync。
	cmd.on_command_received("enemy", "attack_wall", {
		"attacker": ENEMY_ID, "wall": "wall_1",
		"target_cell": {"col": 3, "row": 5},
	})
	assert_eq(spy.wall_calls.size(), 0, "non-active side attack_wall rejected")
	assert_gt(flow.broadcasts, 0, "rejection resyncs snapshot")

	# 合法：player → 透传 attacker/wall/target_cell；伪造字段被丢弃。
	var base := flow.broadcasts
	cmd.on_command_received("player", "attack_wall", {
		"attacker": ENEMY_ID, "wall": "wall_1",
		"target_cell": {"col": 4, "row": 5}, "damage": 999, "hp": 0,
	})
	assert_eq(spy.wall_calls.size(), 1, "valid side attack_wall forwarded")
	var call: Dictionary = spy.wall_calls[0]
	assert_eq(str(call.get("attacker", "")), ENEMY_ID, "attacker forwarded")
	assert_eq(str(call.get("wall", "")), "wall_1", "wall forwarded")
	assert_eq(call.get("target_cell"), Vector2i(4, 5), "target_cell forwarded")
	assert_eq(flow.broadcasts, base + 1, "success broadcasts snapshot")

	# 缺省 target_cell（哨兵）交 core 回退中间格。
	cmd.on_command_received("player", "attack_wall", {
		"attacker": ENEMY_ID, "wall": "wall_1",
	})
	assert_eq(spy.wall_calls.size(), 2, "missing target_cell forwarded")
	assert_eq((spy.wall_calls[1] as Dictionary).get("target_cell"), Vector2i(-1, -1),
		"missing target_cell -> sentinel")

	# 非法形状 / 缺字段 → resync、不调用 director。
	var before := flow.broadcasts
	cmd.on_command_received("player", "attack_wall", {
		"attacker": ENEMY_ID, "wall": "wall_1", "target_cell": {"col": "x", "row": 5},
	})
	cmd.on_command_received("player", "attack_wall", {"attacker": ENEMY_ID})
	assert_eq(spy.wall_calls.size(), 2, "malformed attack_wall not forwarded")
	assert_eq(flow.broadcasts, before + 2, "both malformed commands resync")

	# director 合法失败（射程外 / 己方墙等）→ resync，不广播成功快照。
	spy.attack_wall_result = {"ok": false, "error_code": "ERR_FRIENDLY_WALL"}
	var before_fail := flow.broadcasts
	cmd.on_command_received("player", "attack_wall", {
		"attacker": ENEMY_ID, "wall": "wall_1",
		"target_cell": {"col": 3, "row": 5},
	})
	assert_eq(spy.wall_calls.size(), 3, "failed attack_wall still forwarded")
	assert_eq(flow.broadcasts, before_fail + 1, "core failure resyncs snapshot")


## S6：身外化身（公开 shenwai_caster_id）不能经命令通道攻击安检墙 / 施放技能（含安检）；
## 房主在调用 director 前按 is_clone 显式拒绝 + resync，状态（walls / seq / events）不变；
## 非分身单位照常转发（不回归）。
func test_host_rejects_clone_attack_wall_and_use_ability() -> void:
	var host = _state()
	MatchFlowScript.start_match(host)
	assert_true(host.board.place_wall(
		"wall_1", "enemy_owner", "enemy", [Vector2i(2, 3), Vector2i(3, 3)], 60, 60
	), "seed wall for clone guard")
	host.wall_events = [{
		"type": "spawn", "wall_id": "wall_1", "owner_id": "enemy_owner",
		"owner_side": "enemy", "cells": [Vector2i(2, 3), Vector2i(3, 3)],
		"hp": 60, "max_hp": 60,
	}]
	host.wall_seq = 1
	_add_unit(host, "p_clone", "monkey_king_clone", {
		"stats": {"hp": 5, "atk": 2, "mov": 1, "rng": 1},
		"rarity": 1,
		"abilities": ["basic_attack", ABILITY_ID],
	}, "player", Vector2i(0, 1))
	var clone = host.find_unit("p_clone")
	clone.shenwai_caster_id = "p_caster_1"
	_add_unit(host, "p_normal", "bao_an", {
		"stats": {"hp": 12, "atk": 2, "mov": 1, "rng": 2},
		"rarity": 2,
		"abilities": ["basic_attack", ABILITY_ID],
	}, "player", Vector2i(1, 1), 2)
	var spy := SpyDirector.new()
	spy.state = host
	var flow := FakeHostFlow.new()
	flow.director = spy
	var cmd = HostCommandsScript.new()
	cmd.setup(flow)

	# 分身伪造 attack_wall → 房主层拒绝 + resync，不调用 director，墙/事件不变。
	var base := flow.broadcasts
	cmd.on_command_received("player", "attack_wall", {
		"attacker": "p_clone", "wall": "wall_1",
		"target_cell": {"col": 2, "row": 3},
	})
	assert_eq(spy.wall_calls.size(), 0, "clone attack_wall rejected at host command layer")
	assert_eq(flow.broadcasts, base + 1, "clone attack_wall rejection resyncs snapshot")
	assert_eq(host.wall_seq, 1, "clone attack_wall does not change wall_seq")
	assert_eq(host.wall_events.size(), 1, "clone attack_wall does not change wall_events")
	assert_eq(int(host.board.wall_info("wall_1").get("hp", 0)), 60, "wall hp unchanged")

	# 分身伪造 use_ability（安检）→ 房主层拒绝 + resync，不调用 director。
	base = flow.broadcasts
	cmd.on_command_received("player", "use_ability", {
		"caster": "p_clone", "ability": ABILITY_ID, "target": "",
		"target_cell": {"col": 2, "row": 2},
	})
	assert_eq(spy.ability_calls.size(), 0, "clone use_ability rejected at host command layer")
	assert_eq(flow.broadcasts, base + 1, "clone use_ability rejection resyncs snapshot")
	assert_eq(host.wall_seq, 1, "clone use_ability does not change wall_seq")
	assert_eq(host.wall_events.size(), 1, "clone use_ability does not change wall_events")
	assert_eq(host.board.wall_ids(), ["wall_1"], "clone use_ability does not add wall")

	# 非分身普通单位：attack_wall / use_ability 照常转发（不回归）。
	base = flow.broadcasts
	cmd.on_command_received("player", "attack_wall", {
		"attacker": "p_normal", "wall": "wall_1",
		"target_cell": {"col": 3, "row": 3},
	})
	assert_eq(spy.wall_calls.size(), 1, "non-clone attack_wall still forwarded")
	assert_eq(str((spy.wall_calls[0] as Dictionary).get("attacker", "")), "p_normal",
		"non-clone attacker forwarded")
	assert_eq(flow.broadcasts, base + 1, "non-clone attack_wall success broadcasts")
	cmd.on_command_received("player", "use_ability", {
		"caster": "p_normal", "ability": ABILITY_ID, "target": "",
		"target_cell": {"col": 2, "row": 2},
	})
	assert_eq(spy.ability_calls.size(), 1, "non-clone use_ability still forwarded")
	assert_eq((spy.ability_calls[0] as Dictionary).get("target_cell"), Vector2i(2, 2),
		"non-clone target cell forwarded")
