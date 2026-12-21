extends TestCase

## 身外化身表现 / 交互单测（不加载完整主场景）：
## - 分身识别只读公开 shenwai_caster_id，别塞进状态印章容器；
## - 「分」印几何固定在右上、180° 只翻格位不旋转；纯程序绘制路径点数固定；
## - 召唤 / 移动 / 消散 FX 时间线（0.9 / 0.3 / 0.25）与 estimate；
## - 客机公开事件格子的三种形状与哨兵；
## - 技能栏三态文案（可放 / 已用 / 四种前提不足）且绝不显示「未接入」；
## - 介绍框 shenwai_line 与令牌「分」印开关。

const Art := preload("res://scripts/art/shenwai_art.gd")
const Fx := preload("res://scripts/match/shenwai_fx.gd")
const Visuals := preload("res://scripts/board/shenwai_visuals.gd")
const Helper := preload("res://scripts/ui/shenwai_skill_helper.gd")
const PieceView := preload("res://scripts/art/piece_view.gd")
const PieceViewArt := preload("res://scripts/art/piece_view_art.gd")
const StatusSealView := preload("res://scripts/art/status_seal_view.gd")
const SkillEntries := preload("res://scripts/main_skill_entries.gd")
const PieceInfoBuilder := preload("res://scripts/ui/piece_info_builder.gd")

const SHENWAI_ID := "monkey_enhance_shenwaihuashen"


class FakeUnit extends RefCounted:
	var battle_unit_id: String = "clone_1"
	var def_id: String = "monkey_king_clone"
	var side: String = "player"
	var pos: Vector2i = Vector2i(3, 5)
	var shenwai_caster_id: String = "caster_1"
	var hp: int = 6
	var max_hp: int = 6
	var atk: int = 6
	var is_hero: bool = false
	var star: int = 3
	var rarity: int = 1
	var entered_board_this_turn: bool = false
	var action_quotas: Dictionary = {}
	var abilities: Array = []
	var enhancements: Array = []
	var keyword_stacks: Dictionary = {}
	var transform_info_data: Dictionary = {}

	func is_alive() -> bool:
		return hp > 0

	func is_transformed() -> bool:
		return false

	func is_stealthed() -> bool:
		return false

	func has_protection_shield() -> bool:
		return false

	func transform_remaining_turns() -> int:
		return 0


class FakeState extends RefCounted:
	var units: Array = []
	## 核心累积契约：shenwai_events 全量追加、shenwai_seq == size()。
	var shenwai_events: Array = []
	var shenwai_seq: int = 0

	func get_units() -> Array:
		return units

	func find_unit(id: String):
		for unit in units:
			if unit != null and str(unit.battle_unit_id) == id:
				return unit
		return null


class FakeCombat extends RefCounted:
	## 只记录入队种类，不真正调用播放闭包，便于断言「播了哪几条」。
	var kinds: Array = []

	func enqueue_presentation(kind: String, _play: Callable, _estimate: float) -> void:
		kinds.append(kind)


class FakeBoard extends Control:
	func cell_global_rect(cell: Vector2i) -> Rect2:
		return Rect2(float(cell.x * 10), float(cell.y * 10), 10.0, 10.0)


class FakeVisualsMain extends RefCounted:
	var _board = null
	var _combat_visuals = null
	var _kai_font = null
	var _current = null
	var _online_turn_flow = null
	var _rematch_in_progress: bool = false

	func _current_match_state():
		return _current


class FakeShenwaiRules extends RefCounted:
	var code: String = ""

	func is_shenwai_ability(_ability: Dictionary) -> bool:
		return true

	func check(_state, _caster, _ability: Dictionary) -> String:
		return code


class FakeConfig extends RefCounted:
	var abilities: Dictionary = {}

	func get_ability(id: String) -> Dictionary:
		return abilities.get(id, {})

	func get_piece(_id: String) -> Dictionary:
		return {"id": "monkey_king", "name_key": "piece.monkey_king.name"}

	func get_hero(_id: String) -> Dictionary:
		return {}


class FakeHost extends RefCounted:
	var state = null
	var config = null

	func get_node_or_null(path: String):
		if path == "/root/ConfigDB":
			return config
		return null

	func _current_match_state():
		return state

	func _piece_display_name(_piece: Dictionary, fallback_id: String) -> String:
		return fallback_id


func _ability() -> Dictionary:
	return {
		"id": SHENWAI_ID,
		"gold_cost": 1,
		"action_cost": "action",
		"effects": [{"type": "shenwai_clones"}],
		"description_key": "ability.monkey_enhance_shenwaihuashen.desc",
		"name_key": "ability.monkey_enhance_shenwaihuashen.name",
	}


