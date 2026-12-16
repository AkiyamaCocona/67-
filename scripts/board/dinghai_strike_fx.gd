extends Control

## 定海神针普攻表现（纯视图）：棋子微微腾空 -> 金箍棒高举指向天上（远端更粗）
## -> 弧线砸向目标格（棒身由短变长、由斜指天上变水平）-> 命中帧回调伤害/受击
## -> 收势。地面影子与冲击波在 dinghai_strike_ground_fx.gd（棋子视图之下）。
## 纯表现：不读规则、不改状态；由 unit_attack_fx.gd 创建，返回值即表现总时长。

const ROD_ART := preload("res://scripts/art/dinghai_rod_art.gd")
const BURST_ART := preload("res://scripts/art/dinghai_strike_burst_art.gd")
const GROUND_FX_SCRIPT := preload("res://scripts/board/dinghai_strike_ground_fx.gd")

const CHARGE_TIME := 0.08
const RISE_TIME := 0.14
const RISE_END := 0.22
const HIT_TIME := 0.32
const RECOVER_START := 0.40
const RETRACT_END := 0.58
const TOTAL_TIME := 0.60

const SKY_LEN_RATIO := 0.62
const BASE_OFFSET_RATIO := 0.16
const HAND_UP_RATIO := 0.06
const LIFT_RATIO := 0.46
const LEAN_RATIO := 0.12
const TRAIL_FADE := 0.20

var _board = null
var _elapsed := 0.0
var _active := false
var _impact_fired := false
var _impact_cb := Callable()
var _attacker_id := ""
var _attacker_view = null
var _attacker_base_pos := Vector2.ZERO
var _base_center := Vector2.ZERO
var _target_local := Vector2.ZERO
var _token := 64.0
var _dir := Vector2.RIGHT
var _ground = null
var _pose: Dictionary = {}
var _trail: Array = []
var _last_sample_time := -1.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = 6
	set_process(false)


## 启动表现；坐标均为棋盘本地坐标。impact_cb 在命中帧调用一次（更新 HP/受击）。
func play(
	board, attacker_id: String, attacker_view, base_center: Vector2,
	target_local: Vector2, token: float, direction: Vector2, impact_cb: Callable
) -> void:
	_board = board
	_attacker_id = attacker_id
	_attacker_view = attacker_view
	_attacker_base_pos = attacker_view.position
	_base_center = base_center
	_target_local = target_local
	_token = maxf(16.0, token)
	_dir = direction.normalized() if direction.length() > 0.001 else Vector2.RIGHT
	_impact_cb = impact_cb
	_elapsed = 0.0
	_last_sample_time = -1.0
	_impact_fired = false
	_active = true
	_trail.clear()
	if _board != null:
		_ground = GROUND_FX_SCRIPT.new()
		_ground.name = "DinghaiGroundFX"
		_board.add_ground_fx(_ground)
	_apply_frame()
	set_process(true)


func _process(delta: float) -> void:
	if not _active:
		return
	_elapsed += delta
	if not _impact_fired and _elapsed >= HIT_TIME:
		_impact_fired = true
		if _impact_cb.is_valid():
			_impact_cb.call()
	if _elapsed >= TOTAL_TIME:
		_finish()
		return
	_apply_frame()


## 重赛/返回大厅：立即恢复棋子视图并清理，不再触发命中回调。
func cancel_play() -> void:
	if not _active:
		return
	_active = false
	_impact_cb = Callable()
	_restore_attacker()
	_free_ground()
	set_process(false)
	queue_free()


func _finish() -> void:
	_active = false
	_restore_attacker()
	_free_ground()
	set_process(false)
	queue_free()


func _restore_attacker() -> void:
	if is_instance_valid(_attacker_view):
		_attacker_view.position = _attacker_base_pos
	if _board != null and is_instance_valid(_board) and _board.has_method("end_unit_animation"):
		_board.end_unit_animation(_attacker_id)


func _free_ground() -> void:
	if is_instance_valid(_ground):
		_ground.queue_free()
	_ground = null


