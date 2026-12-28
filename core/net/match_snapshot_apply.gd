extends RefCounted

## 快照应用：把已校验的快照写进客机本地镜像状态。
## 由 match_snapshot.gd 的 apply() 调用；不碰节点/RPC/文件。

const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const FORMAT := preload("res://core/net/match_snapshot_format.gd")
const VALIDATE := preload("res://core/net/match_snapshot_validate.gd")
const StealthRulesScript := preload("res://core/rules/stealth_rules.gd")
const ProtectionShieldRulesScript := preload("res://core/rules/protection_shield_rules.gd")
const StatusSealRulesScript := preload("res://core/rules/status_seal_rules.gd")


## 把快照写进本地镜像状态；失败返回 false，状态保持不变。
static func apply(snapshot: Dictionary, state) -> bool:
	if state == null or not VALIDATE.is_valid(snapshot):
		return false

	state.round = maxi(1, int(snapshot.get("round", 1)))
	state.max_rounds = maxi(1, int(snapshot.get("max_rounds", 30)))
	state.active_side = str(snapshot.get("active_side", "player"))
	state.first_side = str(snapshot.get("first_side", "player"))
	state.phase = str(snapshot.get("phase", "TURN_ACTIONS"))
	state.winner = str(snapshot.get("winner", ""))

	var heroes: Dictionary = snapshot.get("heroes", {})
	for side in FORMAT.SIDES:
		var hero = state.get_hero(side)
		if hero == null or not heroes.has(side):
			continue
		var info: Dictionary = heroes[side]
		hero.max_hp = maxi(1, int(info.get("max_hp", hero.max_hp)))
		hero.hp = clampi(int(info.get("hp", hero.hp)), 0, hero.max_hp)
		hero.alive = bool(info.get("alive", hero.hp > 0)) and hero.hp > 0
		state.hero_dead[side] = not hero.alive

	var players: Dictionary = snapshot.get("players", {})
	for side in FORMAT.SIDES:
		var player = state.get_player(side)
		if player == null or not players.has(side):
			continue
		var player_info: Dictionary = players[side]
		player.gold = maxi(0, int(player_info.get("gold", player.gold)))
		player.own_turn_index = maxi(
			0, int(player_info.get("own_turn_index", player.own_turn_index))
		)
		player.shop_level = maxi(1, int(player_info.get("shop_level", player.shop_level)))
		player.shop_upgrade_discount = maxi(
			0, int(player_info.get("shop_upgrade_discount", player.shop_upgrade_discount))
		)
		player.bench_unlocked_count = clampi(
			int(player_info.get("bench_unlocked", player.bench_unlocked_count)),
			0,
			player.bench_unlock_order.size()
		)
		player.protection_shield_casts_this_turn = clampi(
			int(player_info.get("protection_shield_casts_this_turn", 0)), 0, 99
		)
		# 定身术连续限制记录：缺省字段回落空/0（新快照覆盖即清零）。
		player.last_immobilized_unit_id = str(player_info.get("last_immobilized_unit_id", ""))
		player.last_immobilized_turn_index = maxi(
			0, int(player_info.get("last_immobilized_turn_index", 0))
		)
		if player_info.has("bench"):
			_apply_bench(player, player_info.get("bench"))
		else:
			player.ensure_bench()
		# 商店 5 格是私有信息：快照没带的阵营一律清空，避免客机残留旧货。
		if player_info.has("shop_slots"):
			_apply_shop_slots(player, player_info.get("shop_slots"))
		else:
			player.shop_slots.clear()
		player.shop_locked = bool(player_info.get("shop_locked", false))

	state.shop_pool_public_sold_out = snapshot.get("shop_sold_out", {}).duplicate(true)
	if snapshot.has("shop_pool_remaining") and state.shop_pool != null:
		state.shop_pool.remaining = snapshot.get("shop_pool_remaining").duplicate(true)
	var pending_merge: Dictionary = snapshot.get("pending_merge", {})
	state.pending_merge = pending_merge.duplicate(true) if not pending_merge.is_empty() else {}
	var pending_chest: Dictionary = snapshot.get("pending_chest", {})
	state.pending_chest = pending_chest.duplicate(true) if not pending_chest.is_empty() else {}
	state.merge_seq = maxi(0, int(snapshot.get("merge_seq", 0)))
	var merge_events = snapshot.get("merge_events", [])
	state.merge_events = merge_events.duplicate(true) if typeof(merge_events) == TYPE_ARRAY else []
	state.ability_seq = maxi(0, int(snapshot.get("ability_seq", 0)))
	var ability_events = snapshot.get("ability_events", [])
	state.ability_events = ability_events.duplicate(true) if typeof(ability_events) == TYPE_ARRAY else []
	state.cloud_seq = maxi(0, int(snapshot.get("cloud_seq", 0)))
	var cloud_events = snapshot.get("cloud_events", [])
	state.cloud_events = cloud_events.duplicate(true) if typeof(cloud_events) == TYPE_ARRAY else []
	state.huoyan_seq = maxi(0, int(snapshot.get("huoyan_seq", 0)))
	var huoyan_events = snapshot.get("huoyan_events", [])
	state.huoyan_events = huoyan_events.duplicate(true) if typeof(huoyan_events) == TYPE_ARRAY else []
	state.transform_seq = maxi(0, int(snapshot.get("transform_seq", 0)))
	var transform_events = snapshot.get("transform_events", [])
	state.transform_events = transform_events.duplicate(true) \
		if typeof(transform_events) == TYPE_ARRAY else []
	state.shield_seq = maxi(0, int(snapshot.get("shield_seq", 0)))
	var shield_events = snapshot.get("shield_events", [])
	state.shield_events = shield_events.duplicate(true) \
		if typeof(shield_events) == TYPE_ARRAY else []
	state.immobilize_seq = maxi(0, int(snapshot.get("immobilize_seq", 0)))
	var immobilize_events = snapshot.get("immobilize_events", [])
	state.immobilize_events = immobilize_events.duplicate(true) \
		if typeof(immobilize_events) == TYPE_ARRAY else []
	state.haomao_seq = maxi(0, int(snapshot.get("haomao_seq", 0)))
	var haomao_events = snapshot.get("haomao_events", [])
	state.haomao_events = haomao_events.duplicate(true) \
		if typeof(haomao_events) == TYPE_ARRAY else []
	# 荆棘：缺省字段回落空 / 0（新快照覆盖即清零），只做镜像不执行规则。
	state.thorns_seq = maxi(0, int(snapshot.get("thorns_seq", 0)))
	var thorns_events = snapshot.get("thorns_events", [])
	state.thorns_events = thorns_events.duplicate(true) \
		if typeof(thorns_events) == TYPE_ARRAY else []
	# 攻击（format 27）：公开事件只做镜像回放；缺省字段回落 seq 0 / 空事件（覆盖即清残留），
	# 客机不本地执行规则 / 不预测 / 不回滚。
	var attack_events = snapshot.get("attack_events", [])
	FORMAT.set_attack_events(
		state,
		maxi(0, int(snapshot.get("attack_seq", 0))),
		attack_events if typeof(attack_events) == TYPE_ARRAY else []
	)
	# 身外化身（format 28）：公开事件只做镜像回放；缺省字段回落 seq 0 / 空事件（覆盖即清残留），
	# 客机不本地掷骰 / 不算伤害 / 不预测 / 不回滚。
	var shenwai_events = snapshot.get("shenwai_events", [])
	FORMAT.set_shenwai_events(
		state,
		maxi(0, int(snapshot.get("shenwai_seq", 0))),
		shenwai_events if typeof(shenwai_events) == TYPE_ARRAY else []
	)
	# 卵神抛硬币（format 29）：公开事件只做镜像回放；缺省字段回落 seq 0 / 空事件
	# （新快照覆盖即清残留），客机不本地掷骰 / 不算结果 / 不预测 / 不回滚。
	var coinflip_events = snapshot.get("coinflip_events", [])
	FORMAT.set_coinflip_events(
		state,
		maxi(0, int(snapshot.get("coinflip_seq", 0))),
		coinflip_events if typeof(coinflip_events) == TYPE_ARRAY else []
	)
	# 反击（format 30）：公开事件只做镜像回放；缺省字段回落 seq 0 / 空事件
	# （新快照覆盖即清残留），客机不本地判定反击 / 不算伤害 / 不预测 / 不回滚。
	var counterattack_events = snapshot.get("counterattack_events", [])
	FORMAT.set_counterattack_events(
		state,
		maxi(0, int(snapshot.get("counterattack_seq", 0))),
		counterattack_events if typeof(counterattack_events) == TYPE_ARRAY else []
	)
	# 法天象地（format 25）：公开事件只做镜像回放，客机不本地执行规则。
	state.fatian_seq = maxi(0, int(snapshot.get("fatian_seq", 0)))
	var fatian_events = snapshot.get("fatian_events", [])
	state.fatian_events = fatian_events.duplicate(true) \
		if typeof(fatian_events) == TYPE_ARRAY else []

	# 全部单位以 units 为准；缺失的单位（普通棋子死亡/移除）从镜像中删除。
	var seen: Dictionary = {}
	for info in snapshot.get("units", []):
		var side := str(info.get("side", ""))
		var player = state.get_player(side)
		if player == null:
			continue
		var unit_id := str(info.get("id", ""))
		var unit = player.get_unit(unit_id)
		if unit == null:
			unit = BattleUnitScript.new()
			unit.battle_unit_id = unit_id
			player.add_unit(unit)
		_apply_unit(info, unit, state)
		seen[unit_id] = true

	# 救命毫毛救回只在房主核心执行；客机镜像不跑致命拦截，清除任何残留待办。
	for unit in state.get_units():
		if unit != null:
			unit.haomao_rescue_pending = false

	for side in FORMAT.SIDES:
		var player = state.get_player(side)
		if player == null:
			continue
		for unit_id in player.units.keys():
			if not seen.has(unit_id):
				player.remove_unit(unit_id)

	_rebuild_board(state, snapshot.get("board_cells", []))
	_apply_ground_treasures(state, snapshot.get("ground_treasures", []))
	# 安检墙（format 31）：在单位/地面宝器重建之后恢复墙层（先清后建，缺省 [] 清残留），
	# 再恢复公开墙事件（转回内部 Vector2i 形态）与 seq；旧 format 30 缺字段 → 无墙 / seq 0 /
	# 空事件并清镜像残留。客机不生成墙、不本地判定、不预测、不回滚。
	if not _apply_walls(state, snapshot.get("walls", [])):
		return false
	_apply_wall_events(
		state, snapshot.get("wall_events", []), int(snapshot.get("wall_seq", 0))
	)
	# 保护罩在单位重建之后再挂回（目标已存活、镜像单位 timed_effects 已清空）。
	if not _apply_protection_shields(state, snapshot.get("protection_shields", [])):
		return false

	for side in FORMAT.SIDES:
		var hero = state.get_hero(side)
		state.hero_dead[side] = hero == null or not hero.is_alive()

	return true


