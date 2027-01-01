class_name HaomaoRules
extends RefCounted

## 猴哥 3★ 强化「救命毫毛」（2026-12-18 decisions/0037）：
## 被动、一次性免死。有效技能在致命伤害结算瞬间（HP 归零前）由 BattleUnit.take_damage
## 抹掉本次伤害并回满血；本规则在 MatchFlow.resolve_deaths 之前把挂起的救回落到备战席，
## 清临时状态、标记已失效并产出公开事件。无空格则恢复真实死亡，走完整死亡/亡语流程。
## 纯逻辑：不碰场景树、输入、网络、文件 IO。

const DataScript := preload("res://core/rules/haomao_rules_data.gd")
## 状态印章清理（纯逻辑）：救回会清掉定身，需同步注销「定」印章；「金」随原身强化保留。
const StatusSealRulesScript := preload("res://core/rules/status_seal_rules.gd")
const FatianRulesDataScript := preload("res://core/rules/fatian_rules_data.gd")
const FreezeRulesScript := preload("res://core/rules/freeze_rules.gd")

const SIDES := ["player", "enemy"]
const EVENT_RESCUE := "haomao_rescue"


## 展示三态（valid / invalid / spent / none）；技能行与介绍框按此显示。
static func state_of(unit) -> String:
	return DataScript.state(unit)


## 该单位身上是否有等待处理的救回（供快照/调试）。
static func has_pending_rescue(state) -> bool:
	if state == null:
		return false
	for side in SIDES:
		var player = state.get_player(side)
		if player == null:
			continue
		for unit in player.units.values():
			if unit != null and bool(unit.haomao_rescue_pending):
				return true
	return false


## 在死亡检查之前结算所有挂起的救回。返回被救单位 id 数组。
## 由 MatchFlow.resolve_deaths 入口调用；这样「救下 = 没有死亡」，不走亡语/胜负/死亡清理。
static func resolve_rescues(state) -> Array[String]:
	var rescued: Array[String] = []
	if state == null:
		return rescued
	var events: Array = []
	for side in SIDES:
		var player = state.get_player(side)
		if player == null:
			continue
		# 用 id 列表遍历：救回会把单位从 player.units 移除。
		for unit_id in player.units.keys():
			var unit = player.units.get(unit_id, null)
			if unit == null or not bool(unit.haomao_rescue_pending):
				continue
			unit.haomao_rescue_pending = false
			var bench_index: int = player.first_empty_bench_for_merge()
			if bench_index < 0:
				# 无空格：恢复真实死亡，后续 resolve_deaths 走完整流程（含定海神针亡语）。
				unit.hp = 0
				unit.pending_death = true
				continue
			var event := _rescue_to_bench(state, player, unit, bench_index)
			events.append(event)
			rescued.append(str(unit_id))
	if not events.is_empty():
		record_events(state, events)
	return rescued


## 救回一枚单位：恢复原身 → 清临时状态 → 移出棋盘/在场 → 写入备战席空格。
## 保留 unit_id / entry_seq / 加成 / 强化(含 origin+spent) / 关键词 / 宝器。
static func _rescue_to_bench(state, player, unit, bench_index: int) -> Dictionary:
	var from_cell: Vector2i = unit.haomao_rescue_from_cell
	if from_cell == Vector2i.ZERO:
		from_cell = Vector2i(unit.pos)
	_apply_save(unit)
	FreezeRulesScript.clear_on_unit(state, unit, "haomao_rescue")
	if state.board != null and state.board.unit_at(from_cell) == unit.battle_unit_id:
		state.board.remove_at(from_cell)
	player.remove_unit(unit.battle_unit_id)
	player.set_bench_piece(
		bench_index,
		str(unit.def_id),
		int(unit.star),
		unit.bonuses,
		unit.enhancements,
		0,
		unit.keyword_stacks,
		str(unit.treasure_id),
		str(unit.battle_unit_id),
		int(unit.entry_seq),
		unit.enhancement_origins,
		bool(unit.haomao_spent),
		unit.limited_used
	)
	return {
		"type": EVENT_RESCUE,
		"unit_id": str(unit.battle_unit_id),
		"side": str(unit.side),
		"from_cell": from_cell,
		"bench_index": int(bench_index),
		"full_hp": int(unit.hp),
	}


## 按「原身猴哥」结算救回：变身中先丢弃复制体变化变回原身，再回满血、
## 标记一次性已失效、清空所有临时状态、重置本回合行动记录。
static func _apply_save(unit) -> void:
	# 法天象地（定稿 §5）：致命拦截 → 先撤层回 1×1（底层已按 N10 折算、血≈0），
	# 再由下面的「回满原面板 M」覆盖折算；三头六臂按 D1 随撤层恢复。
	if FatianRulesDataScript.is_active(unit):
		FatianRulesDataScript.revert(unit)
	if unit.is_transformed():
		var transform_effect: Dictionary = unit.get_timed_effect("transform")
		if not transform_effect.is_empty():
			unit.restore_from_transform(transform_effect)
		unit.remove_timed_effects("transform")
	unit.hp = maxi(1, int(unit.max_hp))
	unit.pending_death = false
	unit.alive = true
	# 原身自己的救命毫毛标记为已失效；origin 写回原身 unit_id（绑定不断）。
	var origins: Dictionary = unit.enhancement_origins
	origins[DataScript.ENHANCEMENT_ID] = str(unit.battle_unit_id)
	unit.enhancement_origins = origins
	unit.haomao_spent = true
	# 临时状态全部结束（隐身 / 火眼标记 / 定身 / 护罩 / 变身）。
	unit.remove_timed_effects("stealth")
	unit.clear_mark(true)
	unit.remove_timed_effects("immobilize")
	# 定身结束即注销「定」印章（不碰「金」）：保留序号会让之后重获该状态排不到最右。
	StatusSealRulesScript.unregister(unit, StatusSealRulesScript.KEY_DING)
	unit.remove_timed_effects("protection_shield")
	# 本回合行动记录重置；再上阵按普通部署带召唤失调（先攻例外）。
	unit.begin_turn()
	unit.haomao_rescue_pending = false
	unit.haomao_rescue_from_cell = Vector2i.ZERO


## 公开救回事件入账（房主权威；客机按 haomao_events 回放，不本地算致命伤害）。
static func record_events(state, events: Array) -> void:
	if state == null or events.is_empty():
		return
	state.haomao_events = events.duplicate(true)
	state.haomao_seq = int(state.haomao_seq) + 1
