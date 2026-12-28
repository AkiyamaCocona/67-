extends RefCounted

## 令牌上的关键词印章：朱砂菱形印 + 正立单字，贴在令牌左右两列边缘。
## 只负责排布与绘制，不读规则、不读配置、不处理输入。
##
## 关键词 id → 单字的映射属于表现层（与 piece_emblems.gd 的 motif 映射同层）：
## 未知关键词不画，层数为 0 的不画；
## 带数值词条（荆棘 / 减伤）数值 > 1 时在汉字右上方画上标数字。
## 2026-12-18：红框旋转 45° 成菱形（手盖小倾斜保留在菱形上），汉字/上标保持正立居中；
## 汉字字号再放大、允许汉字探出菱形；红框边长 0.16→0.176→0.1936（连续两次 +10%），
## 两列外移并重新分配起点/行距，印章占满令牌周边，红框可压金框线或少量探出。
## 汉字/上标随边长按同一比例放大，仍要求清晰可辨、不盖住 HP/ATK 数字与召唤失调沙漏
## （HP/ATK 徽记绘制在印章上层，红框压到徽记底图不遮数字）。
## 2026-12-18 沙漏自适应：有召唤失调沙漏时最多 4 枚（左 3 右 1，右格画省略号）；
## 无沙漏时最多 5 枚（左 3 右 2，右下格画省略号）。沙漏开启时右列单印保持在 0.42s
## 避开沙漏；无沙漏时右列两印上移到 0.27 / 0.525s，拉开且远离 HP 数字区。
## 商店宽卡、英雄圆牌、三合动画暂不画印章（后续再做）。

