extends RefCounted

## 战斗表现事件：三合动画、攻击/技能命中表现、客机事件回放与攻击手势。
## 由 main.gd 持有；信号从 main 的导演/联机流程接到这里，只做表现。

const AttackRulesScript := preload("res://core/rules/attack_rules.gd")
const TreasureRulesScript := preload("res://core/rules/treasure_rules.gd")
const COMBAT_QUEUE_SCRIPT := preload("res://scripts/match/combat_presentation_queue.gd")
const STATUS_SEAL_VIEW := preload("res://scripts/art/status_seal_view.gd")
const SHENWAI_ART := preload("res://scripts/art/shenwai_art.gd")
const COIN_FLIP_PRESENTATION := preload("res://scripts/match/coin_flip_presentation.gd")
const COUNTERATTACK_PRESENTATION := preload("res://scripts/match/counterattack_presentation.gd")
const SUMMON_PRESENTATION := preload("res://scripts/match/summon_presentation.gd")
const TURN_START_PRESENTATION := preload("res://scripts/match/turn_start_presentation.gd")
const HEAL_PRESENTATION := preload("res://scripts/match/heal_presentation.gd")
const DIVINE_SHIELD_ECHO_PRESENTATION := preload("res://scripts/match/divine_shield_echo_presentation.gd")
const THREE_POINT_PRESENTATION := preload("res://scripts/match/three_point_presentation.gd")
const FREEZE_PRESENTATION := preload("res://scripts/match/freeze_presentation.gd")
const XIAOXUE_VISUALS := preload("res://scripts/match/xiaoxue_visual_controller.gd")
const COMBAT_HELPERS := preload("res://scripts/match/combat_visual_helpers.gd")
const MERGE_BUILDER := preload("res://scripts/match/merge_animation_builder.gd")
const WALL_HELPER := preload("res://scripts/ui/wall_skill_helper.gd")

## 嘲讽拦截提示：文案、目标旁显示、3 秒冷却。
const TAUNT_HINT_TEXT := "请 攻 击 带 有 嘲 讽 的 棋 子"
const TAUNT_HINT_COOLDOWN_MS := 3000
## 保护罩拦截提示：玩家试图选中被罩棋子 → 罩框亮一下 + 目标旁小字「无法被选中」；3 秒冷却。
const SHIELD_BLOCKED_TEXT := "无 法 被 选 中"
const SHIELD_HINT_COOLDOWN_MS := 3000
## 定身术：连续定同一目标被拒 → 目标旁小字提示（3 秒冷却，仿嘲讽拦截）。
const IMMOBILIZE_CONSECUTIVE_TEXT := "不 能 连 续 定 身 同 一 目 标"
const IMMOBILIZE_HINT_COOLDOWN_MS := 3000

var _m = null
var _last_taunt_hint_msec := -TAUNT_HINT_COOLDOWN_MS
var _last_shield_hint_msec := -SHIELD_HINT_COOLDOWN_MS
var _last_immobilize_hint_msec := -IMMOBILIZE_HINT_COOLDOWN_MS
## 上次施放签名：effect_id 每单位自增不唯一，用 caster|target|cell|effect_id 复合键去重。
var _last_immobilize_cast_key := ""
var _last_immobilize_end_unit := ""
var _last_immobilize_end_msec := -1000
## 救命毫毛：按公开 haomao_seq 增长只回放一次公开 haomao_events（无新命令/隐藏信息）。
var _last_haomao_seq := 0
var _last_haomao_key := ""
## 战斗表现队列：攻击/技能/火眼金睛串行播放，避免动画重叠与数值乱序。
var _queue = null
## 抛硬币（卵神被动）：只读公开 coinflip_seq/events，与攻击共用同一队列与全锁。
var _coin_flip_presentation = null
## 反击（通用关键词 counterattack）：只读公开 counterattack_seq/events，复用普攻动画与队列/全锁。
var _counterattack_presentation = null
## 贝宁「唤犀」召唤：只读公开 summon_seq/events，目标格小型召唤表现与队列/全锁。
var _summon_presentation = null
## 胖子「减肥」回合开始：只读公开 turn_start_seq/events，扣血 + 临时金币飘字入队（须早于 sync_gold）。
var _turn_start_presentation = null
## 奶茶妹「续杯」治疗：只读公开 heal_seq/events，绿色 +N 飘字 / 回血光环入队。
var _heal_presentation = null
## 峰哥「援盾」：只读公开 divine_shield_seq/events，轻金盾纹 + 「盾」印（不锁输入 / 不入队）。
var _divine_shield_echo_presentation = null
## 哲宇「三分出手」：只读公开 three_point_seq/events，篮球单弧飞行 / 入网 / 打铁弹框（入队全锁）。
var _three_point_presentation = null
## 通用冻结（Q13 B）：只读公开 freeze_seq/events + units[].frozen_turns，冰蓝霜框 + 小「冻」印。
var _freeze_presentation = null
## 小雪总控：误打准星 / 闪避 / 迷途（公开事件切片回放，与攻击共用同一队列与全锁）。
var _xiaoxue_visuals = null
## 本地/房主刚提交的攻击指定格（信号未带 target_cell 时兜底；提交失败立即清掉）。
var _pending_attack_cell := Vector2i(-1, -1)


## main 是 main.gd 实例；棋盘、备战席与各流程都借用它。
func setup(main) -> void:
	_m = main
	_queue = COMBAT_QUEUE_SCRIPT.new()
	_queue.setup(main)
	_queue.busy_changed.connect(_on_queue_busy_changed)
	_coin_flip_presentation = COIN_FLIP_PRESENTATION.new()
	_coin_flip_presentation.setup(main, Callable(self, "_enqueue"))
	_counterattack_presentation = COUNTERATTACK_PRESENTATION.new()
	_counterattack_presentation.setup(main, Callable(self, "_enqueue"))
	_summon_presentation = SUMMON_PRESENTATION.new()
	_summon_presentation.setup(main, Callable(self, "_enqueue"))
	_turn_start_presentation = TURN_START_PRESENTATION.new()
	_turn_start_presentation.setup(main, Callable(self, "_enqueue"))
	_heal_presentation = HEAL_PRESENTATION.new()
	_heal_presentation.setup(main, Callable(self, "_enqueue"))
	_divine_shield_echo_presentation = DIVINE_SHIELD_ECHO_PRESENTATION.new()
	_divine_shield_echo_presentation.setup(main)
	_three_point_presentation = THREE_POINT_PRESENTATION.new()
	_three_point_presentation.setup(main, Callable(self, "_enqueue"))
	_freeze_presentation = FREEZE_PRESENTATION.new()
	_freeze_presentation.setup(main, Callable(self, "_enqueue"))
	_xiaoxue_visuals = XIAOXUE_VISUALS.new()
	_xiaoxue_visuals.setup(main, Callable(self, "_enqueue"))


