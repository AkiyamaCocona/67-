class_name SandboxStatRules
extends RefCounted

## 单机沙盒「增减 buff」规则（纯逻辑，只接受 match_mode = "sandbox"）。
##
## 口径（2026-12-30 用户确认方案 + 经理推荐默认）：
## - 对象：双方棋盘上已放下、存活的棋子（含英雄、身外化身分身）；备战席 / 商店 /
##   待合成 / 待放置 / 墙 / 地面宝器不在范围。仅单机沙盒，联机命令不存在。
## - 攻击 `atk`：直接改 unit.atk，输入 delta，结果 clamp(atk + delta, 0, 9999)。
## - 生命周期按上限处理：输入 delta 改 max_hp：
##   new_max = clamp(max_hp + delta, 1, 9999)，d = new_max - old_max，
##   unit.hp = clamp(unit.hp + d, 1, new_max)；加生命 max 与当前 hp 同步 +N；
##   减生命当前 hp 同时 -N 并 clamp 到新上限内；上限下限 1、封顶 9999。
## - 不改 unit.bonuses、不写事件数组、无随机、不走治疗/受伤/死亡/护盾/毫毛/
##   法天象地回写，不触发 check_match_end；跨回合保留（重赛/重建 MatchState 清空）。
## - 变身中（七十二变）或法天象地形态中拒绝：ERR_STAT_LOCKED。
## - 重置基准 = 当前星级基准：普通棋子 / 英雄统一走
##   StarRules.base_stats_for(数据, unit.star, star_scaling)；重置把 atk / max_hp / hp
##   设为基准值（hp 回满），不动 star / bonuses / 强化 / 宝器 / 词条等其它字段。
##   找不到棋子或英雄数据 → ERR_INVALID_TARGET。
##
## 返回字典固定字段（成功 / 失败都带齐）：
##   {ok, error_code, unit_id, stat, atk, max_hp, hp, base_atk, base_hp,
##    delta_atk, delta_max_hp, delta_hp}
## - delta_* 为本次实际变化量（clamp 后）；失败时 atk/max_hp/hp 用当前值（无目标为 0）、
##   base_atk/base_hp 为 0、delta_* 全 0。
## - reset_stats 成功 / 失败时 stat 字段固定返回 ""（空字符串）。
##
## 不碰场景树、输入、网络、文件 IO。

const SandboxRulesScript := preload("res://core/rules/sandbox_rules.gd")
const StarRulesScript := preload("res://core/rules/star_rules.gd")

const STAT_ATK := "atk"
const STAT_HP := "hp"
const ATK_MIN := 0
const HP_MIN := 1
const STAT_MAX := 9999

const ERR_NO_MATCH := SandboxRulesScript.ERR_NO_MATCH
const ERR_NOT_SANDBOX := SandboxRulesScript.ERR_NOT_SANDBOX
const ERR_PHASE := SandboxRulesScript.ERR_PHASE
const ERR_PENDING_MERGE := SandboxRulesScript.ERR_PENDING_MERGE
const ERR_PENDING_CHEST := SandboxRulesScript.ERR_PENDING_CHEST
const ERR_INVALID_TARGET := "ERR_INVALID_TARGET"
const ERR_INVALID_STAT := "ERR_INVALID_STAT"
const ERR_STAT_LOCKED := "ERR_STAT_LOCKED"


## 按 delta 调整棋盘单位的一项属性。stat 只接受 "atk" / "hp"。
static func adjust_stat(
	state,
	unit_id: String,
	stat: String,
	delta: int,
	pieces: Dictionary,
	heroes: Dictionary
) -> Dictionary:
	var gate := SandboxRulesScript.check_state(state)
	if not bool(gate.get("ok", false)):
		return _fail(str(gate.get("error_code", ERR_NO_MATCH)), unit_id, stat)
	var unit = _find_board_unit(state, unit_id)
	if unit == null:
		return _fail(ERR_INVALID_TARGET, unit_id, stat)
	if stat != STAT_ATK and stat != STAT_HP:
		return _fail(ERR_INVALID_STAT, unit_id, stat, unit)
	if _is_stat_locked(unit):
		return _fail(ERR_STAT_LOCKED, unit_id, stat, unit)
	var base := base_stats_for_unit(unit, pieces, heroes, state.star_scaling)
	if base.is_empty():
		return _fail(ERR_INVALID_TARGET, unit_id, stat, unit)

	var old_atk := int(unit.atk)
	var old_max_hp := int(unit.max_hp)
	var old_hp := int(unit.hp)
	var new_atk := old_atk
	var new_max_hp := old_max_hp
	var new_hp := old_hp
	if stat == STAT_ATK:
		new_atk = clampi(old_atk + delta, ATK_MIN, STAT_MAX)
		unit.atk = new_atk
	else:
		new_max_hp = clampi(old_max_hp + delta, HP_MIN, STAT_MAX)
		var diff := new_max_hp - old_max_hp
		new_hp = clampi(old_hp + diff, HP_MIN, new_max_hp)
		unit.max_hp = new_max_hp
		unit.hp = new_hp
	return _result(
		true, "", unit_id, stat,
		new_atk, new_max_hp, new_hp,
		int(base["atk"]), int(base["hp"]),
		new_atk - old_atk, new_max_hp - old_max_hp, new_hp - old_hp
	)


