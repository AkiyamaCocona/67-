# AGENTS.md — 67战棋 AI 协作入口

> 任何 AI 会话开始前先读这里，再按需读 `docs/` 的相关章节。
> 不要一次喂全部文档；只喂当前任务相关片段。

## 1. 项目一句话

回合制策略棋类：**双方交替完整回合；每回合商店买一次性棋子 → 部署到 8×8 棋盘 → 在行动窗口内任意顺序操控棋子 → 击杀对方英雄**。
Godot 4.7，GDScript，Windows PC 优先。
对战入口：**单机沙盒 / 热座 / 局域网 / Steam**；规则一致，只有控制方式、传输和棋盘视角不同。

## 2. 当前规则基线（v0.5）

- **D11 = 方案 B**：双方交替完整回合（A 买→放→打，然后 B）。
- **D1 = 英雄胜负**：双方各 1 枚英雄；英雄死亡立即结束对局；双方同批次死亡平局。（未来可能多英雄：所有英雄死亡才输）
- **回合结构（已更正）**：`TURN_START → 行动窗口 → TURN_END`。
  - **没有独立的商店/部署/激活阶段**；商店、部署、移动、攻击、技能都在行动窗口内。
  - 行动窗口内可以任意交叉：商店（购买/出售/刷新/升级）、部署、移动、普攻、主动技能。
  - **没有激活队列**；玩家任意选择可行动棋子。
  - 默认状态下，每枚棋子每回合最多执行一种行动：移动/普攻/使用主动技能，回合结束前未执行上述操作称为“未行动”；商店/部署不消耗棋子的行动。
  - 眩晕/冻结默认**自动消耗本回合行动**；玩家可跳过先动别的；本回合解除控制且未实际行动则恢复；**英雄冻结可放技能，普通棋子冻结不能放技能**；冻结实现暂缓。
  - 沙盒「立即行动」开关默认关闭。
- **D2 = 当前回合方在行动窗口内任意顺序行动**：只有当前方棋子行动，对方不激活；不是“逐枚排队”。
- **购买/部署（2026-12-07 用户确认）**：
  - 本阶段商店 6 枚棋子售价均为 **3 金**（测试口径，正式数值待平衡）；买入即清空该货位，下次自动刷新补位。
  - 商店棋子按住左键可直接拖到**友方区域空格**或**备战席空位**；备战席棋子在自己回合内可随时拖到友方区域。
  - **友方区域 = 己方最下两行**：`player` core row 6–7，`enemy` core row 0–1；联机 180° 翻转只影响显示，不改核心坐标。原 `row 4–7` 部署区作废。
  - 新上阵棋子有**召唤失调**，当回合不能行动；下一个自己的回合开始恢复。带「先攻」词条的棋子除外。
  - 三合已接（2026-12-09）；出售已接（2026-12-09：所有星级 1 金、返池 1/3/9、铲子拖拽）；**备战席内移动/交换已接（2026-12-10：棋子/宝箱拖到空格或互换）**；棋盘→备战席仍不做；备战席共 8 格，开局右侧 4 格上锁，满时只能放到棋盘（三合待放置除外）。
- **棋盘上限与备战席解锁（2026-12-10 用户确认）**：
  - 棋盘上普通棋子（不含英雄）初始上限 **7**；每解锁 1 个备战格上限 +1，最高 11。
  - 备战席右侧 4 格开局上锁；解锁顺序从下到上、从左到右 = 索引 **6 → 2 → 7 → 3**，费用依次 **2 / 4 / 8 / 16 金**，必须按顺序解锁；解锁 2 格后可用备战席呈完整的 3 列 × 2 行。
  - 锁格不能放棋子/宝箱、不参与三合落位；拖到锁格视为无效。
  - 达到棋盘上限后，从商店或备战席拖到棋盘不生效，提示「棋盘上限已满」；拖到备战席不受影响。
  - 三合 `pending_merge` 的落点暂不受上限限制（避免棋盘满 + 备战席满时死锁，待确认）。
- **H2 已确认**：
  - 新上阵/新召唤有**召唤失调**：当回合不能行动，但可触发回合结束效果（带「先攻」词条者除外）。
  - 默认状态下，每枚棋子每回合最多执行一种行动：**移动 / 普攻 / 使用主动技能**，回合结束前未执行上述操作称为**未行动**；一般不能移动后再攻击。
  - 默认**不反击**；保留射程/视线。
