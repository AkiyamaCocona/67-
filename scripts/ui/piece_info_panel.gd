extends Control

## 棋子介绍框：悬停棋盘/备战席/商店里的棋子时，在棋子朝画面中心的一侧
## 弹出较大的宣纸介绍面板（大图、属性、稀有度、三合星级、技能、加成）。
##
## 纯被动提示层：永远 MOUSE_FILTER_IGNORE，不拦截点击、不读写规则状态。
## 数据由 piece_info_builder 组装，本节点只负责显示/动画/摆放。

const LAYOUT := preload("res://scripts/ui/piece_info_layout.gd")
const ART := preload("res://scripts/ui/piece_info_art.gd")
const PIECE_VIEW_SCRIPT := preload("res://scripts/art/piece_view.gd")
const HERO_VIEW_SCRIPT := preload("res://scripts/board/hero_piece_view.gd")
const PieceArtAssets := preload("res://scripts/art/piece_art_assets.gd")
const UiLayers := preload("res://scripts/ui/ui_layers.gd")

const HIDE_DELAY := 0.08

var _font: Font
var _ui := 1.0
var _info: Dictionary = {}
var _key := ""
var _layout: Dictionary = {}
var _reveal := 0.0
var _shown := false
var _hide_timer := -1.0
var _show_tween: Tween
var _hide_tween: Tween
var _preview_piece: Control
var _preview_hero: Control
## 外部完整大图（full.png，缺省 token.png）：不裁剪地叠在预览令牌外框之上，允许溢出座位。
var _preview_full: TextureRect


func setup(font: Font) -> void:
	_font = font
	name = "PieceInfoPanel"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 被动悬停提示层：层级从 UiLayers 取（高于出售铲子/拖拽层，低于宝箱与设置）。
	z_index = UiLayers.HOVER_HINT
	_build_previews()
	visible = false
	set_process(false)


## 显示或原地刷新介绍框。anchor_global 是棋子所在格的全局矩形；
## key 标识悬停来源（同一来源刷新时不重播入场动画）。
func show_info(
	info: Dictionary,
	key: String,
	anchor_global: Rect2,
	screen: Vector2,
	ui: float
) -> void:
	if _font == null or info.is_empty():
		return
	_hide_timer = -1.0
	set_process(false)
	var was_shown := _shown
	_ui = clampf(ui, 0.72, 2.2)
	_info = info
	_key = key
	_layout = LAYOUT.compute(_font, _info, anchor_global, screen, _ui)
	# 布局按全局坐标计算；面板挂在 main 下，换算回父节点局部坐标。
	var local_pos: Vector2 = Rect2(_layout["rect"]).position
	var parent_item := get_parent() as CanvasItem
	if parent_item != null:
		local_pos = parent_item.get_global_transform().affine_inverse() * local_pos
	_layout["rect"] = Rect2(local_pos, _layout["box"])
	size = _layout["box"]
	_update_preview()
	_kill_tweens()
	if was_shown:
		_refresh_move()
	else:
		_play_show()
	visible = true
	_shown = true
	queue_redraw()


func hide_info(delay := HIDE_DELAY) -> void:
	if not _shown:
		return
	if delay > 0.0:
		_hide_timer = delay
		set_process(true)
		return
	_begin_hide()


func is_showing() -> bool:
	return _shown


func current_key() -> String:
	return _key


func current_info() -> Dictionary:
	return _info


func panel_rect() -> Rect2:
	return Rect2(position, size)


func _process(delta: float) -> void:
	if _hide_timer < 0.0:
		set_process(false)
		return
	_hide_timer -= delta
	if _hide_timer <= 0.0:
		_hide_timer = -1.0
		set_process(false)
		_begin_hide()


func _build_previews() -> void:
	_preview_piece = PIECE_VIEW_SCRIPT.new()
	_preview_piece.name = "PreviewPiece"
	_preview_piece.setup({}, Color("#3f493f"), "", PIECE_VIEW_SCRIPT.Mode.TOKEN)
	_preview_piece.set_interactive(false)
	_preview_piece.set_badges_visible(false)
	# 介绍框预览令牌不绘制底部稀有度菱形点：右侧已有「稀有度」行；棋盘/备战席等默认仍绘制。
	_preview_piece.set_show_rarity(false)
	_preview_piece.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview_piece.set_process(false)
	add_child(_preview_piece)

	_preview_hero = HERO_VIEW_SCRIPT.new()
	_preview_hero.name = "PreviewHero"
	_preview_hero.setup("player", "ink", Color("#3f493f"))
	_preview_hero.set_stars(0)
	_preview_hero.set_hp(0, 0)
	_preview_hero.set_hoverable(false)
	_preview_hero.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview_hero.set_process(false)
	add_child(_preview_hero)

	_preview_full = TextureRect.new()
	_preview_full.name = "PreviewFull"
	_preview_full.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview_full.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview_full.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_preview_full.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_preview_full.visible = false
	add_child(_preview_full)


