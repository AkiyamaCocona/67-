extends RefCounted

## 技能菜单的技能行构建/上下文刷新（纯静态，不持有节点生命周期）。
## 节点仍挂在菜单的 rows_root 下；本文件只负责创建、排序与状态下发。

const ROW_SCRIPT := preload("res://scripts/ui/hero_skill_row.gd")


static func rebuild(
	rows_root: Control,
	font: Font,
	skills: Array,
	metrics: Dictionary,
	panel_side: String,
	ui: float,
	on_pressed: Callable
) -> Array:
	for child in rows_root.get_children():
		rows_root.remove_child(child)
		child.queue_free()
	var rows: Array = []
	var row_size: Vector2 = metrics["row_size"]
	var row_gap: float = metrics["row_gap"]
	for i in skills.size():
		var row = ROW_SCRIPT.new()
		row.name = "SkillRow_%d" % i
		row.setup(font, skills[i], ui, row_size)
		row.position = Vector2(0.0, float(i) * (row_size.y + row_gap))
		row.set_home(row.position)
		row.set_nudge_direction(1.0 if panel_side == "right" else -1.0)
		row.pressed.connect(on_pressed.bind(i))
		rows_root.add_child(row)
		rows.append(row)
	return rows


static func apply_context(rows: Array, skills: Array, gold: int, can_act: bool) -> void:
	for i in skills.size():
		if i >= rows.size():
			continue
		var available := bool(skills[i].get("available", true))
		rows[i].set_context(
			gold >= int(skills[i].get("cost", 0)),
			can_act and available
		)


static func show_instant(rows: Array) -> void:
	for row in rows:
		if is_instance_valid(row):
			row.show_instant()


static func kill_motion(rows: Array) -> void:
	for row in rows:
		if is_instance_valid(row):
			row.kill_motion()
