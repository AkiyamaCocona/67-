extends RefCounted

## 棋子介绍框的数据组装：ConfigDB 数据 + 运行时条目 → 纯显示字典。
## 只读数据，不建节点、不改状态；棋盘/备战席/商店三种来源都从这里出。

const StarRulesScript := preload("res://core/rules/star_rules.gd")
const KeywordRulesScript := preload("res://core/rules/keyword_rules.gd")
const EnhancementRulesScript := preload("res://core/rules/enhancement_rules.gd")
const ImmobilizeRulesScript := preload("res://core/rules/immobilize_rules.gd")
const HaomaoRulesScript := preload("res://core/rules/haomao_rules.gd")
const STATUS_SEAL_VIEW := preload("res://scripts/art/status_seal_view.gd")
const FatianRulesScript := preload("res://core/rules/fatian_rules.gd")
const FatianDataScript := preload("res://core/rules/fatian_rules_data.gd")
const TEXT := preload("res://scripts/ui/piece_info_text.gd")
const SHENWAI_ART := preload("res://scripts/art/shenwai_art.gd")
const COIN_FLIP_HELPER := preload("res://scripts/ui/coin_flip_skill_helper.gd")


static func faction_name(config, piece: Dictionary) -> String:
	var faction_id := str(piece.get("faction", ""))
	if config != null and config.factions.has(faction_id):
		return TEXT.localized_name(config.factions[faction_id], faction_id)
	return faction_id


static func faction_color(config, piece: Dictionary) -> Color:
	var faction_id := str(piece.get("faction", ""))
	if config != null and config.factions.has(faction_id):
		var text := str(config.factions[faction_id].get("color", ""))
		if Color.html_is_valid(text):
			return Color(text)
	return Color("#3f493f")


## 悬停来源 → 显示信息。source: {kind: "board"|"bench"|"shop", unit_id / index}。
## 来源无效（空格、宝箱、单位已消失）返回 {}。
static func resolve(
	config,
	state,
	source: Dictionary,
	display_side: String
) -> Dictionary:
	if state == null:
		return {}
	var kind := str(source.get("kind", ""))
	match kind:
		"board":
			var unit = state.find_unit(str(source.get("unit_id", "")))
			if unit == null or not unit.is_alive():
				return {}
			return for_unit(config, unit, state)
		"bench":
			var player = state.get_player(display_side)
			if player == null:
				return {}
			var index := int(source.get("index", -1))
			if player.is_bench_locked(index) or player.is_bench_empty(index) \
				or player.bench_is_chest(index):
				return {}
			return for_bench(
				config,
				player.bench_piece(index),
				player.bench_star(index),
				player.bench_bonuses(index),
				state.star_scaling,
				player.bench_keywords(index),
				player.bench_enhancements(index)
			)
		"shop":
			var player = state.get_player(display_side)
			if player == null:
				return {}
			var index := int(source.get("index", -1))
			if index < 0 or index >= player.shop_slots.size():
				return {}
			var slot = player.shop_slots[index]
			if typeof(slot) != TYPE_DICTIONARY or slot.is_empty():
				return {}
			return for_shop(
				config,
				str(slot.get("piece_id", "")),
				int(slot.get("star", 1)),
				state.star_scaling
			)
	return {}


## 保护罩（画地为牢）介绍框一行：罩内单位显示 「画地为牢 · 剩 N 回合（无法被选中 · 免疫伤害）」；
## 没有护罩返回空串。只读单位自身 timed_effects，不读隐藏信息。
static func shield_remaining(unit) -> int:
	if unit == null or not unit.has_method("has_protection_shield"):
		return 0
	if not bool(unit.has_protection_shield()):
		return 0
	if not unit.has_method("protection_shield_effect"):
		return 0
	var effect = unit.protection_shield_effect()
	if typeof(effect) != TYPE_DICTIONARY:
		return 0
	return maxi(0, int((effect as Dictionary).get("remaining_turns", 0)))


static func shield_line_for(unit) -> String:
	var remaining := shield_remaining(unit)
	if remaining <= 0:
		return ""
	return "画地为牢 · 剩 %d 回合（无法被选中 · 免疫伤害）" % remaining


