extends Node

## 对局导演：读取 data/match，建立 MatchState，驱动 MatchFlow。
## 单机/热座与联机房主共用；客机不执行规则，只应用房主快照。
## 不建 UI、不读输入、不画棋盘。

signal turn_started(side: String, round: int)
signal match_ended(winner: String)
signal unit_moved(unit_id: String, from_cell: Vector2i, to_cell: Vector2i)
## 三合事件：供视图播放动画；不参与规则。
signal units_merged(events: Array)
## 单位攻击命中：供视图播放前冲/弹道/受击动画，不参与规则。
signal unit_attacked(
	attacker_id: String,
	target_id: String,
	damage: int,
	target_hp: int,
	ranged: bool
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
	enhancement_id: String
)

const MatchStateScript := preload("res://core/model/match_state.gd")
const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const ActionWindowScript := preload("res://core/rules/action_window.gd")
const MovementRulesScript := preload("res://core/rules/movement_rules.gd")
const ShopRulesScript := preload("res://core/rules/shop_rules.gd")
const ShopPoolRulesScript := preload("res://core/rules/shop_pool_rules.gd")
const DeploymentRulesScript := preload("res://core/rules/deployment_rules.gd")
const BenchMoveRulesScript := preload("res://core/rules/bench_move_rules.gd")
const SellRulesScript := preload("res://core/rules/sell_rules.gd")
const MergeRulesScript := preload("res://core/rules/merge_rules.gd")
const ChestRulesScript := preload("res://core/rules/chest_rules.gd")
const BenchUnlockRulesScript := preload("res://core/rules/bench_unlock_rules.gd")
const AttackRulesScript := preload("res://core/rules/attack_rules.gd")
const AbilityRulesScript := preload("res://core/rules/ability_rules.gd")
const CloudRulesScript := preload("res://core/rules/cloud_rules.gd")
const SandboxRulesScript := preload("res://core/rules/sandbox_rules.gd")
const BattleRNGScript := preload("res://core/rng/battle_rng.gd")
const NetUtils := preload("res://autoload/net/net_utils.gd")

const MATCH_ID := "standard_match"
const ERR_LOCK_DISABLED := "ERR_LOCK_DISABLED"

var state = null
var economy: Dictionary = {}
var shop_pool: Dictionary = {}
var chest_reward: Dictionary = {}
var pieces: Dictionary = {}
var shop_rng = null
## 非商店随机（筋斗云强化等）：与商店抽卡分离，但仍由同一局种子确定。
var effect_rng = null
var _last_merge_seq := 0

const EFFECT_SEED_SALT := 0x0C10D


## 读取配置并开局；失败返回 false，state 保持 null。
## seed = 0 时优先用联机会话种子，否则生成新的；run_start=false 供客机建空状态。
## match_mode = "sandbox" 时启用破解棋子库/自由摆放（仅单机）。
func setup(seed := 0, run_start := true, match_mode := "standard") -> bool:
	var config = get_node_or_null("/root/ConfigDB")
	if config == null:
		return false

	var match_data: Dictionary = config.get_match(MATCH_ID)
	if match_data.is_empty():
		return false
	var board_data: Dictionary = config.get_board(str(match_data.get("board_id", "standard_8x8")))
	economy = config.get_economy(str(match_data.get("economy_id", "test_economy")))
	shop_pool = config.get_shop_pool(str(match_data.get("shop_pool_id", "standard_pool")))
	chest_reward = config.get_reward(str(match_data.get("chest_reward_id", "chest_reward")))
	pieces = config.pieces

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
		MatchFlowScript.start_match(state, economy)
		_setup_shop_pool()
		_refresh_turn_start(state.active_side)
	_last_merge_seq = int(state.merge_seq)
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
	if not setup(seed_value, true, mode):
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
		state, state.active_side, economy, shop_pool, abilities, effect_rng
	)
	if not result.ok:
		return result

	for event in result.events:
		var event_type := str(event.get("type", ""))
		if event_type == "turn_start":
			# 新回合开始：先按规则自动刷新该方商店，再通知 UI。
			_refresh_turn_start(str(event.get("side", state.active_side)))
			turn_started.emit(str(event.get("side", "")), int(event.get("round", 1)))
		elif event_type == "match_end":
			match_ended.emit(str(event.get("winner", "")))
	return result


