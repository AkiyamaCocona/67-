class_name MatchState
extends RefCounted

## 对局级状态：双方玩家、棋盘、英雄、当前回合方、轮次、胜负。
## 纯逻辑，不依赖场景树。

const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const BoardStateScript = preload("res://core/model/board_state.gd")
const PlayerStateScript = preload("res://core/model/player_state.gd")
const ShopPoolStateScript = preload("res://core/model/shop_pool_state.gd")
const MatchStateDataScript := preload("res://core/model/match_state_data.gd")

var board
var players: Dictionary = {}      # "player" / "enemy" -> PlayerState
var hero_dead: Dictionary = {}    # side -> bool
var round := 1
var max_rounds := 30              # 平局上限；来自 match_data.max_rounds，默认 30
var active_side := "player"
var first_side := "player"        # 每轮固定先手方
## 对局模式："standard" 正常对局；"sandbox" 单机沙盒（破解棋子库/自由摆放）。
## 只影响本地调试能力；联机永远走 standard。
var match_mode := "standard"
var phase := "TURN_START"
var winner := ""
var turns_completed_this_round: Dictionary = {}  # side -> true
var shop_pool = null              # ShopPoolState：双方共享的整局池
var shop_pool_public_sold_out: Dictionary = {}  # 客机可见的公开售罄状态
var shop_pool_seed := 0           # 房主抽取种子（调试/复现用）
## 三合一属性成长：hp/atk 按星级的倍率数组，索引 = star - 1。
var star_scaling: Dictionary = {}
## 合成后等待玩家选落点的棋子；{} 表示没有待放置合成。
var pending_merge: Dictionary = {}
## 三合待放置队列（队尾等待；head 恒为 pending_merge）：同批次多个三合且备战席满时排队。
var pending_merge_queue: Array = []
## 已打开、等待玩家选奖励的宝箱；{side, index}；{} 表示没有强制选择。
var pending_chest: Dictionary = {}
## 最近一次三合事件（供本地/联机一次性播放动画；snapshot 带 seq 防止重播）。
var merge_events: Array = []
var merge_seq := 0
## 最近一次主动技能事件（公开信息；供联机播放技能表现，snapshot 带 seq 防止重播）。
var ability_events: Array = []
var ability_seq := 0
## 最近一次筋斗云事件（公开信息；供联机播放腾云动画，snapshot 带 seq 防止重播）。
var cloud_events: Array = []
var cloud_seq := 0
## 最近一次火眼金睛事件（公开信息；供联机播放识破/显形表现）。
var huoyan_events: Array = []
var huoyan_seq := 0
## 最近一次七十二变事件（公开信息；变身 / 变回表现）。
var transform_events: Array = []
var transform_seq := 0
## 最近一次保护罩事件（公开信息：shield_cast / shield_ended；供表现与联机快照）。
var shield_events: Array = []
var shield_seq := 0
## 最近一次定身事件（公开信息：immobilize_cast / immobilize_expired / immobilize_cleared）。
## 由 ImmobilizeRules 写入；联机快照携带（format 23 及以后），无隐藏信息（契约要求字段）。
var immobilize_events: Array = []
var immobilize_seq := 0
## 最近一次救命毫毛救回事件（公开信息：致命拦截 → 移到备战席 → 满血；
## 由 HaomaoRules 写入；联机 format 23 快照携带，无隐藏信息）。
var haomao_events: Array = []
var haomao_seq := 0
## 最近一次荆棘事件（公开信息；含减半后数值，由 AttackRules 记录，联机快照携带）。
var thorns_events: Array = []
var thorns_seq := 0
## 最近一次法天象地事件（公开信息：cast / revert / move；由 FatianRules 记录，
## 联机 format 25 快照携带供客机镜像 3×3 占位/形态动画，无新隐藏信息）。
var fatian_events: Array = []
var fatian_seq := 0
## 本局全量身外化身公开事件累积数组（按发生顺序 append：summon / move / attack / dispel）；
## 由 ShenwaiRules 写入，shenwai_seq == shenwai_events.size()（单调递增）。
## 联机 format 28 快照携带供客机镜像表现，无隐藏信息；开局 / 重赛 / 返回清 []。
var shenwai_events: Array = []
var shenwai_seq := 0
## 本局全量卵神抛硬币公开事件累积数组（coin_flip_out / coin_flip_in）；
## 由 CoinFlipRules 写入，coinflip_seq == coinflip_events.size()（单调递增）。
## 联机 format 29 快照携带供客机镜像铜钱动画，无隐藏信息；开局 / 重赛 / 返回后 []。
var coinflip_events: Array = []
var coinflip_seq := 0
## 本局全量反击公开事件累积数组（type=counterattack，恰好 12 字段；decisions/0045 §3.3）；
## 由 CombatResolution 写入，counterattack_seq == counterattack_events.size()（单调递增）。
## 联机 format 30 快照携带供客机回放，无隐藏信息；setup / 开局 / 重赛清空。
var counterattack_events: Array = []
var counterattack_seq := 0
## 本局全量安检墙公开事件累积数组（spawn / damaged / destroyed；全量累积 seq == events.size()）。
## 由 AnjianWallRules 写入；format 31 快照携带供客机回放，无隐藏信息；setup / 开局 / 重赛清空。
var wall_events: Array = []
var wall_seq := 0
## 本局全量被动「误打误撞」公开事件（misdirect_attack，恰好 15 字段）。
## 由 MisTargetRules 写入，misdirect_seq == misdirect_events.size()；setup / 开局 / 重赛清空。
var misdirect_events: Array = []
var misdirect_seq := 0
## 本局全量 3★「雪中迷途」公开事件（confusion_cast / confusion_redirect / confusion_expired）。
## 由 TargetConfusionRules 写入，confusion_seq == confusion_events.size()；setup / 开局 / 重赛清空。
var confusion_events: Array = []
var confusion_seq := 0
## 本局全量关键词「闪避」公开事件（dodge，恰好 5 字段）。
## 由 DodgeRules 写入，dodge_seq == dodge_events.size()；setup / 开局 / 重赛清空。
var dodge_events: Array = []
var dodge_seq := 0
## 本局全量召唤公开事件（summon，恰好 8 字段；由 SummonUnitRules 写入）。
## summon_seq == summon_events.size()；setup / start_match 清空；format 34 快照公开。
var summon_events: Array = []
var summon_seq := 0
## 本局全量回合开始被动公开事件（self_damage_gold，恰好 13 字段；由 TurnStartRules 写入）。
## turn_start_seq == turn_start_events.size()；setup / start_match 清空；公开无隐藏信息。
var turn_start_events: Array = []
var turn_start_seq := 0
## 本局全量治疗公开事件（heal_unit，恰好 11 字段；由 HealUnitRules 写入）。
## heal_seq == heal_events.size()；setup / start_match 清空；公开无隐藏信息。
var heal_events: Array = []
var heal_seq := 0
var divine_shield_events: Array = []  # 峰哥「援盾」破盾回盾公开事件（恰好 8 字段）；seq == size。
var divine_shield_seq := 0
## 安检墙 wall_id 递增序号（确定性生成，创建顺序一致）。
var next_wall_serial := 1
## 分身 unit_id 专用递增序号（确定性生成，随事件 unit_id 公开）。
var shenwai_clone_seq := 0
## 每方最近一次成功施放身外化身的己方回合序号（房主权威，每己方回合至多 1 次）。
var shenwai_cast_turn: Dictionary = {}
## 全局入场序号分配器（炉石式回合结束 / 持续效果结算顺序）。
var entry_seq_counter := 0
## 友方区域（部署区）行范围：side -> Vector2i(first_row, last_row)，含首尾。
## 来自 data/boards/*.json 的 deployment；缺省为底部两行 / 顶部两行。
var deployment: Dictionary = {}


