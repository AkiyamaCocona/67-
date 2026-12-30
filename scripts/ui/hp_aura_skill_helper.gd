extends RefCounted

## 犀玉（xiyu）被动「玉润」表现层助手（纯 UI 表现，不写规则 / 不改状态）：
## 数据驱动识别带 friendly_stat_buff 效果的 passive 能力，供技能栏被动行与描述使用。
## 回合结束结算由 core HpAuraRules 权威执行（事件 hp_aura_buff 不入快照，
## 加血表现由棋盘既有属性增益反馈承担）。

const HpAuraRulesScript := preload("res://core/rules/hp_aura_rules.gd")

const DETAIL_TEXT := "被动 · 回合结束"

## 翻译缺失时的中文定稿回退（按 description_key；内容与 zh_CN.csv 同口径）。
const DESC_FALLBACKS := {
	"ability.xiyu_yurun.desc": "回合结束时，周围友方普通棋子（不含英雄与自身）生命上限 +1 / +2 / +3（1★ / 2★ / 3★），范围 1C / 1C / 2C；当前生命同步增加、永久累加。",
}


## 带 friendly_stat_buff 效果的被动能力（委托核心，不按棋子 / 技能 id 硬编码）。
static func is_hp_aura_passive(ability: Dictionary) -> bool:
	if ability.is_empty():
		return false
	return HpAuraRulesScript.is_hp_aura_passive(ability)


## 行右侧短标：被动行常驻，完整规则描述由悬停描述框给出。
static func detail_for(_ability: Dictionary) -> String:
	return DETAIL_TEXT


## 悬停 / 介绍框描述：description_key 翻译优先，缺失（空串 / 返回 key）回退中文定稿。
static func description(ability: Dictionary) -> String:
	var desc_key := str(ability.get("description_key", ""))
	if desc_key == "":
		return ""
	var translated := str(TranslationServer.translate(desc_key))
	if translated == "" or translated == desc_key:
		return str(DESC_FALLBACKS.get(desc_key, ""))
	return translated