## 当前行动方手动刷新商店：1 金，清锁并重 roll 全部货位。
func refresh_shop() -> Dictionary:
	if state == null:
		return {"ok": false, "error_code": "ERR_NO_MATCH"}
	if state.is_match_over() or state.phase != MatchFlowScript.PHASE_TURN_ACTIONS:
		return {"ok": false, "error_code": "ERR_PHASE"}
	if state.is_pending_merge():
		return {"ok": false, "error_code": MergeRulesScript.ERR_PENDING_MERGE}
	if state.is_pending_chest():
		return {"ok": false, "error_code": ChestRulesScript.ERR_PENDING_CHEST}
	if state.shop_pool == null or state.shop_pool.initial.is_empty():
		return {"ok": false, "error_code": ShopPoolRulesScript.ERR_NO_POOL}

	var player = state.get_player(state.active_side)
	if player == null:
		return {"ok": false, "error_code": ShopPoolRulesScript.ERR_NO_PLAYER}
	var cost := maxi(0, int(shop_pool.get("refresh_cost", 0)))
	if int(player.gold) < cost:
		return {"ok": false, "error_code": ShopRulesScript.ERR_NOT_ENOUGH_GOLD}

	player.gold -= cost
	var result: Dictionary = ShopPoolRulesScript.refresh(
		state,
		state.active_side,
		ShopPoolRulesScript.MODE_MANUAL,
		shop_rng
	)
	if not result.ok:
		player.gold += cost
		return result
	result["cost"] = cost
	return result


## 切换整店锁定；只改锁定状态，不移动份数。
func set_shop_lock(side: String, locked: bool) -> Dictionary:
	if state == null:
		return {"ok": false, "error_code": "ERR_NO_MATCH"}
	if state.is_match_over() or state.phase != MatchFlowScript.PHASE_TURN_ACTIONS:
		return {"ok": false, "error_code": "ERR_PHASE"}
	if state.is_pending_merge():
		return {"ok": false, "error_code": MergeRulesScript.ERR_PENDING_MERGE}
	if state.is_pending_chest():
		return {"ok": false, "error_code": ChestRulesScript.ERR_PENDING_CHEST}
	if side != state.active_side:
		return {"ok": false, "error_code": "ERR_NOT_YOUR_TURN"}
	if not bool(shop_pool.get("lock_enabled", false)):
		return {"ok": false, "error_code": ERR_LOCK_DISABLED}

	var player = state.get_player(side)
	if player == null:
		return {"ok": false, "error_code": ShopPoolRulesScript.ERR_NO_PLAYER}
	player.shop_locked = locked
	return {"ok": true, "error_code": "", "locked": locked}


func _setup_shop_pool() -> void:
	var pool = ShopPoolRulesScript.ensure_pool(state, shop_pool, pieces)
	if pool == null:
		push_warning("[MatchDirector] shop pool setup failed")
		return
	pool.seed_value = int(state.shop_pool_seed)


func _refresh_turn_start(side: String) -> void:
	if state == null or state.is_match_over():
		return
	if not bool(shop_pool.get("auto_refresh_on_turn_start", true)):
		return
	if state.shop_pool == null or state.shop_pool.initial.is_empty():
		return
	var result: Dictionary = ShopPoolRulesScript.refresh(
		state,
		side,
		ShopPoolRulesScript.MODE_TURN_START,
		shop_rng
	)
	if not result.ok:
		push_warning("[MatchDirector] turn-start shop refresh failed: " + str(result.get("error_code", "")))


## 当前行动方按顺序解锁下一格备战席；扣金与上限增长由 BenchUnlockRules 校验。
func unlock_bench_slot(index: int) -> Dictionary:
	if state == null:
		return {"ok": false, "error_code": BenchUnlockRulesScript.ERR_NO_MATCH}
	return BenchUnlockRulesScript.unlock(state, state.active_side, index)


## 当前行动方升级商店星级；金币、星级、折扣都由 ShopRules 校验/扣减。
func upgrade_shop() -> Dictionary:
	if state == null:
		return {"ok": false, "error_code": "ERR_NO_MATCH"}
	if state.is_match_over() or state.phase != MatchFlowScript.PHASE_TURN_ACTIONS:
		return {"ok": false, "error_code": "ERR_PHASE"}
	if state.is_pending_merge():
		return {"ok": false, "error_code": MergeRulesScript.ERR_PENDING_MERGE}
	if state.is_pending_chest():
		return {"ok": false, "error_code": ChestRulesScript.ERR_PENDING_CHEST}
	return ShopRulesScript.upgrade(state.get_player(state.active_side), shop_pool)


