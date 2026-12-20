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
const HighlightView := preload("res://scripts/board/fatian_highlight_view.gd")
const Keywords := preload("res://scripts/art/keyword_stamps.gd")
const ActiveGlow := preload("res://scripts/art/active_glow.gd")
const FatianVisuals := preload("res://scripts/board/fatian_visuals.gd")
const FatianData := preload("res://core/rules/fatian_rules_data.gd")
const PieceInfoBuilder := preload("res://scripts/ui/piece_info_builder.gd")
const SkillEntries := preload("res://scripts/main_skill_entries.gd")
const HpBadgeArt := preload("res://scripts/art/hp_badge.gd")
const AtkBadgeArt := preload("res://scripts/art/atk_badge.gd")
## 敌方攻击法天象地按「悬停 footprint 格」判定（用户 2026-12-20 拍板）：纯视图/手势回归。
const AttackGesture := preload("res://scripts/match/attack_gesture.gd")
const CombatVisuals := preload("res://scripts/main_combat_visuals.gd")
const UnitAttackFX := preload("res://scripts/board/unit_attack_fx.gd")
const MatchStateScript := preload("res://core/model/match_state.gd")
const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")

const AIM_ATTACKER := "aim_enemy_attacker"
const AIM_FATIAN := "aim_player_fatian"
const AIM_CENTER := Vector2i(3, 5)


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
	# 满血 60/60、max_hp 60 透传；base_hp/base_atk 仍 -1 不显加成绿字。
	badge.set_stats(60, 60, -1, -1, 60)
	badge.set_seals(["ding", "jin"])
	badge.set_keywords({"first_strike": 1}, false)
	assert_eq(int(badge.get("_hp")), 60, "中心 HP 徽记应显示形态放大后的 60")
	assert_eq(int(badge.get("_atk")), 60, "中心 ATK 徽记应显示形态放大后的 60")
	assert_eq(int(badge.get("_max_hp")), 60, "max_hp 应透传给 HP 角标（满血白 / 受伤红）")
	assert_eq(int(badge.get("_base_hp")), -1, "base_hp 仍 -1，不显加成绿字")
	assert_eq(int(badge.get("_base_atk")), -1, "base_atk 仍 -1，不显加成绿字")
	assert_eq((badge.get("_status_keys") as Array).size(), 2, "状态印章层应在位")
	assert_true((badge.get("_keywords") as Dictionary).has("first_strike"),
		"关键词印章层应在位")
	# 两枚角标各占一个专属子节点。
	assert_true(is_instance_valid(badge.get("_hp_corner")) and is_instance_valid(badge.get("_atk_corner")),
		"HP/ATK 角标应画在专属子 CanvasItem 上")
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
	# 2026-12-21 简化后：不填充、去柔光、细描边、淡呼吸；周期仍区别于棋子可行动绿框。
	assert_almost_eq(float(FrameArt.MOVE_FILL_ALPHA), 0.0, 0.001,
		"落点格不应填充（回到 decisions/0039「不填充」口径）")
	assert_almost_eq(float(FrameArt.MOVE_CORNER_LEN), 0.12, 0.001,
		"四角括号应缩短到 0.12（不删除，保留引导性）")
	assert_almost_eq(FrameArt.move_breathe(0.0), 0.92, 0.001, "呼吸下限应为 0.92")
	assert_almost_eq(FrameArt.move_breathe(FrameArt.MOVE_BREATH_PERIOD * 0.5), 1.0, 0.001,
		"呼吸上限应为 1.0")
	assert_false(is_equal_approx(FrameArt.MOVE_BREATH_PERIOD, ActiveGlow.AURA_PERIOD),
		"落点呼吸周期应区别于普通棋子可行动绿框，避免语义混淆")
	assert_true(FrameArt.move_breathe(FrameArt.MOVE_BREATH_PERIOD * 0.5)
		> FrameArt.move_breathe(0.0), "落点格应随时间呼吸变亮")
	var src := (FrameArt as GDScript).get_source_code()
	assert_true(src.contains("static func draw_move_outline"))
	assert_false(src.contains("for i in range(2)"), "两层柔光循环应删除")
	assert_true(src.contains("maxf(1.5, s * 0.020)"), "描边应收细到 maxf(1.5, s*0.020)")
	assert_true(src.contains("JADE_LIGHT"), "四角括号色相保持 JADE 系，不变色")


