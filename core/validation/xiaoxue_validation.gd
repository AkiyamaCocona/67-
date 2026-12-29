class_name XiaoxueValidation
extends RefCounted

## 小雪（xiaoxue）相关数据校验叶子（ConfigDB 只做最小接线，错误文案同 ConfigDB 风格）：
## - keyword_unlocks（棋子级：按星级解锁关键词，与 ability_unlocks 对称）；
## - attack_misdirect（被动「误打误撞」：passive、至多 1 条、chance (0, 1]）；
## - target_confusion（3★「雪中迷途」：active、gold_cost 0..99、action_cost "action"、
##   无 target、至多 1 条、chance (0, 1]、duration_turns 1..12、once_per_game bool）；
## - stats_by_star 放宽：hp/atk 必填，mov/rng 可选（整数 mov>=0 / rng>=1）。


static func validate_keyword_unlocks(
	data: Dictionary, label: String, keywords: Dictionary
) -> Array[String]:
	var errors: Array[String] = []
	if not data.has("keyword_unlocks"):
		return errors
	var raw = data.get("keyword_unlocks")
	if typeof(raw) != TYPE_ARRAY:
		errors.append("%s: keyword_unlocks must be an array" % label)
		return errors
	var seen: Dictionary = {}
	for entry in raw:
		if typeof(entry) != TYPE_DICTIONARY:
			errors.append("%s: keyword_unlocks entries must be objects" % label)
			continue
		var unlock: Dictionary = entry
		var keyword_id = unlock.get("keyword", null)
		if typeof(keyword_id) != TYPE_STRING or str(keyword_id) == "":
			errors.append("%s: keyword_unlocks.keyword must be a non-empty string" % label)
		elif not keywords.has(str(keyword_id)):
			errors.append("%s: keyword_unlocks unknown keyword '%s'" % [label, str(keyword_id)])
		elif seen.has(str(keyword_id)):
			errors.append("%s: duplicate keyword_unlocks keyword '%s'" % [label, str(keyword_id)])
		else:
			seen[str(keyword_id)] = true
		var min_star = unlock.get("min_star", null)
		if typeof(min_star) != TYPE_INT and typeof(min_star) != TYPE_FLOAT:
			errors.append("%s: keyword_unlocks.min_star must be integer 1..3" % label)
		elif float(min_star) != floor(float(min_star)) \
			or int(min_star) < 1 or int(min_star) > 3:
			errors.append("%s: keyword_unlocks.min_star must be integer 1..3" % label)
	return errors


static func validate_attack_misdirect_effects(ability: Dictionary, label: String) -> Array[String]:
	var errors: Array[String] = []
	var raw = ability.get("effects", [])
	if typeof(raw) != TYPE_ARRAY:
		return errors
	var found: Array = []
	for item in raw:
		if typeof(item) == TYPE_DICTIONARY \
			and str((item as Dictionary).get("type", "")) == "attack_misdirect":
			found.append(item)
	if found.is_empty():
		return errors
	if str(ability.get("type", "")) != "passive":
		errors.append("%s: attack_misdirect ability must be passive" % label)
	if found.size() > 1:
		errors.append("%s: at most one attack_misdirect effect" % label)
	var chance = (found[0] as Dictionary).get("chance", null)
	if typeof(chance) != TYPE_INT and typeof(chance) != TYPE_FLOAT:
		errors.append("%s: attack_misdirect.chance must be numeric in (0, 1]" % label)
	elif float(chance) <= 0.0 or float(chance) > 1.0:
		errors.append("%s: attack_misdirect.chance must be in (0, 1]" % label)
	return errors


