# 3★ 保安安检墙 1×5 / 每格 60（满 300，format 仍 31）双进程协议验收：
# 房主权威 / walls 5 格 + wall_events 切片 / attack_wall 两击（160→140→0 摧毁）/ 越权与非法伪造拒绝 / 断线
# 用法：pwsh -File tests/net/run_lan_anjian_star3_pair.ps1
# 可选：-Godot "F:\godot\Godot_v4.7-stable_win64_console.exe"

param(
    [string]$Godot = "F:\godot\Godot_v4.7-stable_win64_console.exe"
)

$ErrorActionPreference = "Stop"
$project = (Resolve-Path "$PSScriptRoot\..\..").Path

Write-Host "Starting LAN anjian star3 host..."
$hostProc = Start-Process -FilePath $Godot -ArgumentList @(
    "--headless", "--path", $project,
    "res://tests/net/lan_anjian_star3_pair.tscn", "--", "--role=host"
) -PassThru -NoNewWindow

Start-Sleep -Seconds 2

Write-Host "Starting LAN anjian star3 client..."
$clientOutput = & $Godot --headless --path $project res://tests/net/lan_anjian_star3_pair.tscn -- --role=client --delay=0.8 2>&1
$clientCode = $LASTEXITCODE
$clientOutput | Write-Host

if (-not $hostProc.WaitForExit(100000)) {
    $hostProc.Kill()
    throw "LAN anjian star3 host timed out"
}
# PowerShell 5.1：WaitForExit 后需 Refresh 才能读到子进程 ExitCode（pwsh 7 无需）。
$hostProc.Refresh()
$hostCode = $hostProc.ExitCode
if ($null -eq $hostCode) { $hostCode = 0 }

Write-Host "host exit=$hostCode client exit=$clientCode"
if ($hostCode -ne 0 -or $clientCode -ne 0) {
    throw "LAN anjian star3 pair failed"
}

Write-Host "LAN anjian star3 pair OK"
