extends RefCounted

## 技能条目组装：英雄 skills、棋子筋斗云/强化、明细与可用状态。
## 由 main.gd 持有；只读配置与对局状态，不建节点。

const AbilityRulesScript := preload("res://core/rules/ability_rules.gd")
const CloudRulesScript := preload("res://core/rules/cloud_rules.gd")
const StealthRulesScript := preload("res://core/rules/stealth_rules.gd")
const HuoyanRulesScript := preload("res://core/rules/huoyan_rules.gd")
const QishierRulesScript := preload("res://core/rules/qishier_rules.gd")
const ProtectionShieldRulesScript := preload("res://core/rules/protection_shield_rules.gd")
const ImmobilizeRulesScript := preload("res://core/rules/immobilize_rules.gd")
const EnhancementRulesScript := preload("res://core/rules/enhancement_rules.gd")
const ActionRulesScript := preload("res://core/rules/action_rules.gd")
const HaomaoRulesScript := preload("res://core/rules/haomao_rules.gd")
const HaomaoDataScript := preload("res://core/rules/haomao_rules_data.gd")
const FatianRulesScript := preload("res://core/rules/fatian_rules.gd")
const FatianDataScript := preload("res://core/rules/fatian_rules_data.gd")
const AnjianWallRulesScript := preload("res://core/rules/anjian_wall_rules.gd")
const STATUS_SEAL_VIEW := preload("res://scripts/art/status_seal_view.gd")
const SHENWAI_HELPER := preload("res://scripts/ui/shenwai_skill_helper.gd")
const COIN_FLIP_HELPER := preload("res://scripts/ui/coin_flip_skill_helper.gd")
const WALL_HELPER := preload("res://scripts/ui/wall_skill_helper.gd")
const XIAOXUE_HELPER := preload("res://scripts/ui/xiaoxue_skill_helper.gd")
const GOLD_CAP_HELPER := preload("res://scripts/ui/gold_cap_skill_helper.gd")
const SUMMON_HELPER := preload("res://scripts/ui/summon_unit_skill_helper.gd")
const HP_AURA_HELPER := preload("res://scripts/ui/hp_aura_skill_helper.gd")
const PANG_ZI_HELPER := preload("res://scripts/ui/pang_zi_skill_helper.gd")
const HEAL_HELPER := preload("res://scripts/ui/heal_unit_skill_helper.gd")
const ECHO_HELPER := preload("res://scripts/ui/divine_shield_echo_skill_helper.gd")
const ZHEYU_HELPER := preload("res://scripts/ui/zheyu_skill_helper.gd")
const FreezeRulesScript := preload("res://core/rules/freeze_rules.gd")
const DETAIL_TEXT := preload("res://scripts/ui/piece_skill_detail_text.gd")

const QUOTA_SPENT_DETAIL := "技能已用"

var _m = null


## main 是 main.gd 实例；配置与对局状态都借用它。
func setup(main) -> void:
	_m = main


func piece_data(piece_id: String) -> Dictionary:
	var config = _m.get_node_or_null("/root/ConfigDB")
	return config.get_piece(piece_id) if config != null else {}


func hero_actionable_now(side: String) -> bool:
	var director = null
	if is_instance_valid(_m._local_turn_flow) and _m._local_turn_flow.director != null:
		director = _m._local_turn_flow.director
	elif is_instance_valid(_m._online_turn_flow) and _m._online_turn_flow.director != null:
		director = _m._online_turn_flow.director
	if director == null:
		return false
	return director.highlightable_unit_ids().has("%s_hero" % side)


func skill_ui() -> float:
	if not is_instance_valid(_m._board):
		return 1.0
	return clampf(_m._board.size.x / _m.REFERENCE_BOARD_SIZE, 0.72, 2.6)


func hero_display_name(hero) -> String:
	var config = _m.get_node_or_null("/root/ConfigDB")
	if config == null or hero == null:
		return "英 雄"
	var hero_data: Dictionary = config.get_hero(str(hero.def_id))
	return _m._piece_display_name(hero_data, str(hero.def_id))


## data 驱动：英雄的 skills 数组 → 菜单条目。cost 优先读英雄条目，缺省读技能。
func hero_skill_entries(side: String) -> Array:
	var state = _m._current_match_state()
	var config = _m.get_node_or_null("/root/ConfigDB")
	if state == null or config == null:
		return []
	var hero = state.get_hero(side)
	if hero == null:
		return []
	var hero_data: Dictionary = config.get_hero(str(hero.def_id))
	var raw = hero_data.get("skills", [])
	if typeof(raw) != TYPE_ARRAY:
		return []

	var entries: Array = []
	for item in raw:
		var skill_id := ""
		var cost := -1
		if typeof(item) == TYPE_DICTIONARY:
			skill_id = str(item.get("id", ""))
			if item.has("gold_cost"):
				cost = int(item.get("gold_cost", 0))
		else:
			skill_id = str(item)
		if skill_id == "":
			continue
		var ability: Dictionary = config.get_ability(skill_id)
		if ability.is_empty():
			continue
		if cost < 0:
			cost = maxi(0, int(ability.get("gold_cost", 0)))
		entries.append(hero_skill_entry(hero, ability, skill_id, cost))
	return _freeze_disable_entries(entries, FreezeRulesScript.is_frozen(hero))