## 固定顺序：无沙漏最多 5 枚（左 3 右 2）；有沙漏最多 4 枚（左 3 右 1）；再多交给介绍框。
## 2026-12-28：新通用关键词「反击」counterattack 插在减伤与先攻之间（第 8 项）；风怒 windfury 单字由「怒」改为「风」；
## 单字用「反」；8 项单字 = 盾/嘲/风/吸/棘/减/反/先唯一（「棘」属荆棘 thorns、「反」属反击 counterattack，两枚同时出现可区分）；无参数、不带数值上标。
const ORDER := [
	"divine_shield", "taunt", "windfury", "lifesteal", "thorns", "damage_cut",
	"counterattack", "first_strike",
]
const GLYPHS := {
	"divine_shield": "盾",
	"taunt": "嘲",
	"windfury": "风",
	"lifesteal": "吸",
	"thorns": "棘",
	"damage_cut": "减",
	"counterattack": "反",
	"first_strike": "先",
}
## 带数值的词条：数值 > 1 时在汉字右上方缀上标数字（荆棘 = 层数，减伤 = 星级数值 2/4/6）。
const VALUE_KEYWORDS := ["thorns", "damage_cut"]
## 每列容量：左列 3、右列 2（右列下缘避开 HP/ATK 数字；徽记底图绘制在印章上层）。
const COLUMN_CAPACITY := [3, 2]
const MAX_STAMPS := 5
## 有召唤失调沙漏时右列只留 1 格（右上角让给沙漏），上限随之降为 4。
const SICK_MAX_STAMPS := 4
## 超过上限时对应右列格画成竖排省略号（同款印面 + 三个点）：
## 有沙漏 = 右列第 1 格（index 3），无沙漏 = 右列第 2 格（index 4 / MAX_STAMPS-1）。
const OVERFLOW_DOT_OFFSETS := [-0.20, 0.0, 0.20]
const OVERFLOW_DOT_RADIUS := 0.085
## 菱形的正方形边长（相对令牌边长 s）：旋转 45° 后对角线 = 边长 × √2 ≈ 0.2738s。
## 2026-12-18 由 0.176 再放大到 0.1936（+10%），半对角线约 0.137s；
## 左列菱形左缘 0.018s、右列右缘 0.982s，仍在令牌内，红框可压金框线/少量探出描边带。
const STAMP_SIZE := 0.1936
## 菱形旋转角（45°）；每枚再叠加手盖印的轻微倾斜 TILTS（菱形转，汉字/上标不转）。
const DIAMOND_ANGLE := PI * 0.25
## 汉字字号 = 菱形边长 × GLYPH_SCALE：菱形边长 0.176→0.1936（+10%）后把比例 1.40→1.273，
## 使汉字像素大小基本不变（0.1936×1.273≈0.2464s，与旧 0.176×1.4 相同），
## 避免行距缩小后汉字互压、也避免上标探出令牌右缘。单字与带数值词条共用同一字号。
const GLYPH_SCALE := 1.273
## 上标数字字号 = 汉字字号 × VALUE_SCALE：作为上标明显小于汉字。
const VALUE_SCALE := 0.60
## 汉字居中于菱形（带数值与单字同一居中基准）。
const GLYPH_SHIFT_VALUE := Vector2.ZERO
## 上标数字相对汉字中心的偏移（右上角；单位：汉字字号）：
## 紧贴汉字右上角、落在汉字上半部（可轻微叠在字角上），数字顶部与汉字顶缘齐平或略低，
## 避免飘得过高、看起来像上一枚印章的下标，同时不压同列上一枚印章与令牌边界。
const VALUE_OFFSET := Vector2(0.45, -0.20)
## 两位数值（荆棘 10–99）时上标字号再缩小一点，避免顶出令牌右缘。
const MULTI_DIGIT_SCALE := 0.82
## 描边粗细相对各自字号：深墨描边保证字探出菱形后仍与牌面/红框分得开。
const GLYPH_OUTLINE_SCALE := 0.075
const VALUE_OUTLINE_SCALE := 0.15
const MAX_OUTLINE := 2
const MIN_GLYPH_FONT := 9
const MIN_VALUE_FONT := 7
## 左右两列的中心 x：继续向外移并左右对称（0.155 / 0.845，上一版 0.165 / 0.835）。
## 菱形左右尖角约 0.018s / 0.982s，贴近/略探入令牌描边带（不再要求收在金框 0.02..0.98 内）；
## 汉字外缘约 0.042 / 0.958 仍收在金框内，右列上标（含描边）右缘约 0.994s 仍在令牌内但可探出金框。
const COLUMN_X := [0.155, 0.845]
## 列起点 y 与行距按列重新分配：左列从 0.135s 起 3 枚、行距 0.25s（中心 0.135 / 0.385 / 0.635；
## 顶菱形探出金框上沿约 0.017s，底菱形下尖 0.757s 轻压 ATK 徽记底图，
## 数字区 0.79s 以上不被汉字/上标盖住）。
## 无沙漏时右列从 0.27s 起 2 枚、行距 0.255s（中心 0.27 / 0.525，继续上移远离 HP 数字区）；
## 有沙漏时右列单印单独用 SICK_RIGHT_START_Y = 0.42s，保持避开沙漏（本次不动）。
const COLUMN_START_Y := [0.135, 0.27]
const SICK_RIGHT_START_Y := 0.42
## 每列独立行距：左列 0.25s、右列 0.255s。
## 新菱形对角线约 0.2738s 已大于两列行距，相邻红框会纵向交叠，但汉字/上标仍保持净空。
const STAMP_PITCH := [0.25, 0.255]
## 手盖印的固定倾斜角：只作用在菱形框上，按下标取，同一棋子每帧一致，不用随机数。
const TILTS := [-0.055, 0.045, -0.030, 0.060, -0.045, 0.035]

static var _seal_font: SystemFont


## 楷体优先、系统字体兜底；印章里的单字都是中文。
static func seal_font() -> SystemFont:
	if _seal_font == null:
		_seal_font = SystemFont.new()
		_seal_font.font_names = PackedStringArray([
			"KaiTi", "STKaiti", "楷体",
			"Microsoft YaHei UI", "Microsoft YaHei",
			"Noto Sans CJK SC",
		])
		_seal_font.font_weight = 700
		_seal_font.allow_system_fallback = true
	return _seal_font


## 当前模式可显示的印章上限：有沙漏 4（左 3 右 1）、无沙漏 5（左 3 右 2）。
static func max_stamps(sick := false) -> int:
	return SICK_MAX_STAMPS if sick else MAX_STAMPS


## 省略号所在槽位：有沙漏占右列第 1 格（index 3），无沙漏占右列底格（index 4）。
static func overflow_slot(sick := false) -> int:
	return int(COLUMN_CAPACITY[0]) if sick else MAX_STAMPS - 1


## 拥有的关键词数量超过当前模式印章槽位：右列对应格画竖排省略号，表示还有更多。
static func has_overflow(keywords: Dictionary, sick := false) -> bool:
	if typeof(keywords) != TYPE_DICTIONARY:
		return false
	var count := 0
	for key in keywords:
		if int(keywords[key]) > 0:
			count += 1
			if count > max_stamps(sick):
				return true
	return false