- **属性与技能基线（2026-12-07 用户确认；2026-12-18 更新）**：
  - 单位属性只有 `hp / atk / mov / rng`；**没有物防/法抗**（`def/res` 已删除，伤害管线无防御减伤）。
  - 普通棋子目前只有猴哥带主动技能「筋斗云」，并拥有 1★ 随机强化「隐身法 / 火眼金睛 / 七十二变」与 2★「三头六臂（纯被动）/ 画地为牢 / 定身术」（2026-12-18 均已实装并复核通过，2★ 池三项全部实装）；2★ 池 = 三头六臂 / 定身术 / 画地为牢，剩余未定强化减为 3★ 三个；硕根 `huge_root` 带被动「内卷」、墨刀客 `ink_blade` 带上阵自动隐身「隐锋」；目涅 `mu_nie` 为普攻 + 通用关键词「减伤」`damage_cut`（1/2/3★ 减 2/4/6），其余普通棋子仍只有普攻；英雄墨锋、玉鸣已实装，技能 schema 继续保留。
  - 冻结等规则里的“可放技能”已用于英雄；普通棋子冻结不能放技能（N16），筋斗云实现时已按此预留。
  - **定海神针真实伤害（2026-12-17 用户确认）**：仅持有定海神针的普通棋子的**普通攻击**为真实伤害（风怒两次都算；七十二变变身期间宝器挂起 → 无真伤，变回恢复；任意拾取者装备后同享；技能 / 反伤 / 英雄普攻不适用）；不绕圣盾（优先全额挡掉并破盾），跳过 `damage_cut` 与通用百分比 `damage_reduction`（预留，全 0），仍受易伤；反伤 / 吸血顺序不变；火眼金睛 +2 持宝器全额真伤、无宝器维持 `max(1, ATK + 2 - N)`；普通棋子→英雄仍按 `rarity` 点数、英雄不可装备宝器；`damage_cut` 仍不纳入硕根内卷随机池；复用 `attack_modifier.damage_type: "true"` 无新字段；无新命令 / 快照字段（format 19 不变）。
  - **画地为牢（2026-12-18 已确认并实现，见 `decisions/0034`）**：猴哥 2★ 强化，**5 金 + 本回合行动**；全图选存活友方棋子（含英雄，不含自己、敌方、备战席、待放置；目标已行动/召唤失调/隐身/七十二变变身中可选）；目标所在格挂**单格绑格保护罩**：罩内单位不能被任何普攻/技能选中（敌我双方；真视/无视嘲讽不穿透；罩内嘲讽失效）并**免疫一切伤害**（最终扣血 0；圣盾/减伤不触发不消耗）；罩内可正常移动/普攻/放技能/筋斗云，自身攻击与加成照常；普通棋子至多 **5 回合** / 英雄至多 **2 回合**（H1 的明确例外；统一拥有者相对完整回合）；己方每回合最多 1 次且同时 1 罩；走出罩格（普通移动/凌空/筋斗云）、三合、死亡、出售、移除、到期即结束（三合结果放回原格也不恢复）；罩不可打破/驱散/取消，施法者死亡/出售/三合/变身挂起不结束罩；数据字段实际读取驱动行为（`action_cost` 仅 `"action"`、`target.selector` 仅 `friendly_board_any`、`global/exclude_self` 与 5 个 flags 生效、缺省兼容）；七十二变复制带画地为牢的猴哥时复制体也可释放（2026-12-18 确认）；联机复用 `use_enhancement`，快照 **format 20** 公开 `protection_shields[] / shield_seq / shield_events[]` 与 `players[].protection_shield_casts_this_turn`，无新隐藏信息。
  - **三头六臂（2026-12-18 已确认并实现，见 `decisions/0035`）**：猴哥 2★ 强化，**被动常驻**、0 金不消耗行动、无主动按钮/不可点击释放、不占技能额度；拥有者每己方回合可做**三类各一次**：普通移动/凌空 1 次 + 普攻 1 次（带「风怒」仍最多 2 次）+ 1 个耗行动主动技能（如隐身法/画地为牢/七十二变，任选其一），顺序任意、逐步实时校验、失败不消耗、下个己方回合重置；筋斗云/火眼金睛等不耗行动技能不占额度照旧（筋斗云是技能、不算普通移动 / 凌空，不占普通移动 / 凌空额度；但确实换格，换格类效果照旧，见上条）；各技能自身限制照旧；与七十二变按当前形态是否拥有判定（失去形态剩余额度立即失去、复制体可用复制到的三头六臂、已用类别不因变身/变回重置）；不无视召唤失调、不增加伤害/属性；非拥有者保持默认「每回合一种行动」；`has_acted_this_turn` 仍置真、能否继续行动看未用完类别；技能栏显示不可点击的被动行（不显示「效果还未接入」）+ 介绍框 `passive_line`；两条边界（2026-12-18 用户确认）：先普攻再七十二变复制带「三头六臂」+「风怒」目标后，攻击上限按当前形态（风怒 2 次）算、已打 1 次保留，本回合还能再普攻 1 次（合计 2 次）、不能再放其它耗行动技能；先用其他动作后筋斗云同回合抽到三头六臂立即生效，已做过的类别算已用、未用过的类别本回合仍可用；联机无新命令，快照 **format 21** 公开 `units[].action_quotas / action_skill_used`，无新隐藏信息。
  - **定身术（2026-12-18 已实现并复核通过，见 `decisions/0036`）**：猴哥 2★ 强化，**3 金 + 本回合行动**、每己方回合 1 次、仅成功扣金耗行动；猴哥存活可行动即可、隐身可放不破隐、召唤失调/冻结按 N16、七十二变按当前形态判定（复制体可放）；选**敌方棋盘单位含英雄**（隐身需火眼金睛真视，护罩内/备战席/待放置/空格排除），目标在其**下一个完整回合**禁移动/普攻/耗行动技能/**免费技能**，回合结束恢复；**两条例外（仅限定身状态）**：英雄也不能放技能（N16 冻结基线不变）、免费技能也被禁（不改「免费技能无视召唤失调」通用规则）；连续限制按 `unit_id` + 施法方相邻己方回合（重复弹「不能连续定身同一目标」，三合/出售/死亡重上/重赛重置、变身不重置、三合结果不继承）；定身术本身不破隐。核心 `immobilize_rules.gd`（341 行）+ 叶子 `immobilize_rules_data.gd`（193 行）达标，blocks/consecutive_turns 数据驱动；表现巨「定」动画 1.15s（结印 0.15 + 朱砂单弧墨绳 0.30 + 巨「定」压落 0.55 + 命中缠绕 0.15，estimate 1.3；巨字仿宋加粗、字号格宽 0.82、`pow(p,1.4)` 缓降 + 末段 14% 0.055 回弹、裁剪子节点限目标格、180° 不旋转、纯程序绘制）+ 令牌小朱印「定」+ 细金锁链 + 赭金 `#c8a13a` 黄框（英雄环形黄辉光，HP/星级压其上）+ 失败 toast「不能连续定身同一目标」+ 介绍框并入 `passive_text`（保留 `immobilize_text`）；黄框 z 序 = 令牌底图（临时关 active/highlighted/enemy/first_strike）→ 黄框/锁链/小朱印「定」→ 关键词印章 → HP/ATK+受击/增益+「变 N」，普通路径不变；连续施放弧线丢失 bug 已修（去重键 `effect_id` → `caster|target|cell|effect_id`）；无新命令（复用 `use_enhancement`），快照已是 **format 22** 公开 `units[].immobilized_turns` / `immobilize_seq` / `immobilize_events[]` / `players[].last_immobilized_unit_id` / `last_immobilized_turn_index`，无新隐藏信息，客机按公开事件回放、房主权威；复核 tester 全量单测 **730 绿**、`--filter=immobilize` **35**、`--filter=net` 50、冒烟 OK、集成 38 绿（含 `main_immobilize_check`）、LAN `run_lan_immobilize_pair.ps1` OK + 5 回归全过、reviewer 复验通过。
  - **救命毫毛（2026-12-18 已实现并复核通过，见 `decisions/0037`，当前最新快照 format 23）**：猴哥 3★ 强化，被动一次性免死，`unit_id` 绑定原主（七十二变复制体无效）；致命伤害时拦截回满血并救回备战席顺序空格（无空格真死含亡语），核心 `haomao_rules.gd`（132 行）+ 叶子 `haomao_rules_data.gd`（139 行），均达标 ≤400；救回动画三段 0.9s（致命拦截不出伤害数字/不红闪 → 三缕金毛沿单弧飞向备战席 → 落席静默回满血不飘字、不显示沙漏、令牌无角标），经表现队列串行；玉鸣 `jade_chime` 命中帧同样纳入抑制、已补集成断言；无新命令，快照 **format 23** 公开 `units[].enhancement_origins / haomao_state` 与顶层 `haomao_seq / haomao_events[]`，无新隐藏信息，客机按公开事件回放；tester 独立验收 + reviewer 审查均**通过、无阻断**（实现层级：核心+单测 / 热座原型 / 主场景可玩 / 联机可玩 LAN 双进程验证）：`--filter=haomao` 17 / `--filter=match_snapshot` 36 / `--filter=net` 54 / 全量单测 755 绿 / 集成 39 绿 / 冒烟 OK、`run_lan_haomao_pair.ps1` 连跑两次 OK + LAN 回归 15 项全过（immobilize/santou/attack/qishier/cloud/huadi/ability/stealth/huoyan/merge/shop/sell/rematch/move/turn）；新增 2 条技能/真伤致死拦截用例、reviewer 测试缺口已关闭；已知无关失败 purchase/shop_pool 为既有随机开局断言、chest 为既有 flaky（`lan_chest_pair.gd:152` 写死 `jade_spirit`、RNG 可能先出 `mu_nie`、重跑即过）。3★ 法天象地 / 金刚不坏之躯仍占位未定。
- **猴哥筋斗云（2026-12-12 用户确认）**：
  - 0 金、不消耗本回合行动；每回合最多 1 次；需在敌方区域激活；释放到己方两行空格；**是技能、不算普通移动 / 凌空**（不消耗行动、不占普通移动行动次数、不置 `moved_this_turn`、不调用 `mark_moved`）；**但确实改变棋子所在格（相对棋盘发生位置变化），以「改变格子 / 位移 / 移动（换格）」为触发条件的效果应把筋斗云算作触发**（现有明确的：破隐 / 离开护罩格结束自己的罩 / 拾取地面宝器等照旧；此类通用换格触发效果目前尚无，未来加入时适用）；不触发三合宝箱。
  - 每次获得 1 个当前星级、尚未拥有的随机强化；同名不重复；拿满只移动不再获得；强化列表公开，三合去重保留。
  - 强化效果逐个接入：1★「隐身法 / 火眼金睛 / 七十二变」与 2★「三头六臂 / 画地为牢 / 定身术」均已实装（2026-12-18，定身术见 `decisions/0036`）；**2★ 池三项全部实装**；3★「救命毫毛」已实现并复核通过（2026-12-18，`decisions/0037` / `待确认机制.md` §18，被动一次性免死 + unit_id 绑定原主 + 救回备战席 + format 23，tester 独立验收通过、无阻断，reviewer 审查通过、无阻断）；3★ 法天象地 / 金刚不坏之躯仍占位未定。
  - 召唤失调不能用；冻结未实现，实现后普通棋子同样不能用。
- **H1 基线**：
  - 英雄独立**点数 HP**，默认 30，不同英雄可不同。
  - 对英雄伤害 = **来源星级 N 点**，星级 = `rarity`，适用所有来源；大部分技能默认不能打英雄。
  - 默认免疫：即死/斩杀、百分比伤害、最大生命削减、直接移除/放逐、**易伤**。
  - 默认不免疫：普通伤害、冻结、减攻。
  - 冻结：不能移动/普攻，可放主动技能；默认 1 回合；英雄/普通棋子同一套。
  - 特殊复活按“致命伤害时”触发；次数/代价/状态待定。
  - **H1a 细节未定**：忽略属性、多段、召唤物、英雄打英雄、治疗点数；`star`（三合一级别）默认不影响英雄伤害。
- **D3 = 一次性棋子**：普通棋子死亡永久移除，不回备战席、不自动复活；想用就再买。
- **没有玩家生命值/掉血/战后复活**；不要再引入 v0.1 的 `life`/`loss_damage`。英雄 HP 是单位属性。
- **D12**：没有回合自动回血；大多数棋子没有回血功能，治疗只来自技能/效果。
- **D9**：双方各 30 个回合后直接平局，不再比英雄 HP%。
- **S4 宝箱奖励（2026-12-10 已确认）**：己方 2★/3★ 普通棋子落到棋盘友方两行 → 先完成三合 → 再尝试在备战席生成宝箱（优先刚空出的格子，满则丢失）；稀有度生成时锁定 `min(生成时商店等级+1, 5)`，奖励固定 1★；开箱候选为目标稀有度、池 `remaining>0` 的不同棋子，按份数加权、不重复，最多 3 个，不足有几个出几个，0 份不能开；每候选占 1 份池，选中实扣并 `shop_owned+1`，未选退回；开箱后 `pending_chest` 强制选择，除选奖励外全部操作锁住；宝箱占 1 个备战格，不可出售/部署/三合；**可在备战席空格间拖动（2026-12-10）**。
- **E1**：经济 +1 按每个玩家自己的回合计数。
- **经济**：测试模式每个自己的回合重置 100 金；正式模式 3→10 金、回合开始重置、不结转、无持有上限；无利息/连胜。
- 状态持续时间在**拥有者回合结束** tick；1 回合己方 buff 会在本回合结束到期。
- 冷却按**拥有者回合**计：cooldown 1 = 跳过下 1 个自己的回合。
- **H1a-e 细节未确认前，不实现**：正式星级固定伤害、英雄专属免疫/冻结/治疗/特殊复活、秒杀/即死/斩杀英雄。**H1g 全棋子攻击是已确认的临时例外**：英雄→英雄/普通棋子伤害=左上角展示星级（当前商店等级）；普通棋子→普通棋子伤害=ATK 普通伤害管线；攻击消耗行动；英雄死亡立即结束，普通棋子死亡永久移除。**普通棋子→英雄已开放**：伤害 = 攻击者 `rarity` 点数，直接扣英雄 HP（H1h）。
- **联机基线（v0.1）**：
  - 入口：启动先进入**主大厅**，选择单机沙盒 / 热座 / 局域网 / Steam；规则一致；人机仅预留空过桩。
  - **主机权威 + 全量快照**；客机只发命令，不本地执行规则；不做锁步。
  - 房主 = `player`，客机 = `enemy`；UI 用 `local_side` 显示「你/对手」。
  - **开局入口统一为 `main.tscn`**：满员/房主开始后双方进入同一棋盘；客机 180° 视角翻转；结束回合与棋子移动已通过命令/快照同步。
  - v1 **房主先手**；后续可改。
  - v1 **不做掉线重连**：客机掉线立即结束（默认剩余方胜），房主掉线客机回菜单。
  - 「重赛」= 不退出房间直接开下一局；v1 预留，N7 实现。
  - 隐藏信息：商店 5 格与锁定状态私有；棋盘/英雄/金币/商店星级/备战席/每枚棋子是否售罄公开；共享池剩余份数私有。
  - 在线棋盘 180° 翻转，己方棋子显示在下方；**单机沙盒/热座不翻转**。
  - 单机沙盒：一人控两边，破解棋子库（全部非英雄棋子、自选稀有度、绕过金币/部署区），沙盒命令联机拒绝。
  - **默认联机同步（用户 2026-12-07 指示）**：后续新功能如无特殊说明，设计和实现都要同时考虑联机同步（命令 + 快照 + 隐藏信息），交付时说明联机实现层级；只做单机的必须显式写明「本次未做联机」。
  - 详细见 `docs/11-联机与对战模式.md`、`docs/decisions/0009-联机权威模型与传输分层.md`。

## 3. 当前阶段

- 视觉原型已完成：8×8 棋盘、6 套盘面、水墨 UI、设置面板。
- 已有：`data/` 骨架、`ConfigDB` 校验、headless 测试运行器、`core/model` + `core/rules` 基础、1 星棋子 2D 原型、`ActionWindow` + `MatchFlow` 行动窗口/回合流程、`TurnFlowPlayground` 热座原型、**启动联机大厅**（LAN 发现/满 2 自动开局、Steam 准备/房主开始），以及**联机双方进入 `main.tscn` 同一棋盘**（客机视角翻转；回合与棋子移动已同步）。
- 正在做：设计文档 + 工程框架 + 现有代码拆分；联机大厅已接，回合/移动/购买/部署/三合/全棋子攻击命令与完整单位快照已接；**商店 UI、升级、刷新、共享池、锁定、购买、拖拽部署、备战席内移动/交换、三合、出售、宝箱、全棋子攻击、隐身法、火眼金睛已接入 `main.tscn`**（星级/升级/刷新/锁定/5 货位 + 下方 2×4 备战席 + 出售铲子 + 宝箱浮层）；普通棋子→英雄按 rarity 已接。
- `main.tscn` 已接入回合流程：本地走 `LocalTurnFlow`，联机走 `OnlineTurnFlow`（房主执行、客机发 `end_turn` / `move_unit` / `upgrade_shop` / `refresh_shop` / `set_shop_lock` / `buy_piece` / `deploy_piece` / `move_bench` / `swap_bench` / `sell_unit` / `sell_bench` / `place_merged_piece` / `attack_unit` / `use_ability` / `use_cloud` / `use_enhancement {caster, enhancement, target?}` / `open_chest` / `choose_chest_reward` / `unlock_bench_slot` 命令并应用快照）。右上「结束回合」、中央「你的回合」横幅、可行动单位绿边高亮（敌方红边、其余金边；可行动的边框叠加持续动效：炉石式贴边鲜亮描边 + 向外递减的多层柔光 + 轻呼吸，英雄圆牌外沿加环形辉光，见 `scripts/art/active_glow.gd`）。绿框 = 普通可行动 ∪ 还有可释放的免费技能（`action_cost: "none"`，如筋斗云、火眼金睛）：行动已用完/召唤失调但免费技能可用时保持绿框，只做指示、不接收左键（`MatchDirector.highlightable_unit_ids()` / `AbilityRules.can_use_free()`，2026-12-13 起同时查 `abilities` 与 `enhancements`）。单机/热座「结束回合」带 `_ending_turn` 状态锁 + 成功后 300ms 换手保护（`END_TURN_HANDOFF_MS`），防双击连跳两方；失败/重赛/匹配结束复位；联机由 `_pending` / `active_side` 校验，不受影响。所有操作入口（联机命令、拖拽/攻击/出售、商店按钮、HUD）统一走 `core/rules/action_gate_rules.gd` 的 `check()` 矩阵；`main._sync_all()` 调 `refresh_action_state()` 统一下发按钮状态（A3/A7，2026-12-10）。
- **商店宽卡可读性（2026-12-16；2026-12-17 圆牌再放大 + 月牙边框；2026-12-17 月牙间距/文字列微调；2026-12-17 间隔区填商店栏底色；2026-12-17 面板删行后卡高保持 83ui、只增加间距；2026-12-17 圆牌最终放大至直径 1.15h、圆心先到 0.68h 再右移到 0.82h + 文字列 1.58h；2026-12-17 圆牌先放大至直径 1.25h、再定为直径 1.24h + 纵向行距与控件行重排 + 文字列 1.63h）**：`piece_art.gd` 圆牌在 0.408h 基础上先 ×1.2 到 `0.4896h`、再 ×1.1 到 `0.53856h`，2026-12-17 最终定为**直径 1.24h（半径 `0.62h`）**；卡高保持 `83ui`，描金环保持 `0.016h`、内圈 `0.008h`（圆环外缘 `0.628h`），纵向探出卡片上下边约 `0.128h`（83ui 卡约 10.624ui），相邻两卡越卡共约 `0.256h≈21.248ui` 已超过原 17ui 行距；行距定为 `SLOT_ROW_GAP=13ui`（相邻行圆牌一左一右，纵向允许交叠约 8.25ui 但水平错开不相撞，卡片矩形间保留 13ui 且不重叠），纵向对称重分配：`CONTROLS_TOP=52ui`（两行控件底 120ui）、`SLOTS_TOP=145.5ui`、`SLOT_BOTTOM_MARGIN=25.5ui`（`145.5+5×83+4×13+25.5=638`）；首格圆牌顶缘 `134.876ui`（距控件底约 14.88ui 余量，不侵控件区）、末格卡底 612.5ui、末格圆牌外缘 `623.124ui ≤638ui`（余量约 14.88ui，上下留白对称）；相邻行圆牌纵向中心距 `83+13=96ui` < 圆牌外径 `104.248ui`（允许纵向交叠约 8.25ui），但相邻格水平中心距 `卡宽−2×0.82h`（最窄主场景卡宽 330.74px 时约 194.6px）> 104.25px、水平不相交；同侧隔行（相差 2 行）圆牌纵向中心距 `2×96=192ui` > 104.25px、不碰；头像特写圆 `r×0.90 = 0.558h` 随圆牌略探出卡边约 4.8px@83ui 但小于圆环越卡、完整显示不裁切；中心右移 `0.56h → 0.64h → 0.66h → 0.68h → 0.82h` 并保持（半径 0.62h 后左侧圆环外缘距卡边 `0.192h≈15.9px`、左侧月牙轮廓距卡边 `0.142h≈11.8px`，不贴边）；头像填充 `0.90`，光晕钳制在描金环外缘 `0.628h` 以内；头像特写按棋子单独配置 `visual.shop_head_zoom` / `visual.shop_head_focus`（默认 1.0 + 正中，其他棋子不放大；当前仅猴哥 1.45× / 焦点 `[0.52, 0.55]`）；卡片细金线圆角边框在圆牌处断开成左右两枚月牙（`scripts/art/piece_art_shop_frame.gd` + `PieceArt.shop_crescent_paths`，轮廓半径 = 圆环外缘 + 月牙间隔 `0.05h`（由 0.024h 拉大）、轮廓圆超出上下边自然断开，左短月牙贴圆牌收口、右长月牙沿圆牌右弧内凹包住文字与价格区）；**月牙到圆环的间隔区填不透明商店栏底色**（`ShopStyle.PANEL_BG = #efe5cc` 与 `ShopPaper` shader `paper_color` 同源，`ShopStyle.PANEL_SHADOW = #dbcca9`；新增 `gap_fill_polygons()`/`draw_gap_fill()` 沿圆牌外沿同心环带 [圆环外缘 `0.628h`, 月牙轮廓 `0.678h`] 被卡片上下边截断；圆环外缘超过半卡高后改为左右两片独立月牙带（外弧 + 内弧 + 卡片上下边封口），旧尺寸仍按中心竖线分左右两半，均不含圆牌圆盘与文字列；`draw_shop_banner()` 在卡片底色/整卡背景图之后、月牙描边与圆牌之前填充，带 `shop_bg.png` 时同样盖住背景图，货位呈「左月牙段｜圆牌段｜右月牙段」三段；光晕 ≤ `ring_outer`、分隔线锚到轮廓外 `0.06h` 即 `1.558h`（轮廓 `0.678h = 圆环外缘 0.628h + 0.05h`，月牙间隔最终微调为 `0.05h`，断口半宽约 33px）、5 星朱砂弧 `1.11r → 0.94r` 留在环内侧带（外沿 `0.5978h` 仍在圆环内侧 `0.612h` 内）、普通宽卡右侧淡墨底从轮廓最右起笔）；金线由 `PieceArt.shop_banner_metrics(h)` 派生，右侧文字列随圆心右移到 `SHOP_TEXT_X` / `ShopSlot.TEXT_X_RATIO = 1.63h`（与圆心 0.82h 保持原相对间距 0.81h；文字右内边距 `43ui`、价格牌边距 `3ui`、价格牌上限 `36ui`，封顶 4.0h 卡文字盒宽约 1.85h，1366×768 11px 副题约 95px 完整落在约 118px 盒内；2026-12-17 面板向右加宽并封顶 364ui 后卡片宽度随面板变宽、高度仍 `83ui`，见下条）；有棋子货位底板/hover 去直边框（`ShopStyle.make_card_style/make_hover_style(show_border)`），单层描边沿用原双层叠加强度（alpha 0.55 / 0.68）；空位/售罄保持现状；**第 2/4 格（索引 1、3）左右镜像（2026-12-17）**：`ShopLayout.MIRRORED_SLOT_INDICES=[1,3]` / `is_mirrored_slot()` + `shop_view_build.apply_slot_mirror()` 只在商店 5 格有棋子的第 2/4 格生效（空位/售罄与宝箱候选卡不镜像）；`PieceArt.shop_banner_center(rect, mirrored)` 圆心 `w - 0.82h`，`draw_shop_banner(..., mirrored)` / `shop_crescent_paths(..., mirrored)` / `shop_gap_fill_polygons(rect, mirrored)` 默认 `false`：半径/描金环/月牙间隔 0.05h/商店底色间隔/三段式不变，淡墨底、墨扫弧、分隔线 `w - 1.558h`、角饰（`draw_corner_flourish` 新增 `left_only`）镜像，**头像特写与 `shop_bg.png` 整卡背景不翻转**；`PieceView.banner_mirrored` + `piece_view_art` 透传；`shop_slot_view.set_banner_mirror()` 下镜像格文字盒左缘 `TEXT_RIGHT_PAD*ui`（43ui）、右缘 `w - 1.63h` 且名称/副题 RIGHT 对齐，价格牌贴左 `3ui`（上限 `36ui`）、`_index_label` 跟随，空位/售罄恢复 LEFT 与原位置并在已布局后自动重排，标签 `clip_text=true` 防最小宽度溢出；宽卡只保留价格牌侧上下角饰并去掉底部重复稀有度点，避免与放大圆牌相交；`shop_slot_view.gd` 货位文字用 `FontVariation` 轻加粗（2026-12-18 仿宋化后 `variation_embolden` 由 `0.75` 调为 `0.58`）并放大（`ui=1`：名称 18 / 副题 13 / 费用 14 / 空位 16，小屏保底 13/11/11），名称/副题墨色加深；纯表现层，无命令/快照字段，客机本地用公开 `def_id` + 货位索引绘制；测试 `test_shop_card_visual` / `test_shop_view`。详见 `docs/06` §5.5。
- **商店区域字体切换为仿宋 + 轻加粗（2026-12-18，纯表现层）**：商店面板全部文字（页眉「商 肆」+朱印「市」、升级/刷新/锁定按钮与费用标签、星级标签、5 个货位宽卡名称/副题/费用/空位/「售罄」）、**金币牌**、**宝箱候选卡**统一改用系统仿宋：`LobbyTheme.make_fang_song_font()` 返回 `SystemFont`，`font_names = ["FangSong", "仿宋", "STKaiti", "KaiTi", "Microsoft YaHei UI", "Microsoft YaHei", "SimSun"]`、`font_weight = 500`、`allow_system_fallback = true`；**不拷贝微软 `simfang.ttf` 进仓库**（正式版打包字体后续再定）。加粗用 `LobbyTheme.FANG_SONG_EMBOLDEN = 0.58` + `make_emboldened_font()`：货位宽卡 `ShopSlot.BOLD_EMBOLDEN = LobbyTheme.FANG_SONG_EMBOLDEN` 由旧楷体 `0.75 → 0.58`（比之前细一点点）；`shop_view_build.gd` 用同一 `FontVariation` 派生页眉、按钮、费用/星级标签；`gold_purse_view.gd` 标签同字体且 `_layout_labels()` 用同一加粗字体测宽；`chest_reward_build.gd` 只给候选卡传仿宋，宝箱浮层外壳标题/按钮仍用 `main._kai_font`（不改 `main._kai_font` 扩散到其它界面），主场景 HUD/技能栏/介绍框/结算/设置/大厅等其它界面本次不动。1366×768 合成设计尺寸下镜像第 2/4 格文字不挤价格牌、`clip_text` 不误裁、锁定按钮三态文字 + 金锁图标居中不溢出、页眉/朱印/金币牌正常；无新命令/快照字段（format 21 不变），客机本地按同一系统字体族名绘制；测试新增 `tests/unit/view/test_shop_fang_song_font.gd`（6 项）并扩展 `main_shop_check`，全量单测 676 绿、冒烟 OK、集成 37 绿；预览 `preview/shop_fang_song_*.png`（脚本 `tests/visual/shop_font_preview.gd`）；文档见 `docs/06` 5.4 / 5.5。已知既有现象（本次未改）：宝箱浮层 3 张候选卡因 `ShopSlot` 文字列按卡高比例派生而卡高较大，4 字名称/副题在窄卡上原本就会被 `clip_text` 裁短（楷体时期亦如此），是否单独修宝箱候选卡布局待用户确认。
- 右侧商店面板（`scripts/shop/`）：位于**棋盘右侧、原书法块占位左侧**，宣纸底 + 金框 + 朱印「商肆」，上层星级与升级按钮同一行、下方刷新/锁定，下层 5 个货位；费用读取 `data/shop_pools` 与 `data/economy`。**2026-12-17 面向「结束回合」按钮右侧留白加宽（纯表现层）**：面板左缘/顶/底/高度 `638ui`/5 格/卡高 `83ui`/行距 `13ui`（2026-12-17 圆牌定为 1.24h 后行距定为 13ui 并对称重分配：`CONTROLS_TOP=52ui`、`SLOTS_TOP=145.5ui`、`SLOT_ROW_GAP=13ui`、`SLOT_BOTTOM_MARGIN=25.5ui`；首格圆牌顶缘 134.88ui、末格圆牌外缘 623.12ui 均在面板内且上下留白对称约 14.88ui；相邻行圆牌左右错位允许纵向交叠约 8.25ui 但水平不相交，同侧隔行圆牌不碰）/页眉 `46ui`/控件行全部不变，宽度 = `min(左缘到右上角「结束回合」按钮左侧 END_TURN_GAP = 20ui 的可用宽, PANEL_MAX_WIDTH * ui)`（`PANEL_MAX_WIDTH = 364ui`，2026-12-17 加最大宽度上限防 16:9 宽屏吃满过宽；`ShopLayout.metrics_for(screen, left_x, button_left)`；`main_layout.gd` 先取 `TurnHud.metrics_for(screen)["button"]` 实际左缘传入，不写死像素；封顶后多余空档留在面板右侧与按钮之间、左缘固定；无 `left_x` 独立预览后备宽仍 `320ui` 且受上限约束）；1600×1000 可用 362.74px < 上限 364ui → 维持宽 `362.74px`（右缘 1402，按钮 1422，间距 20px；卡宽 330.74px≈3.99h）、1366×768 封顶 `279.55px`（右缘 1088.68，按钮 1222.8，间距 134.12px，`ui=0.768`，卡宽 254.98px=4.0h）、1920×1080 封顶 `393.12px`（右缘 1530.88，按钮 1730，间距 199.12px，卡宽 358.56px=4.0h）、2560×1440 封顶 `524.16px`（左 1516.32、右缘 2040.48、按钮 2316，卡宽 478.08px=4.0h）；货位卡宽 = 面板宽 − `32ui`、卡高仍 `83ui`，多出的宽度全部给文字列（圆心 `0.82h`，`TEXT_X_RATIO=1.63h` / `TEXT_RIGHT_PAD=43ui` / `SEAL_RIGHT_MARGIN=3ui` / `SEAL_MAX_SIZE=36ui` 不变），圆牌/描金环/月牙间隔/间隔底色/分隔线仍按 `shop_banner_metrics(h)` 派生（分隔线 `1.558h` 贴圆牌、不飘到卡片中间），镜像第 2/4 格（文字右对齐/价格牌贴左）、空位/售罄、宝箱候选卡与整卡点击区随新卡宽自适应；`gold_purse_layout.gd` 后备位阈值 `190ui→140ui`，墨框等备战席贴近商店的盘面里金币牌缩进商店右侧约 198px 窄条仍可见、不压加宽后面板/备战席/出屏；右侧空书法块占位放不下时自动隐藏；无新命令/快照字段，客机本地按同布局绘制；测试 `test_shop_view` / `test_shop_card_visual` / `test_gold_purse_layout` / `main_shop_check`。**2026-12-17 删两行 UI、卡高保持 83ui 只加间距**：删掉底部「按 住 拖 到 友 方 区 域」提示行（`shop_view_build`/`shop_view` 去 footer）与页眉「私 店 · 奇 货 可 居」副题 + 金线菱形装饰（`shop_header_view.gd` 仅保留「商 肆」标题 + 朱印「市」，页眉 `HEADER_HEIGHT = 46ui`）；`ShopLayout.slots_metrics(panel_size, ui)` 统一派生：`CONTROLS_TOP = 52ui`、`SLOTS_TOP = 145.5ui`、卡高固定 `SLOT_HEIGHT = 83ui`（1366×768 仍 `63.74px`）、`SLOT_ROW_GAP = 13ui`（2026-12-17 行距定为 13ui，卡片矩形保留 13ui 间隙；相邻行圆牌左右错位，纵向允许交叠约 8.25ui 但水平不相交）、`SLOT_BOTTOM_MARGIN = 25.5ui`；`145.5 + 5×83 + 4×13 + 25.5 = 638`，5 格仍排在面板内不顶备战席/金币牌，首格圆牌顶缘约 134.88ui、末格圆牌外缘约 623.12ui 均在面板内且上下留白对称；空位/售罄、hover、镜像第 2/4 格、月牙/圆牌/间隔底色均按 83ui 卡高比例自适应（横向常量恢复 83ui 原值见上条）。**锁定按钮文字右侧金色小锁图标（2026-12-17，纯表现层）**：`scripts/shop/shop_lock_button.gd`（Button 子类）+ `scripts/art/shop_lock_icon.gd`；「文字 + 锁图标」整体居中，未锁定打开锁梁、已锁定闭合锁梁，金色系三态（禁用半透明），1366×768 不溢出、不压刷新按钮；保留 `text`/命中区/禁用/防误触/`pressed` 信号；无新命令/快照字段。**升级已可用**：1–5 星、费用 6/10/15/21，左键升级扣金；每方回合结束当前星级升级价 -1（最低 0），升星后恢复原价；升级后按钮失效 1 秒防连点；5 星显示「满 级」。**刷新/共享池已可用**：每枚棋子按 rarity 20/18/16/14/12 份，双方共用整局池；只刷 `rarity <= 商店等级`，按剩余份数加权，同店可重复；刷出即占用，未买被刷掉退回；池空留「售罄」。自己回合开始自动刷新未锁定格与已购买空格并自动解锁；手动刷新 1 金、清锁、全重 roll（刷新后按钮失效 0.5 秒防误触）。商店升级不自动刷新。联机走 `refresh_shop` / `set_shop_lock`。**购买/拖拽部署/备战席内移动与交换/三合/出售已可用。**
- 商店下方已加 **2 行 × 4 列备战席**（`scripts/bench/`，8 格）：格子复用 `jade_tile`，尺寸/间隙/切图跟随当前盘面样式（净涂/敦煌/墨莲/厚涂/墨框/素面）；两行垂直对齐主棋盘最下面两行；有框样式同步加 `board_frame` 边框（shader 用 `frame_aspect` 做像素等比，四边等宽、无上下厚黑边），素面不加框；外围带与棋盘一致的浮起阴影，商店 `z_index` 更高、始终盖在阴影之上；只在窄屏兜底等比缩小。**已可接收商店拖拽、并按住拖回棋盘友方区域；棋子与宝箱也能在备战席空格间拖动或互相交换。**
- **备战席锁格 / 棋盘上限**（`core/rules/bench_unlock_rules.gd` + `scripts/art/bench_lock_view.gd` + `player_state.gd`）：右侧 4 格开局上锁（索引 6→2→7→3，从下到上、从左到右），锁图标为墨底金梁 + 朱砂价格印；点击锁格按 2/4/8/16 金顺序解锁，每次上限 +1。棋盘普通棋子（不含英雄）初始上限 7；达到上限时拖到棋盘显示「棋盘上限已满」且不落子，拖备战席不受影响。联机房主权威：`unlock_bench_slot {index}`，快照 `format 17` 带公开 `bench_unlocked`。
- **拖拽购买/部署/备战席内移动与交换**（`scripts/ui/piece_drag_layer.gd` + `core/rules/deployment_rules.gd` + `core/rules/bench_move_rules.gd` + `scripts/ui/bench_swap_animation.gd`）：商店货位按住左键生成棋子影子，友方区域空格与备战席空位亮金边；松手合法才扣金/落子，非法落点不扣金。备战席棋子同样可拖回棋盘；棋子/宝箱可拖到另一个空备战格，也可拖到已占用格互换（不扣金、不消耗行动、不触发三合）。拖动时空格金边、可交换占用格朱砂边；交换成功播放双影交错弧线（约 0.32 秒，仅操作方播放）。拖动备战席棋子或宝箱时源棋子/宝箱虚化（约 30% 不透明度 + 轻微灰化），取消/无效落点/成功移动、交换或部署后恢复，避免与拖拽影子看起来像复制。新上阵棋子带召唤失调（棋子右上角沙漏标记），当回合不能行动，下一自己的回合恢复；带「先攻」词条的棋子不受影响（仅荧光绿边框，右上不再画小旗）。**只做商店→棋盘/备战席、备战席→棋盘、备战席内移动/交换；三合/出售已接；不做棋盘→备战席。**
- **出售**（`core/rules/sell_rules.gd` + `scripts/ui/sell_shovel_view.gd` + `scripts/shop/sell_shovel_layout.gd` + `scripts/art/sell_shovel_art.gd`）：商店下沿、金币牌左侧空档放一枚水墨小铲（净涂盘面优先，其他盘面自动避让）；按住左键拖到己方棋盘任意位置的普通棋子或备战席棋子上，松手出售。出售固定 **1 金**（`data/shop_pools` 的 `sell_gold`），按星级返池 **1★1 / 2★3 / 3★9** 份，非商店来源返 0；英雄、敌方、空格、pending merge 拒绝；出售不消耗行动、不走死亡/亡语。拖动时己方棋子淡朱砂环，目标加粗准星；成功后朱砂爆闪 + 金币飘字。联机由客机发 `sell_unit {unit_id}` / `sell_bench {index}`，房主执行 `SellRules` 并广播快照；快照 `format 17` 不新增出售字段，池余量仍只房主可见；`lan_sell_pair` 覆盖。
- **全棋子攻击**（`core/rules/attack_rules.gd` + `scripts/match/attack_gesture.gd` + `scripts/ui/attack_arrow_layer.gd` + `scripts/board/unit_attack_fx.gd`）：任意当前方可行动棋子按住左键 200ms 进入炉石式箭片瞄准；瞄准目标由 `AttackRules` 统一校验，松手在合法目标格攻击，别处取消。英雄→英雄/普通棋子伤害=攻击方左上角星级（当前=商店等级 1–5）；普通棋子→普通棋子伤害=ATK 普通伤害管线；普通棋子→英雄伤害=攻击者 `rarity` 点数。攻击消耗行动；英雄 HP≤0 立即 `MATCH_END`，普通棋子死亡永久移除。近战前冲回位，远程（rng>1）简单红色弹道；命中闪红并飘伤害数字。**嘲讽拦截提示（2026-12-14）**：松手目标本来合法、只因射程内存在生效嘲讽而不可选时，不提交攻击，在目标旁显示「请 攻 击 带 有 嘲 讽 的 棋 子」并让射程内嘲讽格红色描边脉冲后淡出，同一提示 3 秒冷却（`AttackRules.taunt_targets()/blocked_by_taunt()`）。

- **战斗表现队列（2026-12-14）**（`scripts/match/combat_presentation_queue.gd` + `scripts/main_combat_visuals.gd`）：攻击、技能、火眼金睛的表现串行播放，一次只播一个，快速连续操作不再动画重叠；HP 徽记、受击红闪、伤害数字统一在命中帧更新（`board.hold_unit/release_unit` 带持有计数的数值锁，锁定时同步不覆盖 HP/ATK、不移除视图，队列空闲时统一对账）。纯表现层：不新增命令或快照字段，客机按公开事件回放同一队列。单事件按表现时长出队并带 1 秒超时兜底；重赛/返回大厅清空队列与数值锁。**输入锁已实现（2026-12-15，a. 全锁）**：表现期间 `can_place_now()` 为 false，棋盘、商店、备战席、出售、技能栏与结束回合都不接受操作，设置/ESC 例外；队列空闲或超时后自动恢复。**1 格指令缓冲未做**，登记为 v2 可选（`docs/12` F12，非必须，见 `docs/13` A8）。
- **棋子介绍框**（`scripts/ui/piece_info_panel.gd` + `piece_info_layout.gd` + `piece_info_art.gd` + `piece_info_decor.gd` + `piece_info_builder.gd`）：悬停棋盘棋子格/棋子本体、备战席棋子格、商店货位时，在棋子**朝画面中心一侧**弹出宣纸大框（金菱形指向棋子）：放大棋子令牌、名称、阵营 · 费用、带「稀有度」标签的菱形、星级、生命/攻击/移动/射程、技能名与描述（标题显示主动/被动技能名；仅普攻或没有技能时标题只写「技 能」、不拼「普攻」，描述显示「暂 无」）、永久加成（无则不显示）；英雄显示「英」字朱印、不显示星级栏。纯被动层 `MOUSE_FILTER_IGNORE`，不拦截点击；离开 80ms 后收起，拖拽/技能栏/宝箱/设置/结算/技能瞄准时让位。**层级必须高于出售铲子/拖拽层**（介绍框 3620 > 铲子 3600），低于宝箱动画 3650 / 宝箱浮层 3700 / toast 3800 / 设置 4000，反向覆盖视为回归（`06` §5.5.5、`13` §7）。**介绍框令牌不绘制关键词印章**（2026-12-18 用户最终决定：`_update_preview()` 传 `set_keywords({})`，`KEYWORD_STAMPS.draw()` 关键词空则早退），关键词由介绍框下方文字行展示；此前「方案 A」的覆盖层 `piece_info_stamp_overlay.gd` 已撤销删除、preload / 成员 / 创建 / 定位 / 调色 / 显隐接线清理干净无残留；共享令牌绘制零改动，棋盘 / 备战席 / 拖拽影子 / 三合 / 宝箱候选印章原样；介绍框外框 / 星级 / 稀有度 / 沙漏 / `set_sick(false)` / 层级 3620 保留，大图棋子外框 / 星级仍按现状被大图盖住；纯表现层 format 22 不变、无新命令 / 快照字段 / 隐藏信息。只读权威单位或己方商店/备战席信息，不读池余量；联机不需要新命令或快照字段（客机本地表现）。
- **七枚棋子矢量美术**（`scripts/art/piece_art.gd` + `piece_view.gd`）：棋盘用令牌样式（金框漆牌 + 徽记 + 稀有度星点 + 召唤失调沙漏（2026-12-18：中心 (0.842,0.158)、半径 0.1215=0.135×0.9，含金色圆环描边整体收在金框外缘 0.02..0.98 / 圆角 0.145 内；棋盘/备战席/拖拽影子/介绍框预览共用，180° 只翻转位置不改几何；预览 `preview/hourglass_old_vs_new_3x.png`）；先攻仅荧光绿边框，不画小旗），商店用宽幅卡（左侧徽记圆牌 + 墨扫 + 右侧名称/朱印价格）。七种徽记：`blade` 墨刀客、`orb` 玉灵、`brush` 墨笔客（3★）、`jade_sword` 玉衡剑卫（4★）、`dragon` 墨渊龙将（5★）、`monkey` 猴哥（动物园，黑/金/红）、`root` 硕根（卷王，土黄 + 墨）；当前 7 枚均 3 金。
- **外部插画 4 个用图位置（2026-12-16，仅普通棋子；替换原「棋子中央插画外部图片」条目）**（`scripts/art/piece_art_assets.gd` + `piece_art.gd` + `piece_info_panel.gd` / `piece_info_layout.gd`）：按约定目录 `res://assets/art/pieces/<faction>/<piece_id>/` 解析 `head.png`（商店圆牌头部特写，圆形 cover 裁切）/ `shop_bg.png`（商店整卡底层背景，约 3.5:1，圆角裁切，圆牌/名称/价格/金线盖在上层）/ `token.png`（棋盘/备战席令牌图，按 `TOKEN_ART_RATIO` 1.70 等比居中，超出圆角内框裁剪不显示 `piece_art_clip.gd`，不画内圈细金线与底纹，可选 `visual.token_bg` 底色）/ `full.png`（介绍框完整大图，不裁剪叠在预览令牌外框上、允许溢出 96 座位呈现立体效果）；`visual.shop_head` / `visual.shop_bg` / `visual.token`（旧 `visual.icon` 回退）/ `visual.full` 可显式覆盖。**逐张缺省回退现状**：缺 head → 矢量徽记、缺 shop_bg → 宣纸底、缺 token → 矢量徽记、缺 full → 用 `token.png` 不裁剪放大（`showcase_texture`）；开发期启动 `main_ready` 调 `warn_missing_pieces` 主动列出每枚普通棋子缺哪张（英雄不纳入）。介绍框普通棋子改为顶部 `STAGE = 144` 立绘舞台 + 居中 96×96 预览令牌（隐藏内嵌裁剪版 `PieceView.set_token_art_visible(false)`），姓名列与分隔线/属性栏排到舞台外，属性栏整体下移不被大图遮挡；数值栏保持现状不加初始值；英雄保持原 96 紧凑布局。`PieceView` 统一 `TEXTURE_FILTER_LINEAR_WITH_MIPMAPS`；框、光线、星级、稀有度、沙漏、隐身烟雾、关键词印章、HP/ATK 徽记、受击/增益仍程序绘制；拖拽影子/三合交换/宝箱候选共用 `token.png`。纯表现层：无新命令/快照字段，客机按公开 `def_id` 本地加载同一资源；不做 `user://` 游戏内本机导入。首枚接入猴哥 `assets/art/pieces/zoo/monkey_king/`（4 图齐备：`head.png` 256×256 / `token.png` 512×512 / `full.png` 1024×1024 / `shop_bg.png` 1024×293，透明抠图 + mipmap；其余 6 枚普通棋子暂缺按回退显示；`test_piece_art_token_image` / `test_piece_art_slots` / `test_piece_info_layout` 覆盖）。
- **属性/技能**：所有单位属性只剩 `hp/atk/mov/rng`，`def/res` 已从数据、模型、快照与伤害管线删除（当前快照 format 17）；猴哥 `monkey_king` 拥有 `basic_attack` + `monkey_somersault_cloud`（筋斗云）+ 词条「先攻」`first_strike`、硕根 `huge_root` 拥有 `basic_attack` + `involution`（被动「内卷」）、墨刀客 `ink_blade` 拥有 `basic_attack` + `ink_veil`（上阵自动隐身 1 回合「隐锋」），其余普通棋子目前只有 `basic_attack`；英雄墨将「墨锋」与玉主「玉鸣」、猴哥「筋斗云」与 1★ 强化「隐身法」（`monkey_enhance_yinshen`）/「火眼金睛」（`monkey_enhance_huoyan`）/「七十二变」（`monkey_enhance_qishier`）、硕根「内卷」、先攻词条均已实装；2026-12-14 起圣盾/嘲讽/风怒/吸血/反伤也作为通用词条接入（见下），schema 保留给后续技能。
- **金币牌**（`scripts/shop/gold_purse_layout.gd` + `gold_purse_view.gd`）已接入：位于商店右下、备战席右上，显示「当前金币 / 本回合上限」；米白宣纸底 + 金线 + 朱印「金」（与商店面板同一套宣纸纹理），上限 ≤12 用方孔钱逐枚显示，测试模式 100 金用金色进度线；空档不足时落到商店右下外侧（2026-12-17 面板加宽后该后备位只剩约 180–200px，阈值 `190ui→140ui` 让金币牌缩宽继续可见，不压加宽面板/备战席）。本地/热座读当前行动方，联机读 `local_side`；联机快照 `format 17` 同步 `players{gold, own_turn_index, shop_level, shop_upgrade_discount, bench_unlocked, bench}`（均为公开信息；`bench[]` 为 `{kind:"piece", piece_id,star,bonuses,enhancements}` 或 `{kind:"chest", rarity[, choices]}`），客机按 `economy` 本地算上限。金币/商店/攻击权威在房主：客机没有改金币、商店或单位 HP 的命令，`end_turn`/`move_unit`/`upgrade_shop`/`refresh_shop`/`set_shop_lock`/`buy_piece`/`deploy_piece`/`move_bench`/`swap_bench`/`sell_unit`/`sell_bench`/`place_merged_piece`/`attack_unit`/`use_ability`/`use_cloud`/`use_enhancement`/`open_chest`/`choose_chest_reward` / `unlock_bench_slot` 之外的命令（含伪造 `set_gold`）一律被忽略并回快照；`lan_move_pair` 覆盖伪造金币，`lan_shop_pair` 覆盖升级，`lan_shop_pool_pair` 覆盖刷新/锁定/商店格私有/池份数，`lan_purchase_pair` 覆盖购买/备战席内移动与交换/部署，`lan_merge_pair` 覆盖三合/pending/落点，`lan_sell_pair` 覆盖出售/英雄拒绝/返池，`lan_chest_pair` 覆盖宝箱生成/开箱/选奖励，`lan_attack_pair` 覆盖英雄/普通棋子攻击命令与快照，`lan_ability_pair` 覆盖墨锋释放、客机表现与越权拒绝，`lan_cloud_pair` 覆盖筋斗云移动/强化/客机腾云表现/越权拒绝。
- 联机快照 `format 17`：`players{side}` 只给接收方附带自己的 `shop_slots` / `shop_locked`；`players{side}` 另带公开的 `bench_unlocked`（已解锁格数，棋盘上限 = 7 + 该值）；`bench[]` 为 `{kind:"piece", piece_id,star,bonuses,enhancements}` 或 `{kind:"chest", rarity[, choices]}`，宝箱本体双方公开、候选只发给主人；`shop_sold_out{}` 公开；`pending_merge{side,piece_id,star,bonuses,enhancements,stealth,keywords}` 与 `pending_chest{side,index}` 公开；`merge_seq` / `merge_events[]` 供三合动画，`ability_seq` / `ability_events[]` 供英雄技能表现，`cloud_seq` / `cloud_events[]` 供筋斗云表现，`huoyan_seq` / `huoyan_events[]` 供火眼金睛表现，`transform_seq` / `transform_events[]` 供七十二变变身/变回；池剩余份数只在房主/单机调试快照里，客机可见「售罄/有货」但看不到具体余量。`units[]` 带 `entry_seq/def_id/star/bonuses/ability_bonuses/enhancements/cloud_used/traits/stealth/mark_target/mark_turns/huoyan_used/keyword_stacks/attacks_made/moved`，变身中另带公开 `transform{target_unit_id,target_def_id,target_side,original_def_id,original_star,remaining_turns,damage_taken}`；`stealth` 与 `mark_turns` 为**完整回合数**（2026-12-15 统一计时），`stealth`、`mark_turns`、`transform`、`keyword_stacks`、`attacks_made`、`moved` 公开；`bench[].stealth`、`bench[].keywords` / `pending_merge.stealth`、`pending_merge.keywords` 为三合保留的可选字段。
- 背景书法块整体移到最右侧；棋盘与商店之间的窄缝改为**双方竖排名字**（对手在上、自己在下；`敌` 贴棋盘上边，自己在棋盘底部两行内，名字过长时底边贴棋盘底边；「八八之局」已移除，`scripts/match/side_names_view.gd`）。**2026-12-17 主场景书法块文字全部清空**：删除大字「玉弈」、金线菱形、副题「净涂棋局」、朱印「弈」、竖排「一局山河」；`main_ornaments.build_left` 仅保留空 `Calligraphy` 占位 Control（位置/可见性计算保留；2026-12-17 商店面板向右加宽后右侧空间不足时占位自动隐藏，全屏宣纸背景纹理不动），`main.gd`/`main_layout.gd`/`main_style_controller.gd` 删除对应节点字段、摆放与 `update_theme_text()`；右上角「ESC 设置」+齿轮按钮（`build_hint`）保持不变；大厅/加载页标题不动；纯表现层无命令/快照字段。联机状态改为**画面右下角**细窄两行条，只保留模式/角色/对局号/阵营（名字不重复）；商店面板上沿 94→68→16、高度 560→586→638，面板向上贴到画面顶部附近、下沿不变（避免顶到备战席），书法块占位仍停在原顶线。
- 本地/热座/联机棋子已可移动：可行动棋子悬停放大；**左键按下只开始长按攻击计时，松开左键才选中并显示绿色可达格**（英雄为切比雪夫距离 1）；点击绿格移动并消耗本回合行动，点击其他位置取消。联机由客机发 `move_unit`，房主执行并广播完整单位快照；客机不本地提交移动。
- 本地/热座/联机全棋子已可攻击：长按任意可行动棋子 200ms 出现**炉石式厚红色箭片链 + 带凹口的大号红色箭头**；整条虚线是一条**横向单弧**（起点—终点为弦、控制点沿法线偏出，只一个弧度；鼓出量按 `|dir.x|` 缩放，与棋盘侧边平行时为直线），也是从这条弧带上剪下来的段：带子宽度只随离棋盘高度平滑变化（弧顶最宽、两端最窄，幅度很轻），相邻段补上缝隙能接成一条完整弧；起伏段自身更短；**箭头方向取弧线末端切线**（竖直 0°、水平约 15°，中间连续过渡），尖端始终落在目标格中心；**箭片按「本片长度 + 固定缝隙」等缝排布并沿路径向箭头方向持续滚动，滚动时缝隙仍一致**（循环点取起点步长，画面无跳变，新片在起点淡入）；箭片离棋盘越高，墨影越偏下越淡越散；箭片从棋子朝向目标的**边缘**出发，随鼠标/目标方向实时调整；末片在箭头底部前截断；可攻击目标格出现大号红色十字准星与细红框；松手在目标格攻击，别处取消；短按松开则回到移动选择。英雄→英雄/普通棋子按左上角星级伤害；普通棋子→普通棋子按 ATK；普通棋子→英雄按 rarity。攻击消耗行动；英雄死亡立即结束；普通棋子死亡移除。近战前冲，远程 `rng>1` 发射简单红色弹道。联机由客机发 `attack_unit { attacker, target }`，房主执行 `AttackRules` 并广播快照；客机不本地扣 HP。
- `max_rounds` 由 `data/match/standard_match.json` 控制，当前 30（规则基线见 D9）。
- 默认棋盘已接入双方英雄与普通棋子的矢量视图（英雄 + 6 枚商店棋子均可移动；全棋子普通攻击已接入；墨将「墨锋」、玉主「玉鸣」、猴哥「筋斗云」主动技能均已接入）。
- **全棋子生命徽记**（`scripts/art/hp_badge.gd`，英雄/普通棋子共用）：棋子右下角画血滴 + 当前点数生命；满血数字白色，未满血红色；血量数字 ≥1000 按 K/M/B/T… 缩写（1500 → 1.5K、2000 → 2K、1000000 → 1M）。HP 由 `board.sync_units()` 从 `BattleUnit.hp/max_hp` 同步，联机随 `units[]` 快照到达，客机照常显示；只做显示，不新增命令与隐藏信息。
- **英雄星级徽记**（`scripts/board/hero_piece_view.gd` + `scripts/art/hero_rank_badge.gd`）：英雄棋子**左上角**画窄长水墨盾形墨底 + 双线描金 + 金色五角星；星数**暂定等于该英雄所属方当前商店等级（1–5）**，商店升级后即时变化；1–2 星单行、3 星 2+1、4 星 2+2、5 星 2+1+2。星级由 `main._sync_hero_stars()` 从 `players{shop_level}` 同步；商店等级是公开信息，联机随 `format 17` 快照到达，客机照常显示，不新增命令与隐藏信息；不改变 `rarity`。**2026-12-08 起英雄攻击英雄/普通棋子临时用该显示星级作为伤害**（见 H1g）；正式英雄伤害仍待 H1a 统一。
- **普通棋子攻击力徽记**（`scripts/art/atk_badge.gd` + `piece_view.gd`）：普通棋子**左下角**画圆形描金盾牌（比初版放大 10%）+ **从左上插入、右下穿出剑尖**的**水墨风长剑（再放大 10%）**（宣纸白剑身 + 墨线勾边 + 淡墨晕 + 叶形墨格 + 朱砂缠绳/剑穗 + 飞墨）+ 白色 ATK 数字；**数字与右下角 HP 数字沿竖直中轴对称**（数字锚点镜像 HP 圆心；盾心再向数字左上偏移约 0.08 倍名义半径，半径按最外金缘底边不动反推），字号/粗细/描边也与 HP 数字一致（0.20 倍边长、700 粗体）；两位数字自动缩小落在盾内，≥1000 沿用 HP 的 K/M/B/T… 缩写。ATK 由 `board.sync_units()` 从 `BattleUnit.atk` 同步；备战席/拖拽影子从棋子 `stats` 同时读 `hp`（满血显示）与 `atk`；英雄、商店宽卡不显示这两个徽记。只做显示，不新增命令与隐藏信息，联机随 `units[]` 快照到达；不参与规则，不随 180° 翻转旋转。
- **属性加成绿色数字（2026-12-12）**：普通棋子 HP/ATK **高于当前星级默认值**时数字显示水墨翠绿（`#3fbf63` + 深墨绿描边），默认值走 `StarRules.base_stats_for()`（`stats × star_scaling`，棋子可选 `stats_by_star` 覆盖）；**掉血红 > 满血有加成绿 > 白**，2★/3★ 升星不算加成。`PieceView.set_stat_baseline()` 在每次属性同步时重比，未来临时加成到期会自动恢复。棋盘、备战席、拖拽影子、宝箱/交换动画共用；英雄没有加成来源保持现状，介绍框数值暂不上色。只读最终 `atk/max_hp` + 公开配置/星级，联机不需要新命令或快照字段。
- **三合一**（`core/rules/merge_rules.gd` + `core/rules/star_rules.gd` + `scripts/ui/merge_place_prompt.gd`）：3 枚同名同星 → 高 1 星（最高 3★）；2★ 生命/攻击 ×2、3★ ×4；只算己方棋盘普通棋子 + 备战席；合成后先去备战席（下排最左→上排最左）；备战席满时 `pending_merge`，玩家在己方两行选空格；两行也无空格则回收并返还池份数；召唤失调（带「先攻」词条的棋子除外）；三枚永久增益相加。棋盘/备战席/拖拽影子顶部中央显示 1–3 颗小金星，3★ 加淡金环。购买/部署成功后自动检查；2★ 放下时再检查 3★。三合动画 `scripts/ui/merge_animation.gd`：三枚弧线聚拢 → 金色涡旋/爆闪 → 星级文字；`MatchDirector.units_merged` + 客机 `merge_visual_requested`。联机 `format 17` + `merge_seq/merge_events` + `place_merged_piece`。
- **三合宝箱**（`core/rules/chest_rules.gd` + `scripts/art/chest_view.gd` + `scripts/ui/chest_reward_view.gd` + `scripts/ui/chest_animation.gd` + `data/rewards/chest_reward.json`）：己方 2★/3★ 普通棋子落盘 → 先三合 → 再尝试在备战席生成宝箱；优先刚空出的格子，备战席满则丢失。宝箱稀有度生成时锁定 `min(商店等级+1, 5)`，奖励固定 1★。右键 → 「打开」→ 1–3 张候选（目标稀有度、池剩余份数 > 0 的不同棋子，按份数加权、不重复；不足 3 张有几个出几个；0 份不能开）；每张候选占 1 份池，选中实扣并 `shop_owned +1`、未选退回，奖励 1★ 落回宝箱格并检查三合。开箱后进入 `pending_chest` 强制选择：可关闭浮层观察，但购买/出售/刷新/升级/锁定/部署/移动/攻击/结束回合/三合落点/开另一个宝箱全部锁住。宝箱占 1 个备战格、不可出售/部署/三合；可在备战席空格间拖动（2026-12-10）。表现层：宝箱在空出的备战格原地弹出（金色墨环/「宝 箱」），选牌后奖励棋子从卡片中心沿弧线飞到宝箱格，落地后才刷新备战席；关闭候选不隐藏界面，保留常驻「打开」按钮（金色光环，位于面板右侧垂直居中）+ 全屏透明挡板；挡板只拦左右键、放行 hover（棋盘格/可行动棋子/英雄/商店货位 hover、金币牌/齿轮/宝箱 tooltip、手型光标），点按钮外任何位置显示红色「请先选择宝箱中的奖励」并弹一下按钮，右键不再重开；左键设置齿轮可直接打开设置（与 ESC 相同）。联机房主权威：`open_chest {index}` / `choose_chest_reward {index, choice}`，快照 `format 17` 带 `bench` 宝箱条目与 `pending_chest`，候选只发给主人；`lan_chest_pair` 覆盖。
- **结算/重赛/返回**（`scripts/ui/match_result_view.gd` + `shaders/result_ink.gdshader` + `scripts/main.gd` + `core/net/rematch_state.gd`）：英雄死亡或 30 回合平局后显示**水墨立轴结算层**（水墨纱 + 宣纸立轴 + 墨/金双框 + 卷轴杆 + 大字水印 + 朱印 + 竖排小字）；结算前先等最后一击/阵亡动画（英雄红闪 + 倾倒/淡出 + 墨晕/朱砂环/「陨」字，纯平局至少 0.5s，阵亡为攻击时长 + 0.3s），不再让 TurnHud 大横幅抢戏；单机点「再来一局」→ `LocalTurnFlow.restart()` → `MatchDirector.restart(新种子)`；联机双方都点后房主重开，协议 v3 `REMATCH {request/status/start}`，只换 `match_seed`、`match_id` 不变，客机应用新快照，不退出 `main.tscn`、不断连接；「返回大厅」离开当前房间/会话。房主先手、不换边；`main_result_check` + `lan_rematch_pair` 覆盖。文档见 `decisions/0018`。
- **英雄技能菜单**（`scripts/ui/hero_skill_menu.gd` + `scripts/ui/skill_cost_view.gd` + `scripts/main.gd` + `data/heroes/*.json` 的 `skills`）：右键当前行动方英雄或其所在格 → 在棋子右侧（贴近右边缘时自动翻到左侧）弹出宣纸底技能面板，逐行显示技能名 + 方孔钱金币价签；面板从英雄边缘滑出、按钮错峰淡入/位移、悬停有金色描边与轻推、连接线带呼吸光；**悬停技能行在行外侧弹出水墨描述框**（`scripts/ui/skill_desc_tooltip*.gd`：宣纸底 + 朱印「述」+ 技能名 + 金线 + 描述，空描述显示「暂无」，指针离开行与框后收起，纯被动层不拦鼠标）。**按住技能行 0.2 秒（与攻击长按一致）可直接进入瞄准并沿用手上这次左键按压**：拖到合法目标上松手即释放，一次按压完成；0.2 秒内松开仍是两段式。**墨锋 / 玉鸣已实装（2026-12-11）**：点技能进入瞄准，敌方非英雄目标亮红框，按住左键拉箭、松开在合法目标上释放（快速点击也可）。墨锋：2 金 + 行动、1C、伤害 = `ceil(目标最大生命 × 50%)` 直接扣 HP，水墨残影表现。玉鸣：3 金 + 行动、3C（切比雪夫，无需视线）、固定 3 点伤害（普通伤害管线，可吃未来加成）；恰好击杀（最终 HP 正好 0，含护盾吸收后）时该技能永久 +1，整局累积、无上限、重赛重置；玉磬/音刃/玉璧/朱印/玉碎表现。联机 `use_ability` + 快照 format 17 的公开 `ability_seq/ability_events` 与 `units[].ability_bonuses`。其它技能效果待 F4/H1 确认。**选目标聚焦层（2026-12-13）**：点技能进入选目标时全屏轻压暗（约 35%）、可选目标在暗层之上重绘高亮边框（技能红 / 筋斗云绿 + 外侧四角准星，无填充、画在格子外侧，不遮棋子 HP/ATK 徽记；聚焦期间瓷砖红色技能高亮隐藏；悬停/瞄准的合法目标棋子临时抬到暗层之上保持全亮，静态不呼吸），屏幕中央一行呼吸的金色「请选择一个目标」；按住拉箭或悬停到合法落点后提示消失，选择完成/取消后恢复；瞄准箭头聚焦期间临时提升到暗层之上（`scripts/ui/targeting_focus_overlay.gd`，纯本机表现，不新增命令/快照字段）。技能栏是临时上下文面板：**左键外部 = 先收栏、原操作继续**（含从商店/备战席开始拖拽）；**右键外部 = 收栏并吃掉右键**；右键同英雄关闭、另一英雄切换；`B/F10/F11` 先收栏再执行；**ESC 方案 C**（开着时只收栏，不打开设置；再按才开设置）。主动浮层（宝箱、设置、三合落点、结算、另一技能栏）先收栏，不能叠两个操作层；**悬停 tooltip/介绍框等被动提示层不关闭技能栏**，两者只做视觉避让。技能栏本身是纯本机 UI；英雄技能释放新增联机 `use_ability` 命令与快照 format 17 的公开 `ability_seq/ability_events`，房主权威，客机只发命令并按事件播放表现。**棋子受击反馈（普通/英雄同一套，2026-12-11）**：技能或普攻命中时红闪 + 白热冲击环 + 横向轻震并自动归位（`scripts/art/hit_feedback.gd` 共用参数与绘制，`PieceView` / `HeroPieceView` 均由进程驱动，不依赖 Tween）；**受击强度按「伤害 / 目标最大生命」开方分档（0.35–1.1），致死一击至少进入最高档，英雄与普通棋子共用同一比例**；阵亡目标在受击表现播完（约 0.24 秒）后移除，不再命中同帧消失。纯本机表现，不新增命令/快照字段。**增益反馈（2026-12-12）**：已有棋子属性变大时飘 `+N/+N` 并播放底部金色光晕 + 金色墨环（`scripts/art/buff_feedback.gd`，按总加成点分档，大档加第二圈内环与更多光点；`PieceView`/`HeroPieceView.play_buff()`）；由公开的 `max_hp/atk` 变化在本地推断，联机客机同样可见，不新增命令/快照字段。
- **猴哥筋斗云已接入 `main.tscn`（2026-12-12）**（`core/rules/cloud_rules.gd` + `scripts/match/cloud_target_gesture.gd` + `scripts/board/cloud_move_fx.gd` + `data/abilities/monkey_somersault_cloud.json` + 9 个 `monkey_enhance_*.json`）：右键当前行动方猴哥/其所在格 → 技能栏「筋斗云 + 已获得强化」；筋斗云 **0 金、不消耗行动、每回合 1 次**，需在**敌方区域**（player 0–1 / enemy 6–7），点己方两行空格腾云移动（弧线 + 云气轨迹）；移动后获得 1 个当前星级、**尚未拥有**的随机强化（每星级 3 个，拿满后只移动）；强化效果逐个接入（1★ 隐身法 / 火眼金睛 / 七十二变与 2★ 三头六臂 / 画地为牢 / 定身术均已实装，2★ 池三项全部实装，定身术见 `decisions/0036`；3★ 救命毫毛已实现并复核通过（见 `decisions/0037`，被动免死救回备战席、format 23，tester 独立验收通过、无阻断，reviewer 审查通过、无阻断）；3★ 法天象地 / 金刚不坏之躯仍只做名称与按钮），三合时去重合并保留；**`action_cost: "none"` 的免费技能无视召唤失调**（2026-12-13 通用规则），冻结按 N16 预留。联机 `use_cloud {caster, col, row}`，快照 `format 17` 公开 `cloud_seq/cloud_events[]`、`units[].enhancements/cloud_used`、`bench[].enhancements`，随机用独立 `effect_rng` 由房主决定；`lan_cloud_pair` 覆盖。**是技能、不算普通移动 / 凌空（不消耗行动 / 不占普通移动行动次数 / 不置 `moved_this_turn`）；但确实改变棋子所在格，按「换格 / 位移（移动）」触发相应效果（现有破隐、离开罩格结束自己的罩、拾取地面宝器等照旧；此类通用换格触发目前尚无，未来加入时适用）；不触发三合宝箱。**
- **火眼金睛已接入（2026-12-13；2026-12-15 统一计时）**（`core/rules/huoyan_rules.gd` + `core/rules/enhancement_rules.gd` + `scripts/board/huoyan_fx.gd` + `data/abilities/monkey_enhance_huoyan.json`）：猴哥 1★ 强化。**被动**：无视敌方隐身，普攻/技能可直接指定隐身目标；不解除隐身、不让队友打、命中不破隐；对所有 `stealth` 来源和未来光环隐身都只做“个人真视”。**主动**：1 金、**不占行动**、每个己方回合 1 次、**召唤失调可放**、冻结不能放；全图选一个棋盘上的敌方单位（含英雄，不需要视线），标记 **3 个完整回合**（拥有者=施法猴哥，只在其对手回合结束扣 1，或直到下一次普攻该目标）；若目标隐身则立刻清除当前隐身（所有友方都能打，之后可重新隐身）；猴哥对其下一次**普攻**最终伤害 **+2**（只对普通棋子，英雄不加；命中后消耗标记；打别的目标/技能不消耗）。同一目标可重复标记，旧标记回收再挂新标记，不叠层；多猴独立、+2 可叠加、队友不享受。**不在棋盘画常驻标记**；技能栏第二行显示“标记：XXX · 剩 N 回合”。联机 `use_enhancement {caster, enhancement, target?}`（隐身法不带 target），快照 format 17 公开 `units[].mark_target/mark_turns/huoyan_used`、`huoyan_seq/huoyan_events[]`；`lan_huoyan_pair` 覆盖。**绿框**同时检查 `abilities` 与 `enhancements` 里的免费技能：召唤失调但火眼金睛可用的猴哥亮绿框，左键不进入移动/攻击，右键开技能栏。规则见 `decisions/0028`。
- **五种关键词已接入（2026-12-14）**（`core/rules/keyword_rules.gd` + `keyword_draw_rules.gd` + `unit_damage.gd` + `combat_resolution.gd` + `data/keywords/{divine_shield,taunt,windfury,lifesteal,thorns}.json`）：圣盾（全额挡一次并破碎、多来源刷新、被挡时反伤与吸血都不触发）、嘲讽（只限普攻、射程判定、隐身失效）、风怒（每回合两次普攻）、吸血（普攻按实际掉血；打普通回自己、打英雄回己方英雄）、反伤（受普攻掉血后反弹、可叠至 99、对英雄 min(稀有度,N)）。一次普攻顺序 **伤害→反伤→吸血→死亡检查**，吸血可救回被反伤打死的攻击者。硕根 2★ 内卷实际触发时 20% 等概率抽五词条之一（有效份数即时过滤，已满层的为 0；破盾圣盾算失去、隐身嘲讽仍算拥有）。介绍框词条区显示一行 `圣盾、嘲讽、反伤 2`；**令牌印章已做（`scripts/art/keyword_stamps.gd`；2026-12-18 菱形化 + 菱形放大/字号与槽位最终定稿）**：棋盘/备战席/拖拽影子/介绍框预览令牌左右两列朱砂小印（盾/嘲/怒/吸/反/减/先），固定顺序与「保留最近 N 枚」逻辑不变；无召唤失调沙漏时最多 5 枚（左 3 右 2），超过 5 个时右列最下格画竖排省略号；**有召唤失调沙漏时最多 4 枚（左 3 右 1）**，超过 4 个时右列那格画省略号；红框边长 `STAMP_SIZE=0.1936`h 的方框旋转 45° 成**菱形**（`DIAMOND_ANGLE=π/4`，对角线≈0.2738h、半对角≈0.1369h；`TILTS` 手盖小倾斜只叠加在菱形框上（±0.03–0.06 rad），内圈金线/描边/投影随菱形一起转，汉字/上标保持正立居中）；两列中心 x=0.155/0.845h，左列中心 y=0.135/0.385/0.635h（`STAMP_PITCH[0]=0.25`），无沙漏右列中心 y=0.27/0.525h（`COLUMN_START_Y[1]=0.27`、`STAMP_PITCH[1]=0.255`），**有沙漏时右列只画 1 枚、固定在 (0.845,0.42)** 避开沙漏；菱形对角线大于行距、相邻红框纵向交叠（左约 0.031h、右约 0.019h，用户已授权接受），但汉字/上标不相压（净空 1.7–5.7px）、上标不裁切（右缘 ≤0.9964h），左上菱形顶缘约 -0.0019h（≈0.2px）微越令牌上沿、汉字仍在内，右下列距 HP 血滴 11.34–21.41px；已核实字形相对菱形中心居中（偏移≤1px、无系统性偏差，居中算法未改）；汉字字号=`STAMP_SIZE×GLYPH_SCALE`（`GLYPH_SCALE=1.273`，≈0.2464h，27px@110.35 / 21px@84.75 / 39px@160，像素大小维持原样；单字与带数值同字号、居中于菱形允许探出菱形、深墨描边≤2px）；反伤/减伤 >1 为汉字右上角上标（汉字字号×0.60，两位再×0.82，相对汉字中心偏移 (0.45,-0.20)×汉字字号，带数值汉字与单字同基准居中菱形不让位，不压同列上一枚汉字/HP/ATK/沙漏（沙漏中心 (0.842,0.158)、半径 0.1215，含描边收在金框内）/星级牌/令牌边界）；介绍框预览令牌复用同一印章，词条文字行由 12s 放大到 15s（墨色 0.90），其它正文不变；纯表现层无命令/快照字段（format 21 不变），客机本地同逻辑绘制；测试 `test_keyword_stamps` / `test_piece_info_layout` / `main_keyword_stamp_check`，验收截图脚本 `tests/visual/keyword_stamp_showcase.gd`（`preview/keyword_stamps_*.png`），交互预览 `tests/visual/keyword_stamp_preview.tscn`；商店宽卡、英雄圆牌、三合动画未做。联机无新命令；快照 format 17 公开 `units[].keyword_stacks/attacks_made/moved`、`bench[].keywords`、`pending_merge.keywords`；客机不掷骰。规则见 `decisions/0029`。
- **猴哥强化「隐身法」已接入（2026-12-13；2026-12-15 统一计时）**（`core/rules/stealth_rules.gd` + `BattleUnit.timed_effects` + `data/abilities/monkey_enhance_yinshen.json`）：技能栏按钮，**1 金 + 本回合行动**，每个己方回合最多 1 次、**隐身期间不能续放**；隐身 **3 个完整回合**（拥有者相对，只在猴哥方对手回合结束扣 1，第 4 个己方回合开始前解除），UI 显示剩余回合数 3→2→1。隐身期间**不能被敌方攻击/技能直接指向**（含敌方英雄技能；己方技能、非指向效果不受影响），仍占格挡路。猴哥**普攻或使用筋斗云立即破隐**，移动不破。表现：棋子缠一层水墨烟雾（`PieceView.set_stealth` / `piece_art._draw_stealth_smoke`），星级徽记压在烟下，边框与 HP/ATK 数值保持清晰；不再整枚半透明，也不再画「隐 N」标记。三合保留剩余完整回合（取最大值），经 `bench[].stealth` / `pending_merge.stealth` 传递。联机 `use_enhancement {caster, enhancement}`，房主用 `StealthRules` 校验并广播快照；`main_stealth_check` 覆盖主场景，`lan_stealth_pair` 覆盖同步与越权拒绝。规则见 `decisions/0026`。
- **猴哥强化「七十二变」已接入（2026-12-15）**（`core/rules/qishier_rules.gd` + `core/rules/duration_rules.gd` + `data/abilities/monkey_enhance_qishier.json`）：1★ 猴哥主动技能，**3 金 + 本回合行动**，每己方回合 1 次、变身期间不能续放、变回后无冷却；召唤失调 / 冻结不能放；全图选除自己外棋盘普通棋子（双方、含其他猴哥；不含英雄 / 备战席 / 变身中棋子；敌方隐身需火眼金睛真视）；成功才扣金耗行动；复制施放瞬间目标当前状态（当前 HP = 目标当前 HP、星级、技能、词条、加成、强化、当前隐身；不复制火眼金睛标记与本回合行动状态）；持续 3 个完整回合（拥有者相对，位于回合结束被动之后、死亡检查之前），目标死亡 / 离场不影响，变身中死亡直接移除；自身强化挂起且照常倒计、变回恢复；变身期间获得的变化变回时丢弃；变回 HP = 原身 H0 - 变身期间实际受伤 D（≤0 变回瞬间死亡，目标旧伤不回算）；打英雄按复制体 rarity；变身期间不参与三合、可出售且按猴哥原身份原星级返池；**不算入场 / 落盘**：不改 `unit_id` / `entry_seq`，不触发召唤失调 / 三合 / 宝箱。表现：令牌切换为复制体外观 + 朱印「变 N」；介绍框注明由猴哥所变 / 原形 / 复制 / 剩余回合；技能栏显示复制体技能 + 最后一行不可释放「变身中 · 剩 N 回合」。**统一计时**：隐身法 / 隐锋 / 火眼金睛 / 七十二变全部改 `DurationRules` 拥有者相对完整回合计时（`MatchFlow.begin_turn` 不再 tick，`end_turn` 调用 `DurationRules.tick_turn_end`；单位按 `entry_seq` 入场顺序结算）；旧 `stealth_half_turns` / `mark_half_turns` / `mark_tick_rules.gd` 已删除，数据改 `duration_turns`。联机复用 `use_enhancement {caster, enhancement, target}`；快照 format 17 公开 `units[].transform`、`transform_seq/transform_events`、`entry_seq`，`stealth` / `mark_turns` 为完整回合；`main_qishier_check` / `lan_qishier_pair` 覆盖。规则见 `decisions/0030`。
- **定海神针普攻砸击表现（2026-12-16）**：宝器数据 `visual.attack_fx = "dinghai_strike"`（`TreasureRules.attack_fx_id` 解析，七十二变挂起时为空）；持有定海神针的普攻（覆盖近战前冲与射程 +1 后被判定为 `ranged` 的距离 2 普攻）播放 0.60s 砸棒动画（命中帧 0.32s）：棋子微微腾空，金箍棒一端在手、另一端从天上（远端更粗）沿弧线砸向目标格，落下时由斜指天上转为水平、画面投影变长；金红弧带残影 + 局部金红爆闪 + 压扁椭圆冲击波/水墨金尘，不做全屏闪白/晃屏；只命中原目标、无 AOE。新增 `scripts/board/dinghai_strike_fx.gd`（空中层）、`dinghai_strike_ground_fx.gd`（地面层 `GroundEffects` z 870）、`scripts/art/dinghai_rod_art.gd`、`dinghai_strike_burst_art.gd`；`unit_attack_fx.gd` 分发复用 `_impact` 命中帧；`main_combat_visuals.reset()` 调 `board.clear_attack_fx()` 恢复棋子。联机无新命令/快照字段（format 18 已有公开 `treasure_id`），客机攻击反推附带 `attack_fx`，房主/客机共用队列；`main_dinghai_attack_check` / `test_dinghai_strike_fx` / `test_dinghai_attack_visual` / `dinghai_strike_snapshot` 覆盖；文档见 `docs/06` 5.5.4e、`decisions/0031`。
- **定海神针亡语（2026-12-16）**：`data/treasures/dinghai_shenzhen.json` 新增 `deathrattle: {type:"ground_treasure", max_retained_enhancements:3}`；持有者阵亡（含七十二变挂起期间）时从阵亡猴哥已拥有的强化（排除筋斗云，原身强化）中随机保留至多 3 个（不足全留，房主 `effect_rng`），在阵亡格留下**中立地面宝器**。`BoardState._ground_treasures` 计入 `is_occupied`（`unit_at` 仍空）：不可攻击/摧毁/移动，普通棋子/部署/三合/云落点（非猴哥）不能进入；任一方猴哥通过普通移动或筋斗云来到该格即拾取装备、继承保留强化（同名跳过）、清空武器保留列表。`scripts/board/board_ground_treasures.gd` + `scripts/art/dinghai_token_art.gd` / `dinghai_token_shaft_art.gd` / `dinghai_token_backdrop_art.gd` / `vector_shape_art.gd` 在 `GroundTreasures` 层（z 875，地面特效 870 与棋子 880/900 之间）绘制**一格内**令牌立绘（v0.61 按参考图构图：暖金云海 + 青绿海浪背景；巨大金铜/朱红圆盖略越白框、仍在视图/一格内；柱身连续平滑收窄 金铜 → 过渡金箍 → 朱红 → 金足；纯视觉不画强化金点；2026-12-17 起地面令牌支持外部图片 `assets/art/treasures/dinghai_shenzhen/ground.png`（已放入 1176×1568 无损 PNG，cover 圆角裁切、仍限一格，缺图回退上述矢量立绘））。联机无新命令，快照 **format 19** 新增公开 `ground_treasures[] = {col,row,treasure_id,enhancements}`，`cloud_events[]` 增加 `treasure_picked_up/picked_enhancements`；客机按快照同步地面立绘与拾取后单位状态。测试 `test_treasure_rules`（亡语/七十二变阵亡/移动与筋斗云拾取/去重）、`test_match_snapshot`（ground roundtrip/校验）、`test_ground_treasure_art`（外部图片路径/回退/cover 几何）、`main_dinghai_deathrattle_check`（主场景立绘/死亡掉落/拾取）；规则见 `decisions/0031`。
- **宝器接口 + 定海神针（2026-12-15）**：新增 `data/treasures/dinghai_shenzhen.json`（`unique: true`；宝器槽每枚普通棋子 1 格，英雄不可装备）+ `core/rules/treasure_rules.gd`；`BattleUnit.treasure_id`、`PlayerState.bench[].treasure_id`、`pending_merge.treasure_id`、`CloudRules.apply` 可选 `treasures` 参数。筋斗云成功返回己方两行时按技能 `treasure_grants.chance`（测试期 1.0=100%，任意星级）自动装备；同时**仍照常抽 1 个当前星级随机强化**；2★ 强化池移除 `monkey_enhance_ruyi`（三头六臂/定身术/画地为牢；2026-12-18 画地为牢已实装）。唯一同名宝器全场同一时间最多 1 把（双方棋盘/备战席/待放置三合/地面宝器；变身挂起仍算持有），出售后宝器消失、可再次产生，阵亡则触发 2026-12-16 亡语留在地面（见上条）；三合保留；出售固定 1 金不额外返金、不返池；七十二变期间原宝器挂起、不复制目标宝器；0 金不占行动、不触发宝箱。**宝器效果（定海神针）：攻击范围 +1（只加 rng 不改形状，猴哥 forward_arc rng1→2 = 正前方 2 行 × 3 列）、普通攻击无视嘲讽已接入；真实伤害数值管线已接入（2026-12-17，见 `decisions/0033`）：仅持有者普攻为真实伤害（风怒两次都算、七十二变挂起无真伤、任意拾取者同享；技能/反伤/英雄普攻不适用；不绕圣盾、跳过 `damage_cut` 与通用百分比 `damage_reduction`（预留，全 0）、仍受易伤；反伤/吸血顺序不变；火眼金睛 +2 持宝器全额、无宝器维持 `max(1, ATK+2-N)`；普通→英雄仍按 rarity、英雄不可装备）；持有真伤时普攻伤害数字白色高亮（优先于火眼金睛金字）+ 定海神针砸击；描述文案「普通攻击无视嘲讽，无视一切减伤，攻击范围+1」不改（现名副其实）。攻击者被目标反伤同批次打死时白字/砸击表现透传修复（`unit_attacked` 本地 payload，不再事后回查 state；客机按公开 `treasure_id`/`units_before` 反推含攻击者移除兜底）。联机无新命令/快照字段（format 19 不变）；测试 `test_true_damage_rules` / `main_dinghai_true_damage_check` / 扩展 `lan_attack_pair`**。**客机风怒第二击表现（2026-12-17 修复）**：客机攻击反推按公开 `units[].attacks_made` 前后变化识别第一/第二击（不再只靠 `acted` 变化；被移除攻击者兜底不再按 `acted_before` 过滤），无新命令/快照字段（format 19 不变）；`test_dinghai_attack_visual` 加 3 用例、`lan_attack_pair` 加风怒两击覆盖；评审另两条边缘项（同批双亡漏播、持宝器打英雄白字）本次不修。右键已装备宝器的本方普通棋子：获得时在猴哥棋子旁与「习得 · XXX」同批、同格式飘字 `获得 · 定海神针`（同字体/字号/金色/描边，多条竖直堆叠）；右侧技能栏照旧，左侧弹出宝器栏（宣纸底金框+朱印「宝」+`treasure_art` 金箍乌铁棍小图+名称/描述/状态）；左侧放不下时叠到技能栏上面/下面；无宝器不弹、英雄不弹、只有宝器没技能只弹宝器栏；`scripts/ui/treasure_menu*.gd` + `scripts/main_treasure_entries.gd`，与技能栏共用开关/ESC/外部点击规则。联机无新命令，快照 **format 18** 公开 `units[].treasure_id`、`bench[].treasure_id`、`pending_merge.treasure_id`、`cloud_events[].treasure_id/treasure_equipped`，`use_cloud` 房主权威；`main_treasure_check` / `test_treasure_rules` / `test_treasure_menu` / `test_match_snapshot` 覆盖；规则见 `decisions/0031`。
- **目涅 + 通用关键词「减伤」（2026-12-17）**：新增普通棋子「目涅」`mu_nie`（`data/pieces/ink_court/mu_nie.json`）；`faction ink_court` / `class tank` / `tags ["melee"]`（**暂定占位可改**）、`rarity 2`、测试口径 `cost 3`、1★ `hp 9 / atk 3 / mov 3 / rng 1`（2★ 6/18、3★ 12/36，沿用 ×2/×4）、`attack_pattern "any"`（8 方向）、`move_pattern "orthogonal"`、`traits ["damage_cut"]`、`abilities ["basic_attack"]`、`visual.motif "ink_eye"`（目涅专属「墨庭守御之眼」：宣纸眼白 + 墨青虹膜 + 金线眼睑/上挑眼尾 + 朱砂瞳印 + 墨波，`scripts/art/piece_emblems.gd::_draw_ink_eye`）；外部 4 图缺省回退矢量（启动缺图提醒会列 `mu_nie`）；加入 `data/shop_pools/standard_pool.json`（rarity 2 每枚 18 份）。**通用关键词「减伤」`damage_cut`**（`data/keywords/damage_cut.json` + `KeywordRules` + `CombatResolution.resolve_basic_attack`）：**只减普通攻击伤害**，`max(1, raw - N)` **最低到 1**；只能由普通棋子自身生效（被敌方普攻含英雄普攻都减；**英雄不获得减伤**；普通棋子打英雄**不减**）；**圣盾优先**（先全额挡掉并破盾，不触发减伤）；反伤不被减、吸血按减伤后实际掉血；技能/反伤/百分比伤害暂不减；火眼金睛 +2：无宝器计入原始伤害后再减 `max(1, raw+2-N)`；持宝器全额真伤不减（2026-12-17 确认）。目涅 1/2/3★ = **2 / 4 / 6**，由新字段 **`keyword_values_by_star`**（`{"1":{...},"2":{...},"3":{...}}`）按星级覆盖 `keyword_values`；`ConfigDB` 校验，`BattleUnit.setup_from_data` / `MergeRules` 升星 / `DeploymentRules` 生成恢复时按星级重算；`KeywordRules.innate_keywords(data, star)` 支持星级（旧调用回退 1★），UI 各调用点已传星级。**不纳入内卷随机池**（`involution.json` 不加 `damage_cut`，硕根 2★ 五词条等概率不变）。显示：介绍框词条区显示「减伤 2/4/6」（运行时 stacks 优先 → `keyword_values_by_star` → `keyword_values`）；令牌印章固定顺序更新为 **圣盾 → 嘲讽 → 风怒 → 吸血 → 反伤 → 减伤 → 先攻**，单字「减」，`VALUE_KEYWORDS = ["thorns", "damage_cut"]`（数值 >1 缀数字「减2/减4/减6」）；`tests/visual/keyword_stamp_preview.tscn` 增补减伤勾选/数值，新增 `tests/visual/mu_nie_preview.gd`。**联机无新命令/快照字段**（仍 format 19）：`units[].keyword_stacks`、`bench[].keywords`、`pending_merge.keywords` 已公开携带 `damage_cut` 2/4/6，快照校验接受任意关键词键；客机本地按公开 `def_id` / `keyword_stacks` 绘制，不本地计算减伤。**真伤联动（2026-12-17 已接入，见 `decisions/0033`）**：定海神针持有者普攻为真实伤害，跳过 `damage_cut`（`damage_cut=0`）；`damage_cut` 仍不纳入内卷池；目涅占位字段/数值平衡、`damage_cut` 未来是否纳入内卷池/扩展到其它来源/冻结交互待确认（见 `docs/待确认机制.md` S8）。测试：新增 `test_damage_cut_rules`（15 项）、`test_piece_emblems`；更新 `test_config_db`（8 枚棋子/池/内卷池）、`test_keyword_stamps`、`test_piece_info_builder`、`test_piece_info_layout`、`main_chest_check`（rarity 2 候选 玉灵+目涅）、`main_keyword_stamp_check`、`main_piece_info_check`；全量单测 576 绿、冒烟 OK、集成 34 绿。详见 `docs/decisions/0032-目涅与减伤关键词.md`。
- **单机沙盒 / 棋子仓库已接入 `main.tscn`（2026-12-11）**：大厅「沙 盒 推 演」卡片 → `NetSession.local_match_mode = "sandbox"` → `MatchState.match_mode = "sandbox"`；「仓」页签或 `G` 开合覆盖商店列的仓库浮层，列出全部非英雄棋子并按稀有度分组，可选 1–3 星与生成阵营（棋手/对手），拖到任意一方任意空格（绕过金币/部署区/棋盘上限）；「立即行动」默认关；「清空」清双方普通棋子与备战席（保留英雄）；生成不触发三合/宝箱。规则 `core/rules/sandbox_rules.gd`，视图 `scripts/sandbox/`；联机命令一律拒绝。
- **画地为牢（猴哥 2★ 强化）已接入（2026-12-18）**（`core/rules/protection_shield_rules.gd` + `data/abilities/monkey_enhance_huadi.json` + `scripts/board/protection_shield_view.gd` / `protection_shield_visuals.gd` + `scripts/art/protection_shield_art.gd`）：5 金 + 本回合行动，全图选存活友方棋子（含英雄、不含自己），目标所在格挂单格绑格护罩——不可被任何普攻/技能选中（敌我；真视/无视嘲讽不穿透；罩内嘲讽失效）并免疫一切伤害（最终扣血 0；圣盾/减伤不触发不消耗），罩内可正常行动；普通 5 / 英雄 2 个完整回合（统一 `DurationRules` 拥有者相对）；己方每回合 1 次且同时 1 罩；走出罩格 / 三合 / 死亡 / 出售 / 移除 / 到期结束，施法者死亡/出售/三合/变身不结束罩。表现：古金双线圆角罩 + 罩沿刻度珠（普通 5 / 英雄 2，无数字/无角印/无全局条）+ 与圣盾区分；介绍框 `shield_line`、己方技能栏禁用 `罩剩N` + 描述状态；友方目标聚焦暖金/月白框 +「请选择一个友方目标」；拦截罩亮 +「无 法 被 选 中」（3 秒冷却）；免疫淡金涟漪（不飘 -0/不红闪/不飘字）；无移出前提示/确认框；纯程序绘制无新外部美术。联机复用 `use_enhancement {caster, enhancement:"monkey_enhance_huadi", target}`（房主 `ProtectionShieldRules` 校验/执行），快照 **format 20** 公开 `protection_shields[] / shield_seq / shield_events[]` 与 `players[].protection_shield_casts_this_turn`，无新隐藏信息；客机 `OnlineTurnFlow.shield_visual_requested` + 镜像公开护罩表现；`test_huadi_rules` 24 / `test_protection_shield_visual` 7 / `test_shield_targeting_feedback` 3 / `main_huadi_check` / `lan_huadi_pair` 覆盖；**独立复核最终结果（tester，2026-12-18）**：全量单测 639 绿（`--filter=huadi` 24 绿、`qishier` 10、`treasure` 27、`info` 20、`net` 43 均绿）、集成 36 绿、冒烟 OK、LAN 14 脚本 OK、reviewer 审查通过；尚未 commit。文档见 `decisions/0034`。
- **三头六臂（猴哥 2★ 强化）已接入（2026-12-18）**（`data/abilities/monkey_enhance_santou.json` + `core/rules/action_rules.gd` 额度化 + `core/rules/enhancement_rules.gd` + `scripts/main_skill_entries.gd` / `main_skill_menu.gd` / `scripts/ui/hero_skill_row.gd` / `hero_skill_menu.gd` / `piece_info_builder.gd` + `scripts/match/move_controller.gd`）：去 `placeholder`，`gold_cost: 0`、`action_cost: "none"`、`effects: [{type: "action_quota", quotas: ["move","attack","action_skill"]}]`、无 `target` 纯被动；`ConfigDB._validate_action_quota_effects`；`BattleUnit.action_quotas / action_skill_used_this_turn / mark_action_skill_used / enable_action_categories / has_action_category`（`snapshot_form/apply_form_snapshot` 带 `action_quotas`）；`ActionRules` 额度化（`uses_separate_quotas / has_action_quota / can_move / can_attack / can_use_action_skill / can_act / attacks_left / max_attacks / can_attack_extra / available_actions`，默认无额度行为不变）+ `ActionWindow` / `AttackRules` / `KeywordRules` / `AbilityRules` / `StealthRules` / `QishierRules` / `ProtectionShieldRules` / `MovementRules` 接入；`MatchDirectorCombat.move_unit` / `MoveController` 走 `ActionRules.can_move`，超额度返回 `ERR_CANNOT_ACT`；表现：技能栏纯被动行（不可点击、无价签、右侧「被动」、悬停描述、绝不显示「未接入」）+ 独立额度耗行动技能用掉后禁用「技能已用」/禁用行 toast「本 回 合 已 用 过 主 动 技 能」+ 介绍框 `passive_line`（顺序 七十二变 → 护罩 → 被动 → 属性笺）+ 绿框/移动/攻击/技能按剩余类别与免费技能判断、七十二变后刷新；联机 **format 21**：`units[]` 新增公开 `action_quotas`（只含 true 固定键 `move/attack/action_skill`、非拥有者 `{}`、固定顺序、始终反映当前形态）与 `action_skill_used`（bool、独立于形态不因变身重置），可选字段校验/缺省兼容/`apply` 先清后恢复，无新顶层字段/命令/隐藏信息，客机镜像不 `apply_traits`、可用 `ActionRules`；`test_santou_rules` 21 / `test_santou_ui` 7 / `main_santou_check` / `lan_santou_pair` + 快照 format 21 三新用例覆盖；**已实现并复核通过（tester 2026-12-18、reviewer 2026-12-18 通过，无阻断）**：全量单测 **670 passed / 0 failed**（`--filter=santou` 28、`santou_ui` 7、`huadi` 24、`info` 20、`skill` 12、`net` 46、`cloud` 8、`qishier` 10、`treasure` 27、`attack` 30、`ability` 13、`config` 13 全绿）、场景冒烟 OK、集成 **37 passed / 0 failed**（含 `main_santou_check`）、LAN `run_lan_santou_pair.ps1` OK + **14 个 LAN 回归全部一次通过**（huadi/attack/ability/move/turn/stealth/qishier/cloud/huoyan/merge/chest/shop/sell/rematch；merge 本次首跑即过未复现历史 flaky）；已知无关失败 `run_lan_purchase_pair.ps1` / `run_lan_shop_pool_pair.ps1` 为既有随机开局断言问题（非本次）；`zh_CN.csv` 中文可取（`.translation` 缓存已刷新）；两条边界（2026-12-18 用户确认，见 `decisions/0035` §3.1）：先普攻再七十二变复制带风怒目标 → 攻击上限按当前形态（2 次）算、已打 1 次保留、还能再普攻 1 次（合计 2 次）；先用其他动作后筋斗云同回合抽到三头六臂立即生效（已用类别算已用、未用类别本回合仍可用）；测试结果数字不变（本轮未新增测试）；尚未 commit。文档见 `decisions/0035`。当前最新快照 **format 23**（公开 `units[].enhancement_origins / haomao_state` 与顶层 `haomao_seq / haomao_events[]`，无新隐藏信息，见 `decisions/0037`）；format 22（公开 `units[].immobilized_turns` / `immobilize_seq` / `immobilize_events[]` / `players[].last_immobilized_unit_id` / `last_immobilized_turn_index`，见 `decisions/0036`）与 format 17/19/20/21 为当时阶段记录。
- 还没有：棋盘→备战席/换位（未来个别能力，非通用操作）、通用状态（定海神针亡语已接）、其它主动技能效果、猴哥 3★ 法天象地 / 金刚不坏之躯的具体效果（救命毫毛已实装，见 `decisions/0037`）、存档、正式 PNG 美术（画地为牢护罩 / 三头六臂纯 UI / 救命毫毛救回动画纯程序绘制均无新外部美术）、池余量 UI。
- 待确认：棋盘→备战席/换位（`S1c`，方向：仅个别棋子能力）、2 合 1/4-5 星、先攻的动态获得、沙盒三合（见 `docs/待确认机制.md` S1c / S3 / S6）、目涅占位字段与数值平衡/`damage_cut` 未来是否纳入内卷池或扩展到其它来源/冻结交互（S8）。

## 4. 先读哪些

| 任务 | 必读 |
|---|---|
| 任何任务 | `docs/00-愿景简报.md`、`docs/04-代码规范与工程约定.md` |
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
11. **默认不反击**：攻击敌方棋子/英雄不自动反伤；反击是未来可选机制。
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

> 当前 6 枚棋子的 `visual.motif` 为 `blade` / `orb` / `brush` / `jade_sword` / `dragon` / `monkey`；新棋子优先复用已有徽记，只有新增图案时才改 `scripts/art/piece_emblems.gd`。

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
