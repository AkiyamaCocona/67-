# S19 酒馆联机「真实大厅 UI 双实例同时打开第 5 卡」验收：
# 双方同时进入酒馆面板（27018 仅一方能绑定）→ 房主建房 → 客机靠监听自动重试
# 发现房间并手动点击加入 → 双方开局，无「无法监听局域网房间」红字。
# 严格串行单跑（LAN 双进程脚本不能并行，避免端口与广播互扰）。
# 用法：pwsh -File tests/net/run_lan_bg_ui_pair.ps1

param(
    [string]$Godot = "F:\godot\Godot_v4.7-stable_win64_console.exe"
)

$ErrorActionPreference = "Stop"
$project = (Resolve-Path "$PSScriptRoot\..\..").Path
$hostOut = Join-Path $env:TEMP "zq67_lan_bg_ui_host.out"
$hostErr = Join-Path $env:TEMP "zq67_lan_bg_ui_host.err"

Write-Host "Starting LAN bg economy UI host..."
$hostProc = Start-Process -FilePath $Godot -ArgumentList @(
    "--headless", "--path", $project,
    "res://tests/net/lan_bg_ui_pair.tscn", "--", "--role=host"
) -RedirectStandardOutput $hostOut -RedirectStandardError $hostErr -PassThru -NoNewWindow

Start-Sleep -Seconds 1

Write-Host "Starting LAN bg economy UI client..."
$clientOutput = & $Godot --headless --path $project res://tests/net/lan_bg_ui_pair.tscn -- --role=client 2>&1
$clientCode = $LASTEXITCODE

if (-not $hostProc.WaitForExit(40000)) {
    $hostProc.Kill()
    throw "LAN bg economy UI host timed out"
}
$hostProc.Refresh()
$hostCode = $hostProc.ExitCode
if ($null -eq $hostCode) { $hostCode = 0 }

$hostText = (Get-Content $hostOut | Out-String)
$clientText = ($clientOutput | Out-String)
$combined = $hostText + "`n" + $clientText
Write-Host "--- host key lines ---"
Get-Content $hostOut | Where-Object { $_ -match "LAN_BG_UI" } | Write-Host
Write-Host "--- client output ---"
$clientOutput | Where-Object { $_ -match "LAN_BG_UI" } | Write-Host
Write-Host "host exit=$hostCode client exit=$clientCode"

if ($hostCode -ne 0 -or $clientCode -ne 0 -or $combined -match "无法监听局域网房间") {
    throw "LAN bg economy UI pair failed"
}
foreach ($pattern in @(
    "LAN_BG_UI_PANEL role=host mode=bg_economy",
    "LAN_BG_UI_PANEL role=client mode=bg_economy",
    "LAN_BG_UI_HOST_READY port=27017 tag=bg_economy economy=battlegrounds_economy",
    "LAN_BG_UI_DISCOVERED role=client room=BG_UI_ROOM port=27017 retry_ok=TRUE",
    "LAN_BG_UI_MAIN role=host economy=battlegrounds_economy gold=3 format=37",
    "LAN_BG_UI_MAIN role=client economy=battlegrounds_economy gold=0 format=37",
    "LAN_BG_UI_OK role=host listen_error=FALSE retry_ok=FALSE tag=bg_economy economy=battlegrounds_economy",
    "LAN_BG_UI_OK role=client listen_error=FALSE retry_ok=TRUE tag=bg_economy economy=battlegrounds_economy"
)) {
    if ($combined -notmatch [regex]::Escape($pattern)) {
        throw "LAN bg economy UI pair missing key line: $pattern"
    }
}

Write-Host "LAN bg economy UI pair OK"
