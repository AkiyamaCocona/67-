extends RefCounted

## 小雪（xiaoxue）技能栏 / 介绍框共享助手（纯 UI 表现，不写规则 / 不改状态）：
## - 数据驱动识别被动「误打误撞」（effects 含 attack_misdirect）与限定主动「雪中迷途」
##   （effects 含 target_confusion / TargetConfusionRules.is_target_confusion_ability）；
## - 技能行短状态、错误 toast 文案、描述中文 fallback、限定技已用 / 金币不足 / 已行动等；
## - 规则判定全部委托 core（TargetConfusionRules.check 权威校验；LimitedSkillRules 只读状态）。

const TargetConfusionRulesScript := preload("res://core/rules/target_confusion_rules.gd")
const LimitedSkillRulesScript := preload("res://core/rules/limited_skill_rules.gd")
const ActionRulesScript := preload("res://core/rules/action_rules.gd")

const KIND_PASSIVE := "xiaoxue_passive"
const KIND_CONFUSION := "xuezhongmitu"
const MISDIRECT_EFFECT_TYPE := "attack_misdirect"
const CONFUSION_EFFECT_TYPE := "target_confusion"

## 技能行右侧短标（不显示「未接入」）。
const DETAIL_PASSIVE := "被动 · 误打误撞"
const DETAIL_LIMITED_USED := "限定技已用"
const DETAIL_NO_GOLD := "金币不足"
const DETAIL_ACTED := "已行动"
const DETAIL_SICK := "召唤失调"
const DETAIL_PENDING := "请先处理当前选择"
const DETAIL_NOT_TURN := "非我方回合"
const DETAIL_UNAVAILABLE := "不可用"

## Toast 文案（空格分字，与技能栏其它 toast 同风格）；未知错误码回退中文常量。
const TOAST_LIMITED_USED := "限 定 技 已 用"
const TOAST_NO_GOLD := "金 币 不 足"
const TOAST_ACTED := "该 棋 子 本 回 合 已 行 动"
const TOAST_SICK := "召 唤 失 调 中"
const TOAST_QUOTA_SPENT := "本 回 合 已 用 过 主 动 技 能"
const TOAST_NOT_TURN := "现 在 不 是 你 的 回 合"
const TOAST_PENDING := "请 先 处 理 当 前 选 择"
const TOAST_FALLBACK := "无 法 施 放 雪 中 迷 途"

## 翻译缺失时的中文定稿回退（按 description_key；内容与 zh_CN.csv 同口径）。
const DESC_FALLBACKS := {
	"ability.xiaoxue_wudawuzhuang.desc": "普通攻击时有 50% 概率改为攻击除原目标外随机一名敌方棋子（含敌方英雄），无视距离、隐身、嘲讽与保护罩，并完成一次完整普攻。",
	"ability.xiaoxue_xuezhongmitu.desc": "4 金 + 本回合行动（限定技，整局一次）：敌方下一个完整回合内，每次指定棋子为目标时，有 50% 概率改为指定随机另一枚棋子（可为敌方自己的棋子；普攻可误指英雄，英雄技能与强化只误指非英雄棋子；AOE 不受影响）。",
}


static func _has_effect(ability: Dictionary, effect_type: String) -> bool:
	if ability.is_empty():
		return false
	var effects = ability.get("effects", [])
	if typeof(effects) != TYPE_ARRAY:
		return false
	for effect in effects:
		if typeof(effect) == TYPE_DICTIONARY \
			and str((effect as Dictionary).get("type", "")) == effect_type:
			return true
	return false


## 被动「误打误撞」（data 驱动：effects 含 attack_misdirect；不按棋子 / 技能 id 硬编码）。
static func is_misdirect_passive(ability: Dictionary) -> bool:
	return str(ability.get("type", "")) == "passive" \
		and _has_effect(ability, MISDIRECT_EFFECT_TYPE)


## 3★ 限定主动「雪中迷途」（data 驱动：TargetConfusionRules.is_target_confusion_ability）。
static func is_confusion_ability(ability: Dictionary) -> bool:
	if ability.is_empty():
		return false
	if TargetConfusionRulesScript.is_target_confusion_ability(ability):
		return true
	return str(ability.get("type", "")) == "active" \
		and _has_effect(ability, CONFUSION_EFFECT_TYPE)


