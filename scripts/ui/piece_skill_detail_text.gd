extends RefCounted

## 技能栏短状态文案（纯映射，从 main_skill_entries.gd 等价抽出以控制文件行数）：
## 按各规则错误码 → 中文短状态；绝不出现「未接入」。规则判定仍由 main_skill_entries 调 core。

const CloudRulesScript := preload("res://core/rules/cloud_rules.gd")
const StealthRulesScript := preload("res://core/rules/stealth_rules.gd")
const HuoyanRulesScript := preload("res://core/rules/huoyan_rules.gd")
const QishierRulesScript := preload("res://core/rules/qishier_rules.gd")
const ProtectionShieldRulesScript := preload("res://core/rules/protection_shield_rules.gd")
const ImmobilizeRulesScript := preload("res://core/rules/immobilize_rules.gd")
const FatianRulesScript := preload("res://core/rules/fatian_rules.gd")


static func qishier_detail(code: String) -> String:
	match code:
		QishierRulesScript.ERR_ALREADY_TRANSFORMED:
			return "变身中"
		QishierRulesScript.ERR_NOT_ENOUGH_GOLD:
			return "金币不足"
		QishierRulesScript.ERR_CANNOT_ACT:
			return "已行动"
		QishierRulesScript.ERR_NO_TARGET:
			return "无目标"
		QishierRulesScript.ERR_PENDING_MERGE, QishierRulesScript.ERR_PENDING_CHEST:
			return "请先处理当前选择"
		QishierRulesScript.ERR_NOT_YOUR_TURN, QishierRulesScript.ERR_PHASE:
			return "非我方回合"
		"":
			return ""
		_:
			return "不可用"


## 定身术禁用的短状态；连续目标错误单独显示「不能连续定身同一目标」。
static func immobilize_detail(code: String) -> String:
	match code:
		ImmobilizeRulesScript.ERR_ALREADY_USED:
			return "本回合已施放"
		ImmobilizeRulesScript.ERR_CONSECUTIVE_TARGET:
			return "不能连续定身同一目标"
		ImmobilizeRulesScript.ERR_NOT_ENOUGH_GOLD:
			return "金币不足"
		ImmobilizeRulesScript.ERR_CANNOT_ACT:
			return "已行动"
		ImmobilizeRulesScript.ERR_NO_TARGET, ImmobilizeRulesScript.ERR_INVALID_TARGET:
			return "无目标"
		ImmobilizeRulesScript.ERR_PENDING_MERGE, ImmobilizeRulesScript.ERR_PENDING_CHEST:
			return "请先处理当前选择"
		ImmobilizeRulesScript.ERR_NOT_YOUR_TURN, ImmobilizeRulesScript.ERR_PHASE:
			return "非我方回合"
		"":
			return ""
		_:
			return "不可用"


## 画地为牢禁用的短状态（罩存在时单独显示「罩剩N」）。
static func shield_detail(code: String) -> String:
	match code:
		ProtectionShieldRulesScript.ERR_SHIELD_EXISTS:
			return "罩仍在场"
		ProtectionShieldRulesScript.ERR_ALREADY_USED:
			return "已用"
		ProtectionShieldRulesScript.ERR_NOT_ENOUGH_GOLD:
			return "金币不足"
		ProtectionShieldRulesScript.ERR_CANNOT_ACT:
			return "已行动"
		ProtectionShieldRulesScript.ERR_NO_TARGET, ProtectionShieldRulesScript.ERR_INVALID_TARGET:
			return "无目标"
		ProtectionShieldRulesScript.ERR_PENDING_MERGE, ProtectionShieldRulesScript.ERR_PENDING_CHEST:
			return "请先处理当前选择"
		ProtectionShieldRulesScript.ERR_NOT_YOUR_TURN, ProtectionShieldRulesScript.ERR_PHASE:
			return "非我方回合"
		ProtectionShieldRulesScript.ERR_NO_CASTER, ProtectionShieldRulesScript.ERR_NO_EFFECT:
			return "不可用"
		"":
			return ""
		_:
			return "不可用"


## 法天象地技能行短状态：释放/变回两态，禁用原因用错误码映射，绝不出现「未接入」。
static func fatian_detail(code: String, active: bool) -> String:
	if code != "":
		match code:
			FatianRulesScript.ERR_NOT_ENOUGH_GOLD:
				return "金币不足"
			FatianRulesScript.ERR_OCCUPIED:
				return "周围需 8 格空"
			FatianRulesScript.ERR_CANNOT_ACT:
				return "已行动"
			FatianRulesScript.ERR_ALREADY_TRANSFORMED:
				return "变身中"
			FatianRulesScript.ERR_PENDING_MERGE, FatianRulesScript.ERR_PENDING_CHEST:
				return "请先处理当前选择"
			FatianRulesScript.ERR_NOT_YOUR_TURN, FatianRulesScript.ERR_PHASE:
				return "非我方回合"
			_:
				return "不可用"
	return "变回 0 金" if active else "释放 3 金"


static func enhancement_detail(code: String) -> String:
	match code:
		StealthRulesScript.ERR_ALREADY_STEALTHED:
			return "隐身中"
		StealthRulesScript.ERR_NOT_ENOUGH_GOLD:
			return "金币不足"
		StealthRulesScript.ERR_CANNOT_ACT:
			return "已行动"
		StealthRulesScript.ERR_NOT_YOUR_TURN, StealthRulesScript.ERR_PHASE:
			return "非我方回合"
		"":
			return ""
		_:
			return "不可用"


static func huoyan_detail(code: String) -> String:
	match code:
		HuoyanRulesScript.ERR_ALREADY_USED:
			return "已用"
		HuoyanRulesScript.ERR_NOT_ENOUGH_GOLD:
			return "金币不足"
		HuoyanRulesScript.ERR_NO_TARGET:
			return "无目标"
		HuoyanRulesScript.ERR_PENDING_MERGE, HuoyanRulesScript.ERR_PENDING_CHEST:
			return "请先处理当前选择"
		HuoyanRulesScript.ERR_NOT_YOUR_TURN, HuoyanRulesScript.ERR_PHASE:
			return "非我方回合"
		"":
			return ""
		_:
			return "不可用"


static func cloud_detail(code: String) -> String:
	match code:
		CloudRulesScript.ERR_ALREADY_USED:
			return "已用"
		CloudRulesScript.ERR_NOT_ACTIVATED:
			return "未激活"
		CloudRulesScript.ERR_SUMMONING_SICK:
			return "失调"
		"":
			return ""
		_:
			return "不可用"