func test_fatian_landing_owner_gate() -> void:
	# 门控纯函数：只有「非空 owner = 当前形态单位」才叠特殊样式；普通棋子/无归属一律不叠。
	var active := "player_monkey_fatian"
	assert_true(HighlightView.should_draw_fatian_landing(active, active),
		"形态单位自己的落点应叠特殊样式")
	assert_false(HighlightView.should_draw_fatian_landing("", active),
		"无归属（筋斗云/测试直设）不应叠特殊样式")
	assert_false(HighlightView.should_draw_fatian_landing("p_plain", active),
		"普通棋子的落点不应叠形态特殊样式")
	assert_false(HighlightView.should_draw_fatian_landing(active, ""),
		"无形态单位时不应叠特殊样式")
	assert_false(HighlightView.should_draw_fatian_landing("p_plain", "other_fatian"),
		"owner 与形态单位不一致不应叠特殊样式")
	var src := (HighlightView as GDScript).get_source_code()
	assert_true(src.contains("static func should_draw_fatian_landing"),
		"门控应为可单测的静态纯函数，不塞进 _draw")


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


func test_badge_corners_use_default_scripts_and_1_3_scale() -> void:
	# 第三轮表现：两枚角标照抄普通棋子默认徽记脚本，整枚视图等比放大 1.3×；
	# 旧的裸数字 / 假盾假血滴绘制必须删除。
	assert_almost_eq(float(BadgeArt.BADGE_SCALE), 1.3, 0.001,
		"角标视图放大系数应为 1.3（上限）")
	var vs: Vector2 = BadgeArt.badge_view_size(90.0)
	assert_almost_eq(vs.x, 117.0, 0.001, "90px 单格时角标视图应为 90*1.3=117px")
	assert_almost_eq(vs.y, 117.0, 0.001, "角标视图应正方形等比")
	var src := (BadgeArt as GDScript).get_source_code()
	assert_false(src.contains("func _draw_number"), "旧的裸数字绘制函数应删除")
	assert_false(src.contains("static func _draw_number"), "旧的裸数字绘制函数应删除")
	assert_true(src.contains("class CornerBadge"), "应有专属子 CanvasItem 角标类")
	assert_true(src.contains("HP.draw(self, view_size"), "HP 角标应走默认 hp_badge.draw")
	assert_true(src.contains("ATK.draw(self, view_size"), "ATK 角标应走默认 atk_badge.draw")
	# position 承担偏移：角标内部中心落在 badge_centers() 的目标中心。
	var centers: Dictionary = BadgeArt.badge_centers(
		Rect2(0, 0, 270, 270), 90.0
	)
	var hp_pos: Vector2 = BadgeArt.corner_badge_position("hp", centers["hp"], vs)
	var atk_pos: Vector2 = BadgeArt.corner_badge_position("atk", centers["atk"], vs)
	assert_true(hp_pos.is_equal_approx(centers["hp"] - HpBadgeArt.badge_center(vs)),
		"HP 子节点 position 应让内部血滴中心落在目标中心")
	assert_true(atk_pos.is_equal_approx(centers["atk"] - AtkBadgeArt.atk_badge_center(vs)),
		"ATK 子节点 position 应让内部盾心数字落在目标中心")
	# ATK 左下 / HP 右下（两枚角标中心关于外框竖直中轴对称）。
	var atk_c: Vector2 = centers["atk"]
	var hp_c: Vector2 = centers["hp"]
	assert_almost_eq(atk_c.x + hp_c.x, 270.0, 0.001,
		"ATK/HP 角标中心应关于外框竖直中轴对称")
	assert_almost_eq(atk_c.y, hp_c.y, 0.001, "两枚角标应在同一高度")


