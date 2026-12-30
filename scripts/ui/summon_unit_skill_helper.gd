extends RefCounted

## 贝宁（beining）主动技能「唤犀」表现层助手（纯 UI 表现，不写规则 / 不改状态）：
## - 数据驱动识别召唤技能（SummonUnitRules.is_summon_ability，不硬编码棋子 / 技能 id）；
## - 技能行短状态、错误 toast 文案、描述中文 fallback；
## - 按星级取费委托 AbilityCostRules（gold_cost_by_star：1★ 3 / 2★ 2 / 3★ 1 金）；
## - 规则判定全部委托 core SummonUnitRules.check 权威校验；ActionRules 只读判断额度已用。

const SummonUnitRulesScript := preload("res://core/rules/summon_unit_rules.gd")
const ActionRulesScript := preload("res://core/rules/action_rules.gd")
## 按星级技能金币费用解析（数据驱动：gold_cost_by_star[star] → gold_cost）。
const AbilityCostRulesScript := preload("res://core/rules/ability_cost_rules.gd")

const KIND_SUMMON := "summon"

## 技能行右侧短标（不显示「未接入」/ 不显示原始错误码）。
const DETAIL_FRIENDLY_ZONE := "需在己方最下两行"
const DETAIL_CELL_BLOCKED := "右侧格不可用"
const DETAIL_BOARD_CAP := "棋盘上限已满"
const DETAIL_NO_GOLD := "金币不足"
const DETAIL_ACTED := "已行动"
const DETAIL_QUOTA_SPENT := "技能已用"
const DETAIL_PENDING := "请先处理当前选择"
const DETAIL_NOT_TURN := "非我方回合"
const DETAIL_UNAVAILABLE := "不可用"

## Toast 文案（空格分字，与技能栏其它 toast 同风格）；未知错误码回退中文常量。
const TOAST_FRIENDLY_ZONE := "需 在 己 方 最 下 两 行"
const TOAST_CELL_BLOCKED := "右 侧 格 不 可 用"
const TOAST_BOARD_CAP := "棋 盘 上 限 已 满"
const TOAST_NO_GOLD := "金 币 不 足"
const TOAST_ACTED := "该 棋 子 本 回 合 已 行 动"
const TOAST_QUOTA_SPENT := "本 回 合 已 用 过 主 动 技 能"
const TOAST_PENDING := "请 先 处 理 当 前 选 择"
const TOAST_NOT_TURN := "现 在 不 是 你 的 回 合"
const TOAST_FALLBACK := "无 法 召 唤 犀 玉"

## 翻译缺失时的中文定稿回退（按 description_key；内容与 zh_CN.csv 同口径）。
const DESC_FALLBACKS := {
	"ability.beining_huanxi.desc": "1★ 3 金 / 2★ 2 金 / 3★ 1 金 + 本回合行动（每回合限一次）：当贝宁位于己方最下两行时，在紧邻右侧的格子召唤一枚 1★ 犀玉；右侧格被占用、出界或棋盘已满时失败，不扣金不耗行动。",
}


## 数据驱动识别「唤犀」类召唤技能（委托核心，不按棋子 / 技能 id 硬编码）。
static func is_summon_ability(ability: Dictionary) -> bool:
	if ability.is_empty():
		return false
	return SummonUnitRulesScript.is_summon_ability(ability)


## 按单位星级取技能金币费用（委托 core AbilityCostRules.gold_cost_for；数据驱动，不硬编码 id / 数值）。
static func gold_cost_for(ability: Dictionary, star: int) -> int:
	return maxi(0, int(AbilityCostRulesScript.gold_cost_for(ability, star)))


## 悬停 / 介绍框描述：description_key 翻译优先，缺失（空串 / 返回 key）回退中文定稿。
static func description(ability: Dictionary) -> String:
	var desc_key := str(ability.get("description_key", ""))
	if desc_key == "":
		return ""
	var translated := str(TranslationServer.translate(desc_key))
	if translated == "" or translated == desc_key:
		return str(DESC_FALLBACKS.get(desc_key, ""))
	return translated


## 单位是否已用掉本回合「消耗行动技能」额度（三头六臂等独立额度单位；只读公开状态）。
static func _quota_spent(unit) -> bool:
	return unit != null and ActionRulesScript.uses_separate_quotas(unit) \
		and bool(unit.action_skill_used_this_turn)


## 权威可用性校验（core SummonUnitRules.check，返回 "" 或错误码）。
static func check(state, caster, ability: Dictionary) -> String:
	if ability.is_empty():
		return SummonUnitRulesScript.ERR_NO_EFFECT
	return str(SummonUnitRulesScript.check(state, caster, ability))


## 技能行右侧短状态（可施放返回 ""）；按核心错误码 + 单位公开状态映射。
static func detail(code: String, unit = null) -> String:
	match code:
		"":
			return ""
		SummonUnitRulesScript.ERR_NOT_IN_FRIENDLY_ZONE:
			return DETAIL_FRIENDLY_ZONE
		SummonUnitRulesScript.ERR_SUMMON_CELL_BLOCKED, SummonUnitRulesScript.ERR_OCCUPIED:
			return DETAIL_CELL_BLOCKED
		SummonUnitRulesScript.ERR_BOARD_CAP:
			return DETAIL_BOARD_CAP
		SummonUnitRulesScript.ERR_NOT_ENOUGH_GOLD:
			return DETAIL_NO_GOLD
		SummonUnitRulesScript.ERR_CANNOT_ACT:
			if _quota_spent(unit):
				return DETAIL_QUOTA_SPENT
			return DETAIL_ACTED
		SummonUnitRulesScript.ERR_PENDING_MERGE, SummonUnitRulesScript.ERR_PENDING_CHEST:
			return DETAIL_PENDING
		SummonUnitRulesScript.ERR_NOT_YOUR_TURN, SummonUnitRulesScript.ERR_PHASE:
			return DETAIL_NOT_TURN
		_:
			return DETAIL_UNAVAILABLE


## 提交失败时的 toast 文案（空格分字；未知码回退中文常量）。
static func error_text(code: String, unit = null) -> String:
	match code:
		SummonUnitRulesScript.ERR_NOT_IN_FRIENDLY_ZONE:
			return TOAST_FRIENDLY_ZONE
		SummonUnitRulesScript.ERR_SUMMON_CELL_BLOCKED, SummonUnitRulesScript.ERR_OCCUPIED:
			return TOAST_CELL_BLOCKED
		SummonUnitRulesScript.ERR_BOARD_CAP:
			return TOAST_BOARD_CAP
		SummonUnitRulesScript.ERR_NOT_ENOUGH_GOLD:
			return TOAST_NO_GOLD
		SummonUnitRulesScript.ERR_CANNOT_ACT:
			if _quota_spent(unit):
				return TOAST_QUOTA_SPENT
			return TOAST_ACTED
		SummonUnitRulesScript.ERR_PENDING_MERGE, SummonUnitRulesScript.ERR_PENDING_CHEST:
			return TOAST_PENDING
		SummonUnitRulesScript.ERR_NOT_YOUR_TURN, SummonUnitRulesScript.ERR_PHASE:
			return TOAST_NOT_TURN
		_:
			return TOAST_FALLBACK