## 定身术介绍框一行：被定身单位显示「定身术 · 下回合无法行动」；
## 只读公开定身持续时间，胜利/失败/连续记录都不展示。
static func immobilize_line_for(unit) -> String:
	if not ImmobilizeRulesScript.is_immobilized(unit):
		return ""
	return "定身术 · 下回合无法行动"


## 救命毫毛介绍框一行：无效 / 已失效三态文案，有效或无技能时不显示。
## 只读公开状态（原主绑定 + spent），不读隐藏信息、不判定致命伤害。
static func haomao_line_for(unit) -> String:
	var state := HaomaoRulesScript.state_of(unit)
	match state:
		"invalid":
			return "该技能非原持有者持有，无效果"
		"spent":
			return "已失效：本局不再触发"
		_:
			return ""


## 法天象地介绍框一行：形态期间显示「法天象地 · 3×3 九宫 · N 格攻击」，非形态不显示。
## 攻击格按公开形态 attack_radius（含宝器有效射程，decisions/0040）算 =(2R+1)²−3×3：
## 无宝器 R=3 → 40 格、持定海神针 R=4 → 72 格；不写死「40」。只读公开字段，不显示隐藏信息。
static func fatian_line_for(unit) -> String:
	if not FatianRulesScript.is_active(unit):
		return ""
	var form := FatianDataScript.form_of(unit)
	var radius := maxi(1, int(form.get("attack_radius", 3)))
	var cells := (2 * radius + 1) * (2 * radius + 1) - 9
	return "法天象地 · 3×3 九宫法相 · 面板 ×5 · %d 格攻击" % cells


## 身外化身分身介绍框一行：由 XXX 召唤 · 攻 N / 血 N。
## 只读公开 shenwai_caster_id 与面板数值，不显示隐藏信息。
static func shenwai_line_for(config, unit, state = null) -> String:
	if not SHENWAI_ART.is_clone(unit):
		return ""
	var caster_id := SHENWAI_ART.caster_id_of(unit)
	var caster_name := caster_id
	if state != null and config != null and state.has_method("find_unit"):
		var caster = state.find_unit(caster_id)
		if caster != null:
			var data: Dictionary = config.get_hero(str(caster.def_id)) \
				if bool(caster.get("is_hero")) else config.get_piece(str(caster.def_id))
			caster_name = TEXT.localized_name(data, str(caster.def_id))
	return "身外化身 · 由 %s 召唤 · 攻 %d / 血 %d · 无法被主动操作；回合开始随机向左前／正前／右前移动一格（三方向均被挡则不动）；回合结束在周围 24 格内随机攻击一名敌方棋子（有嘲讽则只能打嘲讽）" % [
		caster_name, int(unit.atk), int(unit.max_hp)
	]


## 金刚不坏（3★ 被动）介绍框一行：受到的伤害减半（向上取整）。未拥有不显示。
static func jingang_line_for(unit) -> String:
	if not STATUS_SEAL_VIEW.has_jingang(unit):
		return ""
	return "金刚不坏：受到的伤害减半（向上取整）"


## 纯被动强化（action_quota，如三头六臂）介绍框一行；
## 数据驱动按强化声明的类别生成，无此类强化返回空串。
static func action_quota_line_for(config, unit) -> String:
	if config == null or unit == null:
		return ""
	var raw = unit.enhancements
	if not (raw is Array):
		return ""
	var lines: Array = []
	for value in raw:
		var enhancement_id := str(value)
		if enhancement_id == "":
			continue
		var ability: Dictionary = config.get_ability(enhancement_id)
		if not EnhancementRulesScript.is_action_quota_ability(ability):
			continue
		var parts: Array = []
		for category in EnhancementRulesScript.action_quota_categories(ability):
			match str(category):
				"move":
					parts.append("移动 1 次")
				"attack":
					parts.append("普攻 1 次")
				"action_skill":
					parts.append("消耗行动的技能 1 个")
		var text := "%s · 被动" % TEXT.localized_name(ability, enhancement_id)
		if not parts.is_empty():
			text += "：" + _join_text(parts, "、")
		lines.append(text)
	return _join_text(lines, "；")


## 卵神两被动（以石击卵？/ 以卵击石？）介绍框 passive_line 片段：
## 按公开能力数据列出名称 + 完整描述（顺序同 abilities），常驻显示，不判召唤失调/冻结。
static func coin_flip_line_for(config, unit) -> String:
	return COIN_FLIP_HELPER.line_for_unit(config, unit)


