extends RefCounted

## 棋子介绍框的纯几何：框尺寸、内容排布与屏幕内落点。
## 不建节点、不读配置；文字尺寸全部交给传入的 Font 测量，便于 headless 单测。

const WIDTH := 296.0
const MIN_WIDTH := 250.0
const MAX_WIDTH := 400.0
const PAD := 14.0
## 立绘整体到框边的左/上内边距，小于文字侧的 PAD(14)。用户反馈「整体往右
## 移动一点点」后由 4 提到 8（左缘右移 4px、右缘右移 8px），图片尺寸不变，
## 面板宽度保持不变。
const ART_INSET := 8.0
## 普通棋子预览令牌（金框）边长；英雄紧凑布局也用同一尺寸保持一致。
const PREVIEW := 120.0
## 普通棋子的「立绘舞台」边长：介绍框大图可溢出座位边框，但不越过舞台矩形。
## 舞台:令牌 = 180:120 = 1.5，与原 144:96 = 1.5 同比例，二者同步等比放大。
const STAGE := 180.0
## 舞台右缘到姓名列的距离：配合 ART_INSET 右移由 6 收到 4，给整体右移让位（原 14）。
const PREVIEW_GAP := 4.0
const HEADER_EXTRA := 10.0
const CHIP_H := 26.0
const CHIP_GAP := 6.0
const SECTION_GAP := 10.0
const TITLE_H := 18.0
const TITLE_TO_TEXT := 8.0
const MARGIN := 10.0
const GAP := 12.0
const TAIL_INSET := 12.0
## 稀有度行 / 星级行的中文标签与几何常量（沿用「稀有度」硬编码文案写法）。
const RARITY_LABEL := "稀有度"
const STAR_LABEL := "星级"
const LABEL_INSET := 4.0
const LABEL_GAP := 8.0


static func scale_for(ui: float) -> float:
	return clampf(ui, 0.72, 2.2)


static func name_font_size(s: float) -> int:
	return maxi(13, int(round(22.0 * s)))


## 长名字按档缩字号，直到整段落在 max_w 内（下限 meta 字号仍放不下时由
## 绘制端 max_width 兜底裁切）。只缩字号、不挪列、不加宽面板，避开右上「鉴」朱印。
static func fit_name_font(font: Font, text: String, max_w: float, s: float) -> int:
	var size := name_font_size(s)
	var floor_size := meta_font_size(s)
	while size > floor_size \
		and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > max_w:
		size -= 1
	return size


static func meta_font_size(s: float) -> int:
	return maxi(9, int(round(12.0 * s)))


static func chip_label_size(s: float) -> int:
	return maxi(8, int(round(10.5 * s)))


static func chip_value_size(s: float) -> int:
	return maxi(9, int(round(12.5 * s)))


static func title_font_size(s: float) -> int:
	return maxi(9, int(round(12.5 * s)))


const TRAIT_FONT_SCALE := 15.0


static func body_font_size(s: float) -> int:
	return maxi(9, int(round(12.0 * s)))


## 词条行（圣盾、嘲讽、减伤 4 等）单独放大：原与正文同为 12*s，棋盘/介绍框难辨；
## 仅动词条行，其它正文/技能描述字号不变。
static func trait_font_size(s: float) -> int:
	return maxi(11, int(round(TRAIT_FONT_SCALE * s)))