## 是否有战斗表现还在播（后续输入门控会用它）。
func is_busy() -> bool:
	return _queue != null and _queue.is_busy()


## 重赛/返回大厅：丢弃未播完的表现并清掉数值锁。
func reset() -> void:
	if is_instance_valid(_m._board):
		_m._board.clear_transform_reverts()
		_m._board.clear_immobilize_state()
	var shield_visuals = _m.get("_shield_visuals")
	if shield_visuals != null:
		shield_visuals.reset()
	var fatian_visuals = _m.get("_fatian_visuals")
	if fatian_visuals != null:
		fatian_visuals.reset()
	var shenwai_visuals = _m.get("_shenwai_visuals")
	if shenwai_visuals != null:
		shenwai_visuals.reset()
	# 安检墙：重赛/返回清空墙视图、销毁动画与已消费事件游标（静默，不播表现）。
	var wall_presentation = _m.get("_wall_presentation")
	if wall_presentation != null:
		wall_presentation.reset()
	if is_instance_valid(_m._board) and _m._board.has_method("set_fatian_active_id"):
		_m._board.set_fatian_active_id("")
	_last_shield_hint_msec = -SHIELD_HINT_COOLDOWN_MS
	_last_immobilize_hint_msec = -IMMOBILIZE_HINT_COOLDOWN_MS
	_last_immobilize_cast_key = ""
	_last_immobilize_end_unit = ""
	_last_immobilize_end_msec = -1000
	_last_haomao_seq = 0
	_last_haomao_key = ""
	if _coin_flip_presentation != null:
		_coin_flip_presentation.reset()
	if _counterattack_presentation != null:
		_counterattack_presentation.reset()
	if _summon_presentation != null:
		_summon_presentation.reset()
	if _turn_start_presentation != null:
		_turn_start_presentation.reset()
	if _heal_presentation != null:
		_heal_presentation.reset()
	if _divine_shield_echo_presentation != null:
		_divine_shield_echo_presentation.reset()
	if _three_point_presentation != null:
		_three_point_presentation.reset()
	if _freeze_presentation != null:
		_freeze_presentation.reset()
	if _xiaoxue_visuals != null:
		_xiaoxue_visuals.reset()
	if is_instance_valid(_m._board) and _m._board.has_method("clear_haomao_suppressed"):
		_m._board.clear_haomao_suppressed()
	if _queue != null:
		_queue.clear()
	if is_instance_valid(_m._board):
		_m._board.clear_attack_fx()
		_m._board.clear_unit_holds()
	if _m.has_method("_hide_ground_treasure_info"):
		_m._hide_ground_treasure_info(true)
	_m._last_attack_duration = 0.0


## 队列忙闲：忙时锁棋盘与结束回合，空闲时解锁、清掉数值锁并对账。
func _on_queue_busy_changed(busy: bool) -> void:
	if is_instance_valid(_m._board):
		_m._board.set_locked(busy)
	if busy:
		_lock_hud()
		return
	if is_instance_valid(_m._board):
		_m._board.clear_unit_holds()
	_m._sync_all()


func _lock_hud() -> void:
	var hud = _m._current_hud()
	if is_instance_valid(hud):
		hud.set_enabled(false)


## 金刚不坏亮字延迟计入 estimate（输入锁不会在数值落帧前提前解除）。
func _jingang_extra(target_id: String, damage: int, shield_immune: Array = []) -> float:
	if not is_instance_valid(_m._board) or not _m._board.has_method("jingang_hit_delayed"):
		return 0.0
	if not _m._board.jingang_hit_delayed(target_id, damage, shield_immune):
		return 0.0
	return _m._board.jingang_flash_delay()


## 入队一条表现，并同步「最后一段表现还剩多久」（结算层延迟用，宁多勿少）。
func _enqueue(kind: String, play: Callable, estimate: float) -> void:
	_queue.enqueue(kind, play, estimate)
	_m._last_attack_duration = _queue.remaining_estimate()


## 供法天象地等表现控制器公开入队（串行 + 输入锁由队列统一负责，设置/ESC 例外由流程保证）。
func enqueue_presentation(kind: String, play: Callable, estimate: float) -> void:
	_m._cancel_result_wait()
	_enqueue(kind, play, estimate)


func on_merge_events(events: Array) -> void:
	if events.is_empty():
		return
	_m._pending_merge_events.append_array(events.duplicate(true))
	if _m._merge_animation_scheduled:
		return
	_m._merge_animation_scheduled = true
	call_deferred("flush_merge_animations")


## 延迟到本帧末尾统一播放，一帧内多次三合只留最后一合（条目构建在 merge_animation_builder.gd）。
func flush_merge_animations() -> void:
	MERGE_BUILDER.flush(_m)


