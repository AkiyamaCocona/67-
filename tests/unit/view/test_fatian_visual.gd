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
const BadgeArt := preload("res://scripts/art/fatian_badge_art.gd")
const FrameArt := preload("res://scripts/art/fatian_frame_art.gd")
const Keywords := preload("res://scripts/art/keyword_stamps.gd")
const ActiveGlow := preload("res://scripts/art/active_glow.gd")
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


func test_revert_hides_badge_and_frame_overlays() -> void:
	# 变回 1×1 后，3×3 边框与中心 HP/ATK/关键词徽记必须同整块法相一起隐藏；
	# 同单位再次展开应恢复显隐（2026-12-20 残留 bug 回归）。
	var view := FormView.new()
	view.configure(_nine_cells(), 4, null, null, 60, 60)
	var badge := BadgeView.new()
	badge.configure(_nine_cells(), 4, null, {})
	var frame := Control.new()
	view.bind_overlays(badge, frame)
	view.play_cast()
	assert_true(badge.visible and frame.visible, "展开时徽记/边框应可见")
	view.advance(2.5)
	view.play_revert()
	assert_true(badge.visible and frame.visible, "变回动画中徽记/边框仍应可见")
	view.advance(0.95)
	assert_eq(str(view.get("phase")), "done")
	assert_false(view.visible, "变回后整块法相应隐藏")
	assert_false(badge.visible, "变回后中心徽记（HP/ATK/关键词）必须隐藏")
	assert_false(frame.visible, "变回后 3×3 外边框必须隐藏")
	view.play_cast()
	assert_true(badge.visible and frame.visible, "再次展开应恢复徽记/边框显隐")
	view.free()
	badge.free()
	frame.free()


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


func test_no_fa_glyph_drawn() -> void:
	# 第二轮用户确认：fatian.png 未自带「法」字，程序绘制的字应彻底删除（法相图案本身保留）。
	assert_false((Art as GDScript).get_source_code().contains("draw_fa_glyph"),
		"fatian_art.gd 不应残留「法」字绘制函数")
	assert_false((FormView as GDScript).get_source_code().contains("draw_fa_glyph"),
		"整块法相视图不应调用「法」字绘制")
	assert_false((Art as GDScript).get_source_code().contains("func draw_fa_glyph"),
		"程序绘制的「法」字方法应不存在")


func test_badges_outer_corners_and_keywords_top_left() -> void:
	# HP/ATK 移到整个 3×3 外框下角；关键词竖排左上；状态印章仍在中心格。
	var box := Rect2(0.0, 0.0, 270.0, 270.0)
	var cell := 90.0
	var center := Rect2(90.0, 90.0, 90.0, 90.0)
	var centers: Dictionary = BadgeArt.badge_centers(box, cell)
	var atk: Vector2 = centers["atk"]
	var hp: Vector2 = centers["hp"]
	assert_true(atk.x < cell and atk.y > cell * 2.0, "ATK 应在整体 3×3 外框左下角")
	assert_true(hp.x > cell * 2.0 and hp.y > cell * 2.0, "HP 应在整体 3×3 外框右下角")
	assert_true(atk.y > center.end.y and hp.y > center.end.y, "徽记应在中心格之外")
	var origin: Vector2 = BadgeArt.keyword_origin(box, cell)
	assert_true(origin.x < cell and origin.y < cell, "关键词应从 3×3 左上角开始")
	var seal: Vector2 = BadgeArt.status_seal_anchor(center, cell)
	assert_true(center.has_point(seal), "状态印章应仍在中心格（用户明确例外）")
	var cs: Array = Keywords.column_centers(origin, cell, 4)
	assert_eq(cs.size(), 4, "关键词应能纵向堆叠多枚")
	var pitch: float = (cs[1] as Vector2).y - (cs[0] as Vector2).y
	for i in range(cs.size()):
		assert_almost_eq((cs[i] as Vector2).x, origin.x, 0.001, "关键词竖排 x 应一致")
		if i > 0:
			assert_almost_eq((cs[i] as Vector2).y - (cs[i - 1] as Vector2).y, pitch, 0.001,
				"关键词应等距向下堆叠")
	var ids: Array = Keywords.column_keyword_ids({
		"first_strike": 1, "taunt": 1, "thorns": 2,
	})
	assert_eq(ids, ["taunt", "thorns", "first_strike"], "关键词沿用固定顺序")


func test_landing_outline_breathing_distinct_from_piece_frame() -> void:
	# 落点格加强：加粗描边 + 柔光呼吸 + 轻微半透明填充；周期与棋子可行动绿框不同。
	assert_true(FrameArt.MOVE_FILL_ALPHA > 0.0, "落点格应有轻微半透明填充")
	assert_false(is_equal_approx(FrameArt.MOVE_BREATH_PERIOD, ActiveGlow.AURA_PERIOD),
		"落点呼吸周期应区别于普通棋子可行动绿框，避免语义混淆")
	assert_true(FrameArt.move_breathe(FrameArt.MOVE_BREATH_PERIOD * 0.5)
		> FrameArt.move_breathe(0.0), "落点格应随时间呼吸变亮")
	assert_true((FrameArt as GDScript).get_source_code().contains("static func draw_move_outline"))


func test_footprint_frame_state_colors() -> void:
	# 3×3 整圈外边框：可行动绿 / 敌方红 / 其余金；静态纯函数、可断言。
	var green: Color = FrameArt.frame_color("active", 0.0)
	var red: Color = FrameArt.frame_color("enemy", 0.0)
	var gold: Color = FrameArt.frame_color("gold", 0.0)
	assert_true(green.g > green.r and green.g > green.b, "可行动外框应着绿色")
	assert_true(red.r > red.g and red.r > red.b, "敌方外框应着红色")
	assert_true(gold.r > gold.b and gold.g > gold.b, "其余外框应着金色")
	assert_true((FrameArt as GDScript).get_source_code().contains("static func draw_footprint_frame"))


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
