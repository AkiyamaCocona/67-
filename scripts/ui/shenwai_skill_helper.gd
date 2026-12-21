extends RefCounted

## 身外化身技能栏共享助手（纯 UI 表现，不写规则 / 不改状态）：
## - 数据驱动识别能力（effects[].type == "shenwai_clones"），也在核心规则脚本落地后复用其查询；
## - 把公开校验错误码映射为规定文案；核心命名差异时用公开状态兜底推断四种前提提示。
## 与 coder-core 的契约：core/rules/shenwai_rules.gd 提供 is_shenwai_ability / check。

const SHENWAI_RULES_PATH := "res://core/rules/shenwai_rules.gd"
const SHENWAI_DATA_PATH := "res://core/rules/shenwai_rules_data.gd"
const SHENWAI_EFFECT_TYPE := "shenwai_clones"
const COST := 1
## 兜底半径：拿不到数据叶子时的最末防线（与数据叶子 DEFAULT_COUNT_RADIUS 一致）。
const COUNT_RADIUS_FALLBACK := 3

const TEXT_READY := "施放 · 1 金"
const TEXT_NO_ENEMY := "附近敌方棋子不足5个"
const TEXT_CLONES_EXIST := "场上已有分身"
const TEXT_FATIAN := "法天象地形态不可释放"
const TEXT_SICK := "召唤失调中"
const TEXT_NO_CELL := "空格不足无法召唤"
const NO_CELL_KEY := "ui.shenwai.no_summon_cell"
const TEXT_GOLD := "金币不足"
const TEXT_USED := "本回合已施放"
const TEXT_ACTED := "已行动"

static var _rules = null
static var _data = null


static func rules():
	if _rules == null and ResourceLoader.exists(SHENWAI_RULES_PATH):
		_rules = load(SHENWAI_RULES_PATH)
	return _rules


static func data():
	if _data == null and ResourceLoader.exists(SHENWAI_DATA_PATH):
		_data = load(SHENWAI_DATA_PATH)
	return _data


## 兜底敌人数半径：优先读能力 effect 的 count_radius（避免 UI 硬编码再次漂移）；
## 无能力时读数据叶子的默认值（当前 3）；数据叶子缺失才回退常量 3。
static func count_radius(ability = null) -> int:
	var d = data()
	if d != null and d.has_method("count_radius"):
		if ability != null and d.has_method("clone_effect"):
			return maxi(1, int(d.count_radius(d.clone_effect(ability))))
		return maxi(1, int(d.count_radius({})))
	return COUNT_RADIUS_FALLBACK


## 空格不足提示：走本地化表；缺键时回退中文常量，绝不显示原始 key 或空白。
## tr() 为非静态全局函数，不能在 static 上下文调用，故用等价的 TranslationServer.translate()。
static func no_summon_cell_text() -> String:
	var translated := str(TranslationServer.translate(NO_CELL_KEY))
	if translated == "" or translated == NO_CELL_KEY:
		return TEXT_NO_CELL
	return translated


## 数据驱动识别：任何带 shenwai_clones 效果的能力都是本强化。
static func is_shenwai_ability(ability: Dictionary) -> bool:
	var r = rules()
	if r != null and r.has_method("is_shenwai_ability"):
		return bool(r.is_shenwai_ability(ability))
	var effects = ability.get("effects", [])
	if typeof(effects) != TYPE_ARRAY:
		return false
	for effect in effects:
		if typeof(effect) == TYPE_DICTIONARY \
			and str(effect.get("type", "")) == SHENWAI_EFFECT_TYPE:
			return true
	return false


## 可用性由核心权威校验；核心脚本未落地时按公开状态推断前提，绝不当作「未接入」。
static func check(state, caster, ability: Dictionary) -> String:
	var r = rules()
	if r != null and r.has_method("check"):
		return str(r.check(state, caster, ability))
	if state == null or caster == null:
		return "ERR_PHASE"
	if bool(unit_fatian_active(caster)):
		return "ERR_FATIAN_FORM"
	if _side_clone_count(state, caster) > 0:
		return "ERR_CLONES_EXIST"
	if bool(caster.get("entered_board_this_turn")):
		return "ERR_SUMMONING_SICK"
	if _near_enemy_count(state, caster, ability) < 5:
		return "ERR_NOT_ENOUGH_ENEMIES"
	return ""


