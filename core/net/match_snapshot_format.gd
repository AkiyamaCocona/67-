extends RefCounted

## 联机快照的共享格式常量与极小工具；不碰节点/RPC/文件。
## 捕获、校验、应用三个模块都从这里取同一份格式定义。

const FORMAT_VERSION := 36
## format 36 对 35 缺省兼容：旧快照（format 35）仍可通过校验并 apply。
## 本版新增顶层公开全量累积 divine_shield_seq / divine_shield_events
## （峰哥「援盾」破盾回盾，恰好 8 字段，seq == events.size()、上限 4096、格 0..7）；
## 破盾与获盾均为公开结算结果、无新隐藏信息；无新命令 / 无新同步 signal / 无随机；
## 旧 35 缺这些字段按 0 / [] 回落并清残留（叶子常量与读写见
## match_snapshot_format_feng_ge.gd；校验 / 捕获 / 应用见 match_snapshot_*_feng_ge.gd）。
## 旧 34 及更早被拒。
## format 35（旧）：turn_start_seq/turn_start_events（13 字段）、heal_seq/heal_events（11 字段）、
## players[].temp_turn_gold、units[].free_ability_used（叶子 match_snapshot_*_dancha.gd）。
## 本版新增顶层公开全量累积 turn_start_seq/turn_start_events（回合开始被动 self_damage_gold，
## 恰好 13 字段）与 heal_seq/heal_events（主动治疗 heal_unit，恰好 11 字段）、
## players[].temp_turn_gold（本回合临时金币，可选 int 0..999）、
## units[].free_ability_used（免费技能本回合已用记录，可选 ability_id -> true）；
## 公开信息、无新命令 / 无新 signal / 无新隐藏信息；旧 34 缺这些字段按 0 / [] 回落并清残留
## （叶子常量与读写见 match_snapshot_format_dancha.gd；校验 / 捕获 / 应用见
## match_snapshot_*_dancha.gd）。旧 33 及更早被拒。
## format 34（旧）：summon_seq/summon_events（贝宁「唤犀」召唤事件，8 字段，全量累积、
## seq == events.size()、上限 4096）与 pending_merge_queue（三合排队，形状同 pending_merge、
## 上限 32，叶子 match_snapshot_*_xiyu.gd）。
## format 33（更早）：players[].gold_cap_bonus（肾王被动永久金币上限加成）。
## format 32（更早）：misdirect_seq/misdirect_events、confusion_seq/confusion_events、
## dodge_seq/dodge_events、players[].confusion_turns、units/bench/pending_merge 的 limited_used
## （小雪：误打误撞 / 雪中迷途 / 闪避，全量累积、seq == events.size()，公开事件无隐藏信息）。
const ACCEPTED_FORMATS := [35, 36]
## players[].gold_cap_bonus 上限（防御性校验 / clamp；正常对局远低于此）。
const GOLD_CAP_BONUS_MAX := 999
const SIDES := ["player", "enemy"]
const PHASES := ["TURN_START", "TURN_ACTIONS", "TURN_END", "ROUND_END", "MATCH_END"]
const WINNERS := ["", "player", "enemy", "draw"]
## 独立行动额度类别（三头六臂等 action_quota 强化）；顺序固定，快照只公开这些键。
const ACTION_QUOTA_CATEGORIES := ["move", "attack", "action_skill"]
## 定身术公开事件类型（cast / expired / cleared，均为公开信息，无隐藏信息）。
const IMMOBILIZE_EVENT_TYPES := [
	"immobilize_cast", "immobilize_expired", "immobilize_cleared"
]
## 救命毫毛三态（公开；无技能 = none）。格式 23 新增，均非隐藏信息。
const HAOMAO_STATES := ["none", "valid", "invalid", "spent"]
## 救命毫毛公开事件类型（救回 = 致命拦截 → 移到备战席 → 满血）。
const HAOMAO_EVENT_TYPES := ["haomao_rescue"]
## 状态印章容器公开键（金刚不坏「金」/ 定身术「定」，固定顺序 ding < jin）。
const STATUS_SEAL_KEYS := ["ding", "jin"]
## 法天象地公开事件类型（cast / revert / move；均为公开信息，无隐藏信息）。
const FATIAN_EVENT_TYPES := ["fatian_cast", "fatian_revert", "fatian_move"]
## 法天象地公开字段（units[].fatian 与 board_cells[] 条目共用）。
const FATIAN_STATE_FIELDS := ["active", "center", "mult", "footprint_radius", "attack_radius"]
const BOARD_CELL_FIELDS := ["col", "row", "unit_id", "fatian"]
## 攻击公开事件（format 27）：每条 {attacker_id, target_id, target_cell:{col,row}}；
## 均为公开信息（棋盘坐标 / 单位 id），无隐藏信息。字段表由 capture/validate/apply 共用。
const ATTACK_STRING_FIELDS := ["attacker_id", "target_id"]
const ATTACK_CELL_FIELD := "target_cell"
## 攻击事件在 MatchState 上的存储键（set_meta/get_meta，与 AttackRules 同字面值）。
const ATTACK_EVENTS_META := "attack_events"
const ATTACK_SEQ_META := "attack_seq"
## 身外化身公开事件（format 28）：召唤 / 移动 / 自动攻击 / 消散，均为公开棋盘信息，无隐藏信息。
const SHENWAI_EVENT_TYPES := [
	"shenwai_summon", "shenwai_move", "shenwai_attack", "shenwai_dispel"
]
## 身外化身分身并入 units[]：施法者 unit_id（string）与召唤时己方回合序号（int）两个可选公开字段。
const SHENWAI_UNIT_STRING_FIELDS := ["shenwai_caster_id"]
const SHENWAI_UNIT_NUMERIC_FIELDS := ["shenwai_born_turn"]
## 身外化身事件在 MatchState 上的存储键（set_meta/get_meta；与 ShenwaiRules 同一套字面值）。
## 核心若把 shenwai_seq / shenwai_events 暴露成真实属性，读写函数优先用属性、否则回落到 meta。
const SHENWAI_EVENTS_META := "shenwai_events"
const SHENWAI_SEQ_META := "shenwai_seq"
## 身外化身事件格子的 8×8 棋盘坐标上界（含 0）；越界格在校验层拒绝。
const SHENWAI_CELL_MAX := 7
## 卵神抛硬币公开事件（format 29）：coin_flip_out / coin_flip_in 两种类型。
## 随机只由房主独立 coin_flip_rng 决定；事件只记公开结算结果（正反面 / 倍率 /
## 前后伤害 / 公开棋盘格），全部公开、无隐藏信息。
const COINFLIP_EVENT_TYPES := ["coin_flip_out", "coin_flip_in"]
const COINFLIP_RESULTS := ["heads", "tails"]
const COINFLIP_STRING_FIELDS := ["caster_id", "source_id", "target_id", "result"]
const COINFLIP_NUMERIC_FIELDS := [
	"multiplier_num", "multiplier_den", "damage_before", "damage_after"
]
const COINFLIP_CELL_FIELD := "cell"
const COINFLIP_EVENT_FIELDS := (
	COINFLIP_STRING_FIELDS + COINFLIP_NUMERIC_FIELDS + [COINFLIP_CELL_FIELD]
)
## 卵神抛硬币事件在 MatchState 上的存储键（set_meta/get_meta；与核心规则同一字面值）。
## 核心若暴露真实属性，读写函数优先用属性、否则回落到 meta。
const COINFLIP_EVENTS_META := "coinflip_events"
const COINFLIP_SEQ_META := "coinflip_seq"
## 抛硬币事件格子的 8×8 棋盘坐标上界（含 0）；越界格在校验层拒绝。
const COINFLIP_CELL_MAX := 7
## 反击（通用关键词 counterattack，format 30）公开事件：每条恰好 12 个公开字段。
## 触发来源 trigger ∈ attack/skill/thorns；全量累积、seq == events.size()；
## 均为公开结算结果（棋盘坐标 / 单位 id / 数值），无新隐藏信息、不执行规则。
const COUNTERATTACK_EVENT_TYPES := ["counterattack"]
const COUNTERATTACK_TRIGGERS := ["attack", "skill", "thorns"]
const COUNTERATTACK_STRING_FIELDS := ["attacker_id", "target_id", "trigger"]
const COUNTERATTACK_NUMERIC_FIELDS := ["damage", "hp_lost", "target_hp", "reflected"]
const COUNTERATTACK_BOOL_FIELDS := ["blocked", "ranged"]
const COUNTERATTACK_CELL_FIELDS := ["cell", "target_cell"]
const COUNTERATTACK_EVENT_FIELDS := (
	["type"] + COUNTERATTACK_STRING_FIELDS + COUNTERATTACK_NUMERIC_FIELDS
	+ COUNTERATTACK_BOOL_FIELDS + COUNTERATTACK_CELL_FIELDS
)
## 反击事件在 MatchState 上的存储键（属性优先、meta 兜底，仿 coinflip_*）。
const COUNTERATTACK_EVENTS_META := "counterattack_events"
const COUNTERATTACK_SEQ_META := "counterattack_seq"
## 反击事件全量累积上限（防御性；正常对局远低于此，挡住恶意超长数组）。
const COUNTERATTACK_EVENTS_MAX := 4096
## 反击事件格子的 8×8 棋盘坐标上界（含 0）；越界格在校验层拒绝。
const COUNTERATTACK_CELL_MAX := 7
## 安检墙（保安 2★/3★ 主动技能「安检」，format 31）公开状态与事件：
## - walls[] 每条恰好 6 个公开字段；cells 为 [{col,row}...]（1..WALL_CELLS_MAX=5，
##   同一 row 连续；2★ 1..3 / 3★ 1..5，墙已生成后按墙自身 cells/hp/max_hp 为准）。
## - wall_events[] 全量累积、wall_seq == events.size()；spawn 7 字段 / damaged 11 字段 /
##   destroyed 5 字段；全部公开棋盘信息，无隐藏信息、无随机。
## - 3★ 1×5 / 每格 60（满 300）只扩大 cells 长度上限，format 版本仍 31、字段/事件结构不变。
const WALL_FIELDS := ["wall_id", "owner_id", "owner_side", "cells", "hp", "max_hp"]
const WALL_EVENT_TYPES := ["spawn", "damaged", "destroyed"]
const WALL_EVENT_FIELDS := {
	"spawn": ["type", "wall_id", "owner_id", "owner_side", "cells", "hp", "max_hp"],
	"damaged": [
		"type", "wall_id", "owner_id", "owner_side", "attacker_id",
		"target_cell", "cells", "damage", "hp", "max_hp", "ranged",
	],
	"destroyed": ["type", "wall_id", "owner_id", "owner_side", "cells"],
}
const WALLS_MAX := 128
const WALL_EVENTS_MAX := 4096
const WALL_ID_MAX_LEN := 32
const WALL_MAX_HP := 99999
const WALL_CELL_MAX := 7
## 墙格数上限（validate 用）：2★ 1..3 / 3★ 1..5；单格 30/60 → 满血最高 300（≤ WALL_MAX_HP）。
const WALL_CELLS_MAX := 5
## 安检墙事件存储键（MatchState 已有同名真实属性；属性优先、meta 兜底，仿 counterattack_*）。
const WALL_EVENTS_META := "wall_events"
const WALL_SEQ_META := "wall_seq"
## 荆棘公开事件字段分组（校验器从这里取，避免字段表漂移）。
const THORNS_STRING_FIELDS := ["source_id", "target_id"]
const THORNS_NUMERIC_FIELDS := ["value", "damage", "hp_lost"]
const THORNS_BOOL_FIELDS := ["jingang_halved", "blocked"]
const THORNS_CELL_FIELD := "cell"
const THORNS_EVENT_FIELDS := (
	THORNS_STRING_FIELDS + THORNS_NUMERIC_FIELDS
	+ THORNS_BOOL_FIELDS + [THORNS_CELL_FIELD]
)
const UNIT_NUMERIC_FIELDS := [
	"hp", "max_hp", "atk", "mov", "rng", "rarity", "star", "stealth", "mark_turns",
	"attacks_made"
]
const UNIT_FLOAT_FIELDS := [
	"damage_bonus",
	"damage_reduction",
	"damage_taken_multiplier",
	"crit_chance",
	"crit_multiplier",
]


