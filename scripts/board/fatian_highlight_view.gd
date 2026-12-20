extends Control

## 法天象地高亮层（纯表现层，2026-12-19 定稿 decisions/0039；2026-12-20 第二轮调整）：
## - 移动落点格：整格细描边 + 淡呼吸 + 短四角括号，绘制在法相大图之上、
##   徽记之下；语义是「落点」，区别于普通棋子可行动绿框（形状/周期都不同）；
## - 攻击范围高亮（按公开 attack_radius 画，无宝器 40 / 持定海神针 72）：
##   红色细框 + 四角准星（聚焦暗层由独立聚焦层负责）。
##
## 门控（2026-12-21 回归修复）：本层特殊样式**只在当前正在操作的那枚单位就是法天象地
## 单位时**才叠加——由 board 的 _move_target_owner_id / _attack_range_owner_id 与
## _fatian_active_id 比对决定；普通棋子选中/瞄准时只保留 jade_tile 的普通绿格/红格。
## 只读棋盘公开高亮字典与本地选中单位 id，不改状态、不拦截输入、不执行规则；
## 客机用本地选中单位 + 公开 units[].fatian 同逻辑绘制，180° 只翻格位、不旋转图案。

const FRAME_ART := preload("res://scripts/art/fatian_frame_art.gd")
const ART_ATTACK := preload("res://scripts/art/fatian_art.gd")

var _b = null
var _time := 0.0

## 调试/测试观测：最近一次 _draw 实际画出的特殊格数（0 = 未叠特殊样式）。
var _landing_drawn := 0
var _attack_drawn := 0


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


## 纯函数门控：非空 owner 且等于当前可操作法天象地单位 id 时才叠特殊样式。
## owner 为空（筋斗云/测试直设）或属于普通棋子时一律 false。
static func should_draw_fatian_landing(owner_id: String, active_id: String) -> bool:
	return owner_id != "" and active_id != "" and owner_id == active_id


func _draw() -> void:
	_landing_drawn = 0
	_attack_drawn = 0
	if _b == null:
		set_process(false)
		return
	var active_id := str(_b.get("_fatian_active_id"))
	if active_id == "":
		set_process(false)
		return

	# 绿色落点格：仅形态单位自己发起的移动选择才用特殊样式。
	if should_draw_fatian_landing(str(_b.get("_move_target_owner_id")), active_id):
		var move = _b.get("_move_targets")
		if typeof(move) == TYPE_DICTIONARY:
			for cell in (move as Dictionary).keys():
				FRAME_ART.draw_move_outline(self, _b.cell_local_rect(cell), 1.0, _time)
				_landing_drawn += 1

	# 红色攻击格：同性质门控，仅形态单位自己瞄准才叠特殊红格。
	if should_draw_fatian_landing(str(_b.get("_attack_range_owner_id")), active_id):
		var attack = _b.get("_attack_range_cells")
		if typeof(attack) == TYPE_DICTIONARY:
			for cell in (attack as Dictionary).keys():
				ART_ATTACK.draw_attack_cell(self, _b.cell_local_rect(cell))
				_attack_drawn += 1

	# 只在真正画出特殊落点格时逐帧推进呼吸；红格静态、不单独驱动 _process。
	set_process(_landing_drawn > 0)
