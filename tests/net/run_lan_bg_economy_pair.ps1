# S19 酒馆经济局域网入口（decisions/0054）双进程协议验收：
# 真实大厅第 5 张卡 → 27017/27018 + mode_tag 双保险 → main.tscn；
# 协议 VERSION=4 / 快照 format 36 不变 / 经济随房间广播 / 肾王加成独立叠加 /
# 越权伪造拒绝 / 经典房间发现与握手隔离 / 断线 v1 语义不变。
# 严格串行单跑（LAN 双进程脚本不能并行，避免端口与广播互扰）。
# 用法：pwsh -File tests/net/run_lan_bg_economy_pair.ps1

param(
    [string]$Godot = "F:\godot\Godot_v4.7-stable_win64_console.exe"
)

$ErrorActionPreference = "Stop"
$project = (Resolve-Path "$PSScriptRoot\..\..").Path
$hostOut = Join-Path $env:TEMP "zq67_lan_bg_economy_host.out"
$hostErr = Join-Path $env:TEMP "zq67_lan_bg_economy_host.err"

Write-Host "Starting LAN bg economy host..."
$hostProc = Start-Process -FilePath $Godot -ArgumentList @(
    "--headless", "--path", $project,
    "res://tests/net/lan_bg_economy_pair.tscn", "--", "--role=host"
) -RedirectStandardOutput $hostOut -RedirectStandardError $hostErr -PassThru -NoNewWindow

Start-Sleep -Seconds 2

Write-Host "Starting LAN bg economy client..."
$clientOutput = & $Godot --headless --path $project res://tests/net/lan_bg_economy_pair.tscn -- --role=client --delay=0.8 2>&1
$clientCode = $LASTEXITCODE

if (-not $hostProc.WaitForExit(100000)) {
    $hostProc.Kill()
    throw "LAN bg economy host timed out"
}
$hostProc.Refresh()
$hostCode = $hostProc.ExitCode
if ($null -eq $hostCode) { $hostCode = 0 }

$hostText = (Get-Content $hostOut | Out-String)
Write-Host "--- host key lines ---"
Get-Content $hostOut | Where-Object { $_ -match "LAN_BG_ECONOMY" } | Write-Host
Write-Host "--- host error ---"
Get-Content $hostErr | Write-Host
Write-Host "--- client output ---"
$clientOutput | Write-Host
Write-Host "host exit=$hostCode client exit=$clientCode"
if ($hostCode -ne 0 -or $clientCode -ne 0) {
    throw "LAN bg economy pair failed"
}

$clientText = ($clientOutput | Out-String)
foreach ($pattern in @(
    "LAN_BG_ECONOMY_HOST_READY port=27017 mode_tag=bg_economy economy=battlegrounds_economy protocol=4 format=36",
    "LAN_BG_ECONOMY_HOST_WRONG_TAG_REJECTED code=2",
    "LAN_BG_ECONOMY_ISOLATION bg_only=true classic_only=true wrong_tag_rejected=true wrong_port_rejected=true",
    "LAN_BG_ECONOMY_MAIN role=host format=36 economy=battlegrounds_economy t1_gold=3 cap=3",
    "LAN_BG_ECONOMY_MAIN role=client format=36 economy=battlegrounds_economy t1_gold=3 cap=3",
    "LAN_BG_ECONOMY_HOST_STACK t=13 base=15 bonus=1 gold=16",
    "LAN_BG_ECONOMY_CLIENT_REJECTION resync=2 gold=4 bonus=0",
    "LAN_BG_ECONOMY_CLIENT_STACK t=13 player=16 bonus=2 enemy=15",
    "LAN_BG_ECONOMY_HOST_FINAL t=14 base=15 bonus=2 gold=17",
    "LAN_BG_ECONOMY_OK role=host active=player round=14 player_gold=17 enemy_gold=15 bonus=2 format=36 economy=battlegrounds_economy tag=bg_economy",
    "LAN_BG_ECONOMY_OK role=client active=player round=14 player_gold=17 enemy_gold=15 bonus=2 format=36 economy=battlegrounds_economy tag=bg_economy"
)) {
    $combined = $hostText + "`n" + $clientText
    if ($combined -notmatch [regex]::Escape($pattern)) {
        throw "LAN bg economy missing key line: $pattern"
    }
}

Write-Host "LAN bg economy pair OK"
