class_name ChestRules
extends RefCounted

## 三合宝箱奖励规则（纯逻辑，2026-12-10 用户确认）。
##
## - 2★ / 3★ 普通棋子落到棋盘友方两行时，在备战席生成一个宝箱。
## - 宝箱占 1 个备战格；不可拖动/出售/部署，只可右键打开。
## - 宝箱稀有度在生成时锁定：min(生成时商店等级 + 1, 5)，之后升星不改变。
## - 开箱时生成 1–3 个候选：目标稀有度、剩余份数 > 0 的不同棋子，按剩余份数加权，
##   不重复；候选各占 1 份池，未选中的退回，选中的实扣并计入 shop_owned。
## - 开箱后必须选一张；关闭浮层只观察，状态仍为 pending_chest，其他操作全部锁住。
## - 备战席满时宝箱丢失；0 份候选时不开箱。
##
## 不碰场景树、输入、网络、文件 IO；随机由 BattleRNG 注入。

const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const MergeRulesScript := preload("res://core/rules/merge_rules.gd")

const DEFAULT_RULE := {
	"rarity_offset": 1,
	"max_rarity": 5,
	"choice_count": 3,
	"reward_star": 1,
	"consume_pool": true,
}

const ERR_NO_MATCH := "ERR_NO_MATCH"
const ERR_PHASE := "ERR_PHASE"
const ERR_NOT_YOUR_TURN := "ERR_NOT_YOUR_TURN"
const ERR_PENDING_MERGE := MergeRulesScript.ERR_PENDING_MERGE
const ERR_PENDING_CHEST := "ERR_PENDING_CHEST"
const ERR_NO_CHEST := "ERR_NO_CHEST"
const ERR_NO_CHOICE := "ERR_NO_CHOICE"
const ERR_INVALID_CHOICE := "ERR_INVALID_CHOICE"


## 棋子落盘后调用：2★/3★ 才生成宝箱。
## preferred_index >= 0 时优先用该备战格（通常是从备战席部署后空出的格子）。
static func grant(
	state,
	side: String,
	star: int,
	preferred_index := -1,
	rule: Dictionary = {}
) -> Dictionary:
	if state == null or state.get_player(side) == null:
		return _fail(ERR_NO_MATCH)
	if int(star) < 2:
		return _fail("")
	if state.is_match_over():
		return _fail(ERR_PHASE)

	var player = state.get_player(side)
	player.ensure_bench()
	var target_index := -1
	if preferred_index >= 0 and player.is_valid_bench_index(preferred_index) \
		and player.is_bench_empty(preferred_index):
		target_index = preferred_index
	else:
		target_index = player.first_empty_bench()
	if target_index < 0:
		return _fail("ERR_BENCH_FULL")

	var rarity := target_rarity(player, rule)
	if not player.set_bench_chest(target_index, rarity):
		return _fail("ERR_BENCH_FULL")
	return {
		"ok": true,
		"error_code": "",
		"index": target_index,
		"rarity": rarity,
	}


## 右键开箱：第一次开箱生成候选并占池；再次打开沿用已存候选，不重抽。
static func open(
	state,
	side: String,
	index: int,
	pieces: Dictionary,
	rng = null,
	rule: Dictionary = {}
) -> Dictionary:
	if state == null or state.get_player(side) == null:
		return _fail(ERR_NO_MATCH)
	if state.is_match_over() or state.phase != MatchFlowScript.PHASE_TURN_ACTIONS:
		return _fail(ERR_PHASE)
	if side != state.active_side:
		return _fail(ERR_NOT_YOUR_TURN)
	if state.is_pending_merge():
		return _fail(ERR_PENDING_MERGE)
	if state.is_pending_chest() \
		and (state.pending_chest_side() != side or state.pending_chest_index() != index):
		return _fail(ERR_PENDING_CHEST)

	var player = state.get_player(side)
	player.ensure_bench()
	if not player.bench_is_chest(index):
		return _fail(ERR_NO_CHEST)

	var choices: Array = player.bench_chest_choices(index)
	if choices.is_empty():
		choices = roll_choices(state, int(player.bench_chest_rarity(index)), pieces, rng, rule)
		if choices.is_empty():
			if state.pending_chest_side() == side and state.pending_chest_index() == index:
				state.pending_chest = {}
			return _fail(ERR_NO_CHOICE)
		var entry: Dictionary = player.bench_entry(index)
		entry["choices"] = choices.duplicate()

	state.pending_chest = {"side": side, "index": index}
	return {
		"ok": true,
		"error_code": "",
		"index": index,
		"rarity": int(player.bench_chest_rarity(index)),
		"choices": choices.duplicate(),
	}


