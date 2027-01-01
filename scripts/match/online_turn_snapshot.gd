extends RefCounted

## 客机：应用房主快照，并按事件序号变化请求播放三合/技能/筋斗云/攻击表现。
## 由 online_turn_flow.gd 持有，直接接 NetSession.match_snapshot_received。
## 攻击 HP 差反推与误打误撞参数抽取到 online_turn_attack_infer.gd；含小雪 format 32 接线。

const SNAPSHOT_SCRIPT := preload("res://core/net/match_snapshot.gd")
const FORMAT := preload("res://core/net/match_snapshot_format.gd")
const XFORMAT := preload("res://core/net/match_snapshot_format_xiaoxue.gd")
const AttackInferScript := preload("res://scripts/match/online_turn_attack_infer.gd")
const RedirectScript := preload("res://scripts/match/online_turn_redirect_infer.gd")
const ZheyuPresentationScript := preload("res://scripts/match/zheyu_presentation.gd")

var _f = null
## 哲宇 / 冻结客机状态驱动表现（无新同步 signal；只读公开事件按新切片回放）。
var _zheyu_presentation = null
## 客机已回放到的公开攻击事件序号（从原始快照 dict 读取，与镜像 state 无关）。
## 重赛首帧按新快照 seq 重置，避免旧局序号压住新局。
var _attack_seq_seen := 0


## flow 是 online_turn_flow.gd 实例。
func setup(flow) -> void:
	_f = flow
	if _zheyu_presentation == null:
		_zheyu_presentation = ZheyuPresentationScript.new()
	# 单元测试最小 flow 替身可能是没有 get_parent 的 RefCounted（如 test_dinghai 的
	# FakeFlow）：先 has_method 守卫，避免 setup 阶段刷 Nonexistent function
	# 'get_parent' SCRIPT ERROR；真实 OnlineTurnFlow 是 Node，行为不变（接主场景父节点）。
	if _f != null and _f.has_method("get_parent"):
		_zheyu_presentation.setup(_f.get_parent())


