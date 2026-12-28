class_name MergeRules
extends RefCounted

## 三合一规则（纯逻辑，2026-12-09 用户确认）。
##
## - 3 枚同名同星 → 1 枚高 1 星；最高 3★。
## - 只算己方棋盘普通棋子 + 备战席；商店格不参与；英雄不参与。
## - 合成后先去备战席：优先下排最左，再上排最左。
## - 备战席满时，让玩家在己方两行选空格；选完才继续。
## - 若己方两行也没有空格：整组棋子回收，按被吃掉的份数返还共享池。
## - 合成后召唤失调（先攻词条除外）；2★ 放到棋盘/备战席的那一刻再检查 3★。
## - 三枚的永久增益相加，带到新棋子（未来 buff）。
##
## 不碰场景树、输入、网络、文件 IO。

const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const ShopPoolRulesScript := preload("res://core/rules/shop_pool_rules.gd")
const StarRulesScript := preload("res://core/rules/star_rules.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const KeywordRulesScript := preload("res://core/rules/keyword_rules.gd")
const StealthRulesScript := preload("res://core/rules/stealth_rules.gd")
const EnhancementRulesScript := preload("res://core/rules/enhancement_rules.gd")
const ProtectionShieldRulesScript := preload("res://core/rules/protection_shield_rules.gd")
const ImmobilizeRulesScript := preload("res://core/rules/immobilize_rules.gd")
const FatianRulesDataScript := preload("res://core/rules/fatian_rules_data.gd")
const ShenwaiRulesScript := preload("res://core/rules/shenwai_rules.gd")
const AnjianWallRulesScript := preload("res://core/rules/anjian_wall_rules.gd")

const MERGE_COUNT := 3
const MAX_STAR := 3

const ERR_NO_MATCH := "ERR_NO_MATCH"
const ERR_PHASE := "ERR_PHASE"
const ERR_NOT_YOUR_TURN := "ERR_NOT_YOUR_TURN"
const ERR_PENDING_MERGE := "ERR_PENDING_MERGE"
const ERR_PENDING_CHEST := "ERR_PENDING_CHEST"
const ERR_NO_PENDING := "ERR_NO_PENDING"
const ERR_INVALID_CELL := "ERR_INVALID_CELL"
const ERR_OCCUPIED := "ERR_OCCUPIED"
const ERR_UNKNOWN_PIECE := "ERR_UNKNOWN_PIECE"
const ERR_MAX_STAR := "ERR_MAX_STAR"


## 购买/部署后调用：从 star 级开始连续检查三合一。
## 返回 {ok, error_code, merges: Array, pending: bool, recycled: bool}。
static func try_merge(state, side: String, piece_id: String, star: int, pieces: Dictionary) -> Dictionary:
	if state == null or state.board == null:
		return _fail(ERR_NO_MATCH)
	var player = state.get_player(side)
	if player == null:
		return _fail(ERR_NO_MATCH)
	var piece: Dictionary = pieces.get(piece_id, {})
	# 召唤物（身外化身分身等）永不参与三合，防回归显式守卫。
	var flags = piece.get("flags", {})
	var summon_only: bool = typeof(flags) == TYPE_DICTIONARY \
		and bool((flags as Dictionary).get("summon_only", false))
	if piece.is_empty() or bool(piece.get("is_hero", false)) or summon_only:
		return _fail(ERR_UNKNOWN_PIECE)

	var current_star := clampi(star, 1, MAX_STAR)
	var merges: Array = []
	var recycled := false
	while current_star < MAX_STAR:
		var copies := _collect_copies(state, side, piece_id, current_star, pieces)
		if copies.size() < MERGE_COUNT:
			break
		var selected: Array = copies.slice(0, MERGE_COUNT)
		var bonuses := StarRulesScript.merge_bonuses(selected)
		var enhancements := _merge_enhancements(selected)
		var stealth := _merge_stealth(selected)
		var keywords := _merge_keywords(selected)
		var next_star := current_star + 1
		# 星级固有词条值（如减伤 2/4/6）：按合成后的星级覆盖关键词数值。
		keywords = KeywordRulesScript.apply_star_keyword_values(keywords, piece, next_star)
		var treasure_id := _merge_treasure(selected)
		var sources: Array = []
		var old_wall_ids: Array = AnjianWallRulesScript.merge_source_unit_ids(player, selected)
		for copy in selected:
			sources.append({"kind": str(copy.get("kind", "")),
				"cell": copy.get("cell", Vector2i(-1, -1)), "index": int(copy.get("index", -1)),
				"piece_id": piece_id, "star": current_star})
			_remove_copy(state, player, copy)
		var placement := _place_merged(
			state, side, player, piece_id, next_star, bonuses, enhancements, stealth, keywords,
			treasure_id, old_wall_ids
		)
		placement.merge({
			"side": side, "from_star": current_star, "to_star": next_star,
			"bonuses": bonuses, "enhancements": enhancements, "stealth": stealth,
			"keywords": keywords.duplicate(true), "treasure_id": treasure_id, "sources": sources,
		}, true)
		merges.append(placement.duplicate(true))
		if str(placement.get("kind", "")) == "recycled":
			recycled = true
			break
		if str(placement.get("kind", "")) != "bench":
			# pending：等玩家选落点；放下后再检查下一星级。
			break
		current_star = next_star

	if not merges.is_empty():
		state.merge_events = merges.duplicate(true)
		state.merge_seq = int(state.merge_seq) + 1

	return {
		"ok": true,
		"error_code": "",
		"merges": merges,
		"pending": state.is_pending_merge(),
		"recycled": recycled,
	}


## 玩家为待放置的合成棋子选一个己方两行空格。
static func place_pending(
	state, side: String, cell: Vector2i, pieces: Dictionary, abilities: Dictionary = {}
) -> Dictionary:
	if state == null or state.board == null:
		return _fail(ERR_NO_MATCH)
	if state.is_match_over() or state.phase != MatchFlowScript.PHASE_TURN_ACTIONS:
		return _fail(ERR_PHASE)
	if state.is_pending_chest():
		return _fail(ERR_PENDING_CHEST)
	if not state.is_pending_merge():
		return _fail(ERR_NO_PENDING)
	if side != state.pending_merge_side():
		return _fail(ERR_NOT_YOUR_TURN)

	var pending: Dictionary = state.pending_merge
	var piece_id := str(pending.get("piece_id", ""))
	var star: int = clampi(int(pending.get("star", 1)), 1, MAX_STAR)
	var bonuses: Dictionary = pending.get("bonuses", {})
	var enhancements: Array = pending.get("enhancements", [])
	var stealth: int = maxi(0, int(pending.get("stealth", 0)))
	var keywords: Dictionary = pending.get("keywords", {}) \
		if typeof(pending.get("keywords", {})) == TYPE_DICTIONARY else {}
	var treasure_id := str(pending.get("treasure_id", ""))
	var piece: Dictionary = pieces.get(piece_id, {})
	if piece.is_empty():
		return _fail(ERR_UNKNOWN_PIECE)
	if not state.is_friendly_cell(side, cell):
		return _fail(ERR_INVALID_CELL)
	if state.board.is_occupied(cell):
		return _fail(ERR_OCCUPIED)

	var player = state.get_player(side)
	var unit_id := str(pending.get("unit_id", ""))
	if unit_id == "": unit_id = _next_unit_id(player, piece_id)
	var unit = _make_unit(
		unit_id, piece_id, piece, side, cell, star, bonuses, state.star_scaling,
		enhancements, stealth, abilities, keywords, treasure_id
	)
	unit.entry_seq = state.next_entry_seq()
	if not state.board.place(unit_id, cell):
		return _fail(ERR_OCCUPIED)
	player.add_unit(unit)
	state.pending_merge = {}

	var follow := try_merge(state, side, piece_id, star, pieces)
	return {
		"ok": true,
		"error_code": "",
		"unit_id": unit_id,
		"piece_id": piece_id,
		"star": star,
		"merge": follow,
	}


## 待放置时可选的己方两行空格。
static func pending_cells(state, side: String) -> Array:
	var cells: Array = []
	if state == null or state.board == null:
		return cells
	for cell in state.friendly_cells(side):
		if not state.board.is_occupied(cell):
			cells.append(cell)
	return cells


static func _collect_copies(
	state, side: String, piece_id: String, star: int, pieces: Dictionary = {}
) -> Array:
	var player = state.get_player(side)
	var copies: Array = []
	if player == null:
		return copies

	var board_units: Array = []
	for unit in player.board_units():
		if unit == null or unit.is_hero:
			continue
		# 七十二变变身中的棋子不参与三合（既不能被吃，也不能成为合成结果）。
		if unit.is_transformed():
			continue
		# 法天象地 3×3 形态期间跳过三合、不触发宝箱（定稿 §3 B5）。
		if FatianRulesDataScript.is_active(unit):
			continue
		if str(unit.def_id) != piece_id or int(unit.star) != star:
			continue
		if not unit.is_alive():
			continue
		board_units.append(unit)
	board_units.sort_custom(func(a, b): return str(a.battle_unit_id) < str(b.battle_unit_id))
	for unit in board_units:
		copies.append({
			"kind": "board",
			"unit": unit,
			"cell": unit.pos,
			"bonuses": unit.bonuses.duplicate(true),
			"enhancements": unit.enhancements.duplicate(),
			"stealth": int(unit.active_stealth_turns()),
			"keywords": unit.keyword_stacks.duplicate(true),
			"treasure_id": str(unit.treasure_id),
		})

	player.ensure_bench()
	for i in player.bench.size():
		if player.bench_piece(i) != piece_id or player.bench_star(i) != star:
			continue
		# 旧备战席条目没有 keywords 时按棋子固有词条补全，保证合并结果是完整状态。
		var bench_keywords: Dictionary = player.bench_keywords(i)
		if bench_keywords.is_empty():
			bench_keywords = KeywordRulesScript.innate_keywords(pieces.get(piece_id, {}), star)
		copies.append({
			"kind": "bench",
			"index": i,
			"bonuses": player.bench_bonuses(i),
			"enhancements": player.bench_enhancements(i),
			"stealth": player.bench_stealth(i),
			"keywords": bench_keywords,
			"treasure_id": player.bench_treasure(i),
		})
	return copies


static func _remove_copy(state, player, copy: Dictionary) -> void:
	if str(copy.get("kind", "")) == "board":
		var unit = copy.get("unit", null)
		if unit == null:
			return
		# 罩内棋子参与三合：读取 payload.ends_on_merge（缺省 true），为 true 时立即结束
		# （合成结果即使放回原格也不恢复）。
		ProtectionShieldRulesScript.end_on_merge(state, unit)
		# 定身不继承：三合结果新 unit_id 无旧 timed_effects，旧目标清理并记公开事件。
		ImmobilizeRulesScript.end_on_unit(state, unit, "merged")
		if state.board.unit_at(unit.pos) == unit.battle_unit_id:
			state.board.remove_at(unit.pos)
		player.remove_unit(unit.battle_unit_id)
		state.clear_marks_targeting(unit.battle_unit_id)
		# 身外化身：施法猴哥被三合吃掉（unit_id 消失）→ 其名下分身立即消散。
		ShenwaiRulesScript.dispel_for_caster(state, unit.battle_unit_id, "caster_merge")
	else:
		var bench_unit_id: String = str(player.bench_unit_id(int(copy.get("index", -1))))
		player.set_bench_piece(int(copy.get("index", -1)), "")
		if bench_unit_id != "":
			ShenwaiRulesScript.dispel_for_caster(state, bench_unit_id, "caster_merge")


static func _place_merged(
	state,
	side: String,
	player,
	piece_id: String,
	star: int,
	bonuses: Dictionary,
	enhancements: Array = [],
	stealth := 0,
	keywords: Dictionary = {},
	treasure_id := "", old_wall_ids: Array = []
) -> Dictionary:
	player.ensure_bench()
	var bench_index: int = player.first_empty_bench_for_merge()
	if bench_index >= 0:
		if player.set_bench_piece(bench_index, piece_id, star, bonuses, enhancements, stealth,
				keywords, treasure_id, AnjianWallRulesScript.reserve_merge_unit_id(
					state, player, old_wall_ids, piece_id)):
			return {"ok": true, "error_code": "", "kind": "bench", "piece_id": piece_id,
				"star": star, "index": bench_index, "enhancements": enhancements.duplicate(),
				"stealth": int(stealth), "keywords": keywords.duplicate(true),
				"treasure_id": str(treasure_id)}

	if pending_cells(state, side).is_empty():
		var copies := MERGE_COUNT * int(ShopPoolRulesScript.copies_for_star(star - 1))
		var returned := ShopPoolRulesScript.return_copies(state, side, piece_id, copies)
		return {"ok": true, "error_code": "", "kind": "recycled", "piece_id": piece_id,
			"star": star, "returned": returned}

	var pending_unit_id := AnjianWallRulesScript.reserve_merge_unit_id(state, player, old_wall_ids, piece_id)
	state.pending_merge = {"side": side, "piece_id": piece_id, "star": star,
		"bonuses": bonuses.duplicate(true), "enhancements": enhancements.duplicate(),
		"stealth": int(stealth)}
	if pending_unit_id != "": state.pending_merge["unit_id"] = pending_unit_id
	if not keywords.is_empty():
		state.pending_merge["keywords"] = keywords.duplicate(true)
	if str(treasure_id) != "":
		state.pending_merge["treasure_id"] = str(treasure_id)
	return {"ok": true, "error_code": "", "kind": "pending", "piece_id": piece_id,
		"star": star, "enhancements": enhancements.duplicate(), "stealth": int(stealth),
		"keywords": keywords.duplicate(true), "treasure_id": str(treasure_id)}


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
	treasure_id := ""
):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, piece_id, piece, side, cell, star, bonuses)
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
	KeywordRulesScript.mark_summoned(unit)
	return unit


