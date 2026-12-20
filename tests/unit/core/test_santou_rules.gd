extends "res://tests/test_case.gd"

## 猴哥 2★ 强化「三头六臂」（2026-12-18 用户确认）：
## - 2★ 池第 1 项；被动强化（0 金、不消耗行动、无主动释放、无行动按钮）。
## - 拥有者每个己方回合不再受“移动/普攻/耗行动技能三选一”限制，改为三类各一次：
##   普通移动/凌空 1 次；普攻最多按风怒上限（无风怒 1 / 风怒 2）；
##   消耗行动的主动技能合计 1 个（隐身法/画地为牢/七十二变等任选其一）。
## - 顺序任意、逐步实时校验；失败不消耗额度/金币/行动；下个己方回合开始重置。
## - 不消耗行动的技能（筋斗云/火眼金睛）不占额度照旧；筋斗云不算普通移动。
## - 七十二变按当前形态是否拥有三头六臂判定；已用状态跟原单位走、不重置。
## - 非拥有者（含变身后失去）完全保持默认“每回合一种行动”。
## - has_acted_this_turn 仍表示做过任意行动；独立额度由 action_quotas 字段/查询接口判定。

const MatchStateScript = preload("res://core/model/match_state.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const StarRulesScript = preload("res://core/rules/star_rules.gd")
const ActionRulesScript = preload("res://core/rules/action_rules.gd")
const ActionWindowScript = preload("res://core/rules/action_window.gd")
const MovementRulesScript = preload("res://core/rules/movement_rules.gd")
const AttackRulesScript = preload("res://core/rules/attack_rules.gd")
const AbilityRulesScript = preload("res://core/rules/ability_rules.gd")
const StealthRulesScript = preload("res://core/rules/stealth_rules.gd")
const HuoyanRulesScript = preload("res://core/rules/huoyan_rules.gd")
const CloudRulesScript = preload("res://core/rules/cloud_rules.gd")
const QishierRulesScript = preload("res://core/rules/qishier_rules.gd")
const ProtectionShieldRulesScript = preload("res://core/rules/protection_shield_rules.gd")
const DurationRulesScript = preload("res://core/rules/duration_rules.gd")
const KeywordRulesScript = preload("res://core/rules/keyword_rules.gd")
const EnhancementRulesScript = preload("res://core/rules/enhancement_rules.gd")
const MergeRulesScript = preload("res://core/rules/merge_rules.gd")
const DeploymentRulesScript = preload("res://core/rules/deployment_rules.gd")
const SellRulesScript = preload("res://core/rules/sell_rules.gd")
const TreasureRulesScript = preload("res://core/rules/treasure_rules.gd")
const BattleRNGScript = preload("res://core/rng/battle_rng.gd")

const SANTS_ID := "monkey_enhance_santou"
const YINSHEN_ID := "monkey_enhance_yinshen"
const HUOYAN_ID := "monkey_enhance_huoyan"
const QISHIER_ID := "monkey_enhance_qishier"
const HUADI_ID := "monkey_enhance_huadi"
const CLOUD_ID := "monkey_somersault_cloud"
const TREASURE_ID := "dinghai_shenzhen"


func _db():
	var db = load("res://autoload/config_db.gd").new()
	assert_true(db.load_all(), "ConfigDB loads")
	return db


func _hero_def() -> Dictionary:
	return {
		"is_hero": true,
		"rarity": 0,
		"attack_pattern": "any",
		"move_pattern": "any",
		"stats": {"hp": 30, "atk": 1, "mov": 1, "rng": 1},
	}


func _monkey_def(traits: Array = ["first_strike"]) -> Dictionary:
	return {
		"id": "monkey_king",
		"is_hero": false,
		"rarity": 1,
		"cost": 3,
		"attack_pattern": "any",
		"move_pattern": "airwalk",
		"tags": ["monkey"],
		"abilities": ["basic_attack", CLOUD_ID],
		"traits": traits,
		"stats": {"hp": 10, "atk": 4, "mov": 2, "rng": 1},
		"flags": {"shop_eligible": true, "sellable": true, "benchable": true},
	}


func _blade_def() -> Dictionary:
	return {
		"id": "ink_blade",
		"is_hero": false,
		"rarity": 1,
		"cost": 3,
		"attack_pattern": "any",
		"move_pattern": "orthogonal",
		"abilities": ["basic_attack"],
		"traits": [],
		"stats": {"hp": 20, "atk": 5, "mov": 2, "rng": 1},
		"flags": {"shop_eligible": true, "sellable": true, "benchable": true},
	}


func _state():
	var state = MatchStateScript.new()
	var ok: bool = state.setup(
		{
			"first_side": "player",
			"max_rounds": 30,
			"heroes": {"player": "h_p", "enemy": "h_e"},
			"star_scaling": {"hp": [1.0, 2.0, 4.0], "atk": [1.0, 2.0, 4.0]},
		},
		{"h_p": _hero_def(), "h_e": _hero_def()},
		{
			"cols": 8,
			"rows": 8,
			"deployment": {
				"player": {"rows": [6, 7]},
				"enemy": {"rows": [0, 1]},
			},
			"hero_start": {
				"player": {"col": 0, "row": 7},
				"enemy": {"col": 7, "row": 0},
			},
		}
	)
	assert_true(ok, "state setup")
	MatchFlowScript.start_match(state)
	state.get_player("player").gold = 100
	state.get_player("enemy").gold = 100
	state.get_player("player").ensure_bench()
	state.get_player("enemy").ensure_bench()
	return state


func _add_unit(state, side: String, unit_id: String, def: Dictionary, pos: Vector2i, star := 1):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, str(def.get("id", "test")), def, side, pos, star)
	unit.entry_seq = state.next_entry_seq()
	if def.has("id") and str(def.get("id", "")) != "test":
		StarRulesScript.apply_to_unit(unit, def, state.star_scaling)
	state.get_player(side).add_unit(unit)
	assert_true(state.board.place(unit_id, pos), "place unit %s" % unit_id)
	return unit


func _monkey(
	state,
	pos: Vector2i,
	abilities: Dictionary,
	enhancements: Array = [SANTS_ID],
	side := "player",
	unit_id := "p_monkey",
	star := 1,
	traits: Array = ["first_strike"]
):
	var unit = _add_unit(state, side, unit_id, _monkey_def(traits), pos, star)
	for value in enhancements:
		unit.add_enhancement(str(value))
	EnhancementRulesScript.apply_traits(unit, unit.enhancements, abilities)
	return unit


func _blade(state, pos: Vector2i, side := "enemy", unit_id := "e_blade", star := 1):
	return _add_unit(state, side, unit_id, _blade_def(), pos, star)


## 模拟导演的普通移动：类别校验 + MovementRules + mark_moved。
func _move(state, unit, target: Vector2i) -> bool:
	if not ActionRulesScript.can_move(unit):
		return false
	if not MovementRulesScript.move_unit(state.board, unit, target, {}, state):
		return false
	unit.mark_moved()
	return true


func _attack(state, attacker_id: String, target_id: String, abilities := {}) -> Dictionary:
	return AttackRulesScript.apply_attack(
		state, attacker_id, target_id, {}, abilities, BattleRNGScript.new(1)
	)


func _treasures(db) -> Dictionary:
	return {TREASURE_ID: db.get_treasure(TREASURE_ID)}


# ---------------------------------------------------------------------------
# 1. 数据 / 2★ 池 / ConfigDB schema
# ---------------------------------------------------------------------------

