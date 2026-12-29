extends RefCounted

## 棋子介绍框接线：悬停来源 → 数据组装 → 落点。
## 由 main.gd 持有；只读权威状态，不拦截输入。

const PIECE_INFO_BUILDER := preload("res://scripts/ui/piece_info_builder.gd")

var _m = null
## 当前悬停来源：{kind: "board"|"bench"|"shop", unit_id / index}。
var source: Dictionary = {}


## main 是 main.gd 实例；介绍框节点与各系统状态都借用它。
func setup(main) -> void:
	_m = main


func has_source() -> bool:
	return not source.is_empty()


func on_piece_hovered(unit_id: String) -> void:
	if not allowed():
		return
	show_info({"kind": "board", "unit_id": unit_id})


func on_piece_hover_ended(unit_id: String) -> void:
	if str(source.get("kind", "")) == "board" \
		and str(source.get("unit_id", "")) == unit_id:
		hide_info()


func on_bench_slot_hovered(index: int) -> void:
	if not allowed():
		return
	show_info({"kind": "bench", "index": index})


func on_bench_slot_unhovered(index: int) -> void:
	if str(source.get("kind", "")) == "bench" \
		and int(source.get("index", -1)) == index:
		hide_info()


func on_shop_slot_hovered(index: int) -> void:
	if not allowed():
		return
	show_info({"kind": "shop", "index": index})


func on_shop_slot_unhovered(index: int) -> void:
	if str(source.get("kind", "")) == "shop" \
		and int(source.get("index", -1)) == index:
		hide_info()


func show_info(new_source: Dictionary) -> void:
	if not is_instance_valid(_m._piece_info):
		return
	source = new_source
	refresh()


func hide_info() -> void:
	source = {}
	if is_instance_valid(_m._piece_info):
		_m._piece_info.hide_info()


## 重新组装当前悬停来源的数据并刷新；来源失效或界面被遮挡时收起。
## _sync_all()/窗口缩放都会调用，保证 HP/星级/位置变化后仍然是最新值。
func refresh() -> void:
	if source.is_empty() or not is_instance_valid(_m._piece_info):
		return
	if not allowed():
		hide_info()
		return
	var state = _m._current_match_state()
	var config = _m.get_node_or_null("/root/ConfigDB")
	var info: Dictionary = PIECE_INFO_BUILDER.resolve(
		config, state, source, _m._display_side()
	)
	var anchor := _anchor()
	if info.is_empty() or anchor.size.x <= 0.0 or anchor.size.y <= 0.0:
		hide_info()
		return
	var key := "%s:%s" % [
		str(source.get("kind", "")),
		str(source.get("unit_id", source.get("index", ""))),
	]
	_m._piece_info.show_info(info, key, anchor, _m.size, _m._skill_ui())


func _anchor() -> Rect2:
	match str(source.get("kind", "")):
		"board":
			if is_instance_valid(_m._board):
				var unit_id := str(source.get("unit_id", ""))
				# 多格单位（法天象地 3×3 等）按 footprint 包围盒定位，避免介绍框压住大图；
				# 单格单位 footprint 只有 1 格，结果与原来一致（零回归）。
				var state = _m._current_match_state()
				var cells: Array = state.board.footprint_of(unit_id) if state != null else []
				if not cells.is_empty():
					var box: Rect2 = _m._board.footprint_global_rect(cells)
					if box.size.x > 0.0 and box.size.y > 0.0:
						return box
				return _m._board.cell_global_rect(_m._board.unit_cell(unit_id))
		"bench":
			if is_instance_valid(_m._bench):
				return _m._bench.slot_global_rect(int(source.get("index", -1)))
		"shop":
			if is_instance_valid(_m._shop):
				return _m._shop.slot_global_rect(int(source.get("index", -1)))
	return Rect2()


## 介绍框只在没有更高优先级操作层时出现；它本身不拦截输入。
func allowed() -> bool:
	if _m._settings.is_open():
		return false
	if _m._drag_source != "":
		return false
	if is_instance_valid(_m._sell_shovel) and _m._sell_shovel.is_dragging():
		return false
	if is_instance_valid(_m._skill_menu) and _m._skill_menu.is_showing():
		return false
	if is_instance_valid(_m._treasure_menu) and _m._treasure_menu.is_showing():
		return false
	if is_instance_valid(_m._sandbox_stat_menu) and _m._sandbox_stat_menu.is_showing():
		return false
	if is_instance_valid(_m._chest_reward) and _m._chest_reward.is_showing():
		return false
	if is_instance_valid(_m._result_view) and _m._result_view.is_showing():
		return false
	if _m._skill_targeting_active():
		return false
	if _m._cloud_targeting_active():
		return false
	return true
