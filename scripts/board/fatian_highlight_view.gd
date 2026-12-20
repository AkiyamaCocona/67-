extends Control

## 法天象地高亮层（纯表现层，2026-12-19 定稿 decisions/0039；2026-12-20 第二轮调整）：
## - 移动落点格：整格加粗描边 + 柔光呼吸 + 轻微半透明填充 + 四角括号，绘制在法相大图之上、
##   徽记之下；语义是「落点」，区别于普通棋子可行动绿框（形状/周期都不同）；
## - 攻击范围高亮（按公开 attack_radius 画，无宝器 40 / 持定海神针 72）：
##   红色细框 + 四角准星（聚焦暗层由独立聚焦层负责）。
## 只读棋盘公开高亮字典，不改状态、不拦截输入；180° 只翻格位、不旋转图案。

const FRAME_ART := preload("res://scripts/art/fatian_frame_art.gd")
const ART_ATTACK := preload("res://scripts/art/fatian_art.gd")

var _b = null
var _time := 0.0


func setup(board) -> void:
	_b = board
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	set_process(false)


func refresh() -> void:
	queue_redraw()


func _process(delta: float) -> void:
	# 仅在有落点格时逐帧推进呼吸，空闲停帧不空耗（设置/ESC 例外不受影响）。
	_time += delta
	queue_redraw()


func _draw() -> void:
	if _b == null or str(_b.get("_fatian_active_id")) == "":
		set_process(false)
		return
	var has_landing := false
	var move = _b.get("_move_targets")
	if typeof(move) == TYPE_DICTIONARY:
		for cell in (move as Dictionary).keys():
			FRAME_ART.draw_move_outline(self, _b.cell_local_rect(cell), 1.0, _time)
			has_landing = true
	var attack = _b.get("_attack_range_cells")
	if typeof(attack) == TYPE_DICTIONARY:
		for cell in (attack as Dictionary).keys():
			ART_ATTACK.draw_attack_cell(self, _b.cell_local_rect(cell))
	set_process(has_landing)
