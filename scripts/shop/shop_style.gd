extends RefCounted

## 商店面板共用墨色/金色样式工厂。只返回 StyleBox/Color，不持有节点。

const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")


static func ink(alpha: float) -> Color:
	return Color(LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, alpha)


static func gold(alpha: float) -> Color:
	return Color(LobbyTheme.GOLD.r, LobbyTheme.GOLD.g, LobbyTheme.GOLD.b, alpha)


static func make_panel_style() -> StyleBoxFlat:
	return LobbyTheme.make_paper_style()


static func make_inner_style() -> StyleBoxFlat:
	return LobbyTheme.make_inner_style()


static func make_card_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.965, 0.941, 0.867, 0.72)
	style.border_color = gold(0.34)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.corner_radius_top_left = 2
	style.corner_radius_top_right = 2
	style.corner_radius_bottom_left = 2
	style.corner_radius_bottom_right = 2
	return style


static func make_disc_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.05)
	style.border_color = gold(0.50)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.corner_radius_top_left = 32
	style.corner_radius_top_right = 32
	style.corner_radius_bottom_left = 32
	style.corner_radius_bottom_right = 32
	return style


static func make_hover_style(alpha := 0.10) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = gold(alpha)
	style.border_color = gold(0.58)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.corner_radius_top_left = 2
	style.corner_radius_top_right = 2
	style.corner_radius_bottom_left = 2
	style.corner_radius_bottom_right = 2
	return style


static func make_pip_style(active: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	if active:
		style.bg_color = LobbyTheme.GOLD
		style.border_color = Color(LobbyTheme.GOLD.darkened(0.28), 0.95)
		style.shadow_color = Color(LobbyTheme.GOLD.r, LobbyTheme.GOLD.g, LobbyTheme.GOLD.b, 0.35)
		style.shadow_size = 4
	else:
		style.bg_color = Color(0, 0, 0, 0)
		style.border_color = gold(0.34)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.corner_radius_top_left = 1
	style.corner_radius_top_right = 1
	style.corner_radius_bottom_left = 1
	style.corner_radius_bottom_right = 1
	return style


static func make_seal_style() -> StyleBoxFlat:
	return LobbyTheme.make_seal_style()


static func cost_text(cost: int) -> String:
	return "%d 金" % cost
