extends Control

## 单面安检墙视图（纯表现层，无外部图片、不读规则、不拦截输入）：
## - 覆盖实际 cells 的整块圆角长方墙（1×1..1×5 连续；2★≤3 / 3★≤5），由 wall_layer 按棋盘局部矩形定位；
## - 中央显示当前总血量 hp（满血白字 / 未满血红字，不显示 /max）；
## - 边框按本地视角区分敌我：enemy=false 己方金黄框、enemy=true 对面/敌方朱红框；
## - 状态机：active / appear(0.30s 升起淡入) / hit(0.18s 红闪 + 轻震) / destroy(0.32s 墨烟淡出)。
## - 180° 视角只由上层重新计算格位矩形（位置/尺寸），本视图不旋转、不翻转文字、不交换边框敌我。

signal destroy_finished(wall_id: String)

const WallArt := preload("res://scripts/art/wall_art.gd")

const APPEAR_TIME := 0.30
const HIT_TIME := 0.18
const DESTROY_TIME := 0.32
const SHAKE_TIME := 0.18
const SHAKE_OFFSET := 3.0

var wall_id := ""
var cells: Array[Vector2i] = []
var hp := 0
var max_hp := 0
var owner_side := ""
## 相对本地视角是否敌方（true = 对面/敌方朱红框，false = 己方金黄框）；只影响边框配色。
var enemy := false
## hidden / appear / active / destroy / done
var phase := "active"
var appear_left := 0.0
var hit_left := 0.0
var shake_left := 0.0
var destroy_left := 0.0
var _hit_total := HIT_TIME
var _destroy_total := DESTROY_TIME
var _font: Font


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	z_as_relative = true
	z_index = 0


func _ready() -> void:
	set_process(is_animating())
	resized.connect(queue_redraw)


## 配置/刷新墙视图（block 为棋盘局部坐标的墙块矩形，已内收；保留动画状态）。
func configure(
	wall_id_value: String,
	cells_value: Array,
	hp_value: int,
	max_hp_value: int,
	owner_side_value: String,
	block: Rect2,
	font: Font,
	enemy_value := false
) -> void:
	wall_id = wall_id_value
	cells.clear()
	for cell in cells_value:
		if cell is Vector2i:
			cells.append(cell)
	max_hp = maxi(1, max_hp_value)
	hp = clampi(hp_value, 0, max_hp)
	owner_side = owner_side_value
	enemy = enemy_value
	_font = font
	if block.size.x > 1.0 and block.size.y > 1.0:
		position = block.position
		size = block.size
	queue_redraw()


## 盘面尺寸/样式/翻转变化时只重设块矩形（不改 hp / 动画 / 文字方向）。
func set_block_rect(block: Rect2) -> void:
	if block.size.x <= 1.0 or block.size.y <= 1.0:
		return
	position = block.position
	size = block.size
	queue_redraw()


func set_hp(value: int) -> void:
	var next := clampi(value, 0, maxi(0, max_hp))
	if next == hp:
		return
	hp = next
	queue_redraw()


## 本地视角切换时刷新敌我边框色（只重绘，不改几何/动画/状态机）。
func set_enemy(value: bool) -> void:
	if enemy == value:
		return
	enemy = value
	queue_redraw()


## spawn 事件：先隐藏，等表现队列轮到再播升起淡入（避免排队期间提前出现）。
func await_spawn() -> void:
	phase = "hidden"
	visible = false
	queue_redraw()


func play_appear() -> float:
	phase = "appear"
	visible = true
	appear_left = APPEAR_TIME
	hit_left = 0.0
	shake_left = 0.0
	set_process(true)
	queue_redraw()
	return APPEAR_TIME


func play_hit() -> float:
	hit_left = HIT_TIME
	_hit_total = HIT_TIME
	shake_left = SHAKE_TIME
	set_process(true)
	queue_redraw()
	return HIT_TIME


func play_destroy() -> float:
	if phase == "destroy":
		return destroy_left
	phase = "destroy"
	destroy_left = DESTROY_TIME
	_destroy_total = DESTROY_TIME
	hit_left = 0.0
	shake_left = 0.0
	visible = true
	set_process(true)
	queue_redraw()
	return DESTROY_TIME


func is_destroying() -> bool:
	return phase == "destroy"


func is_animating() -> bool:
	return appear_left > 0.0 or hit_left > 0.0 or shake_left > 0.0 or phase == "destroy"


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
	if hit_left > 0.0:
		hit_left = maxf(0.0, hit_left - delta)
		changed = true
	if shake_left > 0.0:
		shake_left = maxf(0.0, shake_left - delta)
		changed = true
	if phase == "destroy":
		destroy_left = maxf(0.0, destroy_left - delta)
		changed = true
		if destroy_left <= 0.0:
			phase = "done"
			visible = false
			set_process(false)
			destroy_finished.emit(wall_id)
			if is_inside_tree():
				queue_free()
			return
	if changed:
		queue_redraw()
	set_process(is_animating())


## 轻震偏移：仅横向小幅抖动（不旋转，不越层）。
func current_shake_offset() -> Vector2:
	if shake_left <= 0.0:
		return Vector2.ZERO
	var t := 1.0 - shake_left / SHAKE_TIME
	return Vector2(sin(t * PI * 6.0) * SHAKE_OFFSET * (shake_left / SHAKE_TIME), 0.0)


func current_params() -> Dictionary:
	var appear := 1.0
	if appear_left > 0.0:
		appear = clampf(1.0 - appear_left / APPEAR_TIME, 0.0, 1.0)
	var flash := 0.0
	if hit_left > 0.0:
		flash = clampf(hit_left / maxf(0.01, _hit_total), 0.0, 1.0)
	var destroy := 0.0
	if phase == "destroy":
		destroy = clampf(1.0 - destroy_left / maxf(0.01, _destroy_total), 0.0, 1.0)
	return {
		"hp": hp,
		"max_hp": max_hp,
		"enemy": enemy,
		"appear": appear,
		"flash": flash,
		"destroy": destroy,
		"shake": current_shake_offset(),
		"cell_count": maxi(1, cells.size()),
	}


func _draw() -> void:
	if size.x < 4.0 or size.y < 4.0:
		return
	if phase == "hidden" or phase == "done":
		return
	WallArt.draw(self, Rect2(Vector2.ZERO, size), current_params(), _font)
