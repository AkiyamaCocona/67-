class_name SellRules
extends RefCounted

## 出售棋子规则（纯逻辑，2026-12-09 用户确认）。
##
## - 只在自己的行动窗口内出售；出售不消耗棋子的行动。
## - 棋盘上任意己方普通棋子（包括移动到敌方半场的）都能卖。
## - 备战席上的己方普通棋子也能卖。
## - 英雄不可出售；敌方棋子、空格、pending merge 期间一律拒绝。
## - 售价固定 1 金（数值由商店池 sell_gold 提供）。
## - 按星级返还共享池份数：1★ 1 份、2★ 3 份、3★ 9 份；
##   非商店来源 / 未追踪份数返回 0；上限为初始份数。
## - 出售不是死亡：不进入 DEATH_CHECK，不触发亡语/复活/胜负检查。
##
## 不碰场景树、输入、网络、文件 IO。

const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const MergeRulesScript := preload("res://core/rules/merge_rules.gd")
const ShopPoolRulesScript := preload("res://core/rules/shop_pool_rules.gd")
const ProtectionShieldRulesScript := preload("res://core/rules/protection_shield_rules.gd")
const ImmobilizeRulesScript := preload("res://core/rules/immobilize_rules.gd")
const FreezeRulesScript := preload("res://core/rules/freeze_rules.gd")
const ShenwaiRulesScript := preload("res://core/rules/shenwai_rules.gd")

const SOURCE_BOARD := "board"
const SOURCE_BENCH := "bench"

const ERR_NO_MATCH := "ERR_NO_MATCH"
const ERR_PHASE := "ERR_PHASE"
const ERR_NOT_YOUR_TURN := "ERR_NOT_YOUR_TURN"
const ERR_PENDING_MERGE := MergeRulesScript.ERR_PENDING_MERGE
const ERR_PENDING_CHEST := "ERR_PENDING_CHEST"
const ERR_NO_UNIT := "ERR_NO_UNIT"
const ERR_BENCH_EMPTY := "ERR_BENCH_EMPTY"
const ERR_INVALID_TARGET := "ERR_INVALID_TARGET"
const ERR_UNKNOWN_PIECE := "ERR_UNKNOWN_PIECE"
const ERR_HERO_RESTRICTED := "ERR_HERO_RESTRICTED"
const ERR_NOT_SELLABLE := "ERR_NOT_SELLABLE"


## 出售棋盘上的己方普通棋子。
static func sell_unit(
	state,
	side: String,
	unit_id: String,
	pieces: Dictionary,
	sell_gold := 1
) -> Dictionary:
	var gate := _check_turn(state, side)
	if not gate.ok:
		return gate
	var player = state.get_player(side)
	if player == null:
		return _fail(ERR_NO_MATCH, SOURCE_BOARD)

	var unit = player.get_unit(unit_id)
	if unit == null:
		return _fail(ERR_NO_UNIT, SOURCE_BOARD)
	if bool(unit.is_hero):
		return _fail(ERR_HERO_RESTRICTED, SOURCE_BOARD)
	# 变身期间出售按猴哥原身份 / 原星级返池，不按复制体身份。
	var piece_id := str(unit.original_def_id())
	var piece: Dictionary = pieces.get(piece_id, {})
	if piece.is_empty():
		return _fail(ERR_UNKNOWN_PIECE, SOURCE_BOARD)
	if not _piece_sellable(piece):
		return _fail(ERR_NOT_SELLABLE, SOURCE_BOARD)
	if not unit.is_alive():
		return _fail(ERR_NO_UNIT, SOURCE_BOARD)

	var star: int = clampi(int(unit.original_star()), 1, 3)
	var cell: Vector2i = unit.pos
	# 被出售的棋子若在护罩内，护罩立即结束；定身状态同时清理（新上阵不受连续限制）。
	ProtectionShieldRulesScript.end_shield_on_unit(state, unit, "sold")
	ImmobilizeRulesScript.end_on_unit(state, unit, "sold")
	FreezeRulesScript.clear_on_unit(state, unit, "sold")
	if state.board.unit_at(cell) == unit.battle_unit_id:
		state.board.remove_at(cell)
	player.remove_unit(unit.battle_unit_id)
	state.clear_marks_targeting(unit.battle_unit_id)
	# 身外化身：施法猴哥被出售（unit_id 消失）→ 其名下分身立即消散。
	ShenwaiRulesScript.dispel_for_caster(state, unit.battle_unit_id, "caster_sell")

	var gold := _piece_sell_gold(piece, sell_gold)
	player.gold += gold
	var returned := 0 if _summon_only(piece) else _return_copies(state, side, piece_id, star)
	return _ok(SOURCE_BOARD, piece_id, star, gold, returned, unit.battle_unit_id, cell, -1)


