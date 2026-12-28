class_name BattleUnit
extends RefCounted

## 战斗单位的运行时模型。纯数据，不依赖场景树。
## 英雄的 hp/max_hp 是点数（默认 30）；普通单位是普通 HP。

const KeywordRulesScript := preload("res://core/rules/keyword_rules.gd")
## 救命毫毛的纯数据判定（unit_id 绑定 / 三态 / 致命拦截标记）；模型层只存数据、不依赖规则层。
const HaomaoRulesDataScript := preload("res://core/rules/haomao_rules_data.gd")
## 状态印章登记（纯逻辑）：形态覆盖时合并复制来的印章，不重置真实 unit 的序号。
const StatusSealRulesScript := preload("res://core/rules/status_seal_rules.gd")
## 法天象地形态层纯数据（×5 临时放大器 / 当前血 N10 比例回写 / 形态字段）。
## 模型层只存数据、数值换算交给叶子，避免继续膨胀本文件。
const FatianRulesDataScript := preload("res://core/rules/fatian_rules_data.gd")
## 星级解锁技能解析（ability_unlocks；叶子模块，旧数据无字段行为不变）。
const AbilityUnlockRulesScript := preload("res://core/rules/ability_unlock_rules.gd")

var battle_unit_id := ""
var def_id := ""
var side := ""
var faction := ""
var is_hero := false
## 是否可被七十二变复制（读 data/pieces flags.copyable，缺省 true）。
## 身外化身分身等临时召唤物为 false，不可作七十二变目标。
var copyable := true
var pos := Vector2i.ZERO

var hp := 0
var max_hp := 0
var atk := 0
var mov := 0
var rng := 1
var rarity := 1
var star := 1  # 三合一级别 1–3；不影响 rarity/英雄伤害
## 永久属性增益（未来 buff 在这里累加）：{"hp": +N, "atk": +N, ...}。
var bonuses: Dictionary = {}
## 主动技能的永久伤害加值：ability_id -> +N（如玉鸣每次「恰好击杀」+1）。
## 与属性 bonuses 分开，避免被三合/属性计算误读；随单位快照公开同步。
var ability_bonuses: Dictionary = {}
var attack_pattern := "orthogonal"
var move_pattern := "orthogonal"
var damage_bonus := 0.0
var damage_reduction := 0.0
var damage_taken_multiplier := 1.0
var crit_chance := 0.0
var crit_multiplier := 1.5

var tags: Array[String] = []
## 通用词条 id（如先攻 "first_strike"）；规则效果由 KeywordRules 解释。
var traits: Array[String] = []
## 词条层数/数值：id -> N（荆棘 = 数值，其余默认 1）。
## 与 traits 保持同步：traits 有 id 时这里至少 1。
var keyword_stacks: Dictionary = {}
## 本回合已经普攻了几次（风怒最多 2 次）。
var attacks_made_this_turn := 0
## 本回合是否移动过；供「可移动+普攻」类棋子的额外攻击判定。
var moved_this_turn := false
## 独立行动额度类别（如三头六臂：move / attack / action_skill 各自每回合 1 次）。
## 由强化数据 effect `action_quota` 经 EnhancementRules.apply_traits 写入；
## 空字典 = 沿用默认“每回合一种行动”。不被 begin_turn 清除（随强化/形态保留）。
var action_quotas: Dictionary = {}
## 本回合是否已使用过「消耗行动的主动技能」（每回合开始重置）。
var action_skill_used_this_turn := false
## 该棋子是否允许「移动后仍可普攻」（数据开关，默认关闭）。
var move_then_attack := false
## HP 已降到 0 以下、但本批次尚未统一死亡检查；吸血可以把它救回来。
var pending_death := false
var abilities: Array[String] = []
## 筋斗云获得的强化（技能 id，已去重）。
var enhancements: Array[String] = []
## 已装备宝器 id（宝器数据见 data/treasures/）；空字符串 = 未装备。
## 七十二变变身期间原宝器挂起、不复制目标宝器（snapshot_form 不含此字段）。
var treasure_id := ""
## 需要绑定原持有者的强化：技能 id -> origin unit_id（救命毫毛用）。
## 原持有者绑定按 unit_id；救回备战席保留原 unit_id，绑定不断。
var enhancement_origins: Dictionary = {}
## 救命毫毛是否已触发过（一次性、永久已失效）。
var haomao_spent := false
## 本批次致命伤害已被救命毫毛抹掉、等待 MatchFlow.resolve_deaths 前的救回处理。
var haomao_rescue_pending := false
var haomao_rescue_from_cell := Vector2i.ZERO
## 状态印章容器（金刚不坏「金」/ 定身术「定」）：key -> 登记序号（单调递增）。
## 只存数据；登记/注销/排序由 StatusSealRules 负责。顺序表跟真实 unit_id，
## 不进七十二变形态快照（不因变身重置）。公开随快照 units[].status_seal_order 同步。
var status_seal_order: Dictionary = {}
## 印章序号分配器（单调递增，内部字段；不单独进快照，恢复时按 order 最大值对齐）。
var status_seal_seq := 0

