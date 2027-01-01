class_name CloudRules
extends RefCounted

## 猴哥「筋斗云」主动技能（2026-12-12 用户确认开始实现）。
##
## 规则（docs/prompts/新棋子设计卡-猴哥.md §5，随机强化部分按 2026-12-12 确认）：
## - 0 金；不消耗本回合行动；每回合最多 1 次。
## - 激活：猴哥位于「敌方区域」（离自己最远的两行）时可用；留在该区域每回合可用。
## - 释放：选己方区域（自己最下两行）的一个空格，大范围移动到该格。
## - 归类为技能、不算普通移动/凌空（2026-12-18 用户确认）：不占普通移动/凌空的
##   行动次数（含三头六臂的普通移动额度），不调 mark_moved、不置 moved_this_turn、
##   不消耗行动；但它确实改变棋子所在格，因此凡"改变格子/位移（移动）"类触发效果
##   都算作移动触发（这类通用触发目前游戏里还没有，未来加入时适用）；
##   破隐、离开护罩格结束自己的护罩、地面宝器拾取等既有移动相关效果照旧；
##   不触发三合宝箱。
## - 获得 1 个当前星级、尚未拥有的随机强化；随机由 BattleRNG 注入（房主权威）。
##   强化效果尚未接入，只记录 id；三合保留（由 MergeRules 合并）。
## - 不占行动：召唤失调也能用（2026-12-13 通用规则）；冻结实现后普通棋子不能用。
## - 筋斗云是技能，不是部署（也不算普通移动/凌空）：不生成三合宝箱（S4 只在部署落盘时触发）。
##
## 纯逻辑：不碰场景树、输入、网络、文件 IO。

const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const TreasureRulesScript := preload("res://core/rules/treasure_rules.gd")
const ProtectionShieldRulesScript := preload("res://core/rules/protection_shield_rules.gd")
const ImmobilizeRulesScript := preload("res://core/rules/immobilize_rules.gd")
const HaomaoRulesDataScript := preload("res://core/rules/haomao_rules_data.gd")
const StatusSealRulesScript := preload("res://core/rules/status_seal_rules.gd")
const FatianRulesDataScript := preload("res://core/rules/fatian_rules_data.gd")
const ActionRulesScript := preload("res://core/rules/action_rules.gd")

const ERR_NO_MATCH := "ERR_NO_MATCH"
const ERR_PHASE := "ERR_PHASE"
const ERR_NOT_YOUR_TURN := "ERR_NOT_YOUR_TURN"
const ERR_NO_CASTER := "ERR_NO_CASTER"
const ERR_NO_ABILITY := "ERR_NO_ABILITY"
const ERR_PENDING_MERGE := "ERR_PENDING_MERGE"
const ERR_PENDING_CHEST := "ERR_PENDING_CHEST"
const ERR_SUMMONING_SICK := "ERR_SUMMONING_SICK"
const ERR_CANNOT_ACT := "ERR_CANNOT_ACT"
const ERR_ALREADY_USED := "ERR_ALREADY_USED"
const ERR_NOT_ACTIVATED := "ERR_NOT_ACTIVATED"
const ERR_NOT_ENOUGH_GOLD := "ERR_NOT_ENOUGH_GOLD"
const ERR_INVALID_CELL := "ERR_INVALID_CELL"
const ERR_OCCUPIED := "ERR_OCCUPIED"

const EFFECT_CLOUD_MOVE := "cloud_move"


## 数据里是否有 cloud_move 效果。
static func is_cloud_ability(ability: Dictionary) -> bool:
	if ability.is_empty() or str(ability.get("type", "")) != "active":
		return false
	var effects = ability.get("effects", [])
	if not (effects is Array):
		return false
	for effect in effects:
		if typeof(effect) == TYPE_DICTIONARY \
			and str(effect.get("type", "")) == EFFECT_CLOUD_MOVE:
			return true
	return false


## 敌方区域：对手的部署区（player 看 0–1 行，enemy 看 6–7 行）。
static func is_enemy_area_cell(state, side: String, cell: Vector2i) -> bool:
	if state == null or state.board == null:
		return false
	var other := "enemy" if side == "player" else "player"
	var rows: Vector2i = state.deployment_rows(other)
	return cell.y >= rows.x and cell.y <= rows.y


static func enemy_area_cells(state, side: String) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if state == null or state.board == null:
		return cells
	var other := "enemy" if side == "player" else "player"
	var rows: Vector2i = state.deployment_rows(other)
	for row in range(rows.x, rows.y + 1):
		for col in state.board.cols:
			cells.append(Vector2i(col, row))
	return cells