static func _apply_bench(player, bench: Variant) -> void:
	player.ensure_bench()
	var values: Array = bench if typeof(bench) == TYPE_ARRAY else []
	for i in player.bench.size():
		var entry: Dictionary = values[i] if i < values.size() and typeof(values[i]) == TYPE_DICTIONARY else {}
		if entry.is_empty():
			player.set_bench_piece(i, "")
			continue
		if str(entry.get("kind", "")) == "chest":
			player.set_bench_chest(
				i, int(entry.get("rarity", 1)), FORMAT.string_array(entry.get("choices", []))
			)
			continue
		if str(entry.get("piece_id", "")) == "":
			player.set_bench_piece(i, "")
			continue
		var bench_keywords = entry.get("keywords", {})
		player.set_bench_piece(
			i,
			str(entry.get("piece_id", "")),
			maxi(1, int(entry.get("star", 1))),
			entry.get("bonuses", {}),
			entry.get("enhancements", []),
			maxi(0, int(entry.get("stealth", 0))),
			bench_keywords if typeof(bench_keywords) == TYPE_DICTIONARY else {},
			str(entry.get("treasure_id", "")),
			str(entry.get("unit_id", "")),
			maxi(0, int(entry.get("entry_seq", 0))),
			entry.get("enhancement_origins", {}),
			bool(entry.get("haomao_spent", false))
		)