## 法天象地形态：只读公开 units[].fatian.active，不调用核心规则。
static func unit_fatian_active(unit) -> bool:
	var raw = unit.get("fatian")
	if typeof(raw) != TYPE_DICTIONARY:
		return false
	return bool((raw as Dictionary).get("active", false))


## 技能行 / toast 文案：优先按错误码映射，未知码再用公开状态兜底。
static func detail(code: String, state = null, unit = null) -> String:
	if code == "":
		return TEXT_READY
	match code:
		"ERR_NOT_ENOUGH_ENEMIES", "ERR_NO_ENEMIES", "ERR_ENEMIES", "ERR_NO_TARGET":
			return TEXT_NO_ENEMY
		"ERR_CLONES_EXIST", "ERR_CLONE_EXISTS", "ERR_CLONES_ALIVE", "ERR_ALREADY_SUMMONED":
			return TEXT_CLONES_EXIST
		"ERR_FATIAN_FORM", "ERR_FATIAN_ACTIVE", "ERR_ALREADY_TRANSFORMED":
			return TEXT_FATIAN
		"ERR_SUMMONING_SICK":
			return TEXT_SICK
		"ERR_NO_EMPTY_CELL":
			return no_summon_cell_text()
		"ERR_NOT_ENOUGH_GOLD":
			return TEXT_GOLD
		"ERR_ALREADY_USED":
			return TEXT_USED
		"ERR_CANNOT_ACT":
			# 核心用 ActionRules.can_use_action_skill 统一拦「已行动 / 召唤失调 / 额度已用」。
			if unit != null and bool(unit.get("entered_board_this_turn")):
				return TEXT_SICK
			if unit != null and _quota_spent(unit):
				return "本 回 合 已 用 过 主 动 技 能"
			return TEXT_ACTED
	return _infer_detail(state, unit)


static func _quota_spent(unit) -> bool:
	var raw = unit.get("action_quotas")
	if typeof(raw) != TYPE_DICTIONARY or (raw as Dictionary).is_empty():
		return false
	return bool(unit.get("action_skill_used_this_turn"))


static func _infer_detail(state, unit) -> String:
	if state == null or unit == null:
		return "不可用"
	if unit_fatian_active(unit):
		return TEXT_FATIAN
	if _side_clone_count(state, unit) > 0:
		return TEXT_CLONES_EXIST
	if bool(unit.get("entered_board_this_turn")):
		return TEXT_SICK
	if _near_enemy_count(state, unit) < 5:
		return TEXT_NO_ENEMY
	return "不可用"


## 只读公开单位列表：同方存活分身数（不依赖 core 规则）。
static func _side_clone_count(state, unit) -> int:
	if not state.has_method("get_units"):
		return 0
	var count := 0
	for other in state.get_units():
		if other == null or str(other.side) != str(unit.side):
			continue
		var raw = other.get("shenwai_caster_id")
		if typeof(raw) == TYPE_STRING and (raw as String) != "" and bool(other.is_alive()):
			count += 1
	return count


## 以单位为中心、按数据 count_radius（默认切比雪夫 ≤3）统计棋盘敌方数
## （含英雄 / 敌方分身，只算棋盘）。半径来自数据叶子，不再在 UI 硬编码。
static func _near_enemy_count(state, unit, ability = null) -> int:
	if not state.has_method("get_units"):
		return 0
	var radius := count_radius(ability)
	var center: Vector2i = unit.pos
	var count := 0
	for other in state.get_units():
		if other == null or str(other.side) == str(unit.side) or not bool(other.is_alive()):
			continue
		var cell: Vector2i = other.pos
		if absi(cell.x - center.x) <= radius and absi(cell.y - center.y) <= radius:
			count += 1
	return count