## 本地/热座/房主：攻击表现入队；HP/死亡等目标数值等命中帧再更新。
## true_damage / attack_fx 直接用 signal 带出的结算时结果，不再事后回查 state：
## 攻击者被荆棘打死移出 state 时，白字与砸击表现仍能正常播放。
func on_unit_attacked(
	attacker_id: String,
	target_id: String,
	damage: int,
	_target_hp: int,
	ranged: bool,
	huoyan_bonus := 0,
	true_damage := false,
	_damage_cut := 0,
	attack_fx := "",
	target_cell = Vector2i(-1, -1)
) -> void:
	_m._cancel_result_wait()
	# 卵神被动：若本次攻击的公开抛币事件已在状态中，先入队铜钱再入队命中数字。
	# 幂等（seq 去重）：sync_all 里的 check_coinflip 不会重复播放。
	_check_coinflip_state()
	# 哲宇三分：统一篮架（空心入网 / 打铁）；命中与打铁均抑制普通远程红弹，
	# 命中由入网帧统一复用 unit_attack_fx._impact 出红闪 / 伤害数字 / HP 解锁，一并解决 G7。
	var immune_units: Array = _current_immune_units()
	if _three_point_presentation != null:
		_three_point_presentation.set_pending_immune(immune_units)
	_check_three_point_state()
	if _three_point_presentation != null \
		and not _three_point_presentation.consume_shot(attacker_id, target_id).is_empty():
		_m._sync_all()
		return
	# 小雪：先消费迷途/误打事件（入队准星），并把动画目标纠正为公开事件里的实际目标。
	var redirected: Dictionary = _xiaoxue_consume_actions(attacker_id, ["attack"])
	if not redirected.is_empty():
		target_id = str(redirected.get("target_id", target_id))
		var rcell = redirected.get("target_cell", Vector2i(-1, -1))
		if typeof(rcell) == TYPE_VECTOR2I and rcell != Vector2i(-1, -1):
			target_cell = rcell
	var cell := _public_cell(target_cell)
	if cell == Vector2i(-1, -1):
		cell = _pending_attack_cell
	_pending_attack_cell = Vector2i(-1, -1)
	_enqueue_attack(
		attacker_id, target_id, damage, ranged, _target_hp, huoyan_bonus,
		true_damage, attack_fx, immune_units, cell
	)
	_m._sync_all()


## 本地/房主刚发出的普攻：从导演脚本层读取本次被保护罩免疫伤害的单位（只做表现）。
func _current_immune_units() -> Array:
	var director = null
	var local_flow = _m.get("_local_turn_flow")
	if is_instance_valid(local_flow) and local_flow.director != null:
		director = local_flow.director
	else:
		var online_flow = _m.get("_online_turn_flow")
		if is_instance_valid(online_flow) and online_flow.director != null:
			director = online_flow.director
	if director == null:
		return []
	var raw = director.get("last_attack_immune_units")
	var out: Array = (raw as Array).duplicate() if typeof(raw) == TYPE_ARRAY else []
	if typeof(raw) == TYPE_ARRAY:
		# 消费后清零：避免下一次非荆棘/失败攻击读到上一次的残留。
		director.set("last_attack_immune_units", [])
	return out


## 客机：快照确认后先播攻击动画，再同步 HP/死亡/可行动状态。
## true_damage 由客机快照攻击反推经本地信号带出（攻击者被荆棘打死移出 state 时仍有效）。
func on_client_attack_visual(
	attacker_id: String,
	target_id: String,
	damage: int,
	ranged: bool,
	huoyan_bonus := 0,
	attack_fx := "",
	true_damage := false,
	target_cell = Vector2i(-1, -1)
) -> void:
	_m._cancel_result_wait()
	# 客机快照确认后同样先播公开抛币事件，保证双方顺序一致。
	_check_coinflip_state()
	# 客机：三分公开事件先入队统一篮架；命中与打铁都跳过普通弹道（不本地掷命中）。
	var immune_units: Array = []
	var online_flow = _m.get("_online_turn_flow")
	if is_instance_valid(online_flow):
		var raw = online_flow.get("last_client_attack_immune_units")
		if typeof(raw) == TYPE_ARRAY:
			immune_units = (raw as Array).duplicate()
		online_flow.last_client_attack_immune_units = []
	if _three_point_presentation != null:
		_three_point_presentation.set_pending_immune(immune_units)
	_check_three_point_state()
	if _three_point_presentation != null \
		and not _three_point_presentation.consume_shot(attacker_id, target_id).is_empty():
		_m._sync_all()
		return
	# 客机：迷途/误打事件已由 online_turn_snapshot 的 check_xiaoxue_before_events 预入队；幂等兜底。
	_check_xiaoxue_state()
	var target_hp := -1
	if is_instance_valid(_m._board):
		var target_view = _m._board.unit_view(target_id)
		if target_view != null:
			var before_hp = target_view.get("hp")
			if typeof(before_hp) == TYPE_INT or typeof(before_hp) == TYPE_FLOAT:
				target_hp = maxi(0, int(before_hp) - damage)
	_enqueue_attack(
		attacker_id, target_id, damage, ranged, target_hp, huoyan_bonus,
		true_damage, attack_fx, immune_units, _public_cell(target_cell)
	)
	_m._sync_all()


## 攻击者当前生效宝器的普攻表现 id（无宝器 / 变身挂起返回空字符串）。
func _attacker_attack_fx_id(attacker_id: String) -> String:
	return COMBAT_HELPERS.attack_fx_id(_m, attacker_id)


## 入队一次攻击表现；目标先上数值锁，命中帧由 unit_attack_fx 解锁。
## shield_immune：命中帧要播保护罩淡金涟漪的单位（荆棘被罩免疫等）。
func _enqueue_attack(
	attacker_id: String,
	target_id: String,
	damage: int,
	ranged: bool,
	target_hp: int,
	huoyan_bonus: int,
	true_damage := false,
	attack_fx := "",
	shield_immune: Array = [],
	target_cell := Vector2i(-1, -1)
) -> void:
	var plan := _prepare_attack_play(
		attacker_id, target_id, damage, ranged, target_hp, huoyan_bonus,
		true_damage, attack_fx, shield_immune, target_cell
	)
	_enqueue("attack", plan["play"], float(plan["estimate"]))


## 反击攻击表现准备（复用普攻同一套 hold + 命中动画）：额外锁住反击者视图
## （反击者可能在本批伤害里已阵亡，视图须保留到表现播完；队列空闲 clear_unit_holds 统一释放）。
## 由 counterattack_presentation 在 sync_board_units 之前调用，再以 kind="counterattack" 入队。
func prepare_counterattack_attack(
	attacker_id: String,
	target_id: String,
	damage: int,
	ranged: bool,
	target_hp: int,
	target_cell := Vector2i(-1, -1)
) -> Dictionary:
	if attacker_id != "" and is_instance_valid(_m._board):
		_m._board.hold_unit(attacker_id)
	return _prepare_attack_play(
		attacker_id, target_id, damage, ranged, target_hp, 0, false, "", [], target_cell
	)


