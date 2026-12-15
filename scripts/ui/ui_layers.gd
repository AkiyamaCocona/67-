extends RefCounted

## 屏幕级 UI 层级表（全局唯一来源）。
##
## 视图里的 z_index 一律从这里取，禁止再写数字字面量。
## 分层原则（从低到高）：
##   对局内容 < 操作层（拖拽/铲子） < 悬停提示 < 主动上下文面板
##   < 宝箱动画/浮层 < toast/设置
##
## 注意：面板内部子节点的 z_index 是相对父节点的（z_as_relative），
## 不属于本表。例如技能描述框在技能菜单内用 20、宝箱浮层里的按钮用 1/2。

# --- 对局内 ---
const ATTACK_ARROW := 1100
const BENCH := 1200
const SHOP := 1500
const GOLD_PURSE := 1550
const RIGHT_COLUMN := 1600
const WAREHOUSE_TAB := 1610
const TURN_HUD := 2000

# --- 全局覆盖层 ---
## 三合落点提示：当前低于铲子（无几何重叠），保持现状，待单独确认。
const MERGE_PROMPT := 3000
const MERGE_ANIMATION := 3300
const BENCH_SWAP := 3450
const DRAG_SHADOW := 3500
## 与拖拽层同值：两者不共存，同值时靠树顺序；保持现状，待单独确认。
const MATCH_RESULT := 3500
const SELL_SHOVEL := 3600
## 被动悬停提示（棋子介绍框）。
const HOVER_HINT := 3620
## 主动上下文面板（英雄/棋子技能菜单）。
const SKILL_MENU := 3630
const CHEST_ANIMATION := 3650
const CHEST_OVERLAY := 3700
## 技能选目标聚焦层：压暗全屏，并在暗层之上重绘目标高亮与提示。
const TARGETING_FOCUS := 3750
## 悬停/瞄准中的合法目标棋子：临时抬到暗层之上保持全亮。
const TARGETING_HOVER_PIECE := 3751
## 聚焦期间瞄准箭头临时提升到这里，保证箭头不被压暗。
const TARGETING_ARROW := 3752
const TOAST := 3800
const SETTINGS := 4000

## 从低到高的绘制顺序，测试用它断言不递减。
const ORDER := [
	ATTACK_ARROW,
	BENCH,
	SHOP,
	GOLD_PURSE,
	RIGHT_COLUMN,
	WAREHOUSE_TAB,
	TURN_HUD,
	MERGE_PROMPT,
	MERGE_ANIMATION,
	BENCH_SWAP,
	DRAG_SHADOW,
	MATCH_RESULT,
	SELL_SHOVEL,
	HOVER_HINT,
	SKILL_MENU,
	CHEST_ANIMATION,
	CHEST_OVERLAY,
	TARGETING_FOCUS,
	TARGETING_HOVER_PIECE,
	TARGETING_ARROW,
	TOAST,
	SETTINGS,
]