## 出售备战席上的己方普通棋子。
static func sell_bench(
	state,
	side: String,
	bench_index: int,
	pieces: Dictionary,
	sell_gold := 1
) -> Dictionary:
	var gate := _check_turn(state, side)
	if not gate.ok:
		return gate
	var player = state.get_player(side)
	if player == null:
		return _fail(ERR_NO_MATCH, SOURCE_BENCH)
	player.ensure_bench()
	if not player.is_valid_bench_index(bench_index):
		return _fail(ERR_INVALID_TARGET, SOURCE_BENCH)

	if player.bench_is_chest(bench_index):
		return _fail(ERR_NOT_SELLABLE, SOURCE_BENCH)
	var piece_id: String = player.bench_piece(bench_index)
	if piece_id == "":
		return _fail(ERR_BENCH_EMPTY, SOURCE_BENCH)
	var piece: Dictionary = pieces.get(piece_id, {})
	if piece.is_empty():
		return _fail(ERR_UNKNOWN_PIECE, SOURCE_BENCH)
	if bool(piece.get("is_hero", false)):
		return _fail(ERR_HERO_RESTRICTED, SOURCE_BENCH)
	if not _piece_sellable(piece):
		return _fail(ERR_NOT_SELLABLE, SOURCE_BENCH)

	var star: int = clampi(player.bench_star(bench_index), 1, 3)
	# 身在备战席的施法猴哥（如救命毫毛救回）保留原 unit_id，清格前读出用于消散分身。
	var bench_unit_id: String = str(player.bench_unit_id(bench_index))
	player.set_bench_piece(bench_index, "")
	if bench_unit_id != "":
		ShenwaiRulesScript.dispel_for_caster(state, bench_unit_id, "caster_sell")

	var gold := _piece_sell_gold(piece, sell_gold)
	player.gold += gold
	var returned := 0 if _summon_only(piece) else _return_copies(state, side, piece_id, star)
	return _ok(SOURCE_BENCH, piece_id, star, gold, returned, "", Vector2i(-1, -1), bench_index)


static func _check_turn(state, side: String) -> Dictionary:
	if state == null:
		return _fail(ERR_NO_MATCH, "")
	if state.is_match_over() or state.phase != MatchFlowScript.PHASE_TURN_ACTIONS:
		return _fail(ERR_PHASE, "")
	if state.is_pending_merge():
		return _fail(ERR_PENDING_MERGE, "")
	if state.is_pending_chest():
		return _fail(ERR_PENDING_CHEST, "")
	if side != state.active_side:
		return _fail(ERR_NOT_YOUR_TURN, "")
	return {"ok": true, "error_code": ""}


static func _piece_sellable(piece: Dictionary) -> bool:
	var flags = piece.get("flags", {})
	if typeof(flags) != TYPE_DICTIONARY:
		return true
	return bool(flags.get("sellable", true))


## 售价数据驱动：棋子可选 sell_gold（>=0），缺省回退调用方传入的 shop_pool.sell_gold。
static func _piece_sell_gold(piece: Dictionary, fallback: int) -> int:
	if piece.has("sell_gold"):
		return maxi(0, int(piece.get("sell_gold", fallback)))
	return maxi(0, int(fallback))


## 召唤物（如身外化身分身）出售不返池。
static func _summon_only(piece: Dictionary) -> bool:
	var flags = piece.get("flags", {})
	if typeof(flags) != TYPE_DICTIONARY:
		return false
	return bool((flags as Dictionary).get("summon_only", false))


static func _return_copies(state, side: String, piece_id: String, star: int) -> int:
	var copies: int = ShopPoolRulesScript.copies_for_star(star)
	if copies <= 0:
		return 0
	return ShopPoolRulesScript.return_copies(state, side, piece_id, copies)


static func _ok(
	source: String,
	piece_id: String,
	star: int,
	gold: int,
	returned: int,
	unit_id: String,
	cell: Vector2i,
	bench_index: int
) -> Dictionary:
	return {
		"ok": true,
		"error_code": "",
		"source": source,
		"piece_id": piece_id,
		"star": star,
		"gold": gold,
		"returned": returned,
		"unit_id": unit_id,
		"cell": cell,
		"bench_index": bench_index,
	}


static func _fail(error_code: String, source: String) -> Dictionary:
	return {
		"ok": false,
		"error_code": error_code,
		"source": source,
		"piece_id": "",
		"star": 0,
		"gold": 0,
		"returned": 0,
		"unit_id": "",
		"cell": Vector2i(-1, -1),
		"bench_index": -1,
	}