## 当前行动方从商店购买棋子并放到棋盘友方区域或备战席。
func buy_piece(slot_index: int, target: Dictionary) -> Dictionary:
	if state == null:
		return {"ok": false, "error_code": DeploymentRulesScript.ERR_NO_MATCH}
	if state.is_pending_merge():
		return {"ok": false, "error_code": MergeRulesScript.ERR_PENDING_MERGE}
	if state.is_pending_chest():
		return {"ok": false, "error_code": ChestRulesScript.ERR_PENDING_CHEST}
	var result: Dictionary = DeploymentRulesScript.buy_from_shop(
		state, state.active_side, slot_index, target, pieces, chest_reward
	)
	if bool(result.get("ok", false)):
		_emit_merge_if_any()
	return result


## 当前行动方把备战席棋子部署到友方区域。
func deploy_from_bench(bench_index: int, cell: Vector2i) -> Dictionary:
	if state == null:
		return {"ok": false, "error_code": DeploymentRulesScript.ERR_NO_MATCH}
	if state.is_pending_merge():
		return {"ok": false, "error_code": MergeRulesScript.ERR_PENDING_MERGE}
	if state.is_pending_chest():
		return {"ok": false, "error_code": ChestRulesScript.ERR_PENDING_CHEST}
	var result: Dictionary = DeploymentRulesScript.deploy_from_bench(
		state, state.active_side, bench_index, cell, pieces, chest_reward
	)
	if bool(result.get("ok", false)):
		_emit_merge_if_any()
	return result


## 当前行动方把备战席上的棋子/宝箱拖到另一个空格（不交换）。
func move_bench(from_index: int, to_index: int) -> Dictionary:
	if state == null:
		return {"ok": false, "error_code": BenchMoveRulesScript.ERR_NO_MATCH}
	if state.is_pending_merge():
		return {"ok": false, "error_code": MergeRulesScript.ERR_PENDING_MERGE}
	if state.is_pending_chest():
		return {"ok": false, "error_code": ChestRulesScript.ERR_PENDING_CHEST}
	return BenchMoveRulesScript.move(state, state.active_side, from_index, to_index)


## 当前行动方交换备战席上的两个占用物（棋子/宝箱皆可）。
func swap_bench(from_index: int, to_index: int) -> Dictionary:
	if state == null:
		return {"ok": false, "error_code": BenchMoveRulesScript.ERR_NO_MATCH}
	if state.is_pending_merge():
		return {"ok": false, "error_code": MergeRulesScript.ERR_PENDING_MERGE}
	if state.is_pending_chest():
		return {"ok": false, "error_code": ChestRulesScript.ERR_PENDING_CHEST}
	return BenchMoveRulesScript.swap(state, state.active_side, from_index, to_index)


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
		state, side, cell, piece_id, star, pieces, immediate_action
	)


## 单机沙盒：清空双方普通棋子与备战席，保留英雄。
func sandbox_clear() -> Dictionary:
	return SandboxRulesScript.clear_units(state)


## 当前行动方出售棋盘上的己方普通棋子。
func sell_unit(unit_id: String) -> Dictionary:
	if state == null:
		return {"ok": false, "error_code": SellRulesScript.ERR_NO_MATCH}
	if state.is_pending_merge():
		return {"ok": false, "error_code": MergeRulesScript.ERR_PENDING_MERGE}
	if state.is_pending_chest():
		return {"ok": false, "error_code": ChestRulesScript.ERR_PENDING_CHEST}
	return SellRulesScript.sell_unit(
		state, state.active_side, unit_id, pieces, _sell_gold()
	)


## 当前行动方出售备战席上的己方普通棋子。
func sell_bench(bench_index: int) -> Dictionary:
	if state == null:
		return {"ok": false, "error_code": SellRulesScript.ERR_NO_MATCH}
	if state.is_pending_merge():
		return {"ok": false, "error_code": MergeRulesScript.ERR_PENDING_MERGE}
	if state.is_pending_chest():
		return {"ok": false, "error_code": ChestRulesScript.ERR_PENDING_CHEST}
	return SellRulesScript.sell_bench(
		state, state.active_side, bench_index, pieces, _sell_gold()
	)


func _sell_gold() -> int:
	return maxi(0, int(shop_pool.get("sell_gold", 1)))


## 玩家为待放置的合成棋子选一个己方两行空格。
func place_merged_piece(side: String, cell: Vector2i) -> Dictionary:
	if state == null:
		return {"ok": false, "error_code": MergeRulesScript.ERR_NO_MATCH}
	if state.is_pending_chest():
		return {"ok": false, "error_code": ChestRulesScript.ERR_PENDING_CHEST}
	if side != state.active_side:
		return {"ok": false, "error_code": MergeRulesScript.ERR_NOT_YOUR_TURN}
	var result: Dictionary = MergeRulesScript.place_pending(state, side, cell, pieces)
	if bool(result.get("ok", false)):
		# 待放置的 2★/3★ 落盘后同样给宝箱；三合结算后仍无空格则丢失。
		var chest := ChestRulesScript.grant(
			state, side, int(result.get("star", 1)), -1, chest_reward
		)
		result["chest"] = chest
		_emit_merge_if_any()
	return result


