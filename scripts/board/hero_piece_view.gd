extends Control

## 英雄棋子矢量视图：先用 _draw() 画近整格的金框底板，再画底座、圆牌、王冠和徽记。
## 只处理悬停放大与点击转发；规则、移动校验、网络或数据加载都不在这里。

## 左键按下：只用于攻击长按计时，不立即选中/显示移动格。
signal hero_press_started(side: String)
## 左键松开：短按选中英雄并显示移动格；长按攻击时不会收到。
signal hero_pressed(side: String)
## 指针进入/离开英雄：只用于介绍框等被动提示层。
signal hover_started
signal hover_ended

const CELL_FILL_RATIO := 1.04
## 攻击箭头从圆形棋子边缘出发；这是相对棋子视图边长的半径比例。
const EDGE_RADIUS_RATIO := 0.34
## 右下角点数生命由共用 HP 徽记绘制；这两个常量保留给既有测试/调用方。
const HP_FULL_COLOR := Color("#f7f7f1")
const HP_HURT_COLOR := Color("#ff5544")
const HP_BADGE := preload("res://scripts/art/hp_badge.gd")
## 左上角展示星级：水墨盾形徽记 + 金色五角星。
const RANK_BADGE := preload("res://scripts/art/hero_rank_badge.gd")
const FEEDBACK := preload("res://scripts/art/piece_feedback.gd")
const HERO_ART := preload("res://scripts/board/hero_piece_art.gd")
const HERO_INPUT := preload("res://scripts/board/hero_piece_input.gd")
const IMMOBILIZE_ART := preload("res://scripts/art/immobilize_art.gd")
const FREEZE_ART := preload("res://scripts/art/freeze_art.gd")

static var _immobilize_font: SystemFont

var side := "player"
var crest_theme := "ink"
var faction_color := Color("#3f493f")
var active := false
## 免费技能仍可用：保持绿框与呼吸光，但不接收左键（active 才管点击）。
var highlighted := false
## 仅悬停放大、不接收点击；宝箱强制选择时保留英雄 hover。
var hoverable := false
## 定身术：英雄用环形黄辉光代替令牌黄框（覆盖绿框/红框）；只做显示。
var immobilized := false
## 通用冻结（Q13 B）：英雄与普通棋子同一套；冰蓝外环 + 小「冻」印，与定身黄环并存。
var frozen := false
var frozen_turns := 0
var immobilize_fade := 0.0
var _immobilize_clear_left := 0.0
var _immobilize_clear_total := 0.25
var _immobilize_time := 0.0
## 相对当前视角是否为敌方英雄；只影响边框颜色。
var enemy := false

## 英雄当前/最大生命（点数）。hp >= max_hp 时数字显示白色。
var hp := 0
var max_hp := 0
## 左上角展示星级；暂定等于英雄所属方当前商店等级，0 表示不显示。
var stars := 0

const DEATH_FADE_TIME := 0.56

## 悬停/按下交互组件；缩放与鼠标状态由它持有。
var _input := HERO_INPUT.new()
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
## 阵亡时的红闪衰减（与受击共用 hit_flash 数值）。
var _death_flash_tween: Tween
## 阵亡动画期间保持视图存在，由 Board 延迟移除。
var dying := false


func _init() -> void:
	_input.setup(self)


func _ready() -> void:
	set_process(false)
	mouse_entered.connect(_input.on_mouse_entered)
	mouse_exited.connect(_input.on_mouse_exited)


## 是否还需要逐帧推进（供 input helper 统一判定，避免 set_active(false) 关掉定身动效）：
## 可行动/免费技能绿框、定身黄框呼吸与解除淡出、受击/增益动画都要持续走表。
## 阵亡由 play_death 自行停表，这里不把 dying 纳入判定。
func should_process() -> bool:
	return active or highlighted or immobilized or _immobilize_clear_left > 0.0 \
		or _hit_time >= 0.0 or _buff_time >= 0.0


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
	if _hit_time >= 0.0:
		_advance_hit(delta)
	if _buff_time >= 0.0:
		_advance_buff(delta)
	if not (active or highlighted or immobilized) and _immobilize_clear_left <= 0.0 \
		and _hit_time < 0.0 and _buff_time < 0.0 and not dying:
		set_process(false)


func setup(p_side: String, p_theme: String, p_faction_color: Color) -> void:
	side = p_side
	crest_theme = p_theme
	faction_color = p_faction_color
	_input.set_interactive(false)
	scale = Vector2.ONE
	queue_redraw()


## 圆形棋子边缘半径（显示坐标）；攻击箭头据此从棋子边缘出发。
func edge_radius() -> float:
	return minf(size.x, size.y) * EDGE_RADIUS_RATIO


## 朝向 direction 的圆形边缘点（视图本地坐标）。
func edge_point(direction: Vector2) -> Vector2:
	var center := size * 0.5
	var dir := direction.normalized()
	if dir == Vector2.ZERO:
		return center
	return center + dir * edge_radius()


## 更新英雄点数生命；满血白字、掉血红字。只改显示，不改规则。
func set_hp(value: int, max_value: int) -> void:
	var next_max := maxi(0, max_value)
	var next_hp := clampi(value, 0, next_max)
	if next_hp == hp and next_max == max_hp:
		return
	hp = next_hp
	max_hp = next_max
	queue_redraw()


## 更新左上角展示星级（暂定等于己方商店等级）。只改显示，不改规则。
func set_stars(value: int) -> void:
	var next := clampi(value, 0, RANK_BADGE.MAX_STARS)
	if next == stars:
		return
	stars = next
	queue_redraw()


## 受击表现：与普通棋子同一套红闪 + 冲击环 + 横向抖动；intensity 由伤害占最大生命比例决定。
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


