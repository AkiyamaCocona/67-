extends RefCounted

## 令牌状态印章容器（纯表现层）：把原定身术小朱印「定」的位置抽象成横向容器。
## - 单状态居中在原位；多状态按获得先后从左到右排，同获按「定」左「金」右；
## - 状态结束移除、重新获得排最右（顺序来自公开 status_seal_order 的序号）；
## - 最多 3 枚 + 省略号（为以后扩展预留），与关键词菱形列 / 沙漏 / HP/ATK 互不重叠；
## - 「金」印复用定身术朱砂圆底 + 金弧 + 白字印面，只换字与字体。
##
## 只读公开字段与配置；不读隐藏信息、不判定规则。180° 翻转只映射格位，不旋转印章文字。

const SEAL_FACE := preload("res://scripts/art/seal_face_art.gd")
const KEYWORD_STAMPS := preload("res://scripts/art/keyword_stamps.gd")

const JINGANG_ID := "monkey_enhance_jingang"
const KEY_DING := "ding"
const KEY_JIN := "jin"
const KEY_OVERFLOW := "..."
const VALID_KEYS := [KEY_DING, KEY_JIN]
const MAX_SEALS := 3

## 容器圆心高度（相对令牌边长）：与原定身小朱印完全一致。
const CENTER_Y := 0.68
## 1/2/3 枚（及省略号）时的半径与横向中心。
const R_ONE := 0.10
const R_TWO := 0.09
const R_THREE := 0.075
const R_OVERFLOW := 0.052
const X_ONE := [0.5]
const X_TWO := [0.39, 0.61]
const X_THREE := [0.37, 0.5, 0.63]
const X_OVERFLOW := [0.355, 0.455, 0.555, 0.655]

## 亮字：0.18s，0.06s 达峰、0.12s 回落；金色辉光增强 + 字放大 1.15×。
const FLASH_TOTAL := 0.18
const FLASH_PEAK := 0.06
const FLASH_SCALE := 0.15

static var _jingang_data
static var _seal_rules


## core 叶子若已落地则优先走它；未落地时用契约常量回退，编译期不依赖文件存在。
static func _jingang_script():
	if _jingang_data == null and ResourceLoader.exists("res://core/rules/jingang_rules_data.gd"):
		_jingang_data = load("res://core/rules/jingang_rules_data.gd")
	return _jingang_data


static func _seal_script():
	if _seal_rules == null and ResourceLoader.exists("res://core/rules/status_seal_rules.gd"):
		_seal_rules = load("res://core/rules/status_seal_rules.gd")
	return _seal_rules


static func has_jingang(unit) -> bool:
	if unit == null:
		return false
	var script = _jingang_script()
	if script != null and script.has_method("has_jingang"):
		return bool(script.has_jingang(unit))
	return unit.has_method("has_enhancement") and bool(unit.has_enhancement(JINGANG_ID))


## 技能栏/介绍框识别金刚不坏：优先 core 的数据判定，回退契约 id。
static func is_jingang_ability(ability: Dictionary, enhancement_id := "") -> bool:
	var script = _jingang_script()
	if script != null and script.has_method("is_jingang_ability") \
		and bool(script.is_jingang_ability(ability)):
		return true
	if enhancement_id == JINGANG_ID or str(ability.get("id", "")) == JINGANG_ID:
		return true
	return false


## unit.status_seal_order（format 24 公开）镜像；字段未落地时为空字典。
static func status_order(unit) -> Dictionary:
	if unit == null:
		return {}
	var raw: Variant = unit.get("status_seal_order")
	return raw if typeof(raw) == TYPE_DICTIONARY else {}


static func _rank(key: String) -> int:
	return 0 if key == KEY_DING else 1


## 同获（序号相同）按「定」左「金」右；序号小者在左。
static func ordered_keys(order: Dictionary) -> Array:
	var entries: Array = []
	for raw_key in order:
		var key := str(raw_key)
		if not VALID_KEYS.has(key):
			continue
		var seq := int(order[raw_key])
		if seq <= 0:
			continue
		entries.append({"key": key, "seq": seq})
	entries.sort_custom(func(a, b) -> bool:
		if int(a["seq"]) != int(b["seq"]):
			return int(a["seq"]) < int(b["seq"])
		return _rank(str(a["key"])) < _rank(str(b["key"]))
	)
	var out: Array = []
	for entry in entries:
		out.append(str(entry["key"]))
	return out


