extends RefCounted

## 加载页几何（纯静态、可 headless 单测）：金线框、大字、标题、朱印、墨线进度条与墨滴位置。
## 纯表现层，不读规则状态。

const REFERENCE := Vector2(1600.0, 1000.0)
const UI_MIN := 0.62
const UI_MAX := 2.2


static func ui_scale(size: Vector2) -> float:
	return clampf(minf(size.x / REFERENCE.x, size.y / REFERENCE.y), UI_MIN, UI_MAX)


static func frame_rect(size: Vector2) -> Rect2:
	var ui := ui_scale(size)
	var inset := Vector2(
		minf(64.0 * ui, size.x * 0.12),
		minf(52.0 * ui, size.y * 0.12)
	)
	return Rect2(inset, size - inset * 2.0)


## 屏幕尺寸 → 各元素中心/矩形/字号；所有元素都落在金线框内。
static func metrics(size: Vector2) -> Dictionary:
	var s := Vector2(maxf(size.x, 1.0), maxf(size.y, 1.0))
	var ui := ui_scale(s)
	var frame := frame_rect(s)
	var emblem_center := Vector2(s.x * 0.5, s.y * 0.30)
	var emblem_radius := minf(s.x, s.y) * 0.095
	var title_center := Vector2(s.x * 0.5, s.y * 0.505)
	var subtitle_center := Vector2(s.x * 0.5, s.y * 0.575)
	var seal_size := Vector2(48.0, 48.0) * ui
	var seal_x := minf(
		title_center.x + minf(s.x * 0.22, 300.0 * ui),
		frame.end.x - seal_size.x - 18.0 * ui
	)
	var seal_rect := Rect2(
		Vector2(seal_x, title_center.y - seal_size.y * 0.5), seal_size
	)
	var bar_width := maxf(120.0, minf(560.0 * ui, s.x - 160.0 * ui))
	var bar_height := maxf(4.0, 8.0 * ui)
	var bar_rect := Rect2(
		Vector2(s.x * 0.5 - bar_width * 0.5, s.y * 0.685),
		Vector2(bar_width, bar_height)
	)
	return {
		"ui": ui,
		"frame": frame,
		"frame_inset": maxf(6.0 * ui, 2.0),
		"emblem_center": emblem_center,
		"emblem_radius": emblem_radius,
		"emblem_font_size": int(round(emblem_radius * 2.0)),
		"title_center": title_center,
		"title_font_size": int(round(32.0 * ui)),
		"subtitle_center": subtitle_center,
		"subtitle_font_size": maxi(10, int(round(15.0 * ui))),
		"seal_rect": seal_rect,
		"seal_font_size": int(round(24.0 * ui)),
		"bar_rect": bar_rect,
		"bar_fill_radius": bar_height * 1.55,
		"caption_position": Vector2(s.x * 0.5, bar_rect.end.y + 34.0 * ui),
		"caption_font_size": maxi(11, int(round(13.0 * ui))),
	}


## 墨滴圆心：沿进度条左缘 → 右缘随进度移动（0 = 左端，1 = 右端）。
static func drop_center(bar_rect: Rect2, progress: float) -> Vector2:
	var p := clampf(progress, 0.0, 1.0)
	return Vector2(
		lerpf(bar_rect.position.x, bar_rect.end.x, p),
		bar_rect.get_center().y
	)