## 选中一张候选：选中份保持占用并计入 shop_owned，其余退回池。
## 奖励棋子进入宝箱原格（1★），随后照常检查三合一。
static func choose(
	state,
	side: String,
	index: int,
	choice_index: int,
	pieces: Dictionary,
	rule: Dictionary = {}
) -> Dictionary:
	if state == null or state.get_player(side) == null:
		return _fail(ERR_NO_MATCH)
	if state.is_match_over() or state.phase != MatchFlowScript.PHASE_TURN_ACTIONS:
		return _fail(ERR_PHASE)
	if side != state.active_side:
		return _fail(ERR_NOT_YOUR_TURN)
	if not state.is_pending_chest() \
		or state.pending_chest_side() != side \
		or state.pending_chest_index() != index:
		return _fail(ERR_PENDING_CHEST)

	var player = state.get_player(side)
	player.ensure_bench()
	if not player.bench_is_chest(index):
		return _fail(ERR_NO_CHEST)
	var choices: Array = player.bench_chest_choices(index)
	if choice_index < 0 or choice_index >= choices.size():
		return _fail(ERR_INVALID_CHOICE)

	var selected := str(choices[choice_index])
	if selected == "" or not pieces.has(selected):
		return _fail(ERR_INVALID_CHOICE)

	var opts := _rule(rule)
	if bool(opts.get("consume_pool", true)):
		for i in choices.size():
			if i == choice_index:
				continue
			_return_one(state, str(choices[i]))
		player.shop_owned[selected] = int(player.shop_owned.get(selected, 0)) + 1

	var reward_star := clampi(int(opts.get("reward_star", 1)), 1, 3)
	player.set_bench_piece(index, selected, reward_star, {})
	state.pending_chest = {}

	var merge: Dictionary = MergeRulesScript.try_merge(
		state, side, selected, reward_star, pieces
	)
	return {
		"ok": true,
		"error_code": "",
		"index": index,
		"piece_id": selected,
		"star": reward_star,
		"merge": merge,
	}


## 当前商店等级对应的宝箱稀有度。
static func target_rarity(player, rule: Dictionary = {}) -> int:
	if player == null:
		return 0
	var opts := _rule(rule)
	var max_rarity := clampi(int(opts.get("max_rarity", 5)), 1, 5)
	return clampi(int(player.shop_level) + int(opts.get("rarity_offset", 1)), 1, max_rarity)


## 生成候选：只取目标稀有度、剩余份数 > 0 的不同棋子；按份数加权、不重复。
## 每个候选立即占 1 份池。
static func roll_choices(
	state,
	rarity: int,
	pieces: Dictionary,
	rng = null,
	rule: Dictionary = {}
) -> Array:
	var choices: Array = []
	if state == null or state.shop_pool == null:
		return choices
	var opts := _rule(rule)
	var max_count := maxi(1, int(opts.get("choice_count", 3)))
	var pool = state.shop_pool

	var ids: Array = []
	var weights: Array = []
	for piece_id in pool.order:
		if int(pool.rarity.get(piece_id, 0)) != int(rarity):
			continue
		var piece: Dictionary = pieces.get(piece_id, {})
		if piece.is_empty() or bool(piece.get("is_hero", false)):
			continue
		var flags: Dictionary = piece.get("flags", {})
		if not bool(flags.get("shop_eligible", true)):
			continue
		var left := int(pool.remaining.get(piece_id, 0))
		if left <= 0:
			continue
		ids.append(piece_id)
		weights.append(left)

	while choices.size() < max_count and not ids.is_empty():
		var picked := ""
		if rng != null:
			picked = rng.pick_weighted(ids, weights)
		else:
			picked = str(ids[0])
		if picked == "":
			break
		choices.append(picked)
		var at := ids.find(picked)
		if at >= 0:
			ids.remove_at(at)
			weights.remove_at(at)
		if bool(opts.get("consume_pool", true)):
			pool.remaining[picked] = maxi(0, int(pool.remaining.get(picked, 0)) - 1)
	return choices


static func _return_one(state, piece_id: String) -> void:
	if state == null or state.shop_pool == null or piece_id == "":
		return
	var pool = state.shop_pool
	if not pool.initial.has(piece_id):
		return
	var cap := int(pool.initial.get(piece_id, 0))
	var current := int(pool.remaining.get(piece_id, 0))
	if current < cap:
		pool.remaining[piece_id] = current + 1


static func _rule(rule: Dictionary) -> Dictionary:
	var merged := DEFAULT_RULE.duplicate(true)
	for key in rule:
		merged[key] = rule[key]
	return merged


static func _fail(error_code: String) -> Dictionary:
	return {
		"ok": false,
		"error_code": error_code,
		"index": -1,
		"rarity": 0,
		"choices": [],
		"piece_id": "",
		"star": 0,
		"merge": {},
	}