## Q13 B：冻结单位的技能栏所有行灰置并提示「已 被 冰 封」（英雄 / 普通棋子同一套）。
func _freeze_disable_entries(entries: Array, is_frozen: bool) -> Array:
	if not is_frozen:
		return entries
	for raw in entries:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = raw
		entry["available"] = false
		entry["dimmed"] = true
		entry["detail"] = ZHEYU_HELPER.FROZEN_DETAIL
	return entries


func hero_skill_entry(hero, ability: Dictionary, skill_id: String, cost: int) -> Dictionary:
	# 占位技能没有正式描述：描述框显示「暂无」；真实技能才读 description_key。
	var desc_key := str(ability.get("description_key", ""))
	var desc := ""
	if desc_key != "" and not bool(ability.get("placeholder", false)):
		desc = tr(desc_key)
	# 当前伤害（含恰好击杀累积的永久 +N）直接显示在技能行上。
	var detail := ""
	var preview := AbilityRulesScript.flat_damage_preview(hero, ability)
	if preview > 0:
		detail = "伤 %d" % preview
	return {
		"id": skill_id,
		"name": _m._piece_display_name(ability, skill_id),
		"cost": cost,
		"desc": desc,
		"detail": detail,
		"kind": "hero",
		"available": true,
	}


## 普通棋子的技能栏：筋斗云（含激活/已用状态）+ 已获得的强化按钮。
## 纯被动强化（action_quota，如三头六臂）显示为不可点击的被动行；
## 尚未接入的占位强化只显示名称并提示；不做任何数值改动。
func piece_skill_entries(unit) -> Array:
	var entries := _piece_skill_entries_inner(unit)
	return _freeze_disable_entries(entries, FreezeRulesScript.is_frozen(unit))


