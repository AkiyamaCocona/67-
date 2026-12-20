extends Control

## 法天象地中心格徽记层（decisions/0040）：独立于整块法相视图，z 序在绿格高亮之上、
## 在其它 UI（宝箱/设置/toast）之下；只在落定/revert 阶段绘制中心格徽记与印章。
## 数据源全是公开字段（hp/atk、status_seal_order、keyword_stacks），不读规则、不改状态、不拦输入。

const BADGE_ART := preload("res://scripts/art/fatian_badge_art.gd")

var _cells: Array[Rect2] = []
var _center_index := 0
var _font: Font = null
var _pal: Dictionary = {}
var _hp := 0
var _atk := 0
var _base_hp := -1
var _base_atk := -1
var _status_keys: Array = []
var _keywords: Dictionary = {}
var _sick := false
var _form = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	set_process(false)


## 与 FormView 相同包围盒：cells 为 9 格矩形，center_index 指中心格。
func configure(
	cells: Array, center_index: int, font: Font, pal: Dictionary
) -> void:
	var box := Rect2()
	for i in cells.size():
		var r: Rect2 = cells[i]
		if i == 0:
			box = r
		else:
			box = box.merge(r)
	position = box.position
	size = box.size
	_cells = []
	for r in cells:
		_cells.append(Rect2((r as Rect2).position - box.position, (r as Rect2).size))
	_center_index = clampi(center_index, 0, maxi(0, _cells.size() - 1))
	_font = font
	_pal = pal.duplicate(true)
	queue_redraw()


func bind_form(form) -> void:
	_form = form
	if is_inside_tree():
		queue_redraw()


func set_stats(hp: int, atk: int, base_hp := -1, base_atk := -1) -> void:
	_hp = hp
	_atk = atk
	_base_hp = base_hp
	_base_atk = base_atk
	queue_redraw()


func set_seals(keys: Array) -> void:
	_status_keys = keys.duplicate(true)
	queue_redraw()


func set_keywords(keywords: Dictionary, sick := false) -> void:
	_keywords = keywords.duplicate(true)
	_sick = sick
	queue_redraw()


func _draw() -> void:
	if _cells.is_empty():
		return
	# 切换动画期间不画徽记（与旧 draw_center_badges 的 elapsed 门槛一致）。
	if is_instance_valid(_form):
		var phase := str(_form.get("phase"))
		if phase == "hidden" or phase == "cast" or phase == "done":
			return
	# box = 整块 3×3 包围盒（本视图本地坐标），center_cell = 中心格；
	# HP/ATK 画在整个外框下角、关键词在左上、状态印章仍留中心。
	BADGE_ART.draw_center_badges(
		self, Rect2(Vector2.ZERO, size), _cells[_center_index], _hp, _atk, _font,
		_base_hp, _base_atk, _status_keys, _keywords, _pal, _sick
	)
