class_name HealUnitRules
extends RefCounted

## 奶茶妹主动技能「续杯」heal_unit（数据驱动，不按棋子 / 技能 id 判断；推荐默认，待用户拍板）：
## - 免费技能：gold_cost 0、action_cost "none"；不占每回合行动、不扣金、不破隐；
##   每回合 1 次（按施法者 `free_ability_used_this_turn` 记，己方回合开始 begin_turn 重置）。
## - 可用条件：TURN_ACTIONS、自己回合、施法者存活、未被定身封 free_skill、本回合未用过该技能；
##   无视召唤失调、不要求未行动（沿用免费技能通用规则）。
## - 目标：棋盘存活友方单位（含自己；备战席 / 待放置 / 敌方不可选）；护罩内不可选
##   （沿用「罩内单位不能被任何技能选中（敌我双方）」）；按当前星级 allow_hero_by_star
##   决定英雄是否可选（1★ 英雄不可选 → ERR_HERO_NOT_ALLOWED；2★/3★ 可选）；
##   隐身友方 / 七十二变 / 法天象地 / 分身 作为普通单位可选；满血可选（healed=0 仍成功并计已用）。
## - 数值：英雄 → hero_heal_by_star；非英雄 → full_heal_by_star 为 true 时回满（amount = max_hp），
##   否则 heal_by_star；走 BattleUnit.heal()（钳到 max_hp、法天象地 / 变身 / pending_death 恢复沿用）。
##   不触发任何伤害 / 受击 / 护盾 / 荆棘 / 反击 / 死亡检查 / 抛硬币管线。
## - 事件 heal_unit（恰好 11 字段），全量累积 state.heal_events / heal_seq == size。
## - 纯逻辑：不碰场景树 / 输入 / 网络 / 文件 IO / 随机。

const ActionRulesScript := preload("res://core/rules/action_rules.gd")
const ProtectionShieldRulesScript := preload("res://core/rules/protection_shield_rules.gd")

const EFFECT_HEAL_UNIT := "heal_unit"
const PHASE_TURN_ACTIONS := "TURN_ACTIONS"
const TARGET_SELECTOR_ALLY_BOARD_ANY := "ally_board_any"
const FREE_SKILL_BLOCK := "free_skill"
const EVENT_HEAL_UNIT := "heal_unit"
const EVENT_FIELDS := [
	"type", "caster_id", "ability_id", "target_id", "target_cell",
	"star", "hp_before", "hp_after", "max_hp", "healed", "target_is_hero",
]

const ERR_NO_MATCH := "ERR_NO_MATCH"
const ERR_PHASE := "ERR_PHASE"
const ERR_NOT_YOUR_TURN := "ERR_NOT_YOUR_TURN"
const ERR_NO_CASTER := "ERR_NO_CASTER"
const ERR_NO_ABILITY := "ERR_NO_ABILITY"
const ERR_CANNOT_ACT := "ERR_CANNOT_ACT"
const ERR_ABILITY_USED_THIS_TURN := "ERR_ABILITY_USED_THIS_TURN"
const ERR_NO_TARGET := "ERR_NO_TARGET"
const ERR_INVALID_TARGET := "ERR_INVALID_TARGET"
const ERR_HERO_NOT_ALLOWED := "ERR_HERO_NOT_ALLOWED"
const ERR_NO_EFFECT := "ERR_NO_EFFECT"


# --- 数据读取 ---

static func effect_for(ability: Dictionary) -> Dictionary:
	if typeof(ability) != TYPE_DICTIONARY:
		return {}
	if str(ability.get("type", "")) != "active":
		return {}
	var raw = ability.get("effects", [])
	if typeof(raw) != TYPE_ARRAY:
		return {}
	for item in raw:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		if str((item as Dictionary).get("type", "")) == EFFECT_HEAL_UNIT:
			return item
	return {}


static func is_heal_ability(ability: Dictionary) -> bool:
	return not effect_for(ability).is_empty()


static func _star_int(raw: Variant, star: int) -> int:
	if typeof(raw) != TYPE_DICTIONARY:
		return 0
	var table: Dictionary = raw
	var key := str(clampi(star, 1, 3))
	var value = table.get(key, table.get(clampi(star, 1, 3), 0))
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
		return 0
	if float(value) != floor(float(value)):
		return 0
	return int(value)


