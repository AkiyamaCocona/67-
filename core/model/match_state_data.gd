class_name MatchStateData
extends RefCounted

## 对局状态初始化数据解析（2026-12-29 从 MatchState 等价抽取，控制核心文件行数）。
## 纯函数：不碰场景树 / 输入 / 网络。


## 三合一属性成长默认：2★ ×2、3★ ×4（2026-12-09 用户确认）。
static func star_scaling_from_data(match_data: Dictionary) -> Dictionary:
	var configured = match_data.get("star_scaling", {})
	if typeof(configured) == TYPE_DICTIONARY:
		var hp = configured.get("hp", [])
		var atk = configured.get("atk", [])
		if typeof(hp) == TYPE_ARRAY and hp.size() >= 3 \
			and typeof(atk) == TYPE_ARRAY and atk.size() >= 3:
			return {
				"hp": [float(hp[0]), float(hp[1]), float(hp[2])],
				"atk": [float(atk[0]), float(atk[1]), float(atk[2])],
			}
	return {"hp": [1.0, 2.0, 4.0], "atk": [1.0, 2.0, 4.0]}


## 某方的友方区域行范围（含首尾）。缺省：player 最下两行、enemy 最上两行。
static func deployment_from_data(board_data: Dictionary) -> Dictionary:
	var result := {}
	var rows_data: Dictionary = board_data.get("deployment", {})
	for side in ["player", "enemy"]:
		var default_rows := [6, 7] if side == "player" else [0, 1]
		var side_data = rows_data.get(side, {})
		var rows: Array = default_rows
		if typeof(side_data) == TYPE_DICTIONARY:
			var configured = side_data.get("rows", default_rows)
			if typeof(configured) == TYPE_ARRAY and (configured as Array).size() >= 2:
				rows = configured
		var first := int(rows[0])
		var last := int(rows[1])
		if first > last:
			var swap := first
			first = last
			last = swap
		result[side] = Vector2i(first, last)
	return result
