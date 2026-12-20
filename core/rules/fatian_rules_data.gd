extends RefCounted

## 猴哥 3★ 强化「法天象地」纯数据叶子（2026-12-19，定稿 docs/...§2/§4/§5）。
## 只做数据读取 / 数值换算 / 几何 / 形态字段读写：
##   - ×5 是「临时放大器」：底层 atk/max_hp 原值不变，放大层整数回退、无非整数；
##   - 当前血走比例回写：放大层掉 D → 底层 −ceil(D/5)（最低 1）；回 T → 底层 +ceil(T/5)
##     （最低 1、≤ 底层 M）；撤层用「回写后底层当前血」而非变形前原血；
##   - 面板增益（含内卷 / 负面数值 buff，预留）写进底层后自动 ×5；
##     火眼 +2 / 反伤 / 减伤 / 吸血 / 治疗都不在这里乘；星级已含面板不叠乘。
## 不碰场景树 / 输入 / 网络 / 文件 IO / 随机；不按棋子 def_id 判断机制，
## 所有系数从强化 effects 读取（缺省兼容）。

const TreasureRulesScript := preload("res://core/rules/treasure_rules.gd")

const ENHANCEMENT_ID := "monkey_enhance_fatiang"
const EFFECT_TYPE := "fatian_form"

const DEFAULT_AMPLIFIER := 5
const DEFAULT_ROUNDING := "ceil"
const DEFAULT_MIN := 1
const DEFAULT_FOOTPRINT_RADIUS := 1
const DEFAULT_ATTACK_RADIUS := 3
const DEFAULT_MOVE_RADIUS := 1


# ---------------------------------------------------------------------------
# 数据读取（缺省兼容；不按技能 id 判定机制）
# ---------------------------------------------------------------------------

static func form_effect(ability: Dictionary) -> Dictionary:
	if typeof(ability) != TYPE_DICTIONARY or ability.is_empty():
		return {}
	var effects = ability.get("effects", [])
	if not (effects is Array):
		return {}
	for effect in effects:
		if typeof(effect) == TYPE_DICTIONARY \
			and str((effect as Dictionary).get("type", "")) == EFFECT_TYPE:
			return effect
	return {}


static func is_fatian_ability(ability: Dictionary) -> bool:
	return not form_effect(ability).is_empty()


static func amplifier(effect: Dictionary = {}) -> int:
	return maxi(1, int(effect.get("amplifier", DEFAULT_AMPLIFIER)))


static func rounding(effect: Dictionary = {}) -> String:
	var value := str(effect.get("rounding", DEFAULT_ROUNDING))
	return value if value != "" else DEFAULT_ROUNDING


static func minimum(effect: Dictionary = {}) -> int:
	return maxi(DEFAULT_MIN, int(effect.get("min", DEFAULT_MIN)))


static func footprint_radius(effect: Dictionary = {}) -> int:
	return maxi(1, int(effect.get("footprint_radius", DEFAULT_FOOTPRINT_RADIUS)))


static func attack_radius(effect: Dictionary = {}) -> int:
	return maxi(1, int(effect.get("attack_radius", DEFAULT_ATTACK_RADIUS)))


## 形态有效攻击半径（含宝器射程加成；2026-12-20 用户确认「法天象地攻击范围吃宝器射程加成」）。
## - 房主：form 存 base_attack_radius（形态基础值）+ attack_radius（展开时含宝器的有效值）。
##   传 treasures 时按「基础 + 当前宝器加成」重算，形态期宝器变化也同步（不写死 3）。
## - 客机：快照只公开有效 attack_radius、不带 base_attack_radius；不传 treasures 时直接读有效值，
##   不重复叠加宝器加成（客机不本地执行规则）。
static func effective_attack_radius(unit, treasures: Dictionary = {}) -> int:
	var form := form_of(unit)
	var stored := maxi(1, int(form.get("attack_radius", DEFAULT_ATTACK_RADIUS)))
	if treasures.is_empty() or not form.has("base_attack_radius"):
		return stored
	var base := maxi(1, int(form.get("base_attack_radius", stored)))
	return base + TreasureRulesScript.attack_range_bonus(unit, treasures)


