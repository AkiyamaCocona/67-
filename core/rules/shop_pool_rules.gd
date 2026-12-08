class_name ShopPoolRules
extends RefCounted

## 共享商店池刷新规则（纯逻辑）。
## - 候选：rarity <= 商店等级 且 remaining > 0 的池内棋子；
## - 每格按 remaining 加权抽 1 枚，允许同店重复；
## - 刷出即占用 remaining；未购买被刷掉则退回；
## - 回合开始：保留锁定格、自动解锁；手动刷新：清锁并重 roll 全部。
## 不碰场景树、输入、文件 IO；随机由 BattleRNG 注入。

const ShopPoolStateScript = preload("res://core/model/shop_pool_state.gd")

const MODE_TURN_START := "turn_start"
const MODE_MANUAL := "manual"

const ERR_NO_POOL := "ERR_NO_POOL"
const ERR_NO_PLAYER := "ERR_NO_PLAYER"


static func build(pool_data: Dictionary, pieces: Dictionary):
	var pool = ShopPoolStateScript.new()
	if not pool.setup(pool_data, pieces):
		return null
	return pool


## 确保对局状态里有池；商店格在各自刷新时再补到 pool.slots。
static func ensure_pool(state, pool_data: Dictionary, pieces: Dictionary):
	if state == null:
		return null
	if state.shop_pool == null or state.shop_pool.initial.is_empty():
		state.shop_pool = build(pool_data, pieces)
	if state.shop_pool == null:
		return null
	return state.shop_pool


## 刷新一方商店。
## mode = MODE_TURN_START：锁定格保留，其余退回重抽；抽完自动解锁。
## mode = MODE_MANUAL：无视锁定，全部退回重抽，并清锁。
static func refresh(state, side: String, mode: String, rng) -> Dictionary:
	if state == null or state.shop_pool == null or state.shop_pool.initial.is_empty():
		return _fail(ERR_NO_POOL)
	if mode != MODE_TURN_START and mode != MODE_MANUAL:
		return _fail("ERR_MODE")
	var pool = state.shop_pool
	var player = state.get_player(side)
	if player == null:
		return _fail(ERR_NO_PLAYER)
	player.ensure_shop_slots(pool.slots)

	var keep_locked: bool = mode == MODE_TURN_START and bool(player.shop_locked)
	if mode == MODE_MANUAL:
		player.shop_locked = false

	var returned := 0
	for i in pool.slots:
		var slot: Dictionary = player.shop_slots[i]
		if slot.is_empty():
			continue
		if keep_locked:
			continue
		returned += _return_slot(pool, slot)
		player.shop_slots[i] = {}

	var drawn: Array = []
	var sold_out := false
	for i in pool.slots:
		var slot: Dictionary = player.shop_slots[i]
		if not slot.is_empty():
			continue
		var piece_id := _pick(pool, int(player.shop_level), rng)
		if piece_id == "":
			sold_out = true
			player.shop_slots[i] = {}
			continue
		player.shop_slots[i] = {"piece_id": piece_id, "star": 1}
		drawn.append(piece_id)

	if mode == MODE_TURN_START:
		player.shop_locked = false

	return {
		"ok": true,
		"error_code": "",
		"returned": returned,
		"drawn": drawn,
		"sold_out": sold_out,
		"remaining": pool.duplicate_remaining(),
	}


## 出售/阵亡返还：按“原先由多少枚棋子合成”返还，最多补到初始份数。
## 返回实际返还份数；衍生物/不在池中的棋子返回 0。
static func return_copies(state, side: String, piece_id: String, copies: int) -> int:
	if state == null or state.shop_pool == null or not state.shop_pool.initial.has(piece_id):
		return 0
	if copies <= 0:
		return 0

	var pool = state.shop_pool
	var player = state.get_player(side)
	var owned_by_side := int(player.shop_owned.get(piece_id, 0)) if player != null else 0
	var owned_total := owned_count(state, piece_id)
	var capacity := int(pool.initial.get(piece_id, 0)) \
		- int(pool.remaining.get(piece_id, 0)) \
		- reserved_count(state, piece_id) \
		- owned_total \
		+ mini(copies, owned_by_side)
	var add := mini(mini(copies, owned_by_side), maxi(0, capacity))
	if add <= 0:
		return 0

	pool.remaining[piece_id] = int(pool.remaining.get(piece_id, 0)) + add
	if player != null:
		player.shop_owned[piece_id] = maxi(0, owned_by_side - add)
	return add


## 三合一级别对应的份数：1 星 1 份、2 星 3 份、3 星 9 份。
static func copies_for_star(star: int) -> int:
	match star:
		1:
			return 1
		2:
			return 3
		3:
			return 9
		_:
			return 0


## 某枚棋子当前被双方商店格占用的份数。
static func reserved_count(state, piece_id: String) -> int:
	var count := 0
	if state == null:
		return 0
	for side in ["player", "enemy"]:
		var player = state.get_player(side)
		if player == null:
			continue
		for slot in player.shop_slots:
			if typeof(slot) == TYPE_DICTIONARY and str(slot.get("piece_id", "")) == piece_id:
				count += 1
	return count


## 某枚棋子当前被双方购买/在场的份数（购买接入后启用）。
static func owned_count(state, piece_id: String) -> int:
	var count := 0
	if state == null:
		return 0
	for side in ["player", "enemy"]:
		var player = state.get_player(side)
		if player == null:
			continue
		count += int(player.shop_owned.get(piece_id, 0))
	return count


static func sold_out_flags(state) -> Dictionary:
	if state == null or state.shop_pool == null:
		return {}
	return state.shop_pool.sold_out_flags()


static func _pick(pool, shop_level: int, rng) -> String:
	var ids: Array = []
	var weights: Array = []
	var total := 0
	for piece_id in pool.order:
		if int(pool.rarity.get(piece_id, 0)) > shop_level:
			continue
		var left := int(pool.remaining.get(piece_id, 0))
		if left <= 0:
			continue
		ids.append(piece_id)
		weights.append(left)
		total += left

	if total <= 0:
		return ""

	var picked := ""
	if rng != null:
		picked = rng.pick_weighted(ids, weights)
	else:
		picked = str(ids[0])
	if picked == "" or not pool.remaining.has(picked):
		return ""

	pool.remaining[picked] = int(pool.remaining.get(picked, 0)) - 1
	return picked


static func _return_slot(pool, slot: Dictionary) -> int:
	var piece_id := str(slot.get("piece_id", ""))
	if piece_id == "" or not pool.initial.has(piece_id):
		return 0
	var cap := int(pool.initial.get(piece_id, 0))
	var current := int(pool.remaining.get(piece_id, 0))
	if current >= cap:
		return 0
	pool.remaining[piece_id] = current + 1
	return 1


static func _fail(error_code: String) -> Dictionary:
	return {
		"ok": false,
		"error_code": error_code,
		"returned": 0,
		"drawn": [],
		"sold_out": false,
		"remaining": {},
	}