## 法天象地形态（猴哥 3★，2026-12-19 定稿）：
## fatian_active 为是否处于 3×3 放大形态；中心格恒为 pos。
## fatian_form 存底层面板/当前血与放大系数（{center, mult, base_atk, base_max_hp,
## base_hp, saved_quotas, footprint_radius, attack_radius, move_radius}），供撤层整数回退
## 与快照公开 units[].fatian；客机镜像只读、不本地执行规则。
var fatian_active := false
var fatian_form: Dictionary = {}

## 身外化身分身绑定（猴哥 3★，2026-12-20）：施法猴哥 unit_id 与召唤时的己方回合序号。
## 普通单位缺省 "" / 0；随快照 units[] 公开（format 28），客机只读用于「分」印表现。
var shenwai_caster_id := ""
var shenwai_born_turn := 0

var alive := true
var has_acted_this_turn := false
var entered_board_this_turn := false
var summoned_this_turn := false
## 筋斗云本回合是否已用（每回合 1 次；不消耗行动，独立于 has_acted）。
var cloud_used_this_turn := false
## 火眼金睛本回合是否已用（不消耗行动，但每个己方回合最多 1 次）。
var huoyan_used_this_turn := false
## 入场序号（炉石式回合结束结算顺序）；创建/部署/三合生成时分配，移动/变身/变回不变。
var entry_seq := 0
## 通用持续效果表（2026-12-15 统一计时）：
## [{id, kind, owner_side, remaining_turns, suspended, payload}]
## kind: "stealth" / "mark" / "transform"；owner_side 为效果拥有者方。
## 只在该效果拥有者的对手回合结束时扣 1（见 DurationRules）。
var timed_effects: Array[Dictionary] = []
var _timed_effect_serial := 0


