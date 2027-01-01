extends Control

## 棋子矢量视图：普通棋子用「令牌」样式画在棋盘/备战席，商店货位可用「宽卡」样式。
## 只处理悬停放大与点击转发；规则、移动校验、网络和数据加载都不在这里。

## 左键按下：只用于按下反馈，不立即选中/显示移动格。
signal press_started(unit_id: String)
## 左键松开：短按选中棋子并显示移动格。
signal unit_pressed(unit_id: String)
## 指针进入/离开棋子：只用于介绍框等被动提示层。
signal hover_started
signal hover_ended

const PIECE_VIEW_ART := preload("res://scripts/art/piece_view_art.gd")
const FEEDBACK := preload("res://scripts/art/piece_feedback.gd")
const INPUT := preload("res://scripts/art/piece_input.gd")
const IMMOBILIZE_ART := preload("res://scripts/art/immobilize_art.gd")
const STATUS_SEAL_VIEW := preload("res://scripts/art/status_seal_view.gd")
const FREEZE_ART := preload("res://scripts/art/freeze_art.gd")

enum Mode { TOKEN, BANNER }

var unit_id := ""
var mode := Mode.TOKEN
var piece: Dictionary = {}
var faction_color := Color("#3f493f")
## 商店宽卡镜像（仅第 2/4 格）：只翻转金线/月牙/墨扫/文字区等几何，头像与整卡背景图不翻转。
var banner_mirrored := false
## 商店宽卡文字带（本地 x [左缘, 右缘]，由 ShopSlot 实测文字宽度下发，含左右 0.10h 留白）。
## x < 0 视为未设置 → PieceArt 走文字列兜底区；只影响带 shop_bg.png 的宣纸渐隐（纯表现）。
var banner_text_band := Vector2(-1.0, -1.0)
var active := false
## 免费技能仍可用：保持绿框与呼吸光，但不接收左键（active 才管点击）。
var highlighted := false
var sick := false
## 先攻棋子在上场当回合仍可行动：边框改为荧光绿并显示小旗标（仅表现）。
var first_strike_ready := false
var ghost := false
## 三合一级别 1–3；2★/3★ 在顶部中央显示金星。
var star := 1
## 隐身法：隐身中缠一层缓慢飘动的水墨烟雾；剩余回合数保留给棋子介绍框。
var stealth := false
var stealth_turns := 0
## 七十二变：变身中显示朱印「变」+ 剩余完整回合数（纯表现）。
var transform := false
var transform_turns := 0
## 关键词印章：id → 层数/数值（荆棘）；只做显示，不参与规则。
var keywords: Dictionary = {}
## 定身术：赭金黄框 + 细金锁链 + 朱印「定」覆盖绿/红/先攻边框；只做显示。
var immobilized := false
## 通用冻结（Q13 B）：冰蓝霜框 + 小「冻」印，与定身术黄框并存互不覆盖；只做显示。
var frozen := false
var frozen_turns := 0
## 解除时锁链淡出（1 → 0）；>0 表示处于 0.25s 解除动画中。
var immobilize_fade := 0.0
var _immobilize_clear_left := 0.0
var _immobilize_clear_total := 0.25
var _immobilize_time := 0.0
## 金刚不坏（3★ 被动）令牌「金」印；与定「定」印共用状态印章容器，英雄/商店宽卡不画。
var jingang := false
## 状态获得先后（公开 status_seal_order：{"ding":序号,"jin":序号}），决定容器从左到右。
var status_seal_order: Dictionary = {}
## 「金」印受击亮字进度（秒，<0 表示未在播放）；0.06s 达峰、0.18s 结束。
var _jingang_flash_left := -1.0
## 相对当前视角是否为敌方棋子；只影响边框颜色。
var enemy := false
var interactive := true
## 仅悬停放大、不接收点击；宝箱强制选择时保留棋盘棋子的 hover。
var hoverable := false
## 是否绘制左下 ATK / 右下 HP；三合幽灵用干净令牌，不画数值。
var badges_visible := true
## 是否绘制令牌中央主体；介绍框用完整大图覆盖时只保留外框，隐藏内嵌裁剪版避免重影。
var token_art_visible := true
## 底部稀有度菱形点（5 枚小菱形）：缺省绘制；仅介绍框预览关闭（右侧「稀有度」行已展示）。
var show_rarity := true
## 法天象地：中心格令牌由跨九宫的整块法相视图统一绘制，本视图不再画令牌/徽记/边框。
var fatian_form := false
## 身外化身分身：令牌复用猴哥图，右上朱印「分」+ 淡墨描边（纯表现，不可操控）。
var shenwai := false
## 卵神抛硬币形变（纯表现，画在令牌内部徽记段、低于星级/印章/徽记）：
## kind = "grow"（放大态 ×N）/ "shrink"（缩小态 ÷N），t 0..1 由公开事件时间轴驱动。
## 只改令牌内徽记绘制，不改 Control.scale/position，不改语义边框。
var coin_flip_morph_kind := ""
var coin_flip_morph_t := 0.0