func test_config_santou_data_and_two_star_pool() -> void:
	var db = _db()
	var ability: Dictionary = db.get_ability(SANTS_ID)
	assert_false(ability.is_empty(), "santou ability exists")
	assert_eq(str(ability.get("type", "")), "enhancement", "santou is enhancement")
	assert_false(bool(ability.get("placeholder", false)), "santou is not placeholder")
	assert_eq(int(ability.get("gold_cost", -1)), 0, "santou costs 0 gold")
	assert_eq(str(ability.get("action_cost", "")), "none", "santou does not consume the action")
	assert_true(EnhancementRulesScript.is_action_quota_ability(ability),
		"santou declares generic action_quota effect")
	assert_eq(EnhancementRulesScript.action_quota_categories(ability),
		["move", "attack", "action_skill"], "three separate quotas")
	assert_true(ability.get("effects", []).size() == 1, "only action_quota effect")
	# 没有主动释放效果：不是任何主动强化/免费技能。
	assert_false(EnhancementRulesScript.has_effect(ability, EnhancementRulesScript.TRUESIGHT),
		"no truesight effect")
	assert_false(ProtectionShieldRulesScript.is_shield_ability(ability), "not shield")
	assert_false(StealthRulesScript.has_stealth_effect(ability), "not stealth")
	assert_false(QishierRulesScript.is_transform_ability(ability), "not transform")
	assert_false(HuoyanRulesScript.is_mark_ability(ability), "not mark")
	assert_false(CloudRulesScript.is_cloud_ability(ability), "not cloud")

	var cloud: Dictionary = db.get_ability(CLOUD_ID)
	var pools: Dictionary = cloud.get("enhancement_pools", {})
	assert_eq(pools.get("1", []), [YINSHEN_ID, HUOYAN_ID, QISHIER_ID], "1-star pool unchanged")
	assert_eq(pools.get("2", []), [SANTS_ID, "monkey_enhance_dingshen", HUADI_ID],
		"2-star pool still santou / dingshen / huadi")
	assert_eq(pools.get("3", []),
		["monkey_enhance_fatiang", "monkey_enhance_jingang", "monkey_enhance_haomao",
			"monkey_enhance_shenwaihuashen"],
		"3-star pool has four enhancements")
	assert_false(bool(db.get_ability("monkey_enhance_dingshen").get("placeholder", false)),
		"dingshen is implemented (immobilize)")

	# 被动强化不能被当作免费技能释放（can_use_free 只认 cloud_move / mark）。
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 5), db.abilities, [SANTS_ID])
	assert_false(AbilityRulesScript.can_use_free(state, monkey, ability),
		"santou is not a releasable free skill")
	assert_eq(ActionRulesScript.available_actions(monkey).size(), 3,
		"santou grants three available action categories")

	# ConfigDB 校验 action_quota schema：未知类别 / 重复 / 空 / 非数组都报错。
	var bad = load("res://autoload/config_db.gd").new()
	bad._validate_action_quota_effects(
		{"effects": [{"type": "action_quota", "quotas": ["move", "move"]}]}, "bad"
	)
	assert_eq(bad.errors.size(), 1, "duplicate category rejected")
	bad._validate_action_quota_effects(
		{"effects": [{"type": "action_quota", "quotas": ["teleport"]}]}, "bad"
	)
	assert_eq(bad.errors.size(), 2, "unknown category rejected")
	bad._validate_action_quota_effects(
		{"effects": [{"type": "action_quota", "quotas": []}]}, "bad"
	)
	assert_eq(bad.errors.size(), 3, "empty quotas rejected")
	bad._validate_action_quota_effects(
		{"effects": [{"type": "action_quota", "quotas": "move"}]}, "bad"
	)
	assert_eq(bad.errors.size(), 4, "non-array quotas rejected")
	bad._validate_action_quota_effects(
		{"effects": [{"type": "action_quota", "quotas": ["move", "attack", "action_skill"]}]},
		"ok"
	)
	assert_eq(bad.errors.size(), 4, "valid quotas pass")
	bad.free()
	db.free()


# ---------------------------------------------------------------------------
# 2. 挂接 / 公开字段 / 快照形态字段 / 重置
# ---------------------------------------------------------------------------

func test_apply_traits_public_fields_and_reset() -> void:
	var db = _db()
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 5), db.abilities, [SANTS_ID])
	assert_true(ActionRulesScript.uses_separate_quotas(monkey), "uses separate quotas")
	for category in ["move", "attack", "action_skill"]:
		assert_true(ActionRulesScript.has_action_quota(monkey, category),
			"quota %s enabled" % category)
	assert_false(ActionRulesScript.has_action_quota(monkey, "other"), "unknown category false")
	# 不写入 traits / keyword_stacks，不污染词条印章或介绍框词条区。
	assert_false(monkey.traits.has("multi_action"), "no extra trait marker")
	assert_true(monkey.traits == ["first_strike"], "traits unchanged")
	assert_eq(monkey.keyword_stacks.keys(), ["first_strike"], "keyword stacks unchanged")

	# 公开字段默认值与查询 helper。
	assert_false(monkey.action_skill_used_this_turn, "skill quota starts unused")
	assert_true(ActionRulesScript.can_move(monkey), "can_move")
	assert_true(ActionRulesScript.can_attack(monkey), "can_attack")
	assert_true(ActionRulesScript.can_use_action_skill(monkey), "can_use_action_skill")
	assert_true(ActionRulesScript.can_action_skill(monkey), "can_action_skill alias")
	assert_true(ActionRulesScript.can_act_any(monkey), "can_act_any alias")
	assert_true(ActionWindowScript.can_category(monkey, "player", ActionRulesScript.ACTION_MOVE),
		"ActionWindow category move")
	assert_true(ActionWindowScript.can_category(monkey, "player", ActionRulesScript.ACTION_ATTACK),
		"ActionWindow category attack")
	assert_true(ActionWindowScript.can_category(monkey, "player", ActionRulesScript.ACTION_SKILL),
		"ActionWindow category skill")
	assert_false(ActionWindowScript.can_category(monkey, "enemy", ActionRulesScript.ACTION_MOVE),
		"wrong side category false")

	# 形态快照（七十二变用）字段级往返：action_quotas 随当前形态复制。
	var snap: Dictionary = monkey.snapshot_form()
	assert_true(snap.has("action_quotas"), "snapshot_form carries action_quotas")
	var other = _add_unit(state, "player", "p_other", _monkey_def(), Vector2i(5, 5))
	other.apply_form_snapshot(snap)
	assert_true(ActionRulesScript.uses_separate_quotas(other), "form snapshot copies quotas")
	assert_true(ActionRulesScript.has_action_quota(other, "attack"), "copied attack quota")

	# 回合标记：used 后 has_acted=true；begin_turn 重置次数与技能额度，不清 action_quotas。
	monkey.mark_action_skill_used()
	assert_true(monkey.has_acted_this_turn, "skill sets has_acted")
	assert_true(monkey.action_skill_used_this_turn, "skill quota flag set")
	assert_false(ActionRulesScript.can_use_action_skill(monkey), "skill quota spent")
	assert_true(ActionRulesScript.can_move(monkey), "move still available")
	monkey.moved_this_turn = true
	monkey.attacks_made_this_turn = 1
	monkey.cloud_used_this_turn = true
	monkey.huoyan_used_this_turn = true
	monkey.begin_turn()
	assert_false(monkey.has_acted_this_turn, "begin_turn clears has_acted")
	assert_false(monkey.moved_this_turn, "begin_turn clears moved")
	assert_eq(monkey.attacks_made_this_turn, 0, "begin_turn clears attacks_made")
	assert_false(monkey.action_skill_used_this_turn, "begin_turn clears skill quota flag")
	assert_false(monkey.cloud_used_this_turn, "begin_turn clears cloud_used")
	assert_false(monkey.huoyan_used_this_turn, "begin_turn clears huoyan_used")
	assert_true(ActionRulesScript.has_action_quota(monkey, "move"),
		"begin_turn keeps action_quotas")
	db.free()


# ---------------------------------------------------------------------------
# 3. 默认（无三头六臂）行为不变
# ---------------------------------------------------------------------------

