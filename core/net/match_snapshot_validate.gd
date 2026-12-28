extends RefCounted

## 快照校验：字段类型、范围、重复 id/坐标；不信任客机收到的任何字段。
## 由 match_snapshot.gd 的 is_valid() 与应用入口调用；不碰节点/RPC/文件。

const FORMAT := preload("res://core/net/match_snapshot_format.gd")
const StealthRulesScript := preload("res://core/rules/stealth_rules.gd")
const ProtectionShieldRulesScript := preload("res://core/rules/protection_shield_rules.gd")

## 抛硬币事件全局累积上限（防御性；正常对局远低于此）。
## 30 回合 × 风怒/镜像同批最多 2 条/次也仅数百条，4096 足以覆盖全量累积，
## 同时挡住恶意超长数组（DoS），不与 0044 §8 的「全量累积」契约冲突。
const COINFLIP_EVENTS_MAX := 4096


static func is_valid(snapshot: Dictionary) -> bool:
	if snapshot.is_empty():
		return false
	if not _is_number(snapshot.get("format", null)) \
		or not FORMAT.ACCEPTED_FORMATS.has(int(snapshot.get("format", 0))):
		return false
	if not _is_number(snapshot.get("round", null)) or int(snapshot.get("round", 0)) < 1:
		return false
	if not _is_number(snapshot.get("max_rounds", null)) or int(snapshot.get("max_rounds", 0)) < 1:
		return false
	if not FORMAT.SIDES.has(str(snapshot.get("active_side", ""))):
		return false
	if not FORMAT.SIDES.has(str(snapshot.get("first_side", ""))):
		return false
	if not FORMAT.PHASES.has(str(snapshot.get("phase", ""))):
		return false
	if not FORMAT.WINNERS.has(str(snapshot.get("winner", ""))):
		return false

	var heroes = snapshot.get("heroes", {})
	if typeof(heroes) != TYPE_DICTIONARY:
		return false
	for side in FORMAT.SIDES:
		if not heroes.has(side):
			continue
		var info = heroes[side]
		if typeof(info) != TYPE_DICTIONARY:
			return false
		for key in ["hp", "max_hp"]:
			if not _is_number(info.get(key, null)):
				return false

	var players = snapshot.get("players", {})
	if typeof(players) != TYPE_DICTIONARY:
		return false
	for side in FORMAT.SIDES:
		if not players.has(side):
			continue
		var player_info = players[side]
		if typeof(player_info) != TYPE_DICTIONARY:
			return false
		for key in ["gold", "own_turn_index", "shop_level", "shop_upgrade_discount"]:
			if not _is_number(player_info.get(key, null)):
				return false
		if player_info.has("bench_unlocked"):
			var unlocked = player_info.get("bench_unlocked")
			if not _is_number(unlocked) or int(unlocked) < 0 or int(unlocked) > 8:
				return false
		if player_info.has("shop_locked") and typeof(player_info.get("shop_locked")) != TYPE_BOOL:
			return false
		if player_info.has("shop_slots") and not _is_valid_shop_slots(player_info.get("shop_slots")):
			return false
		if player_info.has("bench") and not _is_valid_bench(player_info.get("bench")):
			return false
		if player_info.has("protection_shield_casts_this_turn"):
			var shield_casts = player_info.get("protection_shield_casts_this_turn")
			if not _is_number(shield_casts) \
				or int(shield_casts) < 0 or int(shield_casts) > 99:
				return false
		# 定身术连续限制记录：缺省兼容，字段存在时校验形状（公开信息）。
		if player_info.has("last_immobilized_unit_id") \
			and typeof(player_info.get("last_immobilized_unit_id")) != TYPE_STRING:
			return false
		if player_info.has("last_immobilized_turn_index"):
			var last_index = player_info.get("last_immobilized_turn_index")
			if not _is_number(last_index) or int(last_index) < 0:
				return false

	var pending_merge = snapshot.get("pending_merge", {})
	if typeof(pending_merge) != TYPE_DICTIONARY:
		return false
	if not pending_merge.is_empty():
		if not FORMAT.SIDES.has(str(pending_merge.get("side", ""))):
			return false
		if str(pending_merge.get("piece_id", "")) == "":
			return false
		if not _is_number(pending_merge.get("star", null)):
			return false
		if not _is_bonuses(pending_merge.get("bonuses", {})):
			return false
		if pending_merge.has("enhancements") \
			and not _is_enhancements(pending_merge.get("enhancements")):
			return false
		if pending_merge.has("stealth") and not _is_stealth(pending_merge.get("stealth")):
			return false
		if pending_merge.has("keywords") and not _is_keyword_stacks(pending_merge.get("keywords")):
			return false
		if pending_merge.has("treasure_id") and not _is_treasure_id(pending_merge.get("treasure_id")):
			return false
		if pending_merge.has("enhancement_origins") \
			and not _is_enhancement_origins(pending_merge.get("enhancement_origins")):
			return false
		if pending_merge.has("haomao_spent") \
			and typeof(pending_merge.get("haomao_spent")) != TYPE_BOOL:
			return false
		# 三合结果预留的新 unit_id（安检墙转绑 / 毫毛救回保留原 id 时由核心写入，可选）：
		# 缺省容忍（旧快照 / 普通三合无该字段）；存在时必须为非空 String 且长度 <= 64。
		if pending_merge.has("unit_id"):
			var pending_unit_id = pending_merge.get("unit_id")
			if typeof(pending_unit_id) != TYPE_STRING or str(pending_unit_id) == "" \
				or str(pending_unit_id).length() > 64:
				return false
	var pending_chest = snapshot.get("pending_chest", {})
	if typeof(pending_chest) != TYPE_DICTIONARY:
		return false
	if not pending_chest.is_empty():
		if not FORMAT.SIDES.has(str(pending_chest.get("side", ""))):
			return false
		if not _is_number(pending_chest.get("index", null)):
			return false
	if not _is_number(snapshot.get("merge_seq", 0)):
		return false
	if typeof(snapshot.get("merge_events", [])) != TYPE_ARRAY:
		return false
	if not _is_number(snapshot.get("ability_seq", 0)):
		return false
	if typeof(snapshot.get("ability_events", [])) != TYPE_ARRAY:
		return false
	if not _is_number(snapshot.get("cloud_seq", 0)):
		return false
	if typeof(snapshot.get("cloud_events", [])) != TYPE_ARRAY:
		return false
	if not _is_number(snapshot.get("huoyan_seq", 0)):
		return false
	if typeof(snapshot.get("huoyan_events", [])) != TYPE_ARRAY:
		return false
	if not _is_number(snapshot.get("transform_seq", 0)):
		return false
	if typeof(snapshot.get("transform_events", [])) != TYPE_ARRAY:
		return false
	if not _is_number(snapshot.get("shield_seq", 0)):
		return false
	if typeof(snapshot.get("shield_events", [])) != TYPE_ARRAY:
		return false
	# 定身术：可选字段风格（缺省兼容）；seq >= 0，事件形状校验。
	if snapshot.has("immobilize_seq"):
		var immobilize_seq = snapshot.get("immobilize_seq")
		if not _is_number(immobilize_seq) or int(immobilize_seq) < 0:
			return false
	if snapshot.has("immobilize_events") \
		and not _is_immobilize_events(snapshot.get("immobilize_events")):
		return false
	# 救命毫毛（format 23）：seq >= 0，救回事件形状校验；字段缺省兼容旧快照。
	if snapshot.has("haomao_seq"):
		var haomao_seq = snapshot.get("haomao_seq")
		if not _is_number(haomao_seq) or int(haomao_seq) < 0:
			return false
	if snapshot.has("haomao_events") \
		and not _is_haomao_events(snapshot.get("haomao_events")):
		return false
	# 荆棘（format 24）：seq >= 0，事件形状校验；字段缺省兼容旧快照。
	if snapshot.has("thorns_seq"):
		var thorns_seq = snapshot.get("thorns_seq")
		if not _is_number(thorns_seq) or int(thorns_seq) < 0:
			return false
	if snapshot.has("thorns_events") \
		and not _is_thorns_events(snapshot.get("thorns_events")):
		return false
	# 攻击（format 27）：可选字段，缺省兼容 format 26；seq >= 0、事件形状校验。
	if snapshot.has("attack_seq"):
		var attack_seq = snapshot.get("attack_seq")
		if not _is_number(attack_seq) or int(attack_seq) < 0:
			return false
	if snapshot.has("attack_events") \
		and not _is_attack_events(snapshot.get("attack_events")):
		return false
	# 法天象地（format 25）：可选字段，缺省兼容 format 24；seq >= 0、事件形状校验。
	if snapshot.has("fatian_seq"):
		var fatian_seq = snapshot.get("fatian_seq")
		if not _is_number(fatian_seq) or int(fatian_seq) < 0:
			return false
	if snapshot.has("fatian_events") \
		and not _is_fatian_events(snapshot.get("fatian_events")):
		return false
	# 身外化身（format 28）：可选字段，缺省兼容 format 27；seq >= 0、事件形状校验。
	if snapshot.has("shenwai_seq"):
		var shenwai_seq = snapshot.get("shenwai_seq")
		if not _is_number(shenwai_seq) or int(shenwai_seq) < 0:
			return false
	if snapshot.has("shenwai_events") \
		and not _is_shenwai_events(snapshot.get("shenwai_events")):
		return false
	# 卵神抛硬币（format 29）：可选字段，缺省兼容 format 28（两者皆缺 → seq 0 / 空）。
	# 契约（0044 §8）：顶层全量累积、seq == events.size()；只出现其一或长度不一致都拒绝。
	# 旧快照（format 28 及更早）无这两个字段 → 整段跳过，仍合法。
	if snapshot.has("coinflip_seq") or snapshot.has("coinflip_events"):
		if not snapshot.has("coinflip_seq") or not snapshot.has("coinflip_events"):
			return false
		var coinflip_seq = snapshot.get("coinflip_seq")
		if not _is_number(coinflip_seq) or int(coinflip_seq) < 0:
			return false
		if not _is_coinflip_events(snapshot.get("coinflip_events")):
			return false
		if int(coinflip_seq) != (snapshot.get("coinflip_events") as Array).size():
			return false
	# 反击（format 30）：可选字段，缺省兼容 format 29（两者皆缺 → seq 0 / 空）。
	# 契约：顶层全量累积、seq == events.size()；只出现其一或长度不一致都拒绝。
	# 旧快照（format 29）无这两个字段 → 整段跳过，仍合法。
	if snapshot.has("counterattack_seq") or snapshot.has("counterattack_events"):
		if not snapshot.has("counterattack_seq") or not snapshot.has("counterattack_events"):
			return false
		var counterattack_seq = snapshot.get("counterattack_seq")
		if not _is_number(counterattack_seq) or int(counterattack_seq) < 0:
			return false
		if not _is_counterattack_events(snapshot.get("counterattack_events")):
			return false
		if int(counterattack_seq) != (snapshot.get("counterattack_events") as Array).size():
			return false
	# 安检墙（format 31）：可选字段，缺省兼容 format 30（全缺 → seq 0 / 空事件）。
	# wall_seq / wall_events 成对存在、seq >= 0 且 == size；walls 的跨表重叠校验见
	# units + board_cells 之后（墙格不得压单位/多格占位/地面宝器/其它墙）。
	if snapshot.has("wall_seq") or snapshot.has("wall_events"):
		if not snapshot.has("wall_seq") or not snapshot.has("wall_events"):
			return false
		var wall_seq = snapshot.get("wall_seq")
		if not _is_number(wall_seq) or int(wall_seq) < 0:
			return false
		if not _is_valid_wall_events(snapshot.get("wall_events")):
			return false
		if int(wall_seq) != (snapshot.get("wall_events") as Array).size():
			return false

	var sold_out = snapshot.get("shop_sold_out", {})
	if typeof(sold_out) != TYPE_DICTIONARY:
		return false
	for piece_id in sold_out:
		if typeof(sold_out[piece_id]) != TYPE_BOOL:
			return false

	if snapshot.has("shop_pool_remaining"):
		var remaining = snapshot.get("shop_pool_remaining")
		if typeof(remaining) != TYPE_DICTIONARY:
			return false
		for piece_id in remaining:
			if not _is_number(remaining[piece_id]) or int(remaining[piece_id]) < 0:
				return false

	var units = snapshot.get("units", null)
	if typeof(units) != TYPE_ARRAY:
		return false
	var seen_ids: Dictionary = {}
	var seen_cells: Dictionary = {}
	var unit_entries: Dictionary = {}
	for entry in units:
		if not _is_valid_unit(entry):
			return false
		var unit_id := str(entry.get("id", ""))
		if seen_ids.has(unit_id):
			return false
		seen_ids[unit_id] = true
		unit_entries[unit_id] = entry
		var pos: Dictionary = entry.get("pos", {})
		var cell_key := "%d,%d" % [int(pos.get("col", 0)), int(pos.get("row", 0))]
		if seen_cells.has(cell_key):
			return false
		seen_cells[cell_key] = true

	# 身外化身（format 28）：分身的施法者若也在快照里，必须与分身同阵营（错误 side 拒绝）。
	# 施法者已阵亡/离场（不在快照）时不拦，兼容召唤者死亡后分身残留的局面。
	for entry in units:
		var caster_id := str(entry.get("shenwai_caster_id", ""))
		if caster_id == "" or caster_id == str(entry.get("id", "")):
			continue
		if unit_entries.has(caster_id) \
			and str((unit_entries[caster_id] as Dictionary).get("side", "")) \
				!= str(entry.get("side", "")):
			return false

	# 法天象地逐格占位表：9 格同 unit_id（须存在于 units），格子不与地面宝器重叠。
	# format 24 缺省兼容：字段不存在时跳过，仍按 units[].pos 推出占格。
	if snapshot.has("board_cells"):
		var board_cells = snapshot.get("board_cells")
		if not _is_valid_board_cells(board_cells, seen_ids):
			return false
		for entry in board_cells:
			if typeof(entry) != TYPE_DICTIONARY:
				continue
			var info_cell: Dictionary = entry
			seen_cells["%d,%d" % [
				int(info_cell.get("col", 0)), int(info_cell.get("row", 0))
			]] = true

	# 安检墙（format 31）：walls 可选（缺省兼容 format 30）；在 units + board_cells 之后校验，
	# 墙格不得压单位/多格占位、两墙之间也不得共享格；通过后写入 seen_cells，供地面宝器复用
	# 同一套「不得重叠」机制（墙格不可放地面宝器，反之亦然）。
	if snapshot.has("walls"):
		var walls_value = snapshot.get("walls")
		if not _is_valid_walls(walls_value, seen_cells):
			return false
		for entry in walls_value:
			if typeof(entry) != TYPE_DICTIONARY:
				continue
			for item in (entry as Dictionary).get("cells", []):
				var wall_cell := _wall_cell_vec(item)
				seen_cells["%d,%d" % [wall_cell.x, wall_cell.y]] = true

	if not _is_valid_ground_treasures(
		snapshot.get("ground_treasures", []), seen_cells
	):
		return false
	if not _is_valid_protection_shields(
		snapshot.get("protection_shields", []), unit_entries
	):
		return false

	return true