static func _apply_shop_slots(player, slots: Variant) -> void:
	player.shop_slots.clear()
	for slot in slots:
		if typeof(slot) == TYPE_DICTIONARY and not slot.is_empty():
			player.shop_slots.append({
				"piece_id": str(slot.get("piece_id", "")),
				"star": maxi(1, int(slot.get("star", 1))),
			})
		else:
			player.shop_slots.append({})


static func _apply_unit(info: Dictionary, unit, state) -> void:
	unit.def_id = str(info.get("def_id", unit.def_id))
	unit.side = str(info.get("side", unit.side))
	unit.faction = str(info.get("faction", unit.faction))
	unit.is_hero = bool(info.get("is_hero", unit.is_hero))

	var pos: Dictionary = info.get("pos", {})
	unit.pos = Vector2i(int(pos.get("col", unit.pos.x)), int(pos.get("row", unit.pos.y)))

	unit.max_hp = maxi(1, int(info.get("max_hp", unit.max_hp)))
	unit.hp = clampi(int(info.get("hp", unit.hp)), 0, unit.max_hp)
	unit.atk = int(info.get("atk", unit.atk))
	unit.mov = maxi(0, int(info.get("mov", unit.mov)))
	unit.rng = maxi(1, int(info.get("rng", unit.rng)))
	unit.rarity = int(info.get("rarity", unit.rarity))
	unit.star = clampi(int(info.get("star", unit.star)), 1, 3)
	var bonuses = info.get("bonuses", {})
	unit.bonuses = bonuses.duplicate(true) if typeof(bonuses) == TYPE_DICTIONARY else {}
	unit.ability_bonuses = {}
	var ability_bonuses = info.get("ability_bonuses", {})
	if typeof(ability_bonuses) == TYPE_DICTIONARY:
		for key in ability_bonuses:
			unit.ability_bonuses[str(key)] = maxi(0, int(ability_bonuses[key]))
	unit.attack_pattern = str(info.get("attack_pattern", unit.attack_pattern))
	unit.move_pattern = str(info.get("move_pattern", unit.move_pattern))
	unit.damage_bonus = float(info.get("damage_bonus", unit.damage_bonus))
	unit.damage_reduction = float(info.get("damage_reduction", unit.damage_reduction))
	unit.damage_taken_multiplier = float(
		info.get("damage_taken_multiplier", unit.damage_taken_multiplier)
	)
	unit.crit_chance = float(info.get("crit_chance", unit.crit_chance))
	unit.crit_multiplier = float(info.get("crit_multiplier", unit.crit_multiplier))

	unit.tags.clear()
	for tag in info.get("tags", []):
		unit.tags.append(str(tag))
	unit.traits.clear()
	for trait_id in info.get("traits", []):
		unit.traits.append(str(trait_id))
	unit.keyword_stacks.clear()
	var keyword_stacks = info.get("keyword_stacks", {})
	if typeof(keyword_stacks) == TYPE_DICTIONARY:
		for key in keyword_stacks:
			var keyword_id := str(key)
			var value := clampi(int(keyword_stacks[key]), 0, 99)
			if keyword_id != "" and value > 0:
				unit.keyword_stacks[keyword_id] = value
	unit.attacks_made_this_turn = clampi(int(info.get("attacks_made", 0)), 0, 2)
	unit.moved_this_turn = bool(info.get("moved", false))
	unit.pending_death = unit.hp <= 0
	unit.abilities.clear()
	for ability in info.get("abilities", []):
		unit.abilities.append(str(ability))
	unit.set_enhancements(info.get("enhancements", []))
	unit.treasure_id = str(info.get("treasure_id", ""))
	# 救命毫毛：先清后恢复绑定字典；已失效由公开三态推导（客机不执行规则）。
	unit.enhancement_origins.clear()
	var origins = info.get("enhancement_origins", {})
	if typeof(origins) == TYPE_DICTIONARY:
		for key in (origins as Dictionary):
			unit.enhancement_origins[str(key)] = str((origins as Dictionary)[key])
	unit.haomao_spent = str(info.get("haomao_state", "")) == "spent"
	unit.haomao_rescue_pending = false
	# 状态印章容器（format 24）：先清后恢复，只认固定键；分配器按最大值对齐，
	# 缺字段的旧快照回落空字典（客机按公开顺序表现，不执行规则）。
	unit.status_seal_order = {}
	var seals = info.get("status_seal_order", {})
	if typeof(seals) == TYPE_DICTIONARY:
		for key in FORMAT.STATUS_SEAL_KEYS:
			if (seals as Dictionary).has(key):
				unit.status_seal_order[key] = maxi(0, int((seals as Dictionary)[key]))
	StatusSealRulesScript.sync_seq(unit)

	unit.alive = bool(info.get("alive", unit.hp > 0)) and unit.hp > 0
	unit.has_acted_this_turn = bool(info.get("acted", unit.has_acted_this_turn))
	unit.entered_board_this_turn = bool(info.get("entered", unit.entered_board_this_turn))
	unit.summoned_this_turn = bool(info.get("summoned", unit.summoned_this_turn))
	unit.cloud_used_this_turn = bool(
		info.get("cloud_used", unit.cloud_used_this_turn)
	)
	unit.huoyan_used_this_turn = bool(
		info.get("huoyan_used", unit.huoyan_used_this_turn)
	)
	# 独立行动额度（三头六臂等）：每次应用都先清空旧值再按快照恢复；
	# 缺字段的旧快照回退「无额度 / 未用技能」；客机镜像不调用 apply_traits。
	unit.action_skill_used_this_turn = bool(info.get("action_skill_used", false))
	_apply_action_quotas(unit, info.get("action_quotas", {}))
	# 法天象地（format 25）：先清后按公开字段镜像形态（客机不本地执行规则）。
	_apply_fatian(unit, info)
	# 身外化身（format 28）：先清后按可选公开字段恢复；缺字段回落空 / 0（清镜像残留）。
	# 客机只读分身身份供「分」印表现，不执行规则、不改变自动行动。
	for field in FORMAT.SHENWAI_UNIT_STRING_FIELDS:
		FORMAT.set_shenwai_unit_field(unit, field, str(info.get(field, "")))
	for field in FORMAT.SHENWAI_UNIT_NUMERIC_FIELDS:
		FORMAT.set_shenwai_unit_field(unit, field, maxi(0, int(info.get(field, 0))))
	# 客机镜像只重建当前形态的公开持续效果（不执行规则；宿主快照覆盖）。
	unit.timed_effects.clear()
	unit._timed_effect_serial = 0
	if info.has("entry_seq"):
		unit.entry_seq = maxi(0, int(info.get("entry_seq", 0)))
	var stealth_turns := clampi(
		int(info.get("stealth", 0)), 0, StealthRulesScript.MAX_TURNS
	)
	if stealth_turns > 0:
		unit.add_timed_effect("stealth", unit.side, stealth_turns)
	var mark_target := str(info.get("mark_target", ""))
	var mark_turns := clampi(int(info.get("mark_turns", 0)), 0, 12)
	if mark_target != "" and mark_turns > 0:
		unit.add_timed_effect("mark", unit.side, mark_turns, {"target_id": mark_target})
	var transform_value = info.get("transform", {})
	if typeof(transform_value) == TYPE_DICTIONARY and not (transform_value as Dictionary).is_empty():
		var transform_info: Dictionary = transform_value
		var original_def := str(transform_info.get("original_def_id", unit.def_id))
		var original_star := clampi(int(transform_info.get("original_star", 1)), 1, 3)
		unit.add_timed_effect("transform", unit.side, clampi(
			int(transform_info.get("remaining_turns", 0)), 0, 12
		), {
			"target_unit_id": str(transform_info.get("target_unit_id", "")),
			"target_def_id": str(transform_info.get("target_def_id", unit.def_id)),
			"target_side": str(transform_info.get("target_side", "")),
			"base_snapshot": {
				"def_id": original_def,
				"star": original_star,
				"hp": int(info.get("hp", unit.hp)),
				"max_hp": int(info.get("max_hp", unit.max_hp)),
			},
			"damage_taken": 0,
		})
	# 定身术：先清镜像残留，再按公开 immobilized_turns 恢复（owner = 目标方对手）。
	# 客机只重建公开持续效果供黄框/朱印表现使用，不执行规则、不预测到期。
	unit.remove_timed_effects("immobilize")
	var immobilized_turns := clampi(int(info.get("immobilized_turns", 0)), 0, 12)
	if immobilized_turns > 0:
		var owner_side := "enemy" if unit.side == "player" else "player"
		unit.add_timed_effect(
			"immobilize", owner_side, immobilized_turns,
			_immobilize_payload(unit.battle_unit_id, state)
		)


