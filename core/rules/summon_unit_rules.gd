class_name SummonUnitRules
extends RefCounted

## 贝宁主动技能「唤犀」summon_unit（数据驱动，不按棋子 / 技能 id 判断）：
## - 主动、费用按当前星级（`gold_cost_by_star`，回退 `gold_cost`）+ 本回合行动；
##   自施放无 target；每只各自计、每回合限一次
##   （由行动额度天然保证：成功即 mark_action_skill_used，同回合再放 ERR_CANNOT_ACT）。
## - 施放前提：贝宁位于友方区域内（己方最下两行：player 6-7 / enemy 0-1，
##   用 state.is_friendly_cell(caster.side, caster.pos)）。
## - 效果：按自己的棋盘方向在紧邻右侧格召唤 1 枚 1★ 犀玉（side-aware：
##   player 右 = col+1，enemy 右 = col-1，同一 row）。
## - 失败条件（失败零副作用、不扣金不耗行动）：不在友方区域内 /
##   右侧格被占用（单位、墙、地面宝器）或出界 / 棋盘普通棋子上限已满。
## - 召唤后自动调用 MergeRules.try_merge（犀玉可三合，最高 3★；不触发宝箱，
##   因为召唤出的就是 1★；不调 check_match_end）。
## - 公开事件 summon（恰好 8 字段，全量累积 state.summon_events / summon_seq）：
##   {type:"summon", caster_id, ability_id, unit_id, def_id, star, side, cell:{col,row}}。
## - 纯逻辑：不碰场景树 / 输入 / 网络 / 文件 IO / 随机。

const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const StarRulesScript := preload("res://core/rules/star_rules.gd")
const KeywordRulesScript := preload("res://core/rules/keyword_rules.gd")
const MergeRulesScript := preload("res://core/rules/merge_rules.gd")
const ActionRulesScript := preload("res://core/rules/action_rules.gd")
const ImmobilizeRulesScript := preload("res://core/rules/immobilize_rules.gd")
const AbilityCostRulesScript := preload("res://core/rules/ability_cost_rules.gd")

const EFFECT_SUMMON_UNIT := "summon_unit"
const PHASE_TURN_ACTIONS := "TURN_ACTIONS"
const ACTION_COST_ACTION := "action"
const PLACEMENT_ADJACENT_RIGHT := "adjacent_right"
const EVENT_SUMMON := "summon"
const EVENT_FIELDS := [
	"type", "caster_id", "ability_id", "unit_id", "def_id", "star", "side", "cell",
]

const ERR_NO_MATCH := "ERR_NO_MATCH"
const ERR_PHASE := "ERR_PHASE"
const ERR_PENDING_MERGE := "ERR_PENDING_MERGE"
const ERR_PENDING_CHEST := "ERR_PENDING_CHEST"
const ERR_NO_CASTER := "ERR_NO_CASTER"
const ERR_NOT_YOUR_TURN := "ERR_NOT_YOUR_TURN"
const ERR_NO_EFFECT := "ERR_NO_EFFECT"
const ERR_CANNOT_ACT := "ERR_CANNOT_ACT"
const ERR_NOT_ENOUGH_GOLD := "ERR_NOT_ENOUGH_GOLD"
const ERR_NOT_IN_FRIENDLY_ZONE := "ERR_NOT_IN_FRIENDLY_ZONE"
const ERR_SUMMON_CELL_BLOCKED := "ERR_SUMMON_CELL_BLOCKED"
const ERR_BOARD_CAP := "ERR_BOARD_CAP"
const ERR_OCCUPIED := "ERR_OCCUPIED"


# --- 数据读取 ---

static func effect_for(ability: Dictionary) -> Dictionary:
	if typeof(ability) != TYPE_DICTIONARY:
		return {}
	var raw = ability.get("effects", [])
	if typeof(raw) != TYPE_ARRAY:
		return {}
	for item in raw:
		if typeof(item) == TYPE_DICTIONARY \
			and str((item as Dictionary).get("type", "")) == EFFECT_SUMMON_UNIT:
			return item
	return {}


static func is_summon_ability(ability: Dictionary) -> bool:
	return not effect_for(ability).is_empty()


static func piece_id_for(ability: Dictionary) -> String:
	return str(effect_for(ability).get("piece_id", ""))


static func star_for(ability: Dictionary) -> int:
	return clampi(int(effect_for(ability).get("star", 1)), 1, 3)


static func count_for(ability: Dictionary) -> int:
	return int(effect_for(ability).get("count", 1))


static func placement_for(ability: Dictionary) -> String:
	return str(effect_for(ability).get("placement", ""))


static func require_friendly_zone(ability: Dictionary) -> bool:
	return bool(effect_for(ability).get("require_friendly_zone", true))


static func gold_cost_for(ability: Dictionary, star := 1) -> int:
	return AbilityCostRulesScript.gold_cost_for(ability, star)


