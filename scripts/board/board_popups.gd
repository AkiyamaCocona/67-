extends RefCounted

## 棋盘上的飘字：伤害数字、属性增益、筋斗云习得强化。
## 由 board.gd 持有；canvas 即 Board（鸭子类型），通过它的 add_fx / unit_view
## / unit_global_center 挂到特效层，只做表现，不改规则状态。

const HIT_FEEDBACK := preload("res://scripts/art/hit_feedback.gd")

var _damage_font: SystemFont
var _stat_gain_font_resource: SystemFont


## 在指定全局位置飘出伤害数字；攻击动画在命中时调用。
## 默认朱红；玉鸣等技能可传入自己的字色/描边；intensity 控制字号。
func spawn_damage_number_at(
	canvas,
	global_pos: Vector2,
	amount: int,
	base_size := 72.0,
	intensity := 1.0,
	color := Color("#ff6a55"),
	outline := Color(0.16, 0.02, 0.01, 0.95)
) -> void:
	if amount <= 0:
		return
	var strength := clampf(intensity, HIT_FEEDBACK.INTENSITY_MIN, HIT_FEEDBACK.INTENSITY_MAX)
	var number_scale := 0.85 + 0.25 * strength
	var label := Label.new()
	label.name = "DamageNumber"
	label.text = "-%d" % amount
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", _damage_number_font())
	label.add_theme_font_size_override(
		"font_size", maxi(14, int(round(base_size * 0.24 * number_scale)))
	)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", outline)
	label.add_theme_constant_override("outline_size", 4)
	label.size = Vector2(maxf(64.0, base_size * 0.9), maxf(28.0, base_size * 0.35))
	var local_center: Vector2 = canvas.get_global_transform().affine_inverse() * global_pos
	label.position = local_center - label.size * 0.5 + Vector2(0.0, -base_size * 0.15)
	label.modulate.a = 0.0
	canvas.add_fx(label)

	var tween := label.create_tween()
	tween.tween_property(label, "modulate:a", 1.0, 0.06)
	tween.parallel().tween_property(
		label, "position:y", label.position.y - base_size * 0.55, 0.55
	).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(label, "modulate:a", 0.0, 0.38).set_delay(0.18)
	tween.tween_callback(label.queue_free)


## 永久增益飘字（如硕根「内卷」）：绿色 +N/+N，轻微放大后上浮淡出；
## 同时让棋子视图播放金色光晕 + 墨环（BuffFeedback 第 3、4 层）。
## 纯表现：数值已由规则层结算，这里只读结果。
func spawn_stat_gain_at(
	canvas,
	unit_id: String,
	atk_gain: int,
	hp_gain: int,
	base_size := 72.0
) -> void:
	var text := stat_gain_text(atk_gain, hp_gain)
	if text == "" or not canvas.is_inside_tree():
		return
	var view = canvas.unit_view(unit_id)
	if is_instance_valid(view) and view.has_method("play_buff"):
		view.play_buff(atk_gain + hp_gain)
	var global_pos: Vector2 = canvas.unit_global_center(unit_id)
	var label := Label.new()
	label.name = "StatGainNumber"
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", _stat_gain_font())
	label.add_theme_font_size_override("font_size", maxi(14, int(round(base_size * 0.26))))
	label.add_theme_color_override("font_color", Color("#8fe08a"))
	label.add_theme_color_override("font_outline_color", Color(0.05, 0.12, 0.05, 0.95))
	label.add_theme_constant_override("outline_size", 4)
	label.size = Vector2(maxf(80.0, base_size), maxf(28.0, base_size * 0.35))
	var local_center: Vector2 = canvas.get_global_transform().affine_inverse() * global_pos
	label.position = local_center - label.size * 0.5 + Vector2(0.0, base_size * 0.05)
	label.pivot_offset = label.size * 0.5
	label.scale = Vector2(0.7, 0.7)
	label.modulate.a = 0.0
	canvas.add_fx(label)

	var tween := label.create_tween()
	tween.tween_property(label, "modulate:a", 1.0, 0.05)
	tween.parallel().tween_property(label, "scale", Vector2(1.14, 1.14), 0.12) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(
		label, "position:y", label.position.y - base_size * 0.5, 0.6
	).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "scale", Vector2.ONE, 0.10)
	tween.parallel().tween_property(label, "modulate:a", 0.0, 0.32).set_delay(0.22)
	tween.tween_callback(label.queue_free)


## 筋斗云习得强化：落地后在该棋子旁边飘出一行金字，上浮淡出。
## 纯表现：强化已由规则层记录，这里只读名字。
func spawn_enhancement_learned_at(canvas, unit_id: String, text: String) -> void:
	if text == "" or not canvas.is_inside_tree():
		return
	var view = canvas.unit_view(unit_id)
	if not is_instance_valid(view):
		return
	var label := Label.new()
	label.name = "EnhancementLearned"
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", _stat_gain_font())
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_color", Color("#e8c878"))
	label.add_theme_color_override("font_outline_color", Color(0.08, 0.06, 0.03, 0.95))
	label.add_theme_constant_override("outline_size", 4)
	label.size = Vector2(260.0, 30.0)

	var local_center: Vector2 = canvas.get_global_transform().affine_inverse() \
		* canvas.unit_global_center(unit_id)
	var margin: float = view.size.x * 0.5 + 8.0
	if local_center.x + margin + label.size.x <= canvas.size.x - 4.0:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		label.position = local_center + Vector2(margin, -label.size.y * 0.5)
	else:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		label.position = local_center - Vector2(margin + label.size.x, label.size.y * 0.5)
	label.modulate.a = 0.0
	canvas.add_fx(label)

	var tween := label.create_tween()
	tween.tween_property(label, "modulate:a", 1.0, 0.12)
	tween.parallel().tween_property(label, "position:y", label.position.y - 22.0, 0.9) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(label, "modulate:a", 0.0, 0.35).set_delay(0.6)
	tween.tween_callback(label.queue_free)


## 飘字文本：+攻击/+生命；都为正时合并为 +A/H。
static func stat_gain_text(atk_gain: int, hp_gain: int) -> String:
	if atk_gain > 0 and hp_gain > 0:
		return "+%d/+%d" % [atk_gain, hp_gain]
	if atk_gain > 0:
		return "+%d 攻" % atk_gain
	if hp_gain > 0:
		return "+%d 命" % hp_gain
	return ""


func _damage_number_font() -> SystemFont:
	if _damage_font == null:
		_damage_font = SystemFont.new()
		_damage_font.font_names = PackedStringArray(["Arial", "Segoe UI", "Verdana"])
		_damage_font.font_weight = 700
	return _damage_font


func _stat_gain_font() -> SystemFont:
	if _stat_gain_font_resource == null:
		_stat_gain_font_resource = SystemFont.new()
		_stat_gain_font_resource.font_names = PackedStringArray([
			"KaiTi", "STKaiti", "楷体", "Microsoft YaHei UI", "Microsoft YaHei",
			"Segoe UI", "Arial",
		])
		_stat_gain_font_resource.font_weight = 700
	return _stat_gain_font_resource