## 逐帧推进增益动画，播完自动停表。
func _advance_buff(delta: float) -> void:
	_feedback.advance_buff(delta)
	queue_redraw()
	if _feedback.buff_time < 0.0 and not active and _feedback.hit_time < 0.0 and not dying:
		set_process(false)


## 逐帧衰减红闪与抖动；抖动以增量方式写进 position，布局若中途改位也能正确收尾。
func _advance_hit(delta: float) -> void:
	_feedback.advance_hit(self, delta)
	queue_redraw()
	if _feedback.hit_time < 0.0 and not active and not dying and _feedback.buff_time < 0.0:
		set_process(false)


## 立即结束受击动画并把抖动偏移归位。
func _finish_hit() -> void:
	_feedback.finish_hit(self)


## 英雄阵亡：红色闪光 + 轻微倾倒/缩小/淡出，实际移除由 Board 在动画结束后做。
func play_death() -> void:
	if dying:
		return
	dying = true
	active = false
	highlighted = false
	_finish_hit()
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
	var tilt := 7.0 if side == "player" else -7.0
	var fall: Tween = create_tween()
	fall.set_parallel(true)
	fall.tween_property(self, "scale", Vector2(0.66, 0.66), DEATH_FADE_TIME) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	fall.tween_property(self, "rotation", deg_to_rad(tilt), DEATH_FADE_TIME) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	fall.tween_property(self, "modulate:a", 0.0, DEATH_FADE_TIME) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## 攻击手势接管长按后，取消按下的缩放下沉。
func cancel_press() -> void:
	_input.cancel_press()


func _set_hit_flash(value: float) -> void:
	_feedback.hit_flash = value
	queue_redraw()


## 这些静态接口保留兼容；实际逻辑在共用 HP 徽记中。
static func hp_text_color(value: int, max_value: int) -> Color:
	return HP_BADGE.hp_text_color(value, max_value)


static func hp_badge_center(view_size: Vector2) -> Vector2:
	return HP_BADGE.badge_center(view_size)


static func hp_badge_radius(view_size: Vector2) -> float:
	return HP_BADGE.badge_radius(view_size)


static func format_hp(value: int) -> String:
	return HP_BADGE.format_hp(value)


## 当前回合可行动高亮；交互细节在 hero_piece_input.gd。
func set_active(value: bool) -> void:
	_input.set_active(value)


## 免费技能仍可用：只点亮绿框/呼吸光，不接收左键。
func set_highlighted(value: bool) -> void:
	_input.set_highlighted(value)


## 宝箱强制选择期间：保留 hover 放大，但不接收点击。
func set_hoverable(value: bool) -> void:
	_input.set_hoverable(value)


## 定身术：黄辉光优先级高于可行动绿框/敌方红框（只影响绘制，不改交互）。
func set_immobilized(value: bool) -> void:
	if value:
		immobilized = true
		immobilize_fade = 1.0
		_immobilize_clear_left = 0.0
		set_process(true)
		queue_redraw()
		return
	if _immobilize_clear_left > 0.0:
		return
	immobilized = false
	immobilize_fade = 0.0
	_immobilize_clear_left = 0.0
	queue_redraw()


## 通用冻结：冰蓝外环 + 小「冻」印（纯表现，不接管输入）。
func set_frozen(value: bool, turns := 0) -> void:
	var next_turns := maxi(0, turns) if value else 0
	if frozen == value and frozen_turns == next_turns:
		return
	frozen = value
	frozen_turns = next_turns
	queue_redraw()


func reset_immobilize() -> void:
	immobilized = false
	immobilize_fade = 0.0
	_immobilize_clear_left = 0.0
	_immobilize_time = 0.0
	queue_redraw()


func play_immobilize_clear(duration := 0.25) -> void:
	immobilized = false
	_immobilize_clear_total = maxf(0.01, duration)
	_immobilize_clear_left = _immobilize_clear_total
	immobilize_fade = 1.0
	set_process(true)
	queue_redraw()


## 设置视觉上的敌我归属；敌方英雄用红色边框区分。
func set_enemy(value: bool) -> void:
	if enemy == value:
		return
	enemy = value
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	_input.on_gui_input(event)


## 定身状态的绘制分层顺序（供测试断言，_draw 以此为准）：
## 英雄底板（黄辉光覆盖绿/红边框）→ 环形黄辉光 + 小朱印 → HP/星级/受击/增益前景层。
func immobilize_draw_plan() -> Array:
	if immobilized or frozen or _immobilize_clear_left > 0.0:
		return ["base", "ring", "foreground"]
	return ["full"]


func _draw() -> void:
	for step in immobilize_draw_plan():
		match step:
			"base":
				# 黄辉光覆盖可行动绿框/敌方红框：绘制期间临时关闭状态色，之后还原。
				var suppress := immobilized or frozen
				var was_active := active
				var was_highlighted := highlighted
				var was_enemy := enemy
				if suppress:
					active = false
					highlighted = false
					enemy = false
				HERO_ART.draw_base(self)
				if suppress:
					active = was_active
					highlighted = was_highlighted
					enemy = was_enemy
			"ring":
				if _immobilize_font == null:
					_immobilize_font = HP_BADGE.make_font()
				IMMOBILIZE_ART.draw_hero_ring(self, size, _immobilize_time, immobilize_fade)
				IMMOBILIZE_ART.draw_seal(self, size, _immobilize_font, immobilize_fade, true)
				if frozen:
					FREEZE_ART.draw_hero_frost(self, size, _immobilize_font, frozen_turns)
			"foreground":
				HERO_ART.draw_foreground(self)
			"full":
				HERO_ART.draw(self)