## 悬停/按下交互组件；缩放与鼠标状态由它持有。
var _input := INPUT.new()
## 可行动边框持续动画的累计时间（秒）；只在 active 时推进。
var _anim_time := 0.0
## 受击/增益状态机；下面保留同名只读属性，绘制与测试的读取接口不变。
var _feedback := FEEDBACK.new()

## 受击闪红强度（0–1）；只做表现，不参与规则。
var hit_flash: float:
	get:
		return _feedback.hit_flash
## 受击抖动累计时间；< 0 表示当前没有受击动画。
var _hit_time: float:
	get:
		return _feedback.hit_time
## 本次受击强度（按伤害占最大生命比例）；只影响表现。
var _hit_intensity: float:
	get:
		return _feedback.hit_intensity
## 增益动画累计时间；< 0 表示当前没有增益动画。
var _buff_time: float:
	get:
		return _feedback.buff_time
## 本次增益强度（按总加成点）；只影响表现。
var _buff_intensity: float:
	get:
		return _feedback.buff_intensity
## 普通棋子当前/最大生命；右下角与英雄共用同一套生命徽记。
var hp := 0
var max_hp := 0
## 普通棋子当前攻击力；左下角金盾箭矢徽记。atk_known=false 时不显示。
var atk := 0
var atk_known := false
## 当前星级下的默认生命/攻击；当前值高于默认值（有加成）时数字显示绿色。
## < 0 表示默认值未知，不显示绿色。
var base_hp := -1
var base_atk := -1
## 阵亡动画期间保持视图存在，由 Board 在动画结束后移除。
var dying := false
const DEATH_FADE_TIME := 0.56
## 阵亡时的红闪衰减（与受击共用 hit_flash 数值）。
var _death_flash_tween: Tween


func _init() -> void:
	_input.setup(self)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 外部棋子插画从 512 缩到几十像素显示：用 mipmap 三线性过滤，避免点采样造成
	# 锯齿/高频噪点（看起来像过度锐化、费眼）。无纹理绘制（矢量徽记）不受影响。
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_process(false)
	mouse_entered.connect(_input.on_mouse_entered)
	mouse_exited.connect(_input.on_mouse_exited)


## 是否还需要逐帧推进（供 input helper 统一判定，避免 set_active(false) 关掉定身动效）：
## 可行动/免费技能绿框、定身黄框呼吸与解除淡出、受击/增益动画都要持续走表。
func should_process() -> bool:
	return active or highlighted or immobilized or _immobilize_clear_left > 0.0 \
		or _jingang_flash_left >= 0.0 or _hit_time >= 0.0 or _buff_time >= 0.0


## 可行动/绿框点亮时逐帧推进边框动效；受击/增益动画播放期间也继续走表。
func _process(delta: float) -> void:
	if active or highlighted:
		_anim_time += delta
		queue_redraw()
	if immobilized:
		_immobilize_time += delta
		queue_redraw()
	elif _immobilize_clear_left > 0.0:
		_immobilize_clear_left = maxf(0.0, _immobilize_clear_left - delta)
		immobilize_fade = clampf(
			_immobilize_clear_left / maxf(0.01, _immobilize_clear_total), 0.0, 1.0
		)
		queue_redraw()
	if _jingang_flash_left >= 0.0:
		_jingang_flash_left = maxf(-1.0, _jingang_flash_left - delta)
		queue_redraw()
	if _hit_time >= 0.0:
		_advance_hit(delta)
	if _buff_time >= 0.0:
		_advance_buff(delta)
	if not (active or highlighted or immobilized) and _immobilize_clear_left <= 0.0 \
		and _jingang_flash_left < 0.0 and _hit_time < 0.0 and _buff_time < 0.0:
		set_process(false)


