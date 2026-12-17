extends Control

## 「画地为牢」单格护罩视图（2026-12-17 用户确认）：
## - 通常挂在被保护棋子视图下（作为子节点跟随悬停放大、抬层、阵亡倾斜一起走）；
## - 结束时也可独立放在棋盘特效层，播收拢淡出后自动释放；
## - 常驻状态静态（不加第二个呼吸循环，避免与可行动绿光/敌方红边抢）；只在
##   施放入场（约 0.30s）、刻度珠熄灭（柔和小弹/轻亮）、被拦截闪一下（0.30s）、
##   免疫伤害涟漪（约 0.34s）、收拢淡出（约 0.28s）时走表。
## 纯表现：不读规则、不改状态、不拦截输入。

const ART := preload("res://scripts/art/protection_shield_art.gd")

const APPEAR_TIME := 0.30
const COLLAPSE_TIME := 0.28
const FLASH_TIME := 0.30
const RIPPLE_TIME := 0.34
const BEAD_PULSE_TIME := 0.24
const TICK_GLOW_TIME := 0.26

## 是否作为棋子视图的子节点（决定 _ready 是否铺满父视图）。
var attached := false
## hidden / appear / active / collapse / done
var phase := "hidden"
var remaining_turns := 0
var max_beads := 5
var is_hero_shield := false

var appear_left := 0.0
var collapse_left := 0.0
var flash_left := 0.0
var ripple_left := 0.0
var bead_pulse_index := -1
var bead_pulse_left := 0.0
var tick_glow_left := 0.0

var _collapse_total := COLLAPSE_TIME
var _flash_total := FLASH_TIME
var _ripple_total := RIPPLE_TIME
var _bead_pulse_total := BEAD_PULSE_TIME
var _tick_glow_total := TICK_GLOW_TIME


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	if attached:
		# 罩在棋子本体/徽记/印章之下：只露出罩框外沿，任何情况下都不遮挡 HP/ATK、
		# 关键词印章、星级、沙漏、「变 N」、英雄星级/王冠等内层内容。
		show_behind_parent = true
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		position = Vector2.ZERO
		resized.connect(queue_redraw)
	_apply_visibility()
	_refresh_process()


func configure(remaining: int, beads: int, hero: bool) -> void:
	remaining_turns = clampi(remaining, 0, 12)
	max_beads = clampi(beads, 1, ART.MAX_BEADS)
	is_hero_shield = hero
	queue_redraw()


## 施放入场：金墨圈从格子内沿散开归位成罩框，四角云纹扫入，刻度珠逐颗点亮。
func play_appear() -> void:
	phase = "appear"
	appear_left = APPEAR_TIME
	visible = true
	_refresh_process()
	queue_redraw()


## 独立收拢淡出（旧格/到期/三合/出售/阵亡且视图已移除时）：从完整罩框开始收拢。
func setup_standalone(remaining: int, beads: int, hero: bool) -> void:
	configure(remaining, beads, hero)
	phase = "collapse"
	appear_left = 0.0
	collapse_left = COLLAPSE_TIME
	_collapse_total = COLLAPSE_TIME
	visible = true
	_refresh_process()
	queue_redraw()


## 剩余回合变化：减少时熄灭对应刻度珠并柔和小弹/罩轻亮；增加仅更新显示。
func set_remaining(value: int) -> void:
	var next := clampi(value, 0, 12)
	if next == remaining_turns:
		return
	if next < remaining_turns and next < max_beads:
		bead_pulse_index = next
		bead_pulse_left = BEAD_PULSE_TIME
		_bead_pulse_total = BEAD_PULSE_TIME
		tick_glow_left = TICK_GLOW_TIME
		_tick_glow_total = TICK_GLOW_TIME
	remaining_turns = next
	_refresh_process()
	queue_redraw()


