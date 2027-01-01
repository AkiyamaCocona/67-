extends RefCounted

## 技能瞄准「选完目标后提交」叶子模块（纯表现编排，不建节点、不改规则）：
## 由 main_skill_targeting.gd 持有；把本地/热座与联机的命令提交、失败提示与公开事件回放
## 从瞄准模块拆出，保持行为不变。规则由导演/核心执行；客机只发命令、按公开事件回放。

const HuoyanRulesScript := preload("res://core/rules/huoyan_rules.gd")
const QishierRulesScript := preload("res://core/rules/qishier_rules.gd")
const ProtectionShieldRulesScript := preload("res://core/rules/protection_shield_rules.gd")
const ImmobilizeRulesScript := preload("res://core/rules/immobilize_rules.gd")
const AnjianWallRulesScript := preload("res://core/rules/anjian_wall_rules.gd")
const HealUnitRulesScript := preload("res://core/rules/heal_unit_rules.gd")
const WALL_HELPER := preload("res://scripts/ui/wall_skill_helper.gd")
## 错误文案纯函数叶子（无状态、不回指 targeting）：断开与 main_skill_targeting 的引用环。
const ErrorText := preload("res://scripts/ui/skill_target_error_text.gd")

var _m = null


## main 是 main.gd 实例。错误文案走无状态 ErrorText 叶子，不持有 targeting 引用。
func setup(main) -> void:
	_m = main


## 技能选完目标后的提交入口：按技能类型决定是否走「强化」命令与表现。
func commit(caster_id: String, ability_id: String, target_id: String) -> void:
	var config = _m.get_node_or_null("/root/ConfigDB")
	var ability: Dictionary = config.get_ability(ability_id) if config != null else {}
	var is_mark := HuoyanRulesScript.is_mark_ability(ability)
	var is_qishier := QishierRulesScript.is_transform_ability(ability)
	var is_shield := ProtectionShieldRulesScript.is_shield_ability(ability)
	var is_immobilize := ImmobilizeRulesScript.is_immobilize_ability(ability)
	# 续杯（heal_unit）：普通棋子主动技能，走 use_ability(caster, ability, target) 命令。
	var is_heal := HealUnitRulesScript.is_heal_ability(ability)
	var flags := {
		"enhancement": is_mark or is_qishier or is_shield or is_immobilize,
		"mark": is_mark, "qishier": is_qishier,
		"shield": is_shield, "immobilize": is_immobilize,
		"heal": is_heal,
	}
	if _m._online:
		_commit_online(caster_id, ability_id, target_id, flags)
		return
	if is_instance_valid(_m._local_turn_flow):
		_commit_local(caster_id, ability_id, target_id, flags)


## 联机：客机只发命令；房主本地执行，按公开状态/事件驱动护罩与定身表现。
func _commit_online(
	caster_id: String, ability_id: String, target_id: String, flags: Dictionary
) -> void:
	if not is_instance_valid(_m._online_turn_flow):
		return
	var state_before = _m._current_match_state()
	var seq_before := int(state_before.immobilize_seq) if state_before != null else 0
	var ok: bool = _m._online_turn_flow.request_use_enhancement(
		caster_id, ability_id, target_id
	) if bool(flags.get("enhancement", false)) else _m._online_turn_flow.request_use_ability(
		caster_id, ability_id, target_id
	)
	if not ok:
		_m._show_toast("无 法 释 放 技 能")
	elif bool(flags.get("shield", false)) or bool(flags.get("immobilize", false)) \
			or bool(flags.get("heal", false)):
		_m._sync_all()
		# 房主本地执行会递增公开 seq；客机等快照/公开事件，不能重播上次事件。
		var state_after = _m._current_match_state()
		if bool(flags.get("immobilize", false)) and state_after != null \
			and int(state_after.immobilize_seq) > seq_before:
			_play_local_immobilize_events()


## 本地/热座：命令由导演执行；失败不扣金不耗行动，成功按公开事件播放入场表现。
func _commit_local(
	caster_id: String, ability_id: String, target_id: String, flags: Dictionary
) -> void:
	var result: Dictionary = _m._local_turn_flow.use_enhancement(
		caster_id, ability_id, target_id
	) if bool(flags.get("enhancement", false)) else _m._local_turn_flow.use_ability(
		caster_id, ability_id, target_id
	)
	if not bool(result.get("ok", false)):
		_show_cast_error(result, target_id, flags)
		_m._sync_all()
	elif bool(flags.get("shield", false)) or bool(flags.get("immobilize", false)) \
			or bool(flags.get("heal", false)):
		_m._sync_all()
		if bool(flags.get("immobilize", false)):
			var raw = result.get("events", [])
			if typeof(raw) == TYPE_ARRAY:
				_m._combat_visuals.on_immobilize_cast_events(raw)


func _show_cast_error(result: Dictionary, target_id: String, flags: Dictionary) -> void:
	var code := str(result.get("error_code", ""))
	if bool(flags.get("heal", false)):
		_m._show_toast(ErrorText.heal_error_text(code))
		return
	if bool(flags.get("immobilize", false)) \
		and code == ImmobilizeRulesScript.ERR_CONSECUTIVE_TARGET:
		_m._combat_visuals.on_immobilize_blocked(target_id)
		return
	var message: String = ErrorText.huoyan_error_text(code) if bool(flags.get("mark", false)) \
		else (ErrorText.qishier_error_text(code) if bool(flags.get("qishier", false)) \
			else (ErrorText.immobilize_error_text(code) if bool(flags.get("immobilize", false)) \
				else (ErrorText.shield_error_text(code) if bool(flags.get("shield", false)) \
					else ErrorText.error_text(code))))
	_m._show_toast(message)


## 安检选空格提交（本地/热座走 LocalTurnFlow.use_ability 带 target_cell；联机走
## request_use_ability 带 target_cell）。失败不扣金不耗行动并弹错误 toast；
## 成功后的墙生成/受击表现由状态同步的公开 wall_events 切片回放（此处不手动播，避免双播）。
func commit_wall(caster_id: String, ability_id: String, cell: Vector2i) -> void:
	var state = _m._current_match_state()
	var config = _m.get_node_or_null("/root/ConfigDB")
	var ability: Dictionary = config.get_ability(ability_id) if config != null else {}
	var caster = state.find_unit(caster_id) if state != null else null
	if state == null or caster == null or ability.is_empty():
		return
	var check_code: String = AnjianWallRulesScript.check_cast(state, caster, ability, cell)
	if check_code != "":
		_m._show_toast(WALL_HELPER.error_text(check_code))
		return
	if _m._online:
		if not is_instance_valid(_m._online_turn_flow):
			return
		if not _m._online_turn_flow.request_use_ability(caster_id, ability_id, "", cell):
			_m._show_toast(WALL_HELPER.error_text(""))
		_m._sync_all()
		return
	if is_instance_valid(_m._local_turn_flow):
		var result: Dictionary = _m._local_turn_flow.use_ability(
			caster_id, ability_id, "", cell
		)
		if not bool(result.get("ok", false)):
			_m._show_toast(WALL_HELPER.error_text(str(result.get("error_code", ""))))
		_m._sync_all()


## 房主本地执行后 read 公开事件（不读隐藏信息），与本地路径共用同一表现队列。
func _play_local_immobilize_events() -> void:
	var state = _m._current_match_state()
	if state == null or not is_instance_valid(_m._combat_visuals):
		return
	var raw = state.immobilize_events
	if typeof(raw) == TYPE_ARRAY:
		_m._combat_visuals.on_immobilize_cast_events(raw)