## 实际会画出来的关键词：按获得顺序只留最近若干枚（有省略号时少留 1 枚），
## 再按固定顺序排位（同一词条永远在同一个印章槽，不会随获得顺序乱跳）。
## 获得顺序 = 字典插入顺序（固有词条最先，后来获得/重新获得的追加在后）。
static func visible_keywords(keywords: Dictionary, sick := false) -> Array:
	if typeof(keywords) != TYPE_DICTIONARY:
		return []
	var acquired: Array = []
	for key in keywords:
		if int(keywords[key]) <= 0:
			continue
		acquired.append(str(key))
	var slots := max_stamps(sick) - (1 if has_overflow(keywords, sick) else 0)
	var recent: Array = acquired.slice(maxi(0, acquired.size() - slots))
	var result: Array = []
	for keyword_id in ORDER:
		if recent.has(keyword_id):
			result.append(keyword_id)
	return result


## 第 index 枚印章的槽位（列, 行）：先填左列 3 枚，再填右列 2 枚。
static func stamp_slot(index: int) -> Vector2i:
	var safe := clampi(index, 0, MAX_STAMPS - 1)
	if safe < int(COLUMN_CAPACITY[0]):
		return Vector2i(0, safe)
	return Vector2i(1, safe - int(COLUMN_CAPACITY[0]))


## 第 index 枚印章的中心（视图本地坐标；sick=true 时右列单印停在 0.42s 避开沙漏）。
static func stamp_center(rect: Rect2, s: float, index: int, sick := false) -> Vector2:
	var slot := stamp_slot(index)
	var start_y := float(COLUMN_START_Y[slot.x])
	if sick and slot.x == 1:
		start_y = SICK_RIGHT_START_Y
	return rect.position + Vector2(
		float(COLUMN_X[slot.x]) * s,
		(start_y + float(STAMP_PITCH[slot.x]) * float(slot.y)) * s
	)


## 第 index 枚印章的菱形 AABB（视图本地坐标；含手盖倾斜的微小外扩）。
static func stamp_rect(rect: Rect2, s: float, index: int, sick := false) -> Rect2:
	var corners := stamp_corners(rect, s, index, sick)
	var result := Rect2(corners[0], Vector2.ZERO)
	for i in range(1, corners.size()):
		result = result.expand(corners[i])
	return result


## 第 index 枚菱形印面的四个顶点（正方形旋转 45° + 手盖小倾斜；视图本地坐标）。
static func stamp_corners(rect: Rect2, s: float, index: int, sick := false) -> PackedVector2Array:
	var center := stamp_center(rect, s, index, sick)
	var half := STAMP_SIZE * s * 0.5
	var angle := stamp_angle(index)
	var axis_x := Vector2(cos(angle), sin(angle)) * half
	var axis_y := Vector2(-sin(angle), cos(angle)) * half
	return PackedVector2Array([
		center + axis_x + axis_y,
		center - axis_x + axis_y,
		center - axis_x - axis_y,
		center + axis_x - axis_y,
	])


static func stamp_tilt(index: int) -> float:
	return float(TILTS[index % TILTS.size()])


## 印面实际旋转角：菱形 45° + 手盖小倾斜（仅菱形框；汉字/上标保持正立）。
static func stamp_angle(index: int) -> float:
	return DIAMOND_ANGLE + stamp_tilt(index)


## 该关键词在给定层数/数值下是否在汉字右上方缀上标数字。
static func shows_value(keyword_id: String, stacks: int) -> bool:
	return VALUE_KEYWORDS.has(keyword_id) and stacks > 1


## 汉字字号（像素）。单字与带数值词条同一口径；允许超出红框。
static func glyph_font_size(side: float) -> int:
	return maxi(MIN_GLYPH_FONT, int(round(side * GLYPH_SCALE)))


## 上标数字字号（像素）：明显小于汉字。
static func value_font_size(side: float) -> int:
	return maxi(MIN_VALUE_FONT, int(round(float(glyph_font_size(side)) * VALUE_SCALE)))


## 汉字中心相对印面中心的偏移（未倾斜的印面本地坐标）：单字与带数值一律居中。
static func glyph_anchor(has_value: bool, side: float) -> Vector2:
	if not has_value or GLYPH_SHIFT_VALUE == Vector2.ZERO:
		return Vector2.ZERO
	return GLYPH_SHIFT_VALUE * float(glyph_font_size(side))


## 上标数字中心相对印面中心的偏移：挂在汉字右上方（紧贴字角）。
static func value_anchor(side: float) -> Vector2:
	return (GLYPH_SHIFT_VALUE + VALUE_OFFSET) * float(glyph_font_size(side))


