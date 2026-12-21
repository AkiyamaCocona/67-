extends Node

## 局域网身外化身（猴哥 3★ 第 4 强化，format 28）双进程协议验收：
##   godot --headless --path . res://tests/net/lan_shenwai_pair.tscn -- --role=host
##   godot --headless --path . res://tests/net/lan_shenwai_pair.tscn -- --role=client --delay=1.0
## 期望（decisions/0042 §8 / §10.2；用户已拍板的新口径）：
##   1) 无新命令（复用 use_enhancement {caster, enhancement}，无 target）；房主权威执行 +
##      1 金 + 行动，48 格（切比雪夫 ≤3）内 ≥5 敌，前方 2×5 + 左右 2 格共 14 格落点
##      （优先前方带）、至多 4 分身、entry_seq 前→后；分身进 units[]，
##      顶层公开 shenwai_seq / shenwai_events[]（summon/move/attack/dispel）；
##   2) 客机快照见 format 28 公开字段：units[].shenwai_caster_id / shenwai_born_turn，
##      shenwai_events[].cell 全是 {col,row}（随机格双方一致，无新隐藏信息）；
##   3) shenwai_events 是**本局全量累积数组**、seq == 长度：一次 end_turn 同时产生
##      回合结束自动攻击（player 分身，24 格随机 + 嘲讽优先）+ 回合开始自动前进
##      （enemy 分身左前/正前/右前三方向随机），房主累积顺序 attack→move；
##      客机按一次 seq 跳变只回放新切片，不重播历史 summon，
##      不本地掷骰 / 不预测 / 不回滚（core 新增事件契约，客机切片回放）；
##   4) 客机（enemy 方）伪造 use_enhancement（冒充 player 施法者 + 伪造 gold / shenwai 字段）
##      与 move_unit（玩家分身）被房主拒绝并回权威快照，不扣金 / 不新增事件 / 不改分身；
##      分身 move_unit 在房主命令层按公开 shenwai_caster_id 判 is_clone 显式拒绝；
##   5) 断线 v1 不重连：客机先退出、房主按权威状态完成即通过。
## 打印 LAN_SHENWAI_OK。

const DEFAULT_PORT := 27039
const TIMEOUT := 70.0
const FLOW_SCRIPT := preload("res://scripts/match/online_turn_flow.gd")
const BOARD_SCRIPT := preload("res://scripts/board.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const SnapshotFormatScript := preload("res://core/net/match_snapshot_format.gd")

const SHENWAI_ID := "monkey_enhance_shenwaihuashen"
const CASTER_ID := "player_shenwai_caster"
const CENTER := Vector2i(3, 5)
const INITIAL_GOLD := 100
## 敌方 5 枚棋子均在施法者 48 格（切比雪夫 ≤3）内，满足「≥5 敌」新前提；
## 全在前方 row=3（施法者 row=5，player step=-1，前方两行 row=4/3）遮蔽该行，
## 使召唤只从前方 row=4 的 5 个空格取（足够 4 分身），不在左右补位格上。
const ENEMY_CELLS := [
	Vector2i(1, 3), Vector2i(2, 3), Vector2i(3, 3), Vector2i(4, 3), Vector2i(5, 3)
]
## 敌方分身起点 (1,6)/(5,6)：其左前/正前/右前（row+1，col−1/0/+1）三格恒空，
## 无论房主 effect_rng 掷到哪方向都必产 move 事件；断言「三方向之一」而非固定 row+1。
const ENEMY_CASTER_ID := "enemy_shenwai_caster"
const ENEMY_CLONE_CELLS := [Vector2i(1, 6), Vector2i(5, 6)]

## coder-ui 表现入口替身：验证「每条公开事件逐条调用」，不依赖完整 main 场景。
class ShenwaiSpy:
	var events: Array = []
	func on_shenwai_visual(events_in: Array) -> void:
		for raw in events_in:
			events.append((raw as Dictionary).duplicate(true))


var _role := "host"
var _elapsed := 0.0
var _since_start := 0.0
var _done := false
var _starting := false
var _flow = null
var _board = null

# 房主阶段
var _host_setup := false
var _host_cast := false
var _host_end1 := false
var _host_finish_wait := 0.0
var _host_combat_checked := false
var _host_seq_at_cast := 0

# 客机阶段
var _client_saw_setup := false
var _client_saw_cast := false
var _client_saw_format28 := false
var _client_forged := false
var _client_rejection_checked := false
var _client_rejection_wait := 0.0
var _client_seq_at_cast := 0
var _client_seq_before_forged := 0
var _shenwai_spy = null


func _ready() -> void:
	_role = _read_arg("--role", "host")
	var port := int(_read_arg("--port", str(DEFAULT_PORT)))
	var delay := float(_read_arg("--delay", "1.0"))
	NetSession.match_started.connect(_on_match_started)
	NetSession.net_error.connect(_on_net_error)
	NetSession.peer_left.connect(_on_peer_left)
	if _role != "host":
		NetSession.match_snapshot_received.connect(_on_snapshot_received)

	if _role == "host":
		var result: Dictionary = NetSession.host_lan(port, "身外化身测试房")
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "host failed")))
			return
		print("LAN_SHENWAI_HOST_READY port=%d" % port)
	else:
		await get_tree().create_timer(delay).timeout
		var result: Dictionary = NetSession.join_lan("127.0.0.1", port)
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "client failed")))
			return
		print("LAN_SHENWAI_CLIENT_JOINED")


