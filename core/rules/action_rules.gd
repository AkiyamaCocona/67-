class_name ActionRules
extends RefCounted

## 行动规则（H2 已确认部分）：
## - 召唤失调：新上阵/新召唤当回合不能行动。
## - 默认每回合最多一种行动：移动/普攻/主动技能；未执行称为“未行动”。
## - 独立行动额度（通用 effect `action_quota`，如猴哥 2★「三头六臂」）：
##   若单位持有额度类别，则每回合各类别分别可做一次（顺序任意、逐步实时校验）：
##   · move：普通移动/凌空 1 次（moved_this_turn 置位后不可再移动；筋斗云不算）；
##   · attack：普攻仍受风怒上限约束（无风怒 1 次，风怒 2 次）；
##   · action_skill：消耗行动的主动技能合计 1 次（隐身法/画地为牢/七十二变等）。
##   不消耗行动的技能（筋斗云/火眼金睛）不占类别额度，行为不变。
##   `has_acted_this_turn` 仍表示本回合做过任意行动（用于“未行动”判定等）。
## - 冻结（Q13 B 现行权威，decisions/0055 §6）：什么都不能动、英雄与普通棋子同一套，
##   禁移动 / 普攻 / 耗行动技能 / 免费技能 / 英雄技能 / 独立额度动作；自动消耗本回合行动。
## - 默认不反击（反击不在这里实现）。
## - 没有速度队列；行动顺序由玩家决定。
##
## 本文件是叶子规则模块（不 preload 其他规则），可被 ActionWindow / KeywordRules 等安全依赖。

const ACTION_MOVE := "move"
const ACTION_ATTACK := "attack"
const ACTION_SKILL := "action_skill"
const ACTION_CATEGORIES := [ACTION_MOVE, ACTION_ATTACK, ACTION_SKILL]
const WINDFURY_TRAIT := "windfury"
## 定身术状态（ImmobilizeRules.EFFECT_KIND）；叶子模块不 preload 规则，直接读 timed_effects。
const EFFECT_IMMOBILIZE := "immobilize"
## payload.blocks 缺省四类别全封锁（与 ImmobilizeRulesData.DEFAULT_BLOCKS 一致）。
const DEFAULT_IMMOBILIZE_BLOCKS := ["move", "attack", "action_skill", "free_skill"]
## 通用冻结状态（FreezeRules.EFFECT_KIND）：与定身术独立、效果集合一致。
const EFFECT_FREEZE := "freeze"
## Q13 B 全禁动作集合；定身术可共用此常量但不合并状态。
const FREEZE_BLOCKED_ACTIONS := [
	"move", "attack", "action_skill", "free_skill", "hero_skill", "quota_actions",
]


static func is_summoning_sick(unit) -> bool:
	return unit != null and bool(unit.entered_board_this_turn)


## 单位是否使用独立行动额度（持有 action_quota 声明的类别；如三头六臂）。
static func uses_separate_quotas(unit) -> bool:
	if unit == null:
		return false
	var raw = unit.action_quotas
	return typeof(raw) == TYPE_DICTIONARY and not (raw as Dictionary).is_empty()


## 单位是否拥有某一类独立行动额度（move / attack / action_skill）。
static func has_action_quota(unit, category: String) -> bool:
	if unit == null or category == "":
		return false
	var raw = unit.action_quotas
	if typeof(raw) != TYPE_DICTIONARY:
		return false
	return bool((raw as Dictionary).get(category, false))


## 单位是否处于通用冻结（Q13 B；七十二变按当前形态判定）。
static func is_frozen(unit) -> bool:
	return unit != null and unit.has_method("has_timed_effect") \
		and bool(unit.has_timed_effect(EFFECT_FREEZE))


## 基础可行动条件：存活、未冻结、未召唤失调（阵营由调用方检查）。
## 冻结一律拒绝全部行动（含英雄技能与三头六臂额度）；定身按类别在
## can_move / can_attack / can_use_action_skill 内判定（读 payload.blocks）。
static func _base_ready(unit) -> bool:
	if unit == null:
		return false
	if not unit.is_alive():
		return false
	if is_frozen(unit):
		return false
	if bool(unit.entered_board_this_turn):
		return false
	return true


## 单位是否处于定身（只读 timed_effects，供本叶子模块与 UI 复用）。
static func is_immobilized(unit) -> bool:
	return unit != null and unit.has_method("has_timed_effect") \
		and bool(unit.has_timed_effect(EFFECT_IMMOBILIZE))


## 定身 payload.blocks 声明的封锁类别（缺省四类别全封锁，兼容旧数据 / 恢复）。
static func immobilize_blocks(unit) -> Array:
	if not is_immobilized(unit) or not unit.has_method("get_timed_effect"):
		return []
	var effect = unit.get_timed_effect(EFFECT_IMMOBILIZE)
	if typeof(effect) != TYPE_DICTIONARY:
		return DEFAULT_IMMOBILIZE_BLOCKS.duplicate()
	var payload = (effect as Dictionary).get("payload", {})
	if typeof(payload) != TYPE_DICTIONARY:
		return DEFAULT_IMMOBILIZE_BLOCKS.duplicate()
	var raw = (payload as Dictionary).get("blocks", null)
	if typeof(raw) != TYPE_ARRAY:
		return DEFAULT_IMMOBILIZE_BLOCKS.duplicate()
	var result: Array = []
	for value in raw:
		var category := str(value)
		if category != "" and not result.has(category):
			result.append(category)
	return result