static func _star_bool(raw: Variant, star: int) -> bool:
	if typeof(raw) != TYPE_DICTIONARY:
		return false
	var table: Dictionary = raw
	var key := str(clampi(star, 1, 3))
	var value = table.get(key, table.get(clampi(star, 1, 3), false))
	return typeof(value) == TYPE_BOOL and bool(value)


static func allow_hero_for(ability: Dictionary, star: int) -> bool:
	var effect := effect_for(ability)
	if effect.is_empty():
		return false
	return _star_bool(effect.get("allow_hero_by_star", {}), star)


static func is_full_heal_for(ability: Dictionary, star: int) -> bool:
	var effect := effect_for(ability)
	if effect.is_empty():
		return false
	return _star_bool(effect.get("full_heal_by_star", {}), star)


## 目标应恢复的生命量（调用方保证 1★ 英雄已于前置校验拒绝）。
static func heal_amount_for(
	ability: Dictionary, star: int, target_is_hero: bool, target_max_hp: int = 0
) -> int:
	var effect := effect_for(ability)
	if effect.is_empty():
		return 0
	if target_is_hero:
		return maxi(0, _star_int(effect.get("hero_heal_by_star", {}), star))
	if _star_bool(effect.get("full_heal_by_star", {}), star):
		return maxi(0, int(target_max_hp))
	return maxi(0, _star_int(effect.get("heal_by_star", {}), star))


# --- 校验 ---

## 免费技能此刻是否可释放（供 AbilityRules.can_use_free / 绿框高亮 / UI）。
static func can_use(state, caster, ability: Dictionary) -> bool:
	if state == null or caster == null or not is_heal_ability(ability):
		return false
	if state.is_match_over() or str(state.phase) != PHASE_TURN_ACTIONS:
		return false
	if not caster.is_alive() or str(caster.side) != str(state.active_side):
		return false
	if ActionRulesScript.is_frozen(caster):
		return false
	if ActionRulesScript.immobilize_blocks_action(caster, FREE_SKILL_BLOCK):
		return false
	var ability_id := str(ability.get("id", ""))
	if ability_id == "" or not caster.abilities.has(ability_id):
		return false
	return not caster.has_free_ability_used(ability_id)


static func can_target(state, caster, target, ability: Dictionary) -> bool:
	if state == null or caster == null or target == null:
		return false
	if not is_heal_ability(ability):
		return false
	if not target.is_alive() or str(target.side) != str(caster.side):
		return false
	if state.board == null \
		or str(state.board.unit_at(target.pos)) != str(target.battle_unit_id):
		return false
	if ProtectionShieldRulesScript.blocks_targeting(target):
		return false
	var star := clampi(int(caster.star), 1, 3)
	if bool(target.is_hero) and not allow_hero_for(ability, star):
		return false
	return true