func setup(match_data: Dictionary, hero_defs: Dictionary, board_data: Dictionary) -> bool:
	var cols := int(board_data.get("cols", 8))
	var rows := int(board_data.get("rows", 8))
	board = BoardStateScript.new()
	board.setup(cols, rows)

	players.clear()
	hero_dead = {"player": false, "enemy": false}
	round = 1
	max_rounds = maxi(1, int(match_data.get("max_rounds", 30)))
	active_side = str(match_data.get("first_side", "player"))
	first_side = active_side
	match_mode = "standard"
	phase = "TURN_START"
	winner = ""
	turns_completed_this_round.clear()
	shop_pool = ShopPoolStateScript.new()
	shop_pool_public_sold_out.clear()
	shop_pool_seed = 0
	star_scaling = MatchStateDataScript.star_scaling_from_data(match_data)
	pending_merge = {}
	pending_merge_queue = []
	pending_chest = {}
	merge_events = []
	merge_seq = 0
	ability_events = []
	ability_seq = 0
	cloud_events = []
	cloud_seq = 0
	huoyan_events = []
	huoyan_seq = 0
	transform_events = []
	transform_seq = 0
	shield_events = []
	shield_seq = 0
	immobilize_events = []
	immobilize_seq = 0
	haomao_events = []
	haomao_seq = 0
	thorns_events = []
	thorns_seq = 0
	fatian_events = []
	fatian_seq = 0
	shenwai_events = []
	shenwai_seq = 0
	coinflip_events = []
	coinflip_seq = 0
	counterattack_events = []
	counterattack_seq = 0
	wall_events = []
	wall_seq = 0
	misdirect_events = []
	misdirect_seq = 0
	confusion_events = []
	confusion_seq = 0
	dodge_events = []
	dodge_seq = 0
	summon_events = []
	summon_seq = 0
	turn_start_events = []
	turn_start_seq = 0
	heal_events = []
	heal_seq = 0
	divine_shield_events = []
	divine_shield_seq = 0
	set_meta("divine_shield_events", [])
	set_meta("divine_shield_seq", 0)
	next_wall_serial = 1
	shenwai_clone_seq = 0
	shenwai_cast_turn = {}
	entry_seq_counter = 0
	deployment = MatchStateDataScript.deployment_from_data(board_data)

	var hero_map: Dictionary = match_data.get("heroes", {})
	var starts: Dictionary = board_data.get("hero_start", {})

	for side in ["player", "enemy"]:
		var hero_id := str(hero_map.get(side, ""))
		if not hero_defs.has(hero_id):
			return false

		var start: Dictionary = starts.get(side, {})
		var pos := Vector2i(int(start.get("col", -1)), int(start.get("row", -1)))
		if not board.is_inside(pos):
			return false

		var unit_id := "%s_hero" % side
		var unit = BattleUnitScript.new()
		unit.setup_from_data(unit_id, hero_id, hero_defs[hero_id], side, pos)
		unit.entry_seq = next_entry_seq()
		if not board.place(unit_id, pos):
			return false

		var player = PlayerStateScript.new()
		player.setup(side, hero_id, unit_id)
		_apply_board_piece_cap(player, match_data)
		player.add_unit(unit)
		players[side] = player

	return true


