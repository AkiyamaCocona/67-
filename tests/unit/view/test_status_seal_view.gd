extends TestCase

## 状态印章容器视图契约单测：与 core 的公开字段 / 叶子保持一致（纯表现层）。
## - has_jingang / is_jingang_ability 数据驱动；
## - status_order 读取公开 status_seal_order；ordered_keys_for_unit 与 core 同序；
## - 同获「定」左「金」右，结束移除、重获排最右，变身挂起仍按当前形态过滤。

const STATUS := preload("res://scripts/art/status_seal_view.gd")


class FakeUnit extends RefCounted:
	var status_seal_order: Dictionary = {}
	var status_seal_seq := 0
	var enhancements: Array = []

	func has_enhancement(id: String) -> bool:
		return enhancements.has(id)


func _halve_ability() -> Dictionary:
	return {
		"id": STATUS.JINGANG_ID,
		"effects": [{
			"type": "incoming_damage_halve", "rounding": "ceil",
			"min": 1, "status_seal": "jin",
		}],
	}


func test_has_jingang_and_data_driven_ability_detection() -> void:
	var unit := FakeUnit.new()
	assert_false(STATUS.has_jingang(unit), "no enhancement means no gold seal")
	assert_true(STATUS.is_jingang_ability(_halve_ability()), "halve effect is recognized")
	unit.enhancements.append(STATUS.JINGANG_ID)
	assert_true(STATUS.has_jingang(unit), "enhancement drives the gold seal")
	assert_true(
		STATUS.is_jingang_ability({}, STATUS.JINGANG_ID),
		"contract id is a safe fallback when data is unavailable"
	)
	assert_false(STATUS.is_jingang_ability({}), "unrelated ability is not jingang")


func test_status_order_reads_public_field() -> void:
	var unit := FakeUnit.new()
	assert_eq(STATUS.status_order(unit), {}, "missing order is empty")
	unit.status_seal_order = {"jin": 2, "ding": 1}
	assert_eq(STATUS.status_order(unit), {"jin": 2, "ding": 1}, "public order mirrored")
	assert_eq(STATUS.ordered_keys_for_unit(unit), ["ding", "jin"], "earlier seal first")


func test_order_matches_core_status_seal_rules() -> void:
	if not ResourceLoader.exists("res://core/rules/status_seal_rules.gd"):
		return
	var core = load("res://core/rules/status_seal_rules.gd")
	var unit := FakeUnit.new()
	var order_cases := [
		{"jin": 1, "ding": 2},
		{"jin": 3, "ding": 3},
		{"ding": 7},
		{"jin": 9},
	]
	for order in order_cases:
		unit.status_seal_order = order
		var expected: Array = []
		for key in core.ordered_keys(unit):
			expected.append(str(key))
		var actual: Array = STATUS.ordered_keys_for_unit(unit)
		# core 的 ordered_keys 不按 key 白名单过滤；视图只画 ding/jin。
		var filtered: Array = []
		for key in actual:
			if key == "ding" or key == "jin":
				filtered.append(key)
		assert_eq(filtered, expected, "view order matches core for %s" % str(order))


func test_current_form_filters_suspended_jin() -> void:
	# 变身挂起：顺序表仍保留 jin 序号，但当前形态没有金刚不坏就不画金印。
	var unit := FakeUnit.new()
	unit.status_seal_order = {"ding": 1, "jin": 2}
	assert_eq(
		STATUS.resolved_keys(true, false, STATUS.status_order(unit)), ["ding"],
		"suspended jin is not drawn while ding remains"
	)
	assert_eq(
		STATUS.resolved_keys(true, true, STATUS.status_order(unit)), ["ding", "jin"],
		"restored form draws both in acquisition order"
	)