## 组合整个介绍框的尺寸与内部基线位置。anchor/screen 为同一坐标系（全局坐标）。
static func compute(
	font: Font,
	info: Dictionary,
	anchor: Rect2,
	screen: Vector2,
	ui: float
) -> Dictionary:
	var s := scale_for(ui)
	# 面板宽度恢复原公式：不随图片内容加宽。
	var available_w := maxf(MIN_WIDTH, screen.x - MARGIN * s * 2.0)
	var width := clampf(WIDTH * s, MIN_WIDTH, minf(MAX_WIDTH, available_w))
	var pad := PAD * s
	var inner_w := maxf(1.0, width - pad * 2.0)
	var body := body_font_size(s)
	var is_hero := bool(info.get("is_hero", false))
	var meta_size := meta_font_size(s)

	# 稀有度 / 星级两行共用一个固定标签列宽（取两标签实测较宽者）：星级标签与
	# 「稀有度」同列同字号，星星起点对齐稀有度菱形列，多 ui 下不顶标签、不越界。
	var rarity_label_w := font.get_string_size(
		RARITY_LABEL, HORIZONTAL_ALIGNMENT_LEFT, -1, meta_size
	).x
	var star_label_w := font.get_string_size(
		STAR_LABEL, HORIZONTAL_ALIGNMENT_LEFT, -1, meta_size
	).x
	var label_col_w := maxf(maxf(1.0, rarity_label_w), maxf(1.0, star_label_w))
	var star_radius := 4.6 * s
	var star_gap := star_radius * 2.6
	# 行内容预留宽（从姓名列左缘起算）：左缩进 + 标签列 + 间隔 + 较宽一行
	# （稀有度 5 枚菱形 = 4×8.4s+3.4s；星级最宽 3 颗星 = 2×star_gap+star_radius）。
	var rarity_row_extent := 8.4 * s * 4.0 + 3.4 * s
	var star_row_extent := star_gap * 2.0 + star_radius
	var rows_reserve := LABEL_INSET * s + label_col_w + LABEL_GAP * s \
		+ maxf(rarity_row_extent, star_row_extent)
	if is_hero:
		# 英雄紧凑布局舞台较短、分隔线紧跟舞台下沿：沿用原文字预留宽，
		# 避免高 ui 下过度缩图把分隔线抬到星级行上方；星星横向仍有余量。
		rows_reserve = label_col_w + 32.2 * s

	# 图片统一缩放：正常 ui 等于 s；面板宽度不变，高 ui 下按右侧文字的实测
	# 宽度收缩图片，避免挤掉姓名/稀有度或溢出面板（只缩图片，不加宽面板）。
	var art_scale := s
	var name_w := font.get_string_size(
		str(info.get("name", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, name_font_size(s)
	).x
	var text_w := maxf(name_w, rows_reserve)
	var max_stage := width - pad - ART_INSET * s - PREVIEW_GAP * s - text_w - 2.0 * s
	if STAGE * art_scale > max_stage:
		art_scale = maxf(0.5, max_stage / STAGE)
	var stage_s := STAGE * art_scale
	var preview_size := Vector2(PREVIEW * art_scale, PREVIEW * art_scale)
	var art_origin := Vector2(ART_INSET * art_scale, ART_INSET * art_scale)

	var preview: Rect2
	var stage: Rect2
	if is_hero:
		# 英雄保持紧凑结构（舞台 = 预览座位、不走外部人物大图），但令牌金框
		# 随 PREVIEW 常量一并放大，与普通棋子的金框观感一致。
		preview = Rect2(art_origin, preview_size)
		stage = preview
	else:
		stage = Rect2(art_origin, Vector2(stage_s, stage_s))
		preview = Rect2(
			stage.position + (stage.size - preview_size) * 0.5,
			preview_size
		)
	var name_pos := Vector2(stage.end.x + PREVIEW_GAP * art_scale, pad + 26.0 * s)
	var meta_pos := Vector2(name_pos.x, pad + 50.0 * s)
	# 稀有度行：普通棋子先写「稀有度」标签，菱形点排在标签之后，远离左侧大图；
	# 英雄没有标签，保持原来的「英」字朱印位置。
	var rarity_size := meta_size
	var rarity_anchor := Vector2(name_pos.x + LABEL_INSET * s, pad + 73.0 * s)
	var rarity_label_pos := rarity_anchor
	var rarity_center := rarity_anchor
	# 标签列之后的固定内容列起点：菱形首枚中心 / 首颗星中心都对齐这里。
	var row_content_x := rarity_anchor.x + label_col_w + LABEL_GAP * s
	if not is_hero:
		rarity_label_pos = Vector2(
			rarity_anchor.x,
			rarity_anchor.y \
				+ (font.get_ascent(rarity_size) - font.get_descent(rarity_size)) * 0.5
		)
		rarity_center = Vector2(
			row_content_x + 8.4 * s * 2.0,
			rarity_anchor.y
		)
	var seal := Rect2(
		Vector2(width - pad - 20.0 * s, pad),
		Vector2(20.0 * s, 20.0 * s)
	)
	# 名字可用宽度：留出与右上「鉴」朱印的固定间距；长名按档缩字号后仍不压朱印。
	# 不挪名字列、不加宽面板，仅限制文字横向范围（与舞台左缘一起右移/左让）。
	var name_max_w := maxf(1.0, seal.position.x - name_pos.x - 6.0 * s)
	var name_size := fit_name_font(font, str(info.get("name", "")), name_max_w, s)

	# 三合一星级行：紧跟稀有度行下方，整组排在姓名列（舞台右缘之外），
	# 避免被普通棋子的 full.png 大图压住。左侧「星级」标签与「稀有度」标签同列、
	# 同字号墨色；星星排在标签右侧、首颗中心对齐稀有度菱形列。1–3 颗小金星，
	# 普通棋子与英雄都显示。
	var star_count := clampi(int(info.get("star", 1)), 1, 3)
	var star_row_y := rarity_anchor.y + 19.0 * s
	var star_label_pos := Vector2(
		rarity_anchor.x,
		star_row_y \
			+ (font.get_ascent(rarity_size) - font.get_descent(rarity_size)) * 0.5
	)
	var star_pos := Vector2(row_content_x, star_row_y)

	var divider := stage.end.y + HEADER_EXTRA * s
	var transform_line := str(info.get("transform_line", ""))
	var has_transform := transform_line != ""
	var transform_top := divider + SECTION_GAP * s
	var transform_h := 0.0
	var transform_extra := 0.0
	if has_transform:
		var transform_measured := font.get_multiline_string_size(
			transform_line, HORIZONTAL_ALIGNMENT_LEFT, inner_w, body
		)
		transform_h = maxf(float(body) + 2.0 * s, transform_measured.y)
		transform_extra = transform_h + SECTION_GAP * s
	# 保护罩（画地为牢）：与七十二变行同一级文本区，可同时出现并自动换行。
	var shield_line := str(info.get("shield_line", ""))
	var has_shield := shield_line != ""
	var shield_top := divider + transform_extra + SECTION_GAP * s
	var shield_h := 0.0
	var shield_extra := 0.0
	if has_shield:
		var shield_measured := font.get_multiline_string_size(
			shield_line, HORIZONTAL_ALIGNMENT_LEFT, inner_w, body
		)
		shield_h = maxf(float(body) + 2.0 * s, shield_measured.y)
		shield_extra = shield_h + SECTION_GAP * s
	# 纯被动强化（三头六臂等）：与七十二变/护罩同级文本区，可同时出现并自动换行。
	# 定身术与被动行共用同一文本区（piece_info_art 只按 passive_text 绘制），
	# 但单独保留 immobilize_text 键供测试/查询；顺序：七十二变 → 护罩 → 被动 → 定身。
	var immobilize_line := str(info.get("immobilize_line", ""))
	var haomao_line := str(info.get("haomao_line", ""))
	var fatian_line := str(info.get("fatian_line", ""))
	var shenwai_line := str(info.get("shenwai_line", ""))
	var passive_line := str(info.get("passive_line", ""))
	if immobilize_line != "":
		passive_line = passive_line + ("；" if passive_line != "" else "") + immobilize_line
	if haomao_line != "":
		passive_line = passive_line + ("；" if passive_line != "" else "") + haomao_line
	if fatian_line != "":
		passive_line = passive_line + ("；" if passive_line != "" else "") + fatian_line
	if shenwai_line != "":
		passive_line = passive_line + ("；" if passive_line != "" else "") + shenwai_line
	var has_passive := passive_line != ""
	var passive_top := divider + transform_extra + shield_extra + SECTION_GAP * s
	var passive_h := 0.0
	var passive_extra := 0.0
	if has_passive:
		var passive_measured := font.get_multiline_string_size(
			passive_line, HORIZONTAL_ALIGNMENT_LEFT, inner_w, body
		)
		passive_h = maxf(float(body) + 2.0 * s, passive_measured.y)
		passive_extra = passive_h + SECTION_GAP * s
	var chip_top := divider + transform_extra + shield_extra + passive_extra + SECTION_GAP * s
	var col_gap := CHIP_GAP * s
	var col_w := maxf(1.0, (width - pad * 2.0 - col_gap) * 0.5)
	var rows_data: Array = info.get("stat_rows", [])
	var chips: Array = []
	for i in rows_data.size():
		var entry: Dictionary = rows_data[i]
		var row := i / 2
		var col := i % 2
		var chip_rect := Rect2(
			Vector2(
				pad + float(col) * (col_w + col_gap),
				chip_top + float(row) * (CHIP_H + CHIP_GAP) * s
			),
			Vector2(col_w, CHIP_H * s)
		)
		chips.append({
			"label": str(entry.get("label", "")),
			"value": str(entry.get("value", "")),
			"rect": chip_rect,
			"gold": bool(entry.get("gold", false)),
		})
	var row_count := int(ceil(float(rows_data.size()) / 2.0))
	var chips_bottom := chip_top
	if row_count > 0:
		chips_bottom = chip_top \
			+ float(row_count) * (CHIP_H + CHIP_GAP) * s - CHIP_GAP * s

	var skill_divider := chips_bottom + SECTION_GAP * s
	var skill_title_y := skill_divider + TITLE_H * s
	var desc_top := skill_title_y + TITLE_TO_TEXT * s
	var desc_text := str(info.get("skill_desc", "暂无"))
	var desc_measured := font.get_multiline_string_size(
		desc_text, HORIZONTAL_ALIGNMENT_LEFT, inner_w, body
	)
	var desc_h := maxf(float(body) + 2.0 * s, desc_measured.y)
	var cursor_y := desc_top + desc_h

	var trait_rows: Array = info.get("trait_rows", [])
	var has_traits := not trait_rows.is_empty()
	var trait_divider := 0.0
	var trait_title_y := 0.0
	var trait_top := 0.0
	var trait_text := ""
	var trait_h := 0.0
	if has_traits:
		trait_divider = cursor_y + SECTION_GAP * s
		trait_title_y = trait_divider + TITLE_H * s
		trait_top = trait_title_y + TITLE_TO_TEXT * s
		for row in trait_rows:
			if trait_text != "":
				trait_text += "、"
			trait_text += str(row.get("name", ""))
		var trait_font := trait_font_size(s)
		var trait_measured := font.get_multiline_string_size(
			trait_text, HORIZONTAL_ALIGNMENT_LEFT, inner_w, trait_font
		)
		trait_h = maxf(float(trait_font) + 2.0 * s, trait_measured.y)
		cursor_y = trait_top + trait_h

	var bonus_lines: Array = info.get("bonus_lines", [])
	var has_bonus := not bonus_lines.is_empty()
	var bonus_divider := cursor_y + SECTION_GAP * s
	var bonus_title_y := 0.0
	var bonus_top := 0.0
	var bonus_text := ""
	var bonus_h := 0.0
	if has_bonus:
		bonus_title_y = bonus_divider + TITLE_H * s
		bonus_top = bonus_title_y + TITLE_TO_TEXT * s
		for line in bonus_lines:
			if bonus_text != "":
				bonus_text += " · "
			bonus_text += str(line)
		var bonus_measured := font.get_multiline_string_size(
			bonus_text, HORIZONTAL_ALIGNMENT_LEFT, inner_w, body
		)
		bonus_h = maxf(float(body) + 2.0 * s, bonus_measured.y)

	var height := (bonus_top + bonus_h + pad) if has_bonus else (cursor_y + pad)
	var box := Vector2(width, height)
	var placement := rect_for(anchor, box, screen, s)
	return {
		"box": box,
		"rect": placement["rect"],
		"side": placement["side"],
		"tail_y": placement["tail_y"],
		"scale": s,
		"pad": pad,
		"inner_w": inner_w,
		"preview": preview,
		"stage": stage,
		"seal": seal,
		"name_pos": name_pos,
		"name_size": name_size,
		"name_max_w": name_max_w,
		"meta_pos": meta_pos,
		"rarity_label_pos": rarity_label_pos,
		"rarity_center": rarity_center,
		"star_label_pos": star_label_pos,
		"star_pos": star_pos,
		"star_count": star_count,
		"star_radius": star_radius,
		"star_gap": star_gap,
		"divider": divider,
		"has_transform": has_transform,
		"transform_pos": Vector2(pad, transform_top),
		"transform_size": Vector2(inner_w, transform_h),
		"transform_text": transform_line,
		"has_shield": has_shield,
		"shield_pos": Vector2(pad, shield_top),
		"shield_size": Vector2(inner_w, shield_h),
		"shield_text": shield_line,
		"has_passive": has_passive,
		"passive_pos": Vector2(pad, passive_top),
		"passive_size": Vector2(inner_w, passive_h),
		"passive_text": passive_line,
		"immobilize_text": immobilize_line,
		"haomao_text": haomao_line,
		"fatian_text": fatian_line,
		"shenwai_text": shenwai_line,
		"chips": chips,
		"skill_divider": skill_divider,
		"skill_title_pos": Vector2(pad, skill_title_y),
		"desc_pos": Vector2(pad, desc_top),
		"desc_size": Vector2(inner_w, desc_h),
		"trait_divider": trait_divider,
		"trait_title_pos": Vector2(pad, trait_title_y),
		"trait_pos": Vector2(pad, trait_top),
		"trait_size": Vector2(inner_w, trait_h),
		"trait_text": trait_text,
		"has_traits": has_traits,
		"bonus_divider": bonus_divider,
		"bonus_title_pos": Vector2(pad, bonus_title_y),
		"bonus_pos": Vector2(pad, bonus_top),
		"bonus_size": Vector2(inner_w, bonus_h),
		"bonus_text": bonus_text,
		"has_bonus": has_bonus,
	}


## 框相对棋子格子的落点：优先放在棋子朝画面中心的一侧，放不下自动翻边，
## 并始终夹在屏幕安全边距内。返回 { rect, side, tail_y }。
static func rect_for(anchor: Rect2, box: Vector2, screen: Vector2, scale := 1.0) -> Dictionary:
	var margin := MARGIN * scale
	var gap := GAP * scale
	var center := anchor.get_center()
	var side := "right" if center.x <= screen.x * 0.5 else "left"
	var x := anchor.end.x + gap if side == "right" else anchor.position.x - gap - box.x
	if side == "right" and x + box.x > screen.x - margin:
		side = "left"
		x = anchor.position.x - gap - box.x
	elif side == "left" and x < margin:
		side = "right"
		x = anchor.end.x + gap
	x = clampf(x, margin, maxf(margin, screen.x - box.x - margin))
	var y := clampf(
		center.y - box.y * 0.5,
		margin,
		maxf(margin, screen.y - box.y - margin)
	)
	var tail_y := clampf(
		center.y - y,
		TAIL_INSET * scale,
		maxf(TAIL_INSET * scale, box.y - TAIL_INSET * scale)
	)
	return {"rect": Rect2(Vector2(x, y), box), "side": side, "tail_y": tail_y}
