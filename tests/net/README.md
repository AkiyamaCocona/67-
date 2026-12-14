# 联机测试（N0 spike + v0.6 启动大厅）

验证 Godot 4.7 的 ENet / GodotSteam 高层多人能力。**不是正式对战代码**，只用于 N0 排雷。

## 1. 局域网 ENet

开两个终端，或用 PowerShell：

```powershell
$godot = 'F:\godot\Godot_v4.7-stable_win64_console.exe'
$hostProc = Start-Process -FilePath $godot -ArgumentList `
  '--headless','--path','.', 'res://tests/net/lan_spike.tscn','--','--role=host' `
  -PassThru -NoNewWindow
Start-Sleep -Seconds 2
& $godot --headless --path . res://tests/net/lan_spike.tscn -- --role=client
$hostProc.WaitForExit()
```

期望 host/client 都打印 `SPIKE_OK`，退出码 0。

已验证：2026-12-06，Godot 4.7 stable，`127.0.0.1:27015`，host/client exit 0/0。

## 1.1 启动大厅 LAN（v0.6）

真实大厅 UI / 自动开局 / 广播发现：

```powershell
pwsh -File tests/net/run_lan_lobby_pair.ps1
pwsh -File tests/net/run_lan_ui_pair.ps1
pwsh -File tests/net/run_lan_discovery_pair.ps1
pwsh -File tests/net/run_lan_turn_pair.ps1
pwsh -File tests/net/run_lan_move_pair.ps1
pwsh -File tests/net/run_lan_shop_pair.ps1
pwsh -File tests/net/run_lan_shop_pool_pair.ps1
pwsh -File tests/net/run_lan_purchase_pair.ps1
pwsh -File tests/net/run_lan_merge_pair.ps1
pwsh -File tests/net/run_lan_sell_pair.ps1
pwsh -File tests/net/run_lan_attack_pair.ps1
pwsh -File tests/net/run_lan_ability_pair.ps1
pwsh -File tests/net/run_lan_cloud_pair.ps1
pwsh -File tests/net/run_lan_stealth_pair.ps1
pwsh -File tests/net/run_lan_huoyan_pair.ps1
```

- `lan_lobby_pair`：直接调 `NetSession`，验证握手、阵营、满 2 人 `START`。
- `lan_ui_pair`：加载真实 `Lobby`，打开 LAN 面板，房主建房、客机手动 IP 加入，验证自动切到 `main.tscn` 同一棋盘，并校验房主不翻转、客机 180° 翻转。
- `lan_discovery_pair`：房主广播，客机从 `27016` 发现列表加入。
- `lan_turn_pair`：验证结束回合命令与快照同步。
- `lan_move_pair`：验证双方英雄移动命令、房主权威执行、完整单位快照同步。
- `lan_shop_pair`：验证商店升级命令与星级/折扣快照。
- `lan_shop_pool_pair`：验证刷新/锁定、商店格私有与共享池份数。
- `lan_purchase_pair`：验证购买到棋盘/备战席、客机 `buy_piece` 命令与快照 format 8。
- `lan_merge_pair`：验证客机买第三枚 → 房主合成 2★ + `pending_merge` → 客机发 `place_merged_piece` → 双方断言落点/星级/属性。
- `lan_sell_pair`：验证房主/客机棋盘与备战席出售、金币 +1、返池、英雄拒绝，以及 `sell_unit` / `sell_bench` 命令与快照同步。
- `lan_attack_pair`：验证全棋子攻击命令 `attack_unit`、房主执行、英雄/普通棋子 HP 与 `acted` 快照同步，以及客机从快照反推四次攻击动画。
- `lan_ability_pair`：验证英雄技能命令 `use_ability`、房主执行墨锋（2 金、目标最大生命 50% 向上取整、英雄 `acted`）、客机按 `ability_seq/ability_events` 播放一次技能表现且不误判成普攻，以及客机伪造越权技能命令被拒绝。
- `lan_cloud_pair`：验证猴哥筋斗云命令 `use_cloud`、房主执行移动 + 随机强化（0 金、不消耗 `acted`）、客机按 `cloud_seq/cloud_events` 播放一次腾云表现并同步 `enhancements/cloud_used`，以及客机伪造越权筋斗云命令被拒绝。
- `lan_stealth_pair`：验证隐身法 `use_enhancement`、1 金 + 行动、隐身 6 半回合、客机同步 `units[].stealth`，以及客机伪造越权命令被拒绝。
- `lan_huoyan_pair`：验证火眼金睛 `use_enhancement {target}`、1 金、不占行动、标记隐身敌人显形、下一次普攻 +2 并消耗标记；客机同步 `mark_target/mark_turns/huoyan_seq`，以及伪造越权命令被拒绝。

期望各组都 host/client exit 0。

手动双开测试：

1. 标准 Godot 运行项目，进入「局域网联机」→「创建房间」。
2. 再启动一个实例，进入「局域网联机」，从列表加入或用 `127.0.0.1:27015` 手动加入。
3. 满 2 人立即进入 `main.tscn`（客机视角翻转）；双方可在各自回合移动棋子、长按任意可行动棋子攻击（近战/远程），客机移动/攻击经房主校验后同步；关闭一方，另一方应提示并回大厅。
4. 大厅快速测试：`F1` 建房，另一实例 `F2` 加入本机；模式卡下方也有按钮。

## 2. Steam

必须用 **GodotSteam 编辑器/模板**，不能用标准 Godot：

```powershell
$godotsteam = 'F:\Desktop\win64-g472-s165-gs4221-editor\godotsteam.472.editor.win64.console.exe'
```

先确认 Steam 客户端在运行，项目根目录有 `steam_appid.txt`（开发用 `480`）。

诊断：

```powershell
& $godotsteam --headless --path . -s tests/net/check_steam_classes.gd
& $godotsteam --headless --path . -s tests/net/check_steam_init.gd
```

Host（自动退出）：

```powershell
& $godotsteam --headless --path . res://tests/net/steam_spike.tscn -- --role=host --auto-exit=6
```

期望打印 `STEAM_HOST_READY` / `STEAM_HOST_OK`，退出码 0。

Client（需要第二个 Steam 账号；先让 host 保持运行）：

```powershell
& $godotsteam --headless --path . res://tests/net/steam_spike.tscn -- --role=client --lobby=<host 打印的 lobby id>
```

期望 client `STEAM_CLIENT_READY` → `STEAM_CONNECTED_TO_SERVER` → `STEAM_SPIKE_OK`。

已验证：

- 2026-12-06：GodotSteam 4.22.1 / Godot 4.7.2，`steamInitEx` status 0，SteamID/PersonaName 正常；
- 好友大厅创建成功，`SteamMultiplayerPeer.create_host(0)` 成功；
- 单账号 host 通过；**client 需要第二个 Steam 账号，尚未实测**。
- v0.6 大厅已接 Steam 好友房 / 邀请 / 大厅列表 / 双方准备 / 房主开始；完整双账号流程仍需按上面步骤手工验证。

## 3. 注意

- 标准 Godot 运行 Steam 模式会报 `Steam singleton not found`，这是预期；单机/LAN 仍用标准 Godot。
- 不要提交 `steam_appid.txt` 到正式包；开发用 480，发布换真实 AppID。
- 正式导出用 GodotSteam 的 4.7.2 模板，不用普通 Godot 模板。
