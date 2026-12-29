class_name DeploymentRules
extends RefCounted

## 购买 / 部署规则（纯逻辑）。
##
## 已确认（2026-12-07 用户）：
## - 商店棋子可以直接拖到友方区域（最下两行）或备战席，也可以先买进备战席。
## - 备战席棋子在自己的回合内可随时拖到友方区域。
## - 购买固定 1 星；购买/部署成功后检查三合一（2026-12-09 用户确认）。
##
## 本规则只校验并改状态，不碰视图/输入/网络。联机房主与单机共用。

const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const MergeRulesScript := preload("res://core/rules/merge_rules.gd")
const ChestRulesScript := preload("res://core/rules/chest_rules.gd")
const StarRulesScript := preload("res://core/rules/star_rules.gd")
const KeywordRulesScript := preload("res://core/rules/keyword_rules.gd")
const StealthRulesScript := preload("res://core/rules/stealth_rules.gd")
const EnhancementRulesScript := preload("res://core/rules/enhancement_rules.gd")
const LimitedSkillRulesScript := preload("res://core/rules/limited_skill_rules.gd")

const TARGET_BOARD := "board"
const TARGET_BENCH := "bench"

const ERR_NO_MATCH := "ERR_NO_MATCH"
const ERR_PHASE := "ERR_PHASE"
const ERR_NOT_YOUR_TURN := "ERR_NOT_YOUR_TURN"
const ERR_INVALID_SLOT := "ERR_INVALID_SLOT"
const ERR_SLOT_EMPTY := "ERR_SLOT_EMPTY"
const ERR_UNKNOWN_PIECE := "ERR_UNKNOWN_PIECE"
const ERR_NOT_BUYABLE := "ERR_NOT_BUYABLE"
const ERR_NOT_ENOUGH_GOLD := "ERR_NOT_ENOUGH_GOLD"
const ERR_INVALID_TARGET := "ERR_INVALID_TARGET"
const ERR_OCCUPIED := "ERR_OCCUPIED"
const ERR_BENCH_FULL := "ERR_BENCH_FULL"
const ERR_BENCH_EMPTY := "ERR_BENCH_EMPTY"
const ERR_BENCH_LOCKED := "ERR_BENCH_LOCKED"
const ERR_BOARD_CAP := "ERR_BOARD_CAP"
const ERR_PENDING_MERGE := MergeRulesScript.ERR_PENDING_MERGE


## 从商店购买一枚棋子并放到棋盘友方区域或备战席。
## target = {"kind": "board", "cell": Vector2i} 或 {"kind": "bench", "index": int}
static func buy_from_shop(
	state,
	side: String,
	slot_index: int,
	target: Dictionary,
	pieces: Dictionary,
	reward_rule: Dictionary = {},
	abilities: Dictionary = {}
) -> Dictionary:
	var gate := _check_turn(state, side)
	if not gate.ok:
		return gate
	var player = state.get_player(side)
	if player == null:
		return _fail(ERR_NO_MATCH)

	if slot_index < 0 or slot_index >= player.shop_slots.size():
		return _fail(ERR_INVALID_SLOT)
	var slot = player.shop_slots[slot_index]
	if typeof(slot) != TYPE_DICTIONARY or slot.is_empty():
		return _fail(ERR_SLOT_EMPTY)

	var piece_id := str(slot.get("piece_id", ""))
	var piece: Dictionary = pieces.get(piece_id, {})
	if piece.is_empty():
		return _fail(ERR_UNKNOWN_PIECE)
	if bool(piece.get("is_hero", false)):
		return _fail(ERR_NOT_BUYABLE)
	var flags: Dictionary = piece.get("flags", {})
	if not bool(flags.get("shop_eligible", true)):
		return _fail(ERR_NOT_BUYABLE)

	var cost := maxi(0, int(piece.get("cost", 0)))
	if int(player.gold) < cost:
		return _fail(ERR_NOT_ENOUGH_GOLD)

	var placement: Dictionary = _resolve_target(state, side, player, target)
	if not placement.ok:
		return placement

	player.gold -= cost
	player.shop_slots[slot_index] = {}
	player.shop_owned[piece_id] = int(player.shop_owned.get(piece_id, 0)) + 1

	var star: int = clampi(int(slot.get("star", 1)), 1, 3)
	if str(placement["kind"]) == TARGET_BOARD:
		var cell: Vector2i = placement["cell"]
		var unit_id := _next_unit_id(player, piece_id)
		var unit = _make_unit(
			unit_id, piece_id, piece, side, cell, star, {}, state.star_scaling,
			[], 0, abilities
		)
		unit.entry_seq = state.next_entry_seq()
		if not state.board.place(unit_id, cell):
			# 理论上已校验过占用；回滚，避免半途状态。
			player.gold += cost
			player.shop_slots[slot_index] = slot
			player.shop_owned[piece_id] = maxi(0, int(player.shop_owned[piece_id]) - 1)
			return _fail(ERR_OCCUPIED)
		player.add_unit(unit)
		var merged := MergeRulesScript.try_merge(state, side, piece_id, star, pieces)
		# 先完成三合，再尝试发宝箱；备战席满则丢失（2026-12-10 用户确认）。
		var chest := ChestRulesScript.grant(state, side, star, -1, reward_rule)
		return _ok(piece_id, cost, TARGET_BOARD, cell, -1, unit_id, merged, chest)

	var bench_index: int = placement["index"]
	if not player.set_bench_piece(bench_index, piece_id, star, {}):
		player.gold += cost
		player.shop_slots[slot_index] = slot
		player.shop_owned[piece_id] = maxi(0, int(player.shop_owned[piece_id]) - 1)
		return _fail(ERR_INVALID_TARGET)
	var bench_merged := MergeRulesScript.try_merge(state, side, piece_id, star, pieces)
	return _ok(
		piece_id, cost, TARGET_BENCH, Vector2i(-1, -1), bench_index, "", bench_merged
	)


