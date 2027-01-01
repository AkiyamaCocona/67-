# AGENTS.md — 67战棋 AI 协作入口

> 任何 AI 会话开始前先读这里，再按需读 `docs/` 的相关章节。
> 不要一次喂全部文档；只喂当前任务相关片段。
> **现行口径唯一权威源 = `docs/现行口径.md`；本文件与它冲突时以它为准。决策链见 `docs/decisions-索引.md`；历史全文见 `docs/archive/`。**

## 1. 项目一句话

回合制策略棋类：**双方交替完整回合；每回合商店买一次性棋子 → 部署到 8×8 棋盘 → 在行动窗口内任意顺序操控棋子 → 击杀对方英雄**。
Godot 4.7，GDScript，Windows PC 优先。
对战入口：**单机沙盒 / 热座 / 局域网 / Steam**；规则一致，只有控制方式、传输和棋盘视角不同。

## 2. 当前规则基线（入口摘要；细节以 `docs/现行口径.md`、`docs/01`、`docs/02`、`docs/decisions-索引.md` 为准）

- **D11 = 方案 B / D1 = 英雄胜负 / D2 = 当前方任意顺序**：双方交替完整回合（A 买→放→打，然后 B）；双方各 1 枚英雄，英雄死亡立即结束对局，同批次死亡平局；只有 `active_side` 的棋子可行动，对方不激活，不是「逐枚排队」。
- **回合结构**：`TURN_START → 行动窗口 → TURN_END`。**没有独立商店/部署/激活阶段，没有激活队列**；商店（购买/出售/刷新/升级）、部署、移动、普攻、主动/免费技能都在行动窗口内任意交叉。默认每枚棋子每回合最多执行一种行动：移动 / 普攻 / 使用主动技能（商店/部署不消耗棋子行动）；沙盒「立即行动」默认关闭。
- **Q13 B 冻结基线（现行权威，2026-12-31 定稿；见 `decisions/0055` §6、`docs/待确认机制.md` §34）**：冻结 = 什么都不能动，英雄与普通棋子同一套，禁移动 / 普攻 / 耗行动技能 / 免费技能（`action_cost:"none"`）/ 英雄技能；自动消耗本回合行动；默认 1 回合（拥有者相对完整回合），自冻显式 2 回合；只锁棋子行动，不锁商店 / 部署 / 备战席 / 三合落点 / 宝箱；与召唤失调 / 定身术 / 护罩并存互不顶替；三合 / 出售 / 死亡 / 救命毫毛救回清除；被冻结仍可被攻击选中、不免伤；七十二变按当前形态判定。定身术保留独立状态、连续限制、巨「定」表现与 format 22 字段；旧「英雄冻结可放技能 / 普通棋子冻结不能放技能 / 冻结实现暂缓 / N16 冻结基线不变」标历史。
- **召唤失调与免费技能**：新上阵/新召唤当回合不能移动 / 普攻 / 使用消耗行动的技能，可触发回合结束效果；带「先攻」词条者除外。`action_cost:"none"` 的免费技能（筋斗云、火眼金睛、续杯、炎之三分）无视召唤失调，但仍受 Q13 B 冻结限制。
- **默认不反击**：全局默认不反击；**明确例外** = 通用关键词「反击」`counterattack`（保安 `bao_an`，2026-12-28 用户下单确认）：实际掉血且仍有在场存活敌方来源时反击一次，该攻击及引发荆棘不再触发任何反击（最大深度 1）；细节按推荐默认实现、待用户拍板（`decisions/0045` / `待确认机制.md` §24）。
- **英雄优先 / H1**：英雄独立点数 HP（默认 30）；对英雄伤害 = 攻击方 `rarity` 点数，适用所有来源；英雄默认免疫即死/斩杀、百分比伤害、最大生命削减、直接移除/放逐、易伤；默认不免疫普通伤害、冻结、减攻；英雄不可装备宝器、不可出售/下场/复活；普通棋子死亡永久移除（D3）；无玩家生命值/掉血；D12 无回合自动回血；D9 双方各 30 回合平局。未确认的 H1a 细节见 `docs/待确认机制.md` H1a。
- **属性**：所有单位只有 `hp / atk / mov / rng`；`def / res` 已删除。
- **购买 / 部署 / 商店**：普通棋子售价 3 金（测试口径，正式数值待平衡）；共享池按剩余份数加权、刷出即占用、未买刷掉退回、可锁定、1–5 星升级费 6/10/15/21 且回合结束降价；按住左键把商店棋子拖到**友方区域空格**或备战席空位；**友方区域 = 己方最下两行**（`player` row 6–7、`enemy` row 0–1；联机 180° 翻转只改显示不改核心坐标）；备战席棋子在自己回合内可拖回友方区域。三合、出售（所有星级 1 金 / 返池 1/3/9 / 铲子拖拽）、备战席内移动与交换已接；三合宝箱已接；**棋盘→备战席不做**。
- **棋盘上限与备战席解锁**：棋盘普通棋子（不含英雄）初始上限 **7**，每解锁 1 备战格 +1，最高 11；备战席 8 格、右侧 4 格开局上锁，按 **6 → 2 → 7 → 3** 顺序解锁，费用 **2 / 4 / 8 / 16 金**；锁格不放棋子/宝箱、不参与三合落点；达上限拖到棋盘提示「棋盘上限已满」；三合 `pending_merge` 落点暂不受上限限制（待确认）。
- **经济**：E1 = +1 按每个玩家自己的回合计数；测试模式每己方回合重置 100 金、正式模式 3→10 金、回合开始重置不结转、无利息/连胜；无持有上限；肾王 `shen_wang` 被动「补肾」按星级永久累加每回合金币上限、总上限 `min(基础 + max(0, bonus), 999)`；胖子 `pang_zi` 临时金币仅本回合可用、不结转、不计上限。S19 酒馆经济新入口（`battlegrounds_economy.json`）：`base_cap(t)=min(3+(own_turn_index-1),15)`、`gold(t)=min(base_cap(t)+max(0,gold_cap_bonus),999)`，仅大厅第 5 卡使用，其余入口不变。
- **联机基线（v0.1 + 默认同步指示）**：入口为主大厅选单机沙盒 / 热座 / 局域网 / Steam；**主机权威 + 全量快照**，客机只发命令、应用快照，禁止本地执行/预测/回滚；v1 房主先手、不做掉线重连（客机掉线即中断默认剩余方胜、房主掉线客机回菜单）；隐藏信息 = 商店 5 格与锁定状态私有、共享池剩余份数私有，棋盘/英雄/金币/商店星级/备战席/售罄公开；在线棋盘按 `local_side` 180° 翻转只翻视图，单机不翻转；统一入口 `main.tscn`；**默认联机同步**：除用户明确指定「只做单机」外，新功能必须同时给出命令/快照/隐藏信息/断线表现并实现到可用层级。
- **现行落地口径（2027-01-01）**：快照 **`FORMAT_VERSION = 37` / `ACCEPTED_FORMATS = [36, 37]`**、协议 **`net_protocol.VERSION = 4`**；普通棋子 **18 枚**、商店池 **17 枚**、外部 4 图齐全 **5 枚**、启动缺图提醒 **13 枚**（含 `zhe_yu`）；最新已确认阶段验收全量 **1718 passed / 0 failed**（S28 阶段；S20 基线 1710，+8 属并发工作区其他改动；见 `docs/现行口径.md` §4）。端口：经典 LAN **27015 / 27016**（`standard_lan`）、酒馆经济 LAN **27017 / 27018**（`bg_economy`，`mode_tag` 双保险隔离）、S20 `zhe_yu` LAN **27053**（27052 已被 S24 占用，不得用）。