## 保护罩公开条目：{caster_id, side, owner_side, target_id, target_side, col, row,
## remaining_turns, max_turns, is_hero_shield, enhancement_id, effect_id}；
## 目标必须存在于 units 且存活、坐标一致、每目标最多 1 个。
static func _is_valid_protection_shields(value: Variant, unit_entries: Dictionary) -> bool:
	if typeof(value) != TYPE_ARRAY:
		return false
	if (value as Array).size() > 64:
		return false
	var seen_targets: Dictionary = {}
	for raw in value:
		if typeof(raw) != TYPE_DICTIONARY:
			return false
		var info: Dictionary = raw
		var target_id = info.get("target_id", null)
		if typeof(target_id) != TYPE_STRING or str(target_id) == "" \
			or str(target_id).length() > 64:
			return false
		if seen_targets.has(str(target_id)) or not unit_entries.has(str(target_id)):
			return false
		seen_targets[str(target_id)] = true
		var unit_info: Dictionary = unit_entries[str(target_id)]
		if not bool(unit_info.get("alive", false)):
			return false
		var target_side = info.get("target_side", null)
		if typeof(target_side) != TYPE_STRING \
			or not FORMAT.SIDES.has(str(target_side)):
			return false
		var unit_side := str(unit_info.get("side", ""))
		if str(target_side) != unit_side:
			return false
		var side = info.get("side", null)
		if typeof(side) != TYPE_STRING or not FORMAT.SIDES.has(str(side)):
			return false
		if str(side) != unit_side:
			return false
		var owner_side = info.get("owner_side", null)
		if typeof(owner_side) != TYPE_STRING \
			or not FORMAT.SIDES.has(str(owner_side)) \
			or str(owner_side) != str(side):
			return false
		var caster_id = info.get("caster_id", null)
		if typeof(caster_id) != TYPE_STRING or str(caster_id) == "" \
			or str(caster_id).length() > 64:
			return false
		var col = info.get("col", null)
		var row = info.get("row", null)
		if not _is_number(col) or not _is_number(row):
			return false
		if int(col) < 0 or int(row) < 0 or int(col) > 255 or int(row) > 255:
			return false
		var pos: Dictionary = unit_info.get("pos", {})
		if int(col) != int(pos.get("col", -1)) or int(row) != int(pos.get("row", -1)):
			return false
		var remaining = info.get("remaining_turns", null)
		var max_turns = info.get("max_turns", null)
		if not _is_number(remaining) or not _is_number(max_turns):
			return false
		var remaining_turns := int(remaining)
		var max_turns_value := int(max_turns)
		if remaining_turns < 1 or max_turns_value < remaining_turns \
			or max_turns_value > ProtectionShieldRulesScript.MAX_TURNS:
			return false
		if typeof(info.get("is_hero_shield", null)) != TYPE_BOOL:
			return false
		if bool(info.get("is_hero_shield", false)) != bool(unit_info.get("is_hero", false)):
			return false
		var enhancement_id = info.get("enhancement_id", null)
		if typeof(enhancement_id) != TYPE_STRING or str(enhancement_id) == "" \
			or str(enhancement_id).length() > 64:
			return false
		if not _is_number(info.get("effect_id", null)):
			return false
	return true