func setup_from_data(
	p_battle_unit_id: String,
	p_def_id: String,
	data: Dictionary,
	p_side: String,
	p_pos: Vector2i,
	p_star := 1,
	p_bonuses: Dictionary = {}
) -> void:
	battle_unit_id = p_battle_unit_id
	def_id = p_def_id
	side = p_side
	pos = p_pos
	is_hero = bool(data.get("is_hero", false))
	var flags_raw = data.get("flags", {})
	var flags: Dictionary = flags_raw if typeof(flags_raw) == TYPE_DICTIONARY else {}
	copyable = bool(flags.get("copyable", true))
	faction = str(data.get("faction", ""))
	rarity = int(data.get("rarity", 1))
	star = clampi(int(p_star), 1, 3)
	bonuses = p_bonuses.duplicate(true) if typeof(p_bonuses) == TYPE_DICTIONARY else {}
	ability_bonuses = {}
	enhancements = []
	treasure_id = ""
	enhancement_origins = {}
	haomao_spent = false
	haomao_rescue_pending = false
	haomao_rescue_from_cell = Vector2i.ZERO
	status_seal_order = {}
	status_seal_seq = 0
	fatian_active = false
	fatian_form = {}
	shenwai_caster_id = ""
	shenwai_born_turn = 0
	attack_pattern = str(data.get("attack_pattern", "orthogonal"))
	move_pattern = str(data.get("move_pattern", "orthogonal"))
	damage_bonus = float(data.get("damage_bonus", 0.0))
	damage_reduction = float(data.get("damage_reduction", 0.0))
	damage_taken_multiplier = float(data.get("damage_taken_multiplier", 1.0))
	crit_chance = float(data.get("crit_chance", 0.0))
	crit_multiplier = float(data.get("crit_multiplier", 1.5))

	var stats: Dictionary = data.get("stats", {})
	max_hp = int(stats.get("hp", 1))
	hp = max_hp
	atk = int(stats.get("atk", 0))
	mov = maxi(0, int(stats.get("mov", 0)))
	rng = maxi(1, int(stats.get("rng", 1)))

	tags = _to_string_array(data.get("tags", []))
	traits = _to_string_array(data.get("traits", []))
	# 技能列表按当前星级解析：基础 abilities + min_star <= star 的 ability_unlocks。
	abilities = AbilityUnlockRulesScript.abilities_for_star(data, star)
	move_then_attack = bool(data.get("move_then_attack", false))

	keyword_stacks.clear()
	# 固有词条数值：keyword_values 打底，keyword_values_by_star 按当前星级覆盖（如减伤 2/4/6）。
	var resolved_keywords: Dictionary = KeywordRulesScript.innate_keywords(data, star)
	for trait_id in traits:
		keyword_stacks[trait_id] = maxi(1, int(resolved_keywords.get(trait_id, 1)))

	alive = true
	has_acted_this_turn = false
	entered_board_this_turn = false
	summoned_this_turn = false
	cloud_used_this_turn = false
	huoyan_used_this_turn = false
	attacks_made_this_turn = 0
	moved_this_turn = false
	action_quotas.clear()
	action_skill_used_this_turn = false
	pending_death = false
	entry_seq = 0
	timed_effects.clear()
	_timed_effect_serial = 0


func is_alive() -> bool:
	return alive and hp > 0


## 当前是否装备宝器（变身期间原宝器仍记录在单位上，只做挂起）。
func has_treasure() -> bool:
	return treasure_id != ""


func has_treasure_id(id: String) -> bool:
	return id != "" and treasure_id == id


## 装备宝器（校验/唯一性由 TreasureRules 负责）；空 id 表示卸下。
func equip_treasure(id: String) -> void:
	treasure_id = id


## 当前生效的宝器：七十二变变身期间挂起，返回空。
func active_treasure_id() -> String:
	if is_transformed():
		return ""
	return treasure_id


## 扣血但不在本批次立即判定死亡：HP≤0 只标记 pending_death，
## 由批次结束的死亡检查统一移除；期间吸血仍可回复（可救回）。
## 护罩内（protection_shield）免疫一切伤害：最终扣血恒为 0。
## 读取护罩 payload.immune_to_damage（缺省 true，旧数据/恢复默认免疫）。
func take_damage(amount: int) -> int:
	if has_protection_shield() and protection_shield_flag("immune_to_damage", true):
		return 0
	var applied := maxi(0, amount)
	# 救命毫毛：致命伤害拦截（H1e「致命伤害时」，在 HP 归零前抹掉并回满）。
	# 只在有效三态（是猴哥本人 + 是原持有者 + 未用过）时触发；圣盾已在 UnitDamage
	# 层先全额挡掉、保护罩已在上面早退，因此不会走到这里。
	# 抹掉伤害后返回 0，使 UnitDamage 的 hp_lost = 0（吸血按实际掉血结算为 0）。
	if applied > 0 and hp > 0 and hp - applied <= 0 \
		and HaomaoRulesDataScript.can_save(self):
		HaomaoRulesDataScript.intercept(self)
		return 0
	hp -= applied
	# 法天象地：放大层掉血按比例回写底层当前血（−ceil(D/5)，最低 1）；
	# 死亡判定仍以放大层实际血为准（上面 hp<=0）。底层仅折算存档。
	FatianRulesDataScript.on_damage(self, applied)
	if hp <= 0:
		pending_death = true
	var transform_effect := get_timed_effect("transform")
	if not transform_effect.is_empty():
		var payload: Dictionary = transform_effect.get("payload", {})
		payload["damage_taken"] = int(payload.get("damage_taken", 0)) + applied
		transform_effect["payload"] = payload
	return applied