## 3. 当前阶段

- 视觉原型已完成：8×8 棋盘、6 套盘面、水墨 UI、设置面板；已有 `data/` 骨架、`ConfigDB` 校验、headless 测试运行器、`core/model` + `core/rules`、热座原型、启动联机大厅（LAN 发现/满 2 自动开局、Steam 准备/房主开始），以及**联机双方进入 `main.tscn` 同一棋盘**（客机视角翻转；回合、移动、商店、部署、三合、出售、宝箱、全棋子攻击、技能与表现队列均已同步接入）。
- 规则与实现以 `docs/现行口径.md`、`docs/decisions-索引.md` 与 `docs/待确认机制.md` 为准；**历史阶段明细与巨型版本行见 `docs/archive/AGENTS-旧版全文.md`、`docs/archive/主文档巨型版本行归档.md`、`docs/archive/待确认机制-旧版全文.md`、`docs/archive/待确认机制-17至33归档.md`**，本节不复述历史时点数字。
- **现行快照 format 37（S20 哲宇·炎之男 `zhe_yu` + Q13 B 冻结基线全面修订）**：`FORMAT_VERSION=37` / `ACCEPTED_FORMATS=[36,37]`、协议 VERSION 4 不变；顶层公开全量累积 `three_point_seq / three_point_events[]`（恰好 17 字段 `type/caster_id/target_id/cell/target_cell/hit/buffed/chase/dodged/immune/chance/roll/multiplier/damage/hp_lost/target_hp/frozen_turns`）+ `freeze_seq / freeze_events[]`（恰好 9 字段 `type/caster_id/unit_id/side/owner_side/reason/remaining_turns/effect_id/cell`）、`units[].next_shot_buff` / `frozen_turns`，4 新叶 `core/net/match_snapshot_{format,capture,validate,apply}_zheyu.gd`；无新命令 / 无新同步 signal / 无新隐藏信息 / 随机归房主 `three_point_rng`；客机按公开事件切片回放，不本地掷骰/预测/回滚；新 LAN 端口 **27053**。规则与验收见 `decisions/0055` §4–§6 / §9、`待确认机制.md` §34、`docs/11` §7.17、`docs/08` §3.7W；**无新增待用户拍板规则**。
- **S20 已实现并复核通过**（核心+单测 / 主场景可玩 / 联机可玩 LAN 双进程验证，已接入 `main.tscn`；全量 **1710/0**、集成 **58/0**、冒烟 OK、LAN 27053 2/2 + 6 项串行回归、旧 LAN 脚本 format 37 迁移全 exit=0；未提交（工作区）/ 未 push；`zhe_yu` 1★ 40/50/60 命中、2★ 落后 +10%/×1.5、3★ 免费 3 金 90%/×3.0、击杀敌方自冻 2 回合；`three_point_rng` 房主权威）。
- **S28「介绍框仅在纯鼠标悬停观察时弹出」已实现并完成最终复验（2027-01-01 用户拍板；主场景可玩 + 联机主机/客机同一本地门禁）**：三处 `UiLayers.HOVER_HINT=3620` 宣纸介绍栏（棋子 / 安检墙 / 地面宝器）统一走 `scripts/ui/hover_hint_guard.gd`（S28 初版 59 → S28b **57** 行）`allowed()`；一按住左键即禁弹且已弹框立即收起，操作结束不自动重弹、须「移开再移回」才弹；禁弹叠加左键旗标（含 200ms 长按待判定 / `attack_gesture.is_aiming()` 拉箭）+ 原有全部门禁 + `_combat_visuals.is_busy()` / `pending_merge` / `pending_chest` + 防御性瞬时锁（备战席交换动画 / 宝箱飞行 / 联机 `_pending` / 加载层活跃；**不含仓库面板打开状态**，见下方 S28b）；不按回合归属判断，敌方回合纯悬停仍可弹；原生 `tooltip_text` 不算、原生行为不动，其余操作反馈不误禁；无新命令 / 新快照字段 / 新同步 signal / 新隐藏信息，协议 VERSION 4 / format 37 / 核心坐标 / 180° 只翻视图 / 断线语义不变；`scripts/main_input_router.gd` 110→117→**123**（G2 `is_left_button_down()` 为测试注入旗标优先 + `Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)` 引擎态兜底窗口外松开，`on_input()` 增 `InputEventMouseMotion` 无左键 `button_mask` 清零并置于设置/宝箱挡板早退前；S28b 增 `on_drag_released()` 仅清旗标不主动重弹）；`--filter=info` 58/0、全量 **1718/0**（基线 1710，+8 属并发工作区其他改动；既有 `test_status_seal_rules.gd:189` 脚本错误为基线噪声）、冒烟 OK（缺图 13）、**最终集成 59/0**（`main_hover_hint_guard_check.gd` **542 行 / 5.62s PASS**，本轮 `main_immobilize_check.gd` 亦 PASS；M2 失焦与挡板按压旗标、G3 拉箭单持 / 原生 tooltip 与非介绍反馈不误禁 / 180° 镜像映射均已补断言）、`git diff --check -- scripts tests` exit=0；独立 tester 此前验收全量 1718/0、冒烟 OK、集成首跑 **58/1**（唯一失败 `main_immobilize_check.gd` 属既有 flaky，过滤复跑 1/0 PASS）、新检查 5.41s PASS、LAN 严格串行 attack/ability 2/2 逐行一致、变异有效性 3/3、`git diff --check` exit=0；最终增量轮未跑 LAN；归档 §25.2 B13「攻击瞄准中可显示」作废，其余展示内容项仍待拍板；见 `decisions/0056` / `docs/现行口径.md` §4–§5 / `docs/06` §5.5.4f / §5.5.4p / §5.5.5 / §5.5.6 / §13 v1.43–v1.44 / `docs/13` §3 / §5 / `docs/08` §3.7X / `docs/待确认机制.md` §35（未 commit / 未 push）。
- **S28b「棋子仓库拖放后介绍栏失效」修复已落地、自测通过并经独立 tester 验收通过（2027-01-01，`tester ses_d307a007dffeuwHPTk2h9ozJxI` 结论「通过，无阻断缺陷」；主场景可玩 + 联机同门禁不变，纯表现层）**：根因① `scripts/ui/hover_hint_guard.gd` 原 `_has_open_overlay()` 含 `_warehouse.is_open()`，而沙盒棋子仓库拖棋到棋盘后设计为保持打开以便连续生成（`sandbox_warehouse.gd:118`），致三处 `HOVER_HINT=3620` 介绍栏永久禁弹；修复 `hover_hint_guard.gd` 59→**57** 行删除该门禁，S28 门禁矩阵**不含仓库面板打开状态**，仓库开着时纯悬停介绍栏照常可弹、拖拽中仍由 `_drag_source` + 左键旗标禁弹。根因② `scripts/ui/piece_drag_layer.gd:198-203` 拖拽层 `_input` 先于 `main._input` 收到左键 release 并 `set_input_as_handled()` 吞掉，致 `main_input_router._left_button_down` 残留；修复 `scripts/main_input_router.gd` 117→**123** 新增 `on_drag_released()` 仅清旗标不主动重弹，由 `scripts/main_drop_controller.gd` 136→**139**（`on_drag_dropped()`）与 `scripts/main_sell_controller.gd` 317→**320**（`on_dropped()`）调用，覆盖仓库 / 商店 / 备战席拖拽与出售铲子同类路径。新回归 `tests/integration/main_hover_hint_guard_check.gd` 542→**610** 行新增 `_check_warehouse_drag_then_hover()`（真实 `root.push_input` 仓库拖放到棋盘，断言拖拽中禁弹、落点后旗标与拖拽状态清零、仓库仍开、松手不自动重弹、移开再移回五类来源全弹）；S28 其余拍板口径全不变（左键按住 / 攻击瞄准 / 技能瞄准 / 表现全锁 / `pending_merge` / `pending_chest` / 原浮层门禁保留，原生 `tooltip_text` 不算，敌方回合纯悬停可弹，主机 / 客机本地一致，无新命令 / 快照字段 / 同步 signal / 隐藏信息，协议 VERSION 4 / format 37 不变）；`coder-ui` 串行自测：`--filter=info` 58/0、全量 **1718/0**（既有 `test_status_seal_rules.gd:189` 基线噪声）、冒烟 OK（缺图 13）、集成 **59/0**（新检查 **6.19s PASS**、`main_sandbox_check` PASS）、`git diff --check -- scripts tests` exit=0（自测未跑 LAN）；**独立 tester `ses_d307a007dffeuwHPTk2h9ozJxI` 严格串行验收通过（无阻断缺陷）**：`--filter=info` 58/0、全量 **1718/0**、冒烟 OK（缺图 13）、集成 **59/0**（`main_hover_hint_guard_check.gd` **6.27s PASS**、`main_sandbox_check.gd` **3.78s PASS**）、LAN 严格串行 **2/2**（`run_lan_attack_pair.ps1` 27017 客机 6 条 `LAN_ATTACK_CLIENT_VISUAL` 含两条风怒真伤逐行一致、`run_lan_shop_pair.ps1` 27015 升级/折扣/金币 94/94 双侧一致；未用 27052）、变异有效性 **2/2**（复辟 `_warehouse.is_open()` / 删除 `main_drop_controller.gd` `on_drag_released()` 均触发断言失败，`%TEMP%\opencode\s28b_mutation` 临时副本已清理）、`git diff --check -- scripts tests` exit=0；实质核查：仓库拖放全路径真实 `root.push_input` 覆盖、S28 门禁逐项未回退、`core/data/autoload/scripts/net/scenes` 零改动、协议 VERSION 4 / format 37 / `ACCEPTED_FORMATS=[36,37]` 不变、行数与自报一致；与自报差异仅新检查 6.27s vs 6.19s 计时波动与额外补跑 LAN 2/2，无功能性差异；既有非致命噪声 `test_status_seal_rules.gd:189` 与退出期 3 ObjectDB / 1 resource 夹具噪声；非阻断观察：`on_drag_cancelled()`（右键 / ESC 取消拖拽）未调 `on_drag_released()`，靠无左键位移兜底与失焦清零清残留旗标、不会永久锁死，商店 / 备战席 / 铲子落点旗标清零由接线与调用保证、自动断言仅仓库路径显式检查旗标；未 commit / 未 push；见 `decisions/0056` §2 / §4、`docs/现行口径.md` §4–§5、`docs/06` §5.5.4f / §5.5.5 / §13 v1.44、`docs/13` §3 / §5 第 9 条、`docs/08` §3.7X、`docs/待确认机制.md` §35.2。
- **S26 引用环修复已验收闭合**：`main_skill_targeting` ↔ `skill_target_commit` 双向 RefCounted 环已断（`skill_target_commit.gd` 改 `setup(main)` 去强回指 + `skill_target_error_text.gd` 叶子），压测 23→0、节点/孤儿 0；`main_online_session.gd` 断线守卫前置；headless 退出 795/232 属测试夹具噪声，debug zip OOM 属 OpenCode 应用侧。
- **S19 酒馆经济 LAN + S22 大厅 LAN 面板路径修复**：协议 VERSION 3→4、端口 27017/27018 + `mode_tag` 双保险隔离、大厅第 5 卡；S22 直接根因 `lobby.gd` 树序遮挡（已 `move_child(_panel_layer,-1)` 修）+ `lan_flow.gd` 全 bind 错误 0.5s 重试 + `lan_panel.gd::_restore_browse()`；已提交 `7d10e5f`（未 push）。**S24** 联机拖商店「胖子」崩溃已修（27052 已被其 `run_lan_shop_bench_drag_pair.ps1` 占用）；**S25 文档彻底瘦身**阶段 A 已回写本文件 / `待确认机制.md` / `decisions-索引.md` / `README.md` / `现行口径.md`，阶段 A+B 已落盘，两份续档见 `docs/README.md`。
- **内容规模与表现**：普通棋子 18 枚（不含分身 `monkey_king_clone`），已有外部 4 图 5 枚（猴哥 / 卵神 / 保安 / 小雪 / 肾王），其余 13 枚缺图回退矢量徽记、启动缺图提醒 13 枚；表现队列串行 + 输入全锁 + 1s 兜底；180° 只翻格位不旋转贴图/文字；介绍框 3620 > 铲子 3600 < 宝箱浮层 3700 / 设置 4000；战斗表现、棋子介绍框、商店宽卡、三合宝箱、结算重赛、英雄技能菜单、猴哥筋斗云与 3★ 四项强化（救命毫毛 / 金刚不坏 / 法天象地 / 身外化身）、卵神 / 保安与反击 / 安检墙 / 小雪 / 肾王 / 贝宁与犀玉 / 胖子与奶茶妹 / 峰哥 / 哲宇均已接入 `main.tscn`（细节与验收数字见 `decisions/` 与 `docs/08`）。
- **待确认**：先查 `docs/待确认机制.md` §2 状态总览与对应节；未确认项不得实现、不得写成已确认。当前挂起：S23 小鹿（待确认/挂起未落地）、S24 工作区进行中（不写已验收/已提交）、`docs/待确认机制.md` 中 §24–§31 推荐默认待拍板项与 §34.3 G1–G8 已知边缘；单机沙盒「增减 buff（沙盒调整）」仅单机、不做联机（`decisions/0049` / `待确认机制.md` §28）。

