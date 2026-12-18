extends RefCounted

## 救命毫毛纯数据判定（2026-12-18 decisions/0037）：
##   - 三态：valid / invalid / spent（无技能 = none）；按「当前形态」的公开字段给出（UI/快照用）；
##   - 致命拦截的有效性按「原身形态」判定：变身中取 transform.base_snapshot 里的
##     强化 / origin / spent，这样原身猴哥自己的救命毫毛在变身期间也能救人；
##   - 有效性两道检查：持有者是猴哥 + 该技能实例的 origin_unit_id 等于持有者 unit_id。
## 只读写单位上的数据字段，不碰场景树、不执行规则、不产生事件（由 haomao_rules.gd 负责）。

const ENHANCEMENT_ID := "monkey_enhance_haomao"
const MONKEY_DEF_ID := "monkey_king"

const STATE_NONE := "none"
const STATE_VALID := "valid"
const STATE_INVALID := "invalid"
const STATE_SPENT := "spent"

const EFFECT_BIND_ORIGIN := "bind_origin"


## 强化数据是否声明了「绑定原持有者」效果（数据驱动，不按技能 id 硬编码判定机制）。
static func binds_origin(ability: Dictionary) -> bool:
	if ability.is_empty():
		return false
	var effects = ability.get("effects", [])
	if not (effects is Array):
		return false
	for effect in effects:
		if typeof(effect) == TYPE_DICTIONARY \
			and str((effect as Dictionary).get("type", "")) == EFFECT_BIND_ORIGIN:
			return true
	return false


## 记录原持有者绑定：筋斗云获得救命毫毛时调用，写入当前 unit_id。
static func record_origin(unit, enhancement_id: String) -> void:
	if unit == null or enhancement_id == "":
		return
	var origins: Dictionary = unit.enhancement_origins
	origins[enhancement_id] = str(unit.battle_unit_id)
	unit.enhancement_origins = origins


# ---------------------------------------------------------------------------
# 当前形态（展示 / 快照三态）
# ---------------------------------------------------------------------------

static func has_haomao(unit) -> bool:
	return unit != null and unit.has_enhancement(ENHANCEMENT_ID)


static func origin(unit) -> String:
	if unit == null or typeof(unit.enhancement_origins) != TYPE_DICTIONARY:
		return ""
	return str((unit.enhancement_origins as Dictionary).get(ENHANCEMENT_ID, ""))


static func is_spent(unit) -> bool:
	return unit != null and bool(unit.haomao_spent)


## 两道检查：持有者是猴哥（变身中看真实身份）+ 是该技能实例的原持有者。
static func is_original_owner(unit) -> bool:
	if unit == null:
		return false
	return str(unit.original_def_id()) == MONKEY_DEF_ID \
		and origin(unit) == str(unit.battle_unit_id)


## 展示三态（当前形态）：无技能 / 已失效 / 有效 / 无效果。
static func state(unit) -> String:
	if not has_haomao(unit):
		return STATE_NONE
	if is_spent(unit):
		return STATE_SPENT
	if is_original_owner(unit):
		return STATE_VALID
	return STATE_INVALID


# ---------------------------------------------------------------------------
# 原身形态（致命拦截，变身中不被复制体干扰）
# ---------------------------------------------------------------------------

## 变身中返回原身快照，其余返回空字典（表示沿用当前字段）。
static func _save_form(unit) -> Dictionary:
	if unit == null:
		return {}
	if unit.is_transformed():
		var base: Dictionary = unit.transform_base_snapshot()
		if not base.is_empty():
			return base
	return {}


static func _save_has_haomao(unit, form: Dictionary) -> bool:
	var values = form.get("enhancements", []) if not form.is_empty() else unit.enhancements
	return typeof(values) == TYPE_ARRAY and (values as Array).has(ENHANCEMENT_ID)


static func _save_origin(unit, form: Dictionary) -> String:
	var origins = form.get("enhancement_origins", {}) \
		if not form.is_empty() else unit.enhancement_origins
	if typeof(origins) != TYPE_DICTIONARY:
		return ""
	return str((origins as Dictionary).get(ENHANCEMENT_ID, ""))


static func _save_spent(unit, form: Dictionary) -> bool:
	return bool(form.get("haomao_spent", false)) if not form.is_empty() \
		else bool(unit.haomao_spent)


## 此刻是否能救：原身有技能、原身是原持有猴哥、未触发过，且本批次尚未挂起救回。
static func can_save(unit) -> bool:
	if unit == null or bool(unit.haomao_rescue_pending):
		return false
	var form := _save_form(unit)
	if not _save_has_haomao(unit, form):
		return false
	var def_id := str(form.get("def_id", "")) \
		if not form.is_empty() else str(unit.original_def_id())
	if def_id != MONKEY_DEF_ID:
		return false
	if _save_origin(unit, form) != str(unit.battle_unit_id):
		return false
	return not _save_spent(unit, form)


## 致命伤害拦截（模型层 take_damage 调用）：抹掉本次伤害、HP 回满（含加成）、
## 挂起救回待办；不在这里标记 spent / 清状态 / 移除单位，那些由 haomao_rules 在
## resolve_deaths 前统一处理，避免破坏「HP 直接设为 max_hp、不置 pending_death」。
static func intercept(unit) -> void:
	if unit == null:
		return
	unit.hp = maxi(1, int(unit.max_hp))
	unit.pending_death = false
	unit.haomao_rescue_pending = true
	unit.haomao_rescue_from_cell = Vector2i(unit.pos)