## 玩家试图选中被罩棋子：罩框亮一下（约 0.30 秒）。
func play_blocked_flash(duration := FLASH_TIME) -> void:
	var safe := maxf(0.01, duration)
	flash_left = maxf(flash_left, safe)
	_flash_total = safe
	_refresh_process()
	queue_redraw()


## 免疫伤害：罩面淡金涟漪 + 刻度珠轻亮（不飘 0、不播红闪/抖动）。
func play_immune() -> void:
	ripple_left = RIPPLE_TIME
	_ripple_total = RIPPLE_TIME
	_refresh_process()
	queue_redraw()


## 挂在仍保留的棋子视图上收拢淡出（阵亡动画期间一起走），或独立节点开始收拢。
func play_collapse(duration := COLLAPSE_TIME) -> void:
	var safe := maxf(0.01, duration)
	phase = "collapse"
	collapse_left = safe
	_collapse_total = safe
	visible = true
	_refresh_process()
	queue_redraw()


func is_collapsing() -> bool:
	return phase == "collapse"


func is_appearing() -> bool:
	return phase == "appear"


func is_animating() -> bool:
	return phase == "appear" or phase == "collapse" or flash_left > 0.0 \
		or ripple_left > 0.0 or bead_pulse_left > 0.0 or tick_glow_left > 0.0 \
		or appear_left > 0.0


func _process(delta: float) -> void:
	advance(delta)


## 逐帧推进（公开供测试/外部驱动）。
func advance(delta: float) -> void:
	var changed := false
	if appear_left > 0.0:
		appear_left = maxf(0.0, appear_left - delta)
		changed = true
		if appear_left <= 0.0 and phase == "appear":
			phase = "active"
	if phase == "collapse":
		collapse_left = maxf(0.0, collapse_left - delta)
		changed = true
		if collapse_left <= 0.0:
			phase = "done"
			_refresh_process()
			if is_inside_tree():
				queue_free()
			return
	if flash_left > 0.0:
		flash_left = maxf(0.0, flash_left - delta)
		changed = true
	if ripple_left > 0.0:
		ripple_left = maxf(0.0, ripple_left - delta)
		changed = true
	if bead_pulse_left > 0.0:
		bead_pulse_left = maxf(0.0, bead_pulse_left - delta)
		changed = true
		if bead_pulse_left <= 0.0:
			bead_pulse_index = -1
	if tick_glow_left > 0.0:
		tick_glow_left = maxf(0.0, tick_glow_left - delta)
		changed = true
	if changed:
		queue_redraw()
	_refresh_process()


func _refresh_process() -> void:
	set_process(is_animating())


func _apply_visibility() -> void:
	visible = phase != "hidden" and phase != "done"


func _draw() -> void:
	if size.x < 4.0 or size.y < 4.0:
		return
	if phase == "hidden" or phase == "done":
		return
	var appear := 1.0
	if phase == "appear":
		appear = 1.0 if APPEAR_TIME <= 0.0 \
			else clampf(1.0 - appear_left / APPEAR_TIME, 0.0, 1.0)
	var collapse := 0.0
	if phase == "collapse":
		collapse = 1.0 - clampf(collapse_left / maxf(0.01, _collapse_total), 0.0, 1.0)
	var params := {
		"remaining": remaining_turns,
		"max_beads": max_beads,
		"is_hero": is_hero_shield,
		"appear": appear,
		"collapse": collapse,
		"flash": flash_left / maxf(0.01, _flash_total) if flash_left > 0.0 else 0.0,
		"ripple": 1.0 - ripple_left / maxf(0.01, _ripple_total) if ripple_left > 0.0 else -1.0,
		"bead_pulse_index": bead_pulse_index,
		"bead_pulse": 1.0 - bead_pulse_left / maxf(0.01, _bead_pulse_total) \
			if bead_pulse_index >= 0 and bead_pulse_left > 0.0 else -1.0,
		"tick_glow": tick_glow_left / maxf(0.01, _tick_glow_total) if tick_glow_left > 0.0 else 0.0,
	}
	ART.draw(self, size, params)