static func move_radius(effect: Dictionary = {}) -> int:
	return maxi(1, int(effect.get("move_radius", DEFAULT_MOVE_RADIUS)))


## 强化是否声明「形态期挂起独立行动额度（如三头六臂）」（缺省 true，用户 D1/N1）。
static func suspends_action_quotas(effect: Dictionary = {}) -> bool:
	return bool(effect.get("suspend_action_quotas", true))


## 强化是否声明「变回免金币」（缺省 true；定稿变回 0 金）。
static func revert_gold_is_zero(effect: Dictionary = {}) -> bool:
	var revert = effect.get("revert", {})
	if typeof(revert) != TYPE_DICTIONARY:
		return true
	return maxi(0, int((revert as Dictionary).get("gold_cost", 0))) == 0


# ---------------------------------------------------------------------------
# 单位形态字段（duck typing：只读写 BattleUnit 上的公开数据字段）
# ---------------------------------------------------------------------------

static func is_active(unit) -> bool:
	if unit == null:
		return false
	return bool(unit.get("fatian_active"))


static func form_of(unit) -> Dictionary:
	if unit == null:
		return {}
	var value = unit.get("fatian_form")
	return value if typeof(value) == TYPE_DICTIONARY else {}


static func center_of(unit) -> Vector2i:
	var form := form_of(unit)
	var raw = form.get("center", unit.pos if unit != null else Vector2i.ZERO)
	return raw if typeof(raw) == TYPE_VECTOR2I else Vector2i.ZERO


static func mult_of(unit) -> int:
	return maxi(1, int(form_of(unit).get("mult", DEFAULT_AMPLIFIER)))


## 当前形态的放大系数（用于 40 格攻击等衍生计算；非形态返回 0）。
static func active_mult(unit) -> int:
	return mult_of(unit) if is_active(unit) else 0


# ---------------------------------------------------------------------------
# 展开 / 撤层（数值-only；占格由 FatianRules / BoardState 负责）
# ---------------------------------------------------------------------------

## 展开放大层：记录底层面板/当前血、挂起独立行动额度，再把面板与当前血整数 ×mult。
## 调用前必须完成全部合法性校验（含护罩破裂、地面宝器拾取）。
static func activate(unit, effect: Dictionary = {}, treasures: Dictionary = {}) -> void:
	if unit == null:
		return
	var mult := amplifier(effect)
	var base_atk := maxi(0, int(unit.atk))
	var base_max_hp := maxi(1, int(unit.max_hp))
	var base_hp := clampi(int(unit.hp), 1, base_max_hp)
	var saved_quotas: Dictionary = {}
	if typeof(unit.action_quotas) == TYPE_DICTIONARY:
		saved_quotas = (unit.action_quotas as Dictionary).duplicate(true)
	# 攻击半径含宝器射程加成（定海神针 range_bonus +1）：base 留底供房主重算，
	# attack_radius 存展开瞬间的有效值供快照直接公开（客机不重复叠加）。
	var base_attack_r := attack_radius(effect)
	unit.fatian_form = {
		"active": true,
		"center": Vector2i(unit.pos),
		"mult": mult,
		"base_atk": base_atk,
		"base_max_hp": base_max_hp,
		"base_hp": base_hp,
		"saved_quotas": saved_quotas,
		"footprint_radius": footprint_radius(effect),
		"attack_radius": base_attack_r + TreasureRulesScript.attack_range_bonus(unit, treasures),
		"base_attack_radius": base_attack_r,
		"move_radius": move_radius(effect),
	}
	unit.fatian_active = true
	unit.atk = base_atk * mult
	unit.max_hp = base_max_hp * mult
	unit.hp = base_hp * mult
	if suspends_action_quotas(effect):
		unit.action_quotas.clear()