func heal(amount: int) -> int:
	if not alive:
		return 0
	var applied := clampi(amount, 0, max_hp - hp)
	hp += applied
	# 法天象地：放大层回血按比例回写底层当前血（+ceil(T/5)，最低 1、≤ 底层 M）。
	# 治疗本身不 ×5，只有底层折算值随放大层等比变化。
	FatianRulesDataScript.on_heal(self, applied)
	if hp > 0:
		pending_death = false
	var transform_effect := get_timed_effect("transform")
	if applied > 0 and not transform_effect.is_empty():
		var payload: Dictionary = transform_effect.get("payload", {})
		payload["damage_taken"] = maxi(
			0, int(payload.get("damage_taken", 0)) - applied
		)
		transform_effect["payload"] = payload
	return applied


func begin_turn() -> void:
	has_acted_this_turn = false
	entered_board_this_turn = false
	summoned_this_turn = false
	cloud_used_this_turn = false
	huoyan_used_this_turn = false
	attacks_made_this_turn = 0
	moved_this_turn = false
	action_skill_used_this_turn = false


func mark_acted() -> void:
	has_acted_this_turn = true


## 完成一次消耗行动的主动技能（隐身法/画地为牢/七十二变/英雄技能等）：
## 记录本回合已用技能额度，同时保留 has_acted_this_turn 语义。
func mark_action_skill_used() -> void:
	action_skill_used_this_turn = true
	mark_acted()


## 启用独立行动额度类别（如 ["move", "attack", "action_skill"]）；幂等。
func enable_action_categories(categories: Array) -> void:
	for value in categories:
		var category := str(value)
		if category != "":
			action_quotas[category] = true


func has_action_category(category: String) -> bool:
	return category != "" and bool(action_quotas.get(category, false))


## 完成一次普攻：累计次数并消耗本回合行动。
func mark_attack() -> void:
	attacks_made_this_turn += 1
	mark_acted()


## 完成一次移动：记录移动并消耗本回合行动。
func mark_moved() -> void:
	moved_this_turn = true
	mark_acted()


# ---------------------------------------------------------------------------
# 通用持续效果（统一计时，2026-12-15）
# ---------------------------------------------------------------------------

## 注册一条持续效果。turns 是完整回合数；只在该效果拥有者的对手回合结束时扣 1。
func add_timed_effect(
	kind: String,
	owner_side: String,
	turns: int,
	payload: Dictionary = {},
	suspended := false
) -> Dictionary:
	_timed_effect_serial += 1
	var effect := {
		"id": _timed_effect_serial,
		"kind": kind,
		"owner_side": owner_side,
		"remaining_turns": maxi(0, int(turns)),
		"suspended": bool(suspended),
		"payload": payload.duplicate(true),
	}
	timed_effects.append(effect)
	return effect


## 查找一条持续效果；默认忽略被变身挂起的条目。
func get_timed_effect(kind: String, active_only := true) -> Dictionary:
	for effect in timed_effects:
		if str(effect.get("kind", "")) != kind:
			continue
		if active_only and bool(effect.get("suspended", false)):
			continue
		if int(effect.get("remaining_turns", 0)) > 0:
			return effect
	return {}


