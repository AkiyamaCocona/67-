extends TestCase

## 法天象地表现层纯逻辑单测（无场景树副作用）：
## - cover_src_rect 等比 cover 不拉伸（正方形/长方形/极端比例）；
## - 整块法相视图四段时间线：2.4s 切换四段落点、0.9s 变回反向，进程驱动；
## - 路径预计算上限（金光点 ≤24 / 符文 ≤12 / 云雷 ≤8），不随帧数增长；
## - 绿格/攻击格绘制只读显示，不改任何状态；
## - decisions/0040：落定后不逐帧呼吸、中心徽记层数据、攻击格数按公开 attack_radius 动态显示。
## 删除对应实现会让本测试变红。

const Art := preload("res://scripts/art/fatian_art.gd")
const FormView := preload("res://scripts/board/fatian_form_view.gd")
const BadgeView := preload("res://scripts/board/fatian_badge_view.gd")
const FatianVisuals := preload("res://scripts/board/fatian_visuals.gd")
const FatianData := preload("res://core/rules/fatian_rules_data.gd")
const PieceInfoBuilder := preload("res://scripts/ui/piece_info_builder.gd")
const SkillEntries := preload("res://scripts/main_skill_entries.gd")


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


func test_active_has_no_persistent_breathing() -> void:
	# decisions/0040：去掉落定后的循环呼吸光（_breath / active 期 _process）。
	var view := FormView.new()
	view.configure(_nine_cells(), 4, null, null, 60, 60)
	view.play_cast()
	view.advance(2.5)
	assert_eq(str(view.get("phase")), "active", "2.4s 后应落定 active")
	assert_true(view.get("_breath") == null, "不应保留逐帧呼吸值 _breath")
	assert_false(view.is_processing(), "落定后不应继续 _process 逐帧推进")
	var elapsed_before: float = view.get("elapsed")
	view.advance(0.5)
	assert_almost_eq(float(view.get("elapsed")), elapsed_before, 0.001,
		"active 为静态落定态，elapsed 不再推进")
	view.free()


func test_center_badge_layer_fields() -> void:
	# 中心格徽记层持有 60 数值 + 状态印章 + 关键词印章数据（decisions/0040）。
	var badge := BadgeView.new()
	badge.configure(_nine_cells(), 4, null, {"ink": Color.BLACK, "paper": Color.WHITE})
	badge.set_stats(60, 60)
	badge.set_seals(["ding", "jin"])
	badge.set_keywords({"first_strike": 1}, false)
	assert_eq(int(badge.get("_hp")), 60, "中心 HP 徽记应显示形态放大后的 60")
	assert_eq(int(badge.get("_atk")), 60, "中心 ATK 徽记应显示形态放大后的 60")
	assert_eq((badge.get("_status_keys") as Array).size(), 2, "状态印章层应在位")
	assert_true((badge.get("_keywords") as Dictionary).has("first_strike"),
		"关键词印章层应在位")
	badge.free()


func test_attack_cell_count_from_public_radius() -> void:
	# 攻击格数按公开 attack_radius 动态算，不再写死 40（decisions/0040）。
	var fake := _FatianUnit.new(3)
	assert_eq(FatianData.attack_cells_for(fake).size(), 40, "无宝器 R=3 → 40 格")
	fake.fatian_form["attack_radius"] = 4
	assert_eq(FatianData.attack_cells_for(fake).size(), 72, "持定海神针 R=4 → 72 格")
	var info_line := PieceInfoBuilder.fatian_line_for(fake)
	assert_true(info_line.contains("72 格攻击"),
		"介绍框攻击格数应随 attack_radius 变化，实际 '%s'" % info_line)
	var entries := SkillEntries.new()
	var span := entries.fatian_span_text(fake, {})
	assert_true(span.contains("72 格攻击"),
		"技能栏攻击格数应随 attack_radius 变化，实际 '%s'" % span)
	fake.fatian_form["attack_radius"] = 3
	assert_true(PieceInfoBuilder.fatian_line_for(fake).contains("40 格攻击")
		and entries.fatian_span_text(fake, {}).contains("40 格攻击"),
		"无宝器 R=3 仍应动态显示 40 格")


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


class _FatianUnit extends RefCounted:
	var fatian_active := true
	var fatian_form: Dictionary = {}
	var pos := Vector2i(3, 5)

	func _init(radius: int) -> void:
		fatian_form = {
			"active": true, "center": pos, "mult": 5,
			"footprint_radius": 1, "attack_radius": radius,
		}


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