func _process(delta: float) -> void:
	if _done:
		return
	_elapsed += delta
	if _elapsed > TIMEOUT:
		_fail("timeout")
		return
	if _flow == null or _flow.director == null or _flow.director.state == null:
		return
	_since_start += delta
	var state = _flow.director.state
	if _role == "host":
		_host_tick(state, delta)
	else:
		_client_tick(state, delta)


# ---------------------------------------------------------------------------
# 房主：构造权威状态，use_enhancement → ShenwaiRules 结算并广播快照
# ---------------------------------------------------------------------------

func _host_tick(state, delta: float) -> void:
	if not _host_setup and _since_start > 1.2:
		_host_setup = true
		_add_units(state)
		_broadcast()
		print("LAN_SHENWAI_HOST_SETUP caster=%s" % str(CENTER))
		return

	if _host_setup and not _host_cast and _since_start > 1.8:
		_host_cast = true
		_host_check_and_cast(state)
		return

	if _host_cast and not _host_end1 and _since_start > 2.4:
		_host_end1 = true
		_flow._on_end_turn_pressed()
		if state.active_side != "enemy":
			_fail("host end turn should switch to enemy")
			return
		print("LAN_SHENWAI_HOST_END_TURN_1")
		return

	# 同一 end_turn 命令：房主先结算 player 分身自动攻击、再 begin_turn 结算
	# 固定落点 enemy 分身自动前进；累积数组按 attack→move 顺序 append。
	# 不再把两类事件拆到两个命令/快照（消 flaky、覆盖 I2 同命令碰撞）。
	if _host_end1 and not _host_combat_checked:
		_host_combat_checked = true
		if not _check_host_combat(state):
			return
		return

	if _host_combat_checked:
		_host_finish_wait += delta
		# 留出客机伪造命令窗口与切片回放断言的时间，避免房主先退出导致客机误判断线。
		if _host_finish_wait > 3.0 and _host_state_complete(state):
			_ok(state, "host")


