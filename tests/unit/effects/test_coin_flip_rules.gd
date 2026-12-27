extends "res://tests/test_case.gd"

## 抛硬币效果（`coin_flip_damage_modifier`）纯规则与事件形状：
## - 倍率 num/den + ceil 取整（整数运算，无浮点误差）。
## - 条件的 OR / AND 与「敌方普通棋子」门控、含等于。
## - 独立 coin_flip_rng 从对局种子派生、确定性、记录种子。
## - 公开事件全量累积、seq = size，字段与 decisions/0044 §8 一致。

const DataScript = preload("res://core/rules/coin_flip_rules_data.gd")
const CoinFlipRulesScript = preload("res://core/rules/coin_flip_rules.gd")
const MatchStateScript = preload("res://core/model/match_state.gd")


class FixedRNG extends RefCounted:
	var roll: int = 1
	func _init(value: int = 1) -> void:
		roll = value
	func randi_range(from: int, to: int) -> int:
		return clampi(roll, from, to)


class FakeUnit extends RefCounted:
	var is_hero: bool = false
	var side: String = "player"
	var rarity: int = 3
	var star: int = 1
	func _init(p_side: String, p_rarity: int, p_star: int, p_hero: bool = false) -> void:
		side = p_side
		rarity = p_rarity
		star = p_star
		is_hero = p_hero


func _out_effect() -> Dictionary:
	return {
		"type": DataScript.EFFECT_TYPE,
		"direction": DataScript.DIRECTION_OUT,
		"heads": {"num": 3, "den": 1},
		"tails": {"num": 1, "den": 3},
		"rounding": "ceil",
	}


func _in_effect() -> Dictionary:
	return {
		"type": DataScript.EFFECT_TYPE,
		"direction": DataScript.DIRECTION_IN,
		"heads": {"num": 1, "den": 3},
		"tails": {"num": 3, "den": 1},
		"rounding": "ceil",
	}


func test_multiplier_math_ceil_and_floor() -> void:
	assert_eq(DataScript.apply_multiplier(6, 3, 1, "ceil"), 18, "6×3 = 18")
	assert_eq(DataScript.apply_multiplier(6, 1, 3, "ceil"), 2, "ceil(6/3) = 2")
	assert_eq(DataScript.apply_multiplier(7, 1, 3, "ceil"), 3, "ceil(7/3) = 3")
	assert_eq(DataScript.apply_multiplier(1, 1, 3, "ceil"), 1, "ceil(1/3) = 1")
	assert_eq(DataScript.apply_multiplier(7, 1, 3, "floor"), 2, "floor(7/3) = 2")
	assert_eq(DataScript.apply_multiplier(0, 3, 1, "ceil"), 0, "raw 0 stays 0")
	assert_eq(DataScript.apply_multiplier(-5, 3, 1, "ceil"), 0, "negative stays 0")
	assert_eq(DataScript.apply_multiplier(6, 0, 3, "ceil"), 0, "num 0 stays 0")


func test_multiplier_for_branches_and_effect_lookup() -> void:
	var effect := _out_effect()
	var heads: Dictionary = DataScript.multiplier_for(effect, DataScript.RESULT_HEADS)
	var tails: Dictionary = DataScript.multiplier_for(effect, DataScript.RESULT_TAILS)
	assert_eq(int(heads.get("num", 0)), 3, "heads num 3")
	assert_eq(int(heads.get("den", 0)), 1, "heads den 1")
	assert_eq(int(tails.get("num", 0)), 1, "tails num 1")
	assert_eq(int(tails.get("den", 0)), 3, "tails den 3")
	var fallback: Dictionary = DataScript.multiplier_for({}, DataScript.RESULT_HEADS)
	assert_eq(int(fallback.get("num", 0)), 1, "missing num fallback 1")
	assert_eq(int(fallback.get("den", 0)), 1, "missing den fallback 1")
	var ability := {
		"type": "passive",
		"effects": [effect, _in_effect()],
	}
	assert_eq(
		str(DataScript.effect_for(ability, DataScript.DIRECTION_OUT).get("direction", "")),
		"out", "out effect found"
	)
	assert_eq(
		str(DataScript.effect_for(ability, DataScript.DIRECTION_IN).get("direction", "")),
		"in", "in effect found"
	)
	assert_true(
		DataScript.effect_for({"effects": [{"type": "damage"}]}, "out").is_empty(),
		"non coin-flip effect ignored"
	)