func _piece_skill_entries_inner(unit) -> Array:
	var state = _m._current_match_state()
	var config = _m.get_node_or_null("/root/ConfigDB")
	if state == null or config == null or unit == null:
		return []
	var entries: Array = []
	for ability_id in unit.abilities:
		var ability: Dictionary = config.get_ability(str(ability_id))
		# 胖子「减肥」（数据驱动：passive + on_turn_start + self_damage_temp_gold）：不可点击被动行。
		if PANG_ZI_HELPER.is_pang_zi_passive(ability):
			entries.append(pang_zi_passive_entry(ability, str(ability_id), int(unit.star)))
			continue
		# 奶茶妹「续杯」（数据驱动：HealUnitRules.is_heal_ability）：0 金免费主动，每回合 1 次。
		if HEAL_HELPER.is_heal_ability(ability):
			entries.append(heal_entry(state, unit, ability, str(ability_id)))
			continue
		# 小雪：被动「误打误撞」常驻行（1★ 起）+ 3★ 限定主动「雪中迷途」（ability_unlocks 已进 abilities）。
		if XIAOXUE_HELPER.is_misdirect_passive(ability):
			entries.append(xiaoxue_passive_entry(ability, str(ability_id)))
			continue
		if XIAOXUE_HELPER.is_confusion_ability(ability):
			entries.append(xiaoxue_confusion_entry(state, unit, ability, str(ability_id)))
			continue
		# 卵神两被动（以石击卵？/ 以卵击石？）：不可点击的被动行，不因召唤失调/冻结消失。
		if COIN_FLIP_HELPER.is_coin_flip_passive(ability):
			entries.append(coin_flip_passive_entry(ability, str(ability_id)))
			continue
		# 肾王被动「补肾」（数据驱动：effects 含 gold_cap_bonus）：不可点击的被动行。
		if GOLD_CAP_HELPER.is_gold_cap_passive(ability):
			entries.append(gold_cap_passive_entry(ability, str(ability_id)))
			continue
		# 贝宁主动「唤犀」（数据驱动：SummonUnitRules.is_summon_ability）：按当前星级价签
		# （费用按星级 1★ 3 / 2★ 2 / 3★ 1 金）+ 行动自施放召唤。
		if SUMMON_HELPER.is_summon_ability(ability):
			entries.append(summon_entry(state, unit, ability, str(ability_id)))
			continue
		# 犀玉被动「玉润」（数据驱动：HpAuraRules.is_hp_aura_passive）：不可点击的被动行。
		if HP_AURA_HELPER.is_hp_aura_passive(ability):
			entries.append(hp_aura_passive_entry(ability, str(ability_id)))
			continue
		# 峰哥被动「援盾」（数据驱动：DivineShieldEchoRules.is_echo_passive）：不可点击的被动行。
		if ECHO_HELPER.is_echo_passive(ability):
			entries.append(echo_passive_entry(ability, str(ability_id)))
			continue
		# 哲宇 1★「三分出手」/ 2★「落后追分」被动 + 3★ 免费主动「炎之三分」（数据驱动效果类型）。
		if ZHEYU_HELPER.is_shot_passive(ability):
			entries.append(zheyu_shot_entry(state, unit, ability, str(ability_id)))
			continue
		if ZHEYU_HELPER.is_chase_passive(ability):
			entries.append(zheyu_chase_entry(state, unit, ability, str(ability_id)))
			continue
		if ZHEYU_HELPER.is_active(ability):
			entries.append(zheyu_active_entry(state, unit, ability, str(ability_id)))
			continue
		# 安检（保安 2★/3★ 主动技能；数据驱动：含 wall_placement 效果；1★ 技能列表没有此能力）。
		# 绝不显示「未接入」；可用性由核心 can_cast_any 权威校验（含墙未毁/无空位/金币/行动）。
		if AnjianWallRulesScript.is_anjian_ability(ability):
			var wall_code: String = AnjianWallRulesScript.can_cast_any(state, unit, ability)
			var wall_detail: String = WALL_HELPER.detail(wall_code)
			if wall_code == AnjianWallRulesScript.ERR_CANNOT_ACT and action_skill_quota_spent(unit):
				wall_detail = QUOTA_SPENT_DETAIL
			entries.append({
				"id": str(ability_id),
				"name": _m._piece_display_name(ability, str(ability_id)),
				"cost": maxi(0, int(ability.get("gold_cost", 0))),
				"desc": WALL_HELPER.description(ability, int(unit.star)),
				"detail": wall_detail,
				"subtext": "",
				"kind": WALL_HELPER.KIND,
				"available": wall_code == "",
			})
			continue
		if not CloudRulesScript.is_cloud_ability(ability):
			continue
		var code: String = CloudRulesScript.check(state, unit, ability)
		var desc_key := str(ability.get("description_key", ""))
		entries.append({
			"id": str(ability_id),
			"name": _m._piece_display_name(ability, str(ability_id)),
			"cost": maxi(0, int(ability.get("gold_cost", 0))),
			"desc": tr(desc_key) if desc_key != "" else "",
			"detail": cloud_detail(code),
			"kind": "cloud",
			"available": code == "",
		})
	for enhancement_id in unit.enhancements:
		var ability: Dictionary = config.get_ability(str(enhancement_id))
		if ability.is_empty():
			continue
		if unit.is_transformed() and QishierRulesScript.is_transform_ability(ability):
			continue
		# 卵神两被动：常驻被动行（复制体按公开能力数据同样显示），不显示「未接入」。
		if COIN_FLIP_HELPER.is_coin_flip_passive(ability):
			entries.append(coin_flip_passive_entry(ability, str(enhancement_id)))
			continue
		var desc_key := str(ability.get("description_key", ""))
		var desc := tr(desc_key) if desc_key != "" else ""
		var cost := 0
		var detail := "未接入"
		var subtext := ""
		var available := true
		var kind := "enhancement"
		# 救命毫毛（绑定原持有者的被动免死）：纯被动行，三态文案来自公开状态；无主动入口。
		if STATUS_SEAL_VIEW.is_jingang_ability(ability, str(enhancement_id)):
			# 金刚不坏（3★ 被动）：不可点击、无价签、右侧「被动」、绝不显示「未接入」。
			entries.append(passive_quota_entry(ability, str(enhancement_id), desc))
			continue
		if HaomaoDataScript.binds_origin(ability):
			entries.append(haomao_entry(unit, ability, str(enhancement_id), desc))
			continue
		# 三头六臂等纯被动强化：显示为不可点击的被动行（无价签、不释放、不显示「未接入」）。
		if EnhancementRulesScript.is_action_quota_ability(ability):
			entries.append(passive_quota_entry(ability, str(enhancement_id), desc))
			continue
		# 身外化身（猴哥 3★ 第 4 强化）：主动无 target，1 金 + 行动。
		# 必须显式分支，否则 main_skill_menu 的兜底会误报「效果还未接入」。
		if SHENWAI_HELPER.is_shenwai_ability(ability):
			cost = SHENWAI_HELPER.COST
			kind = "shenwai"
			var shenwai_code := SHENWAI_HELPER.check(state, unit, ability)
			detail = SHENWAI_HELPER.detail(shenwai_code, state, unit)
			if shenwai_code == "ERR_CANNOT_ACT" and action_skill_quota_spent(unit):
				detail = QUOTA_SPENT_DETAIL
			available = shenwai_code == ""
		# 隐身法 / 火眼金睛 / 七十二变等已接入的强化显示费用、状态与标记对象。
		elif ProtectionShieldRulesScript.is_shield_ability(ability):
			# 画地为牢（数据驱动：任何 protection_shield 主动强化；绝不显示「未接入」）。
			# 己方已有罩时禁用并显示「罩剩N」；完整状态放在悬停描述末尾；敌方罩不写进己方栏。
			cost = maxi(0, int(ability.get("gold_cost", 0)))
			kind = "shield"
			var own_shield: Dictionary = ProtectionShieldRulesScript.active_shield(
				state, str(unit.side)
			)
			var shield_code := ""
			if not own_shield.is_empty():
				shield_code = ProtectionShieldRulesScript.ERR_SHIELD_EXISTS
				detail = "罩剩%d" % maxi(0, int(own_shield.get("remaining_turns", 0)))
				var status_line := shield_status_text(state, own_shield)
				desc = desc + ("\n" + status_line) if desc != "" else status_line
			else:
				shield_code = ProtectionShieldRulesScript.check(state, unit, ability)
				if shield_code == "" \
					and ProtectionShieldRulesScript.targets(state, unit, ability).is_empty():
					shield_code = ProtectionShieldRulesScript.ERR_NO_TARGET
				detail = shield_detail(shield_code)
			if shield_code == ProtectionShieldRulesScript.ERR_CANNOT_ACT \
				and action_skill_quota_spent(unit):
				detail = QUOTA_SPENT_DETAIL
			available = shield_code == ""
		elif StealthRulesScript.has_stealth_effect(ability):
			cost = maxi(0, int(ability.get("gold_cost", 0)))
			if unit.is_stealthed():
				detail = "隐 %d 回合" % unit.stealth_remaining_turns()
				available = false
			else:
				var code: String = StealthRulesScript.check(state, unit, ability)
				detail = enhancement_detail(code)
				if code == StealthRulesScript.ERR_CANNOT_ACT and action_skill_quota_spent(unit):
					detail = QUOTA_SPENT_DETAIL
				available = code == ""
		elif HuoyanRulesScript.is_mark_ability(ability):
			cost = maxi(0, int(ability.get("gold_cost", 0)))
			kind = "huoyan"
			var mark_code := HuoyanRulesScript.check_caster(state, unit, ability)
			if mark_code == "" and not HuoyanRulesScript.can_use(state, unit, ability):
				mark_code = HuoyanRulesScript.ERR_NO_TARGET
			detail = huoyan_detail(mark_code)
			available = mark_code == ""
			subtext = huoyan_mark_text(state, unit)
		elif QishierRulesScript.is_transform_ability(ability):
			cost = maxi(0, int(ability.get("gold_cost", 0)))
			kind = "qishier"
			var qishier_code := QishierRulesScript.check(state, unit, ability)
			if qishier_code == "" and not QishierRulesScript.can_use(state, unit, ability):
				qishier_code = QishierRulesScript.ERR_NO_TARGET
			detail = qishier_detail(qishier_code)
			if qishier_code == QishierRulesScript.ERR_CANNOT_ACT \
				and action_skill_quota_spent(unit):
				detail = QUOTA_SPENT_DETAIL
			available = qishier_code == ""
		elif FatianRulesScript.is_fatian_ability(ability):
			# 法天象地（猴哥 3★）：同一按钮随形态切「释放(3金)」/「变回(0金)」；绝不显示「未接入」。
			cost = 0 if FatianRulesScript.is_active(unit) \
				else maxi(0, int(ability.get("gold_cost", 0)))
			kind = "fatian"
			var active := FatianRulesScript.is_active(unit)
			var code := ""
			if active:
				code = FatianRulesScript.check_revert(state, unit)
			else:
				code = FatianRulesScript.check(state, unit, ability)
			detail = fatian_detail(code, active)
			if code == FatianRulesScript.ERR_CANNOT_ACT and action_skill_quota_spent(unit):
				detail = QUOTA_SPENT_DETAIL
			available = code == ""
			subtext = fatian_span_text(unit, ability)
		elif ImmobilizeRulesScript.is_immobilize_ability(ability):
			# 定身术（猴哥 2★）：数据驱动识别，无「未接入」；3 金 + 行动、每方每回合 1 次。
			cost = maxi(0, int(ability.get("gold_cost", 0)))
			kind = "immobilize"
			var immobilize_code := ImmobilizeRulesScript.check(state, unit, ability)
			if immobilize_code == "" and not ImmobilizeRulesScript.can_use(state, unit, ability):
				immobilize_code = ImmobilizeRulesScript.ERR_NO_TARGET
			detail = immobilize_detail(immobilize_code)
			if immobilize_code == "" and immobilize_only_consecutive_target(state, unit, ability):
				# 只剩「连续跨度内最近定过的目标」时仍可进入瞄准（目标照常亮框），
				# 但行上先提示连续限制；松手由核心按同一口径拒绝并弹 toast。
				detail = "不能连续定身同一目标"
			if immobilize_code == ImmobilizeRulesScript.ERR_CANNOT_ACT \
				and action_skill_quota_spent(unit):
				detail = QUOTA_SPENT_DETAIL
			available = immobilize_code == ""
		entries.append({
			"id": str(enhancement_id),
			"name": _m._piece_display_name(ability, str(enhancement_id)),
			"cost": cost,
			"desc": desc,
			"detail": detail,
			"subtext": subtext,
			"kind": kind,
			"available": available,
		})
	# 七十二变：变身期间最后固定追加一行不可释放的「七十二变」。
	if unit.is_transformed():
		entries.append(transform_locked_entry(unit))
	return entries