## 单次 end_turn 后：累积数组里必须同时有 attack 与 move，且 attack 全部排在 move 之前；
## 每条 move 的 from→to 必须是左前/正前/右前三方向之一（不写死单一方向）。
func _check_host_combat(state) -> bool:
	var events := SnapshotFormatScript.shenwai_events_of(state)
	var first_attack := -1
	var first_move := -1
	var moves_summary := ""
	for i in events.size():
		var event: Dictionary = events[i]
		var event_type := str(event.get("type", ""))
		if event_type == "shenwai_attack" and first_attack < 0:
			first_attack = i
		elif event_type == "shenwai_move":
			if first_move < 0:
				first_move = i
			var from := _public_to_cell(event.get("from", null))
			var to := _public_to_cell(event.get("to", null))
			var clone = state.find_unit(str(event.get("clone_id", "")))
			var side := str(clone.side) if clone != null else "enemy"
			if not _legal_three_dir_move(from, to, side):
				_fail("shenwai_move must be one of three forward dirs: %s -> %s" % [
					str(from), str(to)
				])
				return false
			moves_summary += "%s->%s " % [str(from), str(to)]
	if first_attack < 0 or first_move < 0 or first_attack > first_move:
		_fail("single end_turn must append attack then move (attack=%d move=%d seq=%d)" % [
			first_attack, first_move, SnapshotFormatScript.shenwai_seq_of(state)
		])
		return false
	print("LAN_SHENWAI_HOST_COMBAT seq=%d attack@%d move@%d moves=[%s]" % [
		SnapshotFormatScript.shenwai_seq_of(state), first_attack, first_move, moves_summary
	])
	return true


func _host_check_and_cast(state) -> void:
	var player = state.get_player("player")
	var gold_before := int(player.gold)
	var caster = state.find_unit(CASTER_ID)
	if caster == null:
		_fail("host caster missing")
		return

	# 正常释放：1 金 + 行动、48 格内 ≥5 敌、前方 2×5 + 左右 2 格共 14 格落点
	# 至多 4 分身，entry_seq 前→后；随机格只用房主 effect_rng。
	if not _flow.request_use_enhancement(CASTER_ID, SHENWAI_ID):
		_fail("host request_use_enhancement failed")
		return
	if int(player.gold) != gold_before - 1:
		_fail("cast should cost 1 gold, got %d" % int(player.gold))
		return
	if SnapshotFormatScript.shenwai_seq_of(state) != 1 or SnapshotFormatScript.shenwai_events_of(state).is_empty() \
		or str((state.shenwai_events[0] as Dictionary).get("type", "")) != "shenwai_summon":
		_fail("host shenwai_summon event missing")
		return
	var summon: Dictionary = SnapshotFormatScript.shenwai_events_of(state)[0]
	if int(summon.get("count", 0)) != 4 or (summon.get("clones", []) as Array).size() != 4:
		_fail("host should summon 4 clones (front-band has 5 open cells)")
		return
	var ids := _clone_ids(state, "player")
	if ids.size() != 4:
		_fail("host units[] should carry 4 player clones, got %d" % ids.size())
		return
	var prev_entry_seq := -1
	var prev_cell := Vector2i(-2, -2)
	for raw in summon.get("clones", []):
		var info: Dictionary = raw
		var clone = state.find_unit(str(info.get("unit_id", "")))
		if clone == null or clone.def_id != "monkey_king_clone" \
			or str(clone.shenwai_caster_id) != CASTER_ID:
			_fail("summoned clone unit mismatch: %s" % str(info))
			return
		var cell = info.get("cell", null)
		if typeof(cell) != TYPE_DICTIONARY:
			_fail("summon clone cell must be public {col,row}")
			return
		var cell_vec := Vector2i(int((cell as Dictionary).get("col", -1)), int((cell as Dictionary).get("row", -1)))
		if not _is_summon_cell(cell_vec, "player"):
			_fail("clone cell must be in front-band/side summon cells: %s" % str(cell_vec))
			return
		# entry_seq 前→后：玩家前方 row 更小，事件 clones[] 按 row 升序 / 同行 col 升序，
		# 对应 entry_seq 严格递增（房主确定性分配，客机只读公开字段）。
		if int(clone.entry_seq) <= prev_entry_seq:
			_fail("clone entry_seq must increase front-to-back: %d after %d" % [
				int(clone.entry_seq), prev_entry_seq
			])
			return
		if prev_cell != Vector2i(-2, -2) \
			and (cell_vec.y < prev_cell.y or (cell_vec.y == prev_cell.y and cell_vec.x < prev_cell.x)):
			_fail("summon clones[] must be ordered front-to-back (row asc, col asc)")
			return
		prev_entry_seq = int(clone.entry_seq)
		prev_cell = cell_vec
	_host_seq_at_cast = SnapshotFormatScript.shenwai_seq_of(state)
	_broadcast()
	print("LAN_SHENWAI_HOST_CAST seq=%d count=4 gold=%d" % [
		_host_seq_at_cast, int(player.gold)
	])


