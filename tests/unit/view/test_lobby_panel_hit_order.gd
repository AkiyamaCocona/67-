extends TestCase

## 大厅面板层 GUI 命中顺序回归：Godot 4.7 Control 命中测试按子节点树序倒序（忽略 z_index），
## PanelLayer 必须排在 ModeCard0..4 / QuickLanBar 之后，否则模式卡抢走 LAN 面板按钮点击。
## 不在单测里 preload lobby.gd（其依赖的 NetSession autoload 在 test_runner._init 阶段未编译）。

const PanelLayerScript := preload("res://scenes/lobby/lobby_panel_layer.gd")
const ModeCardScript := preload("res://scenes/lobby/lobby_mode_card.gd")
const QuickBarScript := preload("res://scenes/lobby/lobby_quick_bar.gd")


func test_panel_layer_after_cards_wins_reverse_tree_order_hit_test() -> void:
	var root := Control.new()
	var layer = PanelLayerScript.new()
	root.add_child(layer)
	layer._ready()
	for i in 5:
		var card = ModeCardScript.new()
		card.name = "ModeCard%d" % i
		root.add_child(card)
	var quick_bar = QuickBarScript.new()
	quick_bar.name = "QuickLanBar"
	root.add_child(quick_bar)

	# 修复前：树序末尾是 QuickLanBar / ModeCard4，模式卡抢走面板区域点击。
	assert_ne(root.get_children().back(), layer, "before reorder a card/quick bar wins hit test")

	# 复刻 lobby.gd::_ready() 中的 move_child(_panel_layer, -1)。
	root.move_child(layer, -1)
	assert_eq(root.get_children().back(), layer, "after reorder PanelLayer wins reverse-order hit test")
	assert_eq(layer.z_index, 4000, "z_index contract unchanged")
	assert_eq(layer.mouse_filter, Control.MOUSE_FILTER_STOP, "dim stop filter unchanged")
	assert_false(layer.visible, "panel layer hidden until open")

	layer.free()
	quick_bar.free()
	for child in root.get_children():
		child.free()
	root.free()


func test_lobby_ready_reorders_panel_layer_after_building_quick_bar() -> void:
	var src := FileAccess.get_file_as_string("res://scenes/lobby/lobby.gd")
	var shell_pos := src.find("_build_shell()")
	var cards_pos := src.find("_build_cards()")
	var quick_pos := src.find("_build_quick_bar()")
	var reorder_pos := src.find("move_child(_panel_layer, -1)")
	var entrance_pos := src.find("_play_entrance()")
	assert_gt(float(shell_pos), 0.0, "_ready builds shell")
	assert_gt(float(cards_pos), float(shell_pos), "cards added after shell (and PanelLayer)")
	assert_gt(float(quick_pos), float(cards_pos), "quick bar added after cards")
	assert_gt(float(reorder_pos), float(quick_pos),
		"PanelLayer moved to last child after cards and quick bar")
	assert_gt(float(entrance_pos), float(reorder_pos), "entrance animation still plays after reorder")

	assert_true(src.contains("_panel_layer = PanelLayer.new()"), "PanelLayer created in _build_shell")
	assert_true(src.contains("add_child(_panel_layer)"), "PanelLayer added to lobby")
	assert_true(src.contains("ModeCard.new()") and src.contains("add_child(card)"),
		"mode cards are children of lobby")
	assert_true(src.contains("QuickBar.new()"), "quick bar is a child of lobby")

	var layer_src := FileAccess.get_file_as_string("res://scenes/lobby/lobby_panel_layer.gd")
	assert_true(layer_src.contains("z_index = 4000") and layer_src.contains("MOUSE_FILTER_STOP"),
		"panel layer keeps its z-index and stop filter contract")
