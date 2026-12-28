extends RefCounted

## 铜钱配色与反面「石阴」可变配色变体（纯数据 / 纯函数叶子）：
## 默认变体 "stone" = 冷石灰灰阶（2026-12-28 用户拍板，原暗铜 "copper" 保留可切换）；
## 变体 "verdigris" = 青绿铜锈。只替换反面配色，几何 / 时间轴不变。
## 由 coin_flip_face_art.gd 读取；反面小字「反」按变体配色（stone 用深墨 #12171b + 更深墨描边 #0b0f12，与灰底 6.3:1+）。
## 正面「卵阳」与朱砂大字 / 倍率色不受变体影响。

const COPPER := Color("#b0843f")
const COPPER_LIGHT := Color("#d9b56b")
const COPPER_DARK := Color("#7a5526")
## 反面暗铜 = COPPER 混约 22% 墨（≈#8d6c34），明度比正面亮铜低一档。
const COPPER_TAILS := Color("#8d6c34")
const GOLD := Color("#c8a45e")
const IVORY := Color("#f3ecd7")
const INK := Color("#242b24")

## 默认变体："stone"（2026-12-28 用户拍板）；"copper" / "verdigris" 保留可切换。
const DEFAULT_VARIANT := "stone"
const VARIANTS := ["copper", "stone", "verdigris"]

## 原暗铜（保留可选，非默认）。
const PALETTE_COPPER := {
	"base": COPPER_TAILS,
	"rim": COPPER_DARK,
	"inner_shadow": COPPER_DARK,
	"ring": GOLD,
	"ring_lip": COPPER_DARK,
	"hole_edge": GOLD,
	"chip": INK,
	"crack": INK,
	"edge": COPPER_LIGHT,
	"glyph": IVORY,
	"glyph_outline": INK,
	"glyph_outline_ratio": 0.05,
}

## 默认变体「灰」：冷石灰灰阶（灰蓝调略偏冷）；明度比正面亮铜略亮一档，色相冷暖相反。
## 反面小字「反」= 近黑冷墨 #12171b（与灰底对比 6.3:1，比裂纹 #2c3237 更深一档）；
## 描边同色系更深 #0b0f12 加粗字重（0.06r），避免在 48–59px 细笔画发虚，也不与灰底混淆。
const PALETTE_STONE := {
	"base": Color("#939aa0"),
	"rim": Color("#5b6268"),
	"inner_shadow": Color("#5b6268"),
	"ring": Color("#cfd5d8"),
	"ring_lip": Color("#4c5358"),
	"hole_edge": Color("#cfd5d8"),
	"chip": Color("#2c3237"),
	"crack": Color("#2c3237"),
	"edge": Color("#dfe4e6"),
	"glyph": Color("#12171b"),
	"glyph_outline": Color("#0b0f12"),
	"glyph_outline_ratio": 0.06,
}

## 变体「铜绿锈」：青绿铜锈底 + 淡铜绿凸起环 / 亮边 + 深墨绿裂纹 / 凹刻；小字保持象牙白。
const PALETTE_VERDIGRIS := {
	"base": Color("#5f8f77"),
	"rim": Color("#3c6655"),
	"inner_shadow": Color("#3c6655"),
	"ring": Color("#b3cebc"),
	"ring_lip": Color("#2f5747"),
	"hole_edge": Color("#b3cebc"),
	"chip": Color("#1d352b"),
	"crack": Color("#1d352b"),
	"edge": Color("#b3cebc"),
	"glyph": IVORY,
	"glyph_outline": INK,
	"glyph_outline_ratio": 0.05,
}

static var _variant := DEFAULT_VARIANT


## 当前反面配色变体名（"copper" / "stone" / "verdigris"）。
static func variant() -> String:
	return _variant


## 切换反面配色变体（未知值回落默认）；纯表现层，仅影响反面绘制。
static func set_variant(next_variant: String) -> void:
	_variant = next_variant if VARIANTS.has(next_variant) else DEFAULT_VARIANT


static func reset_variant() -> void:
	_variant = DEFAULT_VARIANT


## 取反面配色表（name 为空用当前变体）。
static func palette(name := "") -> Dictionary:
	var key := name if name != "" else _variant
	if key == "copper":
		return PALETTE_COPPER
	if key == "verdigris":
		return PALETTE_VERDIGRIS
	return PALETTE_STONE


## 感知明度（Rec.601 近似，0..255）。
static func luma(color: Color) -> float:
	return (color.r * 0.299 + color.g * 0.587 + color.b * 0.114) * 255.0


## 色相（度, 0..360），低饱和灰色色相参考意义较弱。
static func hue_deg(color: Color) -> float:
	return fposmod(rad_to_deg(atan2(sqrt(3.0) * (color.g - color.b), 2.0 * color.r - color.g - color.b)), 360.0)


## WCAG 2.x 对比度（1..21）：两色相对亮度之比，用于小字可读性断言与汇报。
static func contrast_ratio(a: Color, b: Color) -> float:
	var la := relative_luminance(a)
	var lb := relative_luminance(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)


## WCAG 2.x 相对亮度（sRGB 线性化后加权）。
static func relative_luminance(color: Color) -> float:
	return (0.2126 * _linear(color.r) + 0.7152 * _linear(color.g) + 0.0722 * _linear(color.b))


static func _linear(channel: float) -> float:
	var c := clampf(channel, 0.0, 1.0)
	if c <= 0.04045:
		return c / 12.92
	return pow((c + 0.055) / 1.055, 2.4)