## 任一「小雪」系技能（技能栏 / 介绍框识别用）。
static func is_xiaoxue_ability(ability: Dictionary) -> bool:
	return is_misdirect_passive(ability) or is_confusion_ability(ability)


## 翻译缺失（空串 / 返回原始 key）时回退中文定稿；未知键返回空串。
static func resolve_description(desc_key: String, translated: String) -> String:
	if translated == "" or translated == desc_key:
		return str(DESC_FALLBACKS.get(desc_key, ""))
	return translated


## 悬停 / 介绍框描述：description_key 翻译优先，缺失（空串 / 返回 key）回退中文定稿。
static func description(ability: Dictionary) -> String:
	var desc_key := str(ability.get("description_key", ""))
	if desc_key == "":
		return ""
	return resolve_description(desc_key, str(TranslationServer.translate(desc_key)))


## 被动行短标：不可点击、无价签、绝不显示「未接入」。
static func passive_detail() -> String:
	return DETAIL_PASSIVE


## 该单位是否已用过该限定技（只读公开单位状态 limited_used；不判定规则）。
static func is_limited_used(unit, ability: Dictionary) -> bool:
	if unit == null or ability.is_empty():
		return false
	var ability_id := str(ability.get("id", ""))
	return ability_id != "" and LimitedSkillRulesScript.is_used(unit, ability_id)


## 权威可用性校验（core TargetConfusionRules.check，返回 "" 或错误码）。
## 限定技已用优先于同回合「已行动」：用过即永久显示「限定技已用」（核心执行仍会再次校验）。
static func check(state, caster, ability: Dictionary) -> String:
	if ability.is_empty():
		return "ERR_NO_EFFECT"
	if is_limited_used(caster, ability):
		return "ERR_LIMITED_USED"
	return str(TargetConfusionRulesScript.check(state, caster, ability))


static func _quota_spent(unit) -> bool:
	return unit != null and ActionRulesScript.uses_separate_quotas(unit) \
		and bool(unit.action_skill_used_this_turn)


static func _sick(unit) -> bool:
	if unit == null:
		return false
	var raw = unit.get("entered_board_this_turn")
	if raw == null:
		raw = unit.get("summoned_this_turn")
	return bool(raw)


## 主动技能行右侧短状态（可施放返回 ""）；按 core check 错误码 + 单位公开状态映射。
static func confusion_detail(state, caster, ability: Dictionary) -> String:
	var code := check(state, caster, ability)
	match code:
		"":
			return ""
		"ERR_LIMITED_USED":
			return DETAIL_LIMITED_USED
		"ERR_NOT_ENOUGH_GOLD":
			return DETAIL_NO_GOLD
		"ERR_CANNOT_ACT":
			if _sick(caster):
				return DETAIL_SICK
			if _quota_spent(caster):
				return "技能已用"
			return DETAIL_ACTED
		"ERR_PENDING_MERGE", "ERR_PENDING_CHEST":
			return DETAIL_PENDING
		"ERR_NOT_YOUR_TURN", "ERR_PHASE":
			return DETAIL_NOT_TURN
		_:
			return DETAIL_UNAVAILABLE


## 提交失败时的 toast 文案（与技能栏其它技能同风格；未知码回退中文常量）。
static func error_text(code: String, unit = null) -> String:
	match code:
		"ERR_LIMITED_USED":
			return TOAST_LIMITED_USED
		"ERR_NOT_ENOUGH_GOLD":
			return TOAST_NO_GOLD
		"ERR_CANNOT_ACT":
			if _sick(unit):
				return TOAST_SICK
			if _quota_spent(unit):
				return TOAST_QUOTA_SPENT
			return TOAST_ACTED
		"ERR_PENDING_MERGE", "ERR_PENDING_CHEST":
			return TOAST_PENDING
		"ERR_NOT_YOUR_TURN", "ERR_PHASE":
			return TOAST_NOT_TURN
		_:
			return TOAST_FALLBACK