## 4. 先读哪些

| 任务 | 必读 |
|---|---|
| 任何任务 | `docs/00-愿景简报.md`、`docs/04-代码规范与工程约定.md` |
| 现行口径 / 决策索引 / 历史归档 | `docs/现行口径.md`（唯一权威源，冲突以此为准）、`docs/decisions-索引.md`、`docs/archive/` |
| 玩法/规则 | `docs/01-游戏设计文档.md`、`docs/02-战斗规则与结算规范.md` |
| 架构/重构 | `docs/03-技术架构备忘.md` |
| 数据/棋子/英雄 | `docs/05-数据与配置规范.md` |
| UI/美术 | `docs/06-视觉与美术风格指南.md`、`docs/07-资产仓库规范.md` |
| 测试 | `docs/08-测试与验收规范.md` |
| 联机/沙盒/棋盘翻转 | `docs/11-联机与对战模式.md`、`docs/decisions/0009-联机权威模型与传输分层.md` |
| 新机制/描述不清 | `docs/待确认机制.md`（先登记，确认后再做） |
| 操作健壮性/防双击 | `docs/13-操作健壮性规范.md`（守卫矩阵、冷却、四层防线） |
| 未来功能/路线图 | `docs/12-未来功能路线图.md`（**默认不读**；仅当用户点名某项未来功能或要求排期时读；禁止据此预留代码） |
| 任务上下文 | `docs/prompts/任务上下文模板.md` |

