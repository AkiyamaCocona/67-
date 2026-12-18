# 救命毫毛同步双进程协议验收
# 用法：pwsh -File tests/net/run_lan_haomao_pair.ps1
# 可选：-Godot "F:\godot\Godot_v4.7-stable_win64_console.exe"

param(
    [string]$Godot = "F:\godot\Godot_v4.7-stable_win64_console.exe"
)

$ErrorActionPreference = "Stop"
$project = (Resolve-Path "$PSScriptRoot\..\..").Path

Write-Host "Starting LAN haomao host..."
$hostProc = Start-Process -FilePath $Godot -ArgumentList @(
    "--headless", "--path", $project,
    "res://tests/net/lan_haomao_pair.tscn", "--", "--role=host"
) -PassThru -NoNewWindow

Start-Sleep -Seconds 2

Write-Host "Starting LAN haomao client..."
$clientOutput = & $Godot --headless --path $project res://tests/net/lan_haomao_pair.tscn -- --role=client --delay=0.8 2>&1
$clientCode = $LASTEXITCODE
$clientOutput | Write-Host

if (-not $hostProc.WaitForExit(70000)) {
    $hostProc.Kill()
    throw "LAN haomao host timed out"
}
$hostCode = $hostProc.ExitCode

Write-Host "host exit=$hostCode client exit=$clientCode"
if ($hostCode -ne 0 -or $clientCode -ne 0) {
    throw "LAN haomao pair failed"
}

Write-Host "LAN haomao pair OK"
