extends Control

## 保安「安检」选点（放置画面）：
## - 进入后复用聚焦层（targeting_focus_overlay，全屏压暗 + 合法中格外框 + 提示语
##   「请选择一个空格」）；合法中格 = AnjianWallRules.target_cells（4C 切比雪夫内完全空格）；
## - 悬停合法中格 → 用 wall_cells_at(…, star) 算实际生成格（2★ 最多 1×3；3★ 最多 1×5，
##   从中心向左右连续延伸、遇占用/出界即停、不跨格）画整块半透明墙预览；
## - 左键点击/松手在合法中格 → wall_targeted；右键 / ESC / 失焦 / 点非法处 → 取消，不扣不耗；
## - 长按 0.2s 进入（carry_press）沿用同一次左键按压：松开在合法格即提交。
## 只做输入编排与预览；是否合法由 AnjianWallRules 校验，提交/表现由 main 负责。

signal wall_targeted(caster_id: String, ability_id: String, cell: Vector2i)
signal wall_cancelled

const AnjianWallRulesScript := preload("res://core/rules/anjian_wall_rules.gd")
const AnjianWallDataScript := preload("res://core/rules/anjian_wall_rules_data.gd")
const WallArt := preload("res://scripts/art/wall_art.gd")
const UiLayers := preload("res://scripts/ui/ui_layers.gd")
const PROMPT_KEY := "wall.anjian.prompt"
const PROMPT_FALLBACK := "请选择一个空格"

var _board = null
## 选目标聚焦层（压暗 / 合法中格外框 / 呼吸提示）；可为 null。
var _focus = null
var _get_state: Callable
var _can_interact: Callable

var _active := false
var _caster_id := ""
var _ability: Dictionary = {}
## 施法者当前星级（begin 时从公开状态读取；决定墙最大长度 2★=1×3 / 3★=1×5）。
var _star := 1
## 合法中格集合（Vector2i -> true）。
var _cells: Dictionary = {}
var _hover_cell := Vector2i(-1, -1)
var _preview_cells: Array = []
## 左键是否仍处于按下状态（含长按承压进入）；松手以当前鼠标格为准提交/取消。
var _pressed := false


func setup(board, get_state: Callable, can_interact: Callable, focus = null) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = UiLayers.TARGETING_HOVER_PIECE
	_board = board
	_get_state = get_state
	_can_interact = can_interact
	_focus = focus
	visible = false
	set_process_input(false)


static func prompt_text() -> String:
	var translated := str(TranslationServer.translate(PROMPT_KEY))
	if translated == "" or translated == PROMPT_KEY:
		return PROMPT_FALLBACK
	return translated


func is_active() -> bool:
	return _active


func caster_id() -> String:
	return _caster_id


func preview_cells() -> Array:
	return _preview_cells.duplicate()


func hovered_cell() -> Vector2i:
	return _hover_cell


func caster_star() -> int:
	return _star


## cells：AnjianWallRules.target_cells() 预计算好的合法中格。
func begin(
	caster_id_value: String,
	ability: Dictionary,
	cells: Array,
	carry_press := false,
	prompt := ""
) -> bool:
	if _active:
		cancel()
	if caster_id_value == "" or ability.is_empty() or cells.is_empty():
		return false
	if not is_instance_valid(_board):
		return false
	_caster_id = caster_id_value
	_ability = ability.duplicate(true)
	var state = _get_state.call() if _get_state.is_valid() else null
	var caster = state.find_unit(caster_id_value) if state != null else null
	_star = clampi(int(caster.star) if caster != null else 1, 1, 3)
	_cells.clear()
	for cell in cells:
		_cells[Vector2i(cell)] = true
	_hover_cell = Vector2i(-1, -1)
	_preview_cells.clear()
	_pressed = carry_press
	_active = true
	visible = true
	_board.set_skill_targets(cells, not is_instance_valid(_focus))
	if is_instance_valid(_focus):
		_focus.begin(
			prompt if prompt != "" else prompt_text(), _board, cells, "wall"
		)
	set_process_input(true)
	queue_redraw()
	return true