func on_snapshot_received(snapshot: Dictionary) -> void:
	if _f._host or _f.director == null or _f.director.state == null:
		return
	var state = _f.director.state

	# 快照前保存全部单位引用与 acted 标记；死亡单位会在 apply 时被移除，
	# 但仍可用这些引用反推它被谁攻击、伤害是多少。
	var before: Dictionary = AttackInferScript.capture_before_state(state)
	var units_before: Dictionary = before.get("units_before", {})
	var acted_before: Dictionary = before.get("acted_before", {})

	var merge_seq_before := int(state.merge_seq)
	var ability_seq_before := int(state.ability_seq)
	var cloud_seq_before := int(state.cloud_seq)
	var huoyan_seq_before := int(state.huoyan_seq)
	var transform_seq_before := int(state.transform_seq)
	var shield_seq_before := int(state.shield_seq)
	var immobilize_seq_before := int(state.immobilize_seq)
	# format 25 公开法天象地事件：旧快照/未落地字段缺省为 0，不报错、不回放（缺省兼容）。
	var fatian_seq_before := _snapshot_seq(state, "fatian_seq")
	# format 27 公开攻击事件：直接从房主快照 dict 读取（事件权威，与镜像 state 无关）；
	# 旧快照（26）/未落地字段缺省为 0，不报错、不回放，回退 HP 差反推（中心格）现状。
	var attack_seq_before := _attack_seq_seen
	# format 24 公开荆棘事件：旧快照/未落地字段缺省为 0，不报错、不回放（缺省兼容）。
	var thorns_seq_before := _snapshot_seq(state, "thorns_seq")
	# format 28 身外化身公开事件：旧快照（27）/未落地字段缺省为 0，不报错、不回放（缺省兼容）。
	var shenwai_seq_before := FORMAT.shenwai_seq_of(state)
	# format 32 误打误撞 / 雪中迷途公开事件：apply 前的镜像 seq；apply 后只回放新切片。
	var misdirect_seq_before := XFORMAT.misdirect_seq_of(state)
	var confusion_seq_before := _snapshot_seq(state, "confusion_seq")
	if not SNAPSHOT_SCRIPT.apply(snapshot, state):
		return
	_f._pending = false
	_f._clear_selection()
	# 卵神抛硬币（format 29）：emit 之前先入队抛币（与房主 sync_all 同序），随后 sync_all 幂等去重。
	_check_coinflip_before_events(state)

	var suppress_visual: bool = _f._suppress_rematch_visual
	_f._suppress_rematch_visual = false
	# 哲宇 / 通用冻结（format 37）：客机按公开事件新切片回放（无新同步 signal）；
	# 重赛首帧只推进游标、不重播旧局事件。
	if _zheyu_presentation != null:
		if suppress_visual:
			_zheyu_presentation.sync_without_play(state)
		else:
			_zheyu_presentation.check(state)
	# 小雪（format 32）：emit 前预入队迷途/误打准星（主场景 check_xiaoxue_before_events，缺失安全跳过；
	# 重赛首帧抑制不调用）。
	if not suppress_visual:
		_check_xiaoxue_before_events(state)
	if not suppress_visual \
		and int(state.merge_seq) > merge_seq_before \
		and not state.merge_events.is_empty():
		_f.merge_visual_requested.emit(state.merge_events.duplicate(true))

	# 技能事件优先：技能也消耗行动并扣 HP，不能让攻击反推把它误判成普攻。
	var ability_played := false
	if not suppress_visual \
		and int(state.ability_seq) > ability_seq_before \
		and not state.ability_events.is_empty():
		ability_played = true
		_f.skill_visual_requested.emit(state.ability_events.duplicate(true))

	if not suppress_visual \
		and int(state.cloud_seq) > cloud_seq_before \
		and not state.cloud_events.is_empty():
		_f.cloud_visual_requested.emit(state.cloud_events.duplicate(true))

	if not suppress_visual \
		and int(state.huoyan_seq) > huoyan_seq_before \
		and not state.huoyan_events.is_empty():
		_f.huoyan_visual_requested.emit(state.huoyan_events.duplicate(true))

	if not suppress_visual \
		and int(state.transform_seq) > transform_seq_before \
		and not state.transform_events.is_empty():
		_f.transform_visual_requested.emit(state.transform_events.duplicate(true))

	if not suppress_visual \
		and int(state.shield_seq) > shield_seq_before \
		and not state.shield_events.is_empty():
		_f.shield_visual_requested.emit(state.shield_events.duplicate(true))

	# 定身术：只在 immobilize_seq 增长时按公开事件回放一次；重赛/新局的首次快照抑制。
	if not suppress_visual \
		and int(state.immobilize_seq) > immobilize_seq_before \
		and not state.immobilize_events.is_empty():
		_f.immobilize_visual_requested.emit(state.immobilize_events.duplicate(true))

	# 身外化身（format 28）：全量累积数组，只在 seq 增长时回放新切片 [before:after]，不重播历史。
	var shenwai_seq_after := FORMAT.shenwai_seq_of(state)
	if not suppress_visual and shenwai_seq_after > shenwai_seq_before:
		var raw_shenwai = snapshot.get("shenwai_events")
		var new_events := AttackInferScript.slice_new_events(
			raw_shenwai, shenwai_seq_before, shenwai_seq_after
		)
		if not new_events.is_empty():
			_f.shenwai_visual_requested.emit(new_events)

	# 法天象地（format 25）：只在 fatian_seq 增长时按公开事件回放一次（cast/revert/move，
	# 含护罩破裂标记 shield_broken；护罩破裂本体的表现由 shield_events 单独回放）；
	# 重赛/新局的首次快照抑制。客机不本地算 ×5 / 当前血折算、不改九宫占位，全部读快照。
	var fatian_seq_after := _snapshot_seq(state, "fatian_seq")
	if not suppress_visual \
		and fatian_seq_after > fatian_seq_before \
		and not state.fatian_events.is_empty():
		_f.fatian_visual_requested.emit(state.fatian_events.duplicate(true))

	# 先反推并播放攻击动画，再 _refresh()；否则死亡普通棋子的视图会先被移除、找不到命中位置。
	# format 27：按 attack_events 回放、命中格 = 事件 footprint 格。format 32：misdirect_attack
	# 新切片自带完整表现字段直接 emit（跳过 HP 差反推）；仅迷途重定向普攻走强制目标反推；
	# 其余维持旧攻击事件 + HP 差反推路径。旧快照缺字段 → 行为不变。
	var attack_seq_after := _snapshot_seq(snapshot, "attack_seq")
	var attack_events: Array = []
	if not suppress_visual and attack_seq_after > attack_seq_before:
		var raw_events = snapshot.get("attack_events")
		attack_events = raw_events if typeof(raw_events) == TYPE_ARRAY else []
	_attack_seq_seen = attack_seq_after if suppress_visual else maxi(_attack_seq_seen, attack_seq_after)

	var misdirect_seq_after := XFORMAT.misdirect_seq_of(state)
	var misdirect_events_new: Array = []
	if not suppress_visual and misdirect_seq_after > misdirect_seq_before:
		misdirect_events_new = AttackInferScript.slice_new_events(
			XFORMAT.misdirect_events_of(state), misdirect_seq_before, misdirect_seq_after
		)
	var redirect_attack := false
	var confusion_seq_after := _snapshot_seq(state, "confusion_seq")
	if not suppress_visual and confusion_seq_after > confusion_seq_before:
		redirect_attack = RedirectScript.has_attack_redirect(AttackInferScript.slice_new_events(
			XFORMAT.confusion_events_of(state), confusion_seq_before, confusion_seq_after
		))

	if not suppress_visual and not ability_played:
		if not misdirect_events_new.is_empty():
			for raw in misdirect_events_new:
				if typeof(raw) == TYPE_DICTIONARY \
					and str((raw as Dictionary).get("type", "")) == "misdirect_attack":
					_emit_misdirect_attack(raw)
		elif redirect_attack and not attack_events.is_empty() \
			and typeof(attack_events[0]) == TYPE_DICTIONARY:
			# 仅被迷途重定向的普攻（无 misdirect 事件）：强制目标反推（同阵营 / 射程外照常）。
			var redirect_event: Dictionary = attack_events[0]
			var forced := RedirectScript.infer_redirect_attack_visual(
				state, units_before, acted_before,
				str(redirect_event.get("attacker_id", "")),
				str(redirect_event.get("target_id", "")),
				RedirectScript.event_target_cell(redirect_event), _treasures()
			)
			if not forced.is_empty():
				_emit_attack_visual(forced, forced.get("target_cell", Vector2i(-1, -1)))
		else:
			var primary_cell := Vector2i(-1, -1)
			if not attack_events.is_empty() and typeof(attack_events[0]) == TYPE_DICTIONARY:
				primary_cell = RedirectScript.event_target_cell(attack_events[0])
			# 攻击多格单位（法天象地 3×3）：射程按玩家点的 footprint 格判定，反推用同一格。
			var inferred: Dictionary = _infer_attack_visual(
				state, units_before, acted_before, primary_cell
			)
			if not attack_events.is_empty():
				for raw in attack_events:
					if typeof(raw) != TYPE_DICTIONARY:
						continue
					var event: Dictionary = raw
					var per_event := inferred.duplicate()
					per_event["attacker"] = str(event.get("attacker_id", inferred.get("attacker", "")))
					per_event["target"] = str(event.get("target_id", inferred.get("target", "")))
					_emit_attack_visual(per_event, RedirectScript.event_target_cell(event))
			elif not inferred.is_empty():
				_emit_attack_visual(inferred, Vector2i(-1, -1))

	# format 24 荆棘（含金刚不坏减半）：按 seq 增长逐条分发公开事件，排在攻击表现之后。
	# 同一批次可含最多两条 thorns_events（原攻击荆棘 + 嵌套反击内荆棘），客机按 seq 增长
	# 循环逐条 emit；同 seq 不重播（风怒两击 = 两次命令 / 两次广播，各播一次，不漏播）。
	# 旧快照无 thorns_seq/thorns_events → 前后都为 0，直接跳过，缺省行为正确。
	var thorns_seq_after := _snapshot_seq(state, "thorns_seq")
	if not suppress_visual and thorns_seq_after > thorns_seq_before:
		var raw_thorns = state.get("thorns_events")
		var thorns_events: Array = raw_thorns if typeof(raw_thorns) == TYPE_ARRAY else []
		for event in thorns_events:
			if typeof(event) == TYPE_DICTIONARY:
				_f.thorns_visual_requested.emit((event as Dictionary).duplicate(true))
	_f._refresh()


