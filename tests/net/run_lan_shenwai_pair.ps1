# 身外化身（猴哥 3★ 第 4 强化，format 28：4 分身快照 / 随机格一致 / 自动前进攻击同步 / 越权拒绝 / 断线）同步双进程协议验收
# 用法：pwsh -File tests/net/run_lan_shenwai_pair.ps1
# 可选：-Godot "F:\godot\Godot_v4.7-stable_win64_console.exe"

param(
    [string]$Godot = "F:\godot\Godot_v4.7-stable_win64_console.exe"
)

$ErrorActionPreference = "Stop"
$project = (Resolve-Path "$PSScriptRoot\..\..").Path

Write-Host "Starting LAN shenwai host..."
$hostProc = Start-Process -FilePath $Godot -ArgumentList @(
    "--headless", "--path", $project,
    "res://tests/net/lan_shenwai_pair.tscn", "--", "--role=host"
) -PassThru -NoNewWindow

Start-Sleep -Seconds 2

Write-Host "Starting LAN shenwai client..."
$clientOutput = & $Godot --headless --path $project res://tests/net/lan_shenwai_pair.tscn -- --role=client --delay=0.8 2>&1
$clientCode = $LASTEXITCODE
$clientOutput | Write-Host

if (-not $hostProc.WaitForExit(80000)) {
    $hostProc.Kill()
    throw "LAN shenwai host timed out"
}
$hostCode = $hostProc.ExitCode

Write-Host "host exit=$hostCode client exit=$clientCode"
if ($hostCode -ne 0 -or $clientCode -ne 0) {
    throw "LAN shenwai pair failed"
}

Write-Host "LAN shenwai pair OK"