## 卵神抛硬币被动行：无价签、不可释放、不随金币/行动置灰、不显示「未接入」。
## 只读能力数据（name_key/description_key）生成，不判规则、不掷骰。
func coin_flip_passive_entry(ability: Dictionary, ability_id: String) -> Dictionary:
	return {
		"id": ability_id,
		"name": _m._piece_display_name(ability, ability_id),
		"cost": 0,
		"desc": COIN_FLIP_HELPER.desc_for(ability),
		"detail": COIN_FLIP_HELPER.detail_for(ability),
		"subtext": "",
		"kind": "passive",
		"passive": true,
		"available": false,
	}


## 小雪被动「误打误撞」行：不可点击、无价签、悬停可看描述、绝不显示「未接入」。
func xiaoxue_passive_entry(ability: Dictionary, ability_id: String) -> Dictionary:
	return {
		"id": ability_id,
		"name": _m._piece_display_name(ability, ability_id),
		"cost": 0,
		"desc": XIAOXUE_HELPER.description(ability),
		"detail": XIAOXUE_HELPER.passive_detail(),
		"subtext": "",
		"kind": XIAOXUE_HELPER.KIND_PASSIVE,
		"passive": true,
		"available": false,
	}


## 肾王被动「补肾」行：不可点击、无价签、悬停可看描述、绝不显示「未接入」。
func gold_cap_passive_entry(ability: Dictionary, ability_id: String) -> Dictionary:
	return {
		"id": ability_id,
		"name": _m._piece_display_name(ability, ability_id),
		"cost": 0,
		"desc": GOLD_CAP_HELPER.description(ability),
		"detail": GOLD_CAP_HELPER.detail_for(ability),
		"subtext": "",
		"kind": "passive",
		"passive": true,
		"available": false,
	}