## 地面宝器：{col,row,treasure_id,enhancements} 数组；不能与单位同格、不能重复格。
static func _is_valid_ground_treasures(value: Variant, unit_cells: Dictionary) -> bool:
	if typeof(value) != TYPE_ARRAY:
		return false
	var seen: Dictionary = {}
	for entry in value:
		if typeof(entry) != TYPE_DICTIONARY:
			return false
		var info: Dictionary = entry
		var col = info.get("col", null)
		var row = info.get("row", null)
		if not _is_number(col) or not _is_number(row):
			return false
		if int(col) < 0 or int(row) < 0 or int(col) > 255 or int(row) > 255:
			return false
		var key := "%d,%d" % [int(col), int(row)]
		if seen.has(key) or unit_cells.has(key):
			return false
		seen[key] = true
		var treasure_id = info.get("treasure_id", "")
		if typeof(treasure_id) != TYPE_STRING or str(treasure_id) == "" \
			or str(treasure_id).length() > 64:
			return false
		if info.has("enhancements") and not _is_enhancements(info.get("enhancements")):
			return false
		if seen.size() > 64:
			return false
	return true


static func _is_valid_bench(bench: Variant) -> bool:
	if typeof(bench) != TYPE_ARRAY:
		return false
	if (bench as Array).size() > 8:
		return false
	for value in bench:
		if typeof(value) != TYPE_DICTIONARY:
			return false
		if value.is_empty():
			continue
		if str(value.get("kind", "")) == "chest":
			if not _is_number(value.get("rarity", null)):
				return false
			var rarity := int(value.get("rarity", 0))
			if rarity < 1 or rarity > 5:
				return false
			if value.has("choices") and not _is_string_array(value.get("choices")):
				return false
			continue
		if str(value.get("piece_id", "")) == "":
			return false
		if not _is_number(value.get("star", null)):
			return false
		if not _is_bonuses(value.get("bonuses", {})):
			return false
		if value.has("enhancements") and not _is_enhancements(value.get("enhancements")):
			return false
		if value.has("stealth") and not _is_stealth(value.get("stealth")):
			return false
		if value.has("keywords") and not _is_keyword_stacks(value.get("keywords")):
			return false
		if value.has("treasure_id") and not _is_treasure_id(value.get("treasure_id")):
			return false
		if value.has("unit_id"):
			var bench_unit_id = value.get("unit_id")
			if typeof(bench_unit_id) != TYPE_STRING or str(bench_unit_id) == "" \
				or str(bench_unit_id).length() > 64:
				return false
		if value.has("entry_seq"):
			var seq = value.get("entry_seq")
			if not _is_number(seq) or int(seq) < 0:
				return false
		if value.has("enhancement_origins") \
			and not _is_enhancement_origins(value.get("enhancement_origins")):
			return false
		if value.has("haomao_spent") and typeof(value.get("haomao_spent")) != TYPE_BOOL:
			return false
	return true