## 只保留非空字符串项；非数组返回空数组。
static func string_array(value: Variant) -> Array:
	var out: Array = []
	if typeof(value) != TYPE_ARRAY:
		return out
	for item in value:
		var text := str(item)
		if text != "":
			out.append(text)
	return out


## 攻击公开事件镜像读写（逻辑层存在 MatchState 的 meta 上；与 AttackRules 同一套键）。
## 缺省 / 非法形状回落空事件 / seq 0，兼容 format 26 及更早快照。
static func attack_events_of(state) -> Array:
	if state == null:
		return []
	var value = state.get_meta(ATTACK_EVENTS_META, [])
	return value if value is Array else []


static func attack_seq_of(state) -> int:
	if state == null:
		return 0
	return maxi(0, int(state.get_meta(ATTACK_SEQ_META, 0)))


static func set_attack_events(state, seq: int, events: Array) -> void:
	if state == null:
		return
	state.set_meta(ATTACK_EVENTS_META, events.duplicate(true))
	state.set_meta(ATTACK_SEQ_META, maxi(0, seq))


## 身外化身公开事件镜像读写：核心可能用真实属性或 meta 存同一份数据，两种都认。
## 缺省 / 非法形状回落空事件 / seq 0，兼容 format 27 及更早快照。
static func shenwai_events_of(state) -> Array:
	if state == null:
		return []
	var value = null
	if "shenwai_events" in state:
		value = state.get("shenwai_events")
	else:
		value = state.get_meta(SHENWAI_EVENTS_META, [])
	return value if value is Array else []


