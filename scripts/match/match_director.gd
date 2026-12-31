extends Node

## 对局导演：读取 data/match，建立 MatchState，驱动 MatchFlow。
## 单机/热座与联机房主共用；客机不执行规则，只应用房主快照。
## 不建 UI、不读输入、不画棋盘。
##
## 本文件保留对局生命周期与公开门面；商店、棋子/备战席、战斗、查询
## 四个域分别在 match_director_shop / _roster / _combat / _queries.gd。

signal turn_started(side: String, round: int)
signal match_ended(winner: String)
signal unit_moved(unit_id: String, from_cell: Vector2i, to_cell: Vector2i)
## 三合事件：供视图播放动画；不参与规则。
signal units_merged(events: Array)
## 单位攻击命中：供视图播放前冲/弹道/受击动画，不参与规则。
## true_damage / damage_cut 来自 apply_attack 本地结果；attack_fx 在结算前从攻击者宝器解析。
## 三者都作为信号参数带出，避免攻击者被荆棘打死移出 state 后回查失败丢表现。
signal unit_attacked(
	attacker_id: String,
	target_id: String,
	damage: int,
	target_hp: int,
	ranged: bool,
	huoyan_bonus: int,
	true_damage: bool,
	damage_cut: int,
	attack_fx: String
)
## 主动技能命中：供视图播放技能表现，不参与规则。
signal unit_skill_used(
	caster_id: String,
	ability_id: String,
	target_id: String,
	damage: int,
	target_hp: int,
	target_cell: Vector2i,
	honorable: bool,
	damage_bonus_after: int,
	damage_bonus_delta: int
)
## 猴哥筋斗云：供视图播放腾云移动与强化获得提示，不参与规则。
signal cloud_used(
	caster_id: String,
	from_cell: Vector2i,
	to_cell: Vector2i,
	enhancement_id: String,
	treasure_id: String
)
## 火眼金睛：供视图播放金光/显形表现；不参与规则。
signal huoyan_used(
	caster_id: String,
	target_id: String,
	revealed: bool,
	mark_turns: int
)
## 七十二变：变身 / 变回表现（纯表现）。
signal transform_used(
	caster_id: String,
	target_id: String,
	target_def_id: String,
	remaining_turns: int
)
signal transform_ended(event: Dictionary)

const MatchStateScript := preload("res://core/model/match_state.gd")
const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const MergeRulesScript := preload("res://core/rules/merge_rules.gd")
const ChestRulesScript := preload("res://core/rules/chest_rules.gd")
const SandboxRulesScript := preload("res://core/rules/sandbox_rules.gd")
const SandboxStatRulesScript := preload("res://core/rules/sandbox_stat_rules.gd")
const BattleRNGScript := preload("res://core/rng/battle_rng.gd")
const NetUtils := preload("res://autoload/net/net_utils.gd")

const SHOP_SCRIPT := preload("res://scripts/match/match_director_shop.gd")
const ROSTER_SCRIPT := preload("res://scripts/match/match_director_roster.gd")
const COMBAT_SCRIPT := preload("res://scripts/match/match_director_combat.gd")
const QUERIES_SCRIPT := preload("res://scripts/match/match_director_queries.gd")

const MATCH_ID := "standard_match"

var state = null
## 当前对局实际采用的经济 id（S19：重赛复用，避免联机房主回落 test_economy）。
var active_economy_id := ""
var economy: Dictionary = {}
var shop_pool: Dictionary = {}
var chest_reward: Dictionary = {}
var pieces: Dictionary = {}
var heroes: Dictionary = {}
var abilities: Dictionary = {}
var treasures: Dictionary = {}
var shop_rng = null
## 非商店随机（筋斗云强化等）：与商店抽卡分离，但仍由同一局种子确定。
var effect_rng = null
var _last_merge_seq := 0
## 最近一次普攻中「伤害被保护罩免疫」的单位 id 列表（表现层用；脚本层派生，不进核心/快照）。
var last_attack_immune_units: Array = []

var _shop = null
var _roster = null
var _combat = null
var _queries = null

const EFFECT_SEED_SALT := 0x0C10D


func _init() -> void:
	_shop = SHOP_SCRIPT.new()
	_shop.setup(self)
	_roster = ROSTER_SCRIPT.new()
	_roster.setup(self)
	_combat = COMBAT_SCRIPT.new()
	_combat.setup(self)
	_queries = QUERIES_SCRIPT.new()
	_queries.setup(self)