## 当前行动方打开一个宝箱；候选由房主生成并占池。
func open_chest(index: int) -> Dictionary:
	if state == null:
		return {"ok": false, "error_code": ChestRulesScript.ERR_NO_MATCH}
	var result: Dictionary = ChestRulesScript.open(
		state, state.active_side, index, pieces, shop_rng, chest_reward
	)
	return result


## 当前行动方从宝箱候选里选一张；选中份保留，其余退回池。
func choose_chest_reward(index: int, choice_index: int) -> Dictionary:
	if state == null:
		return {"ok": false, "error_code": ChestRulesScript.ERR_NO_MATCH}
	var result: Dictionary = ChestRulesScript.choose(
		state, state.active_side, index, choice_index, pieces, chest_reward
	)
	if bool(result.get("ok", false)):
		_emit_merge_if_any()
	return result


func _emit_merge_if_any() -> void:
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


## 移动一枚当前方可行动的单位；成功后该单位本回合行动结束。
## 只校验、执行并标记，不碰视图/输入。
func move_unit(unit_id: String, target: Vector2i) -> Dictionary:
	if state == null:
		return _move_fail("ERR_NO_MATCH")
	if state.is_match_over() or state.phase != MatchFlowScript.PHASE_TURN_ACTIONS:
		return _move_fail("ERR_PHASE")
	if state.is_pending_merge():
		return _move_fail(MergeRulesScript.ERR_PENDING_MERGE)
	if state.is_pending_chest():
		return _move_fail(ChestRulesScript.ERR_PENDING_CHEST)

	var unit = state.find_unit(unit_id)
	if unit == null:
		return _move_fail("ERR_NO_UNIT")
	if unit.side != state.active_side:
		return _move_fail("ERR_NOT_YOUR_TURN")
	if not ActionWindowScript.is_actionable(unit, state.active_side):
		return _move_fail("ERR_CANNOT_ACT")

	var from_cell: Vector2i = unit.pos
	if not MovementRulesScript.move_unit(state.board, unit, target):
		return _move_fail("ERR_INVALID_MOVE")

	unit.mark_acted()
	unit_moved.emit(unit_id, from_cell, target)
	return {
		"ok": true,
		"error_code": "",
		"unit_id": unit_id,
		"from": from_cell,
		"to": target,
	}


func _move_fail(error_code: String) -> Dictionary:
	return {"ok": false, "error_code": error_code}


## 任意单位攻击任意合法目标：只校验/执行/发信号，不碰视图或网络。
## 英雄死亡会在这里立即触发 match_ended，不等结束回合。
func attack_unit(attacker_id: String, target_id: String) -> Dictionary:
	if state == null:
		return {"ok": false, "error_code": AttackRulesScript.ERR_NO_MATCH, "events": []}
	if state.is_pending_merge():
		return {"ok": false, "error_code": MergeRulesScript.ERR_PENDING_MERGE, "events": []}
	if state.is_pending_chest():
		return {"ok": false, "error_code": ChestRulesScript.ERR_PENDING_CHEST, "events": []}
	var result: Dictionary = AttackRulesScript.apply_attack(state, attacker_id, target_id)
	if not bool(result.get("ok", false)):
		return result

	unit_attacked.emit(
		attacker_id,
		target_id,
		int(result.get("damage", 0)),
		int(result.get("target_hp", 0)),
		bool(result.get("ranged", false))
	)
	for event in result.get("events", []):
		var event_type := str(event.get("type", ""))
		if event_type == "match_end":
			match_ended.emit(str(event.get("winner", "")))
	return result