## 5. 硬规则（不可违反）

0. **规则必须由用户确认**：AI 不得擅自新增/修改任何规则、数值、阶段、默认值、边界或机制。只能提出方案；未确认前登记到 `docs/待确认机制.md`，不得实现。禁止用「合理默认」「大家都这样」「自走棋/炉石也是这样」代替用户确认。
1. **分层**：`scenes/scripts → autoload → core → data`，只能单向。
2. **core 不碰场景树**：禁止 `Node`、`get_node`、`SceneTree`、`Input`、`OS`、`Time`、文件 IO。
3. **数据驱动**：棋子/英雄/技能/状态/商店/经济进 `data/`；禁止 `if piece.id == "xxx"`。
4. **确定性**：核心禁止 `randi/randf/shuffle`；随机走 `BattleRNG`，记录种子。
5. **命令模式**：UI 不直接改 `hp/gold/board`；发命令，由核心校验。
6. **英雄优先**：英雄死亡 → `hero_dead[side]` → `HERO_CHECK` → 对局结束；不可出售/下场/复活。
7. **一次性棋子**：普通棋子死亡 → 从棋盘/名单永久移除；禁止隐藏 `bench` 或 `revive`。
8. **回合归属**：只有 `active_side` 的棋子可在行动窗口内行动；对方不行动。
9. **召唤失调**：新上阵/新召唤当回合不能移动/普攻/使用消耗行动的技能；可触发回合结束效果。带「先攻」词条的棋子除外（当回合可行动，但不增加行动次数）。`action_cost: "none"` 的免费技能（筋斗云、火眼金睛）**无视召唤失调**，可使用但仍不能移动/普攻。
10. **每回合一种行动**：默认状态下，每枚棋子每回合最多执行一种行动：移动/普攻/使用主动技能，回合结束前未执行上述操作称为“未行动”；一般不能移动后攻击。
11. **默认不反击**：攻击敌方棋子/英雄不自动触发荆棘；反击是未来可选机制。**例外（2026-12-28 用户下单确认）**：通用关键词「反击」`counterattack` 是明确例外——拥有该关键词的单位受到伤害且实际掉血后，若有仍在场存活的敌方来源则反击一次伤害来源；**该攻击及其引发的荆棘不再触发任何反击**（无链、最大深度 1）；全局默认不反击不变；细节按推荐默认实现、待用户拍板（见 `decisions/0045` / `docs/02` §6.9p / `docs/待确认机制.md` §24）。
12. **死亡后置**：先 `pending_death`，批次结束统一 `DEATH_CHECK`（见 `docs/02` §14）。
13. **顺序固定**：伤害、触发、状态、队列按 `docs/02`；不要凭感觉改。
14. **拆分阈值**：视图 >300 行 / 核心 >400 行 / 函数 >50 行 / 嵌套 >4 层 → 必须拆。
15. **加东西先看清单**：新增棋子看 `docs/04` §17.1；新增英雄看 §17.1A；新增联机/模式看 §17.7；新增系统看 §17.3。
16. **回写文档**：规则/数据/架构变了，更新对应文档，不留在聊天里。
17. **未定义机制**：先在 `docs/待确认机制.md` 登记并提问；确认细节前不得实现。禁止用「合理默认」偷偷做。
18. **联机只传命令/快照**：房主执行规则；客机只发命令、应用快照；禁止客机本地执行、预测、回滚。
19. **联机入口唯一**：UI 只走 `NetSession`；禁止在视图里直接 `rpc`/`multiplayer`/改 peer。
20. **沙盒隔离**：破解棋子库/免费放置只在 `SOLO_SANDBOX` 生效；联机命令一律拒绝。
21. **视角只翻转视图**：在线棋盘按 `local_side` 翻转，单机不翻转；禁止改 `MatchState` 坐标，禁止旋转棋子贴图/文字。
22. **断线 v1 不重连**：客机掉线立即结束（默认剩余方胜），房主掉线客机回菜单；不要偷偷加暂停/重连逻辑。
23. **阶段收尾**：每个阶段完成后按 `§9.1` 走完「列清单 → 用户确认 → 回写文档 → 跑测试 → 一次提交」；未确认的规则不写进正文，只登记 `docs/待确认机制.md`。
24. **默认联机同步**：除用户明确指定「只做单机」外，任何新功能都必须同时给出联机方案（命令、快照、隐藏信息、断线表现）并实现到可用层级；不能只做本地然后默认算完成（见 `docs/11` §1.3）。