## 原持有者绑定：技能 id -> origin unit_id（字符串 → 字符串，长度受限）。
static func _is_enhancement_origins(value: Variant) -> bool:
	if typeof(value) != TYPE_DICTIONARY:
		return false
	var entries: Dictionary = value
	if entries.size() > 32:
		return false
	for key in entries:
		if typeof(key) != TYPE_STRING and typeof(key) != TYPE_STRING_NAME:
			return false
		if str(key).length() > 64:
			return false
		if typeof(entries[key]) != TYPE_STRING or str(entries[key]).length() > 64:
			return false
	return true


static func _is_string_array(value: Variant) -> bool:
	if typeof(value) != TYPE_ARRAY:
		return false
	var list: Array = value
	if list.size() > 8:
		return false
	for item in list:
		if typeof(item) != TYPE_STRING or str(item) == "":
			return false
	return true


static func _is_valid_shop_slots(slots: Variant) -> bool:
	if typeof(slots) != TYPE_ARRAY:
		return false
	for slot in slots:
		if typeof(slot) != TYPE_DICTIONARY:
			return false
		if slot.is_empty():
			continue
		if str(slot.get("piece_id", "")) == "":
			return false
		if not _is_number(slot.get("star", null)):
			return false
	return true


static func _is_valid_unit(entry: Variant) -> bool:
	if typeof(entry) != TYPE_DICTIONARY:
		return false
	if str(entry.get("id", "")) == "":
		return false
	if not FORMAT.SIDES.has(str(entry.get("side", ""))):
		return false
	if typeof(entry.get("is_hero", null)) != TYPE_BOOL:
		return false
	if typeof(entry.get("alive", null)) != TYPE_BOOL:
		return false
	var pos = entry.get("pos", null)
	if typeof(pos) != TYPE_DICTIONARY:
		return false
	var col = pos.get("col", null)
	var row = pos.get("row", null)
	if not _is_number(col) or not _is_number(row):
		return false
	if int(col) < 0 or int(row) < 0 or int(col) > 255 or int(row) > 255:
		return false
	for key in FORMAT.UNIT_NUMERIC_FIELDS:
		if not _is_number(entry.get(key, null)):
			return false
	for key in FORMAT.UNIT_FLOAT_FIELDS:
		if not _is_number(entry.get(key, null)):
			return false
	for key in ["tags", "abilities"]:
		if typeof(entry.get(key, null)) != TYPE_ARRAY:
			return false
	if entry.has("traits") and typeof(entry.get("traits")) != TYPE_ARRAY:
		return false
	if entry.has("keyword_stacks") and not _is_keyword_stacks(entry.get("keyword_stacks")):
		return false
	if entry.has("moved") and typeof(entry.get("moved")) != TYPE_BOOL:
		return false
	if not _is_bonuses(entry.get("bonuses", {})):
		return false
	if not _is_ability_bonuses(entry.get("ability_bonuses", {})):
		return false
	if entry.has("enhancements") and not _is_enhancements(entry.get("enhancements")):
		return false
	if entry.has("treasure_id") and not _is_treasure_id(entry.get("treasure_id")):
		return false
	if entry.has("cloud_used") and typeof(entry.get("cloud_used")) != TYPE_BOOL:
		return false
	if entry.has("action_skill_used") and typeof(entry.get("action_skill_used")) != TYPE_BOOL:
		return false
	if entry.has("action_quotas") and not _is_action_quotas(entry.get("action_quotas")):
		return false
	# 定身术剩余完整回合数：可选字段，缺省兼容；存在时须为 0..12 的数字。
	if entry.has("immobilized_turns"):
		var immobilized_turns = entry.get("immobilized_turns")
		if not _is_number(immobilized_turns) \
			or int(immobilized_turns) < 0 or int(immobilized_turns) > 12:
			return false
	if not _is_stealth(entry.get("stealth", 0)):
		return false
	if typeof(entry.get("mark_target", "")) != TYPE_STRING:
		return false
	if int(entry.get("mark_turns", 0)) < 0 or int(entry.get("mark_turns", 0)) > 12:
		return false
	if entry.has("huoyan_used") and typeof(entry.get("huoyan_used")) != TYPE_BOOL:
		return false
	if entry.has("entry_seq") and not _is_number(entry.get("entry_seq")):
		return false
	if entry.has("transform") and not _is_transform_info(entry.get("transform")):
		return false
	# 救命毫毛：绑定字典与三态（可选字段，缺省兼容旧快照）。
	if entry.has("enhancement_origins") \
		and not _is_enhancement_origins(entry.get("enhancement_origins")):
		return false
	if entry.has("haomao_state"):
		var state_value = entry.get("haomao_state")
		if typeof(state_value) != TYPE_STRING \
			or not FORMAT.HAOMAO_STATES.has(str(state_value)):
			return false
	# 状态印章容器（format 24）：可选字段，缺省兼容旧快照；
	# 只接受固定键 ding/jin，值为非负整数序号。
	if entry.has("status_seal_order") \
		and not _is_status_seal_order(entry.get("status_seal_order")):
		return false
	# 法天象地形态（format 25）：可选字段，缺省兼容旧快照。
	if entry.has("fatian") and not _is_fatian_state(entry.get("fatian")):
		return false
	# 身外化身（format 28）：两个可选公开字段，缺省兼容 format 27。
	for field in FORMAT.SHENWAI_UNIT_STRING_FIELDS:
		if entry.has(field) \
			and (typeof(entry.get(field)) != TYPE_STRING \
				or str(entry.get(field)).length() > 64):
			return false
	for field in FORMAT.SHENWAI_UNIT_NUMERIC_FIELDS:
		if entry.has(field):
			var amount = entry.get(field)
			if not _is_number(amount) or int(amount) < 0:
				return false
	var star_value := int(entry.get("star", 1))
	if star_value < 1 or star_value > 3:
		return false
	return true


static func _is_bonuses(value: Variant) -> bool:
	if typeof(value) != TYPE_DICTIONARY:
		return false
	for key in value:
		var amount = value[key]
		if typeof(amount) != TYPE_INT and typeof(amount) != TYPE_FLOAT:
			return false
	return true


## 筋斗云强化：非空、不重复的字符串数组。
static func _is_enhancements(value: Variant) -> bool:
	if typeof(value) != TYPE_ARRAY:
		return false
	var seen: Dictionary = {}
	for item in value:
		if typeof(item) != TYPE_STRING or str(item) == "":
			return false
		if seen.has(str(item)):
			return false
		seen[str(item)] = true
		if seen.size() > 32:
			return false
	return true


## 独立行动额度：空字典，或 {move/attack/action_skill: bool}（键名只允许这三个，值必须布尔）。
static func _is_action_quotas(value: Variant) -> bool:
	if typeof(value) != TYPE_DICTIONARY:
		return false
	var quotas: Dictionary = value
	if quotas.size() > FORMAT.ACTION_QUOTA_CATEGORIES.size():
		return false
	for key in quotas:
		if typeof(key) != TYPE_STRING and typeof(key) != TYPE_STRING_NAME:
			return false
		if not FORMAT.ACTION_QUOTA_CATEGORIES.has(str(key)):
			return false
		if typeof(quotas[key]) != TYPE_BOOL:
			return false
	return true


## 宝器 id：空字符串（未装备）或非空字符串。
static func _is_treasure_id(value: Variant) -> bool:
	return typeof(value) == TYPE_STRING and str(value).length() <= 64


