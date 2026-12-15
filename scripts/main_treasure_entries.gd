extends RefCounted

## 宝器栏条目组装：从已装备的 treasure_id 读 data/treasures/ 与本地化文本。
## 只读配置与单位槽位（纯展示）；不执行宝器效果、不改对局状态。

var _m = null


## main 是 main.gd 实例；配置与显示名辅助借用它。
func setup(main) -> void:
	_m = main


## 单位当前宝器条目；未装备 / 英雄 / 未知宝器返回空字典。
func treasure_entry(unit) -> Dictionary:
	if unit == null or bool(unit.is_hero):
		return {}
	var treasure_id := str(unit.treasure_id)
	if treasure_id == "":
		return {}
	var config = _m.get_node_or_null("/root/ConfigDB")
	var treasure: Dictionary = config.get_treasure(treasure_id) if config != null else {}
	if treasure.is_empty():
		return {}
	var desc_key := str(treasure.get("description_key", ""))
	var suspended: bool = unit.is_transformed()
	return {
		"id": treasure_id,
		"name": _m._piece_display_name(treasure, treasure_id),
		"desc": tr(desc_key) if desc_key != "" else "",
		"status": "变身中 · 挂起" if suspended else "已装备",
		"suspended": suspended,
	}


## 宝器显示名（飘字 / 提示用）；找不到时退回 id。
func treasure_display_name(treasure_id: String) -> String:
	if treasure_id == "":
		return ""
	var config = _m.get_node_or_null("/root/ConfigDB")
	var treasure: Dictionary = config.get_treasure(treasure_id) if config != null else {}
	if treasure.is_empty():
		return treasure_id
	return _m._piece_display_name(treasure, treasure_id)