## 把备战席棋子部署到友方区域；当回合不能行动（召唤失调）。
static func deploy_from_bench(
	state,
	side: String,
	bench_index: int,
	cell: Vector2i,
	pieces: Dictionary,
	reward_rule: Dictionary = {},
	abilities: Dictionary = {}
) -> Dictionary:
	var gate := _check_turn(state, side)
	if not gate.ok:
		return gate
	var player = state.get_player(side)
	if player == null:
		return _fail(ERR_NO_MATCH)
	player.ensure_bench()

	if player.bench_is_chest(bench_index):
		return _fail(ERR_NOT_BUYABLE)
	var piece_id: String = player.bench_piece(bench_index)
	if piece_id == "":
		return _fail(ERR_BENCH_EMPTY)
	var star: int = player.bench_star(bench_index)
	var bonuses: Dictionary = player.bench_bonuses(bench_index)
	var enhancements: Array[String] = player.bench_enhancements(bench_index)
	var stealth: int = player.bench_stealth(bench_index)
	var keywords: Dictionary = player.bench_keywords(bench_index)
	var treasure_id: String = player.bench_treasure(bench_index)
	# 救命毫毛救回的棋子：备战席条目保留原 unit_id / entry_seq / origin / 已失效状态；
	# 再上阵时沿用原身份，绑定不断。普通商店棋子这些字段为空，照旧生成新 id。
	var stored_unit_id: String = player.bench_unit_id(bench_index)
	var stored_entry_seq: int = player.bench_entry_seq(bench_index)
	var stored_origins: Dictionary = player.bench_enhancement_origins(bench_index)
	var stored_spent: bool = player.bench_haomao_spent(bench_index)
	var stored_limited: Array = player.bench_limited_used(bench_index)
	var piece: Dictionary = pieces.get(piece_id, {})
	if piece.is_empty():
		return _fail(ERR_UNKNOWN_PIECE)
	if bool(piece.get("is_hero", false)):
		return _fail(ERR_NOT_BUYABLE)

	var placement: Dictionary = _resolve_target(
		state, side, player, {"kind": TARGET_BOARD, "cell": cell}
	)
	if not placement.ok:
		return placement

	var unit_id := stored_unit_id if stored_unit_id != "" else _next_unit_id(player, piece_id)
	var unit = _make_unit(
		unit_id, piece_id, piece, side, cell, star, bonuses, state.star_scaling,
		enhancements, stealth, abilities, keywords, treasure_id,
		stored_origins, stored_spent, stored_limited
	)
	unit.entry_seq = stored_entry_seq if stored_entry_seq > 0 else state.next_entry_seq()
	if not state.board.place(unit_id, cell):
		return _fail(ERR_OCCUPIED)
	player.add_unit(unit)
	player.set_bench_piece(bench_index, "")
	var merged := MergeRulesScript.try_merge(state, side, piece_id, star, pieces)
	# 从备战席部署：宝箱优先放回刚空出的格子；被合成棋子占走时找下一个空格。
	var chest := ChestRulesScript.grant(state, side, star, bench_index, reward_rule)
	return _ok(piece_id, 0, TARGET_BOARD, cell, bench_index, unit_id, merged, chest)


## 某方现在能否把棋子放到这格（友方区域 + 空格）。
static func can_place_on_board(state, side: String, cell: Vector2i) -> bool:
	if state == null or state.board == null:
		return false
	if not state.is_friendly_cell(side, cell):
		return false
	if state.board.is_occupied(cell):
		return false
	var player = state.get_player(side)
	if player == null:
		return false
	return player.board_piece_count() < player.board_piece_cap()