## 读取 board_piece_cap：初始普通棋子上限 + 备战席解锁顺序/费用。
## 未配置时保留 PlayerState 默认（7；[6,2,7,3]；2/4/8/16）。
static func _apply_board_piece_cap(player, match_data: Dictionary) -> void:
	var config = match_data.get("board_piece_cap", {})
	if typeof(config) != TYPE_DICTIONARY or config.is_empty():
		return
	var base := int(config.get("base", 7))
	var order = config.get("bench_unlock_order", [6, 2, 7, 3])
	var costs = config.get("bench_unlock_costs", [2, 4, 8, 16])
	if typeof(order) != TYPE_ARRAY or typeof(costs) != TYPE_ARRAY:
		return
	player.configure_board_cap(base, order, costs)


func get_player(side: String):
	return players.get(side, null)


func get_units() -> Array:
	var result: Array = []
	for side in players:
		var player = players[side]
		if player == null:
			continue
		for unit in player.board_units():
			result.append(unit)
	return result


## 分配下一个稳定的入场序号（英雄 / 购买 / 部署 / 三合生成 / 沙盒）。
func next_entry_seq() -> int:
	entry_seq_counter += 1
	return entry_seq_counter


## 按炉石式入场顺序返回棋盘单位（可限定 side；空字符串 = 双方）。
## entry_seq 相同（旧测试手工构造）时按 battle_unit_id 稳定排序。
func units_by_entry(side := "") -> Array:
	var result: Array = []
	for unit in get_units():
		if unit == null:
			continue
		if side != "" and str(unit.side) != side:
			continue
		result.append(unit)
	result.sort_custom(func(a, b) -> bool:
		var sa := int(a.entry_seq)
		var sb := int(b.entry_seq)
		if sa != sb:
			return sa < sb
		return str(a.battle_unit_id) < str(b.battle_unit_id)
	)
	return result


