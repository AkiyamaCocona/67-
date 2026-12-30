extends RefCounted

## 胖子（pang_zi）被动「减肥」表现层助手（纯 UI 表现，不写规则 / 不改状态）：
## 数据驱动识别：passive + trigger on_turn_start + effects 含 self_damage_temp_gold
## （委托 core TurnStartRules.effect_for，不按棋子 / 技能 id 硬编码）；
## 技能栏短标 / 按星描述 / 描述中文 fallback；移动阈值有效值由 core MoveThresholdRules 权威计算。

const TurnStartRulesScript := preload("res://core/rules/turn_start_rules.gd")
const MoveThresholdRulesScript := preload("res://core/rules/move_threshold_rules.gd")

const DETAIL_TEXT := "被动 · 回合开始"

## 翻译缺失时的中文定稿回退（按 description_key；内容与 zh_CN.csv 同口径）。
const DESC_FALLBACKS := {
	"ability.pang_zi_jianfei.desc": "己方回合开始时：扣 3 点生命值，获得 1 枚临时金币（仅本回合可用，即使因此死亡也照常获得）。生命值不超过上限一半时，移动变为 3。",
	"ability.pang_zi_jianfei.desc_star2": "己方回合开始时：扣 4 点生命值，获得 2 枚临时金币（仅本回合可用，即使因此死亡也照常获得）。生命值不超过上限一半时，移动变为 3。",
	"ability.pang_zi_jianfei.desc_star3": "己方回合开始时：扣 5 点生命值，获得 3 枚临时金币（仅本回合可用，即使因此死亡也照常获得）。生命值不超过上限一半时，移动变为 3。",
}


## 胖子被动「减肥」（数据驱动：passive + trigger on_turn_start + self_damage_temp_gold）。
static func is_pang_zi_passive(ability: Dictionary) -> bool:
	if ability.is_empty() or str(ability.get("type", "")) != "passive":
		return false
	if str(ability.get("trigger", "")) != TurnStartRulesScript.TRIGGER_TURN_START:
		return false
	if not TurnStartRulesScript.effect_for(ability).is_empty():
		return true
	return not MoveThresholdRulesScript.effect_for(ability).is_empty()


## 被动行短标：不可点击、无价签、绝不显示「未接入」。
static func detail_for(_ability: Dictionary) -> String:
	return DETAIL_TEXT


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