func has_timed_effect(kind: String) -> bool:
	return not get_timed_effect(kind).is_empty()


## 通用保护罩（ProtectionShieldRules.EFFECT_KIND = "protection_shield"）：
## 护罩内免疫一切伤害、不能被普攻/技能选中、嘲讽失效。
func has_protection_shield() -> bool:
	return not get_timed_effect("protection_shield").is_empty()


func protection_shield_effect() -> Dictionary:
	return get_timed_effect("protection_shield")


## 读取护罩 payload 的布尔字段（不读取规则模块，避免模型层依赖规则层）；
## 无护罩/无字段时返回 default_value（旧数据/恢复默认 true）。
func protection_shield_flag(key: String, default_value := true) -> bool:
	var effect := get_timed_effect("protection_shield")
	if effect.is_empty():
		return false
	var payload_raw = effect.get("payload", {})
	if typeof(payload_raw) != TYPE_DICTIONARY:
		return default_value
	var payload: Dictionary = payload_raw
	if not payload.has(key):
		return default_value
	var value = payload[key]
	if typeof(value) == TYPE_BOOL:
		return bool(value)
	if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
		return int(value) != 0
	return default_value


func remove_timed_effect_by_id(effect_id: int) -> void:
	for i in range(timed_effects.size() - 1, -1, -1):
		if int(timed_effects[i].get("id", -1)) == effect_id:
			timed_effects.remove_at(i)
			return


func remove_timed_effects(kind: String, active_only := false) -> void:
	for i in range(timed_effects.size() - 1, -1, -1):
		var effect: Dictionary = timed_effects[i]
		if str(effect.get("kind", "")) != kind:
			continue
		if active_only and bool(effect.get("suspended", false)):
			continue
		timed_effects.remove_at(i)


func set_effects_suspended(kind: String, value: bool) -> void:
	for effect in timed_effects:
		if str(effect.get("kind", "")) == kind:
			effect["suspended"] = value


## 隐身法：是否处于隐身（被挂起的原身隐身不算）。
func is_stealthed() -> bool:
	return not get_timed_effect("stealth").is_empty()


func active_stealth_turns() -> int:
	var effect := get_timed_effect("stealth")
	return int(effect.get("remaining_turns", 0)) if not effect.is_empty() else 0


## 剩余完整回合数供 UI（3 → 2 → 1）。
func stealth_remaining_turns() -> int:
	return active_stealth_turns()


## 开始/续上隐身倒计时；已隐身时取较大值（三合保留剩余回合）。
func begin_stealth(turns: int) -> void:
	var next := maxi(0, int(turns))
	if next <= 0:
		return
	var active := get_timed_effect("stealth")
	if not active.is_empty():
		active["remaining_turns"] = maxi(int(active.get("remaining_turns", 0)), next)
		return
	add_timed_effect("stealth", side, next)


## 攻击或使用筋斗云后立即破隐（只清当前形态的隐身，挂起的原身隐身在变回时恢复）。
func break_stealth() -> void:
	remove_timed_effects("stealth", true)


## 火眼金睛：标记目标 id（只看当前形态的标记；挂起的原身标记不在当前形态生效）。
func mark_target_id() -> String:
	var effect := get_timed_effect("mark")
	if effect.is_empty():
		return ""
	return str(effect.get("payload", {}).get("target_id", ""))


## 火眼金睛：标记剩余完整回合数（3 → 2 → 1）。
func mark_remaining_turns() -> int:
	var effect := get_timed_effect("mark")
	return int(effect.get("remaining_turns", 0)) if not effect.is_empty() else 0


## 火眼金睛：开始/刷新标记；已有标记会被替换。
func begin_mark(target_id: String, turns: int) -> void:
	remove_timed_effects("mark", false)
	if target_id == "" or turns <= 0:
		return
	add_timed_effect("mark", side, turns, {"target_id": target_id})