## 隐身剩余完整回合数：0–MAX_TURNS 的数字。
static func _is_stealth(value: Variant) -> bool:
	if not _is_number(value):
		return false
	return int(value) >= 0 and int(value) <= StealthRulesScript.MAX_TURNS


## 七十二变公开信息：空字典或 {target_def_id, original_def_id, original_star, remaining_turns}。
static func _is_transform_info(value: Variant) -> bool:
	if typeof(value) != TYPE_DICTIONARY:
		return false
	var info: Dictionary = value
	if info.is_empty():
		return true
	if typeof(info.get("target_def_id", null)) != TYPE_STRING \
		or str(info.get("target_def_id", "")) == "":
		return false
	if typeof(info.get("original_def_id", null)) != TYPE_STRING \
		or str(info.get("original_def_id", "")) == "":
		return false
	if not _is_number(info.get("original_star", null)):
		return false
	if int(info.get("original_star", 0)) < 1 or int(info.get("original_star", 0)) > 3:
		return false
	if not _is_number(info.get("remaining_turns", null)):
		return false
	var turns := int(info.get("remaining_turns", 0))
	return turns >= 0 and turns <= 12


## 关键词层数：字符串键 → 1–99 的整数。
static func _is_keyword_stacks(value: Variant) -> bool:
	if typeof(value) != TYPE_DICTIONARY:
		return false
	var entries: Dictionary = value
	if entries.size() > 16:
		return false
	for key in entries:
		if typeof(key) != TYPE_STRING and typeof(key) != TYPE_STRING_NAME:
			return false
		if not _is_number(entries[key]):
			return false
		var amount := int(entries[key])
		if amount < 1 or amount > 99:
			return false
	return true


## 主动技能永久加值：字符串键 → 非负数字。
static func _is_ability_bonuses(value: Variant) -> bool:
	if typeof(value) != TYPE_DICTIONARY:
		return false
	for key in value:
		if typeof(key) != TYPE_STRING and typeof(key) != TYPE_STRING_NAME:
			return false
		if not _is_number(value[key]) or int(value[key]) < 0:
			return false
	return true


## 定身术公开事件：cast / expired / cleared。
## 只校验公开身份字段的形状（缺省字段兼容，避免旧快照被误拒），不执行规则。
static func _is_immobilize_events(value: Variant) -> bool:
	if typeof(value) != TYPE_ARRAY:
		return false
	if (value as Array).size() > 64:
		return false
	for raw in value:
		if typeof(raw) != TYPE_DICTIONARY:
			return false
		var info: Dictionary = raw
		if not FORMAT.IMMOBILIZE_EVENT_TYPES.has(str(info.get("type", ""))):
			return false
		if info.has("effect_id") and not _is_number(info.get("effect_id")):
			return false
		for key in ["caster_id", "target_id", "unit_id", "enhancement_id"]:
			if info.has(key) and typeof(info.get(key)) != TYPE_STRING:
				return false
		for key in ["caster_side", "target_side", "side", "owner_side"]:
			if info.has(key) and not FORMAT.SIDES.has(str(info.get(key))):
				return false
		if info.has("reason") and typeof(info.get("reason")) != TYPE_STRING:
			return false
		for key in ["remaining_turns", "max_turns"]:
			if info.has(key):
				var turns = info.get(key)
				if not _is_number(turns) or int(turns) < 0 or int(turns) > 12:
					return false
		if info.has("is_hero") and typeof(info.get("is_hero")) != TYPE_BOOL:
			return false
	return true


## 救命毫毛公开救回事件：type / unit_id / side / from_cell / bench_index / full_hp。
## 缺省字段兼容（不执行规则，只校验形状与取值）。
static func _is_haomao_events(value: Variant) -> bool:
	if typeof(value) != TYPE_ARRAY:
		return false
	if (value as Array).size() > 64:
		return false
	for raw in value:
		if typeof(raw) != TYPE_DICTIONARY:
			return false
		var info: Dictionary = raw
		if not FORMAT.HAOMAO_EVENT_TYPES.has(str(info.get("type", ""))):
			return false
		for key in ["unit_id", "side"]:
			if info.has(key) and typeof(info.get(key)) != TYPE_STRING:
				return false
		if info.has("side") and not FORMAT.SIDES.has(str(info.get("side", ""))):
			return false
		if info.has("bench_index"):
			var index = info.get("bench_index")
			if not _is_number(index) or int(index) < 0 or int(index) > 7:
				return false
		if info.has("full_hp"):
			var full_hp = info.get("full_hp")
			if not _is_number(full_hp) or int(full_hp) < 0:
				return false
		if info.has("from_cell"):
			var cell = info.get("from_cell")
			if typeof(cell) != TYPE_VECTOR2I and typeof(cell) != TYPE_DICTIONARY:
				return false
	return true


## 状态印章容器：空字典，或 {ding/jin: 非负整数序号}（固定键、序号非隐藏信息）。
static func _is_status_seal_order(value: Variant) -> bool:
	if typeof(value) != TYPE_DICTIONARY:
		return false
	var entries: Dictionary = value
	if entries.size() > FORMAT.STATUS_SEAL_KEYS.size():
		return false
	for key in entries:
		if not FORMAT.STATUS_SEAL_KEYS.has(str(key)):
			return false
		if typeof(entries[key]) != TYPE_INT and typeof(entries[key]) != TYPE_FLOAT:
			return false
		if int(entries[key]) < 0:
			return false
	return true


## 攻击公开事件（format 27）：每条 {attacker_id, target_id, target_cell:{col,row}}。
## 缺省字段兼容（不执行规则、不引入隐藏信息），target_cell 为公开棋盘坐标。
static func _is_attack_events(value: Variant) -> bool:
	if typeof(value) != TYPE_ARRAY:
		return false
	if (value as Array).size() > 64:
		return false
	for raw in value:
		if typeof(raw) != TYPE_DICTIONARY:
			return false
		var info: Dictionary = raw
		for key in FORMAT.ATTACK_STRING_FIELDS:
			if info.has(key) and typeof(info.get(key)) != TYPE_STRING:
				return false
		if info.has(FORMAT.ATTACK_CELL_FIELD):
			var cell = info.get(FORMAT.ATTACK_CELL_FIELD)
			if typeof(cell) == TYPE_VECTOR2I:
				continue
			if typeof(cell) != TYPE_DICTIONARY:
				return false
			var cell_info: Dictionary = cell
			for axis in ["col", "row"]:
				if not _is_number(cell_info.get(axis, null)):
					return false
	return true