static func _check_turn(state, side: String) -> Dictionary:
	if state == null:
		return _fail(ERR_NO_MATCH)
	if state.is_match_over() or state.phase != MatchFlowScript.PHASE_TURN_ACTIONS:
		return _fail(ERR_PHASE)
	if state.is_pending_merge():
		return _fail(ERR_PENDING_MERGE)
	if state.is_pending_chest():
		return _fail(ChestRulesScript.ERR_PENDING_CHEST)
	if side != state.active_side:
		return _fail(ERR_NOT_YOUR_TURN)
	return {"ok": true, "error_code": ""}


static func _resolve_target(state, side: String, player, target: Dictionary) -> Dictionary:
	var kind := str(target.get("kind", ""))
	if kind == TARGET_BOARD:
		var cell = target.get("cell", null)
		if typeof(cell) != TYPE_VECTOR2I:
			return _fail(ERR_INVALID_TARGET)
		var board_cell: Vector2i = cell
		if not state.is_friendly_cell(side, board_cell):
			return _fail(ERR_INVALID_TARGET)
		if state.board.is_occupied(board_cell):
			return _fail(ERR_OCCUPIED)
		# 棋盘普通棋子上限：英雄不计，初始 7，每解锁一个备战格 +1。
		if player.board_piece_count() >= player.board_piece_cap():
			return _fail(ERR_BOARD_CAP)
		return {"ok": true, "error_code": "", "kind": TARGET_BOARD, "cell": board_cell}

	if kind == TARGET_BENCH:
		player.ensure_bench()
		var index = target.get("index", null)
		if typeof(index) != TYPE_INT and typeof(index) != TYPE_FLOAT:
			return _fail(ERR_INVALID_TARGET)
		var bench_index := int(index)
		if not player.is_valid_bench_index(bench_index):
			return _fail(ERR_INVALID_TARGET)
		if player.is_bench_locked(bench_index):
			return _fail(ERR_BENCH_LOCKED)
		if not player.is_bench_empty(bench_index):
			return _fail(ERR_BENCH_FULL)
		return {"ok": true, "error_code": "", "kind": TARGET_BENCH, "index": bench_index}

	return _fail(ERR_INVALID_TARGET)


static func _make_unit(
	unit_id: String,
	piece_id: String,
	piece: Dictionary,
	side: String,
	cell: Vector2i,
	star: int,
	bonuses: Dictionary,
	star_scaling: Dictionary,
	enhancements: Array = [],
	stealth := 0,
	abilities: Dictionary = {},
	keywords: Dictionary = {},
	treasure_id := "",
	enhancement_origins: Dictionary = {},
	haomao_spent := false,
	limited_used: Array = []
):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, piece_id, piece, side, cell, star, bonuses)
	# 救回保管的身份/绑定字段：普通部署为空，保持默认新单位。
	unit.enhancement_origins = enhancement_origins.duplicate(true)
	unit.haomao_spent = bool(haomao_spent)
	LimitedSkillRulesScript.set_used(unit, limited_used)
	# 完整关键词状态覆盖；空表示沿用棋子固有词条。
	if not keywords.is_empty():
		KeywordRulesScript.restore_keyword_state(unit, keywords)
	KeywordRulesScript.apply_innate_star_values(unit, piece)
	unit.set_enhancements(enhancements)
	EnhancementRulesScript.apply_traits(unit, enhancements, abilities)
	unit.equip_treasure(str(treasure_id))
	if int(stealth) > 0:
		unit.begin_stealth(int(stealth))
	StealthRulesScript.apply_on_deploy(unit, abilities)
	StarRulesScript.apply_to_unit(unit, piece, star_scaling)
	# 新上阵：召唤失调（先攻词条除外）。
	KeywordRulesScript.mark_summoned(unit)
	return unit


static func _next_unit_id(player, piece_id: String) -> String:
	player.unit_serial = int(player.unit_serial) + 1
	return "%s_%s_%d" % [player.side, piece_id, int(player.unit_serial)]


static func _ok(
	piece_id: String,
	cost: int,
	target_kind: String,
	cell: Vector2i,
	bench_index: int,
	unit_id: String,
	merge: Dictionary = {},
	chest: Dictionary = {}
) -> Dictionary:
	return {
		"ok": true,
		"error_code": "",
		"piece_id": piece_id,
		"cost": cost,
		"target_kind": target_kind,
		"cell": cell,
		"bench_index": bench_index,
		"unit_id": unit_id,
		"merge": merge,
		"chest": chest,
	}


static func _fail(error_code: String) -> Dictionary:
	return {
		"ok": false,
		"error_code": error_code,
		"piece_id": "",
		"cost": 0,
		"target_kind": "",
		"cell": Vector2i(-1, -1),
		"bench_index": -1,
		"unit_id": "",
		"merge": {},
		"chest": {},
	}