static func shenwai_seq_of(state) -> int:
	if state == null:
		return 0
	var value = null
	if "shenwai_seq" in state:
		value = state.get("shenwai_seq")
	else:
		value = state.get_meta(SHENWAI_SEQ_META, 0)
	if value == null:
		return 0
	return maxi(0, int(value))


static func set_shenwai_events(state, seq: int, events: Array) -> void:
	if state == null:
		return
	var copy := events.duplicate(true)
	var safe_seq := maxi(0, seq)
	# 真实属性存在时写属性（客机镜像 UI 直接读），meta 同时写保证跨层一致。
	if "shenwai_events" in state:
		state.set("shenwai_events", copy)
	if "shenwai_seq" in state:
		state.set("shenwai_seq", safe_seq)
	state.set_meta(SHENWAI_EVENTS_META, copy)
	state.set_meta(SHENWAI_SEQ_META, safe_seq)


## 卵神抛硬币公开事件镜像读写：核心可能用真实属性或 meta 存同一份数据，两种都认。
## 缺省 / 非法形状回落空事件 / seq 0，兼容 format 28 及更早快照。
static func coinflip_events_of(state) -> Array:
	if state == null:
		return []
	var value = null
	if "coinflip_events" in state:
		value = state.get("coinflip_events")
	else:
		value = state.get_meta(COINFLIP_EVENTS_META, [])
	return value if value is Array else []