func setup(p_piece: Dictionary, p_color: Color, p_unit_id := "", p_mode := Mode.TOKEN) -> void:
	piece = p_piece
	faction_color = p_color
	unit_id = p_unit_id
	mode = p_mode
	_read_badges_from_piece()
	scale = Vector2.ONE
	banner_text_band = Vector2(-1.0, -1.0)
	queue_redraw()


func set_piece(p_piece: Dictionary, p_color: Color) -> void:
	piece = p_piece
	faction_color = p_color
	_read_badges_from_piece()
	queue_redraw()


## 商店宽卡是否左右镜像（仅影响宽卡绘制；棋盘令牌不使用）。
func set_banner_mirrored(value: bool) -> void:
	if banner_mirrored == value:
		return
	banner_mirrored = value
	queue_redraw()


## 商店宽卡文字带（本地 x [左缘, 右缘]；由 ShopSlot 按实测文字宽度下发，含左右留白）。
## 未设置时 x < 0，走 PieceArt 文字列兜底；只影响带 shop_bg.png 的宣纸渐隐。
func set_banner_text_band(min_x: float, max_x: float) -> void:
	var next := Vector2(min_x, max_x)
	if banner_text_band.is_equal_approx(next):
		return
	banner_text_band = next
	queue_redraw()


func set_active(value: bool) -> void:
	_input.set_active(value)


## 免费技能仍可用：只点亮绿框/呼吸光，不接收左键（左键仍只对 active 生效）。
func set_highlighted(value: bool) -> void:
	_input.set_highlighted(value)


## 宝箱强制选择期间：保留 hover 放大，但不接收点击。
func set_hoverable(value: bool) -> void:
	_input.set_hoverable(value)


func _update_mouse_mode() -> void:
	var enabled: bool = ((active and interactive) or hoverable) and mode == Mode.TOKEN
	mouse_filter = Control.MOUSE_FILTER_STOP if enabled else Control.MOUSE_FILTER_IGNORE
	mouse_default_cursor_shape = (
		Control.CURSOR_POINTING_HAND if enabled else Control.CURSOR_ARROW
	)


func set_sick(value: bool) -> void:
	if sick == value:
		return
	sick = value
	queue_redraw()


## 先攻棋子当回合可行动：荧光绿边框 + 小旗标，与普通可行动绿色区分。
func set_first_strike_ready(value: bool) -> void:
	if first_strike_ready == value:
		return
	first_strike_ready = value
	queue_redraw()


func set_star(value: int) -> void:
	var next := clampi(value, 1, 3)
	if star == next:
		return
	star = next
	queue_redraw()


## 底部稀有度菱形点开关（仅介绍框预览传 false；默认保持绘制）。
func set_show_rarity(value: bool) -> void:
	if show_rarity == value:
		return
	show_rarity = value
	queue_redraw()


## 隐身法：静态水墨烟雾缠绕；剩余回合数只记录，显示留给介绍框。
## 只改显示，不参与规则。
func set_stealth(value: bool, turns := 0) -> void:
	var next_turns := maxi(0, turns) if value else 0
	if stealth == value and stealth_turns == next_turns:
		return
	stealth = value
	stealth_turns = next_turns
	modulate.a = 1.0
	queue_redraw()


## 七十二变：朱印「变」+ 剩余回合数；只改显示，不参与规则。
func set_transform(value: bool, turns := 0) -> void:
	var next_turns := maxi(0, turns) if value else 0
	if transform == value and transform_turns == next_turns:
		return
	transform = value
	transform_turns = next_turns
	queue_redraw()


## 关键词印章：id → 层数/数值（荆棘）。只改显示，不参与规则。
func set_keywords(values: Dictionary) -> void:
	var next: Dictionary = values.duplicate(true) if typeof(values) == TYPE_DICTIONARY else {}
	if next == keywords:
		return
	keywords = next
	queue_redraw()


## 金刚不坏：令牌「金」印（纯表现）。只改显示，不参与规则。
func set_jingang(value: bool) -> void:
	if jingang == value:
		return
	jingang = value
	queue_redraw()


## 身外化身分身：右上朱印「分」+ 淡墨描边；纯表现，不参与规则 / 不接管输入。
func set_shenwai(value: bool) -> void:
	if shenwai == value:
		return
	shenwai = value
	queue_redraw()