func test_condition_target_gte_or_semantics() -> void:
	var self_unit = FakeUnit.new("player", 3, 2)
	assert_true(
		DataScript.condition_met(
			DataScript.CONDITION_TARGET_GTE, self_unit, FakeUnit.new("enemy", 5, 1)
		),
		"higher rarity alone triggers (OR)"
	)
	assert_true(
		DataScript.condition_met(
			DataScript.CONDITION_TARGET_GTE, self_unit, FakeUnit.new("enemy", 1, 3)
		),
		"higher star alone triggers (OR)"
	)
	assert_true(
		DataScript.condition_met(
			DataScript.CONDITION_TARGET_GTE, self_unit, FakeUnit.new("enemy", 3, 2)
		),
		"equality triggers"
	)
	assert_false(
		DataScript.condition_met(
			DataScript.CONDITION_TARGET_GTE, self_unit, FakeUnit.new("enemy", 1, 1)
		),
		"both lower does not trigger"
	)
	assert_false(
		DataScript.condition_met(
			DataScript.CONDITION_TARGET_GTE, self_unit, FakeUnit.new("player", 5, 5)
		),
		"friendly target rejected"
	)
	assert_false(
		DataScript.condition_met(
			DataScript.CONDITION_TARGET_GTE, self_unit, FakeUnit.new("enemy", 9, 9, true)
		),
		"hero target rejected"
	)


func test_condition_source_lte_and_semantics() -> void:
	var self_unit = FakeUnit.new("enemy", 3, 2)
	assert_true(
		DataScript.condition_met(
			DataScript.CONDITION_SOURCE_LTE, self_unit, FakeUnit.new("player", 2, 1)
		),
		"both lower triggers"
	)
	assert_true(
		DataScript.condition_met(
			DataScript.CONDITION_SOURCE_LTE, self_unit, FakeUnit.new("player", 3, 2)
		),
		"equality triggers"
	)
	assert_false(
		DataScript.condition_met(
			DataScript.CONDITION_SOURCE_LTE, self_unit, FakeUnit.new("player", 5, 1)
		),
		"higher rarity blocks AND"
	)
	assert_false(
		DataScript.condition_met(
			DataScript.CONDITION_SOURCE_LTE, self_unit, FakeUnit.new("player", 1, 3)
		),
		"higher star blocks AND"
	)
	assert_false(
		DataScript.condition_met(
			DataScript.CONDITION_SOURCE_LTE, self_unit, FakeUnit.new("player", 1, 1, true)
		),
		"hero attacker rejected"
	)


func test_flip_heads_and_tails() -> void:
	assert_eq(CoinFlipRulesScript.flip(FixedRNG.new(1)), "heads", "roll 1 = heads")
	assert_eq(CoinFlipRulesScript.flip(FixedRNG.new(2)), "tails", "roll 2 = tails")
	assert_eq(CoinFlipRulesScript.flip(null), "heads", "no rng falls back to heads")


func test_rng_is_derived_from_match_seed_and_deterministic() -> void:
	var first = MatchStateScript.new()
	first.shop_pool_seed = 12345
	var second = MatchStateScript.new()
	second.shop_pool_seed = 12345
	var third = MatchStateScript.new()
	third.shop_pool_seed = 54321
	var rng_a = CoinFlipRulesScript.rng_for(first)
	var rng_b = CoinFlipRulesScript.rng_for(second)
	var rng_c = CoinFlipRulesScript.rng_for(third)
	assert_true(rng_a != null and rng_b != null and rng_c != null, "rng created")
	# 同种子两次派生序列一致；不同种子产生的序列不必相同（只要各自确定性）。
	var seq_a: Array = []
	var seq_b: Array = []
	for index in 20:
		seq_a.append(int(rng_a.randi_range(1, 1000000)))
		seq_b.append(int(rng_b.randi_range(1, 1000000)))
	assert_eq(seq_a, seq_b, "same seed -> same sequence")
	assert_true(
		CoinFlipRulesScript.rng_for(first) == rng_a,
		"rng cached on state"
	)
	assert_eq(
		CoinFlipRulesScript.recorded_seed(first),
		12345 ^ CoinFlipRulesScript.COIN_FLIP_SEED_SALT,
		"seed recorded"
	)
	assert_ne(
		CoinFlipRulesScript.recorded_seed(first), CoinFlipRulesScript.recorded_seed(third),
		"different match seeds -> different coin flip seeds"
	)