## 返回 "" 表示现在可用；否则返回错误码。
static func check(state, caster, ability: Dictionary) -> String:
	if state == null:
		return ERR_NO_MATCH
	if not is_cloud_ability(ability):
		return ERR_NO_ABILITY
	if state.is_match_over() or state.phase != MatchFlowScript.PHASE_TURN_ACTIONS:
		return ERR_PHASE
	if state.is_pending_merge():
		return ERR_PENDING_MERGE
	if state.is_pending_chest():
		return ERR_PENDING_CHEST
	if caster == null or not caster.is_alive():
		return ERR_NO_CASTER
	if caster.side != state.active_side:
		return ERR_NOT_YOUR_TURN
	# 法天象地 3×3 形态期间筋斗云不可用（定稿 §3 B8）；变回 1×1 后自然恢复。
	if FatianRulesDataScript.is_active(caster):
		return ERR_CANNOT_ACT
	# 不占行动：召唤失调不拦；Q13 B 冻结（英雄与普通棋子同一套）全禁，含免费技能。
	if ActionRulesScript.is_frozen(caster):
		return ERR_CANNOT_ACT
	# 定身术独立状态：定身期间免费技能也被禁（覆盖“免费技能无视召唤失调”通用规则）。
	if ImmobilizeRulesScript.blocks(caster, "free_skill"):
		return ERR_CANNOT_ACT
	if bool(caster.cloud_used_this_turn):
		return ERR_ALREADY_USED
	if not is_enemy_area_cell(state, caster.side, caster.pos):
		return ERR_NOT_ACTIVATED
	var player = state.get_player(caster.side)
	if player == null:
		return ERR_NOT_YOUR_TURN
	if int(player.gold) < maxi(0, int(ability.get("gold_cost", 0))):
		return ERR_NOT_ENOUGH_GOLD
	return ""


static func can_use(state, caster, ability: Dictionary) -> bool:
	return check(state, caster, ability) == ""


## 己方两行的所有可落格：空格；以及地面宝器格（仅猴哥可落并拾取）。
static func target_cells(state, caster, ability: Dictionary) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if check(state, caster, ability) != "":
		return cells
	for cell in state.friendly_cells(caster.side):
		var pos := Vector2i(cell)
		if not _can_land_cell(state, caster, pos):
			continue
		cells.append(pos)
	return cells


## 目标格此刻是否合法（位置可能已变化，释放前再校验一次）。
static func can_target_cell(state, caster, cell: Vector2i, ability: Dictionary) -> bool:
	if check(state, caster, ability) != "":
		return false
	if not state.is_friendly_cell(caster.side, cell):
		return false
	return _can_land_cell(state, caster, cell)


static func _can_land_cell(state, caster, cell: Vector2i) -> bool:
	if state == null or state.board == null:
		return false
	if state.board.has_ground_treasure(cell):
		return TreasureRulesScript.can_pick_up_ground(caster)
	return not state.board.is_occupied(cell)


## 释放筋斗云：传送到目标格（归类为技能，不算普通移动/凌空、不占普通移动次数、
## 不置 moved_this_turn；但改变所在格，可触发"换格/位移（移动）"类通用触发——当前无此类触发）
## + 本回合已用标记 + 随机强化 + 按配置概率自动装备宝器。
## 成功返回 from/to/enhancement_id/treasure_id/treasure_equipped；不扣行动、不触发宝箱。
static func apply(
	state,
	caster_id: String,
	cell: Vector2i,
	ability: Dictionary,
	rng = null,
	treasures: Dictionary = {},
	abilities: Dictionary = {}
) -> Dictionary:
	if state == null:
		return fail(ERR_NO_MATCH)
	var caster = state.find_unit(caster_id)
	var err := check(state, caster, ability)
	if err != "":
		return fail(err)
	if not can_target_cell(state, caster, cell, ability):
		return fail(ERR_OCCUPIED if state.board.is_occupied(cell) else ERR_INVALID_CELL)

	var from_cell: Vector2i = caster.pos
	var chest_ground: Dictionary = state.board.ground_treasure_at(cell)
	var picked_treasure := ""
	var picked_equipped := false
	var picked_enhancements: Array = []
	if not chest_ground.is_empty():
		# 地面宝器：只有猴哥能落；先拾取并装备/继承，再继续筋斗云自身结算。
		var picked: Dictionary = TreasureRulesScript.pickup_ground_treasure(
			state.board, caster, cell, abilities
		)
		if not bool(picked.get("ok", false)):
			return fail(ERR_OCCUPIED)
		picked_treasure = str(picked.get("treasure_id", ""))
		picked_equipped = bool(picked.get("equipped", false))
		picked_enhancements = (picked.get("retained", []) as Array).duplicate()
	else:
		if not state.board.move(from_cell, cell):
			return fail(ERR_OCCUPIED)
		caster.pos = cell
	# 筋斗云归类为技能、不算普通移动/凌空（不占普通移动次数、不置 moved_this_turn、
	# 不消耗行动）；但它确实改变棋子所在格：凡"改变格子/位移（移动）"类触发效果都算
	# 移动触发（当前无此类通用触发，未来适用）；离开原格时若在护罩内，护罩照旧提前结束。
	ProtectionShieldRulesScript.end_on_leave_cell(state, caster, from_cell, "moved")
	caster.cloud_used_this_turn = true
	# 隐身法：使用筋斗云立即破隐（位移本体照常结算）。
	caster.break_stealth()

	var player = state.get_player(caster.side)
	var gold_cost := maxi(0, int(ability.get("gold_cost", 0)))
	if player != null and gold_cost > 0:
		player.gold = maxi(0, int(player.gold) - gold_cost)

	var enhancement_id := _grant_enhancement(caster, ability, rng, abilities)
	# 宝器：任意星级均可按 chance 判定；唯一同名宝器全场最多存在一把。
	var treasure_grant: Dictionary = TreasureRulesScript.grant_from_cloud(
		state, caster, ability, treasures, rng
	)
	var granted_treasure_id := str(treasure_grant.get("treasure_id", ""))
	var granted_equipped := bool(treasure_grant.get("equipped", false))
	var treasure_id := granted_treasure_id if granted_equipped else picked_treasure
	var treasure_equipped := granted_equipped or picked_equipped
	var event := {
		"type": "cloud_used",
		"caster_id": caster_id,
		"ability_id": str(ability.get("id", "")),
		"from_cell": from_cell,
		"to_cell": cell,
		"enhancement_id": enhancement_id,
		"enhancement_added": enhancement_id != "",
		"treasure_id": treasure_id,
		"treasure_equipped": treasure_equipped,
		"treasure_picked_up": picked_treasure != "",
		"picked_enhancements": picked_enhancements,
	}
	state.cloud_events = [event]
	state.cloud_seq = int(state.cloud_seq) + 1
	return {
		"ok": true,
		"error_code": "",
		"caster_id": caster_id,
		"ability_id": str(ability.get("id", "")),
		"from": from_cell,
		"to": cell,
		"enhancement_id": enhancement_id,
		"treasure_id": treasure_id,
		"treasure_equipped": treasure_equipped,
		"treasure_picked_up": picked_treasure != "",
		"picked_enhancements": picked_enhancements,
		"events": [event],
	}


