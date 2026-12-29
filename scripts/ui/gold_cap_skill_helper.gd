extends RefCounted

## 肾王（shen_wang）被动「补肾」表现层助手（纯 UI 表现，不写规则 / 不改状态）：
## 数据驱动识别带 gold_cap_bonus 效果的 passive 能力，供技能栏被动行与描述使用。
## 规则判定 / 回合结束结算由 core GoldCapBonusRules 权威执行。
## 肾王被动识别/短标/描述为推荐默认、待用户拍板，见 `docs/待确认机制.md §27`
## （以核心 `GoldCapBonusRules.is_gold_cap_bonus_passive` 为准，不硬编码棋子 id）。

const GoldCapBonusRulesScript := preload("res://core/rules/gold_cap_bonus_rules.gd")

const DETAIL_TEXT := "被动 · 回合结束"

## 翻译缺失时的中文定稿回退（按 description_key；内容与 zh_CN.csv 同口径）。
const DESC_FALLBACKS := {
	"ability.shen_wang_gold_cap.desc": "回合结束时，若攻击力 ≥ 6（1★）/ 12（2★）/ 18（3★），你的每回合金币上限永久 +1 / +2 / +3。",
}


## 带 gold_cap_bonus 效果的被动能力（不按棋子 / 技能 id 硬编码）。
static func is_gold_cap_passive(ability: Dictionary) -> bool:
	return GoldCapBonusRulesScript.is_gold_cap_bonus_passive(ability)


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