func test_default_behaviour_without_santou_unchanged() -> void:
	var db = _db()
	# 移动后不能普攻 / 耗行动技能 / 再移动，免费技能照可用。
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 5), db.abilities, [YINSHEN_ID, HUOYAN_ID])
	var enemy = _blade(state, Vector2i(3, 3))
	var gold_before: int = state.get_player("player").gold
	assert_true(_move(state, monkey, Vector2i(3, 4)), "default move ok")
	assert_true(monkey.has_acted_this_turn, "move sets has_acted")
	assert_false(ActionRulesScript.can_attack(monkey), "default cannot attack after move")
	assert_false(ActionRulesScript.can_use_action_skill(monkey), "default cannot skill after move")
	assert_false(ActionRulesScript.can_act(monkey), "default no longer actionable")
	assert_eq(ActionRulesScript.available_actions(monkey).size(), 0, "no actions left")
	var atk_after_move: Dictionary = _attack(state, monkey.battle_unit_id, enemy.battle_unit_id)
	assert_false(bool(atk_after_move.get("ok", false)), "attack after move rejected")
	assert_eq(str(atk_after_move.get("error_code", "")), AttackRulesScript.ERR_CANNOT_ACT,
		"attack cannot act")
	assert_eq(enemy.hp, 20, "no damage on rejected attack")
	var stealth_after_move: Dictionary = StealthRulesScript.apply(
		state, monkey.battle_unit_id, db.get_ability(YINSHEN_ID)
	)
	assert_false(bool(stealth_after_move.get("ok", false)), "skill after move rejected")
	assert_eq(str(stealth_after_move.get("error_code", "")), StealthRulesScript.ERR_CANNOT_ACT,
		"skill cannot act")
	assert_eq(int(state.get_player("player").gold), gold_before, "no gold spent on rejected skill")
	assert_false(monkey.is_stealthed(), "not stealthed")
	# 免费技能（火眼金睛）行动用完后仍可放。
	var huoyan: Dictionary = HuoyanRulesScript.apply(
		state, monkey.battle_unit_id, enemy.battle_unit_id, db.get_ability(HUOYAN_ID)
	)
	assert_true(bool(huoyan.get("ok", false)), "free huoyan still usable after acting")
	assert_true(monkey.has_mark(), "mark applied")
	assert_eq(int(state.get_player("player").gold), gold_before - 1, "huoyan gold spent")
	# 直接调用移动执行器同样被默认规则拦截。
	assert_false(MovementRulesScript.move_unit(state.board, monkey, Vector2i(3, 4), {}, state),
		"direct movement executor rejects second move")

	# 普攻后不能移动/放技能。
	var state2 = _state()
	var monkey2 = _monkey(state2, Vector2i(3, 5), db.abilities, [YINSHEN_ID])
	var enemy2 = _blade(state2, Vector2i(3, 4))
	var hit: Dictionary = _attack(state2, monkey2.battle_unit_id, enemy2.battle_unit_id)
	assert_true(bool(hit.get("ok", false)), "default attack ok")
	assert_false(_move(state2, monkey2, Vector2i(3, 3)), "cannot move after attack")
	assert_eq(str(StealthRulesScript.apply(
		state2, monkey2.battle_unit_id, db.get_ability(YINSHEN_ID)
	).get("error_code", "")), StealthRulesScript.ERR_CANNOT_ACT, "cannot skill after attack")

	# 耗行动技能后不能移动/普攻。
	var state3 = _state()
	var monkey3 = _monkey(state3, Vector2i(3, 5), db.abilities, [YINSHEN_ID])
	var enemy3 = _blade(state3, Vector2i(3, 4))
	assert_true(bool(StealthRulesScript.apply(
		state3, monkey3.battle_unit_id, db.get_ability(YINSHEN_ID)
	).get("ok", false)), "default stealth ok")
	assert_false(_move(state3, monkey3, Vector2i(3, 3)), "cannot move after action skill")
	assert_eq(str(_attack(state3, monkey3.battle_unit_id, enemy3.battle_unit_id)
		.get("error_code", "")), AttackRulesScript.ERR_CANNOT_ACT,
		"cannot attack after action skill")

	# 普通棋子（非猴哥）不受影响。
	var state4 = _state()
	var blade = _blade(state4, Vector2i(2, 5), "player", "p_blade")
	var foe = _blade(state4, Vector2i(2, 4), "enemy", "e_foe")
	assert_true(_move(state4, blade, Vector2i(2, 4)) == false, "occupied move fails")
	assert_true(_move(state4, blade, Vector2i(3, 5)), "blade moves")
	assert_false(ActionRulesScript.can_attack(blade), "blade cannot attack after move")
	assert_eq(str(_attack(state4, blade.battle_unit_id, foe.battle_unit_id)
		.get("error_code", "")), AttackRulesScript.ERR_CANNOT_ACT, "blade attack rejected")
	db.free()


# ---------------------------------------------------------------------------
# 4. 三头六臂：三类各一次、顺序任意、实时校验
# ---------------------------------------------------------------------------

func test_santou_move_attack_skill_order_move_attack_skill() -> void:
	var db = _db()
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 5), db.abilities, [SANTS_ID, YINSHEN_ID, HUADI_ID])
	var enemy = _blade(state, Vector2i(3, 3))
	var hero = state.get_hero("player")
	assert_true(_move(state, monkey, Vector2i(3, 4)), "move ok")
	assert_true(monkey.has_acted_this_turn, "has_acted true after move")
	assert_true(monkey.moved_this_turn, "moved flag")
	assert_false(ActionRulesScript.can_move(monkey), "move quota spent")
	assert_true(ActionRulesScript.can_attack(monkey), "attack quota remains")
	assert_true(ActionRulesScript.can_use_action_skill(monkey), "skill quota remains")
	assert_true(ActionRulesScript.can_act(monkey), "still actionable (remaining quotas)")

	var hit: Dictionary = _attack(state, monkey.battle_unit_id, enemy.battle_unit_id)
	assert_true(bool(hit.get("ok", false)), "attack ok after move")
	assert_eq(int(hit.get("damage", 0)), 4, "normal ATK damage, no stacking")
	assert_eq(enemy.hp, 16, "target damaged")
	assert_eq(monkey.attacks_made_this_turn, 1, "attacks_made increments")
	assert_true(monkey.has_acted_this_turn, "has_acted true after attack")
	assert_false(ActionRulesScript.can_attack(monkey), "no windfury => attack done")
	assert_true(ActionRulesScript.can_use_action_skill(monkey), "skill still remains")

	var cast: Dictionary = StealthRulesScript.apply(
		state, monkey.battle_unit_id, db.get_ability(YINSHEN_ID)
	)
	assert_true(bool(cast.get("ok", false)), "action skill ok after move+attack")
	assert_eq(int(state.get_player("player").gold), 99, "stealth costs 1 gold")
	assert_true(monkey.action_skill_used_this_turn, "skill quota flag set")
	assert_true(monkey.is_stealthed(), "stealthed")
	assert_true(monkey.has_acted_this_turn, "has_acted stays true")
	assert_false(ActionRulesScript.can_move(monkey), "move quota spent")
	assert_false(ActionRulesScript.can_attack(monkey), "attack quota spent")
	assert_false(ActionRulesScript.can_use_action_skill(monkey), "skill quota spent")
	assert_false(ActionRulesScript.can_act(monkey), "all three used => not actionable")
	assert_eq(ActionRulesScript.available_actions(monkey).size(), 0, "no actions left")
	assert_false(ActionWindowScript.is_actionable(monkey, "player"), "ActionWindow exhausted")

	# 第二类各一次：移动 / 普攻 / 耗行动技能再次尝试都失败且不扣费。
	assert_false(_move(state, monkey, Vector2i(3, 2)), "second move rejected")
	assert_eq(monkey.pos, Vector2i(3, 4), "pos unchanged")
	assert_false(MovementRulesScript.move_unit(state.board, monkey, Vector2i(3, 2), {}, state),
		"second move rejected by executor")
	var second_hit: Dictionary = _attack(state, monkey.battle_unit_id, enemy.battle_unit_id)
	assert_false(bool(second_hit.get("ok", false)), "second attack rejected")
	assert_eq(str(second_hit.get("error_code", "")), AttackRulesScript.ERR_CANNOT_ACT,
		"second attack cannot act")
	assert_eq(enemy.hp, 16, "no second damage")
	var second_skill: Dictionary = ProtectionShieldRulesScript.apply(
		state, monkey.battle_unit_id, hero.battle_unit_id, db.get_ability(HUADI_ID)
	)
	assert_false(bool(second_skill.get("ok", false)), "second action skill rejected")
	assert_eq(str(second_skill.get("error_code", "")), ProtectionShieldRulesScript.ERR_CANNOT_ACT,
		"second action skill cannot act")
	assert_eq(int(state.get_player("player").gold), 99, "no gold spent on rejected skill")
	assert_false(ProtectionShieldRulesScript.is_shielded(hero), "no shield created")
	db.free()