func test_event_shape_matches_public_contract() -> void:
	var found := {
		"ability": {"id": "luan_shen_yishi_jiluan"},
		"effect": _out_effect(),
	}
	var resolved: Dictionary = CoinFlipRulesScript.resolve_modifier(
		6, found, FixedRNG.new(1), "caster_1", "source_1", "target_1", Vector2i(3, 5)
	)
	assert_eq(int(resolved.get("damage", 0)), 18, "damage 18")
	var event: Dictionary = resolved.get("event", {})
	assert_eq(str(event.get("type", "")), "coin_flip_out", "type out")
	assert_eq(str(event.get("caster_id", "")), "caster_1", "caster_id")
	assert_eq(str(event.get("source_id", "")), "source_1", "source_id")
	assert_eq(str(event.get("target_id", "")), "target_1", "target_id")
	assert_eq(str(event.get("result", "")), "heads", "result heads")
	assert_eq(int(event.get("multiplier_num", 0)), 3, "multiplier_num")
	assert_eq(int(event.get("multiplier_den", 0)), 1, "multiplier_den")
	assert_eq(int(event.get("damage_before", 0)), 6, "damage_before")
	assert_eq(int(event.get("damage_after", 0)), 18, "damage_after")
	var cell: Dictionary = event.get("cell", {})
	assert_eq(int(cell.get("col", -1)), 3, "cell col")
	assert_eq(int(cell.get("row", -1)), 5, "cell row")
	var in_found := {
		"ability": {"id": "luan_shen_yiluan_jishi"},
		"effect": _in_effect(),
	}
	var in_resolved: Dictionary = CoinFlipRulesScript.resolve_modifier(
		9, in_found, FixedRNG.new(2), "c", "s", "t", Vector2i.ZERO
	)
	var in_event: Dictionary = in_resolved.get("event", {})
	assert_eq(str(in_event.get("type", "")), "coin_flip_in", "type in")
	assert_eq(int(in_event.get("damage_after", 0)), 27, "tails ×3 = 27")
	# 公开事件只含 0044 §8 的 10 个字段，不泄露内部 ability_id / direction。
	var expected_keys := [
		"type", "caster_id", "source_id", "target_id", "result",
		"multiplier_num", "multiplier_den", "damage_before", "damage_after", "cell",
	]
	assert_eq(event.keys().size(), expected_keys.size(), "event has exactly 10 keys")
	for key in expected_keys:
		assert_true(event.has(key), "event has public key %s" % key)
	assert_false(event.has("ability_id"), "event has no ability_id")
	assert_false(event.has("direction"), "event has no direction")
	assert_eq(in_event.keys().size(), expected_keys.size(), "in event has exactly 10 keys")
	assert_false(in_event.has("ability_id"), "in event has no ability_id")
	assert_false(in_event.has("direction"), "in event has no direction")


func test_events_accumulate_and_seq_equals_size() -> void:
	var state = MatchStateScript.new()
	assert_eq(CoinFlipRulesScript.recorded_seq(state), 0, "fresh seq 0")
	assert_eq(CoinFlipRulesScript.recorded_events(state).size(), 0, "fresh events empty")
	CoinFlipRulesScript.record_events(state, [{"type": "coin_flip_out"}])
	assert_eq(CoinFlipRulesScript.recorded_events(state).size(), 1, "one event")
	assert_eq(CoinFlipRulesScript.recorded_seq(state), 1, "seq 1")
	CoinFlipRulesScript.record_events(state, [
		{"type": "coin_flip_out"}, {"type": "coin_flip_in"},
	])
	assert_eq(CoinFlipRulesScript.recorded_events(state).size(), 3, "three events accumulated")
	assert_eq(CoinFlipRulesScript.recorded_seq(state), 3, "seq = size")
	# 与快照 capture 的公开契约对齐（coder-net 读 state 的 coinflip_events/coinflip_seq）。
	assert_eq(int(state.coinflip_seq), 3, "state coinflip_seq = 3")
	assert_eq((state.coinflip_events as Array).size(), 3, "state carries events")
	# clear_events 属性与 meta 同步清空。
	CoinFlipRulesScript.clear_events(state)
	assert_eq(CoinFlipRulesScript.recorded_seq(state), 0, "cleared seq 0")
	assert_eq(CoinFlipRulesScript.recorded_events(state).size(), 0, "cleared events empty")
	assert_eq(int(state.coinflip_seq), 0, "cleared property seq 0")
	assert_eq((state.coinflip_events as Array).size(), 0, "cleared property events")
	assert_true(state.has_meta(CoinFlipRulesScript.SEQ_META), "clear keeps meta key at 0")
	assert_eq(int(state.get_meta(CoinFlipRulesScript.SEQ_META)), 0, "meta seq 0")
	assert_eq((state.get_meta(CoinFlipRulesScript.EVENTS_META) as Array).size(), 0, "meta empty")
	# 读取优先级与 net coinflip_events_of / seq_of 一致：属性优先、meta 兜底。
	state.set_meta(CoinFlipRulesScript.EVENTS_META, [{"type": "coin_flip_out"}])
	state.set_meta(CoinFlipRulesScript.SEQ_META, 9)
	assert_eq(CoinFlipRulesScript.recorded_seq(state), 0, "property wins over meta (seq)")
	assert_eq(CoinFlipRulesScript.recorded_events(state).size(), 0, "property wins over meta")
	var legacy = RefCounted.new()
	legacy.set_meta(CoinFlipRulesScript.EVENTS_META, [{"type": "coin_flip_out"}])
	legacy.set_meta(CoinFlipRulesScript.SEQ_META, 4)
	assert_eq(CoinFlipRulesScript.recorded_events(legacy).size(), 1, "meta fallback events")
	assert_eq(CoinFlipRulesScript.recorded_seq(legacy), 4, "meta fallback seq")
