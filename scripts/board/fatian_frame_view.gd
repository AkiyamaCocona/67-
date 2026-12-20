extends Control

## 法天象地 3×3 整圈外边框（2026-12-20 第二轮表现调整，纯表现层）：
## - 沿整个九宫外轮廓画一圈边框，不逐格画：可行动绿（与普通棋子一致的呼吸描边）、
##   敌方红、其余金，随公开显示状态实时切换；
## - 只做显示：mouse_filter=IGNORE、不读规则、不改状态、不拦输入；
## - 状态来自棋盘单位视图的公开显示标记（enemy/active/highlighted），与普通棋子边框同口径；
## - 180° 翻转只由 cell_local_rect 映射格位，本视图不旋转、不翻转图案。
## z 序由 fatian_visuals 设为 Z_HIGHLIGHT（法相大图之上、徽记层之下）。

const FRAME_ART := preload("res://scripts/art/fatian_frame_art.gd")

var _board = null
var _unit_id := ""
var _time := 0.0
## 最近一次绘制解析到的状态（active/enemy/gold），供测试/调试断言。
var _state := "gold"


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	set_process(false)


## cells 为 9 个格在本层坐标系下的矩形；视图按包围盒定位/定尺寸（默认左上锚点）。
func configure(cells: Array, board, unit_id: String) -> void:
	var box := Rect2()
	for i in cells.size():
		var r: Rect2 = cells[i]
		if i == 0:
			box = r
		else:
			box = box.merge(r)
	position = box.position
	size = box.size
	_board = board
	_unit_id = unit_id
	queue_redraw()


func _process(delta: float) -> void:
	# 仅可行动（绿）状态需要呼吸；红/金为静态，停帧不空耗。
	_time += delta
	queue_redraw()


func _draw() -> void:
	_state = _resolve_state()
	FRAME_ART.draw_footprint_frame(self, Rect2(Vector2.ZERO, size), _state, _time)
	set_process(_state == "active")


## 与普通棋子边框同口径：敌方红 → 己方可行动绿（含免费技能高亮）→ 其余金。
func _resolve_state() -> String:
	if _board == null or not is_instance_valid(_board) or not _board.has_method("unit_view"):
		return "gold"
	var view = _board.unit_view(_unit_id)
	if not is_instance_valid(view):
		return "gold"
	if bool(view.get("enemy")):
		return "enemy"
	if bool(view.get("active")) or bool(view.get("highlighted")):
		return "active"
	return "gold"