## 撤层：面板恢复底层原值；当前血用「回写后底层血」（不是变形前原血）；
## 恢复形态前挂起的行动额度类别。已用类别靠 has_acted/moved/attacks_made/
## action_skill_used 等本回合标记保留，不因撤层回退（D1/N1）。
static func revert(unit) -> bool:
	if not is_active(unit):
		return false
	var form := form_of(unit)
	var mult := maxi(1, int(form.get("mult", DEFAULT_AMPLIFIER)))
	var base_atk := maxi(0, int(form.get("base_atk", int(unit.atk / mult))))
	var base_max_hp := maxi(1, int(form.get("base_max_hp", ceili(float(unit.max_hp) / float(mult)))))
	var base_hp := clampi(
		int(form.get("base_hp", ceili(float(unit.hp) / float(mult)))), 1, base_max_hp
	)
	unit.atk = base_atk
	unit.max_hp = base_max_hp
	unit.hp = base_hp
	var saved = form.get("saved_quotas", {})
	unit.action_quotas = saved.duplicate(true) if typeof(saved) == TYPE_DICTIONARY else {}
	unit.fatian_active = false
	unit.fatian_form = {}
	return true


# ---------------------------------------------------------------------------
# 当前血 N10 比例回写（由 BattleUnit.take_damage / heal 调用）
# ---------------------------------------------------------------------------

## 放大层掉血 D：底层当前血 −ceil(D/5)，最低 1。
static func on_damage(unit, applied: int) -> void:
	if not is_active(unit) or applied <= 0:
		return
	var form := form_of(unit)
	var mult := maxi(1, int(form.get("mult", DEFAULT_AMPLIFIER)))
	var drop := maxi(minimum(form), ceili(float(applied) / float(mult)))
	form["base_hp"] = maxi(1, int(form.get("base_hp", 1)) - drop)
	unit.fatian_form = form


## 放大层回血 T：底层当前血 +ceil(T/5)，最低 1、最高底层 M。
static func on_heal(unit, applied: int) -> void:
	if not is_active(unit) or applied <= 0:
		return
	var form := form_of(unit)
	var mult := maxi(1, int(form.get("mult", DEFAULT_AMPLIFIER)))
	var gain := maxi(minimum(form), ceili(float(applied) / float(mult)))
	var base_max_hp := maxi(1, int(form.get("base_max_hp", 1)))
	form["base_hp"] = clampi(int(form.get("base_hp", 0)) + gain, 1, base_max_hp)
	unit.fatian_form = form


## 形态期把永久面板增益（内卷 / 负面数值 buff 预留）写进底层，再整体 ×mult。
## 只处理 hp/atk；调用方负责同步写 unit.bonuses（本函数不改 bonuses）。
static func add_panel_bonus(unit, hp_add: int, atk_add: int) -> bool:
	if not is_active(unit):
		return false
	var form := form_of(unit)
	var mult := maxi(1, int(form.get("mult", DEFAULT_AMPLIFIER)))
	var base_max_hp := maxi(1, int(form.get("base_max_hp", 1)) + hp_add)
	var base_hp := clampi(int(form.get("base_hp", 1)) + hp_add, 1, base_max_hp)
	var base_atk := maxi(0, int(form.get("base_atk", 0)) + atk_add)
	form["base_max_hp"] = base_max_hp
	form["base_hp"] = base_hp
	form["base_atk"] = base_atk
	unit.fatian_form = form
	unit.max_hp = base_max_hp * mult
	unit.hp = base_hp * mult
	unit.atk = base_atk * mult
	return true


# ---------------------------------------------------------------------------
# 通用几何（数据驱动半径；供占格 / 释放前置 / 移动绿格 / 攻击 40 格共用）
# ---------------------------------------------------------------------------

