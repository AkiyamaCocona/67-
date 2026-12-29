class_name MergeRulesData
extends RefCounted

## 三合数据合并纯函数叶子（2026-12-29 从 MergeRules 等价抽取，控制核心文件行数）：
## 隐身剩余回合取最大、强化并集去重、宝器取首件非空、关键词并集（荆棘相加 / 闪避取较大 / 其余 1 层）、
## 限定技已用列表并集去重。纯函数：不碰场景树 / 输入 / 网络。

const KeywordRulesScript := preload("res://core/rules/keyword_rules.gd")


## 三合保留隐身剩余回合：取合并来源中的最大值。
static func merge_stealth(selected: Array) -> int:
	var best := 0
	for copy in selected:
		best = maxi(best, int(copy.get("stealth", 0)))
	return best


## 三枚棋子的筋斗云强化合并：保留顺序、去重；已获得的强化不会丢失。
static func merge_enhancements(selected: Array) -> Array:
	var merged: Array = []
	for copy in selected:
		var values = copy.get("enhancements", [])
		if not (values is Array):
			continue
		for value in values:
			var enhancement_id := str(value)
			if enhancement_id != "" and not merged.has(enhancement_id):
				merged.append(enhancement_id)
	return merged


## 三合保留宝器：取合并来源里第一件非空宝器（唯一同名宝器，天然只有一把）。
static func merge_treasure(selected: Array) -> String:
	for copy in selected:
		var treasure_id := str(copy.get("treasure_id", ""))
		if treasure_id != "":
			return treasure_id
	return ""


## 三合关键词：取并集；荆棘数值相加、闪避取较大值，其余只留 1 层。
static func merge_keywords(selected: Array) -> Dictionary:
	var merged: Dictionary = {}
	for copy in selected:
		var values = copy.get("keywords", {})
		if typeof(values) != TYPE_DICTIONARY:
			continue
		for key in values:
			var keyword_id := str(key)
			var amount := maxi(0, int(values[key]))
			if keyword_id == "" or amount <= 0:
				continue
			if keyword_id == KeywordRulesScript.THORNS:
				merged[keyword_id] = mini(
					KeywordRulesScript.MAX_THORNS,
					int(merged.get(keyword_id, 0)) + amount
				)
			elif keyword_id == KeywordRulesScript.DODGE:
				merged[keyword_id] = maxi(int(merged.get(keyword_id, 0)), amount)
			elif not merged.has(keyword_id):
				merged[keyword_id] = 1
	return merged


## 三合保留限定技已用列表：三枚并集、去重、保持顺序。
static func merge_limited_used(selected: Array) -> Array[String]:
	var merged: Array[String] = []
	for copy in selected:
		var values = copy.get("limited_used", [])
		if not (values is Array):
			continue
		for value in values:
			var ability_id := str(value)
			if ability_id != "" and not merged.has(ability_id):
				merged.append(ability_id)
	return merged
