extends RefCounted

## 盘面样式切换与入场动画：样式索引、主题文字、棋盘淡入淡出。
## 由 main.gd 持有；样式按钮与键盘 B 都走这里。

var _m = null


## main 是 main.gd 实例。
func setup(main) -> void:
	_m = main


func set_board_style(index: int, animate := true) -> void:
	index = wrapi(index, 0, _m.BOARD_STYLES.size())
	if index == _m._style_index:
		return
	_m._style_index = index
	_m._settings.update_style_buttons(_m._style_index)

	if not animate:
		_m._board.set_style(_m._style_index)
		_m._layout()
		return

	_m._finish_entrance()
	if is_instance_valid(_m._style_tween) and _m._style_tween.is_valid():
		_m._style_tween.kill()

	_m._style_tween = _m.create_tween()
	_m._style_tween.tween_property(_m._board, "modulate:a", 0.0, 0.10) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_m._style_tween.tween_callback(apply_style_change)
	_m._style_tween.tween_property(_m._board, "modulate:a", 1.0, 0.24) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func apply_style_change() -> void:
	_m._board.set_style(_m._style_index)
	_m._layout()
	_m._board.pivot_offset = _m._board.size * 0.5
	_m._board.scale = Vector2(0.986, 0.986)
	if is_instance_valid(_m._scale_tween) and _m._scale_tween.is_valid():
		_m._scale_tween.kill()
	_m._scale_tween = _m.create_tween()
	_m._scale_tween.tween_property(_m._board, "scale", Vector2.ONE, 0.34) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func play_entrance() -> void:
	_m._board.scale = Vector2(0.972, 0.972)
	_m._board.pivot_offset = _m._board.size * 0.5

	_m._entrance_tween = _m.create_tween().set_parallel(true)
	_m._entrance_tween.tween_property(_m._board, "modulate:a", 1.0, 0.55) \
		.set_delay(0.04).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_m._entrance_tween.tween_property(_m._board, "scale", Vector2.ONE, 0.82) \
		.set_delay(0.04).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_m._entrance_tween.tween_property(_m._left_group, "modulate:a", 1.0, 0.72) \
		.set_delay(0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_m._entrance_tween.tween_property(_m._right_group, "modulate:a", 1.0, 0.72) \
		.set_delay(0.30).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_m._entrance_tween.tween_property(_m._hint_group, "modulate:a", 1.0, 0.55) \
		.set_delay(0.58).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func finish_entrance() -> void:
	if is_instance_valid(_m._entrance_tween) and _m._entrance_tween.is_valid():
		_m._entrance_tween.kill()
	_m._board.modulate.a = 1.0
	_m._board.scale = Vector2.ONE
	_m._left_group.modulate.a = 1.0
	_m._right_group.modulate.a = 1.0
	_m._hint_group.modulate.a = 1.0
	if is_instance_valid(_m._shop):
		_m._shop.finish_entrance()
	if is_instance_valid(_m._bench):
		_m._bench.finish_entrance()
	if is_instance_valid(_m._gold_purse):
		_m._gold_purse.finish_entrance()


## 加载页路径专用：墨迹盖满后在遮罩下把主场景复位到与直载一致的入场起始态并启动入场。
## 先在 finish_entrance 预热（α=1 真实渲染过）之后调用；直载同步路径仍只调 play_entrance()。
func restart_entrance() -> void:
	if not is_instance_valid(_m._board) or not is_instance_valid(_m._left_group) \
		or not is_instance_valid(_m._right_group) or not is_instance_valid(_m._hint_group):
		return
	if is_instance_valid(_m._entrance_tween) and _m._entrance_tween.is_valid():
		_m._entrance_tween.kill()
	_m._board.modulate.a = 0.0
	_m._left_group.modulate.a = 0.0
	_m._right_group.modulate.a = 0.0
	_m._hint_group.modulate.a = 0.0
	play_entrance()
	if is_instance_valid(_m._shop):
		_m._shop.play_entrance()
	if is_instance_valid(_m._bench):
		_m._bench.play_entrance()
	if is_instance_valid(_m._gold_purse):
		_m._gold_purse.play_entrance()
