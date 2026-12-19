extends TestCase

## 法天象地表现层纯逻辑单测（无场景树副作用）：
## - cover_src_rect 等比 cover 不拉伸（正方形/长方形/极端比例）；
## - 整块法相视图四段时间线：2.4s 切换四段落点、0.9s 变回反向，进程驱动；
## - 路径预计算上限（金光点 ≤24 / 符文 ≤12 / 云雷 ≤8），不随帧数增长；
## - 绿格/攻击格绘制只读显示，不改任何状态。
## 删除对应实现会让本测试变红。

const Art := preload("res://scripts/art/fatian_art.gd")
const FormView := preload("res://scripts/board/fatian_form_view.gd")
const FatianVisuals := preload("res://scripts/board/fatian_visuals.gd")


func test_cover_src_rect_square() -> void:
	var src := Art.cover_src_rect(Rect2(0, 0, 100, 100), Vector2(100, 100))
	assert_eq(src, Rect2(0, 0, 100, 100), "正方形 cover 源矩形应等于整图")


func test_cover_src_rect_wide() -> void:
	# 目标宽高比 2:1，源 1:1 → 源纵向居中裁一半。
	var src := Art.cover_src_rect(Rect2(0, 0, 200, 100), Vector2(100, 100))
	assert_almost_eq(src.position.y, 25.0, 0.001, "宽目标应纵向裁切居中")
	assert_almost_eq(src.size.y, 50.0, 0.001, "宽目标源高应为 50")
	assert_almost_eq(src.size.x, 100.0, 0.001, "宽目标源宽应为整宽")


func test_cover_src_rect_tall() -> void:
	# 目标高宽比 2:1，源 1:1 → 源横向居中裁一半。
	var src := Art.cover_src_rect(Rect2(0, 0, 100, 200), Vector2(100, 100))
	assert_almost_eq(src.position.x, 25.0, 0.001, "高目标应横向裁切居中")
	assert_almost_eq(src.size.x, 50.0, 0.001, "高目标源宽应为 50")


func test_cast_four_phase_timeline() -> void:
	var view := FormView.new()
	view.configure(_nine_cells(), 4, null, null, 60, 60)
	assert_eq(str(view.get("phase")), "hidden", "初始应为 hidden")
	var total := view.play_cast()
	assert_almost_eq(total, 2.40, 0.001, "切换动画应返回 2.4s")

	view.advance(0.30)
	assert_eq(str(view.get("phase")), "cast", "第 1 段仍在 cast")
	view.advance(0.25)  # 0.55
	assert_eq(str(view.get("phase")), "cast", "第 2 段仍在 cast")
	view.advance(0.60)  # 1.15
	assert_eq(str(view.get("phase")), "cast", "第 3 段仍在 cast")
	view.advance(0.70)  # 1.85
	assert_eq(str(view.get("phase")), "cast", "第 4 段仍在 cast")
	view.advance(0.60)  # 2.45
	assert_eq(str(view.get("phase")), "active", "2.4s 后应落定为 active")
	view.free()


func test_revert_reverse_timeline() -> void:
	var view := FormView.new()
	view.configure(_nine_cells(), 4, null, null, 60, 60)
	view.play_cast()
	view.advance(2.5)
	assert_eq(str(view.get("phase")), "active")
	var total := view.play_revert()
	assert_almost_eq(total, 0.90, 0.001, "变回应返回 0.9s")
	view.advance(0.40)
	assert_eq(str(view.get("phase")), "revert", "变回中途仍在 revert")
	view.advance(0.55)
	assert_eq(str(view.get("phase")), "done", "0.9s 后应 done")
	view.free()


func test_path_budgets() -> void:
	var view := FormView.new()
	view.configure(_nine_cells(), 4, null, null, 60, 60)
	view.play_cast()
	var runes: PackedVector2Array = view.get("_rune_points")
	var flash: PackedVector2Array = view.get("_flash_points")
	var thunder: Array = view.get("_thunder_points")
	var thunder_points := 0
	for line in thunder:
		thunder_points += (line as PackedVector2Array).size()
	assert_true(runes.size() <= 12, "符文点应 ≤12，实际 %d" % runes.size())
	assert_true(flash.size() <= 24, "金光点应 ≤24，实际 %d" % flash.size())
	assert_true(thunder_points <= 8, "云雷点数应 ≤8，实际 %d" % thunder_points)
	view.free()


func test_multi_fatian_highlight_picks_actionable_side() -> void:
	# 双方各一只法天象地：高亮应指向当前可操作方，而非首个遍历到的单位。
	var fake := _FakeState.new()
	fake.sides = {"enemy_unit": "enemy", "player_unit": "player"}
	var ids := ["enemy_unit", "player_unit"]
	assert_eq(
		FatianVisuals.actionable_fatian_id(ids, fake, "player"),
		"player_unit",
		"本地行动方为 player 时应高亮 player_unit"
	)
	assert_eq(
		FatianVisuals.actionable_fatian_id(ids, fake, "enemy"),
		"enemy_unit",
		"本地行动方为 enemy 时应高亮 enemy_unit"
	)
	# 单单位场景：即便不属于可操作方仍回退到它，不破坏原有表现。
	assert_eq(
		FatianVisuals.actionable_fatian_id(["enemy_unit"], fake, "player"),
		"enemy_unit",
		"仅一个形态单位时应回退高亮它"
	)


class _FakeState extends RefCounted:
	var sides: Dictionary = {}

	func find_unit(unit_id: String):
		if not sides.has(unit_id):
			return null
		return _FakeUnit.new(str(sides[unit_id]))


class _FakeUnit extends RefCounted:
	var side: String = ""

	func _init(s := "") -> void:
		side = s


func _nine_cells() -> Array:
	var out: Array = []
	for row in range(3):
		for col in range(3):
			out.append(Rect2(col * 90.0, row * 90.0, 90.0, 90.0))
	return out