## 定身术恢复 payload：只从公开施放事件取真实 effect_id / enhancement_id。
## 没有事件（旧快照/事件已清）时两者回落缺省值（-1 / 空串）；仅用于本地显示兜底，
## 不在 core/net 硬编码任何具体强化 id，不引入隐藏信息、不影响 format 22 恢复与校验。
static func _immobilize_payload(unit_id: String, state) -> Dictionary:
	var effect_id := -1
	var enhancement_id := ""
	if state != null:
		for raw in state.immobilize_events:
			if typeof(raw) != TYPE_DICTIONARY:
				continue
			var event: Dictionary = raw
			if str(event.get("type", "")) != "immobilize_cast":
				continue
			if str(event.get("target_id", "")) == unit_id:
				effect_id = int(event.get("effect_id", -1))
				enhancement_id = str(event.get("enhancement_id", enhancement_id))
	return {"effect_id": effect_id, "enhancement_id": enhancement_id}


## 法天象地公开形态（format 25）：底层面板/当前血由公开放大值按 mult 反推
## （仅用于模型一致性，客机不预测撤层、不执行规则）。
static func _apply_fatian(unit, info: Dictionary) -> void:
	unit.fatian_active = false
	unit.fatian_form = {}
	var fatian_raw = info.get("fatian", {})
	if typeof(fatian_raw) != TYPE_DICTIONARY \
		or not bool((fatian_raw as Dictionary).get("active", false)):
		return
	var fatian_info: Dictionary = fatian_raw
	var mult := maxi(1, int(fatian_info.get("mult", 5)))
	var center: Vector2i = unit.pos
	var center_raw = fatian_info.get("center", {})
	if typeof(center_raw) == TYPE_DICTIONARY:
		var center_dict: Dictionary = center_raw
		center = Vector2i(
			int(center_dict.get("col", unit.pos.x)),
			int(center_dict.get("row", unit.pos.y))
		)
	var base_atk := maxi(0, int(float(unit.atk) / float(mult)))
	var base_max_hp := maxi(1, int(float(unit.max_hp) / float(mult)))
	unit.fatian_active = true
	unit.fatian_form = {
		"active": true,
		"center": center,
		"mult": mult,
		"base_atk": base_atk,
		"base_max_hp": base_max_hp,
		"base_hp": clampi(int(float(unit.hp) / float(mult)), 1, base_max_hp),
		"saved_quotas": {},
		"footprint_radius": maxi(1, int(fatian_info.get("footprint_radius", 1))),
		"attack_radius": maxi(1, int(fatian_info.get("attack_radius", 3))),
		"move_radius": 1,
	}


