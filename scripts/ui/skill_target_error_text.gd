extends RefCounted

## 技能瞄准提交失败的错误文案纯函数叶子（从 main_skill_targeting.gd 等价拆出）：
## 无状态、不持有 main / targeting 任何引用，避免
## main_skill_targeting ↔ skill_target_commit 双向 RefCounted 引用环。
## 文案与原 main_skill_targeting.gd 实现逐字一致；错误码常量仍来自核心规则，
## 本叶子不做任何规则判定，只负责把错误码翻译成 toast 文案。

const HuoyanRulesScript := preload("res://core/rules/huoyan_rules.gd")
const QishierRulesScript := preload("res://core/rules/qishier_rules.gd")
const ProtectionShieldRulesScript := preload("res://core/rules/protection_shield_rules.gd")
const ImmobilizeRulesScript := preload("res://core/rules/immobilize_rules.gd")
const AbilityRulesScript := preload("res://core/rules/ability_rules.gd")
const HEAL_HELPER := preload("res://scripts/ui/heal_unit_skill_helper.gd")


static func shield_error_text(code: String) -> String:
	match code:
		ProtectionShieldRulesScript.ERR_SHIELD_EXISTS:
			return "护 罩 仍 在 场 上"
		ProtectionShieldRulesScript.ERR_ALREADY_USED:
			return "本 回 合 已 用 过 画 地 为 牢"
		ProtectionShieldRulesScript.ERR_NOT_ENOUGH_GOLD:
			return "金 币 不 足"
		ProtectionShieldRulesScript.ERR_CANNOT_ACT:
			return "该 棋 子 本 回 合 已 行 动"
		ProtectionShieldRulesScript.ERR_NO_TARGET, ProtectionShieldRulesScript.ERR_INVALID_TARGET:
			return "目 标 不 合 法"
		ProtectionShieldRulesScript.ERR_NO_CASTER:
			return "施 法 者 不 在 场"
		ProtectionShieldRulesScript.ERR_NOT_YOUR_TURN, ProtectionShieldRulesScript.ERR_PHASE:
			return "现 在 不 是 你 的 回 合"
		_:
			return "无 法 使 用 画 地 为 牢"


static func immobilize_error_text(code: String) -> String:
	match code:
		ImmobilizeRulesScript.ERR_ALREADY_USED:
			return "本 回 合 已 施 放 过 定 身 术"
		ImmobilizeRulesScript.ERR_CONSECUTIVE_TARGET:
			return "不 能 连 续 定 身 同 一 目 标"
		ImmobilizeRulesScript.ERR_NOT_ENOUGH_GOLD:
			return "金 币 不 足"
		ImmobilizeRulesScript.ERR_CANNOT_ACT:
			return "该 棋 子 本 回 合 已 行 动"
		ImmobilizeRulesScript.ERR_NO_TARGET, ImmobilizeRulesScript.ERR_INVALID_TARGET:
			return "没 有 可 选 的 敌 方 目 标"
		ImmobilizeRulesScript.ERR_PENDING_MERGE, ImmobilizeRulesScript.ERR_PENDING_CHEST:
			return "请 先 处 理 当 前 选 择"
		ImmobilizeRulesScript.ERR_NOT_YOUR_TURN, ImmobilizeRulesScript.ERR_PHASE:
			return "现 在 不 是 你 的 回 合"
		_:
			return "无 法 使 用 定 身 术"


static func huoyan_error_text(code: String) -> String:
	match code:
		HuoyanRulesScript.ERR_ALREADY_USED:
			return "本 回 合 已 用 过 火 眼 金 睛"
		HuoyanRulesScript.ERR_NOT_ENOUGH_GOLD:
			return "金 币 不 足"
		HuoyanRulesScript.ERR_NO_TARGET, HuoyanRulesScript.ERR_INVALID_TARGET:
			return "目 标 不 合 法"
		HuoyanRulesScript.ERR_NO_CASTER:
			return "施 法 者 不 在 场"
		HuoyanRulesScript.ERR_NOT_YOUR_TURN, HuoyanRulesScript.ERR_PHASE:
			return "现 在 不 是 你 的 回 合"
		_:
			return "无 法 使 用 火 眼 金 睛"


static func qishier_error_text(code: String) -> String:
	match code:
		QishierRulesScript.ERR_ALREADY_TRANSFORMED:
			return "变 身 中 · 不 能 再 次 释 放"
		QishierRulesScript.ERR_NOT_ENOUGH_GOLD:
			return "金 币 不 足"
		QishierRulesScript.ERR_CANNOT_ACT:
			return "该 棋 子 本 回 合 已 行 动"
		QishierRulesScript.ERR_NO_TARGET, QishierRulesScript.ERR_INVALID_TARGET:
			return "目 标 不 合 法"
		QishierRulesScript.ERR_NO_CASTER:
			return "施 法 者 不 在 场"
		QishierRulesScript.ERR_NOT_YOUR_TURN, QishierRulesScript.ERR_PHASE:
			return "现 在 不 是 你 的 回 合"
		_:
			return "无 法 使 用 七 十 二 变"


static func heal_error_text(code: String, unit = null) -> String:
	return HEAL_HELPER.error_text(code, unit)


static func error_text(code: String) -> String:
	match code:
		AbilityRulesScript.ERR_NOT_ENOUGH_GOLD:
			return "金 币 不 足"
		AbilityRulesScript.ERR_CANNOT_ACT:
			return "该 棋 子 本 回 合 已 行 动"
		AbilityRulesScript.ERR_INVALID_TARGET, AbilityRulesScript.ERR_NO_TARGET:
			return "目 标 不 合 法"
		AbilityRulesScript.ERR_NOT_YOUR_TURN, AbilityRulesScript.ERR_PHASE:
			return "现 在 不 是 你 的 回 合"
		_:
			return "无 法 释 放 技 能"
