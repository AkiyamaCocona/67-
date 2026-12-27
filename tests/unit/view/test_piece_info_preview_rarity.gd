extends TestCase

## 介绍框预览令牌不绘制底部稀有度菱形点（描述层纯表现）：
## - PieceView 缺省 show_rarity=true（棋盘/备战席/拖拽影子/三合/宝箱候选保持原样）；
## - PieceArt.draw_rarity_pips(opts) 缺省 true，仅显式 show_rarity=false 关闭；
## - piece_view_art 把 view.show_rarity 透传进 draw_board_token 的 opts；
## - 介绍框专用预览实例 _preview_piece 初始即 show_rarity=false（右侧「稀有度」行已展示）。

const PieceView := preload("res://scripts/art/piece_view.gd")
const PieceViewArt := preload("res://scripts/art/piece_view_art.gd")
const PieceArt := preload("res://scripts/art/piece_art.gd")
const PieceInfoPanel := preload("res://scripts/ui/piece_info_panel.gd")


func test_piece_view_rarity_pips_default_on_and_toggleable() -> void:
	var view = PieceView.new()
	assert_true(view.show_rarity, "棋盘/备战席等默认仍绘制稀有度菱形点")
	view.set_show_rarity(false)
	assert_false(view.show_rarity, "介绍框可关闭稀有度菱形点")
	view.set_show_rarity(true)
	assert_true(view.show_rarity, "可恢复绘制")
	view.free()


func test_piece_art_rarity_pips_flag_defaults_true() -> void:
	assert_true(PieceArt.draw_rarity_pips({}), "缺省 opts 保持原行为")
	assert_true(
		PieceArt.draw_rarity_pips({"show_rarity": true}),
		"显式 true 绘制"
	)
	assert_true(
		PieceArt.draw_rarity_pips({"active": true, "keywords": {"taunt": 1}}),
		"其它 opts 不影响稀有度点默认绘制"
	)
	assert_false(
		PieceArt.draw_rarity_pips({"show_rarity": false}),
		"show_rarity=false 关闭稀有度菱形点"
	)


func test_piece_view_art_wires_show_rarity_to_token_opts() -> void:
	var source := str((PieceViewArt as GDScript).get_source_code())
	assert_true(
		source.contains("\"show_rarity\": view.show_rarity"),
		"令牌 opts 必须透传 view.show_rarity"
	)
	assert_true(
		source.contains("ART.draw_board_token("),
		"仍由 draw_board_token 统一绘制令牌"
	)


func test_info_panel_preview_disables_rarity_pips() -> void:
	var panel = PieceInfoPanel.new()
	panel.setup(SystemFont.new())
	assert_false(
		panel._preview_piece.show_rarity,
		"介绍框预览令牌关闭底部稀有度菱形点"
	)
	panel.free()
