extends RefCounted

## 技能菜单的入场/退场动画、帧驱动与「按住进入瞄准」计时。
## 由 hero_skill_menu.gd 持有；只操作它的控件与 tween，不改对局状态。

const ROWS := preload("res://scripts/ui/hero_skill_menu_rows.gd")
## 与攻击长按一致：按住 0.2 秒即拉出箭头。
const HOLD_SECONDS := 0.2

var reveal := 0.0
var anim_time := 0.0
var row_tweens: Array = []

var _hold_index := -1
var _hold_elapsed := 0.0
var _reveal_tween: Tween


func play_show(
	owner,
	connector: Control,
	panel_view: Panel,
	rows: Array,
	side: String,
	ui: float,
	set_reveal: Callable
) -> void:
	var dir := 1.0 if side == "right" else -1.0
	reveal = 0.0
	connector.set_reveal(0.0)
	panel_view.play_enter(side, ui)

	_reveal_tween = owner.create_tween()
	_reveal_tween.tween_method(set_reveal, 0.0, 1.0, 0.26) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	row_tweens.clear()
	for i in rows.size():
		var row = rows[i]
		var tween: Tween = row.play_entrance(0.06 + float(i) * 0.055, dir * -16.0 * ui)
		row_tweens.append(tween)


func play_hide(
	owner,
	panel_view: Panel,
	side: String,
	ui: float,
	set_reveal: Callable,
	on_done: Callable
) -> void:
	_reveal_tween = owner.create_tween()
	_reveal_tween.tween_method(set_reveal, reveal, 0.0, 0.14) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	panel_view.play_exit(side, ui, on_done)


func show_rows_instant(rows: Array) -> void:
	ROWS.show_instant(rows)


## 打开/关闭菜单时清掉长按计时。
func reset_hold() -> void:
	_hold_index = -1
	_hold_elapsed = 0.0


func down(index: int) -> void:
	_hold_index = index
	_hold_elapsed = 0.0


func up(index: int) -> void:
	if _hold_index == index:
		_hold_index = -1
		_hold_elapsed = 0.0


## 每帧推进：边框动效时间、连接线呼吸与长按计时。
func tick(owner, delta: float, connector: Control) -> void:
	anim_time += delta
	if is_instance_valid(connector):
		connector.set_time(anim_time)
	_tick_hold(owner, delta)


## 阈值到点：确认左键仍按着才触发，避免刚好在阈值前松开被误判。
func _tick_hold(owner, delta: float) -> void:
	if _hold_index < 0:
		return
	_hold_elapsed += delta
	if _hold_elapsed < HOLD_SECONDS:
		return
	var index := _hold_index
	_hold_index = -1
	_hold_elapsed = 0.0
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		return
	owner._on_row_held(index)


func kill_tweens() -> void:
	if is_instance_valid(_reveal_tween) and _reveal_tween.is_valid():
		_reveal_tween.kill()
	for tween in row_tweens:
		if is_instance_valid(tween) and tween.is_valid():
			tween.kill()
	row_tweens.clear()