## 普攻命中表现准备：同步锁目标视图（致命英雄提前标记），返回 {play, estimate}；
## 入队 kind 由调用方决定（普攻 "attack" / 反击 "counterattack"），动画与 hold 完全同源。
func _prepare_attack_play(
	attacker_id: String,
	target_id: String,
	damage: int,
	ranged: bool,
	target_hp: int,
	huoyan_bonus: int,
	true_damage := false,
	attack_fx := "",
	shield_immune: Array = [],
	target_cell := Vector2i(-1, -1)
) -> Dictionary:
	var hold: bool = target_hp >= 0 and is_instance_valid(_m._board)
	if hold:
		_m._board.hold_unit(target_id)
		# 致命一击即使排在队列后面，也先锁住英雄视图，避免同步提前移除。
		if target_hp == 0:
			_m._board.mark_hero_dying(target_id)
	var immune := shield_immune.duplicate()
	var play := func() -> float:
		if not is_instance_valid(_m._board):
			return 0.0
		var duration: float = 0.0
		# 命中格只经 board 的 meta 传给 FX 层（不改 board.play_attack 签名），
		# 哨兵时不设，旧路径与假棋盘保持完全一致；board_combat_fx 读后立即清除。
		if target_cell != Vector2i(-1, -1):
			_m._board.set_meta("attack_target_cell", target_cell)
		# 兼容旧测试假棋盘：无免疫时保持原 8 参调用。
		if immune.is_empty():
			duration = _m._board.play_attack(
				attacker_id, target_id, damage, ranged, target_hp, huoyan_bonus,
				true_damage, attack_fx
			)
		else:
			duration = _m._board.play_attack(
				attacker_id, target_id, damage, ranged, target_hp, huoyan_bonus,
				true_damage, attack_fx, immune
			)
		if duration <= 0.0 and hold:
			_m._board.release_unit(target_id)
		return duration
	return {"play": play, "estimate": 1.0 + _jingang_extra(target_id, damage, immune)}


## 本地/房主：技能表现入队；HP/死亡等目标数值等命中帧再更新。
func on_unit_skill_used(
	caster_id: String,
	ability_id: String,
	target_id: String,
	damage: int,
	target_hp: int,
	target_cell: Vector2i,
	honorable := false,
	damage_bonus_after := 0,
	damage_bonus_delta := 0
) -> void:
	_m._cancel_result_wait()
	# 小雪 3★ 迷途：先入队重定向小准星，并把技能表现指向公开事件里的实际目标。
	var redirected: Dictionary = _xiaoxue_consume_actions(caster_id, ["ability"])
	if not redirected.is_empty():
		var rid := str(redirected.get("target_id", ""))
		if rid != "":
			target_id = rid
		var rcell = redirected.get("target_cell", Vector2i(-1, -1))
		if typeof(rcell) == TYPE_VECTOR2I and rcell != Vector2i(-1, -1):
			target_cell = rcell
	var visual_id := ability_visual_id(ability_id)
	var hold: bool = target_hp >= 0 and is_instance_valid(_m._board)
	if hold:
		_m._board.hold_unit(target_id)
	var play := func() -> float:
		if not is_instance_valid(_m._board):
			return 0.0
		var duration: float = _m._board.play_skill(
			caster_id, target_id, damage, target_cell,
			visual_id, honorable, damage_bonus_after, damage_bonus_delta, target_hp
		)
		if duration <= 0.0 and hold:
			_m._board.release_unit(target_id)
		return duration
	_enqueue("skill", play, 2.0 + _jingang_extra(target_id, damage))
	_m._sync_all()


## 火眼金睛：本地/房主释放后播放金光与显形表现，再同步状态。
func on_huoyan_used(
	caster_id: String, target_id: String, revealed: bool, _mark_turns: int
) -> void:
	_m._cancel_result_wait()
	var redirected: Dictionary = _xiaoxue_consume_actions(caster_id, ["enhancement"])
	if not redirected.is_empty():
		var rid := str(redirected.get("target_id", ""))
		if rid != "":
			target_id = rid
	var play := func() -> float:
		if not is_instance_valid(_m._board):
			return 0.0
		return _m._board.play_huoyan(caster_id, target_id, revealed)
	_enqueue("huoyan", play, 1.0)
	_m._sync_all()


## 七十二变：本地/房主释放后立即同步令牌外观、技能栏与介绍框（无专属表现动画）。
func on_transform_used(
	_caster_id: String, _target_id: String, _target_def_id: String, _remaining_turns: int
) -> void:
	_m._cancel_result_wait()
	_check_xiaoxue_state()
	_m._sync_all()


## 七十二变到期：先保留变身形态并排队播放「变回原身 → 显示 HP → 阵亡」动画。
## 无论变回后存活还是死亡都先播变回动画；纯表现，不新增规则。
func on_transform_ended(event: Dictionary) -> void:
	if not is_instance_valid(_m._board):
		return
	var unit_id := str(event.get("unit_id", ""))
	if unit_id == "":
		return
	_m._cancel_result_wait()
	_m._board.mark_transform_revert(event)
	var estimate: float = _m._board.transform_revert_duration(event)
	_enqueue("transform_revert", func() -> float:
		if not is_instance_valid(_m._board):
			return 0.0
		return _m._board.play_transform_revert(unit_id)
	, estimate)
	_m._sync_all()


## 救命毫毛：由公开 haomao_seq / haomao_events 驱动（房主/单机核心写入，客机随快照到达）。
## 只读公开状态、不判定致命伤害、不预测；每次状态同步调用，seq 未增长即返回。
func check_haomao(state) -> void:
	if state == null:
		return
	var raw_seq = state.get("haomao_seq")
	var seq := int(raw_seq) if raw_seq != null else 0
	if seq <= _last_haomao_seq:
		# 重赛/新局把 seq 归零：同步回退计数，下一局的事件才不会被吞。
		if seq < _last_haomao_seq:
			_last_haomao_seq = seq
		return
	_last_haomao_seq = seq
	var raw_events = state.get("haomao_events")
	var events: Array = raw_events if typeof(raw_events) == TYPE_ARRAY else []
	for event in events:
		if typeof(event) == TYPE_DICTIONARY:
			on_haomao_rescue(event, seq)