## 独立行动额度（三头六臂等）：先清空镜像旧值，再按固定类别恢复为 true 的项。
static func _apply_action_quotas(unit, value: Variant) -> void:
	unit.action_quotas.clear()
	if typeof(value) != TYPE_DICTIONARY:
		return
	var quotas: Dictionary = value
	for category in FORMAT.ACTION_QUOTA_CATEGORIES:
		if bool(quotas.get(category, false)):
			unit.action_quotas[category] = true


## 恢复公开保护罩列表；任意条目恢复失败返回 false。
static func _apply_protection_shields(state, values: Variant) -> bool:
	if typeof(values) != TYPE_ARRAY:
		return false
	for raw in values:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var info: Dictionary = raw
		var restore := {
			"caster_id": str(info.get("caster_id", "")),
			"side": str(info.get("side", info.get("owner_side", ""))),
			"target_id": str(info.get("target_id", "")),
			"cell": Vector2i(int(info.get("col", 0)), int(info.get("row", 0))),
			"remaining_turns": maxi(1, int(info.get("remaining_turns", 1))),
			"max_turns": maxi(1, int(info.get("max_turns", info.get("remaining_turns", 1)))),
			"is_hero_shield": bool(info.get("is_hero_shield", false)),
			"enhancement_id": str(info.get("enhancement_id", "")),
		}
		if not ProtectionShieldRulesScript.restore_shield(state, restore):
			return false
	return true