func _add_units(state) -> void:
	var config = get_node_or_null("/root/ConfigDB")
	if config == null:
		_fail("ConfigDB missing for shenwai setup")
		return
	var caster = BattleUnitScript.new()
	caster.setup_from_data(
		CASTER_ID, "monkey_king", config.get_piece("monkey_king"), "player", CENTER, 3
	)
	caster.entry_seq = state.next_entry_seq()
	caster.entered_board_this_turn = false
	caster.summoned_this_turn = false
	caster.set_enhancements([SHENWAI_ID])
	state.get_player("player").add_unit(caster)
	state.get_player("player").gold = INITIAL_GOLD
	if not state.board.place(CASTER_ID, CENTER):
		_fail("host could not place caster at %s" % str(CENTER))
		return

	for i in ENEMY_CELLS.size():
		var enemy_id := "enemy_shenwai_%d" % i
		var enemy = BattleUnitScript.new()
		enemy.setup_from_data(
			enemy_id, "ink_blade", {
				"stats": {"hp": 30, "atk": 2, "mov": 1, "rng": 1},
				"attack_pattern": "orthogonal", "rarity": 1,
				"abilities": ["basic_attack"],
			},
			"enemy", ENEMY_CELLS[i], 1
		)
		enemy.entry_seq = state.next_entry_seq()
		enemy.entered_board_this_turn = false
		enemy.summoned_this_turn = false
		state.get_player("enemy").add_unit(enemy)
		if not state.board.place(enemy_id, ENEMY_CELLS[i]):
			_fail("host could not place enemy at %s" % str(ENEMY_CELLS[i]))
			return

	# 敌方施法者（只为让分身不被 dispel_orphans 当作孤儿清理；远在角落不参战）。
	var enemy_caster = BattleUnitScript.new()
	enemy_caster.setup_from_data(
		ENEMY_CASTER_ID, "monkey_king", config.get_piece("monkey_king"), "enemy", Vector2i(6, 0), 1
	)
	enemy_caster.entry_seq = state.next_entry_seq()
	enemy_caster.entered_board_this_turn = false
	enemy_caster.summoned_this_turn = false
	state.get_player("enemy").add_unit(enemy_caster)
	if not state.board.place(ENEMY_CASTER_ID, Vector2i(6, 0)):
		_fail("host could not place enemy caster")
		return

	# 敌方分身起点：左前/正前/右前三方向（row+1，col−1/0/+1）恒空，必产 move 事件。
	for i in ENEMY_CLONE_CELLS.size():
		var clone_id := "enemy_clone_%d" % i
		var clone_cell: Vector2i = ENEMY_CLONE_CELLS[i]
		var clone = BattleUnitScript.new()
		# 高血量：避免被 player 分身自动攻击打死，保证 begin_turn 必有 move 事件。
		clone.setup_from_data(
			clone_id, "monkey_king_clone", {
				"stats": {"hp": 60, "atk": 3, "mov": 1, "rng": 1},
				"rarity": 1, "attack_pattern": "any", "abilities": [],
			},
			"enemy", clone_cell, 1
		)
		clone.entry_seq = state.next_entry_seq()
		clone.entered_board_this_turn = false
		clone.summoned_this_turn = false
		clone.shenwai_caster_id = ENEMY_CASTER_ID
		clone.shenwai_born_turn = 1
		state.get_player("enemy").add_unit(clone)
		if not state.board.place(clone_id, clone_cell):
			_fail("host could not place fixed enemy clone at %s" % str(clone_cell))
			return