## 重置棋盘单位的 atk / max_hp / hp 到当前星级基准（hp 回满）。
static func reset_stats(
	state,
	unit_id: String,
	pieces: Dictionary,
	heroes: Dictionary
) -> Dictionary:
	var gate := SandboxRulesScript.check_state(state)
	if not bool(gate.get("ok", false)):
		return _fail(str(gate.get("error_code", ERR_NO_MATCH)), unit_id, "")
	var unit = _find_board_unit(state, unit_id)
	if unit == null:
		return _fail(ERR_INVALID_TARGET, unit_id, "")
	if _is_stat_locked(unit):
		return _fail(ERR_STAT_LOCKED, unit_id, "", unit)
	var base := base_stats_for_unit(unit, pieces, heroes, state.star_scaling)
	if base.is_empty():
		return _fail(ERR_INVALID_TARGET, unit_id, "", unit)

	var old_atk := int(unit.atk)
	var old_max_hp := int(unit.max_hp)
	var old_hp := int(unit.hp)
	var base_atk := clampi(int(base["atk"]), ATK_MIN, STAT_MAX)
	var base_hp := clampi(int(base["hp"]), HP_MIN, STAT_MAX)
	unit.atk = base_atk
	unit.max_hp = base_hp
	unit.hp = base_hp
	return _result(
		true, "", unit_id, "",
		base_atk, base_hp, base_hp, base_atk, base_hp,
		base_atk - old_atk, base_hp - old_max_hp, base_hp - old_hp
	)


## 单位当前星级的基础属性（未计 bonuses）；找不到数据返回 {}。
## 普通棋子查 pieces[def_id]，英雄查 heroes[def_id]（缺省回退 pieces）。
static func base_stats_for_unit(
	unit,
	pieces: Dictionary,
	heroes: Dictionary,
	star_scaling: Dictionary = {}
) -> Dictionary:
	if unit == null:
		return {}
	var def_id := str(unit.def_id)
	var data: Dictionary = {}
	if bool(unit.is_hero):
		data = _lookup_def(heroes, def_id)
		if data.is_empty():
			data = _lookup_def(pieces, def_id)
	else:
		data = _lookup_def(pieces, def_id)
	if data.is_empty():
		return {}
	var star := int(unit.star)
	if star < 1:
		star = 1
	var stats := StarRulesScript.base_stats_for(data, star, star_scaling)
	return {
		"atk": clampi(int(stats.get("atk", 0)), ATK_MIN, STAT_MAX),
		"hp": clampi(int(stats.get("hp", 1)), HP_MIN, STAT_MAX),
	}


static func _lookup_def(table: Dictionary, def_id: String) -> Dictionary:
	if def_id == "" or typeof(table) != TYPE_DICTIONARY:
		return {}
	var raw = table.get(def_id, {})
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	return raw


## 目标必须是存活且位于棋盘（双方单元格映射到该 unit_id）的棋盘单位。
static func _find_board_unit(state, unit_id: String):
	if unit_id == "" or state == null or state.board == null:
		return null
	var unit = state.find_unit(unit_id)
	if unit == null or not unit.is_alive():
		return null
	if state.board.unit_at(unit.pos) != str(unit.battle_unit_id):
		return null
	var player = state.get_player(str(unit.side))
	if player == null:
		return null
	if not player.board_units().has(unit):
		return null
	return unit


## 七十二变变身中 / 法天象地形态中：形态快照与回写不变量会被破坏，拒绝调整。
static func _is_stat_locked(unit) -> bool:
	return bool(unit.is_transformed()) or bool(unit.fatian_active)


static func _fail(error_code: String, unit_id: String, stat: String, unit = null) -> Dictionary:
	var atk := 0
	var max_hp := 0
	var hp := 0
	if unit != null:
		atk = int(unit.atk)
		max_hp = int(unit.max_hp)
		hp = int(unit.hp)
	return _result(false, error_code, unit_id, stat, atk, max_hp, hp, 0, 0, 0, 0, 0)


static func _result(
	ok: bool,
	error_code: String,
	unit_id: String,
	stat: String,
	atk: int,
	max_hp: int,
	hp: int,
	base_atk: int,
	base_hp: int,
	delta_atk: int,
	delta_max_hp: int,
	delta_hp: int
) -> Dictionary:
	return {
		"ok": ok,
		"error_code": error_code,
		"unit_id": unit_id,
		"stat": stat,
		"atk": atk,
		"max_hp": max_hp,
		"hp": hp,
		"base_atk": base_atk,
		"base_hp": base_hp,
		"delta_atk": delta_atk,
		"delta_max_hp": delta_max_hp,
		"delta_hp": delta_hp,
	}