## 卵神抛硬币形变：kind = "grow"/"shrink"，t 0..1（由公开事件时间轴驱动）。
## 只改令牌内部徽记绘制；t<=0 或未知 kind 等价于 clear_morph()；不改语义边框与控件变换。
func set_coin_flip_morph(kind: String, t: float) -> void:
	var next_kind := kind if kind == "grow" or kind == "shrink" else ""
	var next_t := clampf(t, 0.0, 1.0)
	if next_kind == "" or next_t <= 0.0:
		clear_morph()
		return
	if coin_flip_morph_kind == next_kind and is_equal_approx(coin_flip_morph_t, next_t):
		return
	coin_flip_morph_kind = next_kind
	coin_flip_morph_t = next_t
	queue_redraw()


## 清除令牌形变（FX 0.94s 复原 / cancel_play / 重赛 / 返回大厅）。
func clear_morph() -> void:
	if coin_flip_morph_kind == "" and coin_flip_morph_t == 0.0:
		return
	coin_flip_morph_kind = ""
	coin_flip_morph_t = 0.0
	queue_redraw()


## 当前是否处于形变中（供 FX / 集成检查读取）。
func coin_flip_morph_active() -> bool:
	return coin_flip_morph_kind != "" and coin_flip_morph_t > 0.0


## 当前形变在当前形态下的有效倍数强度 0..1（未形变时为 0）。
func coin_flip_morph_strength() -> float:
	if coin_flip_morph_kind == "":
		return 0.0
	return clampf(coin_flip_morph_t, 0.0, 1.0)


## 令牌绘制用形变入参（空字典 = 无形变）；是否真正形变仍由 piece_art 按 motif 分发。
func coin_flip_morph_opts() -> Dictionary:
	if not coin_flip_morph_active():
		return {}
	return {"kind": coin_flip_morph_kind, "t": clampf(coin_flip_morph_t, 0.0, 1.0)}


## 状态印章获得顺序（公开 status_seal_order）：重新获得排最右，同获「定」左「金」右。
func set_status_seal_order(order: Dictionary) -> void:
	var next: Dictionary = order.duplicate(true) if typeof(order) == TYPE_DICTIONARY else {}
	if next == status_seal_order:
		return
	status_seal_order = next
	queue_redraw()


## 受击亮字：金印 0.18s（0.06s 达峰、0.12s 回落）。
func play_jingang_flash() -> void:
	_jingang_flash_left = STATUS_SEAL_VIEW.FLASH_TOTAL
	set_process(true)
	queue_redraw()


## 0..1 的亮字进度；<0 表示未在播放（供表现层/测试读取）。
func jingang_flash_progress() -> float:
	if _jingang_flash_left < 0.0:
		return -1.0
	return clampf(
		1.0 - _jingang_flash_left / maxf(0.001, STATUS_SEAL_VIEW.FLASH_TOTAL), 0.0, 1.0
	)


func reset_jingang_flash() -> void:
	_jingang_flash_left = -1.0
	queue_redraw()


## 定身术：黄框优先级最高，短暂关闭绿框/红框/先攻荧光绿（只影响绘制，输入不变）。
func set_immobilized(value: bool) -> void:
	if value:
		immobilized = true
		immobilize_fade = 1.0
		_immobilize_clear_left = 0.0
		set_process(true)
		queue_redraw()
		return
	if _immobilize_clear_left > 0.0:
		# 解除动画进行中：由 play_immobilize_clear 负责淡出，状态同步不打断。
		return
	immobilized = false
	immobilize_fade = 0.0
	_immobilize_clear_left = 0.0
	queue_redraw()


## 通用冻结：冰蓝霜框 + 小「冻」印（纯表现，不参与规则/不接管输入）。
func set_frozen(value: bool, turns := 0) -> void:
	var next_turns := maxi(0, turns) if value else 0
	if frozen == value and frozen_turns == next_turns:
		return
	frozen = value
	frozen_turns = next_turns
	queue_redraw()


## 重赛/返回大厅：静默清空黄框与解除动画，不播任何表现。
func reset_immobilize() -> void:
	immobilized = false
	immobilize_fade = 0.0
	_immobilize_clear_left = 0.0
	_immobilize_time = 0.0
	queue_redraw()


