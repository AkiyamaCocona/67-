extends TestCase

## S26 回归（纯表现层泄漏修复，不改规则 / 命令 / 快照 / 协议）：
## 旧实现 main_skill_targeting.gd 持有 SkillTargetCommit，而 commit.setup(main, targeting)
## 又把 targeting 强引用存回 _targeting，形成 RefCounted 双向环；main 节点 free 后两枚
## RefCounted 仍存活，每进出一次主场景 +2 个 ObjectDB 泄漏、两份 GDScript 引用计数线性增长。
## 现错误文案全部抽到无状态叶子 skill_target_error_text.gd，commit 不再回指 targeting。
##
## 本测试用真实 MainSkillTargeting + 真实 SkillTargetCommit 验证一件事：
## 模拟 main 节点 free 并释放测试侧强引用后，targeting / commit 都被立即回收（无环）；
## 同时经 commit._show_cast_error 真实路由核对各错误分支 toast 文案与拆叶子前逐字一致，
## 连续定身特殊分支仍只触发 combat_visuals 拦截、不弹 toast。

const MainSkillTargetingScript := preload("res://scripts/main_skill_targeting.gd")
const ErrorText := preload("res://scripts/ui/skill_target_error_text.gd")
const HuoyanRules := preload("res://core/rules/huoyan_rules.gd")
const QishierRules := preload("res://core/rules/qishier_rules.gd")
const ShieldRules := preload("res://core/rules/protection_shield_rules.gd")
const ImmobilizeRules := preload("res://core/rules/immobilize_rules.gd")
const AbilityRules := preload("res://core/rules/ability_rules.gd")
const HealRules := preload("res://core/rules/heal_unit_rules.gd")
const HealHelper := preload("res://scripts/ui/heal_unit_skill_helper.gd")


class FakeMain extends Node:
	var toasts: Array[String] = []
	var blocked: Array[String] = []
	var _combat_visuals = null
	var _skill_targeting = null

	func _show_toast(text: String, _color := Color(0.96, 0.91, 0.78, 0.98)) -> void:
		toasts.append(text)


class FakeVisuals extends RefCounted:
	var blocked: Array[String] = []

	func on_immobilize_blocked(target_id: String) -> void:
		blocked.append(target_id)


func test_commit_has_no_targeting_ring_and_error_texts_unchanged() -> void:
	var main: FakeMain = FakeMain.new()
	var visuals := FakeVisuals.new()
	main._combat_visuals = visuals
	var targeting = MainSkillTargetingScript.new()
	main._skill_targeting = targeting
	targeting.setup(main)
	var commit = targeting.get("_commit")
	assert_true(commit != null, "setup 应创建 SkillTargetCommit")
	var targeting_ref: WeakRef = weakref(targeting)
	var commit_ref: WeakRef = weakref(commit)

	_exercise_commit_error_routing(main, visuals, commit)
	_assert_wrapper_parity(targeting)

	# 模拟真实场景切换：main 是 Node，free 释放其脚本成员（含 _skill_targeting）；
	# 测试侧局部强引用也全部丢弃。若仍有双向环，两个 WeakRef 都会存活。
	main.free()
	targeting = null
	commit = null
	assert_true(
		targeting_ref.get_ref() == null,
		"main free 且外部引用释放后 MainSkillTargeting 应被回收（不得残留引用环）"
	)
	assert_true(
		commit_ref.get_ref() == null,
		"main free 且外部引用释放后 SkillTargetCommit 应被回收（不得残留引用环）"
	)


