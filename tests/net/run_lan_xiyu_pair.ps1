# 贝宁 / 犀玉（format 34 引入、当前快照 format 37：summon_seq/summon_events 公开召唤事件 + pending_merge_queue）双进程协议验收：
# 房主权威 / 召唤 1★ 犀玉（side-aware 右格）/ 客机镜像 summon 事件与犀玉单位 /
# 客机真实 use_ability（空 target 自施放）/ 回合结束玉润永久 +max_hp/+hp（英雄与自身排除）/
# 双犀玉叠加 / 客机真实 end_turn / 伪造命令拒绝 + resync / 召唤失败零副作用 / 断线 v1
# 用法：pwsh -File tests/net/run_lan_xiyu_pair.ps1
# 可选：-Godot "F:\godot\Godot_v4.7-stable_win64_console.exe"

param(
    [string]$Godot = "F:\godot\Godot_v4.7-stable_win64_console.exe"
)

$ErrorActionPreference = "Stop"
$project = (Resolve-Path "$PSScriptRoot\..\..").Path

Write-Host "Starting LAN xiyu host..."
$hostProc = Start-Process -FilePath $Godot -ArgumentList @(
    "--headless", "--path", $project,
    "res://tests/net/lan_xiyu_pair.tscn", "--", "--role=host"
) -PassThru -NoNewWindow

Start-Sleep -Seconds 2

Write-Host "Starting LAN xiyu client..."
$clientOutput = & $Godot --headless --path $project res://tests/net/lan_xiyu_pair.tscn -- --role=client --delay=0.8 2>&1
$clientCode = $LASTEXITCODE
$clientOutput | Write-Host

if (-not $hostProc.WaitForExit(100000)) {
    $hostProc.Kill()
    throw "LAN xiyu host timed out"
}
# PowerShell 5.1：WaitForExit 后需 Refresh 才能读到子进程 ExitCode（pwsh 7 无需）。
$hostProc.Refresh()
$hostCode = $hostProc.ExitCode
if ($null -eq $hostCode) { $hostCode = 0 }

Write-Host "host exit=$hostCode client exit=$clientCode"
if ($hostCode -ne 0 -or $clientCode -ne 0) {
    throw "LAN xiyu pair failed"
}

# 客机输出检查：真实链路各阶段 + 正常收尾。
$clientText = ($clientOutput | Out-String)
if ($clientText -notmatch "LAN_XIYU_CLIENT_SAW_SETUP format=37 summon_seq=0 gold=100") {
    throw "LAN xiyu client did not observe format 37 setup snapshot"
}
if ($clientText -notmatch "LAN_XIYU_CLIENT_SAW_SUMMON seq=1 unit=player_xiyu_1 cell=4,6") {
    throw "LAN xiyu client did not observe first summon (seq=1)"
}
if ($clientText -notmatch "LAN_XIYU_CLIENT_SAW_AURA_1 p_ally=71 p_bn=4 hero=30") {
    throw "LAN xiyu client did not observe first yurun aura"
}
if ($clientText -notmatch "LAN_XIYU_CLIENT_SAW_REJECTION resync=2 summon_seq=1 gold=97") {
    throw "LAN xiyu client did not observe forged command rejection resync=2"
}
if ($clientText -notmatch "LAN_XIYU_CLIENT_SAW_ENEMY_SUMMON seq=2 cell=4,1 unit=enemy_xiyu_1") {
    throw "LAN xiyu client did not observe enemy beining summon (side-aware col-1)"
}
if ($clientText -notmatch "LAN_XIYU_CLIENT_SAW_AURA_2 p_ally=73 p_bn=6 xiyu1=8 xiyu2=8") {
    throw "LAN xiyu client did not observe stacked double-xiyu yurun aura"
}
if ($clientText -notmatch "LAN_XIYU_CLIENT_FINAL round=3 e_bn=5 summon_seq=3") {
    throw "LAN xiyu client did not observe final round 3 mirrored state"
}
if ($clientText -notmatch "LAN_XIYU_OK role=client") {
    throw "LAN xiyu client missing LAN_XIYU_OK"
}

Write-Host "LAN xiyu pair OK"
