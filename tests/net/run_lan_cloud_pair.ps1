# 猴哥筋斗云同步双进程测试
# 用法：pwsh -File tests/net/run_lan_cloud_pair.ps1
# 可选：-Godot "F:\godot\Godot_v4.7-stable_win64_console.exe"

param(
    [string]$Godot = "F:\godot\Godot_v4.7-stable_win64_console.exe"
)

$ErrorActionPreference = "Stop"
$project = (Resolve-Path "$PSScriptRoot\..\..").Path

Write-Host "Starting LAN cloud host..."
$hostProc = Start-Process -FilePath $Godot -ArgumentList @(
    "--headless", "--path", $project,
    "res://tests/net/lan_cloud_pair.tscn", "--", "--role=host"
) -PassThru -NoNewWindow

Start-Sleep -Seconds 2

Write-Host "Starting LAN cloud client..."
$clientOutput = & $Godot --headless --path $project res://tests/net/lan_cloud_pair.tscn -- --role=client --delay=0.8 2>&1
$clientCode = $LASTEXITCODE
$clientOutput | Write-Host

if (-not $hostProc.WaitForExit(40000)) {
    $hostProc.Kill()
    throw "LAN cloud host timed out"
}
$hostCode = $hostProc.ExitCode

Write-Host "host exit=$hostCode client exit=$clientCode"
if ($hostCode -ne 0 -or $clientCode -ne 0) {
    throw "LAN cloud pair failed"
}

Write-Host "LAN cloud pair OK"