# --- 几何 ---

## 己方棋盘方向上的「右」一步：player (1,0)，enemy (-1,0)。
static func right_step(side: String) -> Vector2i:
	return Vector2i(-1, 0) if side == "enemy" else Vector2i(1, 0)


static func target_cell_for(caster) -> Vector2i:
	if caster == null:
		return Vector2i(-1, -1)
	return Vector2i(caster.pos) + right_step(str(caster.side))


# --- 校验 ---

## 施放前置校验（顺序固定，失败零副作用）；返回 "" 或错误码。
## 1. state 为空 → ERR_NO_MATCH
## 2. 非 summon_unit / 非 active / action_cost 非 action / 非法 placement 或 count → ERR_NO_EFFECT
## 3. pending_merge → ERR_PENDING_MERGE；pending_chest → ERR_PENDING_CHEST
## 4. 对局已结束 / 非 TURN_ACTIONS → ERR_PHASE
## 5. caster 不存在 / 不存活 / 不在棋盘 / 英雄 → ERR_NO_CASTER
## 6. 非当前回合方 → ERR_NOT_YOUR_TURN
## 7. caster 不含该技能 id → ERR_NO_EFFECT
## 8. 定身封 action_skill 或行动技能额度已用 → ERR_CANNOT_ACT
## 9. 金币不足 → ERR_NOT_ENOUGH_GOLD
## 10. 不在友方区域 → ERR_NOT_IN_FRIENDLY_ZONE
## 11. 右侧格出界或被占用（单位 / 墙 / 地面宝器）→ ERR_SUMMON_CELL_BLOCKED
## 12. 棋盘普通棋子上限已满 → ERR_BOARD_CAP
static func check(state, caster, ability: Dictionary) -> String:
	if state == null:
		return ERR_NO_MATCH
	if not is_summon_ability(ability):
		return ERR_NO_EFFECT
	if str(ability.get("type", "")) != "active":
		return ERR_NO_EFFECT
	if str(ability.get("action_cost", ACTION_COST_ACTION)) != ACTION_COST_ACTION:
		return ERR_NO_EFFECT
	if placement_for(ability) != PLACEMENT_ADJACENT_RIGHT or count_for(ability) != 1:
		return ERR_NO_EFFECT
	if state.is_pending_merge():
		return ERR_PENDING_MERGE
	if state.is_pending_chest():
		return ERR_PENDING_CHEST
	if state.is_match_over() or str(state.phase) != PHASE_TURN_ACTIONS:
		return ERR_PHASE
	if caster == null or not caster.is_alive() or bool(caster.is_hero):
		return ERR_NO_CASTER
	if state.board == null \
		or str(state.board.unit_at(caster.pos)) != str(caster.battle_unit_id):
		return ERR_NO_CASTER
	if str(caster.side) != str(state.active_side):
		return ERR_NOT_YOUR_TURN
	var ability_id := str(ability.get("id", ""))
	if ability_id == "" or not caster.abilities.has(ability_id):
		return ERR_NO_EFFECT
	if ImmobilizeRulesScript.blocks(caster, "action_skill") \
		or not ActionRulesScript.can_use_action_skill(caster):
		return ERR_CANNOT_ACT
	var side := str(caster.side)
	var player = state.get_player(side)
	if player == null:
		return ERR_NOT_YOUR_TURN
	if int(player.gold) < gold_cost_for(ability, int(caster.star)):
		return ERR_NOT_ENOUGH_GOLD
	if require_friendly_zone(ability) \
		and not state.is_friendly_cell(side, caster.pos):
		return ERR_NOT_IN_FRIENDLY_ZONE
	var cell := target_cell_for(caster)
	if not state.board.is_inside(cell) or state.board.is_occupied(cell):
		return ERR_SUMMON_CELL_BLOCKED
	if player.board_piece_count() >= player.board_piece_cap():
		return ERR_BOARD_CAP
	return ""


static func can_cast(state, caster, ability: Dictionary) -> bool:
	return check(state, caster, ability) == ""


## UI 技能栏详情用：等价于 check（失败返回错误码，可释放返回 ""）。
static func can_cast_any(state, caster, ability: Dictionary) -> String:
	return check(state, caster, ability)


# --- 施放 ---

