# 保安反击（format 30：房主权威 / 公开事件 12 字段 / 风怒两击 / 客机真实命令 / 新切片回放 / 越权拒绝 / 断线）同步双进程协议验收
# 用法：pwsh -File tests/net/run_lan_counterattack_pair.ps1
# 可选：-Godot "F:\godot\Godot_v4.7-stable_win64_console.exe"

param(
    [string]$Godot = "F:\godot\Godot_v4.7-stable_win64_console.exe"
)

$ErrorActionPreference = "Stop"
$project = (Resolve-Path "$PSScriptRoot\..\..").Path

Write-Host "Starting LAN counterattack host..."
$hostProc = Start-Process -FilePath $Godot -ArgumentList @(
    "--headless", "--path", $project,
    "res://tests/net/lan_counterattack_pair.tscn", "--", "--role=host"
) -PassThru -NoNewWindow

Start-Sleep -Seconds 2

Write-Host "Starting LAN counterattack client..."
$clientOutput = & $Godot --headless --path $project res://tests/net/lan_counterattack_pair.tscn -- --role=client --delay=0.8 2>&1
$clientCode = $LASTEXITCODE
$clientOutput | Write-Host

if (-not $hostProc.WaitForExit(80000)) {
    $hostProc.Kill()
    throw "LAN counterattack host timed out"
}
# PowerShell 5.1：WaitForExit 后需 Refresh 才能读到子进程 ExitCode（pwsh 7 无需）。
$hostProc.Refresh()
$hostCode = $hostProc.ExitCode
if ($null -eq $hostCode) { $hostCode = 0 }

Write-Host "host exit=$hostCode client exit=$clientCode"
if ($hostCode -ne 0 -or $clientCode -ne 0) {
    throw "LAN counterattack pair failed"
}

Write-Host "LAN counterattack pair OK"