func test_santou_order_skill_attack_move() -> void:
	var db = _db()
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 5), db.abilities, [SANTS_ID, YINSHEN_ID])
	var enemy = _blade(state, Vector2i(3, 4))
	var cast: Dictionary = StealthRulesScript.apply(
		state, monkey.battle_unit_id, db.get_ability(YINSHEN_ID)
	)
	assert_true(bool(cast.get("ok", false)), "skill first ok")
	assert_true(monkey.action_skill_used_this_turn, "skill flag")
	assert_false(ActionRulesScript.can_use_action_skill(monkey), "skill quota used")
	assert_true(ActionRulesScript.can_attack(monkey), "attack quota remains")
	assert_true(ActionRulesScript.can_move(monkey), "move quota remains")
	var hit: Dictionary = _attack(state, monkey.battle_unit_id, enemy.battle_unit_id)
	assert_true(bool(hit.get("ok", false)), "attack second ok")
	assert_eq(enemy.hp, 16, "hit")
	assert_false(monkey.is_stealthed(), "attack breaks stealth")
	assert_true(_move(state, monkey, Vector2i(3, 3)), "move last ok (airwalk over enemy)")
	assert_eq(monkey.pos, Vector2i(3, 3), "moved")
	assert_false(ActionRulesScript.can_act(monkey), "all used")
	db.free()


func test_santou_order_attack_move_skill() -> void:
	var db = _db()
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 5), db.abilities, [SANTS_ID, HUADI_ID])
	var enemy = _blade(state, Vector2i(3, 4))
	var ally = _blade(state, Vector2i(4, 5), "player", "p_ally")
	var hit: Dictionary = _attack(state, monkey.battle_unit_id, enemy.battle_unit_id)
	assert_true(bool(hit.get("ok", false)), "attack first ok")
	assert_true(_move(state, monkey, Vector2i(3, 3)), "move after attack ok")
	assert_eq(monkey.pos, Vector2i(3, 3), "moved")
	var cast: Dictionary = ProtectionShieldRulesScript.apply(
		state, monkey.battle_unit_id, ally.battle_unit_id, db.get_ability(HUADI_ID)
	)
	assert_true(bool(cast.get("ok", false)), "shield skill last ok")
	assert_eq(int(state.get_player("player").gold), 95, "huadi costs 5 gold")
	assert_true(ProtectionShieldRulesScript.is_shielded(ally), "ally shielded")
	assert_false(ActionRulesScript.can_act(monkey), "all used")
	db.free()


func test_santou_failures_do_not_spend_quota_or_gold() -> void:
	var db = _db()
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 5), db.abilities, [SANTS_ID, YINSHEN_ID, HUADI_ID])
	var enemy = _blade(state, Vector2i(3, 3))  # distance 2: out of rng 1
	# 失败移动：不消耗移动额度。
	assert_false(_move(state, monkey, Vector2i(3, 7)), "invalid airwalk target fails")
	assert_false(monkey.moved_this_turn, "failed move keeps moved false")
	assert_false(monkey.has_acted_this_turn, "failed move keeps has_acted false")
	assert_true(ActionRulesScript.can_move(monkey), "move quota intact")
	# 失败攻击（射程外）：不消耗攻击额度。
	var far_hit: Dictionary = _attack(state, monkey.battle_unit_id, enemy.battle_unit_id)
	assert_false(bool(far_hit.get("ok", false)), "out-of-range attack fails")
	assert_eq(str(far_hit.get("error_code", "")), AttackRulesScript.ERR_OUT_OF_RANGE,
		"out of range code")
	assert_eq(monkey.attacks_made_this_turn, 0, "failed attack keeps attacks_made 0")
	assert_false(monkey.has_acted_this_turn, "failed attack keeps has_acted false")
	# 失败技能（金币不足）：不扣金、不占技能额度。
	state.get_player("player").gold = 0
	var poor: Dictionary = StealthRulesScript.apply(
		state, monkey.battle_unit_id, db.get_ability(YINSHEN_ID)
	)
	assert_false(bool(poor.get("ok", false)), "no gold stealth fails")
	assert_eq(str(poor.get("error_code", "")), StealthRulesScript.ERR_NOT_ENOUGH_GOLD,
		"not enough gold")
	assert_false(monkey.action_skill_used_this_turn, "failed skill keeps quota")
	assert_false(monkey.has_acted_this_turn, "failed skill keeps has_acted false")
	state.get_player("player").gold = 100
	# 失败技能（非法目标自己）：不扣金、不占技能额度。
	var self_shield: Dictionary = ProtectionShieldRulesScript.apply(
		state, monkey.battle_unit_id, monkey.battle_unit_id, db.get_ability(HUADI_ID)
	)
	assert_false(bool(self_shield.get("ok", false)), "shield self invalid")
	assert_eq(int(state.get_player("player").gold), 100, "no gold spent on invalid target")
	assert_false(monkey.action_skill_used_this_turn, "invalid target keeps skill quota")

	# 全部额度仍完整：按 移动 → 普攻 → 技能 执行成功；再次尝试拒绝。
	assert_true(_move(state, monkey, Vector2i(3, 4)), "move ok after failures")
	var hit: Dictionary = _attack(state, monkey.battle_unit_id, enemy.battle_unit_id)
	assert_true(bool(hit.get("ok", false)), "attack ok adjacent")
	var ally = _blade(state, Vector2i(5, 5), "player", "p_ally")
	var cast: Dictionary = ProtectionShieldRulesScript.apply(
		state, monkey.battle_unit_id, ally.battle_unit_id, db.get_ability(HUADI_ID)
	)
	assert_true(bool(cast.get("ok", false)), "skill ok after failures")
	assert_eq(int(state.get_player("player").gold), 95, "only successful skill spent gold")
	assert_false(ActionRulesScript.can_act(monkey), "all used")
	var second_skill: Dictionary = StealthRulesScript.apply(
		state, monkey.battle_unit_id, db.get_ability(YINSHEN_ID)
	)
	assert_eq(str(second_skill.get("error_code", "")), StealthRulesScript.ERR_CANNOT_ACT,
		"second action skill blocked by quota (even though stealth inactive)")
	assert_eq(int(state.get_player("player").gold), 95, "no extra gold spent")
	db.free()


func test_santou_turn_reset_and_independent_monkeys() -> void:
	var db = _db()
	var state = _state()
	var m1 = _monkey(state, Vector2i(3, 5), db.abilities, [SANTS_ID, HUADI_ID], "player", "p_m1")
	var m2 = _monkey(state, Vector2i(5, 5), db.abilities, [SANTS_ID, HUADI_ID], "player", "p_m2")
	var e1 = _blade(state, Vector2i(3, 4), "enemy", "e1")
	var e2 = _blade(state, Vector2i(5, 4), "enemy", "e2")
	var ally = _blade(state, Vector2i(4, 6), "player", "p_ally")
	assert_true(bool(_attack(state, m1.battle_unit_id, e1.battle_unit_id).get("ok", false)),
		"m1 attack")
	var cast1: Dictionary = ProtectionShieldRulesScript.apply(
		state, m1.battle_unit_id, ally.battle_unit_id, db.get_ability(HUADI_ID)
	)
	assert_true(bool(cast1.get("ok", false)), "m1 skill")
	assert_true(_move(state, m1, Vector2i(3, 3)), "m1 move")
	assert_false(ActionRulesScript.can_act(m1), "m1 exhausted")
	# m2 独立：自己的三类额度不受 m1 影响。
	assert_true(ActionRulesScript.can_move(m2), "m2 move independent")
	assert_true(ActionRulesScript.can_attack(m2), "m2 attack independent")
	assert_true(ActionRulesScript.can_use_action_skill(m2), "m2 skill independent")
	assert_true(bool(_attack(state, m2.battle_unit_id, e2.battle_unit_id).get("ok", false)),
		"m2 attack independent")
	assert_true(_move(state, m2, Vector2i(5, 3)), "m2 move independent")
	assert_false(ActionRulesScript.can_act(m1), "m1 still exhausted")

	# 下个己方回合开始全部重置。
	var state2 = _state()
	var mon = _monkey(state2, Vector2i(3, 5), db.abilities, [SANTS_ID, YINSHEN_ID])
	var foe = _blade(state2, Vector2i(3, 4))
	assert_true(bool(_attack(state2, mon.battle_unit_id, foe.battle_unit_id).get("ok", false)),
		"turn attack")
	assert_true(bool(StealthRulesScript.apply(
		state2, mon.battle_unit_id, db.get_ability(YINSHEN_ID)
	).get("ok", false)), "turn stealth")
	assert_true(_move(state2, mon, Vector2i(3, 3)), "turn move")
	assert_false(ActionRulesScript.can_act(mon), "all quotas spent before turn end")
	MatchFlowScript.end_turn(state2, "player")
	MatchFlowScript.end_turn(state2, "enemy")
	assert_eq(state2.active_side, "player", "back to player")
	assert_false(mon.has_acted_this_turn, "turn reset has_acted")
	assert_false(mon.moved_this_turn, "turn reset moved")
	assert_eq(mon.attacks_made_this_turn, 0, "turn reset attacks_made")
	assert_false(mon.action_skill_used_this_turn, "turn reset action skill flag")
	assert_true(ActionRulesScript.can_move(mon), "move reset")
	assert_true(ActionRulesScript.can_attack(mon), "attack reset")
	assert_true(ActionRulesScript.can_use_action_skill(mon), "skill reset")
	assert_true(ActionRulesScript.has_action_quota(mon, "action_skill"),
		"action_quotas persist across turns")
	db.free()