## 火眼金睛：清除标记。include_suspended=false 只清当前形态（消耗/到期），true 连挂起原身一起清（目标离场）。
func clear_mark(include_suspended := true) -> void:
	remove_timed_effects("mark", not include_suspended)


## 火眼金睛：当前形态是否有有效标记。
func has_mark() -> bool:
	return mark_target_id() != "" and mark_remaining_turns() > 0


# ---------------------------------------------------------------------------
# 七十二变形态覆盖（2026-12-15）
# ---------------------------------------------------------------------------

## 记录当前有效形态的完整快照（值拷贝）。
func snapshot_form() -> Dictionary:
	return {
		"def_id": def_id,
		"faction": faction,
		"copyable": bool(copyable),
		"hp": hp,
		"max_hp": max_hp,
		"atk": atk,
		"mov": mov,
		"rng": rng,
		"rarity": rarity,
		"star": star,
		"bonuses": bonuses.duplicate(true),
		"ability_bonuses": ability_bonuses.duplicate(true),
		"attack_pattern": attack_pattern,
		"move_pattern": move_pattern,
		"damage_bonus": damage_bonus,
		"damage_reduction": damage_reduction,
		"damage_taken_multiplier": damage_taken_multiplier,
		"crit_chance": crit_chance,
		"crit_multiplier": crit_multiplier,
		"tags": tags.duplicate(),
		"traits": traits.duplicate(),
		"keyword_stacks": keyword_stacks.duplicate(true),
		"abilities": abilities.duplicate(),
		"enhancements": enhancements.duplicate(),
		"enhancement_origins": enhancement_origins.duplicate(true),
		"haomao_spent": bool(haomao_spent),
		"move_then_attack": move_then_attack,
		"action_quotas": action_quotas.duplicate(true),
		# 状态印章：复制到目标形态时，目标已登记的印章按进入形态时追加。
		"status_seal_order": status_seal_order.duplicate(true),
		# 分身绑定随形态复制 / 还原（分身本身不可作七十二变目标，普通猴哥为空串）。
		"shenwai_caster_id": str(shenwai_caster_id),
		"shenwai_born_turn": int(shenwai_born_turn),
	}


## 把一份形态快照覆盖到当前单位上（不动身份、位置、入场序号和每回合行动标记）。
func apply_form_snapshot(snap: Dictionary) -> void:
	def_id = str(snap.get("def_id", def_id))
	faction = str(snap.get("faction", faction))
	copyable = bool(snap.get("copyable", copyable))
	hp = int(snap.get("hp", hp))
	max_hp = maxi(1, int(snap.get("max_hp", max_hp)))
	atk = int(snap.get("atk", atk))
	mov = maxi(0, int(snap.get("mov", mov)))
	rng = maxi(1, int(snap.get("rng", rng)))
	rarity = int(snap.get("rarity", rarity))
	star = clampi(int(snap.get("star", star)), 1, 3)
	var raw_bonuses = snap.get("bonuses", {})
	bonuses = raw_bonuses.duplicate(true) if typeof(raw_bonuses) == TYPE_DICTIONARY else {}
	var raw_ability_bonuses = snap.get("ability_bonuses", {})
	ability_bonuses = raw_ability_bonuses.duplicate(true) \
		if typeof(raw_ability_bonuses) == TYPE_DICTIONARY else {}
	attack_pattern = str(snap.get("attack_pattern", attack_pattern))
	move_pattern = str(snap.get("move_pattern", move_pattern))
	damage_bonus = float(snap.get("damage_bonus", damage_bonus))
	damage_reduction = float(snap.get("damage_reduction", damage_reduction))
	damage_taken_multiplier = float(snap.get("damage_taken_multiplier", damage_taken_multiplier))
	crit_chance = float(snap.get("crit_chance", crit_chance))
	crit_multiplier = float(snap.get("crit_multiplier", crit_multiplier))
	tags = _to_string_array(snap.get("tags", tags))
	traits = _to_string_array(snap.get("traits", traits))
	var raw_stacks = snap.get("keyword_stacks", {})
	keyword_stacks = raw_stacks.duplicate(true) if typeof(raw_stacks) == TYPE_DICTIONARY else {}
	abilities = _to_string_array(snap.get("abilities", abilities))
	set_enhancements(snap.get("enhancements", enhancements))
	var raw_origins = snap.get("enhancement_origins", enhancement_origins)
	enhancement_origins = raw_origins.duplicate(true) \
		if typeof(raw_origins) == TYPE_DICTIONARY else {}
	haomao_spent = bool(snap.get("haomao_spent", haomao_spent))
	move_then_attack = bool(snap.get("move_then_attack", move_then_attack))
	var raw_quotas = snap.get("action_quotas", action_quotas)
	action_quotas = raw_quotas.duplicate(true) \
		if typeof(raw_quotas) == TYPE_DICTIONARY else {}
	# 分身绑定跟形态快照走；分身不可作七十二变目标，普通单位为空串 / 0。
	shenwai_caster_id = str(snap.get("shenwai_caster_id", shenwai_caster_id))
	shenwai_born_turn = int(snap.get("shenwai_born_turn", shenwai_born_turn))
	# 状态印章顺序表跟真实 unit_id：不因变身清空 / 重置；复制来的按序号追加，
	# 变回时原身快照里已有的键幂等跳过，当前形态没有的状态仍保留序号。
	var incoming_seals = snap.get("status_seal_order", {})
	if typeof(incoming_seals) == TYPE_DICTIONARY:
		for key in (incoming_seals as Dictionary):
			StatusSealRulesScript.register(self, str(key))