## 读取配置并开局；失败返回 false，state 保持 null。
## seed = 0 时优先用联机会话种子，否则生成新的；run_start=false 供客机建空状态。
## match_mode = "sandbox" 时启用破解棋子库/自由摆放（仅单机）。
## economy_id 非空时优先于 match_data.economy_id（S19 酒馆经济随房间广播）。
func setup(seed := 0, run_start := true, match_mode := "standard", economy_id := "") -> bool:
	var config = get_node_or_null("/root/ConfigDB")
	if config == null:
		return false

	var match_data: Dictionary = config.get_match(MATCH_ID)
	if match_data.is_empty():
		return false
	var board_data: Dictionary = config.get_board(str(match_data.get("board_id", "standard_8x8")))
	var requested_economy := str(economy_id).strip_edges()
	if requested_economy == "":
		requested_economy = active_economy_id.strip_edges()
	if requested_economy == "":
		requested_economy = str(match_data.get("economy_id", "test_economy"))
	economy = config.get_economy(requested_economy)
	if economy.is_empty():
		push_error("[MatchDirector] unknown economy '%s'" % requested_economy)
		return false
	# 仅在 ConfigDB 校验通过后记录，失败不污染已生效的 active_economy_id。
	active_economy_id = requested_economy
	shop_pool = config.get_shop_pool(str(match_data.get("shop_pool_id", "standard_pool")))
	chest_reward = config.get_reward(str(match_data.get("chest_reward_id", "chest_reward")))
	pieces = config.pieces
	heroes = config.heroes
	abilities = config.abilities
	treasures = config.treasures

	state = MatchStateScript.new()
	if not state.setup(match_data, config.heroes, board_data):
		state = null
		return false
	state.match_mode = "sandbox" if match_mode == "sandbox" else "standard"

	var seed_value := int(seed)
	if seed_value == 0:
		var net = get_node_or_null("/root/NetSession")
		if net != null and int(net.match_seed) != 0:
			seed_value = int(net.match_seed)
		else:
			seed_value = NetUtils.new_seed()
	state.shop_pool_seed = seed_value
	shop_rng = BattleRNGScript.new(seed_value)
	effect_rng = BattleRNGScript.new(seed_value ^ EFFECT_SEED_SALT)

	if run_start:
		# 透传 abilities 与房主 effect_rng（与 end_turn 同源同种子）：
		# 开局 / 重赛首回合若有预置分身（如沙盒），auto_move 也走房主三方向随机。
		MatchFlowScript.start_match(state, economy, abilities, effect_rng)
		_shop.setup_shop_pool()
		_shop.refresh_turn_start(state.active_side)
	_last_merge_seq = int(state.merge_seq)
	last_attack_immune_units = []
	return true


## 重赛：重建 MatchState / 商店池 / RNG / 商店，保留 director 节点与信号连接。
## seed_value = 0 时由 restart() 生成新种子；联机房主会显式传入新种子。
## 沙盒重赛保留沙盒模式。
func restart(seed_value := 0) -> bool:
	if seed_value == 0:
		seed_value = NetUtils.new_seed()
	var mode := "standard"
	if state != null:
		mode = str(state.match_mode)
	if not setup(seed_value, true, mode, active_economy_id):
		return false
	_last_merge_seq = int(state.merge_seq)
	return true


## 结束当前方回合；结果字典与 MatchFlow 一致。
func end_turn() -> Dictionary:
	if state == null:
		return {"ok": false, "error_code": "ERR_NO_MATCH", "events": []}
	if state.is_pending_merge():
		return {"ok": false, "error_code": MergeRulesScript.ERR_PENDING_MERGE, "events": []}
	if state.is_pending_chest():
		return {"ok": false, "error_code": ChestRulesScript.ERR_PENDING_CHEST, "events": []}
	var abilities: Dictionary = {}
	var config = get_node_or_null("/root/ConfigDB")
	if config != null:
		abilities = config.abilities
	var result: Dictionary = MatchFlowScript.end_turn(
		state, state.active_side, economy, shop_pool, abilities, effect_rng, treasures
	)
	if not result.ok:
		return result

	for event in result.events:
		var event_type := str(event.get("type", ""))
		if event_type == "turn_start":
			# 新回合开始：先按规则自动刷新该方商店，再通知 UI。
			_shop.refresh_turn_start(str(event.get("side", state.active_side)))
			turn_started.emit(str(event.get("side", "")), int(event.get("round", 1)))
		elif event_type == "match_end":
			match_ended.emit(str(event.get("winner", "")))
		elif event_type == "transform_ended":
			transform_ended.emit(event.duplicate(true))
	return result


# ---------------------------------------------------------------------------
# 商店域（实现见 match_director_shop.gd）
# ---------------------------------------------------------------------------

func refresh_shop() -> Dictionary:
	return _shop.refresh_shop()


func set_shop_lock(side: String, locked: bool) -> Dictionary:
	return _shop.set_shop_lock(side, locked)


func upgrade_shop() -> Dictionary:
	return _shop.upgrade_shop()