## 荆棘公开事件：字段表取 FORMAT.THORNS_* 常量（与 capture/apply 同一份定义）。
## 只校验形状与取值（缺省字段兼容，不在 net 层执行规则 / 不引入隐藏信息）。
static func _is_thorns_events(value: Variant) -> bool:
	if typeof(value) != TYPE_ARRAY:
		return false
	if (value as Array).size() > 64:
		return false
	for raw in value:
		if typeof(raw) != TYPE_DICTIONARY:
			return false
		var info: Dictionary = raw
		for key in FORMAT.THORNS_STRING_FIELDS:
			if info.has(key) and typeof(info.get(key)) != TYPE_STRING:
				return false
		for key in FORMAT.THORNS_NUMERIC_FIELDS:
			if info.has(key):
				var amount = info.get(key)
				if not _is_number(amount) or int(amount) < 0:
					return false
		for key in FORMAT.THORNS_BOOL_FIELDS:
			if info.has(key) and typeof(info.get(key)) != TYPE_BOOL:
				return false
		if info.has(FORMAT.THORNS_CELL_FIELD):
			var cell = info.get(FORMAT.THORNS_CELL_FIELD)
			if typeof(cell) == TYPE_VECTOR2I:
				continue
			if typeof(cell) != TYPE_DICTIONARY:
				return false
			var cell_info: Dictionary = cell
			for axis in ["col", "row"]:
				if not _is_number(cell_info.get(axis, null)):
					return false
	return true


## 法天象地公开形态：{active, center:{col,row}, mult, footprint_radius, attack_radius}。
## 缺省兼容：允许缺字段；active=false 时其余字段可忽略。
static func _is_fatian_state(value: Variant) -> bool:
	if typeof(value) != TYPE_DICTIONARY:
		return false
	var info: Dictionary = value
	if not info.has("active") or typeof(info.get("active")) != TYPE_BOOL:
		return false
	if not bool(info.get("active", false)):
		return true
	var center = info.get("center", {})
	if typeof(center) != TYPE_DICTIONARY:
		return false
	var center_dict: Dictionary = center
	for axis in ["col", "row"]:
		if not _is_number(center_dict.get(axis, null)):
			return false
		if int(center_dict.get(axis, -1)) < 0 or int(center_dict.get(axis, -1)) > 255:
			return false
	for key in ["mult", "footprint_radius", "attack_radius"]:
		if info.has(key):
			var amount = info.get(key)
			if not _is_number(amount) or int(amount) < 0:
				return false
	return true


## 法天象地逐格占用表：数组，每格 {col,row,unit_id,fatian}；unit_id 须在 units 中；
## 同格不重复；每枚多格单位的 fatian 标记须一致（全部 true 或全部 false）。
static func _is_valid_board_cells(value: Variant, seen_ids: Dictionary) -> bool:
	if typeof(value) != TYPE_ARRAY:
		return false
	if (value as Array).size() > 64:
		return false
	var seen_cells: Dictionary = {}
	var fatian_flags: Dictionary = {}
	for raw in value:
		if typeof(raw) != TYPE_DICTIONARY:
			return false
		var info: Dictionary = raw
		var col = info.get("col", null)
		var row = info.get("row", null)
		if not _is_number(col) or not _is_number(row):
			return false
		if int(col) < 0 or int(row) < 0 or int(col) > 255 or int(row) > 255:
			return false
		var key := "%d,%d" % [int(col), int(row)]
		if seen_cells.has(key):
			return false
		seen_cells[key] = true
		var unit_id = info.get("unit_id", null)
		if typeof(unit_id) != TYPE_STRING or str(unit_id) == "" \
			or not seen_ids.has(str(unit_id)):
			return false
		if info.has("fatian") and typeof(info.get("fatian")) != TYPE_BOOL:
			return false
		var flag := bool(info.get("fatian", false))
		if fatian_flags.has(str(unit_id)) \
			and bool(fatian_flags[str(unit_id)]) != flag:
			return false
		fatian_flags[str(unit_id)] = flag
	return true


## 法天象地公开事件：cast / revert / move；只校验公开身份/坐标字段的形状。
static func _is_fatian_events(value: Variant) -> bool:
	if typeof(value) != TYPE_ARRAY:
		return false
	if (value as Array).size() > 64:
		return false
	for raw in value:
		if typeof(raw) != TYPE_DICTIONARY:
			return false
		var info: Dictionary = raw
		if not FORMAT.FATIAN_EVENT_TYPES.has(str(info.get("type", ""))):
			return false
		for key in ["caster_id", "side", "reason"]:
			if info.has(key) and typeof(info.get(key)) != TYPE_STRING:
				return false
		for key in ["center", "from", "to"]:
			if not info.has(key):
				continue
			var cell = info.get(key)
			if typeof(cell) == TYPE_VECTOR2I:
				continue
			if typeof(cell) != TYPE_DICTIONARY:
				return false
			var cell_info: Dictionary = cell
			for axis in ["col", "row"]:
				if not _is_number(cell_info.get(axis, null)):
					return false
		if info.has("mult"):
			var mult = info.get("mult")
			if not _is_number(mult) or int(mult) < 0:
				return false
		if info.has("gold_cost"):
			var gold = info.get("gold_cost")
			if not _is_number(gold) or int(gold) < 0:
				return false
	return true


## 身外化身公开事件（format 28）：四类固定类型；只校验公开字段形状与取值，
## 缺省字段兼容（不执行规则、不引入隐藏信息）。召唤内 clone_id 不允许重复。
static func _is_shenwai_events(value: Variant) -> bool:
	if typeof(value) != TYPE_ARRAY:
		return false
	if (value as Array).size() > 64:
		return false
	var summon_clone_ids: Dictionary = {}
	for raw in value:
		if typeof(raw) != TYPE_DICTIONARY:
			return false
		var info: Dictionary = raw
		var event_type := str(info.get("type", ""))
		if not FORMAT.SHENWAI_EVENT_TYPES.has(event_type):
			return false
		match event_type:
			"shenwai_summon":
				if info.has("caster_id") and typeof(info.get("caster_id")) != TYPE_STRING:
					return false
				if info.has("count"):
					var count = info.get("count")
					if not _is_number(count) or int(count) < 0 or int(count) > 4:
						return false
				var clones = info.get("clones", [])
				if typeof(clones) != TYPE_ARRAY or (clones as Array).size() > 4:
					return false
				for raw_clone in clones:
					if typeof(raw_clone) != TYPE_DICTIONARY:
						return false
					var clone: Dictionary = raw_clone
					var clone_id = clone.get("unit_id", null)
					if typeof(clone_id) != TYPE_STRING or str(clone_id) == "" \
						or str(clone_id).length() > 64:
						return false
					if summon_clone_ids.has(str(clone_id)):
						return false
					summon_clone_ids[str(clone_id)] = true
					if not _is_shenwai_cell(clone.get("cell", null)):
						return false
					for key in ["atk", "max_hp"]:
						var amount = clone.get(key, null)
						if not _is_number(amount) or int(amount) < 0:
							return false
			"shenwai_move":
				if typeof(info.get("clone_id", null)) != TYPE_STRING \
					or str(info.get("clone_id", "")).length() > 64:
					return false
				if not _is_shenwai_cell(info.get("from", null)) \
					or not _is_shenwai_cell(info.get("to", null)):
					return false
			"shenwai_attack":
				for key in ["clone_id", "target_id"]:
					if typeof(info.get(key, null)) != TYPE_STRING \
						or str(info.get(key, "")).length() > 64:
						return false
				if not _is_shenwai_cell(info.get("target_cell", null)):
					return false
				var damage = info.get("damage", null)
				if not _is_number(damage) or int(damage) < 0:
					return false
				if typeof(info.get("target_died", null)) != TYPE_BOOL:
					return false
			"shenwai_dispel":
				if typeof(info.get("clone_id", null)) != TYPE_STRING \
					or str(info.get("clone_id", "")).length() > 64:
					return false
				if typeof(info.get("reason", null)) != TYPE_STRING:
					return false
	return true