## 定身是否封锁某一行动类别（move / attack / action_skill / free_skill）。
static func immobilize_blocks_action(unit, category: String) -> bool:
	return category != "" and immobilize_blocks(unit).has(category)


## 本回合普攻上限：风怒 2 次，否则 1 次（独立额度不会增加攻击次数）。
static func max_attacks(unit) -> int:
	if unit == null:
		return 0
	if unit.has_trait(WINDFURY_TRAIT) \
		or int(unit.keyword_stacks.get(WINDFURY_TRAIT, 0)) > 0:
		return 2
	return 1


## 本回合还剩几次普攻。
## - 独立额度：按类别额度与风怒上限算（与 has_acted 无关）。
## - 已普攻过：按剩余次数算（风怒第二击）。
## - 已行动但没普攻：只有「移动后仍可普攻」的棋子在移动后保留攻击。
static func attacks_left(unit) -> int:
	if unit == null or not unit.is_alive():
		return 0
	var cap := max_attacks(unit)
	var made := maxi(0, int(unit.attacks_made_this_turn))
	if uses_separate_quotas(unit):
		if not has_action_quota(unit, ACTION_ATTACK):
			return 0
		return maxi(0, cap - made)
	if made > 0:
		return maxi(0, cap - made)
	if bool(unit.has_acted_this_turn):
		if bool(unit.moved_this_turn) and bool(unit.move_then_attack):
			return cap
		return 0
	return cap


## 单位自身是否还能行动（任意类别；不检查阵营；阵营由 ActionWindow 检查）。
static func can_act(unit) -> bool:
	if not _base_ready(unit):
		return false
	if uses_separate_quotas(unit):
		return can_move(unit) or can_attack(unit) or can_use_action_skill(unit)
	# 定身封锁全部三种耗行动类别时无行动；仅封锁部分类别仍可做未封锁类别。
	if immobilize_blocks_action(unit, ACTION_MOVE) \
		and immobilize_blocks_action(unit, ACTION_ATTACK) \
		and immobilize_blocks_action(unit, ACTION_SKILL):
		return false
	if bool(unit.has_acted_this_turn):
		return false
	return true


## 语义化别名：当前是否还有任意可用行动类别。
static func can_act_any(unit) -> bool:
	return can_act(unit)


## 普通移动/凌空此刻是否可用。
static func can_move(unit) -> bool:
	if not _base_ready(unit):
		return false
	if immobilize_blocks_action(unit, ACTION_MOVE):
		return false
	if uses_separate_quotas(unit):
		if not has_action_quota(unit, ACTION_MOVE):
			return false
		return not bool(unit.moved_this_turn)
	return not bool(unit.has_acted_this_turn)


## 普攻此刻是否可用（独立额度下看风怒剩余次数；默认看是否已行动）。
static func can_attack(unit) -> bool:
	if not _base_ready(unit):
		return false
	if immobilize_blocks_action(unit, ACTION_ATTACK):
		return false
	if uses_separate_quotas(unit):
		if not has_action_quota(unit, ACTION_ATTACK):
			return false
		return attacks_left(unit) > 0
	return not bool(unit.has_acted_this_turn)


## 消耗行动的主动技能此刻是否可用（独立额度下每回合合计 1 次）。
static func can_use_action_skill(unit) -> bool:
	if not _base_ready(unit):
		return false
	if immobilize_blocks_action(unit, ACTION_SKILL):
		return false
	if uses_separate_quotas(unit):
		if not has_action_quota(unit, ACTION_SKILL):
			return false
		return not bool(unit.action_skill_used_this_turn)
	return not bool(unit.has_acted_this_turn)


## 别名：供 UI/联机查询使用（can_action_skill = can_use_action_skill）。
static func can_action_skill(unit) -> bool:
	return can_use_action_skill(unit)


## 旧名兼容：主动技能/英雄技能消耗行动时的可用性。
static func can_use_ability(unit) -> bool:
	return can_use_action_skill(unit)


## 旧名兼容：不再表示“激活队列”，只表示单位还能行动（任意类别）。
static func can_activate(unit) -> bool:
	return can_act(unit)


## 是否还能在「本回合已行动」之后追加一次普攻（风怒第二击 / 移动后攻击 /
## 独立额度下移动或施放技能后剩余的普攻额度）。
static func can_attack_extra(unit) -> bool:
	if unit == null or not unit.is_alive():
		return false
	# Q13 B 冻结全禁（含风怒第二击 / 三头六臂剩余攻击额度），与 _base_ready 同口径。
	if is_frozen(unit):
		return false
	if bool(unit.entered_board_this_turn):
		return false
	if immobilize_blocks_action(unit, ACTION_ATTACK):
		return false
	if not bool(unit.has_acted_this_turn):
		return false
	return attacks_left(unit) > 0


## 当前仍可用的行动类别（"move" / "attack" / "ability"）。
static func available_actions(unit) -> Array[String]:
	var result: Array[String] = []
	if not _base_ready(unit):
		return result
	if uses_separate_quotas(unit):
		if can_move(unit):
			result.append("move")
		if can_attack(unit):
			result.append("attack")
		if can_use_action_skill(unit):
			result.append("ability")
		return result
	if can_act(unit):
		result.append("move")
		result.append("attack")
		result.append("ability")
	return result