## 单条公开救回事件 → 入队播放救回动画；荆棘致死时自然排在该次攻击表现之后。
## 去重键含 seq + unit_id + from_cell + bench_index，连续不同事件不会被同一 key 吞掉。
func on_haomao_rescue(event: Dictionary, seq: int) -> void:
	var kind := str(event.get("type", ""))
	if kind != "" and kind != "haomao_rescue":
		return
	var unit_id := str(event.get("unit_id", ""))
	if unit_id == "":
		return
	var from_cell := _public_cell(event.get("from_cell"))
	if from_cell == Vector2i(-1, -1):
		return
	var bench_index := int(event.get("bench_index", -1))
	var full_hp := maxi(1, int(event.get("full_hp", 1)))
	var key := "%d|%s|%s|%d" % [seq, unit_id, str(from_cell), bench_index]
	if key == _last_haomao_key:
		return
	_last_haomao_key = key
	if not is_instance_valid(_m._board) or from_cell == Vector2i(-1, -1):
		return

	# 命中帧抑制 + 数值锁：等落席帧统一对账，不出现 HP=0 闪帧。
	if _m._board.has_method("mark_haomao_suppressed"):
		_m._board.mark_haomao_suppressed(unit_id)
	if _m._board.has_method("hold_unit"):
		_m._board.hold_unit(unit_id)
	var bench_center := _rescue_bench_center(bench_index)
	_m._cancel_result_wait()
	_enqueue("haomao", func() -> float:
		if not is_instance_valid(_m._board) or not _m._board.has_method("play_haomao_rescue"):
			return 0.0
		return _m._board.play_haomao_rescue(unit_id, from_cell, full_hp, bench_center)
	, 1.0)


## 公开事件的格子（from_cell / target_cell）：本地为 Vector2i，
## 快照往返后可能是 [col,row] 或 {col,row}；哨兵 (-1,-1) 表示未指定。
func _public_cell(raw) -> Vector2i:
	if typeof(raw) == TYPE_VECTOR2I:
		return raw
	if raw is Array and (raw as Array).size() >= 2:
		return Vector2i(int(raw[0]), int(raw[1]))
	if typeof(raw) == TYPE_DICTIONARY:
		return Vector2i(int(raw.get("col", -1)), int(raw.get("row", -1)))
	return Vector2i(-1, -1)


func _rescue_bench_center(bench_index: int) -> Vector2:
	var bench = _m.get("_bench")
	if is_instance_valid(bench) and bench.has_method("slot_global_center"):
		return bench.slot_global_center(bench_index)
	var xform: Transform2D = _m.get_global_transform()
	return xform * (_m.size * 0.5)


## 客机：快照里的公开七十二变事件 → 本地回放同一套变回表现。
func on_client_transform_events(events: Array) -> void:
	for event in events:
		if typeof(event) != TYPE_DICTIONARY:
			continue
		if str(event.get("type", "")) != "transform_ended":
			continue
		on_transform_ended(event)


## 客机：快照里的公开火眼金睛事件 → 本地播放同一套表现。
func on_client_huoyan_visual(events: Array) -> void:
	for event in events:
		if typeof(event) != TYPE_DICTIONARY:
			continue
		on_huoyan_used(
			str(event.get("caster_id", "")),
			str(event.get("target_id", "")),
			bool(event.get("revealed", false)),
			int(event.get("mark_turns", 0))
		)


## 荆棘事件（客机按公开 thorns_events[] 回放）：目标若被金刚不坏减半则亮「金」印。
## 只读公开事件字段，不本地判定伤害、不写 HP；与攻击/技能表现同一队列串行播放。
func on_client_thorns_visual(event: Dictionary) -> void:
	var target_id := str(event.get("target_id", ""))
	var damage := int(event.get("damage", 0))
	var halved := bool(event.get("jingang_halved", false))
	var blocked := bool(event.get("blocked", false))
	var hp_lost := int(event.get("hp_lost", 0))
	if target_id == "" or not halved or blocked or damage <= 0 or hp_lost <= 0:
		return
	if not is_instance_valid(_m._board) or not _m._board.has_method("play_jingang_flash"):
		return
	var view = _m._board.unit_view(target_id)
	if not is_instance_valid(view) or view.get("jingang") != true:
		return
	_enqueue("jingang_flash", func() -> float:
		if not is_instance_valid(_m._board):
			return 0.0
		_m._board.play_jingang_flash(target_id)
		return STATUS_SEAL_VIEW.FLASH_TOTAL
	, STATUS_SEAL_VIEW.FLASH_TOTAL)


## 定身术：本地/房主施放成功后，用核心返回的公开事件入队播放。
func on_immobilize_cast_events(events: Array) -> void:
	for event in events:
		if typeof(event) == TYPE_DICTIONARY:
			on_immobilize_cast(event)


## 定身术施放表现：结印 → 朱砂墨绳单弧飞行 → 命中缠绕；数据全来自公开事件。
func on_immobilize_cast(event: Dictionary) -> void:
	var kind := str(event.get("type", event.get("kind", "")))
	if kind != "" and kind != "immobilize_cast":
		return
	var effect_id := int(event.get("effect_id", -1))
	var caster_id := str(event.get("caster_id", ""))
	var target_id := str(event.get("target_id", ""))
	var target_cell = event.get("target_cell", Vector2i(-1, -1))
	if typeof(target_cell) != TYPE_VECTOR2I:
		target_cell = Vector2i(-1, -1)
	if caster_id == "" or target_id == "":
		return
	# 复合键：同一施放的重复投递才拦；不同目标 / 不同回合的施放各自播放。
	var cast_key := "%s|%s|%s|%d" % [caster_id, target_id, str(target_cell), effect_id]
	if effect_id >= 0 and cast_key == _last_immobilize_cast_key:
		return
	_last_immobilize_cast_key = cast_key
	_m._cancel_result_wait()
	_check_xiaoxue_state()
	var play := func() -> float:
		if not is_instance_valid(_m._board):
			return 0.0
		return _m._board.play_immobilize(caster_id, target_id, target_cell)
	_enqueue("immobilize", play, 1.3)
	_m._sync_all()