## core 的 ordered_keys(unit) 若已落地则用它；否则用公开字段同口径排序。
static func ordered_keys_for_unit(unit) -> Array:
	var script = _seal_script()
	if script != null and script.has_method("ordered_keys"):
		return script.ordered_keys(unit)
	return ordered_keys(status_order(unit))


## 视图最终要画的键：按公开顺序过滤掉已结束状态；无公开顺序时按「定」左「金」右。
static func resolved_keys(ding_active: bool, jin_active: bool, order: Dictionary) -> Array:
	var ordered: Array = ordered_keys(order)
	if ordered.is_empty():
		ordered = []
		if ding_active:
			ordered.append(KEY_DING)
		if jin_active:
			ordered.append(KEY_JIN)
	var out: Array = []
	for key in ordered:
		if key == KEY_DING and ding_active:
			out.append(key)
		elif key == KEY_JIN and jin_active:
			out.append(key)
	return out


static func visible_keys(keys: Array, include_overflow := true) -> Array:
	var out: Array = []
	for key in keys:
		if out.size() >= MAX_SEALS:
			break
		out.append(str(key))
	if include_overflow and keys.size() > MAX_SEALS:
		out.append(KEY_OVERFLOW)
	return out


static func has_overflow(keys: Array) -> bool:
	return keys.size() > MAX_SEALS


static func centers(count: int, s: float, overflow := false) -> Array:
	var xs: Array
	if overflow:
		xs = X_OVERFLOW
	elif count <= 1:
		xs = X_ONE
	elif count == 2:
		xs = X_TWO
	else:
		xs = X_THREE
	var out: Array = []
	for x in xs:
		out.append(Vector2(float(x) * s, CENTER_Y * s))
	return out


static func radius_for(count: int, s: float, overflow := false) -> float:
	if overflow:
		return R_OVERFLOW * s
	if count <= 1:
		return R_ONE * s
	if count == 2:
		return R_TWO * s
	return R_THREE * s


## 亮字包络：p=0..1 对应 0..FLASH_TOTAL；峰值在 FLASH_PEAK，末段回落。
static func flash_envelope(p: float) -> float:
	var t := clampf(p, 0.0, 1.0)
	var peak := clampf(FLASH_PEAK / FLASH_TOTAL, 0.01, 0.99)
	if t <= peak:
		return t / peak
	return (1.0 - t) / (1.0 - peak)


## 在令牌上画印章容器。ding_font 沿用徽记字体，jin 用 keyword_stamps.seal_font()。
## ding_alpha 用于定身解除淡出；jin_flash 为 0..1 的亮字进度（<0 表示不亮）。
static func draw(
	canvas: CanvasItem,
	size: Vector2,
	keys: Array,
	ding_font: Font,
	ding_alpha := 1.0,
	jin_flash := -1.0
) -> void:
	if keys.is_empty() or size.x < 8.0 or size.y < 8.0:
		return
	var s := minf(size.x, size.y)
	var overflow := has_overflow(keys)
	var shown := visible_keys(keys, overflow)
	var centers_list: Array = centers(shown.size(), s, overflow)
	var radius: float = radius_for(shown.size() - (1 if overflow else 0), s, overflow)
	var jin_font := KEYWORD_STAMPS.seal_font()
	var glow := 0.0
	var glyph_scale := 1.0
	if jin_flash >= 0.0:
		var env := flash_envelope(jin_flash)
		glow = env
		glyph_scale = 1.0 + FLASH_SCALE * env
	for i in shown.size():
		var key := str(shown[i])
		if i >= centers_list.size():
			break
		var center: Vector2 = centers_list[i]
		if key == KEY_DING:
			SEAL_FACE.draw(canvas, center, radius, ding_font, "定", ding_alpha)
		elif key == KEY_JIN:
			SEAL_FACE.draw(
				canvas, center, radius, jin_font, "金", 1.0, glyph_scale, glow
			)
		elif key == KEY_OVERFLOW:
			SEAL_FACE.draw(canvas, center, radius, jin_font, "…", 0.88)
		else:
			# 以后扩展的状态印章：未知 key 仍占一个槽位，画占位印面。
			SEAL_FACE.draw(canvas, center, radius, jin_font, "印", 0.88)
