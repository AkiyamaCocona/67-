extends RefCounted

## 玉牌配色：把盘面主题对应的颜色写进 shader 参数。
## 由 jade_tile.gd 按 TileTheme 分发调用；不读节点状态、不碰规则。

const LIGHT_FACE := Color("#e4ead6")
const LIGHT_EDGE := Color("#a9bb9b")
const LIGHT_SIDE := Color("#728a74")
const DARK_FACE := Color("#6d9a80")
const DARK_EDGE := Color("#3b624e")
const DARK_SIDE := Color("#294738")

# Ink-wash tone used by the borderless board: desaturated warm grey so the
# dark squares sit quietly inside the rice-paper backdrop.
const INK_FACE := Color("#8e938c")
const INK_EDGE := Color("#5c625c")
const INK_SIDE := Color("#414640")

# Painted Dunhuang palette.  The board alternates chalk plaster and earth-red
# grounds; motifs switch between malachite lotus and azurite lattice.
const MURAL_LIGHT_GROUND := Color("#e9d9b7")
const MURAL_LIGHT_SHADOW := Color("#c3a479")
const MURAL_LIGHT_SIDE := Color("#8a6a45")
const MURAL_DARK_GROUND := Color("#b04a2e")
const MURAL_DARK_SHADOW := Color("#7e3521")
const MURAL_DARK_SIDE := Color("#6b3020")
const MURAL_BORDER := Color("#4a2c1c")
const MURAL_BORDER_DARK := Color("#3c1c12")
const MURAL_GOLD := Color("#c9a14c")
const MURAL_GOLD_LIGHT := Color("#d9b878")
const MURAL_GREEN := Color("#4f8b70")
const MURAL_BLUE := Color("#2f6e86")
const MURAL_OCHRE := Color("#d3a145")
const MURAL_OCHRE_LIGHT := Color("#e2b860")
const MURAL_CREAM := Color("#f3e8cd")

# Monochrome woodblock palette: two paper grounds, one warm black ink.
const LOTUS_PAPER := Color("#f7f1e4")
const LOTUS_PAPER_SHADOW := Color("#ded0b2")
const LOTUS_PEACH := Color("#f3dcb2")
const LOTUS_PEACH_SHADOW := Color("#d9bd8d")
const LOTUS_INK := Color("#17120e")
const LOTUS_SIDE := Color("#c7b28a")

# Splash-paint palette: aged bone pigment against charcoal slate, with a
# smeared hero-colour accent (blood red on dark squares, cold steel on light).
const SPLASH_LIGHT := Color("#c4b795")
const SPLASH_DARK := Color("#262c31")
const SPLASH_ACCENT_RED := Color("#8a2a20")
const SPLASH_ACCENT_BLUE := Color("#2c5a72")
const SPLASH_INK := Color("#141210")
const SPLASH_GOLD := Color("#c8a45e")
const SPLASH_SIDE := Color("#1c1f21")

const GOLD := Color("#c8a45e")


static func apply_jade(
	material: ShaderMaterial,
	dark: bool,
	ink_tone: bool,
	index: int,
	grid: Vector2i
) -> void:
	var face_color := LIGHT_FACE
	var edge_color := LIGHT_EDGE
	if dark:
		if ink_tone:
			face_color = INK_FACE
			edge_color = INK_EDGE
		else:
			face_color = DARK_FACE
			edge_color = DARK_EDGE
	material.set_shader_parameter("jade_color", face_color)
	material.set_shader_parameter("jade_edge", edge_color)
	material.set_shader_parameter("gold_color", GOLD)
	material.set_shader_parameter("tile_seed", float(index) * 0.173 + float(grid.x) * 0.071)
	material.set_shader_parameter("wash_enabled", 1.0 if ink_tone else 0.0)
	material.set_shader_parameter("wash_gain", 1.0 if dark else 0.42)
	material.set_shader_parameter("wash_flip", 1.0 if dark else 0.0)


static func apply_mural(material: ShaderMaterial, dark: bool, index: int, grid: Vector2i) -> void:
	var ground := MURAL_LIGHT_GROUND
	var shadow := MURAL_LIGHT_SHADOW
	var border := MURAL_BORDER
	var line := MURAL_GOLD
	var motif_a := MURAL_GREEN
	var motif_b := MURAL_BLUE
	var accent := MURAL_OCHRE
	var mode := 0.0
	if dark:
		ground = MURAL_DARK_GROUND
		shadow = MURAL_DARK_SHADOW
		border = MURAL_BORDER_DARK
		line = MURAL_GOLD_LIGHT
		motif_a = MURAL_BLUE
		motif_b = MURAL_GREEN
		accent = MURAL_OCHRE_LIGHT
		mode = 1.0
	material.set_shader_parameter("ground_color", ground)
	material.set_shader_parameter("ground_shadow", shadow)
	material.set_shader_parameter("border_color", border)
	material.set_shader_parameter("line_color", line)
	material.set_shader_parameter("motif_a", motif_a)
	material.set_shader_parameter("motif_b", motif_b)
	material.set_shader_parameter("accent_color", accent)
	material.set_shader_parameter("cream_color", MURAL_CREAM)
	material.set_shader_parameter("motif_mode", mode)
	material.set_shader_parameter("tile_seed", float(index) * 0.173 + float(grid.x) * 0.071)


static func apply_lotus(material: ShaderMaterial, grid: Vector2i, index: int) -> void:
	# Top-left -> bottom-right cycle: 1 2 3 4 / 4 1 2 3 / ...
	var pattern := posmod(grid.x - grid.y, 4)
	var bold := pattern == 1 or pattern == 3
	var paper := LOTUS_PEACH if bold else LOTUS_PAPER
	var shadow := LOTUS_PEACH_SHADOW if bold else LOTUS_PAPER_SHADOW
	material.set_shader_parameter("paper_color", paper)
	material.set_shader_parameter("paper_shadow", shadow)
	material.set_shader_parameter("ink_color", LOTUS_INK)
	material.set_shader_parameter("motif_index", float(pattern))
	material.set_shader_parameter("tile_seed", float(index) * 0.173 + float(grid.x) * 0.071)


static func apply_splash(
	material: ShaderMaterial,
	dark: bool,
	clean: bool,
	index: int,
	grid: Vector2i
) -> void:
	var accent := SPLASH_ACCENT_RED if dark else SPLASH_ACCENT_BLUE
	material.set_shader_parameter("paint_light", SPLASH_LIGHT)
	material.set_shader_parameter("paint_dark", SPLASH_DARK)
	material.set_shader_parameter("accent_color", accent)
	material.set_shader_parameter("ink_color", SPLASH_INK)
	material.set_shader_parameter("gold_color", SPLASH_GOLD)
	material.set_shader_parameter("is_dark", 1.0 if dark else 0.0)
	material.set_shader_parameter("clean_amount", 1.0 if clean else 0.0)
	material.set_shader_parameter("tile_seed", float(index) * 0.173 + float(grid.x) * 0.071)