## 按能力 id 列表生成（复用入口）。
static func coin_flip_line_for_ids(config, ids: Array) -> String:
	return COIN_FLIP_HELPER.line_for_ids(config, ids)


static func _join_text(parts: Array, sep: String) -> String:
	var out := ""
	for part in parts:
		if out != "":
			out += sep
		out += str(part)
	return out


static func for_unit(config, unit, state = null) -> Dictionary:
	var piece: Dictionary = {}
	if config != null:
		piece = config.get_hero(str(unit.def_id)) if bool(unit.is_hero) \
			else config.get_piece(str(unit.def_id))
	var passive_line := action_quota_line_for(config, unit)
	var jingang_line := jingang_line_for(unit)
	if jingang_line != "":
		passive_line = passive_line + ("；" if passive_line != "" else "") + jingang_line
	var coin_flip_line := coin_flip_line_for(config, unit)
	if coin_flip_line != "":
		passive_line = passive_line + ("；" if passive_line != "" else "") + coin_flip_line
	var transform_line := ""
	if unit.is_transformed():
		var info: Dictionary = unit.transform_info()
		var original_id := str(info.get("original_def_id", ""))
		var original_piece: Dictionary = config.get_piece(original_id) if config != null else {}
		var original_name := TEXT.localized_name(original_piece, original_id)
		if original_id == "monkey_king" and original_name == original_id:
			original_name = "猴哥"
		var target_id := str(unit.def_id)
		var target_name := TEXT.localized_name(piece, target_id)
		transform_line = "由猴哥「七十二变」所变 · 原形：%s（%d★）· 复制：%s · 剩余 %d 回合" % [
			original_name,
			int(info.get("original_star", 1)),
			target_name,
			int(info.get("remaining_turns", 0)),
		]
	return build(config, piece, str(unit.def_id), {
		"is_hero": bool(unit.is_hero),
		"side": str(unit.side),
		"star": int(unit.star),
		"rarity": int(unit.rarity),
		"hp": int(unit.hp),
		"max_hp": int(unit.max_hp),
		"atk": int(unit.atk),
		"mov": TEXT.effective_mov(config, unit),
		"rng": int(unit.rng),
		"bonuses": unit.bonuses,
		"ability_bonuses": unit.ability_bonuses,
		"traits": unit.traits,
		"keyword_stacks": unit.keyword_stacks,
		"transform_line": transform_line,
		"shield_line": shield_line_for(unit),
		"passive_line": passive_line,
		"jingang": STATUS_SEAL_VIEW.has_jingang(unit),
		"immobilize_line": immobilize_line_for(unit),
		"haomao_line": haomao_line_for(unit),
		"fatian_line": fatian_line_for(unit),
		"shenwai_line": shenwai_line_for(config, unit, state),
	})


static func for_bench(
	config,
	piece_id: String,
	star: int,
	bonuses: Dictionary,
	star_scaling: Dictionary,
	keywords: Dictionary = {},
	enhancements: Array = []
) -> Dictionary:
	var piece: Dictionary = config.get_piece(piece_id) if config != null else {}
	var stats := StarRulesScript.stats_for(piece, star, star_scaling, bonuses)
	var base: Dictionary = StarRulesScript.base_stats_for(piece, star, star_scaling)
	# 固有词条（traits + keyword_unlocks 按星解锁）+ 三合/装备等额外关键词；
	# trait_rows 只看 opts.traits（2★+ 小雪据此自动出现「闪避 30%」）。
	var innate: Dictionary = KeywordRulesScript.innate_keywords(piece, star)
	var trait_ids: Array = innate.keys()
	for key in keywords:
		var keyword_id := str(key)
		if keyword_id != "" and not trait_ids.has(keyword_id):
			trait_ids.append(keyword_id)
	# 令牌印章需要层数：固有词条打底，备战席保存的完整状态覆盖。
	var stacks: Dictionary = innate
	for key in keywords:
		stacks[str(key)] = int(keywords[key])
	return build(config, piece, piece_id, {
		"star": star,
		"rarity": int(piece.get("rarity", 1)),
		"hp": int(stats.get("hp", 0)),
		"max_hp": int(stats.get("hp", 0)),
		"atk": int(stats.get("atk", 0)),
		"mov": int(base.get("mov", piece.get("stats", {}).get("mov", 0))),
		"rng": int(base.get("rng", piece.get("stats", {}).get("rng", 0))),
		"bonuses": bonuses,
		"traits": trait_ids,
		"keyword_stacks": stacks,
		"jingang": enhancements.has(STATUS_SEAL_VIEW.JINGANG_ID),
	})