## 身外化身事件格子：Vector2i 或 {col,row}，必须在 8×8 棋盘内（越界拒绝）。
static func _is_shenwai_cell(value: Variant) -> bool:
	if typeof(value) == TYPE_VECTOR2I:
		var cell: Vector2i = value
		return cell.x >= 0 and cell.y >= 0 \
			and cell.x <= FORMAT.SHENWAI_CELL_MAX and cell.y <= FORMAT.SHENWAI_CELL_MAX
	if typeof(value) != TYPE_DICTIONARY:
		return false
	var cell: Dictionary = value
	for axis in ["col", "row"]:
		if not _is_number(cell.get(axis, null)):
			return false
		var amount := int(cell.get(axis, -1))
		if amount < 0 or amount > FORMAT.SHENWAI_CELL_MAX:
			return false
	return true


## 卵神抛硬币公开事件（format 29）：每条必须携带 0044 §8 的 10 个公开字段且类型/取值合法：
##   type ∈ coin_flip_out/coin_flip_in、result ∈ heads/tails、
##   caster_id/source_id/target_id 非空字符串（<=64）、multiplier_num >= 1、multiplier_den >= 1
##   （与 ConfigDB 对齐，0 会隐性降级/除零）、damage_before/damage_after >= 0、
##   cell 必须在 8×8 棋盘内（越界拒绝）。
## 未知额外字段前向兼容不拒（不引入隐藏信息，不把额外字段当公开契约）；
## side 若出现须为合法阵营。只校验形状与取值，不执行规则 / 不掷骰 / 不预测。
static func _is_coinflip_events(value: Variant) -> bool:
	if typeof(value) != TYPE_ARRAY:
		return false
	if (value as Array).size() > COINFLIP_EVENTS_MAX:
		return false
	for raw in value:
		if typeof(raw) != TYPE_DICTIONARY:
			return false
		var info: Dictionary = raw
		if not FORMAT.COINFLIP_EVENT_TYPES.has(str(info.get("type", ""))):
			return false
		if not FORMAT.COINFLIP_RESULTS.has(str(info.get("result", ""))):
			return false
		for field in ["caster_id", "source_id", "target_id"]:
			var text = info.get(field, null)
			if typeof(text) != TYPE_STRING or str(text) == "" or str(text).length() > 64:
				return false
		for field in FORMAT.COINFLIP_NUMERIC_FIELDS:
			var amount = info.get(field, null)
			if not _is_number(amount):
				return false
			if field == "multiplier_num" or field == "multiplier_den":
				if int(amount) < 1:
					return false
			elif int(amount) < 0:
				return false
		if not _is_coinflip_cell(info.get(FORMAT.COINFLIP_CELL_FIELD, null)):
			return false
		if info.has("side") and not FORMAT.SIDES.has(str(info.get("side", ""))):
			return false
	return true


## 反击公开事件（format 30）：每条必须携带恰好 12 个公开字段且类型/取值合法：
##   type == counterattack、trigger ∈ attack/skill/thorns、attacker_id/target_id 非空字符串(<=64)、
##   damage/hp_lost/target_hp/reflected 为 >= 0 的数字、blocked/ranged 为 bool、
##   cell/target_cell 必须在 8×8 棋盘内（col/row 0..7，越界拒绝）。
## 未知额外字段前向兼容不拒；全量累积上限 4096（挡恶意超长数组）。
## 只校验形状与取值，不执行规则 / 不本地判定反击 / 不预测。
static func _is_counterattack_events(value: Variant) -> bool:
	if typeof(value) != TYPE_ARRAY:
		return false
	if (value as Array).size() > FORMAT.COUNTERATTACK_EVENTS_MAX:
		return false
	for raw in value:
		if typeof(raw) != TYPE_DICTIONARY:
			return false
		var info: Dictionary = raw
		# 12 个公开字段必填（字段表取 FORMAT.COUNTERATTACK_EVENT_FIELDS，与 capture 白名单同源）。
		for field in FORMAT.COUNTERATTACK_EVENT_FIELDS:
			if not info.has(field):
				return false
		if str(info.get("type", "")) != "counterattack":
			return false
		for field in ["attacker_id", "target_id"]:
			var text = info.get(field, null)
			if typeof(text) != TYPE_STRING or str(text) == "" or str(text).length() > 64:
				return false
		if not FORMAT.COUNTERATTACK_TRIGGERS.has(str(info.get("trigger", ""))):
			return false
		for field in FORMAT.COUNTERATTACK_NUMERIC_FIELDS:
			var amount = info.get(field, null)
			if not _is_number(amount) or int(amount) < 0:
				return false
		for field in FORMAT.COUNTERATTACK_BOOL_FIELDS:
			if typeof(info.get(field, null)) != TYPE_BOOL:
				return false
		for field in FORMAT.COUNTERATTACK_CELL_FIELDS:
			if not _is_counterattack_cell(info.get(field, null)):
				return false
	return true


## 安检墙公开状态（format 31）：Array（≤ WALLS_MAX）；每条 6 公开字段齐全、wall_id 唯一、
## owner_side 合法、cells 1..WALL_CELLS_MAX(5) 且同 row 连续（2★ 1..3 / 3★ 1..5）、
## hp 1..max_hp、max_hp ≥ 1。
## cells 不得与 seen_cells（units + board_cells 已占格）重叠，同快照内两面墙也不得共享格。
## 只校验形状与取值，不执行规则 / 不本地判定。
static func _is_valid_walls(value: Variant, seen_cells: Dictionary = {}) -> bool:
	if typeof(value) != TYPE_ARRAY:
		return false
	var list: Array = value
	if list.size() > FORMAT.WALLS_MAX:
		return false
	var seen_ids: Dictionary = {}
	var wall_cells: Dictionary = {}
	for raw in list:
		if typeof(raw) != TYPE_DICTIONARY:
			return false
		var info: Dictionary = raw
		for field in FORMAT.WALL_FIELDS:
			if not info.has(field):
				return false
		var wall_id = info.get("wall_id", null)
		if typeof(wall_id) != TYPE_STRING or str(wall_id) == "" \
			or str(wall_id).length() > FORMAT.WALL_ID_MAX_LEN:
			return false
		if seen_ids.has(str(wall_id)):
			return false
		seen_ids[str(wall_id)] = true
		if not _is_wall_owner_fields_ok(info):
			return false
		if not _is_valid_wall_cells(info.get("cells", null)):
			return false
		for item in info.get("cells", []):
			var wall_cell := _wall_cell_vec(item)
			var key := "%d,%d" % [wall_cell.x, wall_cell.y]
			if seen_cells.has(key) or wall_cells.has(key):
				return false
			wall_cells[key] = true
		if not _is_wall_hp_fields_ok(info, 1):
			return false
	return true