func test_badge_corner_children_wired_to_default_scripts() -> void:
	# 徽记层持有两枚专属子画布，各自带默认徽记脚本需要的参数（kind/view_size/max_hp）。
	var badge := BadgeView.new()
	badge.configure(_nine_cells(), 4, SystemFont.new(), {})
	badge.set_stats(45, 60, -1, -1, 60)
	var hp_corner: Control = badge.get("_hp_corner")
	var atk_corner: Control = badge.get("_atk_corner")
	assert_true(is_instance_valid(hp_corner) and is_instance_valid(atk_corner),
		"两枚角标应有专属子节点")
	assert_eq(str(hp_corner.get("kind")), "hp", "HP 子节点应走 hp_badge 路径")
	assert_eq(str(atk_corner.get("kind")), "atk", "ATK 子节点应走 atk_badge 路径")
	assert_eq(int(hp_corner.get("max_value")), 60, "HP 子节点应收到 max_hp，用于满血白/受伤红")
	assert_eq(int(hp_corner.get("value")), 45, "HP 子节点应收到当前血 45（受伤态红字）")
	# 子节点用 node position 承担偏移（不会被默认脚本内部 draw_set_transform 冲掉）。
	var cell := 90.0
	var centers: Dictionary = BadgeArt.badge_centers(
		Rect2(Vector2.ZERO, badge.size), cell
	)
	var vs: Vector2 = BadgeArt.badge_view_size(cell)
	hp_corner.position = BadgeArt.corner_badge_position("hp", centers["hp"], vs)
	atk_corner.position = BadgeArt.corner_badge_position("atk", centers["atk"], vs)
	assert_true(hp_corner.position.is_equal_approx(
		centers["hp"] - HpBadgeArt.badge_center(vs)), "HP 子节点应定位到外框右下")
	assert_true(atk_corner.position.is_equal_approx(
		centers["atk"] - AtkBadgeArt.atk_badge_center(vs)), "ATK 子节点应定位到外框左下")
	assert_almost_eq(float(BadgeArt.badge_view_size(cell).x), 117.0, 0.001,
		"角标 view_size 应为 1.3× 单格")
	badge.free()


func test_enemy_aim_fatian_uses_hovered_footprint_cell() -> void:
	# rng=1 的敌方棋子紧邻法天象地九宫上沿：只有悬停的那枚 footprint 格可打；
	# 同一单位的中心格在射程外，不亮准星、不提交，也绝不吸附到中心/最近格。
	var ctx := _aim_state()
	var state = ctx["state"]
	var board := AimBoard.new()
	for cell in state.board.footprint_of(AIM_FATIAN):
		board.cells[cell] = AIM_FATIAN
	board.cells[Vector2i(3, 3)] = AIM_ATTACKER
	var arrow := AimArrow.new()
	var gesture = AttackGesture.new()
	gesture.setup(board, state, arrow, func() -> bool: return true, func() -> void: pass, {})
	var requests: Array = []
	gesture.attack_requested.connect(
		func(aid: String, tid: String, cell: Vector2i) -> void:
			requests.append([aid, tid, cell])
	)
	gesture._candidate_id = AIM_ATTACKER
	gesture._aiming = true

	var in_range := Vector2i(3, 4)  # 攻击者 rng=1 的邻格；中心 (3,5) 距离 2
	var shown := board.cell_global_center(in_range)
	gesture._update_aim(shown)
	assert_true(arrow.last_valid, "悬停射程内的 footprint 格应显示准星")
	assert_true(arrow.last_center.is_equal_approx(shown),
		"箭头终点 = 悬停格中心，不吸附到单位中心格")
	var info: Dictionary = gesture._target_info(shown)
	assert_eq(info.get("cell"), in_range, "target_info 应保留悬停格")
	assert_true(bool(info.get("valid", false)), "该 footprint 格应可攻击")
	assert_true(gesture.finish_aim_at(shown), "在该格松手应提交攻击")
	assert_eq(requests.size(), 1, "一次松手只提交一次")
	assert_eq(str(requests[0][0]), AIM_ATTACKER)
	assert_eq(str(requests[0][1]), AIM_FATIAN)
	assert_eq(requests[0][2], in_range, "target_cell 必须保真为玩家点击的悬停格")

	# 同一单位中心格不在 rng=1 射程内：即便别的 footprint 格可打，也不亮准星/不可攻击。
	gesture._candidate_id = AIM_ATTACKER
	gesture._aiming = true
	var center_shown := board.cell_global_center(AIM_CENTER)
	var info2: Dictionary = gesture._target_info(center_shown)
	assert_false(bool(info2.get("valid", true)), "中心格在射程外，不应可攻击")
	gesture._update_aim(center_shown)
	assert_false(arrow.last_valid, "悬停非射程格不显示准星")
	assert_false(gesture.finish_aim_at(center_shown), "非射程格松手不提交攻击")
	assert_eq(requests.size(), 1, "非法格不应追加攻击请求")
	gesture.free()
	arrow.free()
	board.free()