## 小雪 3★ 限定主动「雪中迷途」行：4 金价签；可用性由 core 权威校验；
## 已用时置灰并显示「限定技已用」；点击自施放（无选目标手势）。
func xiaoxue_confusion_entry(state, unit, ability: Dictionary, ability_id: String) -> Dictionary:
	var code: String = XIAOXUE_HELPER.check(state, unit, ability)
	return {
		"id": ability_id,
		"name": _m._piece_display_name(ability, ability_id),
		"cost": maxi(0, int(ability.get("gold_cost", 0))),
		"desc": XIAOXUE_HELPER.description(ability),
		"detail": XIAOXUE_HELPER.confusion_detail(state, unit, ability),
		"subtext": "",
		"kind": XIAOXUE_HELPER.KIND_CONFUSION,
		"available": code == "",
	}


## 贝宁「唤犀」主动行：按当前星级价签（费用按星级 1★ 3 / 2★ 2 / 3★ 1 金，数据驱动）；
## 可用性由 core SummonUnitRules 权威校验；
## 失败显示对应短标（需在己方最下两行 / 右侧格不可用 / 棋盘上限已满 / 金币不足 …），绝不显示「未接入」。
func summon_entry(state, unit, ability: Dictionary, ability_id: String) -> Dictionary:
	var check_ability: Dictionary = ability.duplicate()
	if str(check_ability.get("id", "")) == "":
		check_ability["id"] = ability_id
	var code: String = SUMMON_HELPER.check(state, unit, check_ability)
	var star := int(unit.star) if unit != null else 1
	return {
		"id": ability_id,
		"name": _m._piece_display_name(ability, ability_id),
		"cost": SUMMON_HELPER.gold_cost_for(ability, star),
		"desc": SUMMON_HELPER.description(ability),
		"detail": SUMMON_HELPER.detail(code, unit),
		"subtext": "",
		"kind": SUMMON_HELPER.KIND_SUMMON,
		"available": code == "",
	}