## 施放唤犀：成功才建单位、扣金、耗行动、记 summon 事件，并自动检查犀玉三合。
## 返回 {ok, error_code, events, unit_id, piece_id, star, cell, side, caster_id,
##       ability_id, merge}；失败时字段齐全零值。
static func apply(
	state, caster_id: String, ability: Dictionary, pieces: Dictionary,
	abilities: Dictionary = {}
) -> Dictionary:
	if state == null:
		return fail(ERR_NO_MATCH)
	var caster = state.find_unit(caster_id)
	var code := check(state, caster, ability)
	if code != "":
		return fail(code)
	var piece_id := piece_id_for(ability)
	var piece: Dictionary = _resolve_piece(pieces, piece_id)
	if piece.is_empty():
		return fail(ERR_NO_EFFECT)
	var side := str(caster.side)
	var player = state.get_player(side)
	if player == null:
		return fail(ERR_NOT_YOUR_TURN)
	var cell := target_cell_for(caster)
	var star := star_for(ability)
	var unit_id := _place_summoned_unit(
		state, player, caster, ability, piece_id, piece, cell, star
	)
	if unit_id == "":
		return fail(ERR_OCCUPIED)
	var ability_id := str(ability.get("id", ""))
	var event := build_event(
		str(caster.battle_unit_id), ability_id, unit_id, piece_id, star, side, cell
	)
	record_events(state, [event])
	var merge: Dictionary = MergeRulesScript.try_merge(state, side, piece_id, star, pieces)
	return _success_result(
		caster, ability_id, event, unit_id, piece_id, star, cell, merge
	)


static func _resolve_piece(pieces: Dictionary, piece_id: String) -> Dictionary:
	if typeof(pieces) != TYPE_DICTIONARY:
		return {}
	var raw_piece = pieces.get(piece_id, {})
	return raw_piece if typeof(raw_piece) == TYPE_DICTIONARY else {}


## 建单位、落盘、入账、扣金、耗行动；place 失败回滚 serial / entry_seq 并返回 ""。
static func _place_summoned_unit(
	state, player, caster, ability: Dictionary, piece_id: String,
	piece: Dictionary, cell: Vector2i, star: int
) -> String:
	var old_serial := int(player.unit_serial)
	var old_entry_seq := int(state.entry_seq_counter)
	var unit_id := _next_unit_id(player, piece_id)
	var unit = _make_unit(
		unit_id, piece_id, piece, str(caster.side), cell, star, state.star_scaling
	)
	unit.entry_seq = state.next_entry_seq()
	if not state.board.place(unit_id, cell):
		player.unit_serial = old_serial
		state.entry_seq_counter = old_entry_seq
		return ""
	player.add_unit(unit)
	player.gold = maxi(0, int(player.gold) - gold_cost_for(ability, int(caster.star)))
	caster.mark_action_skill_used()
	return unit_id


static func _success_result(
	caster, ability_id: String, event: Dictionary, unit_id: String,
	piece_id: String, star: int, cell: Vector2i, merge: Dictionary
) -> Dictionary:
	return {
		"ok": true,
		"error_code": "",
		"events": [event],
		"unit_id": unit_id,
		"piece_id": piece_id,
		"star": star,
		"cell": cell,
		"side": str(caster.side),
		"caster_id": str(caster.battle_unit_id),
		"ability_id": ability_id,
		"merge": merge,
	}


## 新召唤单位：1★ 犀玉，带召唤失调（先攻不适用，走通用 mark_summoned）。
static func _make_unit(
	unit_id: String, piece_id: String, piece: Dictionary, side: String,
	cell: Vector2i, star: int, star_scaling: Dictionary
):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, piece_id, piece, side, cell, star)
	StarRulesScript.apply_to_unit(unit, piece, star_scaling)
	KeywordRulesScript.mark_summoned(unit)
	return unit


static func _next_unit_id(player, piece_id: String) -> String:
	player.unit_serial = int(player.unit_serial) + 1
	return "%s_%s_%d" % [player.side, piece_id, int(player.unit_serial)]


# --- 公开事件 ---

static func build_event(
	caster_id: String, ability_id: String, unit_id: String, def_id: String,
	star: int, side: String, cell: Vector2i
) -> Dictionary:
	return {
		"type": EVENT_SUMMON,
		"caster_id": caster_id,
		"ability_id": ability_id,
		"unit_id": unit_id,
		"def_id": def_id,
		"star": int(star),
		"side": side,
		"cell": {"col": int(cell.x), "row": int(cell.y)},
	}


static func record_events(state, events: Array) -> void:
	if state == null or events.is_empty():
		return
	if not ("summon_events" in state):
		return
	var all: Array = state.summon_events
	for event in events:
		all.append(event)
	state.summon_events = all
	state.summon_seq = all.size()


static func recorded_events(state) -> Array:
	if state == null or not ("summon_events" in state):
		return []
	var raw = state.summon_events
	return raw if raw is Array else []


static func recorded_seq(state) -> int:
	if state == null or not ("summon_seq" in state):
		return 0
	return maxi(0, int(state.summon_seq))


static func fail(error_code: String) -> Dictionary:
	return {
		"ok": false,
		"error_code": error_code,
		"events": [],
		"unit_id": "",
		"piece_id": "",
		"star": 0,
		"cell": Vector2i(-1, -1),
		"side": "",
		"caster_id": "",
		"ability_id": "",
		"merge": {},
	}