func test_enemy_aim_never_snaps_to_other_footprint_cells() -> void:
	# 多格可打时点哪格打哪格：三次不同悬停格 → 三个不同的 target_cell。
	var ctx := _aim_state()
	var state = ctx["state"]
	var board := AimBoard.new()
	for cell in state.board.footprint_of(AIM_FATIAN):
		board.cells[cell] = AIM_FATIAN
	board.cells[Vector2i(3, 3)] = AIM_ATTACKER
	var arrow := AimArrow.new()
	var gesture = AttackGesture.new()
	gesture.setup(board, state, arrow, func() -> bool: return true, func() -> void: pass, {})
	var cells: Array = []
	gesture.attack_requested.connect(
		func(_aid: String, _tid: String, cell: Vector2i) -> void: cells.append(cell)
	)
	for cell in [Vector2i(3, 4), Vector2i(2, 4), Vector2i(4, 4)]:
		gesture._candidate_id = AIM_ATTACKER
		gesture._aiming = true
		assert_true(gesture.finish_aim_at(board.cell_global_center(cell)),
			"射程内 footprint 格 %s 应可攻击" % str(cell))
	assert_eq(cells, [Vector2i(3, 4), Vector2i(2, 4), Vector2i(4, 4)],
		"每枚悬停格都应原样透传，绝不自动吸附/选最近格")
	gesture.free()
	arrow.free()
	board.free()


func test_aim_cell_mapping_under_180_view_flip() -> void:
	# 联机 180° 只翻视图：屏幕坐标 → 核心格由 board.cell_at_global 完成；
	# 手势只用该核心格判合法并定位准星，不旋转棋子/文字/箭头图案。
	var ctx := _aim_state()
	var state = ctx["state"]
	var board := AimBoard.new()
	board.flip = true
	for cell in state.board.footprint_of(AIM_FATIAN):
		board.cells[cell] = AIM_FATIAN
	board.cells[Vector2i(3, 3)] = AIM_ATTACKER
	var arrow := AimArrow.new()
	var gesture = AttackGesture.new()
	gesture.setup(board, state, arrow, func() -> bool: return true, func() -> void: pass, {})
	var core_cell := Vector2i(3, 4)
	var shown := board.cell_global_center(core_cell)
	assert_eq(board.cell_at_global(shown), core_cell, "翻转视图的全局坐标应映射回同一核心格")
	var info: Dictionary = gesture._target_info(shown)
	assert_eq(info.get("cell"), core_cell, "目标格必须是核心坐标，不是翻转后的视图坐标")
	gesture._candidate_id = AIM_ATTACKER
	gesture._aiming = true
	gesture._update_aim(shown)
	assert_true(arrow.last_valid, "翻转视图下悬停射程内格仍应亮准星")
	assert_true(arrow.last_center.is_equal_approx(shown), "准星画在屏幕该格中心，图案不旋转")
	gesture.free()
	arrow.free()
	board.free()


