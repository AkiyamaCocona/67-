extends RefCounted

## 商店按钮与购买提交：刷新、整店锁定、升级、从商店购买。
## 由 main.gd 持有；商店与对局状态都借用它，规则校验在 core/rules。

const ShopRulesScript := preload("res://core/rules/shop_rules.gd")

var _m = null


## main 是 main.gd 实例。
func setup(main) -> void:
	_m = main


func on_refresh_requested() -> void:
	var state = _m._current_match_state()
	if state == null:
		return
	var side = _m._display_side()
	if _m.ActionGateRulesScript.check(
		state, side, _m.ActionGateRulesScript.CMD_REFRESH
	) != "":
		_m._sync_shop_from_state()
		return
	if _m._online:
		if not is_instance_valid(_m._online_turn_flow):
			_m._sync_shop_from_state()
			return
		if _m._online_turn_flow.request_refresh_shop():
			_m._shop.lock_refresh(0.5)
			_m._sync_shop_from_state()
			_m._sync_gold()
		return

	if not is_instance_valid(_m._local_turn_flow):
		return
	var result: Dictionary = _m._local_turn_flow.refresh_shop()
	if not result.ok:
		push_warning("[main] shop refresh rejected: " + str(result.get("error_code", "")))
		return
	_m._shop.lock_refresh(0.5)
	_m._sync_shop_from_state()
	_m._sync_gold()


func on_lock_toggled(locked: bool) -> void:
	var state = _m._current_match_state()
	if state == null:
		_m._sync_shop_from_state()
		return
	var side = _m._display_side()
	if _m.ActionGateRulesScript.check(
		state, side, _m.ActionGateRulesScript.CMD_LOCK
	) != "":
		_m._sync_shop_from_state()
		return
	if _m._online:
		if not is_instance_valid(_m._online_turn_flow):
			_m._sync_shop_from_state()
			return
		if not _m._online_turn_flow.request_set_shop_lock(locked):
			_m._sync_shop_from_state()
		return

	if is_instance_valid(_m._local_turn_flow):
		var result: Dictionary = _m._local_turn_flow.set_shop_lock(locked)
		if not result.ok:
			push_warning("[main] shop lock rejected: " + str(result.get("error_code", "")))
	_m._sync_shop_from_state()


func on_upgrade_requested() -> void:
	var state = _m._current_match_state()
	if state == null:
		return
	var side = _m._display_side()
	if _m.ActionGateRulesScript.check(
		state, side, _m.ActionGateRulesScript.CMD_UPGRADE
	) != "":
		return
	var player = state.get_player(side)
	if player == null or not ShopRulesScript.can_upgrade(player, _m._shop_pool):
		return

	if _m._online:
		if not is_instance_valid(_m._online_turn_flow):
			return
		if _m._online_turn_flow.request_upgrade_shop():
			_m._shop.lock_upgrade(1.0)
			_m._show_toast("升 级 完 成 · 刷 新 查 看 新 货")
			_m._sync_shop_from_state()
			_m._sync_gold()
			_m._sync_hero_stars()
		return

	if not is_instance_valid(_m._local_turn_flow):
		return
	var result: Dictionary = _m._local_turn_flow.upgrade_shop()
	if not result.ok:
		push_warning("[main] shop upgrade rejected: " + str(result.get("error_code", "")))
		return
	_m._shop.lock_upgrade(1.0)
	_m._show_toast("升 级 完 成 · 刷 新 查 看 新 货")
	_m._sync_shop_from_state()
	_m._sync_gold()
	_m._sync_hero_stars()


func buy_from_shop(slot_index: int, target: Dictionary) -> void:
	if _m._online:
		if is_instance_valid(_m._online_turn_flow):
			if _m._online_turn_flow.request_buy_piece(slot_index, target):
				_m._show_toast("购 买 成 功")
		_m._sync_all()
		if _m._current_match_state() != null and _m._current_match_state().is_pending_merge():
			_m._show_toast("合 成 · 请 选 择 落 点")
		return
	if not is_instance_valid(_m._local_turn_flow):
		return
	var result: Dictionary = _m._local_turn_flow.buy_piece(slot_index, target)
	if not result.ok:
		_m._show_toast(_m._error_text(str(result.get("error_code", ""))))
	else:
		var merge_text = _m._bench_actions.merge_result_text(result)
		if merge_text != "":
			_m._show_toast(merge_text)
		elif str(target.get("kind", "")) == "board":
			_m._show_toast("上 阵 · 本 回 合 待 机")
	_m._sync_all()
