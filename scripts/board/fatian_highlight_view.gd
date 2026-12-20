extends Control

## 法天象地高亮层（纯表现层，2026-12-19 定稿 decisions/0039 §10）：
## - 绿格画内圈 8 格（当前可达格，即身体现占格）：半透明金色描边、不填充，
##   层级令牌之上、徽记之下、不遮 HP/ATK；
## - 攻击范围高亮（按公开 attack_radius 画，无宝器 40 / 持定海神针 72）：
##   红色细框 + 四角准星（聚焦暗层由独立聚焦层负责）。
## 只读棋盘公开高亮字典，不改状态、不拦截输入；180° 只翻格位、不旋转图案。

const ART := preload("res://scripts/art/fatian_art.gd")

var _b = null


func setup(board) -> void:
	_b = board
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func refresh() -> void:
	queue_redraw()


func _draw() -> void:
	if _b == null or str(_b.get("_fatian_active_id")) == "":
		return
	var move = _b.get("_move_targets")
	if typeof(move) == TYPE_DICTIONARY:
		for cell in (move as Dictionary).keys():
			ART.draw_move_outline(self, _b.cell_local_rect(cell))
	var attack = _b.get("_attack_range_cells")
	if typeof(attack) == TYPE_DICTIONARY:
		for cell in (attack as Dictionary).keys():
			ART.draw_attack_cell(self, _b.cell_local_rect(cell))
