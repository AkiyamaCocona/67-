extends Control

## 身外化身单条表现：召唤 / 移动 / 消散三种 FX 节点。
## 由 shenwai_visuals 在公开事件到达时 new → configure → 挂到 board 的
## TileEffects（z 1000）层；进程驱动、到时自释放，纯表现不改任何状态。

const ART := preload("res://scripts/art/shenwai_art.gd")

const KIND_SUMMON := "shenwai_summon"
const KIND_MOVE := "shenwai_move"
const KIND_DISPEL := "shenwai_dispel"

var _kind := ""
var _t := 0.0
var _duration := 0.0
var _caster := Vector2.ZERO
var _points: Array = []
var _font: Font
var _advance_only := false


func configure(kind: String, caster: Vector2, points: Array, font: Font) -> void:
	_kind = kind
	_caster = caster
	_points = points.duplicate()
	_font = font
	match kind:
		KIND_SUMMON:
			_duration = ART.SUMMON_DURATION
		KIND_MOVE:
			_duration = ART.MOVE_DURATION
		KIND_DISPEL:
			_duration = ART.DISPEL_DURATION
		_:
			_duration = 0.0
	# 覆盖整块棋盘层，才能跨格画金光 / 残影；不拦截鼠标。
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## 入队时调用：返回表现时长（estimate 由控制器另给），启动进程。
func play() -> float:
	set_process(_duration > 0.0 and not _advance_only)
	return _duration


## 供单测逐帧推进：不自动释放，便于断言中段时间线。
func advance(dt: float) -> void:
	_advance_only = true
	set_process(false)
	_step(dt)


## 重赛 / 返回大厅：board.clear_attack_fx() 逐层调用本方法静默回收。
func cancel_play() -> void:
	set_process(false)
	queue_free()


func duration() -> float:
	return _duration


func elapsed() -> float:
	return _t


func is_finished() -> bool:
	return _t >= _duration


func _process(delta: float) -> void:
	_step(delta)


func _step(delta: float) -> void:
	_t = minf(_t + maxf(0.0, delta), _duration)
	queue_redraw()
	if not _advance_only and _t >= _duration:
		queue_free()


func _draw() -> void:
	match _kind:
		KIND_SUMMON:
			ART.draw_summon(self, _t, _caster, _points, _font)
		KIND_MOVE:
			if _points.size() >= 2:
				ART.draw_move(self, _t, _points[0], _points[1])
		KIND_DISPEL:
			if not _points.is_empty():
				ART.draw_dispel(self, _t, _points[0])
