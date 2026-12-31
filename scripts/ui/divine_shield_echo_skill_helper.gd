extends RefCounted

## 峰哥（feng_ge）被动「援盾」表现层助手（纯 UI 表现，不写规则 / 不改状态）：
## 数据驱动识别带 gain_keyword_on_ally_keyword_lost 效果的 passive 能力，供技能栏被动行与描述使用。
## 识别静态委托 core/rules/divine_shield_echo_rules.gd 的 is_echo_passive
## （与同族助手一致，不硬编码棋子 / 技能 id，不做运行时 load / exists）。
## 规则判定 / 友方破盾授予圣盾由 core DivineShieldEchoRules 权威执行。

const ECHO_RULES := preload("res://core/rules/divine_shield_echo_rules.gd")

const DETAIL_TEXT := "被动 · 友方破盾"

## 名称键翻译缺失时的中文定稿回退（内容与 zh_CN.csv 同口径）。
const NAME_FALLBACKS := {
	"ability.feng_ge_yundun.name": "援盾",
}

## 翻译缺失时的中文定稿回退（按 description_key；内容与 zh_CN.csv 同口径）。
const DESC_FALLBACKS := {
	"ability.feng_ge_yundun.desc": "当除自己以外的友方棋子失去圣盾时，获得圣盾。",
}


## 带 gain_keyword_on_ally_keyword_lost 效果的被动能力（委托核心，不按棋子 / 技能 id 硬编码）。
static func is_echo_passive(ability: Dictionary) -> bool:
	if ability.is_empty():
		return false
	return ECHO_RULES.is_echo_passive(ability)


## 名称：name_key 翻译优先，缺失回退中文定稿。
static func name_for(ability: Dictionary, fallback_id: String) -> String:
	var name_key := str(ability.get("name_key", ""))
	if name_key == "":
		return fallback_id
	var translated := str(TranslationServer.translate(name_key))
	if translated == "" or translated == name_key:
		return str(NAME_FALLBACKS.get(name_key, fallback_id))
	return translated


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
