extends RefCounted

## 操作守卫矩阵（纯逻辑）：统一判断「当前这条命令/交互能不能发起」。
##
## 只做提前拦截，减少无效命令与 UI 闪动；最终权威仍是 MatchDirector + core/rules。
## 不使用 Node / Time / OS / 文件，可在单测里直接构造。
##
## 约定：check() 返回 "" 表示允许；否则返回错误码字符串。
## side 由调用方给出：单机/热座传 active_side，联机传 local_side（客机）或 active_side（房主）。

const MatchFlowScript := preload("res://core/rules/match_flow.gd")

const CMD_INTERACT := "interact"
const CMD_MOVE := "move_unit"
const CMD_ATTACK := "attack_unit"
const CMD_ATTACK_WALL := "attack_wall"
const CMD_USE_ABILITY := "use_ability"
const CMD_USE_CLOUD := "use_cloud"
const CMD_USE_ENHANCEMENT := "use_enhancement"
const CMD_END_TURN := "end_turn"
const CMD_UPGRADE := "upgrade_shop"
const CMD_REFRESH := "refresh_shop"
const CMD_LOCK := "set_shop_lock"
const CMD_BUY := "buy_piece"
const CMD_DEPLOY := "deploy_piece"
const CMD_MOVE_BENCH := "move_bench"
const CMD_SWAP_BENCH := "swap_bench"
const CMD_SELL_UNIT := "sell_unit"
const CMD_SELL_BENCH := "sell_bench"
const CMD_UNLOCK_BENCH := "unlock_bench_slot"
const CMD_PLACE_MERGED := "place_merged_piece"
const CMD_OPEN_CHEST := "open_chest"
const CMD_CHOOSE_CHEST := "choose_chest_reward"
const CMD_REMATCH := "rematch"

const ERR_NO_MATCH := "ERR_NO_MATCH"
const ERR_MATCH_OVER := "ERR_MATCH_OVER"
const ERR_PHASE := "ERR_PHASE"
const ERR_NOT_YOUR_TURN := "ERR_NOT_YOUR_TURN"
const ERR_PENDING_MERGE := "ERR_PENDING_MERGE"
const ERR_PENDING_CHEST := "ERR_PENDING_CHEST"
const ERR_UNKNOWN_COMMAND := "ERR_UNKNOWN_COMMAND"

const _COMMANDS := [
	CMD_INTERACT,
	CMD_MOVE,
	CMD_ATTACK,
	CMD_ATTACK_WALL,
	CMD_USE_ABILITY,
	CMD_USE_CLOUD,
	CMD_USE_ENHANCEMENT,
	CMD_END_TURN,
	CMD_UPGRADE,
	CMD_REFRESH,
	CMD_LOCK,
	CMD_BUY,
	CMD_DEPLOY,
	CMD_MOVE_BENCH,
	CMD_SWAP_BENCH,
	CMD_SELL_UNIT,
	CMD_SELL_BENCH,
	CMD_UNLOCK_BENCH,
	CMD_PLACE_MERGED,
	CMD_OPEN_CHEST,
	CMD_CHOOSE_CHEST,
	CMD_REMATCH,
]


## 返回 "" 表示允许；否则返回错误码。
## arg 用于带下标的命令：开箱/选奖励传宝箱格索引。
static func check(state, side: String, command: String, arg := -1) -> String:
	if state == null:
		return ERR_NO_MATCH
	if not _COMMANDS.has(command):
		return ERR_UNKNOWN_COMMAND

	# 重赛是唯一「匹配结束后才允许」的命令。
	if command == CMD_REMATCH:
		return "" if state.is_match_over() else ERR_MATCH_OVER

	if state.is_match_over():
		return ERR_MATCH_OVER
	if state.phase != MatchFlowScript.PHASE_TURN_ACTIONS:
		return ERR_PHASE
	if side != state.active_side:
		return ERR_NOT_YOUR_TURN

	# 三合待放置：只接受落点，且必须是待放置方。
	if state.is_pending_merge():
		if command != CMD_PLACE_MERGED:
			return ERR_PENDING_MERGE
		if str(state.pending_merge.get("side", "")) != side:
			return ERR_NOT_YOUR_TURN
		return ""

	# 宝箱待选择：只接受选奖励；同箱重开只用于 UI，不发命令。
	if state.is_pending_chest():
		if command == CMD_CHOOSE_CHEST:
			if state.pending_chest_side() != side:
				return ERR_NOT_YOUR_TURN
			if int(arg) != state.pending_chest_index():
				return ERR_PENDING_CHEST
			return ""
		if command == CMD_OPEN_CHEST and int(arg) == state.pending_chest_index():
			return ""
		return ERR_PENDING_CHEST

	# 没有待处理状态时，这两个命令没有意义。
	if command == CMD_PLACE_MERGED or command == CMD_CHOOSE_CHEST:
		return ERR_PENDING_MERGE if command == CMD_PLACE_MERGED else ERR_PENDING_CHEST

	return ""