## 解除定身：锁链断成墨屑淡出 0.25s，期间原边框色逐渐显露。
func play_immobilize_clear(duration := 0.25) -> void:
	immobilized = false
	_immobilize_clear_total = maxf(0.01, duration)
	_immobilize_clear_left = _immobilize_clear_total
	immobilize_fade = 1.0
	set_process(true)
	queue_redraw()


## 设置视觉上的敌我归属；敌方棋子用红色边框区分。
func set_enemy(value: bool) -> void:
	if enemy == value:
		return
	enemy = value
	queue_redraw()


func set_ghost(value: bool) -> void:
	ghost = value
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	queue_redraw()


func set_badges_visible(value: bool) -> void:
	badges_visible = value
	queue_redraw()


## 隐藏/恢复令牌中央主体（外框与状态标记保留）；介绍框大图覆盖时用。
func set_token_art_visible(value: bool) -> void:
	if token_art_visible == value:
		return
	token_art_visible = value
	queue_redraw()


## 法天象地中心格：隐藏本令牌的一切绘制（含 HP/ATK），由跨九宫法相视图统一画。
func set_fatian_form(value: bool) -> void:
	if fatian_form == value:
		return
	fatian_form = value
	queue_redraw()


func set_interactive(value: bool) -> void:
	_input.set_interactive(value)


func is_actionable() -> bool:
	return active


## 受击表现：令牌周围红闪 + 短促横向抖动；intensity 由伤害占最大生命比例决定。
## 只改显示，不参与规则。
func play_hit(intensity := 1.0) -> void:
	if dying:
		return
	_feedback.play_hit(intensity)
	set_process(true)
	queue_redraw()


## 增益表现：底部金色光晕 + 墨环扩散；gain 为本次总加成点（+ATK + +HP）。
## 只改显示，不参与规则。
func play_buff(gain: int) -> void:
	if dying:
		return
	_feedback.play_buff(gain)
	set_process(true)
	queue_redraw()


## 普通棋子阵亡：红色闪光 + 轻微倾倒/缩小/淡出；实际移除由 Board 在动画结束后做。
func play_death() -> void:
	if dying:
		return
	dying = true
	active = false
	highlighted = false
	_feedback.finish_hit(self)
	set_process(false)
	_input.set_interactive(false)
	_input.reset()
	if is_instance_valid(_death_flash_tween) and _death_flash_tween.is_valid():
		_death_flash_tween.kill()
	_feedback.hit_flash = 1.0
	queue_redraw()
	_death_flash_tween = create_tween()
	_death_flash_tween.tween_method(_set_hit_flash, 1.0, 0.0, 0.34) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var tilt := -7.0 if enemy else 7.0
	var fall: Tween = create_tween()
	fall.set_parallel(true)
	fall.tween_property(self, "scale", Vector2(0.66, 0.66), DEATH_FADE_TIME) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	fall.tween_property(self, "rotation", deg_to_rad(tilt), DEATH_FADE_TIME) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	fall.tween_property(self, "modulate:a", 0.0, DEATH_FADE_TIME) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _set_hit_flash(value: float) -> void:
	_feedback.hit_flash = value
	queue_redraw()


## 逐帧推进增益动画，播完自动停表。
func _advance_buff(delta: float) -> void:
	_feedback.advance_buff(delta)
	queue_redraw()
	if _feedback.buff_time < 0.0 and not active and not highlighted and _feedback.hit_time < 0.0:
		set_process(false)


## 逐帧衰减红闪与抖动；抖动以增量方式写进 position，布局若中途改位也能正确收尾。
func _advance_hit(delta: float) -> void:
	_feedback.advance_hit(self, delta)
	queue_redraw()
	if _feedback.hit_time < 0.0 and not active and not highlighted and _feedback.buff_time < 0.0:
		set_process(false)


## 更新普通棋子生命；只改显示，不改规则。
## allow_negative=true 用于七十二变变回阵亡瞬间：保留并显示原始负数 HP。
func set_hp(value: int, max_value: int, allow_negative := false) -> void:
	var next_max := maxi(0, max_value)
	var next_hp := mini(value, next_max) if allow_negative else clampi(value, 0, next_max)
	if next_hp == hp and next_max == max_hp:
		return
	hp = next_hp
	max_hp = next_max
	queue_redraw()


