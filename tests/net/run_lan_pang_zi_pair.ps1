# 胖子（format 35 引入、当前快照 format 36：turn_start_seq/turn_start_events 回合开始被动 self_damage_gold 13 字段 +
# players[].temp_turn_gold）双进程协议验收：
# 房主权威 / 回合开始自伤 + 临时金币 / 自伤致死仍发金币并移除单位 / end_turn 清临时金币 /
# 客机镜像 turn_start 事件与 temp_turn_gold / 伪造命令拒绝 + resync 3 次 / 断线 v1
# 用法：pwsh -File tests/net/run_lan_pang_zi_pair.ps1
# 可选：-Godot "F:\godot\Godot_v4.7-stable_win64_console.exe"

param(
    [string]$Godot = "F:\godot\Godot_v4.7-stable_win64_console.exe"
)

$ErrorActionPreference = "Stop"
$project = (Resolve-Path "$PSScriptRoot\..\..").Path

Write-Host "Starting LAN pang_zi host..."
$hostProc = Start-Process -FilePath $Godot -ArgumentList @(
    "--headless", "--path", $project,
    "res://tests/net/lan_pang_zi_pair.tscn", "--", "--role=host"
) -PassThru -NoNewWindow

Start-Sleep -Seconds 2

Write-Host "Starting LAN pang_zi client..."
$clientOutput = & $Godot --headless --path $project res://tests/net/lan_pang_zi_pair.tscn -- --role=client --delay=0.8 2>&1
$clientCode = $LASTEXITCODE
$clientOutput | Write-Host

if (-not $hostProc.WaitForExit(100000)) {
    $hostProc.Kill()
    throw "LAN pang_zi host timed out"
}
# PowerShell 5.1：WaitForExit 后需 Refresh 才能读到子进程 ExitCode（pwsh 7 无需）。
$hostProc.Refresh()
$hostCode = $hostProc.ExitCode
if ($null -eq $hostCode) { $hostCode = 0 }

Write-Host "host exit=$hostCode client exit=$clientCode"
if ($hostCode -ne 0 -or $clientCode -ne 0) {
    throw "LAN pang_zi pair failed"
}

# 客机输出检查：真实链路各阶段 + 正常收尾。
$clientText = ($clientOutput | Out-String)
if ($clientText -notmatch "LAN_PANGZI_CLIENT_SAW_SETUP format=36 turn_start_seq=0 temp=0") {
    throw "LAN pang_zi client did not observe format 36 setup snapshot"
}
if ($clientText -notmatch "LAN_PANGZI_CLIENT_SAW_TURN_START seq=1 side=enemy temp=1 gold=101") {
    throw "LAN pang_zi client did not observe enemy turn-start self damage + temp gold"
}
if ($clientText -notmatch "LAN_PANGZI_CLIENT_SAW_REJECTION resync=3 turn_start_seq=1 gold=101") {
    throw "LAN pang_zi client did not observe forged command rejection resync=3"
}
if ($clientText -notmatch "LAN_PANGZI_CLIENT_SAW_TURN_START_PLAYER seq=3 temp=2 gold=102 died=1") {
    throw "LAN pang_zi client did not observe player turn-start death-still-grants-gold"
}
if ($clientText -notmatch "LAN_PANGZI_CLIENT_SAW_TEMP_CLEARED player_temp=0 player_gold=100 enemy_temp=1") {
    throw "LAN pang_zi client did not observe temp gold clearing after end_turn"
}
if ($clientText -notmatch "LAN_PANGZI_CLIENT_FINAL round=2 seq=4") {
    throw "LAN pang_zi client did not observe final round 2 mirrored state"
}
if ($clientText -notmatch "LAN_PANGZI_OK role=client") {
    throw "LAN pang_zi client missing LAN_PANGZI_OK"
}

Write-Host "LAN pang_zi pair OK"
