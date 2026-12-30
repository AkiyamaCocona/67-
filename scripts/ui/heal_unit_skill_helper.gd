extends RefCounted

## 奶茶妹（nai_cha_mei）主动技能「续杯」表现层助手（纯 UI 表现，不写规则 / 不改状态）：
## - 数据驱动识别 heal_unit（委托 core HealUnitRules.is_heal_ability，不按棋子 / 技能 id 硬编码）；
## - 技能行短状态与错误 toast 文案、按星描述中文 fallback；
## - 可用性判定委托 core HealUnitRules.can_use 权威校验；失败原因只用于 UI 文案映射。

const HealUnitRulesScript := preload("res://core/rules/heal_unit_rules.gd")

const KIND_HEAL := "heal"
const ERR_USED_THIS_TURN := "ERR_ABILITY_USED_THIS_TURN"
const ERR_NO_TARGET := "ERR_NO_TARGET"

## 技能行右侧短标（不显示「未接入」/ 不显示原始错误码）。
const DETAIL_USED := "本回合已用"
const DETAIL_NOT_TURN := "非我方回合"
const DETAIL_NO_TARGET := "没有可选目标"
const DETAIL_UNAVAILABLE := "不可用"

## Toast 文案（空格分字，与技能栏其它 toast 同风格）；未知错误码回退中文常量。
const TOAST_USED := "本 回 合 已 用"
const TOAST_HERO_NOT_ALLOWED := "需 选 择 非 英 雄 棋 子"
const TOAST_INVALID_TARGET := "目 标 不 可 用"
const TOAST_NO_TARGET := "请 先 选 择 目 标"
const TOAST_NO_CASTER := "施 法 者 不 在 场"
const TOAST_NOT_TURN := "现 在 不 是 你 的 回 合"
const TOAST_UNAVAILABLE := "不 可 用"
const TOAST_FALLBACK := "无 法 使 用 续 杯"

## 翻译缺失时的中文定稿回退（按 description_key；内容与 zh_CN.csv 同口径）。
const DESC_FALLBACKS := {
	"ability.nai_cha_mei_xubei.desc": "0 金，不占本回合行动，每回合 1 次：为场上 1 枚友方非英雄棋子恢复 5 点生命（不超过生命上限）。",
	"ability.nai_cha_mei_xubei.desc_star2": "0 金，不占本回合行动，每回合 1 次：为场上 1 枚友方棋子恢复 12 点生命；英雄恢复 2 点生命（不超过生命上限）。",
	"ability.nai_cha_mei_xubei.desc_star3": "0 金，不占本回合行动，每回合 1 次：为场上 1 枚友方普通棋子回满生命；英雄恢复 5 点生命（不超过生命上限）。",
}


## 数据驱动识别「续杯」类治疗技能（委托核心，不按棋子 / 技能 id 硬编码）。
static func is_heal_ability(ability: Dictionary) -> bool:
	if ability.is_empty():
		return false
	return HealUnitRulesScript.is_heal_ability(ability)


## 翻译缺失（空串 / 返回原始 key）时回退中文定稿；未知键返回空串。
static func resolve_description(desc_key: String, translated: String) -> String:
	if translated == "" or translated == desc_key:
		return str(DESC_FALLBACKS.get(desc_key, ""))
	return translated


## 按星级取描述键（description_key_by_star 含当前星级非空值优先，回退 description_key）。
static func description_key_for(ability: Dictionary, star := 1) -> String:
	var raw_table = ability.get("description_key_by_star", null)
	if typeof(raw_table) == TYPE_DICTIONARY:
		var table: Dictionary = raw_table
		var clamped := clampi(int(star), 1, 3)
		for candidate in [str(clamped), clamped]:
			if table.has(candidate):
				var value := str(table[candidate])
				if value != "":
					return value
	return str(ability.get("description_key", ""))