## 当前合法目标：cell -> unit_id（供选目标手势 / UI）；不可用时返回空字典。
## 只要求 can_use（不要求可行动 / 不耗行动）；含自己、按星级英雄规则与护罩规则过滤。
static func targets(state, caster, ability: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	if state == null or caster == null or not is_heal_ability(ability):
		return result
	if not can_use(state, caster, ability):
		return result
	for target in state.units_by_entry(str(caster.side)):
		if target == null:
			continue
		if can_target(state, caster, target, ability):
			result[target.pos] = str(target.battle_unit_id)
	return result


## 当前合法目标 id 列表（按 units_by_entry 顺序；测试 / UI 辅助）。
static func valid_target_ids(state, caster, ability: Dictionary) -> Array[String]:
	var result: Array[String] = []
	for target_id in targets(state, caster, ability).values():
		result.append(str(target_id))
	return result


static func _check_cast(
	state, caster, target_id: String, ability: Dictionary
) -> String:
	if state.is_match_over() or str(state.phase) != PHASE_TURN_ACTIONS:
		return ERR_PHASE
	if str(caster.side) != str(state.active_side):
		return ERR_NOT_YOUR_TURN
	var ability_id := str(ability.get("id", ""))
	if ability_id == "" or not caster.abilities.has(ability_id):
		return ERR_NO_ABILITY
	if not caster.is_alive() or ActionRulesScript.is_frozen(caster) \
		or ActionRulesScript.immobilize_blocks_action(caster, FREE_SKILL_BLOCK):
		return ERR_CANNOT_ACT
	if caster.has_free_ability_used(ability_id):
		return ERR_ABILITY_USED_THIS_TURN
	var target = state.find_unit(target_id)
	if target == null:
		return ERR_NO_TARGET
	var star := clampi(int(caster.star), 1, 3)
	if bool(target.is_hero) and target.is_alive() and not allow_hero_for(ability, star):
		return ERR_HERO_NOT_ALLOWED
	if not can_target(state, caster, target, ability):
		return ERR_INVALID_TARGET
	return ""


# --- 施放 ---

## 施放续杯：成功才标记本回合已用并记录 heal_unit 事件；失败零副作用。
static func apply(
	state, caster_id: String, target_id: String, ability: Dictionary
) -> Dictionary:
	if state == null:
		return _fail(ERR_NO_MATCH)
	if not is_heal_ability(ability):
		return _fail(ERR_NO_EFFECT)
	var caster = state.find_unit(caster_id)
	if caster == null:
		return _fail(ERR_NO_CASTER)
	var code := _check_cast(state, caster, target_id, ability)
	if code != "":
		return _fail(code)
	var target = state.find_unit(target_id)
	var star := clampi(int(caster.star), 1, 3)
	var target_is_hero := bool(target.is_hero)
	var amount := heal_amount_for(ability, star, target_is_hero, int(target.max_hp))
	var hp_before := int(target.hp)
	var healed: int = target.heal(amount)
	var hp_after := int(target.hp)
	_spend_gold(state, caster, ability)
	caster.mark_free_ability_used(str(ability.get("id", "")))
	var event := build_event(
		caster, ability, target, star, hp_before, hp_after, healed, target_is_hero
	)
	record_events(state, [event])
	return _success(event)


## gold_cost 当前为 0（ConfigDB 校验）；仍按数据值扣 0，保持数据驱动。
## 前提：仅由 ConfigDB 数据校验保证 gold_cost == 0（免费技能），本函数与 _check_cast
## 未做金币充足校验；若未来放开非 0 费用，需在此前补 ERR_NOT_ENOUGH_GOLD 检查。
static func _spend_gold(state, caster, ability: Dictionary) -> void:
	var cost := maxi(0, int(ability.get("gold_cost", 0)))
	if cost <= 0:
		return
	var player = state.get_player(str(caster.side))
	if player != null:
		player.gold = maxi(0, int(player.gold) - cost)


# --- 公开事件 ---

static func build_event(
	caster, ability: Dictionary, target, star: int, hp_before: int,
	hp_after: int, healed: int, target_is_hero: bool
) -> Dictionary:
	return {
		"type": EVENT_HEAL_UNIT,
		"caster_id": str(caster.battle_unit_id),
		"ability_id": str(ability.get("id", "")),
		"target_id": str(target.battle_unit_id),
		"target_cell": {"col": int(target.pos.x), "row": int(target.pos.y)},
		"star": int(star),
		"hp_before": int(hp_before),
		"hp_after": int(hp_after),
		"max_hp": int(target.max_hp),
		"healed": int(healed),
		"target_is_hero": bool(target_is_hero),
	}


static func record_events(state, events: Array) -> void:
	if state == null or events.is_empty():
		return
	if not ("heal_events" in state):
		return
	var all: Array = state.heal_events
	for event in events:
		all.append(event)
	state.heal_events = all
	state.heal_seq = all.size()


static func recorded_events(state) -> Array:
	if state == null or not ("heal_events" in state):
		return []
	var raw = state.heal_events
	return raw if raw is Array else []


static func recorded_seq(state) -> int:
	if state == null or not ("heal_seq" in state):
		return 0
	return maxi(0, int(state.heal_seq))


static func _success(event: Dictionary) -> Dictionary:
	return {
		"ok": true,
		"error_code": "",
		"caster_id": str(event.get("caster_id", "")),
		"ability_id": str(event.get("ability_id", "")),
		"target_id": str(event.get("target_id", "")),
		"target_cell": event.get("target_cell", {}),
		"star": int(event.get("star", 0)),
		"hp_before": int(event.get("hp_before", 0)),
		"hp_after": int(event.get("hp_after", 0)),
		"max_hp": int(event.get("max_hp", 0)),
		"healed": int(event.get("healed", 0)),
		"target_is_hero": bool(event.get("target_is_hero", false)),
		"events": [event],
		"winner": "",
	}


static func _fail(error_code: String) -> Dictionary:
	return {"ok": false, "error_code": error_code, "events": []}