## 6. 新增普通棋子：只动这些

1. `data/pieces/<faction>/<piece_id>.json`
2. `data/abilities/<ability_id>.json`（新技能才建）
3. `data/statuses/<status_id>.json`（新状态才建）
4. `data/shop_pools/<pool_id>.json`（加入池/份数）
5. `data/localization/zh_CN.csv`（名称/描述键）
6. `assets/art/pieces/<faction>/<piece_id>/icon.png`（+ portrait 可选；当前矢量阶段可缺，改用 `visual.motif`）
7. `tests/unit/pieces/test_<piece_id>.gd`
8. 更新 `docs/01` 内容清单、`docs/07` 资产清单

> 当前已落地普通棋子 **18 枚（2027-01-01 更新）**的 `visual.motif` 为 `blade` / `orb` / `brush` / `jade_sword` / `dragon` / `monkey` / `root` / `ink_eye`（目涅）/ `egg_stone`（卵神）/ `guard`（保安）/ `penguin`（小雪）/ `kidney`（肾王，纯程序 `piece_emblem_kidney.gd`，2026-12-30 外部 4 图落位后仍作缺图回退；`penguin` 2026-12-29 外部 4 图落位后仍作缺图回退）/ `shell`（贝宁，`piece_emblem_shell.gd` 162 行）/ `rhino_jade`（犀玉，`piece_emblem_rhino_jade.gd` 166 行）/ `chubby`（胖子，`piece_emblem_chubby.gd` 167 行）/ `milk_tea`（奶茶妹，`piece_emblem_milk_tea.gd` 182 行）/ `peak`（峰哥，`piece_emblem_peak.gd` 147 行，墨峰 + 金线 + 圣盾意象，无外部 4 图、走缺图回退）/ `basketball`（哲宇·炎之男，`piece_emblem_basketball.gd` 110 行纯程序篮球矢量徽记，无外部 4 图、走缺图回退）——**2026-12-31 新棋子峰哥 `feng_ge`**（无外部 4 图、走缺图回退；普通棋子 16→17 枚、启动缺图提醒 11→12 枚含 `feng_ge`；**历史（2026-12-30）**：贝宁 / 犀玉与胖子 / 奶茶妹加入，`piece_emblems.gd` 298 → 202 行，`ink_eye` 实现抽至 `piece_emblem_ink_eye.gd` 115 行、wrapper 保留）；新棋子优先复用已有徽记，只有新增图案时才新增徽记叶文件并改 `scripts/art/piece_emblems.gd`。**S20 哲宇·炎之男 `zhe_yu` 已实现并复核通过（2027-01-01）**：普通棋子 **17→18 枚**、商店池 **16→17 枚**、启动缺图提醒 **12→13 枚**含 `zhe_yu`；`visual {motif:"basketball",theme:"earth"}` 纯程序篮球矢量徽记 `piece_emblem_basketball.gd`(110)、无外部 4 图；见 `decisions/0055` §9。