func _broadcast() -> void:
	_flow._broadcast_snapshot()
	_flow._refresh()


## 新召唤几何：前方 2 行 × 5 列（施法者沿 step 方向）+ 施法者同行左右各 2 格，不含中心。
## 与 data/abilities/monkey_enhance_shenwaihuashen.json 的 front_band 参数一致。
static func _is_summon_cell(cell: Vector2i, side: String) -> bool:
	var step := -1 if side == "player" else 1
	for dr in range(1, 3):
		if cell.y == CENTER.y + step * dr and absi(cell.x - CENTER.x) <= 2:
			return true
	if cell.y == CENTER.y:
		var dx := absi(cell.x - CENTER.x)
		return dx >= 1 and dx <= 2
	return false


## 自动前进：左前 / 正前 / 右前三者之一（forward_step ±1，col 偏移 −1/0/+1），恰好一格。
static func _legal_three_dir_move(from: Vector2i, to: Vector2i, side: String) -> bool:
	var step := -1 if side == "player" else 1
	if to == from or to.y != from.y + step:
		return false
	return absi(to.x - from.x) <= 1


static func _public_to_cell(raw) -> Vector2i:
	if typeof(raw) != TYPE_DICTIONARY:
		return Vector2i(-1, -1)
	var info: Dictionary = raw
	return Vector2i(int(info.get("col", -1)), int(info.get("row", -1)))


func _clone_ids(state, side := "") -> Array:
	var out: Array = []
	for unit in state.get_units():
		if unit == null or str(unit.def_id) != "monkey_king_clone" or not unit.is_alive():
			continue
		if side != "" and str(unit.side) != side:
			continue
		out.append(str(unit.battle_unit_id))
	return out


func _has_event_type(state, event_type: String) -> bool:
	for raw in SnapshotFormatScript.shenwai_events_of(state):
		if typeof(raw) == TYPE_DICTIONARY \
			and str((raw as Dictionary).get("type", "")) == event_type:
			return true
	return false


func _host_state_complete(state) -> bool:
	return _host_combat_checked and SnapshotFormatScript.shenwai_seq_of(state) > 1 \
		and _clone_ids(state, "player").size() >= 1


# ---------------------------------------------------------------------------
# 客机：只读公开快照 + 公开事件回放（不本地掷骰 / 不预测 / 不回滚）
# ---------------------------------------------------------------------------

func _on_snapshot_received(snapshot: Dictionary) -> void:
	var format := int(snapshot.get("format", 0))
	if format >= 28 and not _client_saw_format28:
		if not snapshot.has("shenwai_seq") \
			or typeof(snapshot.get("shenwai_events")) != TYPE_ARRAY:
			_fail("format 28 snapshot missing shenwai_seq / shenwai_events")
			return
		for entry in snapshot.get("units", []):
			if typeof(entry) != TYPE_DICTIONARY:
				continue
			var info: Dictionary = entry
			if not info.has("shenwai_caster_id") or not info.has("shenwai_born_turn"):
				_fail("format 28 unit missing shenwai public fields: %s" % str(info))
				return
		_client_saw_format28 = true


func _on_shenwai_visual(events: Array) -> void:
	if _shenwai_spy != null:
		_shenwai_spy.on_shenwai_visual(events)