## 定身到期/移除：墨屑淡出，恢复原边框色；重赛静默清空不走这里。
func on_immobilize_end(event: Dictionary) -> void:
	var kind := str(event.get("type", event.get("kind", "")))
	if kind != "" and kind != "immobilize_expired" and kind != "immobilize_cleared":
		return
	var unit_id := str(event.get("unit_id", event.get("target_id", "")))
	if unit_id == "":
		return
	on_immobilize_state_ended(unit_id, event.get("cell", event.get("target_cell", Vector2i(-1, -1))))


func on_immobilize_state_ended(unit_id: String, cell = Vector2i(-1, -1)) -> void:
	if not is_instance_valid(_m._board):
		return
	var now := Time.get_ticks_msec()
	if unit_id == _last_immobilize_end_unit and now - _last_immobilize_end_msec < 500:
		return
	_last_immobilize_end_unit = unit_id
	_last_immobilize_end_msec = now
	var view = _m._board.unit_view(unit_id)
	if is_instance_valid(view) and view.get("immobilized") == true:
		return
	var target_cell: Vector2i = cell if typeof(cell) == TYPE_VECTOR2I else _m._board.unit_cell(unit_id)
	if target_cell == Vector2i(-1, -1):
		return
	_m._cancel_result_wait()
	var play := func() -> float:
		if not is_instance_valid(_m._board):
			return 0.0
		return _m._board.play_immobilize_end(unit_id, target_cell)
	_enqueue("immobilize_end", play, 0.4)


## 客机：公开 immobilize_events 到达（镜像快照已应用）→ 同一表现队列回放。
func on_client_visual(events: Array) -> void:
	if _m == null or events.is_empty():
		return
	if bool(_m.get("_rematch_in_progress")):
		return
	var flow = _m.get("_online_turn_flow")
	if is_instance_valid(flow) and bool(flow.get("_suppress_rematch_visual")):
		return
	for event in events:
		if typeof(event) != TYPE_DICTIONARY:
			continue
		var kind := str((event as Dictionary).get("type", (event as Dictionary).get("kind", "")))
		if kind == "immobilize_cast":
			on_immobilize_cast(event)
		elif kind == "immobilize_expired" or kind == "immobilize_cleared":
			on_immobilize_end(event)


## 连续定身同一目标：不提交命令、不扣金不耗行动，目标旁轻提示（3 秒冷却）。
func on_immobilize_blocked(target_id: String) -> void:
	var now := Time.get_ticks_msec()
	if now - _last_immobilize_hint_msec < IMMOBILIZE_HINT_COOLDOWN_MS:
		return
	if not is_instance_valid(_m._board):
		return
	var cell: Vector2i = _m._board.unit_cell(target_id)
	if cell == Vector2i(-1, -1):
		return
	_last_immobilize_hint_msec = now
	var center: Vector2 = _m._board.cell_global_center(cell)
	var local: Vector2 = _m.get_global_transform().affine_inverse() * center
	_m._show_toast_at(IMMOBILIZE_CONSECUTIVE_TEXT, local)


## 信号接线在 main_signal_wiring 完成流程构建后调用（本地/房主/客机共用）。
func bind_immobilize_signals() -> void:
	if is_instance_valid(_m._board):
		if not _m._board.immobilize_state_ended.is_connected(on_immobilize_state_ended):
			_m._board.immobilize_state_ended.connect(on_immobilize_state_ended)
	var flow = _m.get("_online_turn_flow")
	if is_instance_valid(flow) and flow.has_signal("immobilize_visual_requested"):
		if not flow.immobilize_visual_requested.is_connected(on_client_visual):
			flow.immobilize_visual_requested.connect(on_client_visual)


## 客机荆棘表现接线（format 24）：online_turn_snapshot 已按 seq 逐条 emit，
## 这里幂等连接； setups 阶段/换手/重赛重接都不重复连。
func bind_thorns_signals() -> void:
	if _m == null:
		return
	var flow = _m.get("_online_turn_flow")
	if is_instance_valid(flow) and flow.has_signal("thorns_visual_requested"):
		if not flow.thorns_visual_requested.is_connected(on_client_thorns_events):
			flow.thorns_visual_requested.connect(on_client_thorns_events)


## 与 coder-ui 的约定入口：每条公开 thorns_event 逐条调用表现层
## on_client_thorns_visual(event: Dictionary)。风怒两次荆棘同批两条事件 → 本入口被调两次，
## 不按 unit_id 去重、不漏播；减半数值直接读公开 event.damage，客机不重算。
func on_client_thorns_events(event: Dictionary) -> void:
	if _m == null or event.is_empty():
		return
	if bool(_m.get("_rematch_in_progress")):
		return
	var target = null
	var jingang_visuals = _m.get("_jingang_visuals")
	if jingang_visuals != null and jingang_visuals.has_method("on_client_thorns_visual"):
		target = jingang_visuals
	else:
		var thorns_visuals = _m.get("_thorns_visuals")
		if thorns_visuals != null and thorns_visuals.has_method("on_client_thorns_visual"):
			target = thorns_visuals
		elif has_method("on_client_thorns_visual"):
			# coder-ui 把 helper 合并进本类时的回退分支。
			target = self
	if target != null:
		target.on_client_thorns_visual(event.duplicate(true))


## 技能 JSON 的 visual.skill → 表现 id；缺省沿用墨锋的水墨残影。
func ability_visual_id(ability_id: String) -> String:
	var config = _m.get_node_or_null("/root/ConfigDB")
	if config == null:
		return "ink_slash"
	var ability: Dictionary = config.get_ability(ability_id)
	var visual = ability.get("visual", {})
	if typeof(visual) == TYPE_DICTIONARY:
		var skill := str(visual.get("skill", ""))
		if skill != "":
			return skill
	return "ink_slash"


## 客机：快照里的公开技能事件 → 本地播放同一套表现。
func on_client_skill_visual(events: Array) -> void:
	for event in events:
		if typeof(event) != TYPE_DICTIONARY:
			continue
		on_unit_skill_used(
			str(event.get("caster_id", "")),
			str(event.get("ability_id", "")),
			str(event.get("target_id", "")),
			int(event.get("damage", 0)),
			int(event.get("target_hp", 0)),
			event.get("target_cell", Vector2i.ZERO),
			bool(event.get("honorable", false)),
			int(event.get("damage_bonus_after", 0)),
			int(event.get("damage_bonus_delta", 0))
		)