# ---------------------------------------------------------------------------
# 5. 风怒：普攻额度仍按风怒上限
# ---------------------------------------------------------------------------

func test_santou_with_windfury_two_attacks_plus_move_and_skill() -> void:
	var db = _db()
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 5), db.abilities, [SANTS_ID, YINSHEN_ID])
	assert_true(bool(KeywordRulesScript.add_keyword(monkey, KeywordRulesScript.WINDFURY).get("added", false)),
		"gain windfury")
	var enemy = _blade(state, Vector2i(3, 4), "enemy", "e_tank")
	enemy.hp = 30
	enemy.max_hp = 30
	assert_eq(ActionRulesScript.max_attacks(monkey), 2, "windfury cap 2")
	assert_eq(ActionRulesScript.attacks_left(monkey), 2, "two attacks left")
	var first: Dictionary = _attack(state, monkey.battle_unit_id, enemy.battle_unit_id)
	assert_true(bool(first.get("ok", false)), "first attack ok")
	assert_eq(monkey.attacks_made_this_turn, 1, "made 1")
	assert_eq(int(enemy.hp), 26, "first damage 4")
	assert_true(ActionRulesScript.can_attack(monkey), "second attack still available")
	assert_eq(ActionRulesScript.attacks_left(monkey), 1, "one attack left")
	var second: Dictionary = _attack(state, monkey.battle_unit_id, enemy.battle_unit_id)
	assert_true(bool(second.get("ok", false)), "second attack ok")
	assert_eq(monkey.attacks_made_this_turn, 2, "made 2")
	assert_eq(int(enemy.hp), 22, "second damage 4 (no stacking)")
	assert_false(ActionRulesScript.can_attack(monkey), "attack quota exhausted after 2")
	assert_eq(ActionRulesScript.attacks_left(monkey), 0, "zero attacks left")
	var third: Dictionary = _attack(state, monkey.battle_unit_id, enemy.battle_unit_id)
	assert_false(bool(third.get("ok", false)), "third attack rejected")
	assert_eq(str(third.get("error_code", "")), AttackRulesScript.ERR_CANNOT_ACT,
		"third attack cannot act")
	# 风怒只影响普攻次数；三头六臂仍允许移动与 1 个耗行动技能。
	assert_true(_move(state, monkey, Vector2i(3, 3)), "move after two attacks ok")
	var cast: Dictionary = StealthRulesScript.apply(
		state, monkey.battle_unit_id, db.get_ability(YINSHEN_ID)
	)
	assert_true(bool(cast.get("ok", false)), "skill after two attacks + move ok")
	assert_false(ActionRulesScript.can_act(monkey), "all used")
	# 无风怒仍只 1 次普攻。
	var state2 = _state()
	var plain = _monkey(state2, Vector2i(3, 5), db.abilities, [SANTS_ID])
	var foe = _blade(state2, Vector2i(3, 4))
	assert_eq(ActionRulesScript.max_attacks(plain), 1, "no windfury cap 1")
	assert_true(bool(_attack(state2, plain.battle_unit_id, foe.battle_unit_id).get("ok", false)),
		"plain attack")
	assert_false(ActionRulesScript.can_attack(plain), "no second attack without windfury")
	# 非三头六臂单位的普通 windfury 第二击：ActionWindow.can_category("attack") 与
	# AttackRules._can_act_now 一致（第一击后由 can_attack_extra 覆盖）。
	var state3 = _state()
	var plain_wf = _monkey(state3, Vector2i(3, 5), db.abilities, [])
	assert_true(bool(KeywordRulesScript.add_keyword(plain_wf, KeywordRulesScript.WINDFURY).get("added", false)),
		"plain monkey gains windfury")
	var wind_fury_foe = _blade(state3, Vector2i(3, 4))
	assert_true(bool(_attack(
		state3, plain_wf.battle_unit_id, wind_fury_foe.battle_unit_id
	).get("ok", false)), "plain windfury first attack ok")
	assert_false(ActionRulesScript.can_attack(plain_wf),
		"default can_attack false after first attack")
	assert_true(ActionRulesScript.can_attack_extra(plain_wf), "windfury second attack via extra")
	assert_true(
		ActionWindowScript.can_category(plain_wf, "player", ActionRulesScript.ACTION_ATTACK),
		"can_category attack matches AttackRules extra attack"
	)
	db.free()


# ---------------------------------------------------------------------------
# 6. 免费技能（筋斗云 / 火眼金睛）不占额度
# ---------------------------------------------------------------------------

func test_cloud_does_not_consume_quota_or_count_as_normal_move() -> void:
	var db = _db()
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 0), db.abilities, [SANTS_ID, YINSHEN_ID])
	var cloud: Dictionary = db.get_ability(CLOUD_ID)
	var result: Dictionary = CloudRulesScript.apply(
		state, monkey.battle_unit_id, Vector2i(4, 7), cloud,
		BattleRNGScript.new(1), _treasures(db), db.abilities
	)
	assert_true(bool(result.get("ok", false)), "cloud ok")
	assert_eq(monkey.pos, Vector2i(4, 7), "cloud moved to friendly cell")
	assert_true(monkey.cloud_used_this_turn, "cloud_used flag")
	assert_false(monkey.has_acted_this_turn, "cloud does not set has_acted")
	assert_false(monkey.moved_this_turn, "cloud does not set moved")
	assert_false(monkey.action_skill_used_this_turn, "cloud does not use skill quota")
	assert_true(ActionRulesScript.can_move(monkey), "normal move still available after cloud")
	assert_true(ActionRulesScript.can_attack(monkey), "attack still available after cloud")
	assert_true(ActionRulesScript.can_use_action_skill(monkey), "skill still available after cloud")
	# 云落地后仍可普通移动 -> 普攻 -> 耗行动技能。
	var foe = _blade(state, Vector2i(4, 5), "enemy", "e_foe")
	assert_true(_move(state, monkey, Vector2i(4, 6)), "normal move after cloud ok")
	assert_true(monkey.moved_this_turn, "normal move sets moved")
	assert_true(monkey.has_acted_this_turn, "normal move sets has_acted")
	assert_true(bool(_attack(state, monkey.battle_unit_id, foe.battle_unit_id).get("ok", false)),
		"attack after cloud + move ok")
	assert_true(bool(StealthRulesScript.apply(
		state, monkey.battle_unit_id, db.get_ability(YINSHEN_ID)
	).get("ok", false)), "action skill after cloud + move + attack ok")
	assert_false(ActionRulesScript.can_act(monkey), "cloud started a full three-category turn")

	# 先把行动额度用完后，筋斗云仍可用（不占额度、不受 has_acted 限制）。
	var state2 = _state()
	var m2 = _monkey(state2, Vector2i(3, 0), db.abilities, [SANTS_ID, YINSHEN_ID])
	var foe2 = _blade(state2, Vector2i(3, 1), "enemy", "e_foe2")
	assert_true(bool(_attack(state2, m2.battle_unit_id, foe2.battle_unit_id).get("ok", false)),
		"m2 attack")
	assert_true(bool(StealthRulesScript.apply(
		state2, m2.battle_unit_id, db.get_ability(YINSHEN_ID)
	).get("ok", false)), "m2 stealth")
	assert_true(m2.is_stealthed(), "m2 stealthed before cloud")
	assert_false(ActionRulesScript.can_use_action_skill(m2), "skill quota used")
	assert_false(ActionRulesScript.can_attack(m2), "attack quota used")
	assert_true(ActionRulesScript.can_move(m2), "move quota still unused")
	var cloud2: Dictionary = CloudRulesScript.apply(
		state2, m2.battle_unit_id, Vector2i(5, 7), cloud,
		BattleRNGScript.new(2), _treasures(db), db.abilities
	)
	assert_true(bool(cloud2.get("ok", false)), "cloud still usable after all other actions")
	assert_false(m2.is_stealthed(), "cloud breaks stealth")
	assert_false(m2.moved_this_turn, "cloud does not consume move quota")
	assert_true(ActionRulesScript.can_move(m2), "move quota untouched after cloud")
	assert_false(ActionRulesScript.can_attack(m2), "attack quota still spent")
	assert_false(ActionRulesScript.can_use_action_skill(m2), "skill quota still spent")

	# 召唤失调时免费技能仍可用；三头六臂不无视召唤失调。
	var state3 = _state()
	var sick = _monkey(state3, Vector2i(3, 0), db.abilities, [SANTS_ID, YINSHEN_ID])
	sick.entered_board_this_turn = true
	assert_false(ActionRulesScript.can_move(sick), "sick cannot move even with santou")
	assert_false(ActionRulesScript.can_attack(sick), "sick cannot attack even with santou")
	assert_false(ActionRulesScript.can_use_action_skill(sick), "sick cannot skill even with santou")
	assert_false(_move(state3, sick, Vector2i(3, 1)), "sick move rejected")
	var cloud3: Dictionary = CloudRulesScript.apply(
		state3, sick.battle_unit_id, Vector2i(6, 7), cloud,
		BattleRNGScript.new(3), _treasures(db), db.abilities
	)
	assert_true(bool(cloud3.get("ok", false)), "sick monkey can still use free cloud")
	assert_true(sick.entered_board_this_turn, "cloud does not clear summoning sickness")
	assert_false(ActionRulesScript.can_move(sick), "still sick after cloud")
	db.free()