## 更新普通棋子攻击力；只改显示，不改规则。
func set_atk(value: int) -> void:
	var next := maxi(0, value)
	if atk_known and next == atk:
		return
	atk = next
	atk_known = true
	queue_redraw()


## 设置当前星级下的默认生命/攻击（不含永久/临时加成）。
## 同步方在属性变化时一并传入；当前值高于默认值即显示绿色。
func set_stat_baseline(hp_value: int, atk_value: int) -> void:
	var next_hp := hp_value
	var next_atk := atk_value
	if next_hp == base_hp and next_atk == base_atk:
		return
	base_hp = next_hp
	base_atk = next_atk
	queue_redraw()


## 从棋子数据里取基础生命与攻击力；没有 stats 的棋子不显示徽记。
## 备战席与拖拽影子都走这里，按棋子数据以满血显示生命。
func _read_badges_from_piece() -> void:
	var raw_stats: Variant = piece.get("stats", {})
	var stats: Dictionary = raw_stats if typeof(raw_stats) == TYPE_DICTIONARY else {}
	var base_hp_value := maxi(0, int(stats.get("hp", 0)))
	hp = base_hp_value
	max_hp = base_hp_value
	atk = maxi(0, int(stats.get("atk", 0)))
	atk_known = stats.has("atk")
	# 缺省把数据原值当作默认值（不显绿）；带星级的调用方再用 set_stat_baseline 覆盖。
	base_hp = base_hp_value
	base_atk = atk


## 朝向 direction 的令牌边缘点（视图本地坐标）；令牌接近圆角方形。
func edge_point(direction: Vector2) -> Vector2:
	var center := size * 0.5
	var dir := direction.normalized()
	if dir == Vector2.ZERO:
		return center
	var half := size * 0.44
	var tx := INF
	var ty := INF
	if absf(dir.x) > 0.0001:
		tx = half.x / absf(dir.x)
	if absf(dir.y) > 0.0001:
		ty = half.y / absf(dir.y)
	return center + dir * minf(tx, ty)


## 状态印章（定身/金刚不坏）的绘制分层顺序（同时供测试断言，_draw 与此处共用唯一来源）：
## 令牌底图（黄框覆盖绿/红/先攻边框）→ 黄框/锁链 → 状态印章容器 → 关键词印章 → HP/ATK 等前景层。
func immobilize_draw_plan() -> Array:
	var has_state_seal := immobilized or frozen or _immobilize_clear_left > 0.0 \
		or jingang or _jingang_flash_left >= 0.0
	if has_state_seal and mode != Mode.BANNER:
		return ["base", "frame", "keywords", "foreground"]
	return ["full"]


func _draw() -> void:
	if fatian_form:
		return  # 整块法相视图绘制中心格，令牌视图不重复画。
	for step in immobilize_draw_plan():
		match step:
			"base":
				# 黄框覆盖绿/红/先攻边框：绘制期间临时关闭这些状态色，绘制后立即还原。
				var suppress := immobilized or frozen
				var was_active := active
				var was_highlighted := highlighted
				var was_enemy := enemy
				var was_first_strike := first_strike_ready
				if suppress:
					active = false
					highlighted = false
					enemy = false
					first_strike_ready = false
				PIECE_VIEW_ART.draw_base(self, false, false)
				if suppress:
					active = was_active
					highlighted = was_highlighted
					enemy = was_enemy
					first_strike_ready = was_first_strike
			"frame":
				if immobilized or _immobilize_clear_left > 0.0:
					IMMOBILIZE_ART.draw_token_frame(self, size, _immobilize_time, immobilize_fade)
					IMMOBILIZE_ART.draw_token_chains(self, size, _immobilize_time, immobilize_fade)
				PIECE_VIEW_ART.draw_status_seals(self)
				if frozen:
					FREEZE_ART.draw_token_frost(
						self, size, PIECE_VIEW_ART.badge_font(), frozen_turns
					)
			"keywords":
				PIECE_VIEW_ART.draw_keywords(self)
			"foreground":
				PIECE_VIEW_ART.draw_foreground(self, false)
			"full":
				PIECE_VIEW_ART.draw(self, mode == Mode.BANNER)


func _gui_input(event: InputEvent) -> void:
	_input.on_gui_input(event)


## 测试/外部读取：徽记字体由 piece_view_art 统一缓存。
func _badge_font() -> SystemFont:
	return PIECE_VIEW_ART.badge_font()