## 小雪：误打/迷途事件切片（先于动作表现入队；net 在 apply 后 emit 前调用；幂等）。
func check_xiaoxue_events(state) -> void:
	if _xiaoxue_visuals != null:
		_xiaoxue_visuals.check_events(state)


## 小雪：sync_all 兜底（事件切片 + dodge + 迷途「迷」印状态；房主/本地/客机同一路径）。
func check_xiaoxue(state) -> void:
	if _xiaoxue_visuals != null:
		_xiaoxue_visuals.sync(state)


func _check_xiaoxue_state() -> void:
	if _xiaoxue_visuals != null:
		_xiaoxue_visuals.check_current_events()


func _xiaoxue_consume_actions(actor_id: String, actions: Array) -> Dictionary:
	if _xiaoxue_visuals == null:
		return {}
	return _xiaoxue_visuals.consume_actions(actor_id, actions)


## 卵神抛硬币：公开 coinflip_seq/events 由状态同步驱动（本地/房主/客机同一路径）。
## 只读公开事件、不本地掷骰；与攻击共用队列，保证「先硬币后命中数字」的顺序。
func check_coinflip(state) -> void:
	if _coin_flip_presentation != null:
		_coin_flip_presentation.check(state)


## 从 main 读当前状态（单测假 host 可能没有该入口，安全跳过）。
func _check_coinflip_state() -> void:
	if _m == null or not _m.has_method("_current_match_state"):
		return
	check_coinflip(_m._current_match_state())


## 反击：公开 counterattack_seq/events 由状态同步驱动（本地/房主/客机同一路径，无新 signal）。
## 只读公开事件、不本地判定反击；与攻击共用队列，先播原攻击再播反击。
## G1 已知表现顺序限制：嵌套反击触发的卵神抛硬币动画（check_coinflip 先于本入口调用）排在
## 原攻击/反击之前（待确认机制 §24 待用户拍板；房主客机同序，无不同步）。
func check_counterattack(state) -> void:
	if _counterattack_presentation != null:
		_counterattack_presentation.check(state)


## 贝宁「唤犀」：公开 summon_seq/events 由状态同步驱动（本地/房主/客机同一路径，无新 signal）。
## 只读公开事件、不本地执行规则；与攻击/技能共用队列，排在反击之后、小雪之前入队。
func check_summon(state) -> void:
	if _summon_presentation != null:
		_summon_presentation.check(state)


## 胖子「减肥」：公开 turn_start_seq/events 由状态同步驱动（sync_all 在 sync_gold 之前调用）。
## 只读公开事件；扣血飘字 + 临时金币飘字入队（died 仍播金币），无新命令 / signal / 隐藏信息。
func check_turn_start(state) -> void:
	if _turn_start_presentation != null:
		_turn_start_presentation.check(state)


## 奶茶妹「续杯」：公开 heal_seq/events 由状态同步驱动（sync_all 在 sync_board_units 之前调用）。
## 只读公开事件；healed>0 播淡绿光环 + 绿色 +N，满血仅短促轻光环；无新命令 / signal / 隐藏信息。
func check_heal(state) -> void:
	if _heal_presentation != null:
		_heal_presentation.check(state)


## 峰哥「援盾」：公开 divine_shield_seq/events 驱动轻金盾纹（不入队 / 不锁输入，无新信号）。
func check_divine_shield_echo(state) -> void:
	if _divine_shield_echo_presentation != null:
		_divine_shield_echo_presentation.check(state)


## 哲宇「三分出手」：公开 three_point_seq/events 驱动篮球飞行 / 入网 / 打铁（本地/房主/客机同一路径）。
## 唯一权威表现路径；online_turn_snapshot 的 zheyu_presentation 检测到本入口即让位，不双播。
func check_three_point(state) -> void:
	if _three_point_presentation != null:
		_three_point_presentation.check(state)


func _check_three_point_state() -> void:
	if _m == null or not _m.has_method("_current_match_state"):
		return
	check_three_point(_m._current_match_state())


## 通用冻结（Q13 B）：公开 freeze_seq/events + units[].frozen_turns 驱动冰蓝霜框 / 小「冻」印。
func check_freeze(state) -> void:
	if _freeze_presentation != null:
		_freeze_presentation.check(state)


## 攻击手势：200ms 长按、箭头瞄准、松手提交都走这里。
func setup_attack_gesture() -> void:
	# 定身术：接线放在流程构建后（setup 阶段棋盘尚未 build）；放在早退前以支持换手/重赛重接。
	bind_immobilize_signals()
	# 荆棘（含金刚不坏减半）：同上，客机按公开 thorns_events 回放入队。
	bind_thorns_signals()
	if is_instance_valid(_m._attack_gesture):
		return
	var state = _m._current_match_state()
	if state == null or not is_instance_valid(_m._board) \
		or not is_instance_valid(_m._attack_arrow):
		return
	var config = _m.get_node_or_null("/root/ConfigDB")
	var treasures: Dictionary = config.treasures if config != null else {}
	_m._attack_gesture = _m.ATTACK_GESTURE_SCRIPT.new()
	_m._attack_gesture.name = "AttackGesture"
	_m.add_child(_m._attack_gesture)
	_m._attack_gesture.setup(
		_m._board,
		state,
		_m._attack_arrow,
		Callable(self, "can_attack_now"),
		Callable(_m, "_clear_board_selection"),
		treasures
	)
	_m._attack_gesture.attack_requested.connect(on_attack_requested)
	_m._attack_gesture.attack_blocked_by_taunt.connect(on_attack_blocked_by_taunt)
	_m._attack_gesture.attack_blocked_by_shield.connect(on_attack_blocked_by_shield)
	_m._attack_gesture.wall_attack_requested.connect(on_wall_attack_requested)


func can_attack_now() -> bool:
	if _m._settings.is_open():
		return false
	if _m._skill_targeting_active():
		return false
	return _m._can_place_now()