func cancel() -> void:
	if not _active:
		return
	_reset_state()
	wall_cancelled.emit()


## 测试/外部操作：模拟在 global_pos 左键点击；返回是否落在合法中格。
func select_at(global_pos: Vector2) -> bool:
	if not _active or not is_instance_valid(_board):
		return false
	var cell: Vector2i = _board.cell_at_global(global_pos)
	if not _valid_center(cell):
		cancel()
		return false
	_finish_with(cell)
	return true


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		cancel()


func _input(event: InputEvent) -> void:
	if not _active:
		return
	if not _allowed():
		cancel()
		return
	if event is InputEventMouseMotion:
		var cell: Vector2i = _board.cell_at_global(get_global_mouse_position())
		_update_hover(cell)
		return
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_LEFT:
			var cell: Vector2i = _board.cell_at_global(get_global_mouse_position())
			if button.pressed:
				if _valid_center(cell):
					_pressed = true
					_update_hover(cell)
				else:
					cancel()
				get_viewport().set_input_as_handled()
				return
			if _pressed:
				if _valid_center(cell):
					_finish_with(cell)
				else:
					cancel()
				get_viewport().set_input_as_handled()
				return
		if button.button_index == MOUSE_BUTTON_RIGHT and button.pressed:
			cancel()
			get_viewport().set_input_as_handled()
			return
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
			cancel()
			get_viewport().set_input_as_handled()


func _update_hover(cell: Vector2i) -> void:
	_hover_cell = cell
	if is_instance_valid(_focus):
		_focus.set_hover_cell(cell)
	_update_preview(cell)


func _update_preview(cell: Vector2i) -> void:
	_preview_cells.clear()
	var state = _get_state.call() if _get_state.is_valid() else null
	if state != null and _valid_center(cell):
		var effect: Dictionary = AnjianWallDataScript.wall_effect(_ability)
		if not effect.is_empty():
			_preview_cells = AnjianWallDataScript.wall_cells_at(
				state.board, cell, effect, _star
			)
	queue_redraw()


## 合法中格必须仍在本次预览表里，并且核心此刻仍判定可施放（含金币/行动/自有墙）。
func _valid_center(cell: Vector2i) -> bool:
	if not _cells.has(cell):
		return false
	var state = _get_state.call() if _get_state.is_valid() else null
	if state == null:
		return false
	var caster = state.find_unit(_caster_id)
	if caster == null or not caster.is_alive():
		return false
	return AnjianWallRulesScript.can_target_cell(state, caster, _ability, cell)


func _finish_with(cell: Vector2i) -> void:
	var caster_id_value := _caster_id
	var ability_id := str(_ability.get("id", ""))
	_reset_state()
	wall_targeted.emit(caster_id_value, ability_id, cell)


func _reset_state() -> void:
	_active = false
	_pressed = false
	_caster_id = ""
	_star = 1
	_ability = {}
	_cells.clear()
	_hover_cell = Vector2i(-1, -1)
	_preview_cells.clear()
	if is_instance_valid(_board):
		_board.clear_skill_targets()
	if is_instance_valid(_focus):
		_focus.end()
	visible = false
	set_process_input(false)
	queue_redraw()


func _allowed() -> bool:
	if _can_interact.is_valid():
		return bool(_can_interact.call())
	return true


## 半透明墙预览：按实际生成格（1×1..1×5 连续）覆盖的格位画整块墙形状（聚焦层之上）。
func _draw() -> void:
	if not _active or _preview_cells.is_empty() or not is_instance_valid(_board):
		return
	var rects: Array = []
	for cell in _preview_cells:
		var cell_rect: Rect2 = _board.cell_global_rect(cell)
		if cell_rect.size.x <= 0.0 or cell_rect.size.y <= 0.0:
			continue
		var to_local := get_global_transform().affine_inverse()
		var pos_local: Vector2 = to_local * cell_rect.position
		var end_local: Vector2 = to_local * cell_rect.end
		rects.append(Rect2(pos_local, end_local - pos_local))
	if rects.is_empty():
		return
	var block: Rect2 = WallArt.block_rect(rects)
	WallArt.draw_preview(self, block)