## 汉字墨迹外接方形（视图本地坐标，不含手盖倾斜的微小外扩）：用于边界/防碰撞测试。
static func glyph_rect(rect: Rect2, s: float, index: int, has_value: bool, sick := false) -> Rect2:
	var side := STAMP_SIZE * s
	var font_size := float(glyph_font_size(side))
	var ink := Vector2(font_size * 0.92, font_size * 0.90)
	return Rect2(
		stamp_center(rect, s, index, sick) + glyph_anchor(has_value, side) - ink * 0.5,
		ink
	)


## 上标数字墨迹外接方形（视图本地坐标，不含手盖倾斜的微小外扩）。
static func value_rect(rect: Rect2, s: float, index: int, sick := false) -> Rect2:
	var side := STAMP_SIZE * s
	var font_size := float(value_font_size(side))
	var ink := Vector2(font_size * 0.52, font_size * 0.72)
	return Rect2(
		stamp_center(rect, s, index, sick) + value_anchor(side) - ink * 0.5,
		ink
	)


static func _outline_size(font_size: int, scale: float) -> int:
	return clampi(int(round(float(font_size) * scale)), 1, MAX_OUTLINE)


## 在令牌上画关键词印章。keywords 是 id → 层数/数值（荆棘 = 层数，减伤 = 数值）。
## sick=true（右上角有召唤失调沙漏）时最多 4 印、省略号在右列第 1 格。
static func draw(
	canvas: CanvasItem,
	rect: Rect2,
	s: float,
	keywords: Dictionary,
	pal: Dictionary,
	sick := false
) -> void:
	if s < 36.0:
		return
	var shown := visible_keywords(keywords, sick)
	var overflow := has_overflow(keywords, sick)
	if shown.is_empty() and not overflow:
		return
	var font := seal_font()
	for i in shown.size():
		var keyword_id: String = shown[i]
		_draw_stamp(
			canvas, rect, s, i, keyword_id,
			int(keywords.get(keyword_id, 1)), pal, font, sick
		)
	# 省略号按模式占右列对应格，与字印同一印面。
	if overflow:
		_draw_overflow_stamp(canvas, rect, s, overflow_slot(sick), pal, sick)


## 竖向单列关键词印章（法天象地 3×3 左上角用，origin 为第一枚中心）：
## 按固定 ORDER 顺序、等距向下堆叠；不改普通令牌两列布局；最多 8 枚（固定顺序全集）。
## 180° 翻转只由调用方翻格位，本函数不旋转印章文字。
static func draw_column(
	canvas: CanvasItem, origin: Vector2, s: float,
	keywords: Dictionary, pal: Dictionary
) -> void:
	if s < 36.0 or typeof(keywords) != TYPE_DICTIONARY:
		return
	var ids := column_keyword_ids(keywords)
	if ids.is_empty():
		return
	var font := seal_font()
	var centers := column_centers(origin, s, ids.size())
	for i in ids.size():
		var keyword_id: String = ids[i]
		_draw_stamp_at(
			canvas, centers[i], s, i, keyword_id,
			int(keywords.get(keyword_id, 1)), pal, font
		)


## 竖排可见关键词 id：沿用 ORDER 固定顺序，全量展示（3×3 高度容得下 8 枚）。
static func column_keyword_ids(keywords: Dictionary) -> Array:
	var ids: Array = []
	if typeof(keywords) != TYPE_DICTIONARY:
		return ids
	for keyword_id in ORDER:
		if int(keywords.get(keyword_id, 0)) > 0:
			ids.append(str(keyword_id))
	return ids


## 竖排第 i 枚中心（origin 为第一枚中心）；行距固定，纯几何、供测试断言。
static func column_centers(origin: Vector2, s: float, count: int) -> Array:
	var out: Array = []
	var pitch := s * (STAMP_PITCH[0] + 0.01)
	for i in range(maxi(0, count)):
		out.append(origin + Vector2(0.0, pitch * float(i)))
	return out


static func _draw_stamp(
	canvas: CanvasItem,
	rect: Rect2,
	s: float,
	index: int,
	keyword_id: String,
	stacks: int,
	pal: Dictionary,
	font: Font,
	sick := false
) -> void:
	_draw_stamp_at(canvas, stamp_center(rect, s, index, sick), s, index, keyword_id, stacks, pal, font)