## 英雄主动技能：校验技能确实属于该英雄，再由核心执行。
func use_ability(caster_id: String, ability_id: String, target_id: String) -> Dictionary:
	if state == null:
		return {"ok": false, "error_code": AbilityRulesScript.ERR_NO_MATCH, "events": []}
	if state.is_pending_merge():
		return {"ok": false, "error_code": MergeRulesScript.ERR_PENDING_MERGE, "events": []}
	if state.is_pending_chest():
		return {"ok": false, "error_code": ChestRulesScript.ERR_PENDING_CHEST, "events": []}

	var caster = state.find_unit(caster_id)
	if caster == null:
		return {"ok": false, "error_code": AbilityRulesScript.ERR_NO_CASTER, "events": []}
	var config = get_node_or_null("/root/ConfigDB")
	if config == null:
		return {"ok": false, "error_code": AbilityRulesScript.ERR_NO_ABILITY, "events": []}
	var hero_data: Dictionary = config.get_hero(str(caster.def_id))
	if not _hero_has_skill(hero_data, ability_id):
		return {"ok": false, "error_code": AbilityRulesScript.ERR_NO_ABILITY, "events": []}
	var ability: Dictionary = config.get_ability(ability_id)
	if ability.is_empty() or str(ability.get("type", "")) != "active":
		return {"ok": false, "error_code": AbilityRulesScript.ERR_NO_ABILITY, "events": []}

	var result: Dictionary = AbilityRulesScript.apply_ability(
		state, caster_id, target_id, ability
	)
	if not bool(result.get("ok", false)):
		return result

	unit_skill_used.emit(
		caster_id,
		ability_id,
		target_id,
		int(result.get("damage", 0)),
		int(result.get("target_hp", 0)),
		result.get("target_cell", Vector2i.ZERO),
		bool(result.get("honorable", false)),
		int(result.get("damage_bonus_after", 0)),
		int(result.get("damage_bonus_delta", 0))
	)
	for event in result.get("events", []):
		if str(event.get("type", "")) == "match_end":
			match_ended.emit(str(event.get("winner", "")))
	return result


## 猴哥筋斗云：校验单位确实拥有 cloud_move 技能，再由 CloudRules 执行。
## 不消耗行动；随机强化使用独立 effect_rng（房主权威）。
func use_cloud(caster_id: String, cell: Vector2i) -> Dictionary:
	if state == null:
		return CloudRulesScript.fail(CloudRulesScript.ERR_NO_MATCH)
	if state.is_pending_merge():
		return CloudRulesScript.fail(CloudRulesScript.ERR_PENDING_MERGE)
	if state.is_pending_chest():
		return CloudRulesScript.fail(CloudRulesScript.ERR_PENDING_CHEST)

	var caster = state.find_unit(caster_id)
	if caster == null:
		return CloudRulesScript.fail(CloudRulesScript.ERR_NO_CASTER)
	var ability := _cloud_ability_for(caster)
	if ability.is_empty():
		return CloudRulesScript.fail(CloudRulesScript.ERR_NO_ABILITY)

	var result: Dictionary = CloudRulesScript.apply(
		state, caster_id, cell, ability, effect_rng
	)
	if not bool(result.get("ok", false)):
		return result

	cloud_used.emit(
		caster_id,
		result.get("from", Vector2i.ZERO),
		result.get("to", Vector2i.ZERO),
		str(result.get("enhancement_id", ""))
	)
	return result


## 单位自带技能里第一个 cloud_move 技能；没有返回空字典。
func _cloud_ability_for(unit) -> Dictionary:
	var config = get_node_or_null("/root/ConfigDB")
	if config == null or unit == null:
		return {}
	for ability_id in unit.abilities:
		var ability: Dictionary = config.get_ability(str(ability_id))
		if CloudRulesScript.is_cloud_ability(ability):
			return ability
	return {}


static func _hero_has_skill(hero_data: Dictionary, ability_id: String) -> bool:
	var raw = hero_data.get("skills", [])
	if typeof(raw) != TYPE_ARRAY:
		return false
	for item in raw:
		var id := ""
		if typeof(item) == TYPE_DICTIONARY:
			id = str(item.get("id", ""))
		else:
			id = str(item)
		if id == ability_id:
			return true
	return false


## 当前方可行动单位 id（ActionWindow：无队列、无排序）。
func actionable_unit_ids() -> Array:
	if state == null or state.is_pending_merge() or state.is_pending_chest():
		return []
	return _unit_ids_for_active_side()


## 宝箱强制选择期间仍可 hover 的单位：与“若无宝箱时可行动”一致，但不点亮边框、不接点击。
func hoverable_unit_ids() -> Array:
	if state == null or state.is_match_over() \
		or state.phase != MatchFlowScript.PHASE_TURN_ACTIONS \
		or state.is_pending_merge():
		return []
	return _unit_ids_for_active_side()


func _unit_ids_for_active_side() -> Array:
	var actionable: Array = ActionWindowScript.get_actionable_units(state.get_units(), state.active_side)
	var ids: Array = []
	for unit in actionable:
		ids.append(unit.battle_unit_id)
	return ids