static func coinflip_seq_of(state) -> int:
	if state == null:
		return 0
	var value = null
	if "coinflip_seq" in state:
		value = state.get("coinflip_seq")
	else:
		value = state.get_meta(COINFLIP_SEQ_META, 0)
	if value == null:
		return 0
	return maxi(0, int(value))


static func set_coinflip_events(state, seq: int, events: Array) -> void:
	if state == null:
		return
	var copy := events.duplicate(true)
	var safe_seq := maxi(0, seq)
	# 真实属性存在时写属性（房主 / 客机镜像 UI 直接读），meta 同时写保证跨层一致。
	if "coinflip_events" in state:
		state.set("coinflip_events", copy)
	if "coinflip_seq" in state:
		state.set("coinflip_seq", safe_seq)
	state.set_meta(COINFLIP_EVENTS_META, copy)
	state.set_meta(COINFLIP_SEQ_META, safe_seq)


## 反击公开事件镜像读写：核心可能用真实属性或 meta 存同一份数据，两种都认。
## 缺省 / 非法形状回落空事件 / seq 0，兼容 format 29 及更早快照。
static func counterattack_events_of(state) -> Array:
	if state == null:
		return []
	var value = null
	if typeof(state) == TYPE_DICTIONARY:
		value = (state as Dictionary).get("counterattack_events", [])
	elif "counterattack_events" in state:
		value = state.get("counterattack_events")
	else:
		value = state.get_meta(COUNTERATTACK_EVENTS_META, [])
	return value if value is Array else []


