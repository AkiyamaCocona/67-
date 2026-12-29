class_name KeywordUnlockRules
extends RefCounted

## 星级解锁关键词（棋子数据 `keyword_unlocks`，与 ability_unlocks 对称）：
## `unlocked_keyword_ids(piece_data, star)` = 所有 `min_star <= star` 的解锁关键词
## （按数组顺序追加、去重）。旧棋子无 `keyword_unlocks` 字段时返回空数组，行为不变。
## 叶子模块：不 preload 任何规则，供 KeywordRules / ConfigDB / UI 复用。

const MIN_STAR := 1
const MAX_STAR := 3


static func is_valid_unlock(entry) -> bool:
	if typeof(entry) != TYPE_DICTIONARY:
		return false
	var data: Dictionary = entry
	var keyword_id = data.get("keyword", null)
	if typeof(keyword_id) != TYPE_STRING or str(keyword_id) == "":
		return false
	if not data.has("min_star"):
		return false
	var min_star = data.get("min_star")
	if typeof(min_star) != TYPE_INT and typeof(min_star) != TYPE_FLOAT:
		return false
	if float(min_star) != floor(float(min_star)):
		return false
	var star := int(min_star)
	return star >= MIN_STAR and star <= MAX_STAR


static func unlocked_keyword_ids(piece_data: Dictionary, star: int) -> Array[String]:
	var result: Array[String] = []
	if piece_data.is_empty():
		return result
	var unlocked_star := clampi(int(star), MIN_STAR, MAX_STAR)
	var raw = piece_data.get("keyword_unlocks", [])
	if typeof(raw) != TYPE_ARRAY:
		return result
	for entry in raw:
		if not is_valid_unlock(entry):
			continue
		if int((entry as Dictionary).get("min_star", 0)) > unlocked_star:
			continue
		var keyword_id := str((entry as Dictionary).get("keyword", ""))
		if keyword_id != "" and not result.has(keyword_id):
			result.append(keyword_id)
	return result


## 该关键词是否来自 `keyword_unlocks` 且在当前星级已解锁（base traits 不算）。
static func has_unlock_entry(piece_data: Dictionary, keyword_id: String, star: int) -> bool:
	if keyword_id == "":
		return false
	var unlocked_star := clampi(int(star), MIN_STAR, MAX_STAR)
	var raw = piece_data.get("keyword_unlocks", [])
	if typeof(raw) != TYPE_ARRAY:
		return false
	for entry in raw:
		if not is_valid_unlock(entry):
			continue
		if str((entry as Dictionary).get("keyword", "")) != keyword_id:
			continue
		if int((entry as Dictionary).get("min_star", 0)) <= unlocked_star:
			return true
	return false
