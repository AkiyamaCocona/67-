extends RefCounted

## main_combat_visuals 的纯辅助（从主文件等价抽出以守行数红线；不碰场景树/不改状态）。

const AttackRulesScript := preload("res://core/rules/attack_rules.gd")
const TreasureRulesScript := preload("res://core/rules/treasure_rules.gd")


## 攻击者当前生效宝器的普攻表现 id（无宝器 / 变身挂起返回空字符串）。
static func attack_fx_id(main, attacker_id: String) -> String:
	var state = main._current_match_state() if main != null and main.has_method("_current_match_state") \
		else null
	if state == null:
		return ""
	var attacker = state.find_unit(attacker_id)
	if attacker == null:
		return ""
	var config = main.get_node_or_null("/root/ConfigDB") if main != null else null
	var treasures: Dictionary = config.treasures if config != null else {}
	return TreasureRulesScript.attack_fx_id(attacker, treasures)


static func attack_error_text(code: String) -> String:
	match code:
		AttackRulesScript.ERR_OUT_OF_RANGE:
			return "目 标 不 在 攻 击 范 围"
		AttackRulesScript.ERR_NOT_YOUR_TURN, AttackRulesScript.ERR_PHASE:
			return "现 在 不 是 你 的 回 合"
		AttackRulesScript.ERR_CANNOT_ACT:
			return "该 棋 子 本 回 合 已 行 动"
		_:
			return "无 法 攻 击"