func test_huoyan_free_keeps_rules_and_bonus() -> void:
	var db = _db()
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 5), db.abilities, [SANTS_ID, HUOYAN_ID, YINSHEN_ID])
	var enemy = _blade(state, Vector2i(3, 4))
	enemy.begin_stealth(2)
	var huoyan: Dictionary = db.get_ability(HUOYAN_ID)
	var cast: Dictionary = HuoyanRulesScript.apply(
		state, monkey.battle_unit_id, enemy.battle_unit_id, huoyan
	)
	assert_true(bool(cast.get("ok", false)), "huoyan ok")
	assert_true(bool(cast.get("revealed", false)), "stealthed target revealed")
	assert_false(enemy.is_stealthed(), "enemy revealed")
	assert_true(monkey.huoyan_used_this_turn, "huoyan_used flag")
	assert_false(monkey.has_acted_this_turn, "huoyan does not set has_acted")
	assert_false(monkey.action_skill_used_this_turn, "huoyan does not use action skill quota")
	assert_eq(int(state.get_player("player").gold), 99, "huoyan costs 1 gold")
	assert_true(ActionRulesScript.can_move(monkey), "move still available")
	assert_true(ActionRulesScript.can_attack(monkey), "attack still available")
	assert_true(ActionRulesScript.can_use_action_skill(monkey), "skill still available")
	assert_true(monkey.has_mark(), "mark applied")
	# 下一次普攻 +2 伤害，并在命中后消耗标记。
	var hit: Dictionary = _attack(state, monkey.battle_unit_id, enemy.battle_unit_id)
	assert_true(bool(hit.get("ok", false)), "attack ok")
	assert_eq(int(hit.get("huoyan_bonus", 0)), 2, "huoyan bonus +2")
	assert_eq(int(hit.get("damage", 0)), 6, "ATK 4 + 2 = 6")
	assert_eq(enemy.hp, 14, "hp reduced by 6")
	assert_false(monkey.has_mark(), "mark consumed by attack")

	# 三类额度都用完后，火眼金睛仍可施放（不占额度）。
	var state2 = _state()
	var m2 = _monkey(state2, Vector2i(3, 5), db.abilities, [SANTS_ID, HUOYAN_ID, YINSHEN_ID])
	var e2 = _blade(state2, Vector2i(3, 4), "enemy", "e2")
	assert_true(bool(_attack(state2, m2.battle_unit_id, e2.battle_unit_id).get("ok", false)), "attack")
	assert_true(bool(StealthRulesScript.apply(
		state2, m2.battle_unit_id, db.get_ability(YINSHEN_ID)
	).get("ok", false)), "stealth")
	assert_true(_move(state2, m2, Vector2i(3, 3)), "move")
	assert_false(ActionRulesScript.can_act(m2), "all quotas used")
	var late: Dictionary = HuoyanRulesScript.apply(
		state2, m2.battle_unit_id, e2.battle_unit_id, db.get_ability(HUOYAN_ID)
	)
	assert_true(bool(late.get("ok", false)), "free huoyan usable after all quotas spent")

	# 召唤失调也能放（不占行动）。
	var state3 = _state()
	var sick = _monkey(state3, Vector2i(3, 5), db.abilities, [SANTS_ID, HUOYAN_ID])
	var e3 = _blade(state3, Vector2i(3, 4), "enemy", "e3")
	sick.entered_board_this_turn = true
	var sick_cast: Dictionary = HuoyanRulesScript.apply(
		state3, sick.battle_unit_id, e3.battle_unit_id, db.get_ability(HUOYAN_ID)
	)
	assert_true(bool(sick_cast.get("ok", false)), "sick monkey can cast free huoyan")
	db.free()


# ---------------------------------------------------------------------------
# 7. 七十二变：按当前形态是否拥有三头六臂判定
# ---------------------------------------------------------------------------

func test_qishier_into_non_santou_form_loses_remaining_categories_until_revert() -> void:
	var db = _db()
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 5), db.abilities, [SANTS_ID, QISHIER_ID])
	var target = _blade(state, Vector2i(4, 5), "enemy", "e_target")
	var foe = _blade(state, Vector2i(3, 4), "enemy", "e_foe")
	var qishier: Dictionary = db.get_ability(QISHIER_ID)
	var cast: Dictionary = QishierRulesScript.apply(
		state, monkey.battle_unit_id, target.battle_unit_id, qishier
	)
	assert_true(bool(cast.get("ok", false)), "transform ok")
	assert_true(monkey.is_transformed(), "transformed")
	assert_eq(str(monkey.def_id), "ink_blade", "copied non-santou form")
	assert_true(monkey.has_acted_this_turn, "qishier consumes action")
	assert_true(monkey.action_skill_used_this_turn, "qishier uses action skill quota")
	assert_true(ActionRulesScript.uses_separate_quotas(monkey) == false,
		"copied form has no santou quotas")
	assert_false(ActionRulesScript.can_move(monkey), "transformed without santou cannot move")
	assert_false(ActionRulesScript.can_attack(monkey), "transformed without santou cannot attack")
	assert_false(ActionRulesScript.can_use_action_skill(monkey), "cannot use another action skill")
	assert_eq(str(_attack(state, monkey.battle_unit_id, foe.battle_unit_id)
		.get("error_code", "")), AttackRulesScript.ERR_CANNOT_ACT,
		"attack rejected while transformed without santou")
	assert_false(_move(state, monkey, Vector2i(3, 3)), "move rejected while transformed")

	# 变回原身：恢复三头六臂与剩余额度；本回合已用（技能）不重置。
	for i in 3:
		DurationRulesScript.tick_turn_end(state, "enemy")
	assert_false(monkey.is_transformed(), "transform expired")
	assert_eq(str(monkey.def_id), "monkey_king", "reverted to monkey")
	assert_true(monkey.has_enhancement(SANTS_ID), "santou restored")
	assert_true(ActionRulesScript.uses_separate_quotas(monkey), "santou quotas restored")
	assert_true(monkey.action_skill_used_this_turn, "used skill quota kept")
	assert_true(monkey.has_acted_this_turn, "has_acted kept")
	assert_false(ActionRulesScript.can_use_action_skill(monkey), "skill still spent")
	assert_true(ActionRulesScript.can_move(monkey), "unused move restored")
	assert_true(ActionRulesScript.can_attack(monkey), "unused attack restored")
	assert_true(_move(state, monkey, Vector2i(3, 3)), "move after revert ok")
	var hit: Dictionary = _attack(state, monkey.battle_unit_id, foe.battle_unit_id)
	assert_true(bool(hit.get("ok", false)), "attack after revert ok")
	assert_false(ActionRulesScript.can_act(monkey), "all categories used")
	db.free()


func test_qishier_into_santou_form_keeps_remaining_quotas_and_used_state() -> void:
	var db = _db()
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 5), db.abilities, [SANTS_ID, QISHIER_ID])
	var target = _monkey(state, Vector2i(4, 5), db.abilities, [SANTS_ID], "enemy", "e_monkey")
	var foe = _blade(state, Vector2i(3, 4), "enemy", "e_foe")
	assert_true(_move(state, monkey, Vector2i(3, 3)), "move before transform (quota used)")
	var cast: Dictionary = QishierRulesScript.apply(
		state, monkey.battle_unit_id, target.battle_unit_id, db.get_ability(QISHIER_ID)
	)
	assert_true(bool(cast.get("ok", false)), "transform into santou target ok")
	assert_true(monkey.is_transformed(), "transformed")
	assert_true(ActionRulesScript.uses_separate_quotas(monkey), "copied santou quotas")
	assert_true(monkey.moved_this_turn, "used move state follows unit")
	assert_true(monkey.action_skill_used_this_turn, "used skill state follows unit")
	assert_eq(monkey.attacks_made_this_turn, 0, "attack not used yet")
	assert_false(ActionRulesScript.can_move(monkey), "already moved, cannot move again")
	assert_false(ActionRulesScript.can_use_action_skill(monkey), "qishier used skill quota")
	assert_true(ActionRulesScript.can_attack(monkey), "unused attack quota kept")
	var hit: Dictionary = _attack(state, monkey.battle_unit_id, foe.battle_unit_id)
	assert_true(bool(hit.get("ok", false)), "copy can use copied santou attack quota")
	assert_false(ActionRulesScript.can_act(monkey), "all used")
	db.free()


func test_non_santou_monkey_copies_santou_and_gains_quotas() -> void:
	var db = _db()
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 5), db.abilities, [QISHIER_ID])
	var target = _monkey(state, Vector2i(4, 5), db.abilities, [SANTS_ID], "enemy", "e_monkey")
	var foe = _blade(state, Vector2i(3, 4), "enemy", "e_foe")
	assert_false(ActionRulesScript.uses_separate_quotas(monkey), "original has no santou")
	var cast: Dictionary = QishierRulesScript.apply(
		state, monkey.battle_unit_id, target.battle_unit_id, db.get_ability(QISHIER_ID)
	)
	assert_true(bool(cast.get("ok", false)), "transform ok")
	assert_true(ActionRulesScript.uses_separate_quotas(monkey),
		"copy gains copied santou quotas")
	assert_true(monkey.action_skill_used_this_turn, "qishier is the 1 action skill used")
	assert_true(monkey.has_acted_this_turn, "has_acted true")
	assert_false(ActionRulesScript.can_use_action_skill(monkey),
		"cannot use another action skill after qishier")
	assert_true(ActionRulesScript.can_move(monkey), "copy can still move")
	assert_true(ActionRulesScript.can_attack(monkey), "copy can still attack")
	assert_true(_move(state, monkey, Vector2i(3, 3)), "copy moves using copied santou")
	assert_false(ActionRulesScript.can_move(monkey), "copy move quota spent")
	var hit: Dictionary = _attack(state, monkey.battle_unit_id, foe.battle_unit_id)
	assert_true(bool(hit.get("ok", false)), "copy attacks using copied santou")
	assert_false(ActionRulesScript.can_act(monkey), "all used")
	db.free()


# ---------------------------------------------------------------------------
# 8. 与隐身法 / 画地为牢 / 罩 / 嘲讽 / 召唤失调 / 先攻 的交互
# ---------------------------------------------------------------------------

func test_stealth_move_does_not_break_attack_breaks() -> void:
	var db = _db()
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 5), db.abilities, [SANTS_ID, YINSHEN_ID])
	var enemy = _blade(state, Vector2i(3, 4))
	assert_true(bool(StealthRulesScript.apply(
		state, monkey.battle_unit_id, db.get_ability(YINSHEN_ID)
	).get("ok", false)), "stealth applied")
	assert_true(monkey.is_stealthed(), "stealthed")
	assert_true(_move(state, monkey, Vector2i(3, 3)), "move while stealthed ok")
	assert_true(monkey.is_stealthed(), "normal move does not break stealth")
	var hit: Dictionary = _attack(state, monkey.battle_unit_id, enemy.battle_unit_id)
	assert_true(bool(hit.get("ok", false)), "attack after stealth+move ok")
	assert_false(monkey.is_stealthed(), "attack breaks stealth")
	assert_false(ActionRulesScript.can_act(monkey), "all used")
	db.free()


func test_shield_self_restriction_and_shielded_unit_quota() -> void:
	var db = _db()
	var state = _state()
	var caster = _monkey(state, Vector2i(3, 5), db.abilities, [SANTS_ID, HUADI_ID], "player", "p_caster")
	var ally = _monkey(state, Vector2i(4, 5), db.abilities, [SANTS_ID], "player", "p_ally")
	var huadi: Dictionary = db.get_ability(HUADI_ID)
	# 画地为牢自身限制不变：不能选自己；失败不花额度/金币。
	var self_cast: Dictionary = ProtectionShieldRulesScript.apply(
		state, caster.battle_unit_id, caster.battle_unit_id, huadi
	)
	assert_false(bool(self_cast.get("ok", false)), "cannot shield self")
	assert_false(caster.action_skill_used_this_turn, "failed cast keeps skill quota")
	var ok: Dictionary = ProtectionShieldRulesScript.apply(
		state, caster.battle_unit_id, ally.battle_unit_id, huadi
	)
	assert_true(bool(ok.get("ok", false)), "shield ally ok")
	assert_eq(int(state.get_player("player").gold), 95, "shield costs 5")
	assert_false(ActionRulesScript.can_use_action_skill(caster), "caster skill quota spent")
	assert_true(ActionRulesScript.can_move(caster), "caster can still move")
	assert_true(ActionRulesScript.can_attack(caster), "caster can still attack")
	# 罩内单位可正常行动（自身三头六臂额度照常判定）；离开格后罩结束。
	assert_true(ActionRulesScript.can_move(ally), "shielded unit can move")
	assert_true(ActionRulesScript.can_attack(ally), "shielded unit can attack")
	assert_true(ActionRulesScript.can_use_action_skill(ally), "shielded unit can skill")
	assert_true(_move(state, ally, Vector2i(4, 4)), "shielded ally moves")
	assert_false(ProtectionShieldRulesScript.is_shielded(ally), "shield ended on leave")
	db.free()


func test_taunt_blocks_failed_attack_without_spending_quota() -> void:
	var db = _db()
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 5), db.abilities, [SANTS_ID])
	var taunt_foe = _blade(state, Vector2i(3, 4), "enemy", "e_taunt")
	var other_foe = _blade(state, Vector2i(4, 5), "enemy", "e_other")
	KeywordRulesScript.add_keyword(taunt_foe, KeywordRulesScript.TAUNT)
	var rejected: Dictionary = _attack(state, monkey.battle_unit_id, other_foe.battle_unit_id)
	assert_false(bool(rejected.get("ok", false)), "taunt forces target")
	assert_eq(str(rejected.get("error_code", "")), AttackRulesScript.ERR_TAUNT, "taunt error")
	assert_eq(monkey.attacks_made_this_turn, 0, "failed attack spends no attack quota")
	assert_false(monkey.has_acted_this_turn, "failed attack spends no action")
	assert_true(ActionRulesScript.can_attack(monkey), "attack quota still intact")
	assert_true(bool(_attack(state, monkey.battle_unit_id, taunt_foe.battle_unit_id)
		.get("ok", false)), "attacking taunt unit ok")
	assert_eq(monkey.attacks_made_this_turn, 1, "attack quota used")
	db.free()


