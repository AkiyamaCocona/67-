extends RefCounted

## 三处宣纸悬停介绍栏（UiLayers.HOVER_HINT = 3620）的公共门禁。
## 唯一弹框条件 = 纯鼠标悬停观察：左键按住 / 操作态 / 表现锁 / 待处理态一律禁弹；
## 门禁转回 true 后不自动重弹，须移开再移回产生新的悬停信号。
## 只读视图与公开状态，不拦截输入；主机与客机本地表现一致。

const LOADING_REGISTRY := preload("res://scripts/ui/match_loading_registry.gd")


static func allowed(m) -> bool:
	# 唯一弹框条件：纯悬停观察（含按下至 200ms 长按待判定、拉箭瞄准、各类拖拽）
	if m._input_router != null and m._input_router.is_left_button_down():
		return false
	if is_instance_valid(m._attack_gesture) and m._attack_gesture.is_aiming():
		return false
	# 原有门禁全部保留（技能瞄准放开左键后仍在瞄准态，继续挡）
	if _has_open_overlay(m):
		return false
	if m._drag_source != "":
		return false
	if is_instance_valid(m._sell_shovel) and m._sell_shovel.is_dragging():
		return false
	if m._skill_targeting_active() or m._cloud_targeting_active():
		return false
	# 用户明确纳入：战斗表现全锁 / pending_merge / pending_chest
	if m._combat_visuals != null and m._combat_visuals.is_busy():
		return false
	var state = m._current_match_state()
	if state != null and (state.is_pending_merge() or state.is_pending_chest()):
		return false
	return not _has_transient_lock(m)


static func _has_open_overlay(m) -> bool:
	if m._settings.is_open():
		return true
	if is_instance_valid(m._skill_menu) and m._skill_menu.is_showing():
		return true
	if is_instance_valid(m._treasure_menu) and m._treasure_menu.is_showing():
		return true
	if is_instance_valid(m._sandbox_stat_menu) and m._sandbox_stat_menu.is_showing():
		return true
	if is_instance_valid(m._chest_reward) and m._chest_reward.is_showing():
		return true
	return is_instance_valid(m._result_view) and m._result_view.is_showing()


## 防御性瞬时锁（不按回合归属判断：敌方回合纯悬停观察仍可弹）。
static func _has_transient_lock(m) -> bool:
	if is_instance_valid(m._bench_swap_animation) and m._bench_swap_animation.is_playing():
		return true
	if m._chest_flight_active:
		return true
	if m._online and is_instance_valid(m._online_turn_flow) and m._online_turn_flow.is_pending():
		return true
	return LOADING_REGISTRY.active_overlay() != null
