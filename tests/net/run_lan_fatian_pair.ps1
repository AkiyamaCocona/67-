# 法天象地（3★ 猴哥强化，format 27，持定海神针攻击吃宝器射程 + 敌方按 footprint 格攻击）同步双进程协议验收
# 用法：pwsh -File tests/net/run_lan_fatian_pair.ps1
# 可选：-Godot "F:\godot\Godot_v4.7-stable_win64_console.exe"

param(
    [string]$Godot = "F:\godot\Godot_v4.7-stable_win64_console.exe"
)

$ErrorActionPreference = "Stop"
$project = (Resolve-Path "$PSScriptRoot\..\..").Path

Write-Host "Starting LAN fatian host..."
$hostProc = Start-Process -FilePath $Godot -ArgumentList @(
    "--headless", "--path", $project,
    "res://tests/net/lan_fatian_pair.tscn", "--", "--role=host"
) -PassThru -NoNewWindow

Start-Sleep -Seconds 2

Write-Host "Starting LAN fatian client..."
$clientOutput = & $Godot --headless --path $project res://tests/net/lan_fatian_pair.tscn -- --role=client --delay=0.8 2>&1
$clientCode = $LASTEXITCODE
$clientOutput | Write-Host

if (-not $hostProc.WaitForExit(70000)) {
    $hostProc.Kill()
    throw "LAN fatian host timed out"
}
$hostCode = $hostProc.ExitCode

Write-Host "host exit=$hostCode client exit=$clientCode"
if ($hostCode -ne 0 -or $clientCode -ne 0) {
    throw "LAN fatian pair failed"
}

Write-Host "LAN fatian pair OK"
