extends RefCounted

## 技能栏提交失败 toast 文案（纯映射，从 main_skill_menu.gd 等价抽出以控制文件行数）：
## 画地为牢 / 定身术 / 护罩类强化 / 法天象地的错误码 → 中文 toast；规则判定仍在 main_skill_menu / core。

const StealthRulesScript := preload("res://core/rules/stealth_rules.gd")
const ProtectionShieldRulesScript := preload("res://core/rules/protection_shield_rules.gd")
const ImmobilizeRulesScript := preload("res://core/rules/immobilize_rules.gd")
const FatianRulesScript := preload("res://core/rules/fatian_rules.gd")


static func fatian_error_text(code: String) -> String:
	match code:
		FatianRulesScript.ERR_OCCUPIED:
			return "周 围 8 格 须 可 落 脚"
		FatianRulesScript.ERR_NOT_ENOUGH_GOLD:
			return "金 币 不 足"
		FatianRulesScript.ERR_CANNOT_ACT:
			return "该 棋 子 本 回 合 已 行 动"
		FatianRulesScript.ERR_ALREADY_TRANSFORMED:
			return "七 十 二 变 变 身 中"
		FatianRulesScript.ERR_NOT_ACTIVE:
			return "未 处 于 法 相 形 态"
		FatianRulesScript.ERR_ALREADY_ACTIVE:
			return "法 相 已 展 开"
		FatianRulesScript.ERR_NOT_YOUR_TURN, FatianRulesScript.ERR_PHASE:
			return "现 在 不 是 你 的 回 合"
		FatianRulesScript.ERR_PENDING_MERGE, FatianRulesScript.ERR_PENDING_CHEST:
			return "请 先 处 理 当 前 选 择"
		_:
			return "无 法 展 开 法 相"


static func shield_error_text(code: String, state = null, unit = null) -> String:
	match code:
		ProtectionShieldRulesScript.ERR_SHIELD_EXISTS:
			var remaining := 0
			if state != null and unit != null:
				var own: Dictionary = ProtectionShieldRulesScript.active_shield(
					state, str(unit.side)
				)
				remaining = maxi(0, int(own.get("remaining_turns", 0)))
			if remaining > 0:
				return "护 罩 仍 在 · 剩 %d 回 合" % remaining
			return "护 罩 仍 在 场 上"
		ProtectionShieldRulesScript.ERR_ALREADY_USED:
			return "本 回 合 已 用 过 画 地 为 牢"
		ProtectionShieldRulesScript.ERR_NOT_ENOUGH_GOLD:
			return "金 币 不 足"
		ProtectionShieldRulesScript.ERR_CANNOT_ACT:
			return "该 棋 子 本 回 合 已 行 动"
		ProtectionShieldRulesScript.ERR_NO_TARGET, ProtectionShieldRulesScript.ERR_INVALID_TARGET:
			return "没 有 可 选 的 友 方 目 标"
		ProtectionShieldRulesScript.ERR_NO_CASTER:
			return "施 法 者 不 在 场"
		ProtectionShieldRulesScript.ERR_NOT_YOUR_TURN, ProtectionShieldRulesScript.ERR_PHASE:
			return "现 在 不 是 你 的 回 合"
		ProtectionShieldRulesScript.ERR_PENDING_MERGE, ProtectionShieldRulesScript.ERR_PENDING_CHEST:
			return "请 先 处 理 当 前 选 择"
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


static func enhancement_error_text(code: String) -> String:
	match code:
		StealthRulesScript.ERR_ALREADY_STEALTHED:
			return "隐 身 中 · 不 能 续 放"
		StealthRulesScript.ERR_NOT_ENOUGH_GOLD:
			return "金 币 不 足"
		StealthRulesScript.ERR_CANNOT_ACT:
			return "本 回 合 已 行 动"
		StealthRulesScript.ERR_NOT_YOUR_TURN, StealthRulesScript.ERR_PHASE:
			return "现 在 不 是 你 的 回 合"
		_:
			return "无 法 使 用 隐 身 法"
