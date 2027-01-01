extends RefCounted

## 安检墙悬停提示接线（纯被动层；不拦点击、不读隐藏信息）：
## 纯鼠标悬停观察棋盘墙任意一格（含敌方回合 / 非当前方）→ 显示墙介绍栏；
## 左键按下 / 瞄准 / 拖拽 / 表现锁 / 待处理态一律禁弹且立即收起；离开约 80ms 收起。
## 180° 视角按棋盘显示格坐标取墙包围盒（footprint_global_rect 自动映射）。
## 联机不新增命令或快照字段：墙状态与血量全公开，客机本地绘制。

const WALL_TIP := preload("res://scripts/ui/wall_info_tip.gd")
const HOVER_GUARD := preload("res://scripts/ui/hover_hint_guard.gd")

var _m = null
var _wall_id := ""
var _cell := Vector2i(-1, -1)


## main 是 main.gd 实例；墙提示节点与棋盘/状态都借用它。
func setup(main) -> void:
	_m = main


func on_wall_hovered(wall_id: String, cell: Vector2i) -> void:
	if wall_id == "":
		return
	var piece_info = _m.get("_piece_info_wiring")
	if piece_info != null and piece_info.has_method("hide_info"):
		piece_info.hide_info()
	if _m.has_method("_hide_ground_treasure_info"):
		_m._hide_ground_treasure_info(true)
	_wall_id = wall_id
	_cell = cell
	if not allowed():
		hide_info(true)
		return
	refresh()


func on_wall_hover_ended(wall_id: String, _cell: Vector2i) -> void:
	if wall_id == "" or wall_id != _wall_id:
		return
	_wall_id = ""
	_cell = Vector2i(-1, -1)
	if is_instance_valid(_m._wall_info_tip):
		_m._wall_info_tip.hide_info()


## 强制隐藏（进入技能栏/选点聚焦/拖拽等）；immediate=true 立即收起。
func hide_info(immediate := false) -> void:
	_wall_id = ""
	_cell = Vector2i(-1, -1)
	if is_instance_valid(_m._wall_info_tip):
		_m._wall_info_tip.hide_info(0.0 if immediate else WALL_TIP.HIDE_DELAY)


## 状态同步/窗口缩放/血量变化时刷新（墙被摧毁或不再允许显示则收起）。
func refresh() -> void:
	if _wall_id == "" or not is_instance_valid(_m._wall_info_tip):
		return
	if not allowed():
		hide_info(true)
		return
	var state = _m._current_match_state()
	if state == null or state.board == null:
		hide_info(true)
		return
	var info: Dictionary = state.board.wall_info(_wall_id)
	if info.is_empty():
		hide_info(true)
		return
	var cells: Array = info.get("cells", [])
	if cells.is_empty() or not is_instance_valid(_m._board):
		hide_info(true)
		return
	var anchor: Rect2 = _m._board.footprint_global_rect(cells)
	if anchor.size.x <= 0.0 or anchor.size.y <= 0.0:
		hide_info(true)
		return
	var owner_side := str(info.get("owner_side", ""))
	var tip_info: Dictionary = WALL_TIP.build_info(
		info, WALL_TIP.owner_text(owner_side, _m._board_view_side())
	)
	_m._wall_info_tip.show_info(tip_info, anchor, _m.size, _m._skill_ui())


## 与棋子/地面宝器介绍框同一门禁矩阵（纯悬停观察）。
func allowed() -> bool:
	return HOVER_GUARD.allowed(_m)
