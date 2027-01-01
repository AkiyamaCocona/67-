class_name MatchFlow
extends RefCounted

## Demo/原型实现（M1-12），不作为正式代码基线；正式实现另行指派。
## 回合流程：TURN_START → TURN_ACTIONS → TURN_END → 换方/轮次。
## 纯逻辑，不依赖场景树。
##
## 规则见 docs/02 §5.4：
## - 固定先手方每轮先开始；
## - 双方都完成一回合后 round += 1；
## - 到 max_rounds 后直接平局；
## - 英雄死亡立即结束；
## - T1 状态 tick / T2 亡语顺序未确认，这里只留接口。

const ShopRulesScript := preload("res://core/rules/shop_rules.gd")
const PassiveRulesScript := preload("res://core/rules/passive_rules.gd")
const StealthRulesScript := preload("res://core/rules/stealth_rules.gd")
const DurationRulesScript := preload("res://core/rules/duration_rules.gd")
const TreasureRulesScript := preload("res://core/rules/treasure_rules.gd")
const ProtectionShieldRulesScript := preload("res://core/rules/protection_shield_rules.gd")
const ImmobilizeRulesScript := preload("res://core/rules/immobilize_rules.gd")
const HaomaoRulesScript := preload("res://core/rules/haomao_rules.gd")
const ShenwaiRulesScript := preload("res://core/rules/shenwai_rules.gd")
const CoinFlipRulesScript := preload("res://core/rules/coin_flip_rules.gd")
const CombatResolutionScript := preload("res://core/rules/combat_resolution.gd")
const MisTargetRulesScript := preload("res://core/rules/mis_target_rules.gd")
const TargetConfusionRulesScript := preload("res://core/rules/target_confusion_rules.gd")
const DodgeRulesScript := preload("res://core/rules/dodge_rules.gd")
const GoldCapBonusRulesScript := preload("res://core/rules/gold_cap_bonus_rules.gd")
const HpAuraRulesScript := preload("res://core/rules/hp_aura_rules.gd")
const TurnStartRulesScript := preload("res://core/rules/turn_start_rules.gd")
const DivineShieldEchoRulesScript := preload("res://core/rules/divine_shield_echo_rules.gd")
const ThreePointRulesScript := preload("res://core/rules/three_point_rules.gd")
const FreezeRulesScript := preload("res://core/rules/freeze_rules.gd")

const PHASE_TURN_START := "TURN_START"
const PHASE_TURN_ACTIONS := "TURN_ACTIONS"
const PHASE_TURN_END := "TURN_END"
const PHASE_ROUND_END := "ROUND_END"
const PHASE_MATCH_END := "MATCH_END"

const SIDE_PLAYER := "player"
const SIDE_ENEMY := "enemy"
const SIDES := [SIDE_PLAYER, SIDE_ENEMY]


static func start_match(
	state, economy: Dictionary = {}, abilities: Dictionary = {}, rng = null
) -> void:
	state.first_side = state.active_side
	state.round = 1
	state.winner = ""
	state.turns_completed_this_round.clear()
	state.phase = PHASE_TURN_START
	# 防御性清理：复用同一 state 调 start_match 时不留待放置三合（head + 队列）。
	state.pending_merge = {}
	state.pending_merge_queue = []
	# 重赛 / 开局：清空分身与公开事件（施法者身份随对局重置）。
	ShenwaiRulesScript.clear_all(state, "rematch")
	state.shenwai_events = []
	state.shenwai_seq = 0
	# 召唤公开事件（贝宁「唤犀」）：开局 / 重赛清空（与 setup 同口径）。
	state.summon_events = []
	state.summon_seq = 0
	# 卵神抛硬币公开事件与独立 RNG：开局 / 重赛统一清空（属性 + meta），
	# 下一局从对局种子重新派生，旧事件不残留。
	CoinFlipRulesScript.clear_events(state)
	CoinFlipRulesScript.reset_rng(state)
	# 反击公开事件（decisions/0045）：开局 / 重赛清空累积数组与 seq（属性 + meta 同步清 [] / 0）。
	CombatResolutionScript.clear_counterattack_events(state)
	# 小雪：误打误撞 / 雪中迷途 / 闪避公开事件与独立 RNG；开局 / 重赛统一清空并从种子重新派生。
	MisTargetRulesScript.clear_events(state)
	MisTargetRulesScript.reset_rng(state)
	TargetConfusionRulesScript.clear_events(state)
	DodgeRulesScript.clear_events(state)
	DodgeRulesScript.reset_rng(state)
	# 安检墙（decisions/0046）：开局 / 重赛清空全部墙、事件、seq 与 serial。
	if state.board != null:
		state.board.clear_walls()
	state.wall_events = []
	state.wall_seq = 0
	state.next_wall_serial = 1
	state.shenwai_clone_seq = 0
	state.shenwai_cast_turn = {}
	# 回合开始被动 / 主动治疗公开事件累积：开局 / 重赛清空。
	state.turn_start_events = []
	state.turn_start_seq = 0
	state.heal_events = []
	state.heal_seq = 0
	DivineShieldEchoRulesScript.clear_events(state)
	# 三分球公开事件与独立 RNG、冻结公开事件：开局 / 重赛清空，从种子重新派生。
	ThreePointRulesScript.clear_events(state)
	ThreePointRulesScript.reset_rng(state)
	FreezeRulesScript.clear_events(state)

	for side in SIDES:
		var player = state.get_player(side)
		if player != null:
			player.temp_turn_gold = 0
			player.own_turn_index = 0
			player.gold_cap_bonus = 0
			player.protection_shield_casts_this_turn = 0
			player.last_immobilized_unit_id = ""
			player.last_immobilized_turn_index = 0

	# 开局 / 重赛首回合：start_match 未传 treasures（标准开局无预置普通棋子）；
	# 若预置低血胖子在本回合开始自伤致死，不会触发宝器亡语掉落（已知边界，不在此补）。
	begin_turn(state, economy, abilities, rng)