func find_unit(unit_id: String):
	for side in players:
		var player = players[side]
		if player == null:
			continue
		var unit = player.get_unit(unit_id)
		if unit != null:
			return unit
	return null


## 某单位离场/死亡/被三合后，清除所有以它为目标的火眼金睛标记（含挂起原身）。
func clear_marks_targeting(unit_id: String) -> void:
	if unit_id == "":
		return
	for side in players:
		var player = players[side]
		if player == null:
			continue
		for unit in player.units.values():
			if unit != null and unit.mark_target_id() == unit_id:
				unit.clear_mark(true)
			elif unit != null:
				# 挂起的标记在当前形态下不生效，也要按 payload 清理。
				for effect in unit.timed_effects:
					if str(effect.get("kind", "")) != "mark":
						continue
					if str(effect.get("payload", {}).get("target_id", "")) == unit_id:
						unit.remove_timed_effect_by_id(int(effect.get("id", -1)))
						break


func is_match_over() -> bool:
	return winner != "" or phase == "MATCH_END"


## 单机沙盒：只有这个模式接受破解棋子库/自由摆放命令。
func is_sandbox() -> bool:
	return match_mode == "sandbox"


func is_pending_merge() -> bool:
	return not pending_merge.is_empty() or not pending_merge_queue.is_empty()


## 待放置三合总数：head + 队列（head 为空时队列天然为空）。
func pending_merge_count() -> int:
	return (0 if pending_merge.is_empty() else 1) + pending_merge_queue.size()


func pending_merge_side() -> String:
	return str(pending_merge.get("side", ""))


func is_pending_chest() -> bool:
	return not pending_chest.is_empty()


func pending_chest_side() -> String:
	return str(pending_chest.get("side", ""))


func pending_chest_index() -> int:
	return int(pending_chest.get("index", -1))


func get_hero(side: String):
	var player = get_player(side)
	if player == null:
		return null
	return player.get_hero()


func set_hero_dead(side: String) -> void:
	hero_dead[side] = true


func both_heroes_alive() -> bool:
	return not bool(hero_dead.get("player", false)) and not bool(hero_dead.get("enemy", false))


func check_hero_winner() -> String:
	var player_dead := bool(hero_dead.get("player", false))
	var enemy_dead := bool(hero_dead.get("enemy", false))
	if player_dead and enemy_dead:
		return "draw"
	if player_dead:
		return "enemy"
	if enemy_dead:
		return "player"
	return ""


func deployment_rows(side: String) -> Vector2i:
	return deployment.get(side, Vector2i(6, 7) if side == "player" else Vector2i(0, 1))


## 格子是否在该方的友方区域（部署区）内。
func is_friendly_cell(side: String, cell: Vector2i) -> bool:
	if board == null or not board.is_inside(cell):
		return false
	var rows := deployment_rows(side)
	return cell.y >= rows.x and cell.y <= rows.y


## 该方友方区域内所有格子。
func friendly_cells(side: String) -> Array:
	var cells: Array = []
	if board == null:
		return cells
	var rows := deployment_rows(side)
	for row in range(rows.x, rows.y + 1):
		for col in board.cols:
			cells.append(Vector2i(col, row))
	return cells