# ---------------------------------------------------------------------------
# 棋子 / 备战席域（实现见 match_director_roster.gd）
# ---------------------------------------------------------------------------

func buy_piece(slot_index: int, target: Dictionary) -> Dictionary:
	return _roster.buy_piece(slot_index, target)


func deploy_from_bench(bench_index: int, cell: Vector2i) -> Dictionary:
	return _roster.deploy_from_bench(bench_index, cell)


func move_bench(from_index: int, to_index: int) -> Dictionary:
	return _roster.move_bench(from_index, to_index)


func swap_bench(from_index: int, to_index: int) -> Dictionary:
	return _roster.swap_bench(from_index, to_index)


func unlock_bench_slot(index: int) -> Dictionary:
	return _roster.unlock_bench_slot(index)


func sell_unit(unit_id: String) -> Dictionary:
	return _roster.sell_unit(unit_id)


func sell_bench(bench_index: int) -> Dictionary:
	return _roster.sell_bench(bench_index)


func place_merged_piece(side: String, cell: Vector2i) -> Dictionary:
	return _roster.place_merged_piece(side, cell)


func open_chest(index: int) -> Dictionary:
	return _roster.open_chest(index)


func choose_chest_reward(index: int, choice_index: int) -> Dictionary:
	return _roster.choose_chest_reward(index, choice_index)


# ---------------------------------------------------------------------------
# 战斗域（实现见 match_director_combat.gd）
# ---------------------------------------------------------------------------

func move_unit(unit_id: String, target: Vector2i) -> Dictionary:
	return _combat.move_unit(unit_id, target)


func attack_unit(
	attacker_id: String, target_id: String, target_cell := Vector2i(-1, -1)
) -> Dictionary:
	return _combat.attack_unit(attacker_id, target_id, target_cell)


func use_ability(
	caster_id: String, ability_id: String, target_id: String,
	target_cell := Vector2i(-1, -1)
) -> Dictionary:
	return _combat.use_ability(caster_id, ability_id, target_id, target_cell)


func attack_wall(
	attacker_id: String, wall_id: String, target_cell := Vector2i(-1, -1)
) -> Dictionary:
	return _combat.attack_wall(attacker_id, wall_id, target_cell)


func use_cloud(caster_id: String, cell: Vector2i) -> Dictionary:
	return _combat.use_cloud(caster_id, cell)


func use_enhancement(
	unit_id: String, enhancement_id: String, target_id := ""
) -> Dictionary:
	return _combat.use_enhancement(unit_id, enhancement_id, target_id)


# ---------------------------------------------------------------------------
# 查询域（实现见 match_director_queries.gd）
# ---------------------------------------------------------------------------

func actionable_unit_ids() -> Array:
	return _queries.actionable_unit_ids()


func highlightable_unit_ids() -> Array:
	return _queries.highlightable_unit_ids()


func hoverable_unit_ids() -> Array:
	return _queries.hoverable_unit_ids()


# ---------------------------------------------------------------------------
# 三合 / 沙盒
# ---------------------------------------------------------------------------

func emit_merge_if_any() -> void:
	if state == null:
		return
	if int(state.merge_seq) <= _last_merge_seq:
		return
	_last_merge_seq = int(state.merge_seq)
	units_merged.emit(state.merge_events.duplicate(true))


func has_pending_merge() -> bool:
	return state != null and state.is_pending_merge()


func pending_merge_info() -> Dictionary:
	if state == null:
		return {}
	return state.pending_merge.duplicate(true)


## 单机沙盒：从破解棋子库生成任意一方、任意星级的棋子。
## 不受金币/部署区/棋盘上限限制；不触发三合/宝箱。
func sandbox_spawn(
	side: String,
	cell: Vector2i,
	piece_id: String,
	star: int,
	immediate_action := false
) -> Dictionary:
	return SandboxRulesScript.spawn_piece(
		state, side, cell, piece_id, star, pieces, immediate_action, abilities
	)


## 单机沙盒：清空双方普通棋子与备战席，保留英雄。
func sandbox_clear() -> Dictionary:
	return SandboxRulesScript.clear_units(state)


## 单机沙盒：增减棋盘单位（含英雄 / 分身）的 atk 或 hp（按上限）属性。
func sandbox_adjust_stat(unit_id: String, stat: String, delta: int) -> Dictionary:
	return SandboxStatRulesScript.adjust_stat(state, unit_id, stat, delta, pieces, heroes)


## 单机沙盒：把棋盘单位的 atk / hp 重置回当前星级基准并回满血。
func sandbox_reset_stats(unit_id: String) -> Dictionary:
	return SandboxStatRulesScript.reset_stats(state, unit_id, pieces, heroes)