static func _next_unit_id(player, piece_id: String) -> String:
	player.unit_serial = int(player.unit_serial) + 1
	return "%s_%s_%d" % [player.side, piece_id, int(player.unit_serial)]


## 三合保留隐身剩余半回合：取合并来源中的最大值。
static func _merge_stealth(selected: Array) -> int:
	var best := 0
	for copy in selected:
		best = maxi(best, int(copy.get("stealth", 0)))
	return best


## 三枚棋子的筋斗云强化合并：保留顺序、去重；已获得的强化不会丢失。
static func _merge_enhancements(selected: Array) -> Array:
	var merged: Array = []
	for copy in selected:
		var values = copy.get("enhancements", [])
		if not (values is Array):
			continue
		for value in values:
			var enhancement_id := str(value)
			if enhancement_id != "" and not merged.has(enhancement_id):
				merged.append(enhancement_id)
	return merged


## 三合保留宝器：取合并来源里第一件非空宝器（唯一同名宝器，天然只有一把）。
static func _merge_treasure(selected: Array) -> String:
	for copy in selected:
		var treasure_id := str(copy.get("treasure_id", ""))
		if treasure_id != "":
			return treasure_id
	return ""


## 三合关键词：取并集；可叠加的（荆棘）数值相加，其余只留 1 层。
static func _merge_keywords(selected: Array) -> Dictionary:
	var merged: Dictionary = {}
	for copy in selected:
		var values = copy.get("keywords", {})
		if typeof(values) != TYPE_DICTIONARY:
			continue
		for key in values:
			var keyword_id := str(key)
			var amount := maxi(0, int(values[key]))
			if keyword_id == "" or amount <= 0:
				continue
			if keyword_id == KeywordRulesScript.THORNS:
				merged[keyword_id] = mini(
					KeywordRulesScript.MAX_THORNS,
					int(merged.get(keyword_id, 0)) + amount
				)
			elif not merged.has(keyword_id):
				merged[keyword_id] = 1
	return merged


static func _fail(error_code: String) -> Dictionary:
	return {
		"ok": false,
		"error_code": error_code,
		"merges": [],
		"pending": false,
		"recycled": false,
	}
