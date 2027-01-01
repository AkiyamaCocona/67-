extends RefCounted

## 哲宇三分球表现调度：只读权威状态的公开 three_point_seq / three_point_events[]，
## 按新事件逐条入队到战斗表现队列（与攻击/技能同源串行、全锁共用；estimate 取
## FX.duration_for(hit)：空心入网 1.50s、打铁延至「打 铁」字淡出 ≈1.1548s，
## 与 three_point_fx.gd 及 input 全锁同源，同源复用 unit_attack_fx._impact 于入网帧落数值）。
## 客机不本地掷命中、不预测、不回滚；命中/打铁都来自公开事件 hit 字段。
## 按「索引 + 内容」去重：全量累积快照重投不重播；seq 回退（重赛/新局）清计数。
## cast 事件只记状态（技能栏 buff 显示），不单独入队动画；shot 事件播统一篮架 + 篮球弧线。

const FX := preload("res://scripts/board/three_point_fx.gd")
const FORMAT := preload("res://core/net/match_snapshot_format_zheyu.gd")
const UnitAttackFx := preload("res://scripts/board/unit_attack_fx.gd")

var _m = null
var _enqueue: Callable
var _last_seq := 0
var _seen: Dictionary = {}
## 尚未被普通攻击表现消费的 shot 事件（命中与打铁）；命中亦抑制普通远程红弹（解决 G7），
## 改由入网帧统一复用 unit_attack_fx._impact 出受击红闪 / 伤害数字 / HP 解锁。
var _pending_shots: Array = []
var _pending_immune: Array = []
## 现行唯一权威表现路径：本地/房主/客机统一由 main_state_sync.sync_all →
## main_combat_visuals.check_three_point → 本调度.check/on_shot 入队 FX
## （main_state_sync.gd:66-67、main_combat_visuals.gd:871-873）。online_turn_snapshot 另持的
## zheyu_presentation 只推进/回放游标，其 _enqueue 检测到 combat_visuals 有 check_three_point /
## check_freeze 即让位、自身不入队（避免双播，见 zheyu_presentation.gd:170-182）。
## 此开关仅为单元测试缝（test_three_point_visual 用 false 验证打铁记账不双播），生产代码零调用、恒为 true。
var _enqueue_fx := true


func set_enqueue_fx(enabled: bool) -> void:
	_enqueue_fx = enabled


func setup(main, enqueue: Callable) -> void:
	_m = main
	_enqueue = enqueue


## 真实 MatchState 走公开 format 37 读取器（属性 + meta 双写兼容）；字典测试夹具直接读键。
static func seq_of(state) -> int:
	if state is Dictionary:
		return maxi(0, int((state as Dictionary).get("three_point_seq", 0)))
	return FORMAT.three_point_seq_of(state)


static func events_of(state) -> Array:
	if state is Dictionary:
		var raw = (state as Dictionary).get("three_point_events", [])
		return raw if typeof(raw) == TYPE_ARRAY else []
	return FORMAT.three_point_events_of(state)


func reset() -> void:
	_last_seq = 0
	_seen.clear()
	_pending_shots.clear()
	_pending_immune.clear()


## 保护罩免疫单位列表（仅本次普攻命中帧的淡金涟漪表现），与下一次 shot 同源消费。
func set_pending_immune(immune: Array) -> void:
	_pending_immune = immune.duplicate()


## 由 main_state_sync.sync_all() 调用；seq 未增长即返回。
func check(state) -> void:
	if state == null:
		return
	var seq := seq_of(state)
	if seq <= _last_seq:
		if seq < _last_seq:
			reset()
		return
	_last_seq = seq
	var events: Array = events_of(state)
	for i in events.size():
		var event = events[i]
		if typeof(event) != TYPE_DICTIONARY:
			continue
		var type := str(event.get("type", ""))
		if type != "three_point_shot" and type != "three_point_cast":
			continue
		var key := _event_key(i, event)
		if _seen.has(key):
			continue
		_seen[key] = true
		if type == "three_point_shot":
			on_shot(event)


## 单条公开 shot 事件 → 入队统一篮架 + 篮球弧线；入队即锁目标视图（防提前覆盖 HP / 移除），
## estimate 与 FX 时长一致。命中与打铁都登记待消费，供调用方抑制普通远程红弹。
func on_shot(event: Dictionary) -> void:
	var hit := bool(event.get("hit", false))
	var attacker_id := str(event.get("caster_id", ""))
	var target_id := str(event.get("target_id", ""))
	_pending_shots.append({
		"attacker_id": attacker_id, "target_id": target_id, "hit": hit,
		"immune": _pending_immune.duplicate(),
	})
	_pending_immune.clear()
	if _pending_shots.size() > 16:
		_pending_shots.pop_front()
	# 命中帧前锁住目标视图；致命一击提前标记，保住 hold_unit / mark_hero_dying / 死亡检查链。
	var target_hp := int(event.get("target_hp", -1))
	if target_hp >= 0 and target_id != "" and is_instance_valid(_m) and is_instance_valid(_m._board):
		if _m._board.has_method("hold_unit"):
			_m._board.hold_unit(target_id)
		if target_hp == 0 and _m._board.has_method("mark_hero_dying"):
			_m._board.mark_hero_dying(target_id)
	if not _enqueue_fx:
		return
	if not is_instance_valid(_m) or not is_instance_valid(_m._board):
		return
	if not _enqueue.is_valid():
		return
	var visual_seed := FX.bounce_seed(event)
	var play := func() -> float:
		return _play_shot(event, hit, visual_seed)
	_enqueue.call("three_point", play, FX.duration_for(hit))