## 变身原身的完整形态快照（救命毫毛判定「原身自己的」强化/origin/spent 用）。
## 不是变身中返回空字典。
func transform_base_snapshot() -> Dictionary:
	var effect := get_timed_effect("transform")
	if effect.is_empty():
		return {}
	var payload = effect.get("payload", {})
	if typeof(payload) != TYPE_DICTIONARY:
		return {}
	var base = (payload as Dictionary).get("base_snapshot", {})
	return base if typeof(base) == TYPE_DICTIONARY else {}


func is_transformed() -> bool:
	return not get_timed_effect("transform").is_empty()


func transform_remaining_turns() -> int:
	var effect := get_timed_effect("transform")
	return int(effect.get("remaining_turns", 0)) if not effect.is_empty() else 0


func transform_info() -> Dictionary:
	var effect := get_timed_effect("transform")
	if effect.is_empty():
		return {}
	var payload: Dictionary = effect.get("payload", {})
	var base: Dictionary = payload.get("base_snapshot", {})
	return {
		"target_unit_id": str(payload.get("target_unit_id", "")),
		"target_def_id": str(payload.get("target_def_id", def_id)),
		"target_side": str(payload.get("target_side", "")),
		"original_def_id": str(base.get("def_id", def_id)),
		"original_star": int(base.get("star", star)),
		"remaining_turns": int(effect.get("remaining_turns", 0)),
		"damage_taken": int(payload.get("damage_taken", 0)),
	}


## 真实身份（变身期间仍是猴哥；出售返池 / 介绍框来源用）。
func original_def_id() -> String:
	if is_transformed():
		return str(transform_info().get("original_def_id", def_id))
	return def_id


func original_star() -> int:
	if is_transformed():
		return int(transform_info().get("original_star", star))
	return star


## 变身时把原猴哥自己的隐身 / 火眼金睛标记挂起（计时照常走）。
func suspend_effects_for_transform() -> void:
	for kind in ["stealth", "mark"]:
		for effect in timed_effects:
			if str(effect.get("kind", "")) == kind and not bool(effect.get("suspended", false)):
				effect["suspended"] = true


