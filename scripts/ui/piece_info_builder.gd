extends RefCounted

## 棋子介绍框的数据组装：ConfigDB 数据 + 运行时条目 → 纯显示字典。
## 只读数据，不建节点、不改状态；棋盘/备战席/商店三种来源都从这里出。

const StarRulesScript := preload("res://core/rules/star_rules.gd")

const STAT_LABELS := {
	"hp": "生命",
	"atk": "攻击",
	"mov": "移动",
	"rng": "射程",
}


static func localized_name(entry: Dictionary, fallback_id: String) -> String:
	var key := str(entry.get("name_key", ""))
	if key != "":
		var translated := str(TranslationServer.translate(key))
		if translated != "" and translated != key:
			return translated
	return fallback_id


static func faction_name(config, piece: Dictionary) -> String:
	var faction_id := str(piece.get("faction", ""))
	if config != null and config.factions.has(faction_id):
		return localized_name(config.factions[faction_id], faction_id)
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
			return for_unit(config, unit)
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
				state.star_scaling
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


static func for_unit(config, unit) -> Dictionary:
	var piece: Dictionary = {}
	if config != null:
		piece = config.get_hero(str(unit.def_id)) if bool(unit.is_hero) \
			else config.get_piece(str(unit.def_id))
	return build(config, piece, str(unit.def_id), {
		"is_hero": bool(unit.is_hero),
		"side": str(unit.side),
		"star": int(unit.star),
		"rarity": int(unit.rarity),
		"hp": int(unit.hp),
		"max_hp": int(unit.max_hp),
		"atk": int(unit.atk),
		"mov": int(unit.mov),
		"rng": int(unit.rng),
		"bonuses": unit.bonuses,
		"ability_bonuses": unit.ability_bonuses,
	})


static func for_bench(
	config,
	piece_id: String,
	star: int,
	bonuses: Dictionary,
	star_scaling: Dictionary
) -> Dictionary:
	var piece: Dictionary = config.get_piece(piece_id) if config != null else {}
	var stats := StarRulesScript.stats_for(piece, star, star_scaling, bonuses)
	var base: Dictionary = piece.get("stats", {})
	return build(config, piece, piece_id, {
		"star": star,
		"rarity": int(piece.get("rarity", 1)),
		"hp": int(stats.get("hp", 0)),
		"max_hp": int(stats.get("hp", 0)),
		"atk": int(stats.get("atk", 0)),
		"mov": int(base.get("mov", 0)),
		"rng": int(base.get("rng", 0)),
		"bonuses": bonuses,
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

	var rows: Array = [
		{"label": STAT_LABELS["hp"], "value": _hp_text(hp, max_hp)},
		{"label": STAT_LABELS["atk"], "value": str(atk)},
		{"label": STAT_LABELS["mov"], "value": str(mov)},
		{"label": STAT_LABELS["rng"], "value": str(rng)},
	]
	if not is_hero:
		rows.append({"label": "星级", "value": _star_text(star), "gold": true})

	var faction := faction_name(config, piece)
	var meta := faction
	if is_hero:
		meta = "%s · 英雄" % faction if faction != "" else "英雄"
	else:
		var cost := maxi(0, int(piece.get("cost", 0)))
		meta = "%s · %d 金" % [faction, cost] if faction != "" else "%d 金" % cost

	var skill := _skill_summary(config, piece)
	return {
		"name": localized_name(piece, fallback_id),
		"meta": meta,
		"rarity": rarity,
		"star": star,
		"is_hero": is_hero,
		"side": str(opts.get("side", "player")),
		"piece": piece,
		"color": faction_color(config, piece),
		"hp": hp,
		"max_hp": max_hp,
		"atk": atk,
		"mov": mov,
		"rng": rng,
		"stat_rows": rows,
		"skill_title": str(skill.get("title", "技能")),
		"skill_desc": str(skill.get("desc", "暂无")),
		"bonus_lines": _bonus_lines(config, bonuses, ability_bonuses),
	}


static func _hp_text(hp: int, max_hp: int) -> String:
	if max_hp > hp:
		return "%d/%d" % [hp, max_hp]
	return str(hp)


static func _star_text(star: int) -> String:
	var safe := clampi(star, 1, 3)
	return "★".repeat(safe) + "☆".repeat(3 - safe)


## 技能摘要：有主动技能时取第一个主动技能名与描述；只有普攻时描述为「暂无」。
static func _skill_summary(config, piece: Dictionary) -> Dictionary:
	var ids: Array = []
	for raw in piece.get("abilities", []):
		var id := str(raw)
		if id != "" and not ids.has(id):
			ids.append(id)
	for raw in piece.get("skills", []):
		var id := str(raw)
		if id != "" and not ids.has(id):
			ids.append(id)

	var basic_name := ""
	var active_name := ""
	var active_descs: Array = []
	for id in ids:
		var ability: Dictionary = config.get_ability(id) if config != null else {}
		var display := localized_name(ability, id)
		var desc := ""
		var desc_key := str(ability.get("description_key", ""))
		if desc_key != "" and not bool(ability.get("placeholder", false)):
			desc = str(TranslationServer.translate(desc_key))
		var is_basic: bool = id == "basic_attack" \
			or str(ability.get("type", "")) == "basic"
		if is_basic:
			if basic_name == "":
				basic_name = display
			continue
		if active_name == "":
			active_name = display
		if desc.strip_edges() != "":
			active_descs.append(desc)

	if active_name != "":
		var joined := ""
		for desc in active_descs:
			if joined != "":
				joined += "\n"
			joined += str(desc)
		return {
			"title": active_name,
			"desc": joined if joined != "" else "暂无",
		}
	return {"title": basic_name if basic_name != "" else "技能", "desc": "暂无"}


static func _bonus_lines(
	config,
	bonuses: Dictionary,
	ability_bonuses: Dictionary
) -> Array:
	var lines: Array = []
	var order := ["hp", "atk", "mov", "rng"]
	for key in order:
		var value := int(bonuses.get(key, 0))
		if value != 0:
			lines.append("%s %s" % [str(STAT_LABELS.get(key, key)), _signed(value)])
	for key in bonuses:
		var text_key := str(key)
		if order.has(text_key):
			continue
		var value := int(bonuses[key])
		if value != 0:
			lines.append("%s %s" % [text_key, _signed(value)])
	for ability_id in ability_bonuses:
		var amount := int(ability_bonuses[ability_id])
		if amount == 0:
			continue
		var ability: Dictionary = config.get_ability(str(ability_id)) if config != null else {}
		var name := localized_name(ability, str(ability_id))
		lines.append("%s 伤害 +%d" % [name, amount])
	return lines


static func _signed(value: int) -> String:
	return "+%d" % value if value > 0 else str(value)
