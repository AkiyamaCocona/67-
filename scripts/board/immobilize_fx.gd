extends Control

## 定身术一次性表现节点（纯视图）：施法 0.15s 结印 + 朱砂法印 → 0.30s 朱砂墨绳单弧飞行
## → 0.55s 巨大「定」自目标格上方缓缓压落 → 0.15s 命中锁链缠绕；
## 到期锁链断成墨屑淡出。常驻黄框/令牌朱印由棋子视图按公开状态绘制。
## 巨字单独放在裁到目标格的子节点里，只覆盖本格、不遮其它格；180° 只翻格位不转文字。
## 只做显示，不读规则、不扣金、不改状态；重赛/返回大厅由 cancel_play 静默清理。

const ART := preload("res://scripts/art/immobilize_art.gd")

var _mode := "cast"
var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _cell := 64.0
var _time := 0.0
## 巨「定」单独节点：clip_contents 保证不越出目标格。
var _glyph_node: Control = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = 6
	set_process(false)


## 施放表现：caster_global / target_global 为全局坐标，board 负责转成特效层局部坐标。
func play_cast(board, caster_global: Vector2, target_global: Vector2, cell_size: float) -> void:
	var inv := get_global_transform().affine_inverse()
	_from = inv * caster_global
	_to = inv * target_global
	_cell = maxf(24.0, cell_size)
	_mode = "cast"
	_time = 0.0
	_ensure_glyph_node()
	_glyph_node.position = _to - Vector2.ONE * _cell * 0.5
	_glyph_node.size = Vector2.ONE * _cell
	_glyph_node.queue_redraw()
	set_process(true)
	queue_redraw()


## 到期表现：锁链断成墨屑向外飞散。
func play_expire(board, target_global: Vector2, cell_size: float) -> void:
	var inv := get_global_transform().affine_inverse()
	_to = inv * target_global
	_from = _to
	_cell = maxf(24.0, cell_size)
	_mode = "expire"
	_time = 0.0
	set_process(true)
	queue_redraw()


func duration() -> float:
	return ART.EXPIRE_DURATION if _mode == "expire" else ART.CAST_DURATION


func cancel_play() -> void:
	set_process(false)
	if is_inside_tree():
		queue_free()


## 巨字节点只建一次；clip_contents 把下落中的字裁在目标格内。
func _ensure_glyph_node() -> void:
	if is_instance_valid(_glyph_node):
		return
	_glyph_node = Control.new()
	_glyph_node.name = "GiantDingGlyph"
	_glyph_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glyph_node.clip_contents = true
	_glyph_node.draw.connect(_draw_glyph)
	add_child(_glyph_node)


func _process(delta: float) -> void:
	_time += delta
	if _time >= duration():
		cancel_play()
		return
	queue_redraw()
	if is_instance_valid(_glyph_node):
		_glyph_node.queue_redraw()


## 巨「定」绘制回调：只在结印 + 墨绳之后的压落阶段显示，落地即收（缠绕由主层接手）。
func _draw_glyph() -> void:
	if _mode != "cast" or not is_instance_valid(_glyph_node):
		return
	var descent_start := ART.SEAL_TIME + ART.ROPE_TIME
	var descent_end := descent_start + ART.DESCENT_TIME
	if _time < descent_start or _time >= descent_end:
		return
	var p := (_time - descent_start) / ART.DESCENT_TIME
	ART.draw_descending_glyph(
		_glyph_node, _glyph_node.size, ART.giant_font(), p
	)


func _draw() -> void:
	if _mode == "expire":
		ART.draw_expire(self, _to, _cell, _time / ART.EXPIRE_DURATION)
		return
	var t := clampf(_time / ART.CAST_DURATION, 0.0, 1.0)
	var seal_end := ART.SEAL_TIME / ART.CAST_DURATION
	var rope_end := (ART.SEAL_TIME + ART.ROPE_TIME) / ART.CAST_DURATION
	var descent_end := (ART.SEAL_TIME + ART.ROPE_TIME + ART.DESCENT_TIME) / ART.CAST_DURATION
	if t < seal_end:
		_draw_seal(t / maxf(0.001, seal_end))
	elif t < descent_end:
		# 墨绳在巨字压落期间保持可见，落地后交给缠绕表现。
		var rope_p := clampf((t - seal_end) / maxf(0.001, rope_end - seal_end), 0.0, 1.0)
		ART.draw_rope_arc(self, _from, _to, rope_p, _cell)
	else:
		ART.draw_impact(
			self, _to, _cell, (t - descent_end) / maxf(0.001, 1.0 - descent_end)
		)


## 朱砂结印：方框 + 四道短符线，收束成形（纯几何，无文字/无外部美术）。
func _draw_seal(p: float) -> void:
	var a := clampf(p, 0.0, 1.0)
	var r := _cell * (0.10 + 0.035 * a)
	var red := Color("#a64230")
	draw_rect(
		Rect2(_from - Vector2.ONE * r, Vector2.ONE * r * 2.0),
		Color(red.r, red.g, red.b, 0.80 * a), false, maxf(1.0, _cell * 0.016)
	)
	for i in 4:
		var angle := TAU * float(i) / 4.0 + PI * 0.25
		var inner := _from + Vector2(cos(angle), sin(angle)) * r * 0.55
		var outer := _from + Vector2(cos(angle), sin(angle)) * r * 1.15
		draw_line(
			inner, outer,
			Color(red.r, red.g, red.b, 0.90 * a),
			maxf(1.0, _cell * 0.014), true
		)
	draw_arc(
		_from, r * 1.35, PI * 0.10, PI * 0.10 + TAU * a, 24,
		Color(0.95, 0.80, 0.48, 0.70 * a),
		maxf(1.0, _cell * 0.012), true
	)