## 普通攻击表现入队前调用：消费本次三分 shot（命中或打铁），让调用方跳过普通弹道与二次红闪。
func consume_shot(attacker_id: String, target_id: String) -> Dictionary:
	for i in range(_pending_shots.size() - 1, -1, -1):
		var entry: Dictionary = _pending_shots[i]
		if str(entry.get("attacker_id", "")) == attacker_id \
			and str(entry.get("target_id", "")) == target_id:
			_pending_shots.remove_at(i)
			return entry
	return {}


## 兼容既有单测：仅消费打铁标记。
func consume_miss(attacker_id: String, target_id: String) -> bool:
	var entry := consume_shot(attacker_id, target_id)
	return not entry.is_empty() and not bool(entry.get("hit", false))


func _play_shot(event: Dictionary, hit: bool, visual_seed: int = 0) -> float:
	var b = _m._board
	if not is_instance_valid(b):
		return 0.0
	# format 37 公开事件：cell 是出手/来源格（caster），target_cell 才是目标格；
	# 篮球落点以 target_cell 为权威（与 format 27 attack_events.target_cell 保真一致）。
	var target_cell := _resolve_landing_cell(event, b)
	if target_cell == Vector2i(-1, -1):
		return 0.0
	var to_global: Vector2 = b.cell_global_center(target_cell)
	var rect: Rect2 = b.cell_global_rect(target_cell)
	var size := rect.size.x if rect.size.x > 0.0 else 64.0
	var from_global := _launch_point(b, str(event.get("caster_id", "")), to_global)
	if from_global == Vector2.ZERO:
		from_global = to_global + Vector2(0.0, size * 1.4)
	var immune: Array = []
	for entry in _pending_shots:
		if str(entry.get("attacker_id", "")) == str(event.get("caster_id", "")) \
			and str(entry.get("target_id", "")) == str(event.get("target_id", "")) \
			and bool(entry.get("hit", false)) == hit:
			var raw = entry.get("immune", [])
			immune = (raw as Array).duplicate() if raw is Array else []
			break
	var on_impact := Callable()
	if hit:
		on_impact = _make_impact(b, event, to_global, size, immune)
	var fx = FX.new()
	b.add_fx(fx)
	fx.play(b, from_global, to_global, size, hit, visual_seed, on_impact)
	return fx.duration()


## 入网帧统一落点：复用普攻 _impact（受击红闪 / 伤害数字 / HP 写入与视图释放）。
func _make_impact(b, event: Dictionary, to_global: Vector2, size: float, immune: Array) -> Callable:
	var target_id := str(event.get("target_id", ""))
	var target_hp := int(event.get("target_hp", -1))
	var damage := int(event.get("damage", 0))
	var death := target_hp == 0
	return func() -> void:
		if not is_instance_valid(b) or target_id == "":
			return
		UnitAttackFx._impact(b, target_id, to_global, damage, size, target_hp,
			death, 0, false, immune)


## 落点解析（纯表现层兜底，不改公开事件）。解析顺序 target_cell → cell → unit_cell(target_id)
## 由 test_three_point_visual 锁定：target_cell 是契约落点（format 37 目标格）；cell 在事件里本是
## 出手/来源格（caster），仅当 target_cell 缺失或为畸形哨兵时，作为旧夹具/旧事件的原点退化，
## 并非契约落点；再之后才回退目标单位实时格；三者都无效返回哨兵 (-1,-1)。
func _resolve_landing_cell(event: Dictionary, b) -> Vector2i:
	var cell := _public_cell(event.get("target_cell"))
	if cell != Vector2i(-1, -1):
		return cell
	cell = _public_cell(event.get("cell"))
	if cell != Vector2i(-1, -1):
		return cell
	if b != null and b.has_method("unit_cell"):
		return b.unit_cell(str(event.get("target_id", "")))
	return Vector2i(-1, -1)


func _launch_point(b, attacker_id: String, target_global: Vector2) -> Vector2:
	if attacker_id == "" or not b.has_method("unit_global_center"):
		return Vector2.ZERO
	var center: Vector2 = b.unit_global_center(attacker_id)
	if center == Vector2.ZERO:
		return Vector2.ZERO
	if b.has_method("unit_edge_point"):
		return b.unit_edge_point(attacker_id, target_global - center)
	return center


func _event_key(index: int, event: Dictionary) -> String:
	return "%d|%s|%s|%s|%s|%s|%s|%.2f|%.2f" % [
		index,
		str(event.get("type", "")),
		str(event.get("caster_id", "")),
		str(event.get("target_id", "")),
		str(event.get("cell")),
		str(event.get("hit", "")),
		str(event.get("buffed", "")),
		float(event.get("chance", 0.0)),
		float(event.get("roll", 0.0)),
	]


## 公开格子：本地 Vector2i / 快照 [col,row] / {col,row}；哨兵 (-1,-1) 表示未指定。
func _public_cell(raw) -> Vector2i:
	if typeof(raw) == TYPE_VECTOR2I:
		return raw
	if raw is Array and (raw as Array).size() >= 2:
		return Vector2i(int(raw[0]), int(raw[1]))
	if typeof(raw) == TYPE_DICTIONARY:
		return Vector2i(int(raw.get("col", -1)), int(raw.get("row", -1)))
	return Vector2i(-1, -1)