## 卵神抛硬币（format 29）：客机快照应用后、分发任何表现事件前，先让主场景的战斗表现层
## 按公开 coinflip_seq/events 入队抛硬币（与房主 sync_all 内顺序一致：先抛币、后分身攻击）。
## 表现层/主场景不存在或已释放（主场景重建瞬间 / LAN 最小 flow / 单元测试替身）时安全跳过；
## 不新增 signal/命令/字段。
func _check_coinflip_before_events(state) -> void:
	var owner = _f.get_parent()
	if owner == null or not owner.has_method("_sync_all"):
		return
	var combat_visuals = owner.get("_combat_visuals")
	if combat_visuals == null or not is_instance_valid(combat_visuals) \
		or not combat_visuals.has_method("check_coinflip"):
		return
	combat_visuals.check_coinflip(state)


## 小雪（format 32）：客机快照应用后、分发任何表现事件前，让主场景按公开
## confusion_events（cast / redirect / expired）与 misdirect_events 新切片预入队表现
## （重定向/误打准星先于被重定向动作与攻击）；主场景缺失该方法时安全跳过。
func _check_xiaoxue_before_events(state) -> void:
	var owner = _f.get_parent()
	if owner == null or not owner.has_method("check_xiaoxue_before_events"):
		return
	owner.check_xiaoxue_before_events(state)