## 犀玉被动「玉润」行：不可点击、无价签、悬停可看描述、绝不显示「未接入」。
func hp_aura_passive_entry(ability: Dictionary, ability_id: String) -> Dictionary:
	return {
		"id": ability_id,
		"name": _m._piece_display_name(ability, ability_id),
		"cost": 0,
		"desc": HP_AURA_HELPER.description(ability),
		"detail": HP_AURA_HELPER.detail_for(ability),
		"subtext": "",
		"kind": "passive",
		"passive": true,
		"available": false,
	}


## 哲宇被动「三分出手」行：不可点击、无价签、右侧显示当前血量档命中率。
func zheyu_shot_entry(state, unit, ability: Dictionary, ability_id: String) -> Dictionary:
	return {
		"id": ability_id,
		"name": _m._piece_display_name(ability, ability_id),
		"cost": 0,
		"desc": ZHEYU_HELPER.description(ability),
		"detail": ZHEYU_HELPER.shot_detail(state, unit, ability),
		"subtext": "",
		"kind": ZHEYU_HELPER.KIND_SHOT,
		"passive": true,
		"available": false,
	}


## 哲宇被动「落后追分」行：不可点击、无价签、右侧显示落后追分是否生效。
func zheyu_chase_entry(state, unit, ability: Dictionary, ability_id: String) -> Dictionary:
	return {
		"id": ability_id,
		"name": _m._piece_display_name(ability, ability_id),
		"cost": 0,
		"desc": ZHEYU_HELPER.description(ability),
		"detail": ZHEYU_HELPER.chase_detail(state, unit, ability),
		"subtext": "",
		"kind": ZHEYU_HELPER.KIND_CHASE,
		"passive": true,
		"available": false,
	}


## 哲宇 3★ 主动「炎之三分」行：3 金免费（不消耗行动）、每己方回合 1 次；
## 可用性由 core ThreePointRules.can_cast 权威校验，已挂增益时显示覆盖详情。
func zheyu_active_entry(state, unit, ability: Dictionary, ability_id: String) -> Dictionary:
	var check_ability: Dictionary = ability.duplicate()
	if str(check_ability.get("id", "")) == "":
		check_ability["id"] = ability_id
	var code := ZHEYU_HELPER.Rules.can_cast(state, unit, check_ability)
	return {
		"id": ability_id,
		"name": _m._piece_display_name(ability, ability_id),
		"cost": maxi(0, int(ability.get("gold_cost", 0))),
		"desc": ZHEYU_HELPER.description(ability),
		"detail": ZHEYU_HELPER.active_detail(state, unit, check_ability),
		"subtext": "",
		"kind": ZHEYU_HELPER.KIND_ACTIVE,
		"available": code == "",
	}


## 峰哥被动「援盾」行：不可点击、无价签、悬停可看描述、绝不显示「未接入」。
func echo_passive_entry(ability: Dictionary, ability_id: String) -> Dictionary:
	var display := ECHO_HELPER.name_for(
		ability, _m._piece_display_name(ability, ability_id)
	)
	return {
		"id": ability_id,
		"name": display,
		"cost": 0,
		"desc": ECHO_HELPER.description(ability),
		"detail": ECHO_HELPER.detail_for(ability),
		"subtext": "",
		"kind": "passive",
		"passive": true,
		"available": false,
	}


## 胖子被动「减肥」行：不可点击、无价签、按星级描述、绝不显示「未接入」。
func pang_zi_passive_entry(ability: Dictionary, ability_id: String, star: int) -> Dictionary:
	return {
		"id": ability_id,
		"name": _m._piece_display_name(ability, ability_id),
		"cost": 0,
		"desc": PANG_ZI_HELPER.description(ability, star),
		"detail": PANG_ZI_HELPER.detail_for(ability),
		"subtext": "",
		"kind": "passive",
		"passive": true,
		"available": false,
	}


## 奶茶妹「续杯」主动行：0 金价签（不占行动）、每回合 1 次；可用性由 core HealUnitRules 权威校验；
## 已用置灰（dimmed）并显示「本回合已用」；绝不显示「未接入」。
func heal_entry(state, unit, ability: Dictionary, ability_id: String) -> Dictionary:
	var check_ability: Dictionary = ability.duplicate()
	if str(check_ability.get("id", "")) == "":
		check_ability["id"] = ability_id
	var code: String = HEAL_HELPER.check(state, unit, check_ability)
	if code == "" and not HEAL_HELPER.has_targets(state, unit, check_ability):
		code = HEAL_HELPER.ERR_NO_TARGET
	var star := int(unit.star) if unit != null else 1
	return {
		"id": ability_id,
		"name": _m._piece_display_name(ability, ability_id),
		"cost": 0,
		"desc": HEAL_HELPER.description(ability, star),
		"detail": HEAL_HELPER.detail(code, unit),
		"subtext": "",
		"kind": HEAL_HELPER.KIND_HEAL,
		"available": code == "",
		"dimmed": code == HEAL_HELPER.ERR_USED_THIS_TURN,
	}