## 大图复用对局中的棋子视图，按介绍框尺寸放大绘制（矢量，始终清晰）。
func _update_preview() -> void:
	var is_hero := bool(_info.get("is_hero", false))
	_preview_piece.visible = not is_hero
	_preview_hero.visible = is_hero
	var rect: Rect2 = _layout["preview"]
	var piece: Dictionary = _info.get("piece", {})
	var color := Color(_info.get("color", Color("#3f493f")))
	if is_hero:
		_preview_full.visible = false
		var theme := str(piece.get("visual", {}).get("theme", "ink"))
		_preview_hero.setup(str(_info.get("side", "player")), theme, color)
		_preview_hero.set_stars(0)
		_preview_hero.set_hp(0, 0)
		_preview_hero.set_enemy(false)
		_preview_hero.position = rect.position
		_preview_hero.size = rect.size
		_preview_hero.pivot_offset = rect.size * 0.5
	else:
		var showcase := PieceArtAssets.showcase_texture(piece)
		_preview_full.visible = showcase != null
		if showcase != null:
			var stage: Rect2 = _layout["stage"]
			_preview_full.texture = showcase
			_preview_full.position = stage.position
			_preview_full.size = stage.size
		_preview_piece.setup(piece, color, "", PIECE_VIEW_SCRIPT.Mode.TOKEN)
		# 三合一星级改由介绍框 stars 行绘制（稀有度行下方、立绘大图之外）：
		# 预览令牌固定 1★ 不再画金色星级牌，避免被 full.png 大图挡住或与新行重复。
		_preview_piece.set_star(1)
		_preview_piece.set_sick(false)
		_preview_piece.set_enemy(false)
		# 介绍框不绘制关键词印章：下方 trait_rows 文字行已展示本棋子的关键词。
		# 预览令牌复用的 PieceView 显式清空 keywords（保持空字典），
		# KEYWORD_STAMPS.draw 遇空词条直接返回；共享令牌/棋盘/备战席绘制不受影响。
		_preview_piece.set_keywords({})
		# 介绍框预览令牌同样显示金刚不坏「金」印（关键词仍由下方文字行展示）。
		_preview_piece.set_jingang(bool(_info.get("jingang", false)))
		_preview_piece.set_status_seal_order({})
		_preview_piece.set_badges_visible(false)
		_preview_piece.set_token_art_visible(showcase == null)
		_preview_piece.position = rect.position
		_preview_piece.size = rect.size
		_preview_piece.pivot_offset = rect.size * 0.5


func _play_show() -> void:
	var s := float(_layout.get("scale", 1.0))
	var dir := 1.0 if str(_layout.get("side", "right")) == "right" else -1.0
	var target: Vector2 = _layout["rect"].position
	modulate.a = 0.0
	scale = Vector2(0.96, 0.95)
	position = target + Vector2(dir * -7.0 * s, 0.0)
	pivot_offset = Vector2(
		0.0 if dir > 0.0 else size.x,
		clampf(float(_layout.get("tail_y", 0.0)), 0.0, size.y)
	)
	_reveal = 0.0
	_show_tween = create_tween().set_parallel(true)
	_show_tween.tween_property(self, "modulate:a", 1.0, 0.15) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_show_tween.tween_property(self, "position", target, 0.20) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_show_tween.tween_property(self, "scale", Vector2.ONE, 0.24) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_show_tween.tween_method(_set_reveal, 0.0, 1.0, 0.18) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## 同一悬停来源刷新（属性变化/窗口缩放）：保持显示，只轻滑到新位置。
func _refresh_move() -> void:
	modulate.a = 1.0
	scale = Vector2.ONE
	_reveal = 1.0
	pivot_offset = Vector2(
		0.0 if str(_layout.get("side", "right")) == "right" else size.x,
		clampf(float(_layout.get("tail_y", 0.0)), 0.0, size.y)
	)
	var target: Vector2 = _layout["rect"].position
	if position != target:
		_show_tween = create_tween()
		_show_tween.tween_property(self, "position", target, 0.10) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	queue_redraw()


func _begin_hide() -> void:
	if not _shown:
		return
	_shown = false
	_key = ""
	_kill_tweens()
	var s := float(_layout.get("scale", 1.0))
	var dir := 1.0 if str(_layout.get("side", "right")) == "right" else -1.0
	var target: Vector2 = position + Vector2(dir * -5.0 * s, 0.0)
	_hide_tween = create_tween().set_parallel(true)
	_hide_tween.tween_property(self, "modulate:a", 0.0, 0.10) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_hide_tween.tween_property(self, "position", target, 0.10) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_hide_tween.tween_property(self, "scale", Vector2(0.98, 0.97), 0.10) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_hide_tween.tween_method(_set_reveal, _reveal, 0.0, 0.09)
	_hide_tween.finished.connect(_visible_off)


func _visible_off() -> void:
	if _shown:
		return
	visible = false
	modulate.a = 1.0
	scale = Vector2.ONE
	_reveal = 0.0
	queue_redraw()


func _set_reveal(value: float) -> void:
	_reveal = value
	queue_redraw()


func _kill_tweens() -> void:
	for tween in [_show_tween, _hide_tween]:
		if is_instance_valid(tween) and tween.is_valid():
			tween.kill()


func _draw() -> void:
	if _font == null or _layout.is_empty():
		return
	ART.draw(self, _font, _layout, _info, _reveal)
