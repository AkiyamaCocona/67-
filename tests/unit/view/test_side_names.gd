extends TestCase

## 棋盘右侧竖排名：验证名字逐字换行、空白清理与过长截断。

const SideNamesScript := preload("res://scripts/match/side_names_view.gd")


func test_vertical_text_puts_each_character_on_its_own_line() -> void:
	assert_eq(SideNamesScript.vertical_text("敌", "123"), "敌\n1\n2\n3", "enemy prefix + name")
	assert_eq(SideNamesScript.vertical_text("你", "棋子"), "你\n棋\n子", "own prefix + name")


func test_prefix_remains_when_name_is_empty() -> void:
	assert_eq(SideNamesScript.vertical_text("敌", ""), "敌", "empty name keeps the prefix")


func test_clean_name_strips_whitespace_and_newlines() -> void:
	assert_eq(SideNamesScript.clean_name("  玩家 一\n"), "玩家一", "spaces and newlines are removed")
	assert_eq(SideNamesScript.clean_name(""), "", "empty stays empty")


func test_fit_name_keeps_short_names_and_ellipsizes_long_ones() -> void:
	assert_eq(SideNamesScript.fit_name("棋手", 4), "棋手", "short names are untouched")
	assert_eq(SideNamesScript.fit_name("一二三四五", 3), "一二…", "long names keep a prefix")
	assert_eq(SideNamesScript.fit_name("一二三四五", 1), "…", "single slot becomes an ellipsis")


func test_short_own_name_is_centred_in_the_bottom_two_rows() -> void:
	var top := SideNamesScript.local_top_for(1000.0, 700.0, 200.0, 10.0)
	assert_almost_eq(top, 755.0, 0.01, "glyph block centred in the 300px band")


func test_long_own_name_bottom_aligns_with_the_board_edge() -> void:
	var top := SideNamesScript.local_top_for(1000.0, 700.0, 400.0, 10.0)
	assert_almost_eq(top, 610.0, 0.01, "glyph bottom sits exactly on the board edge")
	assert_almost_eq(top + 400.0 - 10.0, 1000.0, 0.01, "label rect leaves one spacing below")
