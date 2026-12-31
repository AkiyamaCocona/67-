extends RefCounted

## 棋子介绍框的文本行组装：技能摘要、词条、永久/技能加成。
## 纯数据转换，不建节点、不改状态；由 piece_info_builder.gd 调用。

const KeywordRulesScript := preload("res://core/rules/keyword_rules.gd")
const AbilityUnlockRulesScript := preload("res://core/rules/ability_unlock_rules.gd")
const MoveThresholdRulesScript := preload("res://core/rules/move_threshold_rules.gd")
const ECHO_HELPER := preload("res://scripts/ui/divine_shield_echo_skill_helper.gd")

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


## 有效移动（介绍框棋盘单位）：低血阈值（胖子「减肥」hp_threshold_move）按当前 hp/max_hp
## 动态计算；无 abilities / 不满足 / 其余棋子保持 base mov（core MoveThresholdRules 权威）。
static func effective_mov(config, unit) -> int:
	var abilities: Dictionary = {}
	if config != null and typeof(config) == TYPE_OBJECT and config.has_method("get"):
		var raw: Variant = config.get("abilities")
		if typeof(raw) == TYPE_DICTIONARY:
			abilities = raw
	return MoveThresholdRulesScript.effective_mov(unit, abilities)


static func hp_text(hp: int, max_hp: int) -> String:
	if max_hp > hp:
		return "%d/%d" % [hp, max_hp]
	return str(hp)


static func star_text(star: int) -> String:
	var safe := clampi(star, 1, 3)
	return "★".repeat(safe) + "☆".repeat(3 - safe)


## 技能摘要：有主动/被动技能时取第一个技能名与描述；只有普攻（或没有技能）时
## 标题留空（介绍框只显示「技 能」+「暂 无」，不再拼「普攻」），描述为「暂无」。
static func skill_summary(config, piece: Dictionary, star := 1) -> Dictionary:
	var ids: Array = []
	# 按星级解锁技能（ability_unlocks，如保安 2★/3★ 安检；1★ 不显示；不硬编码棋子/技能 id）。
	for raw in AbilityUnlockRulesScript.abilities_for_star(piece, star):
		var id := str(raw)
		if id != "" and not ids.has(id):
			ids.append(id)
	for raw in piece.get("skills", []):
		var id := str(raw)
		if id != "" and not ids.has(id):
			ids.append(id)

	var active_name := ""
	var active_descs: Array = []
	for id in ids:
		var ability: Dictionary = config.get_ability(id) if config != null else {}
		var display := localized_name(ability, id)
		if display == id and ECHO_HELPER.is_echo_passive(ability):
			display = ECHO_HELPER.name_for(ability, id)
		var desc := ""
		var desc_key := _description_key_for_star(ability, star)
		if desc_key != "" and not bool(ability.get("placeholder", false)):
			desc = str(TranslationServer.translate(desc_key))
			if (desc == "" or desc == desc_key) and ECHO_HELPER.is_echo_passive(ability):
				desc = ECHO_HELPER.description(ability)
		var is_basic: bool = id == "basic_attack" \
			or str(ability.get("type", "")) == "basic"
		if is_basic:
			continue
		if active_name == "":
			active_name = display
		if desc.strip_edges() != "":
			active_descs.append({"name": display, "desc": desc})

	if active_name != "":
		# 单个技能沿用原描述；多个技能（如小雪被动 + 3★ 主动）逐条「名称：描述」，
		# 保证被动与 3★ 解锁技能同时可辨；1★/2★ 只含已解锁能力（AbilityUnlockRules）。
		var multi := active_descs.size() > 1
		var joined := ""
		for item in active_descs:
			if joined != "":
				joined += "\n"
			var part := str(item["desc"])
			joined += ("%s：%s" % [str(item["name"]), part]) if multi else part
		return {
			"title": active_name,
			"desc": joined if joined != "" else "暂无",
		}
	return {"title": "", "desc": "暂无"}


## 按星级取描述键（通用逻辑，不硬编码棋子/技能 id）：
## ability.description_key_by_star 含当前星级（兼容 str/int 键）非空值优先，否则回退 description_key。
static func _description_key_for_star(ability: Dictionary, star: int) -> String:
	var raw_table = ability.get("description_key_by_star", null)
	if typeof(raw_table) == TYPE_DICTIONARY:
		var table: Dictionary = raw_table
		var key := clampi(int(star), 1, 3)
		for candidate in [str(key), key]:
			if table.has(candidate):
				var value := str(table[candidate])
				if value != "":
					return value
	return str(ability.get("description_key", ""))


static func trait_rows(config, piece: Dictionary, opts: Dictionary) -> Array:
	var ids: Array = []
	var raw = opts.get("traits", piece.get("traits", []))
	if raw is Array:
		for value in raw:
			var id := str(value)
			if id != "" and not ids.has(id):
				ids.append(id)
	var stacks: Dictionary = {}
	var raw_stacks = opts.get("keyword_stacks", {})
	if typeof(raw_stacks) == TYPE_DICTIONARY:
		stacks = raw_stacks
	var star := clampi(int(opts.get("star", 1)), 1, 3)
	var rows: Array = []
	for id in ids:
		var keyword: Dictionary = config.get_keyword(id) if config != null else {}
		var name := localized_name(keyword, id)
		var desc := ""
		var desc_key := str(keyword.get("description_key", ""))
		if desc_key != "":
			var translated := str(TranslationServer.translate(desc_key))
			desc = translated if translated != desc_key else ""
		# 词条一行简写：荆棘 / 减伤这类带数值的词条把数值缀在名字后（荆棘 2、减伤 4）。
		# 运行时没有层数时先按星级取 keyword_values_by_star，再回退棋子数据的 keyword_values。
		var value := maxi(0, int(stacks.get(id, 0)))
		if value <= 0:
			var star_values: Dictionary = KeywordRulesScript.star_keyword_values(piece, star)
			if star_values.has(id):
				value = maxi(1, int(star_values[id]))
			else:
				var raw_values = piece.get("keyword_values", {})
				value = maxi(1, int(raw_values.get(id, 1))) \
					if typeof(raw_values) == TYPE_DICTIONARY else 1
		if id == KeywordRulesScript.THORNS or id == KeywordRulesScript.DAMAGE_CUT:
			name = "%s %d" % [name, maxi(1, value)]
		elif id == KeywordRulesScript.DODGE:
			# 闪避 = 概率百分数（默认 30）：词条行显示「闪避 30%」。
			name = "%s %d%%" % [name, clampi(value, 1, 100)]
		rows.append({"name": name, "desc": desc})
	return rows


## 永久加成与技能伤害加值 → 文本行。
static func bonus_lines(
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