func _enemy(id: String, cell: Vector2i) -> FakeUnit:
	var unit := FakeUnit.new()
	unit.battle_unit_id = id
	unit.side = "enemy"
	unit.pos = cell
	return unit


func test_enemy_count_radius_reads_data() -> void:
	# 兜底半径来自数据 count_radius，不在 UI 硬编码（避免再次漂移）。
	assert_eq(Helper.COUNT_RADIUS_FALLBACK, 3)
	assert_eq(Helper.count_radius(), 3, "无能力时读数据叶子默认 count_radius=3")
	var ability_r3 := _ability()
	ability_r3["effects"] = [{"type": "shenwai_clones", "count_radius": 3}]
	assert_eq(Helper.count_radius(ability_r3), 3, "读能力 count_radius=3")
	var ability_r2 := _ability()
	ability_r2["effects"] = [{"type": "shenwai_clones", "count_radius": 2}]
	assert_eq(Helper.count_radius(ability_r2), 2, "读能力 count_radius=2，不被默认值覆盖")


func test_infer_detail_counts_radius_three() -> void:
	# 旧口径 ≤2 只数到 4 枚近敌会误报「不足 5 个」；新口径 ≤3 计入切比雪夫恰为 3 的第 5 枚。
	var state := FakeState.new()
	var caster := FakeUnit.new()
	caster.battle_unit_id = "caster_1"
	caster.def_id = "monkey_king"
	caster.shenwai_caster_id = ""
	caster.pos = Vector2i(3, 3)
	state.units = [caster]
	var close_cells := [
		Vector2i(3, 2), Vector2i(4, 3), Vector2i(3, 4), Vector2i(2, 3),
	]  # 切比雪夫 ≤2
	for i in close_cells.size():
		state.units.append(_enemy("near_%d" % i, close_cells[i]))
	var far := _enemy("far_1", Vector2i(6, 3))  # 切比雪夫恰为 3
	state.units.append(far)

	assert_eq(Helper._near_enemy_count(state, caster), 5, "半径 ≤3 计入第 5 枚远敌")
	# 未知错误码走 _infer_detail：5 敌满足，不再误报「不足 5 个」。
	var detail := str(Helper.detail("SOME_UNKNOWN_CODE", state, caster))
	assert_false(detail.contains("不足"), "_infer_detail 半径 3 下不得误报不足，got '%s'" % detail)
	# 数据覆盖为半径 2：只数 4 枚，兜底阈值仍为 5 → 正确提示不足。
	var ability_r2 := _ability()
	ability_r2["effects"] = [{"type": "shenwai_clones", "count_radius": 2}]
	assert_eq(Helper._near_enemy_count(state, caster, ability_r2), 4, "半径 ≤2 只数 4 枚")
	state.units.erase(far)
	assert_eq(Helper.detail("SOME_UNKNOWN_CODE", state, caster), Helper.TEXT_NO_ENEMY,
		"仅 4 敌（≤2 内）时兜底仍提示不足 5 个")
	# 委托核心路径未受影响：FakeShenwaiRules 的 check 仍原样返回。
	var fake_rules := FakeShenwaiRules.new()
	fake_rules.code = "ERR_CLONES_ALIVE"
	Helper._rules = fake_rules
	assert_eq(Helper.check(state, caster, _ability()), "ERR_CLONES_ALIVE",
		"核心可用时 check 仍委托核心，不落入半径兜底")
	Helper._rules = null


func test_clone_detection_reads_public_field_only() -> void:
	var clone := FakeUnit.new()
	assert_true(Art.is_clone(clone), "有 shenwai_caster_id 即分身")
	clone.shenwai_caster_id = ""
	assert_false(Art.is_clone(clone), "普通单位不应被误判")
	assert_false(Art.is_clone(null), "空单位不是分身")
	clone.shenwai_caster_id = "caster_1"
	assert_true(Art.is_clone_of(clone, "caster_1"), "按施法者 id 匹配")
	assert_false(Art.is_clone_of(clone, "other"), "别的施法者不匹配")


func test_seal_keys_untouched() -> void:
	# 规格硬约束：「分」印不得进入状态印章容器（固定 ding/jin，牵动快照校验）。
	assert_eq(StatusSealView.VALID_KEYS.size(), 2, "状态印章容器仍只两枚")
	assert_false(StatusSealView.VALID_KEYS.has("fen"), "不得新增分印 key")
	assert_eq(str(Art.SEAL_TEXT), "分")


