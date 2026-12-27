extends RefCounted

## 抛硬币表现调度：只读权威状态的公开 coinflip_seq / coinflip_events[]，
## 按新事件逐条入队到战斗表现队列（与攻击/技能同一队列串行、全锁共用、每条独立 1.000s）。
## 客机不本地判定、不预测、不回滚；每条事件的内容（正反面 / 倍率 / 伤害前后）都来自公开快照。
## 按「索引 + 内容」去重：全量累积快照重投不重播；seq 回退（重赛/新局）清计数。
## 形变目标（掷骰方卵神令牌）：coin_flip_out → source_id（攻击方）/ coin_flip_in → target_id（受击方），
## 缺省按 type 回退 caster_id；按公开事件多重乘方向判 grow/shrink（1:1 / 非法不形变），
## 不按正/反分色、不按星级/倍率数值分档。纯表现层：无新命令 / 快照字段 / 隐藏信息。

const FX := preload("res://scripts/board/coin_flip_fx.gd")
const ART := preload("res://scripts/art/coin_flip_art.gd")

var _m = null
var _enqueue: Callable
var _last_seq := 0
var _seen: Dictionary = {}


func setup(main, enqueue: Callable) -> void:
	_m = main
	_enqueue = enqueue


func reset() -> void:
	_last_seq = 0
	_seen.clear()


## 掷骰方（形变落点）单位 id：out → 攻击方 source；in → 受击方 target；缺省按 type 回退 caster_id。
static func morph_unit_id_for(event: Dictionary) -> String:
	var type := str(event.get("type", ""))
	var caster := str(event.get("caster_id", ""))
	if type == "coin_flip_out":
		var source := str(event.get("source_id", ""))
		return source if source != "" else caster
	if type == "coin_flip_in":
		var target := str(event.get("target_id", ""))
		return target if target != "" else caster
	return caster


## 铜钱起飞方向上的「对方」单位 id（只用于取掷骰方令牌边缘朝向；不改落点 / 规则）。
## out → target_id（被攻击方）；in → source_id（攻击来源）；缺省空串。
static func morph_other_id_for(event: Dictionary) -> String:
	var type := str(event.get("type", ""))
	if type == "coin_flip_out":
		return str(event.get("target_id", ""))
	if type == "coin_flip_in":
		return str(event.get("source_id", ""))
	return ""


## 由 main_state_sync.sync_all() 调用（本地/房主/客机同一路径）；seq 未增长即返回。
func check(state) -> void:
	if state == null:
		return
	var raw_seq = state.get("coinflip_seq")
	var seq := int(raw_seq) if raw_seq != null else 0
	if seq <= _last_seq:
		# 重赛 / 新局把 seq 归零：同步回退计数，下一局事件才不会被吞。
		if seq < _last_seq:
			reset()
		return
	_last_seq = seq
	var raw_events = state.get("coinflip_events")
	var events: Array = raw_events if typeof(raw_events) == TYPE_ARRAY else []
	# 事件类型只接受两种主动/被动抛币；无事件/无板时静默跳过、不锁输入。
	for i in events.size():
		var event = events[i]
		if typeof(event) != TYPE_DICTIONARY:
			continue
		var type := str(event.get("type", ""))
		if type != "coin_flip_out" and type != "coin_flip_in":
			continue
		var key := _event_key(i, event)
		if _seen.has(key):
			continue
		_seen[key] = true
		on_event(event)


