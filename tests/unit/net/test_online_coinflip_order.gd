extends "res://tests/test_case.gd"

## S4 端到端：分身自动普攻命中受击方卵神（触发被动2 抛硬币）时，
## 房主与客机表现队列顺序必须一致 = 「抛币条目先、分身攻击后」。
## - 房主：真实核心 MatchFlow.end_turn → 分身 auto_attack 真实产出 shenwai_attack +
##   coinflip_in 事件；main_state_sync.sync_all() 内 check_coinflip 先于 shenwai_visuals.sync。
## - 客机：真实 online_turn_snapshot.on_snapshot_received 应用快照后，先 check_coinflip
##   入队抛币，再 emit shenwai_visual_requested；随后 main.on_snapshot → sync_all 幂等不重播。
## 不新增 signal / 命令 / 字段；客机不本地掷骰 / 不执行规则 / 不预测（见 decisions/0044）。

const SnapshotApplyScript := preload("res://scripts/match/online_turn_snapshot.gd")
const SnapshotScript := preload("res://core/net/match_snapshot.gd")
const StateSyncScript := preload("res://scripts/main_state_sync.gd")
const ShenwaiVisualsScript := preload("res://scripts/board/shenwai_visuals.gd")
const MatchStateScript := preload("res://core/model/match_state.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const ConfigScript := preload("res://autoload/config_db.gd")

const OUT_ID := "luan_shen_yishi_jiluan"
const IN_ID := "luan_shen_yiluan_jishi"
const CLONE_ID := "p_clone_1"
const CASTER_ID := "p_caster"
const LUAN_ID := "e_luan"
const CLONE_CELL := Vector2i(2, 4)
const LUAN_CELL := Vector2i(2, 3)


## 记录入队顺序的真实战斗表现层（只替换 _enqueue 记录 kind，不真的播动画）。
class SpyCombatVisuals extends "res://scripts/main_combat_visuals.gd":
	var enqueued: Array = []

	func _enqueue(kind: String, _play: Callable, _estimate: float) -> void:
		enqueued.append(kind)


class FakeBoard extends RefCounted:
	var resolver = null

	func set_unit_resolver(callback) -> void:
		resolver = callback

	func set_view_side(_side: String) -> void:
		pass

	func sync_units(_units: Array, _scaling: Dictionary) -> void:
		pass

	func sync_ground_treasures(_grounds: Dictionary) -> void:
		pass

	func set_hoverable_units(_ids: Array) -> void:
		pass

	func set_actionable_units(_ids: Array, _highlight: Array = []) -> void:
		pass

	func set_hero_stars(_stars: Dictionary) -> void:
		pass


## 最小主场景替身：只提供 main_state_sync / main_combat_visuals / shenwai_visuals
## 在表现入队路径上实际读取的字段与方法（不加载 main.tscn、不建视图）。
class FakeMain extends Node:
	var _state = null
	var _board = null
	var _warehouse = null
	var _combat_visuals = null
	var _fatian_visuals = null
	var _shenwai_visuals = null
	var _shield_visuals = null
	var _local_turn_flow = null
	var _online_turn_flow = null
	var _gold_purse = null
	var _shop = null
	var _bench = null
	var _merge_prompt = null
	var _state_sync = null
	var _rematch_in_progress := false
	var _last_attack_duration := 0.0

	func current_match_state():
		return _state

	func _current_match_state():
		return _state

	func _board_view_side() -> String:
		return "enemy"

	func _current_hud():
		return null

	func _cancel_result_wait() -> void:
		pass

	func _sync_all() -> void:
		if _state_sync != null:
			_state_sync.sync_all()

	func _sync_chest_overlay() -> void:
		pass

	func _sync_skill_menu() -> void:
		pass

	func _sync_skill_targeting() -> void:
		pass

	func _sync_cloud_targeting() -> void:
		pass

	func _sync_sell_shovel() -> void:
		pass

	func _sync_result_view() -> void:
		pass

	func _refresh_piece_info() -> void:
		pass


class FakeDirector extends RefCounted:
	var state = null
	var treasures: Dictionary = {}

	func actionable_unit_ids() -> Array:
		return []

	func highlightable_unit_ids() -> Array:
		return []

	func hoverable_unit_ids() -> Array:
		return []


## 房主最小 flow 替身：供 main_state_sync.current_match_state() 取 director.state。
class HostFlowStub extends RefCounted:
	var director = null
	var _suppress_rematch_visual := false

	func refresh_action_state() -> void:
		pass


## 客机最小 flow 替身：提供 online_turn_snapshot 读取的字段/方法与信号；
## 作为 FakeMain 的子节点，使 `_f.get_parent()` 指向主场景替身。
class ClientFlow extends Node:
	signal merge_visual_requested(events: Array)
	signal skill_visual_requested(events: Array)
	signal cloud_visual_requested(events: Array)
	signal huoyan_visual_requested(events: Array)
	signal transform_visual_requested(events: Array)
	signal shield_visual_requested(events: Array)
	signal immobilize_visual_requested(events: Array)
	signal fatian_visual_requested(events: Array)
	signal shenwai_visual_requested(events: Array)
	signal attack_visual_requested(a: String, b: String, c: int, d: bool, e: int, f: String, g: bool, cell: Vector2i)
	signal thorns_visual_requested(event: Dictionary)

	var _host := false
	var director = null
	var _pending := true
	var _suppress_rematch_visual := false
	var last_client_attack_immune_units: Array = []
	var attacks: Array = []
	var shenwai_events: Array = []

	func _init() -> void:
		shenwai_visual_requested.connect(_on_shenwai)
		attack_visual_requested.connect(_on_attack)

	func _on_shenwai(events: Array) -> void:
		for raw in events:
			shenwai_events.append((raw as Dictionary).duplicate(true))

	func _on_attack(
		a: String, b: String, c: int, d: bool, e: int, f: String, g: bool,
		cell: Vector2i = Vector2i(-1, -1)
	) -> void:
		attacks.append({"attacker": a, "target": b, "cell": cell})

	func _clear_selection() -> void:
		pass

	func _refresh() -> void:
		pass

	func refresh_action_state() -> void:
		pass


func _hero_def() -> Dictionary:
	return {
		"is_hero": true,
		"rarity": 0,
		"attack_pattern": "any",
		"move_pattern": "any",
		"stats": {"hp": 30, "atk": 10, "mov": 1, "rng": 1},
	}


func _state():
	var state = MatchStateScript.new()
	var ok: bool = state.setup(
		{
			"first_side": "player",
			"max_rounds": 30,
			"heroes": {"player": "h_p", "enemy": "h_e"},
			"star_scaling": {"hp": [1.0, 2.0, 4.0], "atk": [1.0, 2.0, 4.0]},
		},
		{"h_p": _hero_def(), "h_e": _hero_def()},
		{
			"cols": 8,
			"rows": 8,
			"deployment": {"player": {"rows": [6, 7]}, "enemy": {"rows": [0, 1]}},
			"hero_start": {"player": {"col": 3, "row": 7}, "enemy": {"col": 4, "row": 0}},
		}
	)
	assert_true(ok, "state setup")
	return state


func _abilities() -> Dictionary:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	var out: Dictionary = {}
	for id in [OUT_ID, IN_ID]:
		out[id] = (db.abilities.get(id, {}) as Dictionary).duplicate(true)
	db.free()
	return out


func _luan_def() -> Dictionary:
	return {
		"id": "luan_shen",
		"rarity": 3,
		"attack_pattern": "any",
		"move_pattern": "orthogonal",
		"abilities": ["basic_attack", OUT_ID, IN_ID],
		# 高血量：保证受击方在分身自动攻击后仍留场（只验证事件/顺序，不验证死亡）。
		"stats": {"hp": 60, "atk": 6, "mov": 2, "rng": 1},
	}


func _add_units(state) -> void:
	var luan = BattleUnitScript.new()
	luan.setup_from_data(LUAN_ID, "luan_shen", _luan_def(), "enemy", LUAN_CELL, 1)
	luan.entry_seq = state.next_entry_seq()
	state.get_player("enemy").add_unit(luan)
	assert_true(state.board.place(LUAN_ID, LUAN_CELL), "place luan_shen defender")

	var clone = BattleUnitScript.new()
	clone.setup_from_data(CLONE_ID, "monkey_king_clone", {
		"rarity": 1,
		"attack_pattern": "any",
		"move_pattern": "any",
		"abilities": ["basic_attack"],
		"stats": {"hp": 20, "atk": 3, "mov": 1, "rng": 1},
	}, "player", CLONE_CELL, 1)
	clone.entry_seq = state.next_entry_seq()
	clone.shenwai_caster_id = CASTER_ID
	clone.shenwai_born_turn = 1
	state.get_player("player").add_unit(clone)
	assert_true(state.board.place(CLONE_ID, CLONE_CELL), "place player clone")

	# 施法者留场（远角），避免 begin_turn 的 dispel_orphans 把分身当孤儿清掉。
	var caster = BattleUnitScript.new()
	caster.setup_from_data(CASTER_ID, "monkey_king", {
		"rarity": 3,
		"attack_pattern": "any",
		"move_pattern": "orthogonal",
		"abilities": ["basic_attack"],
		"stats": {"hp": 12, "atk": 12, "mov": 2, "rng": 1},
	}, "player", Vector2i(0, 7), 3)
	caster.entry_seq = state.next_entry_seq()
	state.get_player("player").add_unit(caster)
	assert_true(state.board.place(CASTER_ID, Vector2i(0, 7)), "place shenwai caster")


## 真实核心：MatchFlow.end_turn → 分身 auto_attack 命中受击方卵神 → 真实产出
## shenwai_attack 与 coin_flip_in 公开事件（无手工注入 / 无本地伪造）。
func _host_end_turn_state(abilities: Dictionary):
	var state = _state()
	MatchFlowScript.start_match(state, {}, abilities, null)
	_add_units(state)
	assert_eq(state.active_side, "player", "player acts first")
	var result: Dictionary = MatchFlowScript.end_turn(
		state, "player", {}, {}, abilities, null, {}
	)
	assert_true(bool(result.get("ok", false)), "real end_turn ok")
	return state


func _make_main(state) -> Array:
	var fake := FakeMain.new()
	fake._state = state
	fake._board = FakeBoard.new()
	fake._combat_visuals = SpyCombatVisuals.new()
	fake._combat_visuals.setup(fake)
	fake._shenwai_visuals = ShenwaiVisualsScript.new()
	fake._shenwai_visuals.setup(fake)
	fake._state_sync = StateSyncScript.new()
	fake._state_sync.setup(fake)
	return [fake, fake._combat_visuals]


## 房主：真实 sync_all()（check_coinflip 先、shenwai_visuals.sync 后）→ 先抛币、后分身攻击。
func test_host_sync_order_coinflip_before_shenwai_attack() -> void:
	var abilities := _abilities()
	var state = _host_end_turn_state(abilities)
	# 核心真实产出：分身自动攻击 + 受击方卵神被动2 抛硬币。
	var shenwai_events: Array = SnapshotScript.capture(state).get("shenwai_events", [])
	assert_eq(shenwai_events.size(), 1, "real auto_attack produced one shenwai_attack")
	assert_eq(str((shenwai_events[0] as Dictionary).get("type", "")), "shenwai_attack", "clone attack event")
	assert_eq(str((shenwai_events[0] as Dictionary).get("target_id", "")), LUAN_ID, "clone hit luan_shen")
	var coinflip: Array = SnapshotScript.capture(state).get("coinflip_events", [])
	assert_eq(coinflip.size(), 1, "real passive2 produced one coin_flip_in")
	assert_eq(str((coinflip[0] as Dictionary).get("type", "")), "coin_flip_in", "incoming coin flip event")

	var parts := _make_main(state)
	var fake: FakeMain = parts[0]
	var spy = parts[1]
	var host_flow := HostFlowStub.new()
	var host_director := FakeDirector.new()
	host_director.state = state
	host_flow.director = host_director
	fake._online_turn_flow = host_flow
	fake._state_sync.sync_all()
	assert_eq(spy.enqueued, ["coin_flip", "shenwai_attack"], "host order: coinflip then clone attack")
	# 幂等：再次 sync_all 不重播。
	fake._state_sync.sync_all()
	assert_eq(spy.enqueued, ["coin_flip", "shenwai_attack"], "host sync_all idempotent")
	_cleanup(fake)


## 客机：真实 online_turn_snapshot 应用快照 → 先抛币入队，再 emit 分身攻击 →
## 随后 main.on_snapshot → sync_all 不重复、顺序与房主一致。
func test_client_snapshot_order_coinflip_before_shenwai_attack() -> void:
	var abilities := _abilities()
	var host_state = _host_end_turn_state(abilities)
	var snapshot := SnapshotScript.capture(host_state, "enemy")
	assert_true(SnapshotScript.is_valid(snapshot), "format 31 snapshot valid")

	var mirror = _state()
	var parts := _make_main(mirror)
	var client_main: FakeMain = parts[0]
	var spy = parts[1]
	var flow := ClientFlow.new()
	var director := FakeDirector.new()
	director.state = mirror
	flow.director = director
	client_main.add_child(flow)
	client_main._online_turn_flow = flow
	flow.shenwai_visual_requested.connect(client_main._shenwai_visuals.on_client_visual)

	var apply = SnapshotApplyScript.new()
	apply.setup(flow)
	apply.on_snapshot_received(snapshot)
	# 客机快照应用链内部顺序：check_coinflip 先于 shenwai_visual_requested → 先抛币、后分身攻击。
	assert_eq(spy.enqueued, ["coin_flip", "shenwai_attack"], "client order: coinflip then clone attack")
	assert_eq(flow.shenwai_events.size(), 1, "client saw one shenwai_attack event")
	assert_eq(flow.attacks.size(), 0, "clone auto attack emits no extra attack_visual")
	# 随后 main.on_snapshot → sync_all：幂等，不重复入队、不重播。
	client_main._state_sync.sync_all()
	assert_eq(spy.enqueued, ["coin_flip", "shenwai_attack"], "client sync_all idempotent, same order")
	assert_eq(int(mirror.get("coinflip_seq")), 1, "mirror public coinflip_seq")
	assert_eq((mirror.get("coinflip_events") as Array).size(), 1, "mirror public coinflip_events")
	_cleanup(client_main)


func _cleanup(fake: Node) -> void:
	if fake.get_parent() != null:
		fake.get_parent().remove_child(fake)
	fake.free()
