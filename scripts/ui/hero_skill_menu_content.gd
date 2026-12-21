extends RefCounted

## 技能菜单的内容排版：面板/连接线布局、技能行重建与上下文刷新。
## 由 hero_skill_menu.gd 调用；只操作它的控件与数据，不读对局状态。

const LAYOUT := preload("res://scripts/ui/hero_skill_menu_layout.gd")
const ROWS := preload("res://scripts/ui/hero_skill_menu_rows.gd")


static func apply_layout(view) -> void:
	var metrics: Dictionary = LAYOUT.metrics(
		view._hero_rect, view._screen, view._ui, view._skills.size()
	)
	var panel_rect: Rect2 = metrics["panel"]
	view._panel_side = str(metrics["side"])
	view._panel_home = panel_rect.position
	view._panel_view.apply_layout(metrics)

	view._connector.position = Vector2.ZERO
	view._connector.size = view._screen
	view._connector.set_geometry(
		view._hero_rect, panel_rect, view._panel_side, view._ui
	)
	view._connector.set_reveal(view._motion.reveal)


static func rebuild_rows(view) -> void:
	view._rows.clear()
	view._motion.row_tweens.clear()
	var metrics: Dictionary = LAYOUT.metrics(
		view._hero_rect, view._screen, view._ui, view._skills.size()
	)
	view._rows = ROWS.rebuild(
		view._rows_root, view._font, view._skills, metrics, view._panel_side, view._ui,
		Callable(view, "_on_row_pressed")
	)
	for i in view._rows.size():
		var row = view._rows[i]
		if is_instance_valid(row):
			row.mouse_entered.connect(view._on_row_hover.bind(i))
			row.button_down.connect(view._on_row_down.bind(i))
			row.button_up.connect(view._on_row_up.bind(i))


static func apply_context(view) -> void:
	view._panel_view.set_footer(
		"右 键 关 闭" if view._can_act else "本 回 合 已 行 动", view._can_act
	)
	ROWS.apply_context(view._rows, view._skills, view._gold, view._can_act)


## 悬停技能行：在行外侧展开描述框；移到另一行时原地换内容。
static func hover_row(view, index: int) -> void:
	if view._closing or not view._shown or not is_instance_valid(view._desc_tooltip):
		return
	if index < 0 or index >= view._rows.size() or index >= view._skills.size():
		return
	var row = view._rows[index]
	if not is_instance_valid(row):
		return
	var skill: Dictionary = view._skills[index]
	var desc := str(skill.get("desc", ""))
	# 行上短状态在列内一行放不下时，完整文字在悬停描述框补齐（不再靠撑开文字列压价签）。
	if row.has_method("detail_is_truncated") and row.detail_is_truncated():
		var full := str(row.full_detail())
		if full != "" and not desc.contains(full):
			desc = desc + ("\n" if desc != "" else "") + full
	view._desc_tooltip.show_for(
		str(skill.get("name", "")),
		desc,
		row.get_global_rect(),
		view._screen,
		view._ui,
		view._panel_side
	)
