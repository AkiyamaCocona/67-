extends RefCounted

## match_director_combat.gd 的纯表现结果提取（2026-12-29 等价抽取，控制该脚本行数 ≤400）。
## 只读 result/state，不改规则状态。


## 本次普攻被保护罩免疫伤害的单位（纯表现提取）：
## - 荆棘事件 blocked 且受击攻击者此刻在护罩内 → 攻击者；
## - 目标本身 immune（规则层通常已拒绝选中，兜底）→ 目标。
static func shield_immune_units_from_attack_result(
	result: Dictionary, attacker_id: String, state
) -> Array:
	var out: Array = []
	if bool(result.get("immune", false)):
		var target_id := str(result.get("target_id", ""))
		if target_id != "":
			out.append(target_id)
	var attacker = state.find_unit(attacker_id) if state != null else null
	var attacker_shielded: bool = attacker != null and attacker.has_protection_shield()
	for raw_event in result.get("events", []):
		if typeof(raw_event) != TYPE_DICTIONARY:
			continue
		var event: Dictionary = raw_event
		if str(event.get("type", "")) != "thorns_triggered":
			continue
		if not bool(event.get("blocked", false)) or not attacker_shielded:
			continue
		var victim_id := str(event.get("target_id", attacker_id))
		if victim_id != "" and not out.has(victim_id):
			out.append(victim_id)
	return out