## 从当前星级、尚未拥有的强化里随机抽 1 个；抽满/无池返回 ""。
static func _grant_enhancement(
	caster, ability: Dictionary, rng = null, abilities: Dictionary = {}
) -> String:
	var pools = ability.get("enhancement_pools", {})
	if typeof(pools) != TYPE_DICTIONARY:
		return ""
	var star := clampi(int(caster.star), 1, 3)
	var pool = pools.get(str(star), [])
	if not (pool is Array):
		return ""
	var candidates: Array = []
	for value in pool:
		var enhancement_id := str(value)
		if enhancement_id == "" or caster.has_enhancement(enhancement_id):
			continue
		if not candidates.has(enhancement_id):
			candidates.append(enhancement_id)
	if candidates.is_empty():
		return ""
	var index := 0
	if rng != null and candidates.size() > 1:
		index = rng.randi_range(0, candidates.size() - 1)
	var picked := str(candidates[index])
	if not caster.add_enhancement(picked):
		return ""
	# 需要绑定原持有者的强化（如救命毫毛）：获得瞬间记录当前 unit_id。
	# 数据驱动：由强化 effects 的 bind_origin 效果声明，不按技能 id 判断机制。
	var granted_def: Dictionary = abilities.get(picked, {})
	if HaomaoRulesDataScript.binds_origin(granted_def):
		HaomaoRulesDataScript.record_origin(caster, picked)
	# 状态印章（金刚不坏「金」等）：由强化 effects 的 status_seal 声明，数据驱动。
	StatusSealRulesScript.register_for_enhancement(caster, granted_def)
	return picked


## 筋斗云当前星级是否还有可习得的强化（供测试/调试）。
static func remaining_enhancements(caster, ability: Dictionary) -> Array:
	var result: Array = []
	var pools = ability.get("enhancement_pools", {})
	if typeof(pools) != TYPE_DICTIONARY:
		return result
	var star := clampi(int(caster.star), 1, 3)
	var pool = pools.get(str(star), [])
	if not (pool is Array):
		return result
	for value in pool:
		var enhancement_id := str(value)
		if enhancement_id != "" and not caster.has_enhancement(enhancement_id) \
			and not result.has(enhancement_id):
			result.append(enhancement_id)
	return result


## 统一失败返回；MatchDirector 在进入规则前也会用。
static func fail(error_code: String) -> Dictionary:
	return {
		"ok": false,
		"error_code": error_code,
		"caster_id": "",
		"ability_id": "",
		"from": Vector2i.ZERO,
		"to": Vector2i.ZERO,
		"enhancement_id": "",
		"treasure_id": "",
		"treasure_equipped": false,
		"treasure_picked_up": false,
		"picked_enhancements": [],
		"events": [],
	}