func _client_tick(state, delta: float) -> void:
	if not _client_saw_setup and state.find_unit(CASTER_ID) != null:
		_client_saw_setup = true
		if not _client_saw_format28:
			_fail("client never saw format 28 snapshot fields")
			return
		print("LAN_SHENWAI_CLIENT_SAW_SETUP")

	if _client_saw_setup and not _client_saw_cast and SnapshotFormatScript.shenwai_seq_of(state) >= 1:
		_client_saw_cast = true
		var ids := _clone_ids(state, "player")
		if ids.size() != 4:
			_fail("client mirror should have 4 player clones, got %d" % ids.size())
			return
		for clone_id in ids:
			var clone = state.find_unit(clone_id)
			if clone == null or str(clone.shenwai_caster_id) != CASTER_ID \
				or int(clone.shenwai_born_turn) < 1:
				_fail("client clone public fields mismatch: %s" % clone_id)
				return
		if not _client_has_visual_type("shenwai_summon"):
			_fail("client did not receive shenwai_visual_requested for summon")
			return
		# 随机格一致：客机只读公开事件里的 {col,row}，与自身镜像 clone.pos 对齐。
		var summon: Dictionary = {}
		for raw in _shenwai_spy.events:
			var event: Dictionary = raw
			if str(event.get("type", "")) == "shenwai_summon":
				summon = event
				break
		for raw in summon.get("clones", []):
			var info: Dictionary = raw
			var cell: Dictionary = info.get("cell", {})
			var cell_vec := Vector2i(int(cell.get("col", -1)), int(cell.get("row", -1)))
			if not _is_summon_cell(cell_vec, "player"):
				_fail("client clone cell outside new summon geometry: %s" % str(cell_vec))
				return
			var clone = state.find_unit(str(info.get("unit_id", "")))
			if clone == null or clone.pos != cell_vec:
				_fail("client clone cell mismatch with public event")
				return
		_client_seq_at_cast = SnapshotFormatScript.shenwai_seq_of(state)
		print("LAN_SHENWAI_CLIENT_SAW_CAST seq=%d clones=4" % _client_seq_at_cast)

	# 敌方回合：客机伪造 use_enhancement（冒充 player 施法者 + 伪造 gold/shenwai 字段）
	# 与 move_unit（玩家分身），验证房主拒绝。
	if _client_saw_cast and not _client_forged and state.active_side == "enemy":
		_client_forged = true
		_client_seq_before_forged = SnapshotFormatScript.shenwai_seq_of(state)
		if not NetSession.send_match_command("use_enhancement", {
			"caster": CASTER_ID, "enhancement": SHENWAI_ID,
			"gold": 9999, "shenwai_seq": 999, "shenwai_events": [],
		}):
			_fail("client could not send forged use_enhancement")
			return
		if not NetSession.send_match_command("move_unit", {
			"unit_id": (_clone_ids(state, "player")[0] if not _clone_ids(state, "player").is_empty() else "x"),
			"to": {"col": 0, "row": 0},
		}):
			_fail("client could not send forged move_unit")
			return
		print("LAN_SHENWAI_CLIENT_FORGED_SENT")
		return

	if _client_forged and not _client_rejection_checked:
		_client_rejection_wait += delta
		if _client_rejection_wait > 0.6:
			_client_rejection_checked = true
			if SnapshotFormatScript.shenwai_seq_of(state) != _client_seq_before_forged:
				_fail("forged commands must not add shenwai event on client mirror (seq=%d, baseline=%d)" % [
					SnapshotFormatScript.shenwai_seq_of(state), _client_seq_before_forged
				])
				return
			print("LAN_SHENWAI_CLIENT_SAW_REJECTION")
		return

	# 同一 seq 跳变的新切片：客机一次收到 attack→move 两类事件，历史 summon 不重播。
	if _client_rejection_checked and SnapshotFormatScript.shenwai_seq_of(state) > _client_seq_at_cast:
		var first_attack := -1
		var first_move := -1
		var attack: Dictionary = {}
		for i in _shenwai_spy.events.size():
			var event: Dictionary = _shenwai_spy.events[i]
			var event_type := str(event.get("type", ""))
			if event_type == "shenwai_attack":
				if first_attack < 0:
					first_attack = i
				if attack.is_empty():
					attack = event
			elif event_type == "shenwai_move" and first_move < 0:
				first_move = i
		if first_attack < 0 or first_move < 0 or first_attack > first_move:
			_fail("client one seq jump must replay attack then move (attack=%d move=%d)" % [
				first_attack, first_move
			])
			return
		# 历史 summon 只出现一次（切片回放，不整段重播）。
		var summon_count := 0
		for raw in _shenwai_spy.events:
			if str((raw as Dictionary).get("type", "")) == "shenwai_summon":
				summon_count += 1
		if summon_count != 1:
			_fail("client replayed summon %d times (must slice, not whole array)" % summon_count)
			return
		if not attack.has("target_cell") or typeof(attack.get("target_cell")) != TYPE_DICTIONARY:
			_fail("shenwai_attack event must carry public target_cell {col,row}")
			return
		if not attack.has("damage") or int(attack.get("damage", 0)) < 0 \
			or typeof(attack.get("target_died")) != TYPE_BOOL:
			_fail("shenwai_attack event shape mismatch: %s" % str(attack))
			return
		# 三方向移动：客机只读公开 from/to，逐条校验为合法一步（不本地掷骰 / 不预测）。
		for raw in _shenwai_spy.events:
			var event: Dictionary = raw
			if str(event.get("type", "")) != "shenwai_move":
				continue
			var from := _public_to_cell(event.get("from", null))
			var to := _public_to_cell(event.get("to", null))
			var clone = state.find_unit(str(event.get("clone_id", "")))
			var side := str(clone.side) if clone != null else "enemy"
			if not _legal_three_dir_move(from, to, side):
				_fail("client saw illegal shenwai_move: %s -> %s" % [str(from), str(to)])
				return
		print("LAN_SHENWAI_CLIENT_SAW_COMBAT seq=%d dispatch=%d attack@%d move@%d" % [
			SnapshotFormatScript.shenwai_seq_of(state), _shenwai_spy.events.size(),
			first_attack, first_move
		])
		_ok(state, "client")


