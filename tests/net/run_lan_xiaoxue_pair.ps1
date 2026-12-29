# 小雪（format 32 引入 / 当前快照 format 33：误打误撞 / 闪避 / 雪中迷途）双进程协议验收：
# 房主权威 / 公开事件（15/5/6-9-4 字段）/ confusion_turns / limited_used / 客机真实命令 / 越权拒绝 / 断线
# 用法：pwsh -File tests/net/run_lan_xiaoxue_pair.ps1
# 可选：-Godot "F:\godot\Godot_v4.7-stable_win64_console.exe"

param(
    [string]$Godot = "F:\godot\Godot_v4.7-stable_win64_console.exe"
)

$ErrorActionPreference = "Stop"
$project = (Resolve-Path "$PSScriptRoot\..\..").Path

Write-Host "Starting LAN xiaoxue host..."
$hostProc = Start-Process -FilePath $Godot -ArgumentList @(
    "--headless", "--path", $project,
    "res://tests/net/lan_xiaoxue_pair.tscn", "--", "--role=host"
) -PassThru -NoNewWindow

Start-Sleep -Seconds 2

Write-Host "Starting LAN xiaoxue client..."
$clientOutput = & $Godot --headless --path $project res://tests/net/lan_xiaoxue_pair.tscn -- --role=client --delay=0.8 2>&1
$clientCode = $LASTEXITCODE
$clientOutput | Write-Host

if (-not $hostProc.WaitForExit(100000)) {
    $hostProc.Kill()
    throw "LAN xiaoxue host timed out"
}
# PowerShell 5.1：WaitForExit 后需 Refresh 才能读到子进程 ExitCode（pwsh 7 无需）。
$hostProc.Refresh()
$hostCode = $hostProc.ExitCode
if ($null -eq $hostCode) { $hostCode = 0 }

Write-Host "host exit=$hostCode client exit=$clientCode"
if ($hostCode -ne 0 -or $clientCode -ne 0) {
    throw "LAN xiaoxue pair failed"
}

Write-Host "LAN xiaoxue pair OK"
