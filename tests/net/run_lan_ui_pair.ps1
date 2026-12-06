# 大厅 UI + 局域网自动开局双进程测试
# 用法：pwsh -File tests/net/run_lan_ui_pair.ps1

param(
    [string]$Godot = "F:\godot\Godot_v4.7-stable_win64_console.exe"
)

$ErrorActionPreference = "Stop"
$project = (Resolve-Path "$PSScriptRoot\..\..").Path
$hostOut = Join-Path $env:TEMP "zq67_lan_ui_host.out"
$hostErr = Join-Path $env:TEMP "zq67_lan_ui_host.err"

Write-Host "Starting LAN UI host..."
$hostProc = Start-Process -FilePath $Godot -ArgumentList @(
    "--headless", "--path", $project,
    "res://tests/net/lan_ui_pair.tscn", "--", "--role=host"
) -RedirectStandardOutput $hostOut -RedirectStandardError $hostErr -PassThru -NoNewWindow

Start-Sleep -Seconds 2

Write-Host "Starting LAN UI client..."
$clientOutput = & $Godot --headless --path $project res://tests/net/lan_ui_pair.tscn -- --role=client --delay=0.8 2>&1
$clientCode = $LASTEXITCODE
$clientOutput | Write-Host

$exited = $hostProc.WaitForExit(20000)
if (-not $exited) {
    $hostProc.Kill()
    throw "LAN UI host timed out"
}
$hostCode = $hostProc.ExitCode

Write-Host "--- host output ---"
Get-Content $hostOut
Write-Host "--- host error ---"
Get-Content $hostErr
Write-Host "host exit=$hostCode client exit=$clientCode"
if ($hostCode -ne 0 -or $clientCode -ne 0) {
    throw "LAN UI pair failed"
}
Write-Host "LAN UI pair OK"