## 单条公开事件 → 入队一枚铜钱动画；estimate 与 FX 时长一致（1.000s，超时兜底由队列负责）。
func on_event(event: Dictionary) -> void:
	var board = _m._board if _m != null else null
	if not is_instance_valid(board):
		return
	var result := str(event.get("result", "heads"))
	if result != "heads" and result != "tails":
		result = "heads"
	var num := int(event.get("multiplier_num", 1))
	var den := int(event.get("multiplier_den", 1))
	var mult := ART.multiplier_text(num, den)
	var morph_id := morph_unit_id_for(event)
	var caster_id := str(event.get("caster_id", ""))
	var ref_id := caster_id if caster_id != "" else morph_id
	var cell := _public_cell(event.get("cell"))
	if cell == Vector2i(-1, -1):
		cell = _board().unit_cell(ref_id)
	if cell == Vector2i(-1, -1):
		cell = Vector2i(3, 6)
	var opts := {
		"morph_unit_id": morph_id,
		"morph_kind": FX.morph_kind_for(num, den),
		"num": num,
		"den": den,
	}
	var play := func() -> float:
		return _play_event(event, cell, result, mult, opts)
	if _enqueue.is_valid():
		_enqueue.call("coin_flip", play, FX.DURATION)


## 真正启动一枚铜钱：起飞点 = 掷骰方令牌边缘；落点 = 对方单位格心（缺省回落事件格心）。
## 落点不压在掷骰方令牌上，保证令牌形变（蛋裂金 / 石凝灰）可完整看见。
func _play_event(
	event: Dictionary, fallback_cell: Vector2i, result: String, mult: String, opts: Dictionary
) -> float:
	var b = _board()
	if not is_instance_valid(b):
		return 0.0
	var landing_cell := landing_cell_for(b, event, fallback_cell)
	var landing_global: Vector2 = b.cell_global_center(landing_cell)
	var rect: Rect2 = b.cell_global_rect(landing_cell)
	var size := rect.size.x if rect.size.x > 0.0 else 72.0
	var from_global := _launch_point(b, event, landing_global)
	var fx = FX.new()
	b.add_fx(fx)
	fx.play(b, landing_global, size, result, mult, from_global, opts)
	return fx.duration()


## 铜钱落点：对方单位（out→target_id / in→source_id）所在格；缺失时回落公开事件格。
static func landing_cell_for(b, event: Dictionary, fallback_cell: Vector2i) -> Vector2i:
	var roller_id := morph_unit_id_for(event)
	var other_id := morph_other_id_for(event)
	if other_id != "" and other_id != roller_id and b != null and b.has_method("unit_cell"):
		var other_cell: Vector2i = b.unit_cell(other_id)
		if other_cell != Vector2i(-1, -1):
			return other_cell
	return fallback_cell


## 起飞点：优先 board.unit_edge_point(掷骰方, 朝对方方向)；无该入口时回落单位中心 / 无起点。
func _launch_point(b, event: Dictionary, landing_global: Vector2) -> Vector2:
	var roller_id := morph_unit_id_for(event)
	if roller_id == "" or not b.has_method("unit_global_center"):
		return Vector2(-1.0, -1.0)
	var roller_center: Vector2 = b.unit_global_center(roller_id)
	if roller_center == Vector2.ZERO:
		return Vector2(-1.0, -1.0)
	if not b.has_method("unit_edge_point"):
		return roller_center
	var dir := Vector2.ZERO
	var other_id := morph_other_id_for(event)
	if other_id != "" and b.has_method("unit_global_center"):
		var other_center: Vector2 = b.unit_global_center(other_id)
		if other_center != Vector2.ZERO:
			dir = other_center - roller_center
	if dir == Vector2.ZERO:
		dir = landing_global - roller_center
	if dir == Vector2.ZERO:
		return roller_center
	return b.unit_edge_point(roller_id, dir)


func _board():
	return _m._board if _m != null else null


## 去重键含索引与事件内容、不含 seq：全量累积快照重投不会重播；
## 同局不同索引的相同结果（同格同倍率）仍各自播放。
func _event_key(index: int, event: Dictionary) -> String:
	return "%d|%s|%s|%s|%s|%s|%s|%d|%d|%d|%d" % [
		index,
		str(event.get("type", "")),
		str(event.get("caster_id", "")),
		str(event.get("source_id", "")),
		str(event.get("target_id", "")),
		str(event.get("result", "")),
		str(event.get("cell")),
		int(event.get("multiplier_num", 1)),
		int(event.get("multiplier_den", 1)),
		int(event.get("damage_before", 0)),
		int(event.get("damage_after", 0)),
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