func test_seal_rect_top_right_and_flip_invariant() -> void:
	var rect := Rect2(0, 0, 100, 100)
	var seal := Art.seal_rect(rect)
	assert_true(seal.position.x > rect.size.x * 0.5, "分印应在右上角")
	assert_true(seal.position.y < rect.size.y * 0.5)
	assert_eq(seal, Art.seal_rect(rect), "分印几何纯函数，不随视角翻转变化")


func test_side_clone_count_public_only() -> void:
	var state := FakeState.new()
	var c1 := FakeUnit.new()
	var c2 := FakeUnit.new()
	c2.battle_unit_id = "clone_2"
	var normal := FakeUnit.new()
	normal.battle_unit_id = "monkey_1"
	normal.shenwai_caster_id = ""
	var enemy_clone := FakeUnit.new()
	enemy_clone.battle_unit_id = "clone_enemy"
	enemy_clone.side = "enemy"
	state.units = [c1, c2, normal, enemy_clone]
	assert_eq(Art.side_clone_count(state, "player"), 2, "只数己方存活分身")
	assert_eq(Art.side_clone_count(state, "enemy"), 1, "敌方分身单独计")
	assert_eq(Art.side_clone_count(null, "player"), 0)


func test_phase_is_clamped() -> void:
	assert_almost_eq(Art.phase(-1.0, 0.9), 0.0, 0.001)
	assert_almost_eq(Art.phase(0.45, 0.9), 0.5, 0.001)
	assert_almost_eq(Art.phase(9.0, 0.9), 1.0, 0.001)


func test_summon_light_points_fixed_budget() -> void:
	var points := Art.summon_light_points(
		Vector2(0, 0), [Vector2(10, 0), Vector2(20, 0)], 0.5
	)
	assert_eq(points.size(), Art.LIGHT_POINTS, "金点数量固定，不随帧数增长")
	var again := Art.summon_light_points(
		Vector2(0, 0), [Vector2(10, 0), Vector2(20, 0)], 0.5
	)
	assert_eq(points, again, "同输入同输出（确定性）")


func test_fx_timelines_and_estimates() -> void:
	assert_almost_eq(Art.SUMMON_DURATION, 0.90, 0.001)
	assert_almost_eq(Art.MOVE_DURATION, 0.30, 0.001)
	assert_almost_eq(Art.DISPEL_DURATION, 0.25, 0.001)
	assert_almost_eq(Art.ATTACK_DURATION, 0.40, 0.001)
	assert_true(Art.SUMMON_ESTIMATE > Art.SUMMON_DURATION, "estimate 要覆盖动画")
	assert_true(Art.MOVE_ESTIMATE > Art.MOVE_DURATION)
	assert_true(Art.DISPEL_ESTIMATE > Art.DISPEL_DURATION)

	var node := Fx.new()
	node.configure(Fx.KIND_SUMMON, Vector2.ZERO, [Vector2(10, 10)], null)
	assert_almost_eq(node.duration(), 0.90, 0.001)
	node.advance(0.30)
	assert_false(node.is_finished(), "0.30s 召唤未播完")
	node.advance(0.65)
	assert_true(node.is_finished(), "0.95s 召唤已播完")
	node.free()


func test_public_cell_shapes() -> void:
	assert_eq(Visuals._public_cell(Vector2i(3, 5)), Vector2i(3, 5))
	assert_eq(Visuals._public_cell([4, 6]), Vector2i(4, 6))
	assert_eq(Visuals._public_cell({"col": 2, "row": 7}), Vector2i(2, 7))
	assert_eq(Visuals._public_cell("bad"), Vector2i(-1, -1), "哨兵回退")


func test_detail_texts_match_spec() -> void:
	assert_eq(Helper.detail(""), Helper.TEXT_READY)
	assert_true(Helper.TEXT_READY.contains("1 金"), "技能栏费用文案为 1 金")
	assert_eq(Helper.detail("ERR_NOT_ENOUGH_ENEMIES"), "附近敌方棋子不足5个")
	assert_eq(Helper.detail("ERR_CLONES_EXIST"), "场上已有分身")
	assert_eq(Helper.detail("ERR_FATIAN_FORM"), "法天象地形态不可释放")
	assert_eq(Helper.detail("ERR_SUMMONING_SICK"), "召唤失调中")
	assert_eq(Helper.detail("ERR_ALREADY_USED"), "本回合已施放")
	# 空格不足失败：走本地化表，不为原始 key / 不空白，且与 toast 同源。
	var no_cell := str(Helper.detail("ERR_NO_EMPTY_CELL"))
	assert_eq(no_cell, str(TranslationServer.translate("ui.shenwai.no_summon_cell")))
	assert_false(no_cell.is_empty())
	assert_false(no_cell.contains("ui.shenwai"))