static func validate_target_confusion_effects(ability: Dictionary, label: String) -> Array[String]:
	var errors: Array[String] = []
	var raw = ability.get("effects", [])
	if typeof(raw) != TYPE_ARRAY:
		return errors
	var found: Array = []
	for item in raw:
		if typeof(item) == TYPE_DICTIONARY \
			and str((item as Dictionary).get("type", "")) == "target_confusion":
			found.append(item)
	if found.is_empty():
		return errors
	if str(ability.get("type", "")) != "active":
		errors.append("%s: target_confusion ability must be active" % label)
	if ability.has("target"):
		errors.append("%s: target_confusion ability must not declare target" % label)
	if str(ability.get("action_cost", "")) != "action":
		errors.append("%s: target_confusion action_cost must be 'action'" % label)
	if not ability.has("gold_cost"):
		errors.append("%s: target_confusion ability missing gold_cost" % label)
	else:
		var gold = ability.get("gold_cost")
		if typeof(gold) != TYPE_INT and typeof(gold) != TYPE_FLOAT:
			errors.append("%s: target_confusion gold_cost must be numeric" % label)
		elif float(gold) != floor(float(gold)) or float(gold) < 0.0 or float(gold) > 99.0:
			errors.append("%s: target_confusion gold_cost must be integer 0..99" % label)
	if found.size() > 1:
		errors.append("%s: at most one target_confusion effect" % label)
	_validate_confusion_effect(found[0] as Dictionary, label, errors)
	return errors


static func _validate_confusion_effect(
	effect: Dictionary, label: String, errors: Array[String]
) -> void:
	var chance = effect.get("chance", null)
	if typeof(chance) != TYPE_INT and typeof(chance) != TYPE_FLOAT:
		errors.append("%s: target_confusion.chance must be numeric in (0, 1]" % label)
	elif float(chance) <= 0.0 or float(chance) > 1.0:
		errors.append("%s: target_confusion.chance must be in (0, 1]" % label)
	var turns = effect.get("duration_turns", null)
	if typeof(turns) != TYPE_INT and typeof(turns) != TYPE_FLOAT:
		errors.append("%s: target_confusion.duration_turns must be integer 1..12" % label)
	elif float(turns) != floor(float(turns)) or int(turns) < 1 or int(turns) > 12:
		errors.append("%s: target_confusion.duration_turns must be integer 1..12" % label)
	if not effect.has("once_per_game") or typeof(effect.get("once_per_game")) != TYPE_BOOL:
		errors.append("%s: target_confusion.once_per_game must be bool" % label)


## stats_by_star 校验（放宽版）：hp/atk 必填；mov/rng 可选（整数 mov>=0 / rng>=1）。
static func validate_stats_by_star(data: Dictionary, label: String) -> Array[String]:
	var errors: Array[String] = []
	if not data.has("stats_by_star"):
		return errors
	var raw_table = data.get("stats_by_star")
	if typeof(raw_table) != TYPE_DICTIONARY:
		errors.append("%s: stats_by_star must be an object" % label)
		return errors
	var table: Dictionary = raw_table
	for key in table:
		var star_text := str(key)
		if star_text != "1" and star_text != "2" and star_text != "3":
			errors.append("%s: stats_by_star key '%s' must be 1/2/3" % [label, star_text])
			continue
		var entry = table[key]
		if typeof(entry) != TYPE_DICTIONARY:
			errors.append("%s: stats_by_star.%s must be an object" % [label, star_text])
			continue
		for stat_key in ["hp", "atk"]:
			if not entry.has(stat_key):
				errors.append("%s: missing stats_by_star.%s.%s" % [label, star_text, stat_key])
		_validate_optional_stat(entry, star_text, "mov", 0, label, errors)
		_validate_optional_stat(entry, star_text, "rng", 1, label, errors)
	return errors


static func _validate_optional_stat(
	entry: Dictionary, star_text: String, stat_key: String, minimum: int,
	label: String, errors: Array[String]
) -> void:
	if not entry.has(stat_key):
		return
	var value = entry.get(stat_key)
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
		errors.append("%s: stats_by_star.%s.%s must be integer >= %d"
			% [label, star_text, stat_key, minimum])
	elif float(value) != floor(float(value)) or int(value) < minimum:
		errors.append("%s: stats_by_star.%s.%s must be integer >= %d"
			% [label, star_text, stat_key, minimum])