static func begin_turn(
	state, economy: Dictionary = {}, abilities: Dictionary = {}, rng = null,
	treasures: Dictionary = {}
) -> void:
	state.phase = PHASE_TURN_ACTIONS
	# 持续效果（隐身 / 标记 / 七十二变）不再在 begin_turn 倒计；
	# 统一由 end_turn 的 DurationRules.tick_turn_end 按拥有者相对规则结算。
	var player = state.get_player(state.active_side)
	if player == null:
		return

	# 每方每回合护罩施放次数在己方回合开始重置（防护罩提前结束也不返还本回合次数）。
	player.protection_shield_casts_this_turn = 0
	for unit in state.units_by_entry(state.active_side):
		unit.begin_turn()

	# 身外化身：己方回合开始按 entry_seq 升序自动前进（不消耗行动、不置 moved）。
	# 三方向随机由房主 effect_rng 决定，与 apply / auto_attack 同源同种子、客机不参与。
	ShenwaiRulesScript.record_events(
		state, ShenwaiRulesScript.auto_move(state, str(state.active_side), abilities, rng)
	)

	if not economy.is_empty():
		player.own_turn_index += 1
		EconomyRules.apply_turn_start(player, economy, player.own_turn_index)

	# 己方回合开始被动（胖子「减肥」等）：金币重置之后结算；即使 economy 为空也照常执行。
	# 自伤致死单位在本步后走死亡检查（普通棋子永久移除）；不在此处调 check_match_end。
	var turn_start_events: Array = TurnStartRulesScript.resolve_turn_start(
		state, str(state.active_side), abilities
	)
	if not turn_start_events.is_empty():
		TurnStartRulesScript.record_events(state, turn_start_events)
		var any_died := false
		for event in turn_start_events:
			if typeof(event) == TYPE_DICTIONARY and bool(event.get("died", false)):
				any_died = true
				break
		if any_died:
			# 当前仅普通棋子（胖子）可持有回合开始自伤被动，故只走 resolve_deaths，
			# 不调 check_match_end / check_hero_winner；若未来允许英雄类回合开始自伤被动，
			# 需在此补英雄胜负检查。
			resolve_deaths(state, abilities, treasures, rng)


static func can_end_turn(state, side: String) -> bool:
	return state.winner == "" \
		and state.phase == PHASE_TURN_ACTIONS \
		and side == state.active_side \
		and not state.is_pending_chest()