## 恢复公开墙状态（format 31）：cells {col,row} → Vector2i 后交给 board 墙层；
## 任一墙恢复失败返回 false（board 已按自身规则清空墙层）。
static func _apply_walls(state, values: Variant) -> bool:
	if state == null or state.board == null:
		return false
	if typeof(values) != TYPE_ARRAY:
		return false
	var entries: Array = []
	for raw in values:
		if typeof(raw) != TYPE_DICTIONARY:
			return false
		var info: Dictionary = raw
		var cells_raw = info.get("cells", [])
		if typeof(cells_raw) != TYPE_ARRAY:
			return false
		var cells: Array = []
		for item in cells_raw:
			cells.append(_wall_cell_vec(item))
		entries.append({
			"wall_id": str(info.get("wall_id", "")),
			"owner_id": str(info.get("owner_id", "")),
			"owner_side": str(info.get("owner_side", "")),
			"cells": cells,
			"hp": int(info.get("hp", 0)),
			"max_hp": int(info.get("max_hp", 0)),
		})
	if not state.board.set_walls_from_snapshot(entries):
		return false
	state.next_wall_serial = FORMAT.next_wall_serial(entries)
	return true


## 恢复公开墙事件（format 31）：cells / target_cell 公开 {col,row} → 内部 Vector2i，
## 只做镜像回放（缺省 [] / seq 0 覆盖即清残留）；客机不本地执行规则 / 不预测 / 不回滚。
static func _apply_wall_events(state, values: Variant, seq: int) -> void:
	var out: Array = []
	if typeof(values) == TYPE_ARRAY:
		for raw in values:
			if typeof(raw) != TYPE_DICTIONARY:
				continue
			var info: Dictionary = raw
			var event_type := str(info.get("type", ""))
			if not FORMAT.WALL_EVENT_TYPES.has(event_type):
				continue
			var converted: Dictionary = {"type": event_type}
			converted["wall_id"] = str(info.get("wall_id", ""))
			converted["owner_id"] = str(info.get("owner_id", ""))
			converted["owner_side"] = str(info.get("owner_side", ""))
			if event_type == "damaged":
				converted["attacker_id"] = str(info.get("attacker_id", ""))
				converted["target_cell"] = _wall_cell_vec(info.get("target_cell", null))
			converted["cells"] = _wall_cells_vec(info.get("cells", []))
			if event_type == "spawn":
				converted["hp"] = int(info.get("hp", 0))
				converted["max_hp"] = int(info.get("max_hp", 0))
			elif event_type == "damaged":
				converted["damage"] = int(info.get("damage", 0))
				converted["hp"] = int(info.get("hp", 0))
				converted["max_hp"] = int(info.get("max_hp", 0))
				converted["ranged"] = bool(info.get("ranged", false))
			out.append(converted)
	FORMAT.set_wall_events(state, maxi(0, seq), out)