## 悬停 / 介绍框描述：按星级 description_key 翻译优先，缺失回退中文定稿。
static func description(ability: Dictionary, star := 1) -> String:
	var desc_key := description_key_for(ability, star)
	if desc_key == "":
		return ""
	return resolve_description(desc_key, str(TranslationServer.translate(desc_key)))


## 权威可用性校验：可施放返回 ""，否则返回错误码（核心 HealUnitRules.can_use 判定为准；
## 错误码仅按同一可用条件推导，便于 UI 短标 / toast 文案映射）。
static func check(state, caster, ability: Dictionary) -> String:
	if ability.is_empty() or not is_heal_ability(ability):
		return HealUnitRulesScript.ERR_NO_EFFECT
	if state == null:
		return HealUnitRulesScript.ERR_NO_MATCH
	if caster == null:
		return HealUnitRulesScript.ERR_NO_CASTER
	if HealUnitRulesScript.can_use(state, caster, ability):
		return ""
	if state.is_match_over() or str(state.phase) != HealUnitRulesScript.PHASE_TURN_ACTIONS:
		return HealUnitRulesScript.ERR_PHASE
	if str(caster.side) != str(state.active_side):
		return HealUnitRulesScript.ERR_NOT_YOUR_TURN
	var ability_id := str(ability.get("id", ""))
	if ability_id == "" or not caster.abilities.has(ability_id):
		return HealUnitRulesScript.ERR_NO_ABILITY
	if caster.has_free_ability_used(ability_id):
		return HealUnitRulesScript.ERR_ABILITY_USED_THIS_TURN
	return HealUnitRulesScript.ERR_CANNOT_ACT


static func available(state, caster, ability: Dictionary) -> bool:
	return check(state, caster, ability) == ""


## 当前是否存在至少一个合法目标（委托 core HealUnitRules.targets；不含英雄按星级规则过滤）。
static func has_targets(state, caster, ability: Dictionary) -> bool:
	return not HealUnitRulesScript.targets(state, caster, ability).is_empty()


## 技能行右侧短状态（可施放返回 ""）；按核心错误码 + 单位公开状态映射。
static func detail(code: String, _unit = null) -> String:
	match code:
		"":
			return ""
		HealUnitRulesScript.ERR_ABILITY_USED_THIS_TURN:
			return DETAIL_USED
		HealUnitRulesScript.ERR_NOT_YOUR_TURN, HealUnitRulesScript.ERR_PHASE:
			return DETAIL_NOT_TURN
		HealUnitRulesScript.ERR_NO_TARGET:
			return DETAIL_NO_TARGET
		_:
			return DETAIL_UNAVAILABLE


## 提交失败 / 拦截时的 toast 文案（空格分字；未知码回退中文常量）。
static func error_text(code: String, _unit = null) -> String:
	match code:
		HealUnitRulesScript.ERR_ABILITY_USED_THIS_TURN:
			return TOAST_USED
		HealUnitRulesScript.ERR_HERO_NOT_ALLOWED:
			return TOAST_HERO_NOT_ALLOWED
		HealUnitRulesScript.ERR_INVALID_TARGET:
			return TOAST_INVALID_TARGET
		HealUnitRulesScript.ERR_NO_TARGET:
			return TOAST_NO_TARGET
		HealUnitRulesScript.ERR_NO_CASTER:
			return TOAST_NO_CASTER
		HealUnitRulesScript.ERR_NOT_YOUR_TURN, HealUnitRulesScript.ERR_PHASE:
			return TOAST_NOT_TURN
		HealUnitRulesScript.ERR_CANNOT_ACT:
			return TOAST_UNAVAILABLE
		HealUnitRulesScript.ERR_NO_ABILITY, HealUnitRulesScript.ERR_NO_EFFECT, HealUnitRulesScript.ERR_NO_MATCH:
			return TOAST_FALLBACK
		_:
			return TOAST_FALLBACK