## 结束当前方回合，返回简单结果字典。
## abilities/rng 供回合结束被动（如硕根「内卷」）使用；abilities 为技能定义表，
## rng 由房主注入（BattleRNG），保证联机确定性。
## events 先只放流程事件；状态/亡语触发等 T1/T2 确认后再补。
static func end_turn(
	state,
	side: String,
	economy: Dictionary = {},
	shop_pool: Dictionary = {},
	abilities: Dictionary = {},
	rng = null,
	treasures: Dictionary = {}
) -> Dictionary:
	if state.winner != "" or state.phase == PHASE_MATCH_END:
		return _fail("ERR_MATCH_OVER")
	if state.phase != PHASE_TURN_ACTIONS:
		return _fail("ERR_PHASE")
	if side != state.active_side:
		return _fail("ERR_NOT_YOUR_TURN")
	if state.is_pending_chest():
		return _fail("ERR_PENDING_CHEST")

	# 回合结束先清掉结束方本回合临时金币（胖子「减肥」；不参与上限 / 不结转）。
	TurnStartRulesScript.clear_temp_gold(state.get_player(side))
	# 3★「炎之三分」buff 不跨回合：本回合结束未出手即失效。
	ThreePointRulesScript.clear_turn_buffs(state, side)

	# 回合结束：该方当前商店星级的升级价 -1（最低 0），升星后重新按原价。
	ShopRulesScript.apply_turn_end(state.get_player(side), shop_pool)

	# 回合结束被动（硕根「内卷」等）：在英雄胜负检查之前结算。
	var passive_events: Array = PassiveRulesScript.resolve_turn_end(
		state, side, abilities, rng
	)
	# 肾王被动「补肾」：回合结束被动之后、身外化身与持续效果倒计之前，
	# 对棋盘存活己方单位按当前星级判定并永久累加所属方金币上限（无随机）。
	var gold_cap_events: Array = GoldCapBonusRulesScript.resolve_turn_end(
		state, side, abilities
	)
	# 犀玉被动「玉润」：肾王被动之后、身外化身与持续效果倒计之前，
	# 对周围友方普通棋子永久 +N 生命上限与当前生命（不是治疗、无随机）。
	var hp_aura_events: Array = HpAuraRulesScript.resolve_turn_end(
		state, side, abilities
	)
	# 身外化身：回合结束被动之后、持续效果倒计之前，分身按 entry_seq 升序自动攻击。
	# 房主 effect_rng 掷目标；不写 attack_events[]，只写顶层 shenwai_events[]。
	ShenwaiRulesScript.record_events(
		state, ShenwaiRulesScript.auto_attack(state, side, rng, abilities)
	)
	# 持续效果统一倒计（拥有者相对，只扣拥有者对手方的效果）：
	# 位于回合结束被动之后、死亡检查之前。
	var duration_events: Array = DurationRulesScript.tick_turn_end(state, side)
	# 通用冻结（Q13 B）：在拥有者自己的回合结束 -1（不走 DurationRules 的对手回合倒计）。
	var freeze_events: Array = FreezeRulesScript.tick_turn_end(state, side)
	var transform_events_this_turn: Array = []
	var shield_events_this_turn: Array = []
	var immobilize_events_this_turn: Array = []
	var confusion_events_this_turn: Array = []

	state.phase = PHASE_TURN_END
	var events: Array[Dictionary] = [{"type": "turn_end", "side": side, "round": state.round}]
	for event in passive_events:
		events.append(event)
	for event in gold_cap_events:
		events.append(event)
	for event in hp_aura_events:
		events.append(event)
	for event in duration_events:
		events.append(event)
		var duration_type := str(event.get("type", ""))
		if duration_type == "transform_ended":
			transform_events_this_turn.append(event)
		elif duration_type == "shield_ended":
			shield_events_this_turn.append(event)
		elif duration_type == "immobilize_expired" or duration_type == "immobilize_cleared":
			# 定身到期 / 失效事件公开，供联机快照与表现层回放。
			immobilize_events_this_turn.append(event)
		elif duration_type == "confusion_expired":
			# 雪中迷途到期事件追加进 public confusion_events（全量累积）。
			confusion_events_this_turn.append(event)
	if not transform_events_this_turn.is_empty():
		state.transform_events = transform_events_this_turn.duplicate(true)
		state.transform_seq = int(state.transform_seq) + 1
	if not shield_events_this_turn.is_empty():
		ProtectionShieldRulesScript.record_events(state, shield_events_this_turn)
	if not immobilize_events_this_turn.is_empty():
		ImmobilizeRulesScript.record_events(state, immobilize_events_this_turn)
	if not confusion_events_this_turn.is_empty():
		TargetConfusionRulesScript.record_events(state, confusion_events_this_turn)
	for event in freeze_events:
		events.append(event)

	# T1 未确认：状态 tick 留空接口。
	check_match_end(state, abilities, treasures, rng)
	if state.winner != "":
		events.append({"type": "match_end", "winner": state.winner})
		return _ok(state, events)

	state.turns_completed_this_round[side] = true
	var both_done: bool = state.turns_completed_this_round.has(SIDE_PLAYER) \
		and state.turns_completed_this_round.has(SIDE_ENEMY)

	if both_done:
		state.phase = PHASE_ROUND_END
		events.append({"type": "round_end", "round": state.round})
		if state.round >= state.max_rounds:
			state.winner = "draw"
			state.phase = PHASE_MATCH_END
			events.append({"type": "match_end", "winner": "draw"})
			return _ok(state, events)

		state.round += 1
		state.turns_completed_this_round.clear()
		state.active_side = state.first_side
	else:
		state.active_side = other_side(state.active_side)

	# rng 由房主入口（MatchDirector.end_turn 传 effect_rng）透传，保证自动移动随机在实机生效。
	begin_turn(state, economy, abilities, rng, treasures)
	events.append({"type": "turn_start", "side": state.active_side, "round": state.round})
	return _ok(state, events)