**通常不改 `core/`。** 需要改核心 = 效果类型不够通用，先走「新增效果类型」流程。

> 单机沙盒的破解棋子库自动列出新棋子，不需要额外配置；联机仍必须进 `shop_pools` 才能被商店抽到。

## 7. 新增英雄：只动这些

1. `data/heroes/<hero_id>.json`
2. `data/abilities/<ability_id>.json`（新技能才建）
3. `data/match/<match_id>.json`（分配给某方）
4. `data/localization/zh_CN.csv`
5. `assets/art/heroes/<faction>/<hero_id>/icon.png`、`portrait.png`、`base_ring.png`
6. `tests/unit/heroes/test_<hero_id>.gd`
7. 更新 `docs/01` 英雄清单、`docs/07` 资产清单

英雄约束：`is_hero=true`、`cost=0`、不进商店、不可出售/下场/复活；死亡即结束对局。

## 8. 常用命令

```bash
# 运行项目
godot --path .

# 运行测试
godot --headless --path . -s tests/test_runner.gd

# 过滤
godot --headless --path . -s tests/test_runner.gd -- --filter=net

# 场景冒烟（拆分/接线类改动必跑；单元测试不加载完整主场景）
pwsh -File tests/smoke/run_scene_smoke.ps1

# 集成检查（tests/integration/*_check.gd；逐项子进程 + 超时 + 脚本错误扫描）
pwsh -File tests/integration/run_integration_checks.ps1

# 大厅 LAN 双进程（自动开局 / 真实 UI / 广播发现）
pwsh -File tests/net/run_lan_lobby_pair.ps1
pwsh -File tests/net/run_lan_ui_pair.ps1
pwsh -File tests/net/run_lan_discovery_pair.ps1
pwsh -File tests/net/run_lan_turn_pair.ps1
pwsh -File tests/net/run_lan_move_pair.ps1
pwsh -File tests/net/run_lan_shop_pair.ps1
pwsh -File tests/net/run_lan_shop_pool_pair.ps1
pwsh -File tests/net/run_lan_purchase_pair.ps1
pwsh -File tests/net/run_lan_merge_pair.ps1
pwsh -File tests/net/run_lan_chest_pair.ps1
pwsh -File tests/net/run_lan_attack_pair.ps1
pwsh -File tests/net/run_lan_ability_pair.ps1
pwsh -File tests/net/run_lan_cloud_pair.ps1
pwsh -File tests/net/run_lan_stealth_pair.ps1
pwsh -File tests/net/run_lan_huoyan_pair.ps1
pwsh -File tests/net/run_lan_qishier_pair.ps1
pwsh -File tests/net/run_lan_huadi_pair.ps1
pwsh -File tests/net/run_lan_santou_pair.ps1
pwsh -File tests/net/run_lan_immobilize_pair.ps1
pwsh -File tests/net/run_lan_haomao_pair.ps1
pwsh -File tests/net/run_lan_jingang_pair.ps1
pwsh -File tests/net/run_lan_fatian_pair.ps1
pwsh -File tests/net/run_lan_shenwai_pair.ps1
pwsh -File tests/net/run_lan_luan_shen_pair.ps1
pwsh -File tests/net/run_lan_counterattack_pair.ps1
pwsh -File tests/net/run_lan_anjian_pair.ps1
pwsh -File tests/net/run_lan_anjian_star3_pair.ps1
pwsh -File tests/net/run_lan_xiaoxue_pair.ps1
pwsh -File tests/net/run_lan_shen_wang_pair.ps1
pwsh -File tests/net/run_lan_xiyu_pair.ps1
pwsh -File tests/net/run_lan_sell_pair.ps1
pwsh -File tests/net/run_lan_rematch_pair.ps1
```