## 三头六臂等纯被动强化行：无价签、不可释放、悬停可看描述。
func passive_quota_entry(ability: Dictionary, enhancement_id: String, desc: String) -> Dictionary:
	return {
		"id": enhancement_id,
		"name": _m._piece_display_name(ability, enhancement_id),
		"cost": 0,
		"desc": desc,
		"detail": "被动",
		"subtext": "",
		"kind": "passive",
		"passive": true,
		"available": false,
	}


## 救命毫毛技能行：有效 / 无效果（复制体或非原主）/ 已失效（触发过）。
## 纯被动：无价签、不可点击、不进入选目标；已失效时灰掉（dimmed）。
func haomao_entry(unit, ability: Dictionary, enhancement_id: String, desc: String) -> Dictionary:
	var state := HaomaoRulesScript.state_of(unit)
	var detail := "有效"
	var dimmed := false
	match state:
		HaomaoDataScript.STATE_INVALID:
			detail = "无效果"
		HaomaoDataScript.STATE_SPENT:
			detail = "已失效"
			dimmed = true
		_:
			detail = "有效"
	return {
		"id": enhancement_id,
		"name": _m._piece_display_name(ability, enhancement_id),
		"cost": 0,
		"desc": desc,
		"detail": detail,
		"subtext": "",
		"kind": "passive",
		"passive": true,
		"dimmed": dimmed,
		"available": false,
	}


## 独立额度单位（如三头六臂）本回合的「消耗行动技能」额度是否已用。
func action_skill_quota_spent(unit) -> bool:
	return unit != null and ActionRulesScript.uses_separate_quotas(unit) \
		and bool(unit.action_skill_used_this_turn)


## 变身期间技能栏最下方：不可点击的「七十二变 · 变身中 · 剩 N 回合」。
func transform_locked_entry(unit) -> Dictionary:
	var config = _m.get_node_or_null("/root/ConfigDB")
	var ability: Dictionary = config.get_ability("monkey_enhance_qishier") \
		if config != null else {}
	var turns: int = int(unit.transform_remaining_turns())
	var desc_template := str(tr("ability.monkey_enhance_qishier.locked_desc"))
	var desc := desc_template
	if desc_template.find("%s") >= 0 and desc_template.find("%d") >= 0:
		desc = desc_template % [_transform_target_name(unit), turns]
	return {
		"id": "monkey_enhance_qishier",
		"name": _m._piece_display_name(ability, "monkey_enhance_qishier"),
		"cost": 3,
		"desc": desc,
		"detail": "变身中 · 剩 %d 回合" % turns,
		"subtext": "",
		"kind": "transform",
		"available": false,
	}


func _transform_target_name(unit) -> String:
	var config = _m.get_node_or_null("/root/ConfigDB")
	var piece: Dictionary = config.get_piece(str(unit.def_id)) if config != null else {}
	return _m._piece_display_name(piece, str(unit.def_id))


func qishier_detail(code: String) -> String:
	return DETAIL_TEXT.qishier_detail(code)


## 当前唯一合法目标是否被「连续限制」拦下（只读公开连续记录与 effect 数据）。
## 判定口径与 core ImmobilizeRules.check_target 一致：
## 同一 unit_id、last_index>0、1 <= 己方回合跨度 <= effect.consecutive_turns（缺省 1）。
func immobilize_only_consecutive_target(state, unit, ability: Dictionary) -> bool:
	if state == null or unit == null:
		return false
	var player = state.get_player(str(unit.side))
	if player == null:
		return false
	var last_id := str(player.last_immobilized_unit_id)
	var last_index := int(player.last_immobilized_turn_index)
	var gap := int(player.own_turn_index) - last_index
	var effect := ImmobilizeRulesScript.immobilize_effect(ability)
	var span := clampi(
		int(effect.get("consecutive_turns", 1)), 1, ImmobilizeRulesScript.MAX_TURNS
	)
	if last_id == "" or last_index <= 0 or gap < 1 or gap > span:
		return false
	var targets := ImmobilizeRulesScript.targets(state, unit, ability)
	return targets.size() == 1 and str(targets.values()[0]) == last_id


## 定身术禁用的短状态；连续目标错误单独显示「不能连续定身同一目标」。
func immobilize_detail(code: String) -> String:
	return DETAIL_TEXT.immobilize_detail(code)