func _exercise_commit_error_routing(
	main: FakeMain, visuals: FakeVisuals, commit
) -> void:
	_show(commit, { "error_code": HuoyanRules.ERR_NOT_ENOUGH_GOLD }, { "mark": true }, "u1")
	assert_eq(main.toasts[-1], "金 币 不 足", "火眼金币不足文案不变")

	_show(
		commit,
		{ "error_code": QishierRules.ERR_ALREADY_TRANSFORMED },
		{ "qishier": true },
		"u1"
	)
	assert_eq(main.toasts[-1], "变 身 中 · 不 能 再 次 释 放", "七十二变重复文案不变")

	_show(commit, { "error_code": ShieldRules.ERR_SHIELD_EXISTS }, { "shield": true }, "u1")
	assert_eq(main.toasts[-1], "护 罩 仍 在 场 上", "画地为牢重复文案不变")

	_show(
		commit,
		{ "error_code": ImmobilizeRules.ERR_ALREADY_USED },
		{ "immobilize": true },
		"u1"
	)
	assert_eq(main.toasts[-1], "本 回 合 已 施 放 过 定 身 术", "定身重复文案不变")

	var toast_count_before := main.toasts.size()
	_show(
		commit,
		{ "error_code": ImmobilizeRules.ERR_CONSECUTIVE_TARGET },
		{ "immobilize": true },
		"enemy_1"
	)
	assert_eq(main.toasts.size(), toast_count_before, "连续定身拦截不弹 toast")
	assert_eq(visuals.blocked, ["enemy_1"], "连续定身仍触发 combat_visuals 拦截")

	_show(commit, { "error_code": HealRules.ERR_CANNOT_ACT }, { "heal": true }, "u1")
	assert_eq(
		main.toasts[-1],
		HealHelper.error_text(HealRules.ERR_CANNOT_ACT),
		"续杯失败文案走 heal helper 不变"
	)
	assert_eq(main.toasts[-1], "不 可 用", "续杯不可用文案字面不变")

	_show(commit, { "error_code": "ERR_UNKNOWN_CODE" }, {}, "u1")
	assert_eq(main.toasts[-1], "无 法 释 放 技 能", "通用兜底文案不变")


func _show(commit, result: Dictionary, flags: Dictionary, target_id: String) -> void:
	commit._show_cast_error(result, target_id, flags)


func _assert_wrapper_parity(targeting) -> void:
	var common_codes := [
		"", "ERR_NOT_ENOUGH_GOLD", "ERR_CANNOT_ACT", "ERR_NO_TARGET",
		"ERR_INVALID_TARGET", "ERR_NOT_YOUR_TURN", "ERR_PHASE", "ERR_UNKNOWN",
	]
	for code in common_codes:
		assert_eq(
			targeting.huoyan_error_text(code), ErrorText.huoyan_error_text(code),
			"huoyan 包装与叶子一致: %s" % code
		)
		assert_eq(
			targeting.qishier_error_text(code), ErrorText.qishier_error_text(code),
			"qishier 包装与叶子一致: %s" % code
		)
		assert_eq(
			targeting.shield_error_text(code), ErrorText.shield_error_text(code),
			"shield 包装与叶子一致: %s" % code
		)
		assert_eq(
			targeting.immobilize_error_text(code), ErrorText.immobilize_error_text(code),
			"immobilize 包装与叶子一致: %s" % code
		)
		assert_eq(
			targeting.error_text(code), ErrorText.error_text(code),
			"通用错误包装与叶子一致: %s" % code
		)
		assert_eq(
			targeting.heal_error_text(code), ErrorText.heal_error_text(code),
			"heal 包装与叶子一致: %s" % code
		)
	# 各模块专属错误码也逐字一致。
	assert_eq(
		targeting.huoyan_error_text(HuoyanRules.ERR_ALREADY_USED),
		ErrorText.huoyan_error_text(HuoyanRules.ERR_ALREADY_USED)
	)
	assert_eq(
		targeting.qishier_error_text(QishierRules.ERR_ALREADY_TRANSFORMED),
		ErrorText.qishier_error_text(QishierRules.ERR_ALREADY_TRANSFORMED)
	)
	assert_eq(
		targeting.shield_error_text(ShieldRules.ERR_SHIELD_EXISTS),
		ErrorText.shield_error_text(ShieldRules.ERR_SHIELD_EXISTS)
	)
	assert_eq(
		targeting.immobilize_error_text(ImmobilizeRules.ERR_CONSECUTIVE_TARGET),
		ErrorText.immobilize_error_text(ImmobilizeRules.ERR_CONSECUTIVE_TARGET)
	)
	assert_eq(
		targeting.error_text(AbilityRules.ERR_INVALID_TARGET),
		ErrorText.error_text(AbilityRules.ERR_INVALID_TARGET)
	)