## n×n 方形（半径 r，含中心）：展开占格 = (2r+1)²，默认 3×3 = 9。
static func square_cells(center: Vector2i, radius: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var r := maxi(0, radius)
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			result.append(center + Vector2i(dx, dy))
	return result


## 内圈 C+d（切比雪夫距离恰为 radius 的一圈）：默认 8 格。
static func ring_cells(center: Vector2i, radius: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var r := maxi(0, radius)
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if maxi(absi(dx), absi(dy)) == r:
				result.append(center + Vector2i(dx, dy))
	return result


## 单位当前占格集合（中心 = pos）。非形态返回 1 格。
static func footprint_cells_for(unit) -> Array[Vector2i]:
	if not is_active(unit):
		return [Vector2i(unit.pos)] if unit != null else []
	var form := form_of(unit)
	return square_cells(
		Vector2i(form.get("center", unit.pos)),
		maxi(1, int(form.get("footprint_radius", DEFAULT_FOOTPRINT_RADIUS)))
	)


## 释放前置可踩格 = 内圈 C+d（默认 8 格）；方案乙移动绿格同样取内圈。
static func inner_ring_for(unit) -> Array[Vector2i]:
	var form := form_of(unit)
	var center := center_of(unit)
	return ring_cells(center, maxi(1, int(form.get("move_radius", DEFAULT_MOVE_RADIUS))))


## 形态攻击格 = (2R+1)² − 自身 3×3（默认 R=3 → 49−9=40）；自身 9 格不是目标也不阻挡。
## R 含宝器有效射程加成（5a）：持定海神针 R=4 → 81−9=72。
static func attack_cells_for(unit, treasures: Dictionary = {}) -> Array[Vector2i]:
	if not is_active(unit):
		return []
	var form := form_of(unit)
	var center := center_of(unit)
	var attack_r := effective_attack_radius(unit, treasures)
	var foot_r := maxi(1, int(form.get("footprint_radius", DEFAULT_FOOTPRINT_RADIUS)))
	var result: Array[Vector2i] = []
	for dy in range(-attack_r, attack_r + 1):
		for dx in range(-attack_r, attack_r + 1):
			if maxi(absi(dx), absi(dy)) <= foot_r:
				continue
			result.append(center + Vector2i(dx, dy))
	return result


## 内圈格按 row/col 确定性排序（释放前置拾取/校验共用，避免 Dictionary 顺序漂移）。
static func sorted_ring(center: Vector2i, radius: int) -> Array[Vector2i]:
	var cells := ring_cells(center, radius)
	cells.sort_custom(func(a, b) -> bool:
		if a.y != b.y:
			return a.y < b.y
		return a.x < b.x
	)
	return cells


## 坐标数组 → 公开 {col,row} 数组（快照事件用）。
static func cells_to_public(cells: Array[Vector2i]) -> Array:
	var out: Array = []
	for cell in cells:
		out.append({"col": cell.x, "row": cell.y})
	return out


## state 未必带 abilities 字段时安全取空表（拾取继承强化用）。
static func abilities_of(state) -> Dictionary:
	if state == null:
		return {}
	var value = state.get("abilities")
	return value if typeof(value) == TYPE_DICTIONARY else {}


## 公开事件入账（房主唯一权威；seq 递增，客机按事件回放）。
static func record_events(state, events: Array) -> void:
	if state == null or events.is_empty():
		return
	state.fatian_events = events.duplicate(true)
	state.fatian_seq = int(state.fatian_seq) + 1


## 目标格是否在形态攻击范围内（切比雪夫：foot_r < d <= attack_r，attack_r 含宝器加成）。
## 自身 3×3 不是目标也不阻挡（本项目无视线）。
static func in_attack_range(unit, target_pos: Vector2i, treasures: Dictionary = {}) -> bool:
	if not is_active(unit):
		return false
	var form := form_of(unit)
	var delta := target_pos - center_of(unit)
	var dist := maxi(absi(delta.x), absi(delta.y))
	var foot_r := maxi(1, int(form.get("footprint_radius", DEFAULT_FOOTPRINT_RADIUS)))
	var attack_r := effective_attack_radius(unit, treasures)
	return dist > foot_r and dist <= attack_r


## 快照捕获用的公开形态数据（无隐藏信息：放大系数/中心/底层次序/base_attack_radius 不入，
## 只入面板状态）。format 26 起 attack_radius 是有宝器加成的有效值，客机按该值算高亮/命中。
static func public_state(unit, treasures: Dictionary = {}) -> Dictionary:
	if unit == null:
		return {"active": false, "center": {"col": 0, "row": 0}, "mult": 0}
	if not is_active(unit):
		return {"active": false, "center": {"col": unit.pos.x, "row": unit.pos.y}, "mult": 0}
	var form := form_of(unit)
	var center := center_of(unit)
	return {
		"active": true,
		"center": {"col": center.x, "row": center.y},
		"mult": maxi(1, int(form.get("mult", DEFAULT_AMPLIFIER))),
		"footprint_radius": maxi(1, int(form.get("footprint_radius", DEFAULT_FOOTPRINT_RADIUS))),
		"attack_radius": effective_attack_radius(unit, treasures),
	}