## 画地为牢禁用的短状态（罩存在时单独显示「罩剩N」）。
func shield_detail(code: String) -> String:
	return DETAIL_TEXT.shield_detail(code)


## 技能栏悬停描述末尾的完整护罩状态：我方护罩 · 剩 N 回合（目标：XX）。
func shield_status_text(state, shield_info: Dictionary) -> String:
	var remaining := maxi(0, int(shield_info.get("remaining_turns", 0)))
	var target_id := str(shield_info.get("target_id", ""))
	var target_name := target_id
	if state != null and target_id != "":
		var target = state.find_unit(target_id)
		if target != null:
			var config = _m.get_node_or_null("/root/ConfigDB")
			var data: Dictionary = {}
			if config != null:
				data = config.get_hero(str(target.def_id)) if bool(target.is_hero) \
					else config.get_piece(str(target.def_id))
			target_name = _m._piece_display_name(data, str(target.def_id))
	return "我方护罩 · 剩 %d 回合（目标：%s）" % [remaining, target_name]


## 法天象地技能行短状态：释放/变回两态，禁用原因用错误码映射，绝不出现「未接入」。
func fatian_detail(code: String, active: bool) -> String:
	return DETAIL_TEXT.fatian_detail(code, active)


## 形态期间技能行下方「3×3 法相 · ×5 面板 · N 格攻击」，非形态不显示。
## 攻击格按公开形态 attack_radius（含宝器有效射程，decisions/0040）算 =(2R+1)²−3×3，
## 不写死「40」（无宝器 40 / 持定海神针 72）。
func fatian_span_text(unit, _ability: Dictionary) -> String:
	if not FatianRulesScript.is_active(unit):
		return ""
	var mult := FatianDataScript.active_mult(unit)
	var radius := maxi(1, int(FatianDataScript.form_of(unit).get("attack_radius", 3)))
	var cells := (2 * radius + 1) * (2 * radius + 1) - 9
	var span := "%d 格攻击" % cells
	if mult > 0:
		return "3×3 法相 · ×%d 面板 · %s" % [mult, span]
	return "3×3 法相 · %s" % span


func enhancement_detail(code: String) -> String:
	return DETAIL_TEXT.enhancement_detail(code)


func huoyan_detail(code: String) -> String:
	return DETAIL_TEXT.huoyan_detail(code)


## 技能栏第二行：当前标记对象与剩余回合；不在棋盘上显示。
func huoyan_mark_text(state, unit) -> String:
	if state == null or unit == null or not unit.has_mark():
		return "标记：无"
	var target = state.find_unit(str(unit.mark_target_id()))
	if target == null or not target.is_alive():
		return "标记：无"
	var config = _m.get_node_or_null("/root/ConfigDB")
	var data: Dictionary = {}
	if config != null:
		data = config.get_hero(str(target.def_id)) if bool(target.is_hero) \
			else config.get_piece(str(target.def_id))
	var name: String = _m._piece_display_name(data, str(target.def_id))
	var suffix: String = "（英雄）" if bool(target.is_hero) else ""
	return "标记：%s%s · 剩 %d 回合" % [
		name, suffix, unit.mark_remaining_turns()
	]


func cloud_detail(code: String) -> String:
	return DETAIL_TEXT.cloud_detail(code)


func current_skill_entries() -> Array:
	match _m._skill_actor_kind:
		"hero":
			return hero_skill_entries(_m._skill_side)
		"piece":
			var state = _m._current_match_state()
			var unit = state.find_unit(_m._skill_unit_id) if state != null else null
			return piece_skill_entries(unit)
	return []


## 技能主所在的屏幕矩形：英雄取所在格，普通棋子按 footprint 包围盒（多格单位如法天象地
## 3×3 不再让技能栏 / 宝器栏从中心单格展开压住大图）；单格单位回退原 unit.pos 单格，零回归。
func actor_global_rect(unit) -> Rect2:
	if not is_instance_valid(_m._board) or unit == null:
		return Rect2()
	if _m._skill_actor_kind == "hero":
		return _m._board.cell_global_rect(_m._board.hero_cell(_m._skill_side))
	var state = _m._current_match_state()
	var cells: Array = (
		state.board.footprint_of(str(unit.get("battle_unit_id"))) if state != null else []
	)
	if not cells.is_empty():
		var box: Rect2 = _m._board.footprint_global_rect(cells)
		if box.size.x > 0.0 and box.size.y > 0.0:
			return box
	return _m._board.cell_global_rect(unit.pos)


func entry_by_id(skill_id: String) -> Dictionary:
	for entry in current_skill_entries():
		if typeof(entry) == TYPE_DICTIONARY and str(entry.get("id", "")) == skill_id:
			return entry
	return {}
