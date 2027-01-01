extends RefCounted

## 地面宝器悬停提示接线（纯被动层；不拦点击、不读隐藏信息）：
## 纯鼠标悬停观察棋盘地面宝器格（含敌方回合 / 非当前方）→ 显示宝器介绍栏；
## 左键按下 / 瞄准 / 拖拽 / 表现锁 / 待处理态一律禁弹且立即收起；离开约 80ms 收起。
## 180° 视角按棋盘显示格坐标取格子矩形（cell_global_rect 自动映射），文字不旋转。
## 联机不新增命令或快照字段：地面宝器与保留强化来自公开 ground_treasures[]，客机本地绘制。

const TIP := preload("res://scripts/ui/ground_treasure_info_tip.gd")
const HOVER_GUARD := preload("res://scripts/ui/hover_hint_guard.gd")

var _m = null
var _cell := Vector2i(-1, -1)


## main 是 main.gd 实例；提示节点与棋盘/状态都借用它。
func setup(main) -> void:
	_m = main


func on_treasure_hovered(cell: Vector2i) -> void:
	var piece_info = _m.get("_piece_info_wiring")
	if piece_info != null and piece_info.has_method("hide_info"):
		piece_info.hide_info()
	if _m.has_method("_hide_wall_info"):
		_m._hide_wall_info(true)
	_cell = cell
	if not allowed():
		hide_info(true)
		return
	refresh()


func on_treasure_hover_ended(cell: Vector2i) -> void:
	if cell != _cell:
		return
	_cell = Vector2i(-1, -1)
	if not is_instance_valid(_m._ground_treasure_info_tip):
		return
	# 条目已消失（被拾取 / 同步移除）→ 立即收起；仍在原地（鼠标离开）→ 保留约 80ms 缓冲。
	_m._ground_treasure_info_tip.hide_info(TIP.HIDE_DELAY if _entry_present(cell) else 0.0)


## 该格是否仍有地面宝器条目（只读公开状态；缺状态按不存在处理）。
func _entry_present(cell: Vector2i) -> bool:
	var state = _m._current_match_state()
	if state == null or state.board == null:
		return false
	return not state.board.ground_treasure_at(cell).is_empty()


## 强制隐藏（进入技能栏/选点聚焦/拖拽/设置/结算等）；immediate=true 立即收起。
func hide_info(immediate := false) -> void:
	_cell = Vector2i(-1, -1)
	if is_instance_valid(_m._ground_treasure_info_tip):
		_m._ground_treasure_info_tip.hide_info(0.0 if immediate else TIP.HIDE_DELAY)


## 状态同步/窗口缩放/宝器被拾取时刷新（条目消失或不再允许显示则收起）。
func refresh() -> void:
	if _cell.x < 0 or not is_instance_valid(_m._ground_treasure_info_tip):
		return
	if not allowed():
		hide_info(true)
		return
	var state = _m._current_match_state()
	if state == null or state.board == null:
		hide_info(true)
		return
	var entry: Dictionary = state.board.ground_treasure_at(_cell)
	if entry.is_empty() or not is_instance_valid(_m._board):
		hide_info(true)
		return
	var anchor: Rect2 = _m._board.cell_global_rect(_cell)
	if anchor.size.x <= 0.0 or anchor.size.y <= 0.0:
		hide_info(true)
		return
	var info := _build_info(entry)
	if info.is_empty():
		hide_info(true)
		return
	_m._ground_treasure_info_tip.show_info(info, anchor, _m.size, _m._skill_ui())


## 读公开 data/treasures 与公开 enhancements 列表，组装本地化展示文本。
func _build_info(entry: Dictionary) -> Dictionary:
	var config = _m.get_node_or_null("/root/ConfigDB")
	var treasure_id := str(entry.get("treasure_id", ""))
	var treasure: Dictionary = config.get_treasure(treasure_id) if config != null else {}
	var names: Array = []
	var raw = entry.get("enhancements", [])
	if typeof(raw) == TYPE_ARRAY:
		for value in raw:
			var enh_id := str(value)
			if enh_id == "" or names.has(enh_id):
				continue
			var ability: Dictionary = config.get_ability(enh_id) if config != null else {}
			names.append(TIP.localized_name(ability, enh_id))
	return TIP.build_info(entry, treasure, names)


## 与棋子/墙介绍框同一门禁矩阵（纯悬停观察）。
func allowed() -> bool:
	return HOVER_GUARD.allowed(_m)