func test_no_summon_cell_localized_zh_cn() -> void:
	var previous_locale := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	assert_eq(Helper.no_summon_cell_text(), "空格不足无法召唤")
	TranslationServer.set_locale("en")
	assert_eq(Helper.no_summon_cell_text(), "Not enough empty cells to summon")
	TranslationServer.set_locale(previous_locale)


func test_ability_detection_data_driven() -> void:
	assert_true(Helper.is_shenwai_ability(_ability()))
	assert_false(Helper.is_shenwai_ability({"effects": [{"type": "action_quota"}]}))
	assert_false(Helper.is_shenwai_ability({}))


func test_skill_entry_three_states_never_unimplemented() -> void:
	var fake_rules := FakeShenwaiRules.new()
	Helper._rules = fake_rules  # 锁定核心校验返回值，隔离规则实现差异
	var state := FakeState.new()
	var monkey := FakeUnit.new()
	monkey.battle_unit_id = "caster_1"
	monkey.def_id = "monkey_king"
	monkey.enhancements = [SHENWAI_ID]
	state.units = [monkey]

	var config := FakeConfig.new()
	config.abilities[SHENWAI_ID] = _ability()
	var host := FakeHost.new()
	host.state = state
	host.config = config
	var entries := SkillEntries.new()
	entries.setup(host)

	# 前提不足：灰显 + 规定文案，绝不出现「未接入」。
	fake_rules.code = "ERR_NOT_ENOUGH_ENEMIES"
	var list := entries.piece_skill_entries(monkey)
	assert_eq(list.size(), 1, "只产生身外化身一行")
	var entry: Dictionary = list[0]
	assert_eq(str(entry.get("kind", "")), "shenwai")
	assert_eq(int(entry.get("cost", 0)), 1)
	assert_false(bool(entry.get("available", true)), "前提不足应灰显")
	assert_eq(str(entry.get("detail", "")), "附近敌方棋子不足5个")
	assert_false(str(entry.get("detail", "")).contains("未接入"))

	# 可放：施放 · 1 金。
	fake_rules.code = ""
	entry = entries.piece_skill_entries(monkey)[0]
	assert_true(bool(entry.get("available", false)), "前提满足应可放")
	assert_eq(str(entry.get("detail", "")), Helper.TEXT_READY)

	# 已用 / 已有分身 / 法天象地 / 召唤失调：四态文案均不发「未接入」。
	for pair in [
		["ERR_ALREADY_USED", "本回合已施放"],
		["ERR_CLONES_ALIVE", "场上已有分身"],
		["ERR_FATIAN_ACTIVE", "法天象地形态不可释放"],
	]:
		fake_rules.code = str(pair[0])
		entry = entries.piece_skill_entries(monkey)[0]
		assert_false(bool(entry.get("available", true)))
		assert_eq(str(entry.get("detail", "")), str(pair[1]))
		assert_false(str(entry.get("detail", "")).contains("未接入"))
	monkey.entered_board_this_turn = true
	fake_rules.code = "ERR_CANNOT_ACT"
	entry = entries.piece_skill_entries(monkey)[0]
	assert_false(bool(entry.get("available", true)))
	assert_eq(str(entry.get("detail", "")), "召唤失调中")
	# 空格不足（ERR_NO_EMPTY_CELL）：技能栏 detail 与失败 toast 同源，走本地化表。
	monkey.entered_board_this_turn = false
	fake_rules.code = "ERR_NO_EMPTY_CELL"
	entry = entries.piece_skill_entries(monkey)[0]
	assert_false(bool(entry.get("available", true)))
	assert_eq(str(entry.get("detail", "")), Helper.no_summon_cell_text())
	assert_false(str(entry.get("detail", "")).contains("未接入"))
	Helper._rules = null


func test_info_line_for_clone() -> void:
	var state := FakeState.new()
	var caster := FakeUnit.new()
	caster.battle_unit_id = "caster_1"
	caster.def_id = "monkey_king"
	var clone := FakeUnit.new()
	clone.battle_unit_id = "clone_1"
	clone.shenwai_caster_id = "caster_1"
	state.units = [caster, clone]
	var config := FakeConfig.new()
	var info := PieceInfoBuilder.shenwai_line_for(config, clone, state)
	assert_true(info.contains("身外化身"), "分身介绍框应注明身外化身")
	assert_true(info.contains("召唤"), "应注明由谁召唤")
	assert_true(info.contains("攻 6 / 血 6"), "应显示锁定后面板")
	# 新口径：不可主动操作 + 三方向随机移动 + 24 格内嘲讽优先自动攻击。
	assert_true(info.contains("无法被主动操作"), "介绍框应注明不可主动操作")
	assert_true(info.contains("随机向左前"), "介绍框应注明三方向随机移动")
	assert_true(info.contains("24 格内"), "介绍框应注明 24 格范围")
	assert_true(info.contains("嘲讽"), "介绍框应注明嘲讽优先")
	var normal := FakeUnit.new()
	normal.shenwai_caster_id = ""
	assert_eq(PieceInfoBuilder.shenwai_line_for(config, normal, state), "")