## 快照里的公开 seq；Object.get 对缺失属性返回 null，旧快照/未落地字段回落 0。
func _snapshot_seq(state, field: String) -> int:
	if state == null:
		return 0
	var raw = state.get(field)
	return int(raw) if raw != null else 0


## 一条攻击表现的分发：最后一层 target_cell 是玩家点的 footprint 格（Vector2i），
## 哨兵由表现层回退到单位中心格。伤害等字段由 HP 差反推得到，事件不改规则结果。
func _emit_attack_visual(inferred: Dictionary, target_cell: Vector2i) -> void:
	_f.last_client_attack_immune_units = \
		(inferred.get("shield_immune", []) as Array).duplicate()
	_f.attack_visual_requested.emit(
		str(inferred.get("attacker", "")),
		str(inferred.get("target", "")),
		int(inferred.get("damage", 0)),
		bool(inferred.get("ranged", false)),
		int(inferred.get("huoyan_bonus", 0)),
		str(inferred.get("attack_fx", "")),
		bool(inferred.get("true_damage", false)),
		target_cell
	)


## 误打误撞（format 32）：直接用公开事件字段构造攻击表现（跳过 HP 差反推 / 射程 / 阵营过滤）；
## immune（护罩免疫）→ 表现层罩内涟漪；不本地执行规则 / 不掷骰。
func _emit_misdirect_attack(event: Dictionary) -> void:
	var params: Dictionary = AttackInferScript.misdirect_visual_params(event)
	_f.last_client_attack_immune_units = []
	if bool(params.get("immune", false)):
		_f.last_client_attack_immune_units = [str(params.get("target", ""))]
	var target_cell: Vector2i = params.get("target_cell", Vector2i(-1, -1))
	_f.attack_visual_requested.emit(
		str(params.get("attacker", "")),
		str(params.get("target", "")),
		int(params.get("damage", 0)),
		bool(params.get("ranged", false)),
		int(params.get("huoyan_bonus", 0)),
		str(params.get("attack_fx", "")),
		bool(params.get("true_damage", false)),
		target_cell
	)


## 兼容既有测试/调用：旧攻击反推入口（实现见 online_turn_attack_infer.gd，等价抽取）。
func _infer_attack_visual(
	state, units_before: Dictionary, acted_before: Dictionary,
	target_cell := Vector2i(-1, -1)
) -> Dictionary:
	return AttackInferScript.infer_attack_visual(
		state, units_before, acted_before, target_cell, _treasures()
	)


func _before_unit(unit_id: String, info: Dictionary):
	return AttackInferScript.before_unit(unit_id, info)


func _inferred_attack_fx(
	attacker, attacker_id: String, units_before: Dictionary, treasures: Dictionary
) -> String:
	return AttackInferScript.inferred_attack_fx(attacker, attacker_id, units_before, treasures)


func _inferred_true_damage(
	attacker, attacker_id: String, units_before: Dictionary, treasures: Dictionary
) -> bool:
	return AttackInferScript.inferred_true_damage(attacker, attacker_id, units_before, treasures)


func _treasures() -> Dictionary:
	return _f.director.treasures if _f != null and _f.director != null else {}
