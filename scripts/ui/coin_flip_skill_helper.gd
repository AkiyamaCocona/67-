extends RefCounted

## 卵神两被动的表现层识别（数据驱动，不按棋子/技能 id 硬编码）。
## 规则由 core 权威执行；本 helper 只读 ability 数据，决定技能栏/介绍框是否显示被动行。
## 不判规则、不掷骰、不扣金；被动不因召唤失调/冻结消失（表现只读）。

const EFFECT_TYPE := "coin_flip_damage_modifier"
const DETAIL_TEXT := "被动 · 抛硬币"


## 带 coin_flip_damage_modifier 效果的 passive 能力（以石击卵？/ 以卵击石？）。
static func is_coin_flip_passive(ability: Dictionary) -> bool:
	if ability.is_empty():
		return false
	var effects = ability.get("effects", [])
	if typeof(effects) != TYPE_ARRAY:
		return false
	for effect in effects:
		if typeof(effect) != TYPE_DICTIONARY:
			continue
		if str((effect as Dictionary).get("type", "")) == EFFECT_TYPE:
			return true
	return false


## 行右侧短标：两个被动都显示「被动 · 抛硬币」，完整规则描述由悬停描述框给出。
static func detail_for(_ability: Dictionary) -> String:
	return DETAIL_TEXT


## 悬停描述 / 介绍框用的完整描述：zh_CN 的 description_key（缺省空串）。
static func desc_for(ability: Dictionary) -> String:
	var desc_key := str(ability.get("description_key", ""))
	if desc_key == "":
		return ""
	var translated := str(TranslationServer.translate(desc_key))
	return translated if translated != desc_key else ""


## 介绍框 passive_line 片段：按能力 id 列表列出抛硬币被动的「名称：描述」，
## 跳过普攻/其它能力；保持传入顺序（棋盘 abilities 顺序 = 以石击卵？→ 以卵击石？）。
static func line_for_ids(config, ids: Array) -> String:
	if config == null:
		return ""
	var lines: Array = []
	for raw in ids:
		var ability_id := str(raw)
		if ability_id == "":
			continue
		var ability: Dictionary = config.get_ability(ability_id)
		if not is_coin_flip_passive(ability):
			continue
		var display := _localized_name(ability, ability_id)
		var desc := desc_for(ability)
		lines.append("%s：%s" % [display, desc] if desc != "" else display)
	return _join(lines, "；")


## 棋盘单位：abilities + enhancements 里的抛硬币被动（复制体按公开承载数据同样显示）。
static func line_for_unit(config, unit) -> String:
	if config == null or unit == null:
		return ""
	var ids: Array = []
	var abilities = unit.get("abilities")
	if abilities is Array:
		for value in abilities:
			if not ids.has(str(value)):
				ids.append(str(value))
	var enhancements = unit.get("enhancements")
	if enhancements is Array:
		for value in enhancements:
			if not ids.has(str(value)):
				ids.append(str(value))
	return line_for_ids(config, ids)


static func _localized_name(entry: Dictionary, fallback_id: String) -> String:
	var key := str(entry.get("name_key", ""))
	if key != "":
		var translated := str(TranslationServer.translate(key))
		if translated != "" and translated != key:
			return translated
	return fallback_id


static func _join(parts: Array, sep: String) -> String:
	var out := ""
	for part in parts:
		if out != "":
			out += sep
		out += str(part)
	return out