func _client_has_visual_type(event_type: String) -> bool:
	if _shenwai_spy == null:
		return false
	for raw in _shenwai_spy.events:
		if str((raw as Dictionary).get("type", "")) == event_type:
			return true
	return false


# ---------------------------------------------------------------------------
# 生命周期 / 接线
# ---------------------------------------------------------------------------

func _on_match_started(_info: Dictionary) -> void:
	if _flow != null or _starting:
		return
	_starting = true
	call_deferred("_start_flow")


func _start_flow() -> void:
	await get_tree().process_frame
	_board = BOARD_SCRIPT.new()
	_board.size = Vector2(800, 800)
	add_child(_board)

	_flow = FLOW_SCRIPT.new()
	_flow.name = "OnlineTurnFlow"
	add_child(_flow)
	if _role == "client":
		_shenwai_spy = ShenwaiSpy.new()
		_flow.shenwai_visual_requested.connect(_on_shenwai_visual)
	if not _flow.setup(_board):
		_fail("online turn flow setup failed")
		return
	_since_start = 0.0
	print("LAN_SHENWAI_READY role=%s local_side=%s" % [_role, str(NetSession.local_side)])


func _ok(state, role: String) -> void:
	if _done:
		return
	_done = true
	print("LAN_SHENWAI_OK role=%s active=%s seq=%d dispatch=%d" % [
		role, state.active_side, SnapshotFormatScript.shenwai_seq_of(state),
		_shenwai_spy.events.size() if _shenwai_spy != null else 0
	])
	NetSession.leave_session()
	get_tree().quit(0)


func _on_net_error(_code: int, message: String) -> void:
	if not _done:
		_fail("net error: " + message)


func _on_peer_left(reason: String) -> void:
	if _done:
		return
	if _role == "host" and _flow != null and _flow.director != null \
		and _flow.director.state != null and _host_state_complete(_flow.director.state):
		_ok(_flow.director.state, "host")
		return
	_fail(reason)


func _fail(message: String) -> void:
	if _done:
		return
	_done = true
	printerr("LAN_SHENWAI_FAIL role=%s: %s" % [_role, message])
	NetSession.leave_session()
	get_tree().quit(1)


func _read_arg(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(key + "="):
			return arg.substr(key.length() + 1)
	return fallback