## 墙格公开 {col,row}（或 Vector2i）→ 内部 Vector2i；非法回落哨兵 (-1,-1)。
static func _wall_cell_vec(value: Variant) -> Vector2i:
	if typeof(value) == TYPE_VECTOR2I:
		return value
	if typeof(value) != TYPE_DICTIONARY:
		return Vector2i(-1, -1)
	var cell: Dictionary = value
	var col = cell.get("col", null)
	var row = cell.get("row", null)
	if typeof(col) != TYPE_INT and typeof(col) != TYPE_FLOAT:
		return Vector2i(-1, -1)
	if typeof(row) != TYPE_INT and typeof(row) != TYPE_FLOAT:
		return Vector2i(-1, -1)
	return Vector2i(int(col), int(row))


static func _wall_cells_vec(raw: Variant) -> Array:
	var out: Array = []
	if typeof(raw) != TYPE_ARRAY:
		return out
	for item in raw:
		var cell := _wall_cell_vec(item)
		if cell != Vector2i(-1, -1):
			out.append(cell)
	return out


## 按快照里的坐标重建占用表；死掉的英雄仍保留在棋盘上。
## format 25：优先用 board_cells 逐格重建（法天象地 9 格同 unit_id + fatian 标记）；
## 缺字段的旧快照回退按 units[].pos + fatian 形态算 3×3。
static func _rebuild_board(state, board_cells: Variant) -> void:
	state.board.clear()
	if typeof(board_cells) == TYPE_ARRAY and not (board_cells as Array).is_empty():
		var groups: Dictionary = {}
		for raw in board_cells:
			if typeof(raw) != TYPE_DICTIONARY:
				continue
			var info: Dictionary = raw
			var cell := Vector2i(
				int(info.get("col", -1)), int(info.get("row", -1))
			)
			var unit_id := str(info.get("unit_id", ""))
			if unit_id == "" or not state.board.is_inside(cell):
				continue
			if not groups.has(unit_id):
				groups[unit_id] = []
			var list: Array = groups[unit_id]
			if not list.has(cell):
				list.append(cell)
		for unit_id in groups:
			var cells: Array = groups[unit_id]
			if cells.size() > 1:
				state.board.place_footprint(str(unit_id), cells)
			else:
				state.board.place(str(unit_id), cells[0])
		return
	for side in FORMAT.SIDES:
		var player = state.get_player(side)
		if player == null:
			continue
		for unit in player.board_units():
			if unit == null:
				continue
			if not state.board.is_inside(unit.pos):
				continue
			if bool(unit.get("fatian_active")):
				var cells: Array[Vector2i] = []
				var center: Vector2i = unit.pos
				var form = unit.get("fatian_form")
				if typeof(form) == TYPE_DICTIONARY:
					var raw_center = (form as Dictionary).get("center", unit.pos)
					if typeof(raw_center) == TYPE_VECTOR2I:
						center = raw_center
				for dy in range(-1, 2):
					for dx in range(-1, 2):
						cells.append(center + Vector2i(dx, dy))
				state.board.place_footprint(unit.battle_unit_id, cells)
			else:
				state.board.place(unit.battle_unit_id, unit.pos)


## 快照里的地面宝器写回棋盘（中立占格）。
static func _apply_ground_treasures(state, values: Variant) -> void:
	if state == null or state.board == null or not (values is Array):
		return
	var restored: Dictionary = {}
	for entry in values:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var info: Dictionary = entry
		var cell := Vector2i(int(info.get("col", -1)), int(info.get("row", -1)))
		if not state.board.is_inside(cell):
			continue
		var enhancements = info.get("enhancements", [])
		restored[cell] = {
			"treasure_id": str(info.get("treasure_id", "")),
			"enhancements": FORMAT.string_array(enhancements),
		}
	state.board.set_ground_treasures(restored)