func _apply_frame() -> void:
	if is_instance_valid(_attacker_view):
		_attacker_view.position = _attacker_base_pos + piece_offset(_elapsed, _token, _dir)
	_pose = rod_pose(_elapsed, _base_center, _target_local, _token, _dir)
	_sample_trail()
	if is_instance_valid(_ground):
		var w_avg := (float(_pose.get("w_base", 3.0)) + float(_pose.get("w_tip", 4.0))) * 0.5
		_ground.sync_state(
			_elapsed, _base_center, _target_local, _token, _dir,
			_pose.get("base", Vector2.ZERO), _pose.get("tip", Vector2.ZERO), w_avg,
			float(_pose.get("alpha", 0.0)), float(_pose.get("height", 0.0)),
			float(_pose.get("lift", 0.0))
		)
	queue_redraw()


func _sample_trail() -> void:
	if _elapsed < CHARGE_TIME - 0.01 or _elapsed > HIT_TIME + 0.05:
		return
	if _last_sample_time >= 0.0 and _elapsed - _last_sample_time < 0.010:
		return
	_last_sample_time = _elapsed
	_trail.append({
		"base": _pose.get("base", Vector2.ZERO),
		"tip": _pose.get("tip", Vector2.ZERO),
		"w_base": float(_pose.get("w_base", 3.0)),
		"w_tip": float(_pose.get("w_tip", 4.0)),
	})
	if _trail.size() > 14:
		_trail.pop_front()


func _draw() -> void:
	if _elapsed <= 0.0:
		return
	var fade := clampf(1.0 - maxf(0.0, _elapsed - HIT_TIME) / TRAIL_FADE, 0.0, 1.0)
	BURST_ART.draw_trail(self, _trail, _token, fade)
	if _elapsed >= RISE_END and _elapsed <= HIT_TIME + 0.03:
		var p := clampf((_elapsed - RISE_END) / (HIT_TIME - RISE_END), 0.0, 1.0)
		BURST_ART.draw_speed_lines(self, _pose, _token, p)
	if float(_pose.get("alpha", 0.0)) > 0.001:
		ROD_ART.draw_rod(
			self, _pose.get("base", Vector2.ZERO), _pose.get("tip", Vector2.ZERO),
			float(_pose.get("w_base", 3.0)), float(_pose.get("w_tip", 4.0)),
			float(_pose.get("alpha", 0.0)), float(_pose.get("glow", 0.0)), true
		)
	if _elapsed >= HIT_TIME:
		BURST_ART.draw_burst(self, _target_local, _token, _elapsed - HIT_TIME)


## 棋子腾空偏移（棋盘本地坐标）：起势微蹲 -> 腾空 -> 下砸速降 -> 落地回弹。
static func piece_offset(t: float, token: float, dir: Vector2) -> Vector2:
	if t <= 0.0:
		return Vector2.ZERO
	if t < CHARGE_TIME:
		var p := t / CHARGE_TIME
		return Vector2(0.0, token * 0.05 * sin(p * PI))
	if t < RISE_END:
		var p := clampf((t - CHARGE_TIME) / RISE_TIME, 0.0, 1.0)
		return _lift_peak(token, dir) * (1.0 - pow(1.0 - p, 2.0))
	if t < HIT_TIME:
		var p := clampf((t - RISE_END) / (HIT_TIME - RISE_END), 0.0, 1.0)
		return _lift_peak(token, dir) * (1.0 - p * p)
	if t < RECOVER_START:
		var p := clampf((t - HIT_TIME) / (RECOVER_START - HIT_TIME), 0.0, 1.0)
		return Vector2(0.0, token * 0.045 * sin(p * PI))
	return Vector2.ZERO


static func _lift_peak(token: float, dir: Vector2) -> Vector2:
	return Vector2(0.0, -token * LIFT_RATIO) + dir * (token * LEAN_RATIO)


## 某一时刻的金箍棒姿态与显示参数（纯函数，供绘制与单测）。
## base/tip 为两端中心，w_base/w_tip 为半宽（天上远端更粗），alpha/glow/height/lift 为表现权重。
static func rod_pose(
	t: float, base_center: Vector2, target_local: Vector2, token: float, direction: Vector2
) -> Dictionary:
	var dir := direction.normalized() if direction.length() > 0.001 else Vector2.RIGHT
	var off := piece_offset(t, token, dir)
	var hand := base_center + off + dir * (token * BASE_OFFSET_RATIO) \
		+ Vector2(0.0, -token * HAND_UP_RATIO)
	var sky_dir := Vector2(-dir.x * 0.18, -1.0).normalized()
	var sky_len := token * SKY_LEN_RATIO
	var lift_norm := clampf(off.length() / (token * 0.50), 0.0, 1.0)
	var pose := {
		"base": hand, "tip": hand + sky_dir * sky_len,
		"w_base": token * 0.075, "w_tip": token * 0.16,
		"alpha": 1.0, "glow": 0.3, "height": 1.0, "lift": lift_norm,
	}
	if t <= 0.0:
		pose["alpha"] = 0.0
	elif t < RISE_END:
		pose = _pose_ready(t, hand, sky_dir, token, pose)
	elif t < HIT_TIME:
		pose = _pose_slam(t, base_center, target_local, token, dir, sky_dir, sky_len, pose)
	elif t <= RECOVER_START:
		pose = _pose_hold(t, base_center, target_local, token, dir, pose)
	else:
		pose = _pose_retract(t, base_center, target_local, token, dir, pose)
	return pose