static func counterattack_seq_of(state) -> int:
	if state == null:
		return 0
	var value = null
	if typeof(state) == TYPE_DICTIONARY:
		value = (state as Dictionary).get("counterattack_seq", 0)
	elif "counterattack_seq" in state:
		value = state.get("counterattack_seq")
	else:
		value = state.get_meta(COUNTERATTACK_SEQ_META, 0)
	if value == null:
		return 0
	return maxi(0, int(value))


static func set_counterattack_events(state, seq: int, events: Array) -> void:
	if state == null:
		return
	var copy := events.duplicate(true)
	var safe_seq := maxi(0, seq)
	if typeof(state) == TYPE_DICTIONARY:
		(state as Dictionary)["counterattack_events"] = copy
		(state as Dictionary)["counterattack_seq"] = safe_seq
		return
	# 真实属性存在时写属性（房主 / 客机镜像 UI 直接读），meta 同时写保证跨层一致。
	if "counterattack_events" in state:
		state.set("counterattack_events", copy)
	if "counterattack_seq" in state:
		state.set("counterattack_seq", safe_seq)
	state.set_meta(COUNTERATTACK_EVENTS_META, copy)
	state.set_meta(COUNTERATTACK_SEQ_META, safe_seq)


## 安检墙公开事件镜像读写：MatchState 有真实属性 wall_events / wall_seq，
## 属性优先、meta 兜底（客机镜像 / 单元测试替身两种都认）；缺省回落空事件 / seq 0。
static func wall_events_of(state) -> Array:
	if state == null:
		return []
	var value = null
	if typeof(state) == TYPE_DICTIONARY:
		value = (state as Dictionary).get("wall_events", [])
	elif "wall_events" in state:
		value = state.get("wall_events")
	else:
		value = state.get_meta(WALL_EVENTS_META, [])
	return value if value is Array else []


static func wall_seq_of(state) -> int:
	if state == null:
		return 0
	var value = null
	if typeof(state) == TYPE_DICTIONARY:
		value = (state as Dictionary).get("wall_seq", 0)
	elif "wall_seq" in state:
		value = state.get("wall_seq")
	else:
		value = state.get_meta(WALL_SEQ_META, 0)
	if value == null:
		return 0
	return maxi(0, int(value))


## 写入墙事件镜像：真实属性存在时写属性（客机镜像 UI 直接读），meta 同时写保证跨层一致。
static func set_wall_events(state, seq: int, events: Array) -> void:
	if state == null:
		return
	var copy := events.duplicate(true)
	var safe_seq := maxi(0, seq)
	if typeof(state) == TYPE_DICTIONARY:
		(state as Dictionary)["wall_events"] = copy
		(state as Dictionary)["wall_seq"] = safe_seq
		return
	if "wall_events" in state:
		state.set("wall_events", copy)
	if "wall_seq" in state:
		state.set("wall_seq", safe_seq)
	state.set_meta(WALL_EVENTS_META, copy)
	state.set_meta(WALL_SEQ_META, safe_seq)


## 墙 id（"wall_<n>"）的递增序号：按公开 walls[].wall_id 取最大数字后缀 + 1；
## 解析失败 / 无墙返回 1（客机不生成墙，仅保持与房主一致的镜像字段）。
static func next_wall_serial(walls: Array) -> int:
	var max_serial := 0
	for raw in walls:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var wall_id := str((raw as Dictionary).get("wall_id", ""))
		if not wall_id.begins_with("wall_"):
			continue
		var suffix := wall_id.substr(5)
		if suffix == "" or not suffix.is_valid_int():
			continue
		max_serial = maxi(max_serial, int(suffix))
	return max_serial + 1


## 分身身份字段读写：核心 BattleUnit 暴露真实属性时走属性，否则退回 meta，
## 兼容核心尚未落地属性的阶段（客机镜像/测试不报错，最终仍以真实属性为准）。
static func shenwai_unit_field_of(unit, field: String) -> Variant:
	if unit == null:
		return null
	if field in unit:
		return unit.get(field)
	return unit.get_meta(field, null)


static func set_shenwai_unit_field(unit, field: String, value: Variant) -> void:
	if unit == null:
		return
	if field in unit:
		unit.set(field, value)
	else:
		unit.set_meta(field, value)