## 安检墙公开事件（format 31）：Array（≤ WALL_EVENTS_MAX）；type ∈ spawn/damaged/destroyed，
## 按 type 必填字段齐全；wall_id 非空 ≤32、owner_side 合法；cells 1..WALL_CELLS_MAX(5)
## 同 row 连续（2★ 1..3 / 3★ 1..5）；spawn 校验 hp 1..max_hp（生成即满血，不接受 0）；
## damaged 校验 hp 0..max_hp，另校验 attacker_id 非空、target_cell 合法 8×8、
## damage ≥ 1、ranged 为 bool；max_hp ≥ 1。未知额外字段前向兼容不拒。
static func _is_valid_wall_events(value: Variant) -> bool:
	if typeof(value) != TYPE_ARRAY:
		return false
	var list: Array = value
	if list.size() > FORMAT.WALL_EVENTS_MAX:
		return false
	for raw in list:
		if typeof(raw) != TYPE_DICTIONARY:
			return false
		var info: Dictionary = raw
		var event_type := str(info.get("type", ""))
		if not FORMAT.WALL_EVENT_TYPES.has(event_type):
			return false
		for field in FORMAT.WALL_EVENT_FIELDS[event_type]:
			if not info.has(field):
				return false
		var wall_id = info.get("wall_id", null)
		if typeof(wall_id) != TYPE_STRING or str(wall_id) == "" \
			or str(wall_id).length() > FORMAT.WALL_ID_MAX_LEN:
			return false
		if not _is_wall_owner_fields_ok(info):
			return false
		if not _is_valid_wall_cells(info.get("cells", null)):
			return false
		if event_type == "destroyed":
			continue
		# spawn 必须 hp >= 1；damaged 允许 hp == 0（被摧毁当刻）。
		if not _is_wall_hp_fields_ok(info, 1 if event_type == "spawn" else 0):
			return false
		if event_type == "damaged":
			var attacker_id = info.get("attacker_id", null)
			if typeof(attacker_id) != TYPE_STRING or str(attacker_id) == "" \
				or str(attacker_id).length() > 64:
				return false
			if _wall_cell_vec(info.get("target_cell", null)) == Vector2i(-1, -1):
				return false
			var damage = info.get("damage", null)
			if not _is_number(damage) or int(damage) < 1:
				return false
			if typeof(info.get("ranged", null)) != TYPE_BOOL:
				return false
	return true


## 墙 owner 字段：owner_id 非空 String（≤64）、owner_side ∈ player/enemy。
static func _is_wall_owner_fields_ok(info: Dictionary) -> bool:
	var owner_id = info.get("owner_id", null)
	if typeof(owner_id) != TYPE_STRING or str(owner_id) == "" \
		or str(owner_id).length() > 64:
		return false
	var owner_side = info.get("owner_side", null)
	return typeof(owner_side) == TYPE_STRING and FORMAT.SIDES.has(str(owner_side))


## 墙血量字段：max_hp 1..WALL_MAX_HP；hp 为 min_hp..max_hp（活跃墙 / spawn 1，damaged 0）。
static func _is_wall_hp_fields_ok(info: Dictionary, min_hp: int) -> bool:
	var hp_value = info.get("hp", null)
	var max_hp_value = info.get("max_hp", null)
	if not _is_number(hp_value) or not _is_number(max_hp_value):
		return false
	var hp_amount := int(hp_value)
	var max_amount := int(max_hp_value)
	if max_amount < 1 or max_amount > FORMAT.WALL_MAX_HP:
		return false
	if hp_amount < min_hp or hp_amount > max_amount:
		return false
	return true


## 墙格列表：Array 1..WALL_CELLS_MAX(5) 项、合法 8×8 格、互不重复、同一 row 且列连续
## （max-min+1 == 项数）；2★ 1..3 / 3★ 1..5，walls[] 与 wall_events[].cells 共用本校验。
static func _is_valid_wall_cells(value: Variant) -> bool:
	if typeof(value) != TYPE_ARRAY:
		return false
	var list: Array = value
	if list.size() < 1 or list.size() > FORMAT.WALL_CELLS_MAX:
		return false
	var seen: Dictionary = {}
	var row := -1
	var min_col := FORMAT.WALL_CELL_MAX + 1
	var max_col := -1
	for item in list:
		var cell := _wall_cell_vec(item)
		if cell == Vector2i(-1, -1):
			return false
		if row == -1:
			row = cell.y
		elif cell.y != row:
			return false
		var key := "%d,%d" % [cell.x, cell.y]
		if seen.has(key):
			return false
		seen[key] = true
		min_col = mini(min_col, cell.x)
		max_col = maxi(max_col, cell.x)
	return (max_col - min_col + 1) == list.size()


## 墙单格：Vector2i 或 {col,row}，必须在 8×8 棋盘内；非法返回哨兵 (-1,-1)。
static func _wall_cell_vec(value: Variant) -> Vector2i:
	if typeof(value) == TYPE_VECTOR2I:
		var vec: Vector2i = value
		if vec.x >= 0 and vec.y >= 0 \
			and vec.x <= FORMAT.WALL_CELL_MAX and vec.y <= FORMAT.WALL_CELL_MAX:
			return vec
		return Vector2i(-1, -1)
	if typeof(value) != TYPE_DICTIONARY:
		return Vector2i(-1, -1)
	var cell: Dictionary = value
	var col = cell.get("col", null)
	var row = cell.get("row", null)
	if not _is_number(col) or not _is_number(row):
		return Vector2i(-1, -1)
	var cx := int(col)
	var cy := int(row)
	if cx < 0 or cy < 0 or cx > FORMAT.WALL_CELL_MAX or cy > FORMAT.WALL_CELL_MAX:
		return Vector2i(-1, -1)
	return Vector2i(cx, cy)


## 反击事件格：Vector2i 或 {col,row}，必须在 8×8 棋盘内（含边界）。
static func _is_counterattack_cell(value: Variant) -> bool:
	if typeof(value) == TYPE_VECTOR2I:
		var cell: Vector2i = value
		return cell.x >= 0 and cell.y >= 0 \
			and cell.x <= FORMAT.COUNTERATTACK_CELL_MAX \
			and cell.y <= FORMAT.COUNTERATTACK_CELL_MAX
	if typeof(value) != TYPE_DICTIONARY:
		return false
	var cell_info: Dictionary = value
	for axis in ["col", "row"]:
		if not _is_number(cell_info.get(axis, null)):
			return false
		var amount := int(cell_info.get(axis, -1))
		if amount < 0 or amount > FORMAT.COUNTERATTACK_CELL_MAX:
			return false
	return true


## 抛硬币事件格：Vector2i 或 {col,row}，必须在 8×8 棋盘内（含边界）。
static func _is_coinflip_cell(value: Variant) -> bool:
	if typeof(value) == TYPE_VECTOR2I:
		var cell: Vector2i = value
		return cell.x >= 0 and cell.y >= 0 \
			and cell.x <= FORMAT.COINFLIP_CELL_MAX and cell.y <= FORMAT.COINFLIP_CELL_MAX
	if typeof(value) != TYPE_DICTIONARY:
		return false
	var cell: Dictionary = value
	for axis in ["col", "row"]:
		if not _is_number(cell.get(axis, null)):
			return false
		var amount := int(cell.get(axis, -1))
		if amount < 0 or amount > FORMAT.COINFLIP_CELL_MAX:
			return false
	return true


static func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT
