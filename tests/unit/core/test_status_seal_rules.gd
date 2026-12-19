extends "res://tests/test_case.gd"

## 状态印章容器（2026-12-19）：定身术「定」+ 金刚不坏「金」。
## - register 单调递增；ordered_keys 按序号升序、同序号按 ding < jin。
## - unregister 后重获排最右；序号不回退。
## - 顺序表跟真实 unit_id，七十二变形态快照不重置；复制来的按进入形态时追加。

const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const StatusSealRulesScript = preload("res://core/rules/status_seal_rules.gd")

const DING := "ding"
const JIN := "jin"


func _unit(id := "u"):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(id, "monkey_king", {
		"rarity": 1,
		"stats": {"hp": 10, "atk": 3, "mov": 2, "rng": 1},
	}, "player", Vector2i(2, 6), 3)
	return unit


func test_register_order_and_tie_break() -> void:
	var unit = _unit()
	assert_true(StatusSealRulesScript.register(unit, DING), "ding registered first")
	assert_true(StatusSealRulesScript.register(unit, JIN), "jin registered second")
	assert_eq(StatusSealRulesScript.ordered_keys(unit), [DING, JIN], "ding left, jin right")
	assert_eq(int(unit.status_seal_order[DING]), 1, "ding seq 1")
	assert_eq(int(unit.status_seal_order[JIN]), 2, "jin seq 2")
	assert_eq(int(unit.status_seal_seq), 2, "allocator advanced")

	# 同序号：字典序 ding < jin。
	var tied = _unit("tied")
	tied.status_seal_order = {JIN: 5, DING: 5}
	tied.status_seal_seq = 5
	assert_eq(StatusSealRulesScript.ordered_keys(tied), [DING, JIN], "tie-break by key")


func test_register_is_idempotent_and_unknown_key_rejected() -> void:
	var unit = _unit()
	assert_true(StatusSealRulesScript.register(unit, JIN), "first registration")
	assert_false(StatusSealRulesScript.register(unit, JIN), "duplicate ignored")
	assert_false(StatusSealRulesScript.register(unit, ""), "empty key rejected")
	assert_false(StatusSealRulesScript.register(null, JIN), "null unit rejected")
	assert_eq(int(unit.status_seal_seq), 1, "no duplicate seq")
	assert_eq(StatusSealRulesScript.ordered_keys(unit), [JIN], "one key")


func test_unregister_then_reregister_goes_right() -> void:
	var unit = _unit()
	StatusSealRulesScript.register(unit, DING)
	StatusSealRulesScript.register(unit, JIN)
	assert_true(StatusSealRulesScript.unregister(unit, DING), "ding removed")
	assert_eq(StatusSealRulesScript.ordered_keys(unit), [JIN], "only jin remains")
	assert_false(StatusSealRulesScript.unregister(unit, DING), "second removal is no-op")
	assert_true(StatusSealRulesScript.register(unit, DING), "ding re-registered")
	assert_eq(StatusSealRulesScript.ordered_keys(unit), [JIN, DING], "re-gained goes right")
	assert_eq(int(unit.status_seal_order[DING]), 3, "seq monotonic, not reused")


func test_register_for_enhancement_is_data_driven() -> void:
	var unit = _unit()
	# 印章键来自 effect 数据，不来自技能 id（数据驱动）。
	var ability := {
		"id": "some_other_enhancement",
		"effects": [{
			"type": "incoming_damage_halve", "rounding": "ceil", "min": 1,
			"status_seal": JIN,
		}],
	}
	assert_true(StatusSealRulesScript.register_for_enhancement(unit, ability), "seal registered")
	assert_eq(StatusSealRulesScript.ordered_keys(unit), [JIN], "jin from effect data")
	assert_false(StatusSealRulesScript.register_for_enhancement(unit, ability), "idempotent")
	assert_false(
		StatusSealRulesScript.register_for_enhancement(unit, {"effects": []}),
		"no seal data"
	)


func test_transform_keeps_order_and_form_snapshot_does_not_reset() -> void:
	var unit = _unit("real_id")
	StatusSealRulesScript.register(unit, DING)
	StatusSealRulesScript.register(unit, JIN)
	assert_eq(StatusSealRulesScript.ordered_keys(unit), [DING, JIN], "before transform")

	# 形态快照带印章表（供复制到目标形态时追加）；真实 unit 序号不因变身重置。
	var snap := unit.snapshot_form()
	assert_eq(snap.get("status_seal_order", {}), {DING: 1, JIN: 2}, "form snapshot carries seals")
	var form := {
		"def_id": "ink_blade", "hp": 5, "max_hp": 5, "atk": 9, "mov": 1, "rng": 1,
		"rarity": 1, "star": 1, "enhancements": [], "traits": [], "keyword_stacks": {},
		"abilities": [], "action_quotas": {},
	}
	unit.apply_form_snapshot(form)
	assert_eq(unit.def_id, "ink_blade", "form applied")
	assert_eq(StatusSealRulesScript.ordered_keys(unit), [DING, JIN], "order survives transform")
	assert_eq(int(unit.status_seal_seq), 2, "allocator survives transform")
	# 当前形态没有的状态不显示是表现层职责；序号仍在容器里。
	unit.apply_form_snapshot(snap)
	assert_eq(unit.def_id, "monkey_king", "form restored")
	assert_eq(StatusSealRulesScript.ordered_keys(unit), [DING, JIN], "order after restore")


func test_transform_appends_copied_form_seals() -> void:
	# 真实 unit 只有「定」；复制到带「金」的目标形态时，金按进入形态时追加。
	var unit = _unit("real")
	StatusSealRulesScript.register(unit, DING)
	var target_form := {
		"def_id": "monkey_king", "hp": 9, "max_hp": 9, "atk": 4, "mov": 2, "rng": 1,
		"rarity": 1, "star": 1, "enhancements": ["monkey_enhance_jingang"],
		"traits": [], "keyword_stacks": {}, "abilities": [], "action_quotas": {},
		"status_seal_order": {JIN: 7},
	}
	unit.apply_form_snapshot(target_form)
	assert_eq(StatusSealRulesScript.ordered_keys(unit), [DING, JIN], "ding left, copied jin right")
	assert_eq(int(unit.status_seal_order[JIN]), 2, "copied seal uses real unit's allocator")
	assert_eq(int(unit.status_seal_seq), 2, "real unit allocator not reset by target seq 7")
	# 真实变回（restore_from_transform）：原身只有「定」，复制来的「金」在原身/
	# 当前形态都不活跃 → 清除；「定」在原身快照里，幂等保留。
	var effect := unit.add_timed_effect("transform", "player", 3, {
		"base_snapshot": {
			"def_id": "real", "enhancements": [], "max_hp": 10, "hp": 10,
			"status_seal_order": {DING: 1},
		},
	})
	unit.restore_from_transform(effect)
	assert_eq(StatusSealRulesScript.ordered_keys(unit), [DING], "copied jin dropped on restore")


func test_transform_back_drops_inactive_copied_seal_and_reacquire_goes_last() -> void:
	# G1 回归：复制带「定」的目标 → 变回清除 → 之后重获（先金后定）应「金左定右」。
	var unit = _unit("real")
	var target_form := {
		"def_id": "ink_blade", "hp": 9, "max_hp": 9, "atk": 3, "mov": 2, "rng": 1,
		"rarity": 1, "star": 1, "enhancements": [], "traits": [], "keyword_stacks": {},
		"abilities": [], "action_quotas": {}, "status_seal_order": {DING: 7},
	}
	var effect := unit.add_timed_effect("transform", "player", 3, {
		"base_snapshot": {
			"def_id": "monkey_king", "hp": 10, "max_hp": 10, "atk": 3, "mov": 2, "rng": 1,
			"rarity": 1, "star": 3, "enhancements": [], "action_quotas": {},
			"status_seal_order": {},
		},
	})
	unit.apply_form_snapshot(target_form)
	assert_eq(StatusSealRulesScript.ordered_keys(unit), [DING], "copied ding appended")
	unit.restore_from_transform(effect)
	assert_true(
		StatusSealRulesScript.ordered_keys(unit).is_empty(),
		"copied ding dropped: original has no seal and no active immobilize"
	)
	# 重新获得：先「金」后「定」；序号单调递增、不复用被清掉的 ding=1。
	StatusSealRulesScript.register(unit, JIN)
	StatusSealRulesScript.register(unit, DING)
	assert_eq(StatusSealRulesScript.ordered_keys(unit), [JIN, DING], "re-acquired goes last")
	assert_eq(int(unit.status_seal_order[DING]), 3, "seq monotonic after cleanup")
	StatusSealRulesScript.unregister(unit, DING)
	assert_true(StatusSealRulesScript.register(unit, DING), "ding can be registered again")
	assert_eq(int(unit.status_seal_order[DING]), 4, "still monotonic")


func test_adopt_from_appends_copied_seals() -> void:
	var original = _unit("original")
	StatusSealRulesScript.register(original, JIN)
	var copy = _unit("copy")
	assert_true(StatusSealRulesScript.adopt_from(copy, original), "adopted")
	assert_eq(StatusSealRulesScript.ordered_keys(copy), [JIN], "copy has jin")
	assert_eq(int(copy.status_seal_order[JIN]), 1, "copy seq starts at its own allocator")
	# 已有印章的单位：追加排在后面，不覆盖。
	var other = _unit("other")
	StatusSealRulesScript.register(other, DING)
	StatusSealRulesScript.adopt_from(other, original)
	assert_eq(StatusSealRulesScript.ordered_keys(other), [DING, JIN], "appended after existing")


func test_sync_seq_and_bad_container_recovery() -> void:
	var unit = _unit()
	unit.status_seal_order = {DING: 4, JIN: 9}
	unit.status_seal_seq = 0
	StatusSealRulesScript.sync_seq(unit)
	assert_eq(int(unit.status_seal_seq), 9, "allocator aligned to max")
	assert_true(StatusSealRulesScript.register(unit, DING) == false, "already present")
	StatusSealRulesScript.unregister(unit, DING)
	assert_true(StatusSealRulesScript.register(unit, DING), "re-register")
	assert_eq(int(unit.status_seal_order[DING]), 10, "next seq after sync")

	var bad = _unit("bad")
	bad.status_seal_order = "not-a-dict"
	assert_eq(StatusSealRulesScript.ordered_keys(bad), [], "bad container reads empty")
	assert_true(StatusSealRulesScript.register(bad, JIN), "registration repairs container")
	assert_eq(StatusSealRulesScript.ordered_keys(bad), [JIN], "repaired order")