## 与 _draw_stamp 同一印面，但直接给定中心（法天象地 3×3 左上角竖排用）。
static func _draw_stamp_at(
	canvas: CanvasItem,
	center: Vector2,
	s: float,
	index: int,
	keyword_id: String,
	stacks: int,
	pal: Dictionary,
	font: Font
) -> void:
	var side := STAMP_SIZE * s
	# 红框（含内圈金线/描边/投影）整体旋转成菱形 + 手盖小倾斜。
	canvas.draw_set_transform(center, stamp_angle(index), Vector2.ONE)
	_draw_seal_face(canvas, side, pal)
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 汉字与上标保持正立，居中在菱形框上（不随菱形旋转）。
	var glyph := str(GLYPHS.get(keyword_id, "印"))
	var value_shown := shows_value(keyword_id, stacks)
	var glyph_size := glyph_font_size(side)
	_draw_centered_glyph(
		canvas, font, glyph, center + glyph_anchor(value_shown, side), glyph_size,
		Color(pal["paper"], 0.98), Color(pal["ink"], 0.82),
		_outline_size(glyph_size, GLYPH_OUTLINE_SCALE)
	)
	if value_shown:
		var value_text := str(mini(stacks, 99))
		var digit_size := value_font_size(side)
		if value_text.length() > 1:
			digit_size = maxi(
				MIN_VALUE_FONT, int(round(float(digit_size) * MULTI_DIGIT_SCALE))
			)
		_draw_centered_glyph(
			canvas, font, value_text, center + value_anchor(side), digit_size,
			Color(pal["paper"], 0.98), Color(pal["ink"], 0.88),
			_outline_size(digit_size, VALUE_OUTLINE_SCALE)
		)


## 竖排省略号：与关键词印章共用印面，只把单字换成三个竖排纸白圆点。
static func _draw_overflow_stamp(
	canvas: CanvasItem,
	rect: Rect2,
	s: float,
	index: int,
	pal: Dictionary,
	sick := false
) -> void:
	var center := stamp_center(rect, s, index, sick)
	var side := STAMP_SIZE * s
	canvas.draw_set_transform(center, stamp_angle(index), Vector2.ONE)
	_draw_seal_face(canvas, side, pal)
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for offset in OVERFLOW_DOT_OFFSETS:
		canvas.draw_circle(
			center + Vector2(0.0, float(offset) * side),
			side * OVERFLOW_DOT_RADIUS,
			Color(pal["paper"], 0.96)
		)


## 印面：投影 + 朱砂底 + 墨线压边 + 内侧淡金线。字印与省略号共用。
static func _draw_seal_face(canvas: CanvasItem, side: float, pal: Dictionary) -> void:
	var half := side * 0.5
	var square := Rect2(-half, -half, side, side)
	var corner := maxi(2, int(side * 0.22))

	# 印泥晕 + 投影：让印章像盖在牌面上，而不是贴一张纯色方块。
	var shadow := Rect2(square.position + Vector2(side * 0.035, side * 0.045), square.size)
	canvas.draw_style_box(_box(Color(0.05, 0.02, 0.01, 0.28), corner), shadow)

	canvas.draw_style_box(
		_box(Color(pal["seal"], 0.94), corner,
			Color(pal["ink"], 0.55), maxi(1, int(round(side * 0.05)))),
		square
	)
	canvas.draw_style_box(
		_box(Color(0, 0, 0, 0), maxi(1, int(side * 0.12)),
			Color(pal["gold_light"], 0.30), maxi(1, int(round(side * 0.025)))),
		square.grow(-side * 0.10)
	)


## 以 offset 为中心画一个字：水平居中、按 ascent/descent 垂直居中。
## 不按红框宽度缩小：允许笔画探出朱砂印面，优先保证棋盘可读。
static func _draw_centered_glyph(
	canvas: CanvasItem,
	font: Font,
	text: String,
	offset: Vector2,
	font_size: int,
	color: Color,
	outline: Color,
	outline_size: int
) -> void:
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var baseline := offset + Vector2(
		-text_size.x * 0.5,
		(font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
	)
	canvas.draw_string_outline(
		font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size,
		outline_size, outline
	)
	canvas.draw_string(
		font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color
	)


static func _box(
	bg: Color,
	radius: int,
	border := Color(0, 0, 0, 0),
	border_width := 0
) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.border_width_left = border_width
	box.border_width_top = border_width
	box.border_width_right = border_width
	box.border_width_bottom = border_width
	box.corner_radius_top_left = radius
	box.corner_radius_top_right = radius
	box.corner_radius_bottom_left = radius
	box.corner_radius_bottom_right = radius
	box.anti_aliasing = true
	box.anti_aliasing_size = 1.0
	return box