## 处理死亡：普通棋子永久移除；英雄标记 hero_dead。
## 宝器亡语（定海神针等）：在阵亡格留下中立地面宝器并保留随机强化；
## 变身中阵亡仍按原身强化掉落（TreasureRules.deathrattle_drop）。
static func resolve_deaths(
	state, abilities: Dictionary = {}, treasures: Dictionary = {}, rng = null
) -> Array[String]:
	var removed: Array[String] = []
	# 救命毫毛：在死亡检查之前结算致命伤害拦截。被救的单位回满血、离场到备战席，
	# 因此下面不会把它当死亡处理（不走亡语 / 护罩/定身"目标死亡"清理 / 英雄胜负）。
	HaomaoRulesScript.resolve_rescues(state)
	for side in SIDES:
		var player = state.get_player(side)
		if player == null:
			continue

		var unit_ids: Array = player.units.keys()
		for unit_id in unit_ids:
			# 身外化身消散会在批次中移除分身，id 可能已失效 → 用 get 安全读取。
			var unit = player.units.get(unit_id, null)
			if unit == null or unit.is_alive():
				continue

			if unit.is_hero:
				ProtectionShieldRulesScript.end_shield_on_unit(state, unit, "target_died")
				ImmobilizeRulesScript.end_on_unit(state, unit, "target_died")
				FreezeRulesScript.clear_on_unit(state, unit, "target_died")
				unit.alive = false
				unit.pending_death = false
				state.set_hero_dead(side)
				state.clear_marks_targeting(unit.battle_unit_id)
				continue

			ProtectionShieldRulesScript.end_shield_on_unit(state, unit, "target_died")
			ImmobilizeRulesScript.end_on_unit(state, unit, "target_died")
			FreezeRulesScript.clear_on_unit(state, unit, "target_died")
			var deathrattle: Dictionary = TreasureRulesScript.deathrattle_drop(
				unit, abilities, treasures, rng
			)
			if state.board.unit_at(unit.pos) == unit.battle_unit_id:
				state.board.remove_at(unit.pos)
			player.remove_unit(unit.battle_unit_id)
			unit.alive = false
			unit.pending_death = false
			state.clear_marks_targeting(unit.battle_unit_id)
			# 身外化身：施法猴哥真正死亡 → 其名下分身立即消散（不返池 / 不爆宝器）。
			ShenwaiRulesScript.dispel_for_caster(state, unit.battle_unit_id, "caster_death")
			if not deathrattle.is_empty():
				state.board.place_ground_treasure(
					str(deathrattle.get("treasure_id", "")),
					deathrattle.get("cell", unit.pos),
					deathrattle.get("enhancements", [])
				)
			removed.append(unit.battle_unit_id)

	return removed


## 英雄检查；返回胜者（"" 表示未结束）。
static func check_match_end(
	state, abilities: Dictionary = {}, treasures: Dictionary = {}, rng = null
) -> String:
	resolve_deaths(state, abilities, treasures, rng)
	# 兜底：出售 / 三合等入口让施法者 unit_id 消失时，清理孤儿分身。
	ShenwaiRulesScript.dispel_orphans(state)
	var winner: String = state.check_hero_winner()
	if winner != "":
		state.winner = winner
		state.phase = PHASE_MATCH_END
	return winner


static func other_side(side: String) -> String:
	return SIDE_ENEMY if side == SIDE_PLAYER else SIDE_PLAYER


static func _ok(state, events: Array[Dictionary]) -> Dictionary:
	return {
		"ok": true,
		"error_code": "",
		"events": events,
		"active_side": state.active_side,
		"round": state.round,
		"phase": state.phase,
		"winner": state.winner,
	}


static func _fail(error_code: String) -> Dictionary:
	return {
		"ok": false,
		"error_code": error_code,
		"events": [],
	}
