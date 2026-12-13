extends RefCounted

## 盘面样式的公共几何/显示规则：格子尺寸、边框、瓷砖主题与 shader。
## board.gd 的静态函数在这里实现并保留同名包装；备战席等外部视图仍走 Board 的接口。

const FRAME_SHADER := preload("res://shaders/board_frame.gdshader")
const MURAL_FRAME_SHADER := preload("res://shaders/dunhuang_frame.gdshader")
const LOTUS_FRAME_SHADER := preload("res://shaders/lotus_frame.gdshader")
const SPLASH_FRAME_SHADER := preload("res://shaders/splash_frame.gdshader")

const FRAME_RATIO := 0.0923
const LOTUS_PAD_RATIO := 0.040
const TILE_GAP_RATIO := 0.050
const BARE_GAP_RATIO := 0.058
const LOTUS_GAP_RATIO := 0.013
# 净涂 (SPLASH_CLEAN): a slim gold frame and tight grooves so the playfield
# reads as one big painted slab instead of a bordered inset.
const CLEAN_PAD_RATIO := 0.038
const CLEAN_GAP_RATIO := 0.030

# Mirrors jade_tile.gd's TileTheme enum; passed as an int to set_tile_theme().
const TILE_THEME_JADE := 0
const TILE_THEME_INK := 1
const TILE_THEME_MURAL := 2
const TILE_THEME_LOTUS := 3
const TILE_THEME_SPLASH := 4
const TILE_THEME_SPLASH_CLEAN := 5


static func has_frame(bare: bool) -> bool:
	return not bare


static func frame_shader(dunhuang: bool, lotus: bool, splash: bool) -> Shader:
	if dunhuang:
		return MURAL_FRAME_SHADER
	if lotus:
		return LOTUS_FRAME_SHADER
	if splash:
		return SPLASH_FRAME_SHADER
	return FRAME_SHADER


## 与 _apply_style 传给 shader 的 inner_pad 一致。
static func frame_pad_ratio(lotus: bool, clean: bool) -> float:
	if lotus:
		return LOTUS_PAD_RATIO
	if clean:
		return CLEAN_PAD_RATIO
	return FRAME_RATIO


static func tile_theme(
	bare: bool,
	lotus: bool,
	dunhuang: bool,
	splash: bool,
	clean: bool
) -> int:
	if lotus:
		return TILE_THEME_LOTUS
	if dunhuang:
		return TILE_THEME_MURAL
	if splash:
		return TILE_THEME_SPLASH
	if clean:
		return TILE_THEME_SPLASH_CLEAN
	if bare:
		return TILE_THEME_INK
	return TILE_THEME_JADE


## 8×8 棋盘格几何（尺寸 s 为棋盘边长）。_layout 与备战席共用。
static func tile_metrics(s: float, bare: bool, lotus: bool, clean: bool) -> Dictionary:
	var pad := s * FRAME_RATIO
	var gap_ratio := TILE_GAP_RATIO
	if bare:
		pad = 0.0
		gap_ratio = BARE_GAP_RATIO
	elif lotus:
		pad = s * LOTUS_PAD_RATIO
		gap_ratio = LOTUS_GAP_RATIO
	elif clean:
		pad = s * CLEAN_PAD_RATIO
		gap_ratio = CLEAN_GAP_RATIO
	var cell := (s - pad * 2.0) / 8.0
	var gap := cell * gap_ratio
	return {
		"pad": pad,
		"cell": cell,
		"gap": gap,
		"tile_size": cell - gap,
	}
