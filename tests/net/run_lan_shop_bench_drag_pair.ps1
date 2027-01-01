# 联机回归：客机商店拖「胖子」到备战席的命令编码（format 37 / protocol 4 / 端口 27052）。
# 复现 2026-12-31 实测 "_is_number" 崩溃：客机真实 OnlineTurnFlow.request_buy_piece
# 走 {"kind":"bench","index":0} 路径，房主权威执行并广播快照，客机回放胖子回合开始临时金币。
# 用法：pwsh -File tests/net/run_lan_shop_bench_drag_pair.ps1
# 可选：-Godot "F:\godot\Godot_v4.7-stable_win64_console.exe"

param(
    [string]$Godot = "F:\godot\Godot_v4.7-stable_win64_console.exe"
)

$ErrorActionPreference = "Stop"
$project = (Resolve-Path "$PSScriptRoot\..\..").Path

Write-Host "Starting LAN shop->bench drag host..."
$hostProc = Start-Process -FilePath $Godot -ArgumentList @(
    "--headless", "--path", $project,
    "res://tests/net/lan_shop_bench_drag_pair.tscn", "--", "--role=host"
) -PassThru -NoNewWindow -RedirectStandardError "$env:TEMP\lan_shopbench_host_err.log"

Start-Sleep -Seconds 2

Write-Host "Starting LAN shop->bench drag client..."
$clientOutput = & $Godot --headless --path $project res://tests/net/lan_shop_bench_drag_pair.tscn -- --role=client --delay=0.8 2>&1
$clientCode = $LASTEXITCODE
$clientOutput | Write-Host

if (-not $hostProc.WaitForExit(70000)) {
    $hostProc.Kill()
    throw "LAN shop->bench drag host timed out"
}
$hostProc.Refresh()
$hostCode = $hostProc.ExitCode
if ($null -eq $hostCode) { $hostCode = 0 }
if (Test-Path "$env:TEMP\lan_shopbench_host_err.log") {
    Get-Content "$env:TEMP\lan_shopbench_host_err.log" | Write-Host
}

Write-Host "host exit=$hostCode client exit=$clientCode"
if ($hostCode -ne 0 -or $clientCode -ne 0) {
    throw "LAN shop->bench drag pair failed"
}

$clientText = ($clientOutput | Out-String)
if ($clientText -match 'Invalid call|Nonexistent function|SCRIPT ERROR') {
    throw "LAN shop->bench drag client emitted runtime script error"
}
$hostErrText = ''
if (Test-Path "$env:TEMP\lan_shopbench_host_err.log") {
    $hostErrText = (Get-Content "$env:TEMP\lan_shopbench_host_err.log" -Raw)
}
if ($hostErrText -match 'Invalid call|Nonexistent function|SCRIPT ERROR') {
    throw "LAN shop->bench drag host emitted runtime script error"
}
if ($clientText -notmatch "LAN_SHOPBENCH_CLIENT_SENT_BUY slot=0 piece=pang_zi kind=bench index=0") {
    throw "client did not send shop->bench buy_piece for pang_zi"
}
if ($clientText -notmatch "LAN_SHOPBENCH_CLIENT_SAW_BENCH gold=98 temp=1") {
    throw "client did not observe authoritative pang_zi on bench slot 0"
}
if ($clientText -notmatch "LAN_SHOPBENCH_CLIENT_SAW_DEATH_GOLD seq=2 gold=101 temp=1") {
    throw "client did not observe pang_zi turn-start death-still-grants-gold"
}
if ($clientText -notmatch "LAN_SHOPBENCH_OK role=client format=37 bench0=pang_zi") {
    throw "client missing LAN_SHOPBENCH_OK"
}

Write-Host "LAN shop->bench drag pair OK"