static func for_shop(
	config,
	piece_id: String,
	star: int,
	star_scaling: Dictionary
) -> Dictionary:
	return for_bench(config, piece_id, star, {}, star_scaling)


static func build(
	config,
	piece: Dictionary,
	fallback_id: String,
	opts := {}
) -> Dictionary:
	var is_hero := bool(opts.get("is_hero", false))
	var star := clampi(int(opts.get("star", 1)), 1, 3)
	var rarity := maxi(0, int(opts.get("rarity", piece.get("rarity", 1))))
	var stats: Dictionary = piece.get("stats", {})
	var hp := maxi(0, int(opts.get("hp", stats.get("hp", 0))))
	var max_hp := maxi(hp, int(opts.get("max_hp", hp)))
	var atk := maxi(0, int(opts.get("atk", stats.get("atk", 0))))
	var mov := maxi(0, int(opts.get("mov", stats.get("mov", 0))))
	var rng := maxi(0, int(opts.get("rng", stats.get("rng", 0))))
	var raw_bonuses = opts.get("bonuses", {})
	var bonuses: Dictionary = raw_bonuses if typeof(raw_bonuses) == TYPE_DICTIONARY else {}
	var raw_ability_bonuses = opts.get("ability_bonuses", {})
	var ability_bonuses: Dictionary = raw_ability_bonuses \
		if typeof(raw_ability_bonuses) == TYPE_DICTIONARY else {}
	var raw_stacks = opts.get("keyword_stacks", {})
	var keyword_stacks: Dictionary = raw_stacks \
		if typeof(raw_stacks) == TYPE_DICTIONARY else {}

	var rows: Array = [
		{"label": TEXT.STAT_LABELS["hp"], "value": TEXT.hp_text(hp, max_hp)},
		{"label": TEXT.STAT_LABELS["atk"], "value": str(atk)},
		{"label": TEXT.STAT_LABELS["mov"], "value": str(mov)},
		{"label": TEXT.STAT_LABELS["rng"], "value": str(rng)},
	]
	if not is_hero:
		rows.append({"label": "星级", "value": TEXT.star_text(star), "gold": true})

	var faction := faction_name(config, piece)
	var meta := faction
	if is_hero:
		meta = "%s · 英雄" % faction if faction != "" else "英雄"
	else:
		var cost := maxi(0, int(piece.get("cost", 0)))
		meta = "%s · %d 金" % [faction, cost] if faction != "" else "%d 金" % cost

	var skill := TEXT.skill_summary(config, piece, star)
	return {
		"name": TEXT.localized_name(piece, fallback_id),
		"meta": meta,
		"rarity": rarity,
		"star": star,
		"is_hero": is_hero,
		"jingang": bool(opts.get("jingang", false)),
		"side": str(opts.get("side", "player")),
		"piece": piece,
		"color": faction_color(config, piece),
		"hp": hp,
		"max_hp": max_hp,
		"atk": atk,
		"mov": mov,
		"rng": rng,
		"stat_rows": rows,
		"skill_title": str(skill.get("title", "")),
		"skill_desc": str(skill.get("desc", "暂无")),
		"trait_rows": TEXT.trait_rows(config, piece, opts),
		"keyword_stacks": keyword_stacks,
		"bonus_lines": TEXT.bonus_lines(config, bonuses, ability_bonuses),
		"transform_line": str(opts.get("transform_line", "")),
		"shield_line": str(opts.get("shield_line", "")),
		"passive_line": str(opts.get("passive_line", "")),
		"immobilize_line": str(opts.get("immobilize_line", "")),
		"haomao_line": str(opts.get("haomao_line", "")),
		"fatian_line": str(opts.get("fatian_line", "")),
		"shenwai_line": str(opts.get("shenwai_line", "")),
	}



