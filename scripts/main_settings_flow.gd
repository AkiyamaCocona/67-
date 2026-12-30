extends RefCounted

## 设置浮层开关与离开对局：ESC 开关、打开前收掉其它操作层、退出与返回大厅。
## 由 main.gd 持有；借用它的浮层、回合流程与棋盘。

const LOADING_OVERLAY_SCRIPT := preload("res://scripts/ui/match_loading_overlay.gd")

var _m = null


## main 是 main.gd 实例。
func setup(main) -> void:
	_m = main


func toggle() -> void:
	if _m._settings.is_open():
		_m._settings.close()
	else:
		open()


func open() -> void:
	if _m._settings.is_open():
		return
	_m._hide_piece_info()
	_m._hide_ground_treasure_info(true)
	_m._cancel_skill_targeting()
	_m._cancel_attack_gesture()
	_m._close_skill_menu(false)
	_m._sync_sell_shovel()
	_m._finish_entrance()
	_m._settings.open()


func on_quit_pressed() -> void:
	_m._finish_entrance()
	_m.get_tree().quit()


func return_to_lobby() -> void:
	_m._cancel_attack_gesture()
	_m._cancel_result_wait()
	_m._last_attack_duration = 0.0
	_m._combat_visuals.reset()
	_m._rematch_in_progress = false
	if is_instance_valid(_m._result_view):
		_m._result_view.hide_result()
	_m._finish_entrance()
	if _m._online:
		_m._online_session.leave_to_lobby()
		return
	var tree = _m.get_tree()
	if tree == null:
		return
	# 先取消任何加载中的加载层，避免切换大厅时与新场景竞争 current_scene。
	LOADING_OVERLAY_SCRIPT.cancel_active(tree, "return_to_lobby")
	tree.change_scene_to_file(_m.LOBBY_SCENE)