func test_piece_view_shenwai_flag() -> void:
	var view := PieceView.new()
	assert_false(view.shenwai)
	view.set_shenwai(true)
	assert_true(view.shenwai, "令牌分身标记可切换")
	view.set_shenwai(false)
	assert_false(view.shenwai)
	view.free()


func test_piece_view_art_wires_seal() -> void:
	# 绘制入口必须接入「分」印，且分身不额外绘制关键词印章（令牌本体仍照常）。
	var source := str((PieceViewArt as GDScript).get_source_code())
	assert_true(source.contains("draw_token_seal"), "前景绘制应接入分印")
	assert_true(source.contains("view.shenwai"), "分印只在 shenwai 标记时绘制")
	var view := PieceView.new()
	view.shenwai = true
	assert_eq(view.keywords.size(), 0, "分身不带关键词印章")
	view.free()


## --- 累积事件数组消费（manager I2）---

func _move_event(col: int) -> Dictionary:
	return {
		"type": "shenwai_move", "clone_id": "clone_%d" % col,
		"from": {"col": col, "row": 5}, "to": {"col": col + 1, "row": 5},
	}


func _visuals_rig() -> Array:
	var fake_main := FakeVisualsMain.new()
	fake_main._board = FakeBoard.new()
	fake_main._combat_visuals = FakeCombat.new()
	var visuals := Visuals.new()
	visuals.setup(fake_main)
	var state := FakeState.new()
	fake_main._current = state
	return [visuals, fake_main, state]


func test_sync_consumes_only_new_slice_of_cumulative_events() -> void:
	var rig := _visuals_rig()
	var visuals = rig[0]
	var fake_main = rig[1]
	var state = rig[2]
	state.shenwai_events = [_move_event(0), _move_event(1)]
	state.shenwai_seq = 2
	visuals.sync(state)
	assert_eq(fake_main._combat_visuals.kinds.size(), 2, "首播应消费两条累积事件")
	assert_eq(visuals._last_seq, 2, "_last_seq 应等于已消费条数")
	# 同条数再次同步：不重播历史。
	visuals.sync(state)
	assert_eq(fake_main._combat_visuals.kinds.size(), 2, "同条数不得重播历史")
	# 追加一条：只播新增切片 [2:3]，不重播前两条。
	state.shenwai_events.append(_move_event(2))
	state.shenwai_seq = 3
	visuals.sync(state)
	assert_eq(fake_main._combat_visuals.kinds.size(), 3, "只播新增一条")
	assert_eq(visuals._last_seq, 3)


func test_client_signal_and_sync_do_not_double_play() -> void:
	var rig := _visuals_rig()
	var visuals = rig[0]
	var fake_main = rig[1]
	var state = rig[2]
	state.shenwai_events = [_move_event(0)]
	state.shenwai_seq = 1
	# 客机信号只作触发；信号后紧跟的 _sync_all() 也调 sync，同一条只消费一次。
	visuals.on_client_visual(state.shenwai_events.duplicate(true))
	visuals.sync(state)
	assert_eq(fake_main._combat_visuals.kinds.size(), 1, "信号 + sync 不得双播")


func test_sync_resets_when_event_count_drops_to_zero() -> void:
	var rig := _visuals_rig()
	var visuals = rig[0]
	var fake_main = rig[1]
	var state = rig[2]
	state.shenwai_events = [_move_event(0), _move_event(1)]
	state.shenwai_seq = 2
	visuals.sync(state)
	visuals._clone_cells["clone_1"] = Vector2i(2, 5)
	# 重赛归零：count < _last_seq → reset，不播任何事件。
	state.shenwai_events = []
	state.shenwai_seq = 0
	visuals.sync(state)
	assert_eq(visuals._last_seq, 0, "重赛应清空已消费条数")
	assert_true(visuals._clone_cells.is_empty(), "重赛应清空分身格位缓存")
	assert_eq(fake_main._combat_visuals.kinds.size(), 2, "重赛归零不得重播旧事件")
