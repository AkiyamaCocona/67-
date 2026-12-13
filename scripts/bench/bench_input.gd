extends RefCounted

## 备战席点击区的输入分发：左键按下/拖拽开始、右键宝箱、锁格解锁。
## 由 bench_view.gd 的 _on_slot_input 转发；只发信号，不改对局状态。


static func on_slot_input(view, event: InputEvent, index: int) -> void:
	if not (event is InputEventMouseButton):
		return
	if event.button_index == MOUSE_BUTTON_RIGHT:
		if event.pressed and view.bench_is_chest(index):
			view.chest_pressed.emit(index)
			view.accept_event()
		return
	if event.button_index != MOUSE_BUTTON_LEFT or not event.pressed:
		return
	if view._locked_flags[index]:
		view.locked_slot_pressed.emit(index)
		view.accept_event()
		return
	if view.bench_is_chest(index):
		# 左键提示走右键；同时开始拖拽（可拖到其他空格）。仍然消费输入，避免穿透到棋盘。
		view.chest_left_pressed.emit(index)
		view.chest_drag_started.emit(index)
		view.accept_event()
		return
	var piece_id: String = view.bench_piece(index)
	if piece_id == "":
		view.slot_pressed.emit(index)
		return
	view.drag_started.emit(index, piece_id)
	view.accept_event()
