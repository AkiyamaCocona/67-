extends TestCase

## 技能行布局回归：长状态文案不能被 Label 撑开压住方孔钱价签。
## 根因是 detail Label 默认 clip_text=false，Godot 会按文字固有宽度自动放大 size.x，
## 右对齐文字因此越过独立的价签列。这里断言文字列在固定列内换行、始终不越过价签列。

const ROW := preload("res://scripts/ui/hero_skill_row.gd")


func _font() -> SystemFont:
	return SystemFont.new()


func _row(detail: String, ui: float) -> Object:
	var row = ROW.new()
	var skill := {
		"id": "s", "name": "身外化身", "cost": 1, "detail": detail,
	}
	row.setup(_font(), skill, ui, Vector2(190.0 * ui, 50.0 * ui))
	return row


## 各种长文案 + 不同 ui 下，状态列尺寸固定在布局给定宽度，且结束于价签列左侧。
func test_long_detail_never_expands_into_cost_column() -> void:
	var long_details := [
		"本 回 合 已 用 过 主 动 技 能",
		"不能连续定身同一目标",
		"附近敌方棋子不足5个",
		"法天象地形态不可释放",
		"空格不足无法召唤",
	]
	for ui in [0.72, 1.0, 1.5]:
		for detail in long_details:
			var row = _row(detail, ui)
			var label: Label = row._detail_label
			var cost: Control = row._cost_view
			assert_true(label.clip_text, "detail label must clip to its column")
			assert_le(
				label.size.x, 56.0 * ui + 0.5,
				"detail label width stays in its column (ui=%f)" % ui
			)
			assert_lt(
				label.position.x + label.size.x, cost.position.x,
				"detail text stays left of the coin (ui=%f)" % ui
			)
			assert_true(
				row.detail_is_truncated(),
				"long detail is flagged so the tooltip can show the full text"
			)
			assert_eq(row.full_detail(), detail, "full detail text is retained")
			row.free()


## 短文案不变：状态列仍贴着价签列左侧，不触发补全全文。
func test_short_detail_fits_and_is_not_flagged() -> void:
	var row = _row("伤 15", 1.0)
	var label: Label = row._detail_label
	var cost: Control = row._cost_view
	assert_lt(label.position.x + label.size.x, cost.position.x, "short detail clears the coin")
	assert_false(row.detail_is_truncated(), "short detail is not truncated")
	row.free()


## 被动行没有价签，也不受该回归影响。
func test_passive_row_has_no_cost_view() -> void:
	var row = ROW.new()
	row.setup(_font(), {
		"id": "p", "name": "三头六臂", "cost": 0, "detail": "被动", "passive": true,
	}, 1.0, Vector2(190.0, 50.0))
	assert_false(row._cost_view.visible, "passive row hides the coin price tag")
	row.free()
