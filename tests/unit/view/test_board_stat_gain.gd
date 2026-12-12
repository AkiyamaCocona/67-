extends "res://tests/test_case.gd"

## 增益飘字的纯逻辑：属性增量只看正增长，文本按 +A/H 合并。

const BoardScript := preload("res://scripts/board.gd")


func test_delta_takes_positive_gain() -> void:
	var delta: Dictionary = BoardScript.stat_gain_delta(
		{"hp": 2, "atk": 2}, {"hp": 3, "atk": 3}
	)
	assert_eq(int(delta.get("hp", 0)), 1, "hp +1")
	assert_eq(int(delta.get("atk", 0)), 1, "atk +1")


func test_delta_ignores_loss_and_no_change() -> void:
	var delta: Dictionary = BoardScript.stat_gain_delta(
		{"hp": 5, "atk": 5}, {"hp": 1, "atk": 5}
	)
	assert_eq(int(delta.get("hp", 0)), 0, "hp loss is not a gain")
	assert_eq(int(delta.get("atk", 0)), 0, "unchanged atk")


func test_delta_missing_previous_key_is_no_change() -> void:
	var delta: Dictionary = BoardScript.stat_gain_delta({}, {"hp": 9, "atk": 9})
	assert_eq(int(delta.get("hp", 0)), 0, "first sync never pops")
	assert_eq(int(delta.get("atk", 0)), 0, "first sync never pops atk")


func test_text_formats() -> void:
	assert_eq(BoardScript.stat_gain_text(1, 1), "+1/+1", "both small")
	assert_eq(BoardScript.stat_gain_text(10, 10), "+10/+10", "both big")
	assert_eq(BoardScript.stat_gain_text(2, 0), "+2 攻", "atk only")
	assert_eq(BoardScript.stat_gain_text(0, 3), "+3 命", "hp only")
	assert_eq(BoardScript.stat_gain_text(0, 0), "", "nothing")