func test_attack_fx_landing_cell_sentinels_and_preservation() -> void:
	assert_eq(UnitAttackFX.resolved_target_cell(Vector2i(3, 4)), Vector2i(3, 4),
		"指定 footprint 格应保真落到命中特效")
	assert_eq(UnitAttackFX.resolved_target_cell(Vector2i(-1, -1), Vector2i(4, 6)),
		Vector2i(4, 6), "哨兵才回退单位中心（普通 1×1 零回归）")
	assert_eq(UnitAttackFX.resolved_target_cell(Vector2i(-1, -1)), Vector2i(-1, -1),
		"无回退时保持哨兵")


func test_attack_request_target_cell_flows_to_both_paths() -> void:
	var visuals = CombatVisuals.new()
	var main := FakeVisualsMain.new()
	main._local_turn_flow = FakeAttackFlow.new()
	main._online_turn_flow = FakeAttackFlow.new()
	visuals.setup(main)
	# 纯逻辑测试：注入空调度器，避免表现队列去真 Node 上建 Tween。
	visuals._queue.setup(null, func(_duration: float, _callback: Callable): return null)

	visuals.on_attack_requested(AIM_ATTACKER, AIM_FATIAN, Vector2i(4, 4))
	assert_eq(main._local_turn_flow.calls.size(), 1, "本地路径应收到一次攻击")
	assert_eq(main._local_turn_flow.calls[0][2], Vector2i(4, 4),
		"本地链路 target_cell 必须透传")
	assert_eq(visuals.get("_pending_attack_cell"), Vector2i(4, 4),
		"本地命中落点应有兜底缓存")

	main._online = true
	visuals.on_attack_requested(AIM_ATTACKER, AIM_FATIAN, Vector2i(2, 4))
	assert_eq(main._online_turn_flow.calls.size(), 1, "联机路径应收到一次攻击请求")
	assert_eq(main._online_turn_flow.calls[0][2], Vector2i(2, 4),
		"联机命令链路 target_cell 必须透传")

	# 客机事件回放的末参也走同一落点（Vector2i / {col,row} 都能读）。
	visuals.on_client_attack_visual(AIM_ATTACKER, AIM_FATIAN, 12, false, 0, "", false,
		{"col": 3, "row": 4})
	assert_eq(visuals.get("_pending_attack_cell"), Vector2i(2, 4),
		"客机按事件回放，使用事件末参，不碰本地提交缓存")


func _aim_state() -> Dictionary:
	var state = MatchStateScript.new()
	state.setup(
		{
			"first_side": "player", "max_rounds": 30,
			"heroes": {"player": "h_p", "enemy": "h_e"},
			"star_scaling": {"hp": [1.0, 2.0, 4.0], "atk": [1.0, 2.0, 4.0]},
		},
		{"h_p": _aim_hero_def(), "h_e": _aim_hero_def()},
		{
			"cols": 8, "rows": 8,
			"deployment": {"player": {"rows": [6, 7]}, "enemy": {"rows": [0, 1]}},
			"hero_start": {"player": {"col": 0, "row": 7}, "enemy": {"col": 7, "row": 0}},
		}
	)
	MatchFlowScript.start_match(state)
	state.active_side = "enemy"  # 敌方回合：敌方攻击者可行动

	var attacker = BattleUnitScript.new()
	attacker.setup_from_data(AIM_ATTACKER, "ink_blade", {
		"id": "ink_blade", "is_hero": false, "rarity": 1, "cost": 3,
		"attack_pattern": "any", "move_pattern": "orthogonal",
		"abilities": ["basic_attack"], "traits": [],
		"stats": {"hp": 10, "atk": 4, "mov": 2, "rng": 1},
	}, "enemy", Vector2i(3, 3), 1)
	attacker.entry_seq = state.next_entry_seq()
	state.get_player("enemy").add_unit(attacker)
	assert_true(state.board.place(AIM_ATTACKER, Vector2i(3, 3)), "place rng=1 attacker")

	var target = BattleUnitScript.new()
	target.setup_from_data(AIM_FATIAN, "monkey_king", {
		"id": "monkey_king", "is_hero": false, "rarity": 3, "cost": 3,
		"attack_pattern": "forward_arc", "move_pattern": "orthogonal",
		"abilities": ["basic_attack"], "traits": [],
		"stats": {"hp": 12, "atk": 12, "mov": 3, "rng": 1},
	}, "player", AIM_CENTER, 3)
	target.entry_seq = state.next_entry_seq()
	target.fatian_active = true
	target.fatian_form = {
		"active": true, "center": AIM_CENTER, "mult": 5,
		"base_attack_radius": 3, "attack_radius": 3, "footprint_radius": 1,
	}
	var cells: Array[Vector2i] = []
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			cells.append(AIM_CENTER + Vector2i(dx, dy))
	assert_true(state.board.place_footprint(AIM_FATIAN, cells), "place 3x3 footprint")
	state.get_player("player").add_unit(target)
	return {"state": state, "attacker": attacker, "target": target}


