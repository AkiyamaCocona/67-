class_name AbilityUnlockRules
extends RefCounted

## 星级解锁技能（棋子数据 `ability_unlocks`）：
## `abilities_for_star(piece_data, star)` = 基础 abilities（保持原顺序、去重）
## + 所有 `min_star <= star` 的解锁技能（按数组顺序追加、去重）。
## 旧棋子无 `ability_unlocks` 字段时行为与旧版完全一致。
## 叶子模块：不 preload 任何规则，供 BattleUnit / ConfigDB / UI 复用。

const MIN_STAR := 1
const MAX_STAR := 3


static func is_valid_unlock(entry) -> bool:
	if typeof(entry) != TYPE_DICTIONARY:
		return false
	var data: Dictionary = entry
	var ability_id = data.get("ability", null)
	if typeof(ability_id) != TYPE_STRING or str(ability_id) == "":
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


static func abilities_for_star(piece_data: Dictionary, star: int) -> Array[String]:
	var result: Array[String] = []
	if piece_data.is_empty():
		return result
	_append_unique(result, piece_data.get("abilities", []))
	var unlocked_star := clampi(int(star), MIN_STAR, MAX_STAR)
	var raw = piece_data.get("ability_unlocks", [])
	if typeof(raw) != TYPE_ARRAY:
		return result
	for entry in raw:
		if not is_valid_unlock(entry):
			continue
		if int((entry as Dictionary).get("min_star", 0)) > unlocked_star:
			continue
		var ability_id := str((entry as Dictionary).get("ability", ""))
		if ability_id != "" and not result.has(ability_id):
			result.append(ability_id)
	return result


## 该技能是否来自 `ability_unlocks` 且在当前星级已解锁（基础 abilities 不算）。
static func has_unlock_entry(piece_data: Dictionary, ability_id: String, star: int) -> bool:
	if ability_id == "":
		return false
	var unlocked_star := clampi(int(star), MIN_STAR, MAX_STAR)
	var raw = piece_data.get("ability_unlocks", [])
	if typeof(raw) != TYPE_ARRAY:
		return false
	for entry in raw:
		if not is_valid_unlock(entry):
			continue
		if str((entry as Dictionary).get("ability", "")) != ability_id:
			continue
		if int((entry as Dictionary).get("min_star", 0)) <= unlocked_star:
			return true
	return false


static func _append_unique(result: Array[String], values) -> void:
	if typeof(values) != TYPE_ARRAY:
		return
	for value in values:
		var text := str(value)
		if text != "" and not result.has(text):
			result.append(text)