func on_attack_requested(attacker_id: String, target_id: String, target_cell: Vector2i) -> void:
	if not can_attack_now():
		return
	commit_unit_attack(attacker_id, target_id, target_cell)


## 玩家试图绕过嘲讽：闪一下射程内的嘲讽棋子，并在目标旁提示；3 秒冷却。
func on_attack_blocked_by_taunt(attacker_id: String, target_id: String) -> void:
	var now := Time.get_ticks_msec()
	if now - _last_taunt_hint_msec < TAUNT_HINT_COOLDOWN_MS:
		return
	var state = _m._current_match_state()
	if state == null or not is_instance_valid(_m._board):
		return
	var attacker = state.find_unit(attacker_id)
	var target = state.find_unit(target_id)
	if attacker == null or target == null:
		return
	_last_taunt_hint_msec = now
	var config = _m.get_node_or_null("/root/ConfigDB")
	var treasures: Dictionary = config.treasures if config != null else {}
	var taunt_cells: Array = []
	for cell in AttackRulesScript.taunt_targets(state, attacker, treasures):
		taunt_cells.append(cell)
	if not taunt_cells.is_empty():
		_m._board.flash_taunt_cells(taunt_cells)
	var center: Vector2 = _m._board.cell_global_center(target.pos)
	var local: Vector2 = _m.get_global_transform().affine_inverse() * center
	_m._show_toast_at(TAUNT_HINT_TEXT, local)


## 攻击松手落在被保护罩包裹的单位上：不提交攻击；罩框亮一下 + 目标旁小字（3 秒冷却）。
func on_attack_blocked_by_shield(_attacker_id: String, target_id: String) -> void:
	on_target_blocked_by_shield(target_id)


## 技能松手落在被保护罩包裹的单位上（敌我技能同一反馈）：不提交技能/不扣金。
func on_target_blocked_by_shield(target_id: String) -> void:
	var now := Time.get_ticks_msec()
	if now - _last_shield_hint_msec < SHIELD_HINT_COOLDOWN_MS:
		return
	var state = _m._current_match_state()
	if state == null or not is_instance_valid(_m._board):
		return
	var target = state.find_unit(target_id)
	var cell: Vector2i = target.pos if target != null else _m._board.unit_cell(target_id)
	if cell == Vector2i(-1, -1):
		return
	_last_shield_hint_msec = now
	var shield_visuals = _m.get("_shield_visuals")
	if shield_visuals != null:
		shield_visuals.flash_blocked(target_id)
	var center: Vector2 = _m._board.cell_global_center(cell)
	var local: Vector2 = _m.get_global_transform().affine_inverse() * center
	_m._show_toast_at(SHIELD_BLOCKED_TEXT, local)


func commit_unit_attack(
	attacker_id: String, target_id: String, target_cell := Vector2i(-1, -1)
) -> bool:
	# 身外化身分身不可由玩家操控攻击（自动攻击由核心在回合结束执行）。
	var state = null
	if _m != null and _m.has_method("_current_match_state"):
		state = _m._current_match_state()
	var attacker = null
	if typeof(state) == TYPE_OBJECT and state.has_method("find_unit"):
		attacker = state.find_unit(attacker_id)
	if attacker != null and SHENWAI_ART.is_clone(attacker):
		return false
	# 本地/房主：unit_attacked 信号若尚未带 target_cell，由这里缓存兜底命中落点。
	_pending_attack_cell = target_cell
	if _m._online:
		if not is_instance_valid(_m._online_turn_flow):
			_pending_attack_cell = Vector2i(-1, -1)
			return false
		var sent: bool = _m._online_turn_flow.request_attack_unit(
			attacker_id, target_id, target_cell
		)
		if not sent:
			_pending_attack_cell = Vector2i(-1, -1)
		return sent
	if not is_instance_valid(_m._local_turn_flow):
		_pending_attack_cell = Vector2i(-1, -1)
		return false
	var result: Dictionary = _m._local_turn_flow.attack_unit(attacker_id, target_id, target_cell)
	if not bool(result.get("ok", false)):
		_pending_attack_cell = Vector2i(-1, -1)
		_m._show_toast(COMBAT_HELPERS.attack_error_text(str(result.get("error_code", ""))))
		_m._sync_all()
		return false
	return true


## 攻击手势松手在合法敌方安检墙格：按本地 / 联机命令提交（不本地执行规则/不重复播表现）。
func on_wall_attack_requested(
	attacker_id: String, wall_id: String, target_cell: Vector2i
) -> void:
	if not can_attack_now():
		return
	commit_wall_attack(attacker_id, wall_id, target_cell)


## 普通攻击安检墙：本地走 LocalTurnFlow.attack_wall，联机走 OnlineTurnFlow.request_attack_wall；
## 失败 toast「无法攻击该安检墙」并恢复同步；成功后只靠 sync_all 的公开 wall_events 切片播放表现。
func commit_wall_attack(
	attacker_id: String, wall_id: String, target_cell := Vector2i(-1, -1)
) -> bool:
	var state = null
	if _m != null and _m.has_method("_current_match_state"):
		state = _m._current_match_state()
	var attacker = null
	if typeof(state) == TYPE_OBJECT and state.has_method("find_unit"):
		attacker = state.find_unit(attacker_id)
	if attacker != null and SHENWAI_ART.is_clone(attacker):
		return false
	if _m._online:
		if not is_instance_valid(_m._online_turn_flow):
			return false
		var sent: bool = _m._online_turn_flow.request_attack_wall(
			attacker_id, wall_id, target_cell
		)
		if not sent:
			_m._show_toast(WALL_HELPER.wall_attack_error_text(""))
		_m._sync_all()
		return sent
	if not is_instance_valid(_m._local_turn_flow):
		return false
	var result: Dictionary = _m._local_turn_flow.attack_wall(
		attacker_id, wall_id, target_cell
	)
	if not bool(result.get("ok", false)):
		_m._show_toast(
			WALL_HELPER.wall_attack_error_text(str(result.get("error_code", "")))
		)
		_m._sync_all()
		return false
	_m._sync_all()
	return true


func cancel_attack() -> void:
	if is_instance_valid(_m._attack_gesture):
		_m._attack_gesture.cancel()