## 变身到期：移除复制来的隐身、恢复原身快照并按“伤害保留”结算 HP，再解除原效果挂起。
func restore_from_transform(transform_effect: Dictionary) -> void:
	var payload: Dictionary = transform_effect.get("payload", {})
	var base = payload.get("base_snapshot", {})
	if typeof(base) != TYPE_DICTIONARY or (base as Dictionary).is_empty():
		return
	var damage_taken := maxi(0, int(payload.get("damage_taken", 0)))
	remove_timed_effects("stealth", true)
	for effect in timed_effects:
		if str(effect.get("kind", "")) in ["stealth", "mark"]:
			effect["suspended"] = false
	var base_dict: Dictionary = base
	# 先恢复原身形态（含强化 / 词条），再按「恢复后的当前形态」判定印章是否仍活跃。
	apply_form_snapshot(base_dict)
	# 状态印章：变回只保留原身快照里的键，以及当前形态仍有对应状态的键
	# （七十二变复制期间从目标追加、但原身/当前形态都没状态的键在此清除）。
	# 分配器不回退，因此之后重新获得该状态会排到最右（「结束移除 / 重获排尾」）。
	var original_seals = base_dict.get("status_seal_order", {})
	if typeof(original_seals) != TYPE_DICTIONARY:
		original_seals = {}
	for key in status_seal_order.keys():
		var key_text := str(key)
		if (original_seals as Dictionary).has(key_text):
			continue
		if not StatusSealRulesScript.is_active(self, key_text):
			StatusSealRulesScript.unregister(self, key_text)
	max_hp = maxi(1, int(base_dict.get("max_hp", max_hp)))
	hp = int(base_dict.get("hp", hp)) - damage_taken
	pending_death = hp <= 0


## 是否拥有某个通用词条。
func has_trait(trait_id: String) -> bool:
	return trait_id != "" and traits.has(trait_id)


## 词条层数/数值；没有为 0。
func keyword_value(keyword_id: String) -> int:
	return maxi(0, int(keyword_stacks.get(keyword_id, 0)))


## 直接设置词条层数；<=0 时同时从 traits 移除。
func set_keyword(keyword_id: String, value: int) -> bool:
	if keyword_id == "":
		return false
	var next := maxi(0, int(value))
	if next <= 0:
		keyword_stacks.erase(keyword_id)
		traits.erase(keyword_id)
		return false
	if not traits.has(keyword_id):
		traits.append(keyword_id)
	keyword_stacks[keyword_id] = next
	return true


## 添加通用词条；重复/空 id 不改变列表。返回是否真正加入。
func add_trait(trait_id: String) -> bool:
	if trait_id == "" or traits.has(trait_id):
		return false
	traits.append(trait_id)
	if not keyword_stacks.has(trait_id):
		keyword_stacks[trait_id] = 1
	return true


## 是否已经拥有某个强化。
func has_enhancement(enhancement_id: String) -> bool:
	return enhancement_id != "" and enhancements.has(enhancement_id)


## 获得一个强化；重复/空 id 不改变列表。返回是否真正加入。
func add_enhancement(enhancement_id: String) -> bool:
	if enhancement_id == "" or enhancements.has(enhancement_id):
		return false
	enhancements.append(enhancement_id)
	return true


## 批量恢复强化（三合/部署/快照），自动去重并保持顺序。
func set_enhancements(values) -> void:
	enhancements.clear()
	if not (values is Array):
		return
	for value in values:
		add_enhancement(str(value))


## 某主动技能的永久伤害加值；没有记录时为 0。
func ability_bonus(ability_id: String) -> int:
	return maxi(0, int(ability_bonuses.get(ability_id, 0)))


## 累加主动技能伤害并返回新值；0 或负数不改变。
func add_ability_bonus(ability_id: String, amount: int) -> int:
	if ability_id == "" or amount <= 0:
		return ability_bonus(ability_id)
	var next := ability_bonus(ability_id) + amount
	ability_bonuses[ability_id] = next
	return next


func _to_string_array(values: Variant) -> Array[String]:
	var result: Array[String] = []
	if values is Array:
		for value in values:
			result.append(str(value))
	return result
