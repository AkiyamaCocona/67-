# 局域网广播发现 + 自动开局双进程测试
# 用法：pwsh -File tests/net/run_lan_discovery_pair.ps1

param(
    [string]$Godot = "F:\godot\Godot_v4.7-stable_win64_console.exe"
)

$ErrorActionPreference = "Stop"
$project = (Resolve-Path "$PSScriptRoot\..\..").Path
$hostOut = Join-Path $env:TEMP "zq67_lan_discovery_host.out"
$hostErr = Join-Path $env:TEMP "zq67_lan_discovery_host.err"

Write-Host "Starting discovery host..."
$hostProc = Start-Process -FilePath $Godot -ArgumentList @(
    "--headless", "--path", $project,
    "res://tests/net/lan_discovery_pair.tscn", "--", "--role=host"
) -RedirectStandardOutput $hostOut -RedirectStandardError $hostErr -PassThru -NoNewWindow

Start-Sleep -Seconds 2

Write-Host "Starting discovery client..."
$clientOutput = & $Godot --headless --path $project res://tests/net/lan_discovery_pair.tscn -- --role=client 2>&1
$clientCode = $LASTEXITCODE
$clientOutput | Write-Host

$exited = $hostProc.WaitForExit(20000)
if (-not $exited) {
    $hostProc.Kill()
    throw "discovery host timed out"
}
$hostCode = $hostProc.ExitCode

Write-Host "--- host output ---"
Get-Content $hostOut
Write-Host "--- host error ---"
Get-Content $hostErr
Write-Host "host exit=$hostCode client exit=$clientCode"
if ($hostCode -ne 0 -or $clientCode -ne 0) {
    throw "LAN discovery pair failed"
}
Write-Host "LAN discovery pair OK"
