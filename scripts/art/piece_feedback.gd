extends RefCounted

## 棋子受击/增益动画状态机（普通棋子与英雄共用，纯表现）。
## 由 PieceView / HeroPieceView 持有；视图用只读属性委托 hit_flash / _hit_time 等，
## 测试与绘制仍从视图读取，接口不变。

const HIT_FEEDBACK := preload("res://scripts/art/hit_feedback.gd")
const BUFF_FEEDBACK := preload("res://scripts/art/buff_feedback.gd")

var hit_flash := 0.0
var hit_time := -1.0
var hit_intensity := 1.0
var buff_time := -1.0
var buff_intensity := 1.0
var _hit_applied := Vector2.ZERO


func is_animating() -> bool:
	return hit_time >= 0.0 or buff_time >= 0.0


## 开始一次受击；intensity 由伤害占最大生命比例决定。
func play_hit(intensity: float) -> void:
	hit_intensity = clampf(intensity, HIT_FEEDBACK.INTENSITY_MIN, HIT_FEEDBACK.INTENSITY_MAX)
	hit_flash = 1.0
	hit_time = 0.0


## 开始一次增益；gain 为本次总加成点。
func play_buff(gain: int) -> void:
	buff_intensity = BUFF_FEEDBACK.intensity_for(gain)
	buff_time = 0.0


## 逐帧推进增益动画，播完自动归零。
func advance_buff(delta: float) -> void:
	buff_time += delta
	if buff_time >= BUFF_FEEDBACK.duration(buff_intensity):
		buff_time = -1.0


## 逐帧衰减红闪与抖动；抖动以增量方式写进 view.position，布局若中途改位也能正确收尾。
func advance_hit(view: Control, delta: float) -> void:
	hit_time += delta
	hit_flash = HIT_FEEDBACK.flash_at(hit_time, hit_intensity)
	var offset := HIT_FEEDBACK.shake_at(hit_time, minf(view.size.x, view.size.y), hit_intensity)
	view.position += offset - _hit_applied
	_hit_applied = offset
	if hit_time >= HIT_FEEDBACK.flash_time(hit_intensity):
		finish_hit(view)


## 立即结束受击动画并把抖动偏移归位。
func finish_hit(view: Control) -> void:
	if hit_time < 0.0:
		return
	view.position -= _hit_applied
	_hit_applied = Vector2.ZERO
	hit_time = -1.0
	hit_flash = 0.0
