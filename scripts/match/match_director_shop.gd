extends RefCounted

## 导演的商店域：手动刷新、整店锁定、商店升级、回合开始自动刷新。
## 由 match_director.gd 持有并转发；校验与扣费全部在 core/rules。

const ShopRulesScript := preload("res://core/rules/shop_rules.gd")
const ShopPoolRulesScript := preload("res://core/rules/shop_pool_rules.gd")
const MergeRulesScript := preload("res://core/rules/merge_rules.gd")
const ChestRulesScript := preload("res://core/rules/chest_rules.gd")
const MatchFlowScript := preload("res://core/rules/match_flow.gd")

const ERR_LOCK_DISABLED := "ERR_LOCK_DISABLED"

var _d = null


## director 是 match_director.gd 实例；只借用它的 state / shop_pool / shop_rng / pieces。
func setup(director) -> void:
	_d = director


## 当前行动方手动刷新商店：1 金，清锁并重 roll 全部货位。
func refresh_shop() -> Dictionary:
	var state = _d.state
	if state == null:
		return {"ok": false, "error_code": "ERR_NO_MATCH"}
	if state.is_match_over() or state.phase != MatchFlowScript.PHASE_TURN_ACTIONS:
		return {"ok": false, "error_code": "ERR_PHASE"}
	if state.is_pending_merge():
		return {"ok": false, "error_code": MergeRulesScript.ERR_PENDING_MERGE}
	if state.is_pending_chest():
		return {"ok": false, "error_code": ChestRulesScript.ERR_PENDING_CHEST}
	if state.shop_pool == null or state.shop_pool.initial.is_empty():
		return {"ok": false, "error_code": ShopPoolRulesScript.ERR_NO_POOL}

	var player = state.get_player(state.active_side)
	if player == null:
		return {"ok": false, "error_code": ShopPoolRulesScript.ERR_NO_PLAYER}
	var cost := maxi(0, int(_d.shop_pool.get("refresh_cost", 0)))
	if int(player.gold) < cost:
		return {"ok": false, "error_code": ShopRulesScript.ERR_NOT_ENOUGH_GOLD}

	player.gold -= cost
	var result: Dictionary = ShopPoolRulesScript.refresh(
		state,
		state.active_side,
		ShopPoolRulesScript.MODE_MANUAL,
		_d.shop_rng
	)
	if not result.ok:
		player.gold += cost
		return result
	result["cost"] = cost
	return result


## 切换整店锁定；只改锁定状态，不移动份数。
func set_shop_lock(side: String, locked: bool) -> Dictionary:
	var state = _d.state
	if state == null:
		return {"ok": false, "error_code": "ERR_NO_MATCH"}
	if state.is_match_over() or state.phase != MatchFlowScript.PHASE_TURN_ACTIONS:
		return {"ok": false, "error_code": "ERR_PHASE"}
	if state.is_pending_merge():
		return {"ok": false, "error_code": MergeRulesScript.ERR_PENDING_MERGE}
	if state.is_pending_chest():
		return {"ok": false, "error_code": ChestRulesScript.ERR_PENDING_CHEST}
	if side != state.active_side:
		return {"ok": false, "error_code": "ERR_NOT_YOUR_TURN"}
	if not bool(_d.shop_pool.get("lock_enabled", false)):
		return {"ok": false, "error_code": ERR_LOCK_DISABLED}

	var player = state.get_player(side)
	if player == null:
		return {"ok": false, "error_code": ShopPoolRulesScript.ERR_NO_PLAYER}
	player.shop_locked = locked
	return {"ok": true, "error_code": "", "locked": locked}


## 开局/重赛时按 data/shop_pools 建立共享池并写入本局种子。
func setup_shop_pool() -> void:
	var pool = ShopPoolRulesScript.ensure_pool(_d.state, _d.shop_pool, _d.pieces)
	if pool == null:
		push_warning("[MatchDirector] shop pool setup failed")
		return
	pool.seed_value = int(_d.state.shop_pool_seed)


## 回合开始自动刷新（锁定格保留、已购买空格补位由池规则处理）。
func refresh_turn_start(side: String) -> void:
	var state = _d.state
	if state == null or state.is_match_over():
		return
	if not bool(_d.shop_pool.get("auto_refresh_on_turn_start", true)):
		return
	if state.shop_pool == null or state.shop_pool.initial.is_empty():
		return
	var result: Dictionary = ShopPoolRulesScript.refresh(
		state,
		side,
		ShopPoolRulesScript.MODE_TURN_START,
		_d.shop_rng
	)
	if not result.ok:
		push_warning("[MatchDirector] turn-start shop refresh failed: " + str(result.get("error_code", "")))


## 当前行动方升级商店星级；金币、星级、折扣都由 ShopRules 校验/扣减。
func upgrade_shop() -> Dictionary:
	var state = _d.state
	if state == null:
		return {"ok": false, "error_code": "ERR_NO_MATCH"}
	if state.is_match_over() or state.phase != MatchFlowScript.PHASE_TURN_ACTIONS:
		return {"ok": false, "error_code": "ERR_PHASE"}
	if state.is_pending_merge():
		return {"ok": false, "error_code": MergeRulesScript.ERR_PENDING_MERGE}
	if state.is_pending_chest():
		return {"ok": false, "error_code": ChestRulesScript.ERR_PENDING_CHEST}
	return ShopRulesScript.upgrade(state.get_player(state.active_side), _d.shop_pool)