static func _pose_ready(
	t: float, hand: Vector2, sky_dir: Vector2, token: float, pose: Dictionary
) -> Dictionary:
	var p := clampf(t / RISE_END, 0.0, 1.0)
	var grow := clampf((t - 0.015) / 0.10, 0.0, 1.0)
	pose["tip"] = hand + sky_dir * token * lerpf(0.28, SKY_LEN_RATIO, grow)
	pose["w_base"] = token * lerpf(0.062, 0.075, p)
	pose["w_tip"] = token * lerpf(0.10, 0.16, grow)
	pose["alpha"] = clampf(t / 0.05, 0.0, 1.0)
	pose["glow"] = 0.25 + 0.45 * p
	return pose


static func _pose_slam(
	t: float, base_center: Vector2, target_local: Vector2, token: float,
	dir: Vector2, sky_dir: Vector2, sky_len: float, pose: Dictionary
) -> Dictionary:
	var p := clampf((t - RISE_END) / (HIT_TIME - RISE_END), 0.0, 1.0)
	var pe := p * p
	var rise_hand := base_center + _lift_peak(token, dir) \
		+ dir * (token * BASE_OFFSET_RATIO) + Vector2(0.0, -token * HAND_UP_RATIO)
	var sky_start := rise_hand + sky_dir * sky_len
	var ctrl := (sky_start + target_local) * 0.5 + Vector2(0.0, -token * 0.72)
	pose["tip"] = _bezier(sky_start, ctrl, target_local, pe)
	pose["w_base"] = token * lerpf(0.075, 0.082, pe)
	pose["w_tip"] = token * lerpf(0.16, 0.088, pe)
	pose["alpha"] = 1.0
	pose["glow"] = lerpf(0.75, 1.15, pe)
	pose["height"] = 1.0 - pe
	return pose


static func _pose_hold(
	t: float, base_center: Vector2, target_local: Vector2, token: float,
	dir: Vector2, pose: Dictionary
) -> Dictionary:
	pose["base"] = base_center + dir * (token * BASE_OFFSET_RATIO) \
		+ Vector2(0.0, -token * HAND_UP_RATIO)
	pose["tip"] = target_local
	pose["w_base"] = token * 0.082
	pose["w_tip"] = token * 0.088
	pose["alpha"] = 1.0
	pose["glow"] = 0.65 - 0.25 * (t - HIT_TIME) / (RECOVER_START - HIT_TIME)
	pose["height"] = 0.0
	pose["lift"] = 0.0
	return pose


static func _pose_retract(
	t: float, base_center: Vector2, target_local: Vector2, token: float,
	dir: Vector2, pose: Dictionary
) -> Dictionary:
	var p := clampf((t - RECOVER_START) / (RETRACT_END - RECOVER_START), 0.0, 1.0)
	var hand_end := base_center + dir * (token * BASE_OFFSET_RATIO) \
		+ Vector2(0.0, -token * HAND_UP_RATIO)
	pose["base"] = hand_end
	pose["tip"] = target_local.lerp(hand_end, p * p * (3.0 - 2.0 * p))
	var shrink := 1.0 - 0.35 * p
	pose["w_base"] = token * 0.082 * shrink
	pose["w_tip"] = token * 0.088 * shrink
	pose["alpha"] = clampf(1.0 - p, 0.0, 1.0)
	pose["glow"] = 0.4 * (1.0 - p)
	pose["height"] = 0.0
	pose["lift"] = 0.0
	return pose


static func _bezier(a: Vector2, control: Vector2, b: Vector2, t: float) -> Vector2:
	var inv := 1.0 - t
	return a * inv * inv + control * 2.0 * inv * t + b * t * t