func test_summoning_sickness_first_strike_and_no_extra_limits() -> void:
	var db = _db()
	# 召唤失调：三头六臂不无视；先攻例外照旧。
	var state = _state()
	var monkey = _monkey(state, Vector2i(3, 5), db.abilities, [SANTS_ID])
	monkey.entered_board_this_turn = true
	assert_true(ActionRulesScript.is_summoning_sick(monkey), "sick")
	assert_false(ActionRulesScript.can_act(monkey), "santou does not bypass sickness")
	assert_false(ActionRulesScript.can_move(monkey), "sick no move")
	assert_false(ActionRulesScript.can_attack(monkey), "sick no attack")
	assert_false(ActionRulesScript.can_use_action_skill(monkey), "sick no skill")
	var first_strike_monkey = _monkey(
		state, Vector2i(5, 5), db.abilities, [SANTS_ID], "player", "p_fs", 1,
		["first_strike"]
	)
	KeywordRulesScript.mark_summoned(first_strike_monkey)
	assert_false(first_strike_monkey.entered_board_this_turn, "first strike ignores sickness")
	assert_true(ActionRulesScript.can_move(first_strike_monkey), "first strike can act")
	var no_first = _monkey(
		state, Vector2i(6, 5), db.abilities, [SANTS_ID], "player", "p_nofs", 1, []
	)
	KeywordRulesScript.mark_summoned(no_first)
	assert_true(no_first.entered_board_this_turn, "non-first-strike is sick")
	assert_false(ActionRulesScript.can_act(no_first), "sick blocks quotas")

	# 不属于当前回合方 / 死亡：不可行动。
	var enemy_side = _monkey(state, Vector2i(3, 2), db.abilities, [SANTS_ID], "enemy", "e_m")
	assert_false(ActionWindowScript.is_actionable(monkey, "enemy"), "side mismatch not actionable")
	assert_true(ActionWindowScript.is_actionable(enemy_side, "enemy"), "own side actionable")
	var dead = _monkey(state, Vector2i(7, 5), db.abilities, [SANTS_ID], "player", "p_dead")
	dead.take_damage(999)
	assert_false(ActionRulesScript.can_act(dead), "dead unit cannot act")
	assert_false(ActionRulesScript.can_move(dead), "dead cannot move")
	db.free()


# ---------------------------------------------------------------------------
# 9. 通用强化规则：三合去重 / 亡语保留 / 拾取继承 / 出售
# ---------------------------------------------------------------------------

func test_merge_dedup_deploy_rebuilds_santou_quotas() -> void:
	var db = _db()
	var state = _state()
	var pieces := {"monkey_king": _monkey_def()}
	var m1 = _monkey(state, Vector2i(1, 5), db.abilities, [SANTS_ID, YINSHEN_ID], "player", "p_m1")
	var m2 = _monkey(state, Vector2i(3, 5), db.abilities, [SANTS_ID], "player", "p_m2")
	var m3 = _monkey(state, Vector2i(5, 5), db.abilities, [SANTS_ID, HUADI_ID], "player", "p_m3")
	assert_true(m1 != null and m2 != null and m3 != null, "three monkeys placed")
	var result: Dictionary = MergeRulesScript.try_merge(state, "player", "monkey_king", 1, pieces)
	assert_true(bool(result.get("ok", false)), "merge ok")
	var merges: Array = result.get("merges", [])
	assert_eq(merges.size(), 1, "one merge")
	var placement: Dictionary = merges[0]
	var enhancements: Array = placement.get("enhancements", [])
	assert_eq(enhancements.count(SANTS_ID), 1, "santou deduped to one")
	assert_true(enhancements.has(YINSHEN_ID), "yinshen kept")
	assert_true(enhancements.has(HUADI_ID), "huadi kept")
	assert_eq(str(placement.get("kind", "")), "bench", "merged to bench")
	# 从备战席部署：重新按强化应用行动额度（部署路径 apply_traits）。
	var bench_index := int(placement.get("index", -1))
	var deploy: Dictionary = DeploymentRulesScript.deploy_from_bench(
		state, "player", bench_index, Vector2i(1, 6), pieces, {}, db.abilities
	)
	assert_true(bool(deploy.get("ok", false)), "deploy merged monkey")
	var deployed = state.find_unit(str(deploy.get("unit_id", "")))
	assert_true(deployed != null, "deployed unit exists")
	assert_true(deployed.has_enhancement(SANTS_ID), "santou on deployed unit")
	assert_true(ActionRulesScript.uses_separate_quotas(deployed), "quotas rebuilt on deploy")
	assert_false(deployed.has_trait(EnhancementRulesScript.TRUESIGHT),
		"no truesight from non-huoyan enhancements")
	assert_true(ActionRulesScript.can_move(deployed), "first strike => not sick, can act")
	db.free()


func test_deathrattle_retains_santou_and_pickup_inherits_it() -> void:
	var db = _db()
	var treasures := _treasures(db)
	var state = _state()
	var holder = _monkey(state, Vector2i(3, 3), db.abilities, [SANTS_ID, YINSHEN_ID, HUOYAN_ID])
	holder.equip_treasure(TREASURE_ID)
	var drop: Dictionary = TreasureRulesScript.deathrattle_drop(
		holder, db.abilities, treasures, BattleRNGScript.new(7)
	)
	var kept: Array = drop.get("enhancements", [])
	assert_eq(kept.size(), 3, "keeps up to 3 enhancements")
	assert_true(kept.has(SANTS_ID), "santou retained")
	assert_true(kept.has(YINSHEN_ID), "yinshen retained")
	assert_true(kept.has(HUOYAN_ID), "huoyan retained")

	# 1★ 猴哥拾取地面宝器继承三头六臂后立刻可用（移动 + 技能额度）。
	state.board.remove_at(holder.pos)
	state.get_player("player").remove_unit(holder.battle_unit_id)
	assert_true(state.board.place_ground_treasure(
		TREASURE_ID, Vector2i(3, 3), [SANTS_ID, YINSHEN_ID]
	), "ground treasure placed")
	var picker = _monkey(state, Vector2i(3, 4), db.abilities, [], "player", "p_picker")
	assert_false(ActionRulesScript.uses_separate_quotas(picker), "picker has no santou yet")
	assert_true(MovementRulesScript.move_unit(
		state.board, picker, Vector2i(3, 3), db.abilities, state
	), "picker moves onto ground treasure")
	picker.mark_moved()  # 导演在移动成功后调用
	assert_true(picker.has_treasure(), "treasure equipped")
	assert_true(picker.has_enhancement(SANTS_ID), "santou inherited from ground treasure")
	assert_true(ActionRulesScript.uses_separate_quotas(picker), "inherited santou active")
	assert_false(ActionRulesScript.can_move(picker), "move quota spent by pickup move")
	assert_true(ActionRulesScript.can_attack(picker), "attack quota remains")
	assert_true(ActionRulesScript.can_use_action_skill(picker), "skill quota remains")
	var cast: Dictionary = StealthRulesScript.apply(
		state, picker.battle_unit_id, db.get_ability(YINSHEN_ID)
	)
	assert_true(bool(cast.get("ok", false)), "inherited santou lets picker cast skill")
	assert_false(ActionRulesScript.can_use_action_skill(picker), "skill quota spent")
	db.free()


func test_sell_santou_monkey_removes_unit_and_enhancements() -> void:
	var db = _db()
	var state = _state()
	var pieces := {"monkey_king": _monkey_def()}
	var monkey = _monkey(state, Vector2i(3, 5), db.abilities, [SANTS_ID])
	var result: Dictionary = SellRulesScript.sell_unit(
		state, "player", monkey.battle_unit_id, pieces, 1
	)
	assert_true(bool(result.get("ok", false)), "sell ok")
	assert_eq(state.get_player("player").get_unit(monkey.battle_unit_id), null,
		"unit removed")
	assert_eq(state.board.unit_at(Vector2i(3, 5)), "", "cell cleared")
	assert_eq(int(state.get_player("player").gold), 101, "sell gold 1")
	db.free()