> 测试运行器已建立（M0-10）；新增规则/联机测试按 `docs/08` 放对应目录。
> N0 spike：`tests/net/README.md`；Steam 必须用 GodotSteam 编辑器（当前 `F:\Desktop\win64-g472-s165-gs4221-editor\godotsteam.472.editor.win64.console.exe`），标准 Godot 只跑单机/LAN。

## 9. 输出要求

每次完成任务后说明：

- 改了哪些文件，为什么。
- 跑了什么测试，结果如何。
- **联机形态**：新功能对应哪些命令/快照、是否有隐藏信息、客机表现如何；没做联机要显式写「本次未做联机」。
- 更新了哪些文档。
- 还有什么没做/待确认。

### 9.1 阶段收尾流程

触发：用户说「这阶段做完了 / 收尾」，或一次功能任务到达可玩、可测的边界。

1. **列清单**：本阶段实际新增/改了什么（功能、数据、命令、UI、测试），哪些规则是这次才真正定下来的。每条必须标**实现层级**：`规则已确认` / `核心+单测` / `热座原型` / `主场景可玩` / `联机可玩`。只跑到核心/测试/演练场景的，不许写成「已完成」或「实机可玩」，要写明「未接入 `main.tscn`」。
2. **等确认**：只把用户确认过的写成规则；没定的留在 `docs/待确认机制.md`，标「本阶段未涉及」，不实现、不臆测。
3. **回写文档**：更新 `01/02/05/11` 对应章节、`待确认机制.md` 状态表，必要时新增 `decisions/`；同步 `AGENTS.md §3 当前阶段`。
4. **跑测试**：`test_runner` 全绿；`tests/integration/run_integration_checks.ps1` 全绿（拆分/接线类另跑场景冒烟）；联机阶段另跑 `tests/net` 脚本。
5. **提交**：代码 + 文档同一个 commit，消息写清阶段；阶段较大可打 tag；无关改动（插件更新、格式调整）单独提交。

对话里只问「挡住当前这一步」的问题；其余先登记，等做到那一步再确认。

## 10. 不要做

- 不要把 `assets/pieces/monkey` 当成项目题材；它是测试占位。
- 不要把所有逻辑塞进 `main.gd`/`board.gd`。
- 不要用全局随机、魔法数、硬编码中文。
- 不要跳过测试/文档直接加功能。
- 不要为 `docs/12` 里未确认的未来功能预留字段、抽象、开关或数据结构；用户点名再做。
- 不要改无关文件。
- 不要复活普通棋子/英雄；不要恢复生命值/掉血机制。
- 不要在联机模式提供破解棋子库/免费放置；不要接受沙盒命令。
- 不要让客机本地执行规则或直接改状态；不要用 `MultiplayerSpawner` 同步棋盘规则状态。
- 不要把棋盘翻转写进核心坐标/存档；不要旋转棋子贴图/文字/外框。
- 不要偷偷加掉线重连、主机迁移、AI 托管；v1 断线即中断对局、不计负。
- 不要自创“商店阶段 / 部署阶段 / 激活阶段 / 激活队列”；商店、部署、移动/攻击都在同一行动窗口，顺序由玩家决定。
