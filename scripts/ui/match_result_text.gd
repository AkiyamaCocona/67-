extends RefCounted

## 结算文案：大标题、副标题、水印/朱印单字。
## 由 match_result_view.gd 调用；纯文本映射，不读节点、不改状态。


static func title(winner: String, online: bool, local_side: String) -> String:
	if winner == "draw":
		return "平 局"
	if online:
		return "你 胜 利" if winner == local_side else "你 败 北"
	if winner == "player":
		return "墨 庭 胜"
	if winner == "enemy":
		return "玉 庭 胜"
	return "对 局 结 束"


static func subtitle(winner: String, round_value: int, max_rounds: int) -> String:
	if winner == "draw":
		if round_value >= max_rounds:
			return "三十回合已尽"
		return "双方俱损"
	return "英雄陨落"


static func mark(winner: String, online: bool, local_side: String) -> String:
	if winner == "draw":
		return "和"
	if online:
		return "胜" if winner == local_side else "负"
	return "胜" if winner == "player" else "负"