func _aim_hero_def() -> Dictionary:
	return {
		"is_hero": true, "rarity": 0, "attack_pattern": "any", "move_pattern": "any",
		"stats": {"hp": 30, "atk": 1, "mov": 1, "rng": 1},
	}


class AimBoard extends Control:
	signal unit_press_started(unit_id: String)
	const CELL := 80.0
	var cells: Dictionary = {}
	var flip := false

	func cell_at_global(global_pos: Vector2) -> Vector2i:
		var local: Vector2 = get_global_transform().affine_inverse() * global_pos
		if local.x < 0.0 or local.y < 0.0 or local.x > 640.0 or local.y > 640.0:
			return Vector2i(-1, -1)
		var col := int(local.x / CELL)
		return Vector2i(7 - col if flip else col, int(local.y / CELL))

	func cell_global_center(cell: Vector2i) -> Vector2:
		var col := 7 - cell.x if flip else cell.x
		return get_global_transform() * Vector2((float(col) + 0.5) * CELL, (float(cell.y) + 0.5) * CELL)

	func cell_global_rect(cell: Vector2i) -> Rect2:
		var center := cell_global_center(cell)
		return Rect2(center - Vector2(CELL, CELL) * 0.5, Vector2(CELL, CELL))

	func unit_at(cell: Vector2i) -> String:
		return str(cells.get(cell, ""))

	func unit_cell(unit_id: String) -> Vector2i:
		for cell in cells:
			if str(cells[cell]) == unit_id:
				return cell
		return Vector2i(-1, -1)

	func unit_global_center(unit_id: String) -> Vector2:
		return cell_global_center(unit_cell(unit_id))

	func unit_edge_point(unit_id: String, _direction: Vector2) -> Vector2:
		return unit_global_center(unit_id)

	func cancel_unit_press(_unit_id: String) -> void:
		pass

	func set_attack_range_cells(_list: Array, _owner_id := "") -> void:
		pass

	func clear_attack_range_cells() -> void:
		pass


class AimArrow extends Control:
	var last_valid := false
	var last_center := Vector2.ZERO

	func begin(_from: Vector2, _edge: Callable = Callable()) -> void:
		pass

	func set_aim(_to: Vector2, valid: bool, center := Vector2.ZERO, _rect := Rect2()) -> void:
		last_valid = valid
		last_center = center

	func stop() -> void:
		pass


class FakeAttackFlow extends RefCounted:
	var calls: Array = []
	var last_client_attack_immune_units: Array = []

	func attack_unit(a: String, t: String, cell = Vector2i(-1, -1)) -> Dictionary:
		calls.append([a, t, cell])
		return {"ok": true}

	func request_attack_unit(a: String, t: String, cell = Vector2i(-1, -1)) -> bool:
		calls.append([a, t, cell])
		return true


class FakeVisualsMain extends RefCounted:
	var _online := false
	var _local_turn_flow = null
	var _online_turn_flow = null
	var _board = null
	var _last_attack_duration := 0.0
	var _settings = FakeSettings.new()

	func _skill_targeting_active() -> bool:
		return false

	func _can_place_now() -> bool:
		return true

	func _cancel_result_wait() -> void:
		pass

	func _current_hud():
		return null

	func _show_toast(_text: String) -> void:
		pass

	func _sync_all() -> void:
		pass

	func create_tween():
		return null


class FakeSettings extends RefCounted:
	func is_open() -> bool:
		return false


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
