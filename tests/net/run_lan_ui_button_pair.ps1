# S22 真实大厅按钮点击双实例验收（参数化经典 LAN / 酒馆 LAN）：
# 走真实 InputEventMouseButton 点击模式卡 / 创建房间 / 加入 / 刷新 / 房间行，
# 覆盖「首次手动加入失败 → 房主建房 → 客机重启浏览 + 刷新 + 点击房间行加入 → 双方进 Main」。
# 严格串行单跑（LAN 双进程脚本不能并行，避免端口与广播互扰）。
# 用法：pwsh -File tests/net/run_lan_ui_button_pair.ps1 -Mode classic
#       pwsh -File tests/net/run_lan_ui_button_pair.ps1 -Mode bg

param(
    [ValidateSet("classic", "bg")]
    [string]$Mode = "classic",
    [switch]$HarnessReorder,
    [string]$Godot = "F:\godot\Godot_v4.7-stable_win64_console.exe"
)

$ErrorActionPreference = "Stop"
$project = (Resolve-Path "$PSScriptRoot\..\..").Path
$tag = "zq67_lan_ui_button_$Mode"
$hostOut = Join-Path $env:TEMP "$tag`_host.out"
$hostErr = Join-Path $env:TEMP "$tag`_host.err"

if ($Mode -eq "bg") {
    $gamePort = 27017
    $modeTag = "bg_economy"
    $economy = "battlegrounds_economy"
    $hostGold = 3
    $room = "BG_UI_BUTTON"
} else {
    $gamePort = 27015
    $modeTag = "standard_lan"
    $economy = "test_economy"
    $hostGold = 100
    $room = "CLASSIC_UI_BUTTON"
}

$extraArgs = @()
if ($HarnessReorder) { $extraArgs = @("--harness_reorder") }
Write-Host "Starting LAN button host mode=$Mode port=$gamePort harness_reorder=$HarnessReorder..."
$hostArgs = @(
    "--headless", "--resolution", "1600x1000", "--path", $project,
    "res://tests/net/lan_ui_button_pair.tscn", "--", "--role=host", "--mode=$Mode"
) + $extraArgs
$hostProc = Start-Process -FilePath $Godot -ArgumentList $hostArgs `
    -RedirectStandardOutput $hostOut -RedirectStandardError $hostErr -PassThru -NoNewWindow

Start-Sleep -Seconds 1

Write-Host "Starting LAN button client mode=$Mode..."
$clientOutput = & $Godot --headless --resolution 1600x1000 --path $project res://tests/net/lan_ui_button_pair.tscn -- --role=client --mode=$Mode @extraArgs 2>&1
$clientCode = $LASTEXITCODE

if (-not $hostProc.WaitForExit(60000)) {
    $hostProc.Kill()
    throw "LAN button host timed out (mode=$Mode)"
}
$hostProc.Refresh()
$hostCode = $hostProc.ExitCode
if ($null -eq $hostCode) { $hostCode = 0 }

$hostText = (Get-Content $hostOut | Out-String)
$clientText = ($clientOutput | Out-String)
$combined = $hostText + "`n" + $clientText
Write-Host "--- host key lines ---"
Get-Content $hostOut | Where-Object { $_ -match "LAN_BUTTON" } | Write-Host
Write-Host "--- client output ---"
$clientOutput | Where-Object { $_ -match "LAN_BUTTON" } | Write-Host
Write-Host "host exit=$hostCode client exit=$clientCode"

if ($hostCode -ne 0 -or $clientCode -ne 0 -or $combined -match "无法监听局域网房间") {
    throw "LAN button pair failed (mode=$Mode)"
}
$expected = @(
    "LAN_BUTTON_PANEL role=host mode=$Mode port=$gamePort tag=$modeTag",
    "LAN_BUTTON_PANEL role=client mode=$Mode port=$gamePort tag=$modeTag",
    "LAN_BUTTON_CLICK role=host mode=$Mode target=mode_card",
    "LAN_BUTTON_CLICK role=host mode=$Mode target=create_room",
    "LAN_BUTTON_CLICK role=client mode=$Mode target=mode_card",
    "LAN_BUTTON_CLICK role=client mode=$Mode target=manual_join_fail",
    "LAN_BUTTON_CLICK role=client mode=$Mode target=refresh_rooms",
    "LAN_BUTTON_CLICK role=client mode=$Mode target=room_row",
    "LAN_BUTTON_HOST_READY role=host mode=$Mode port=$gamePort tag=$modeTag",
    "LAN_BUTTON_FIRST_JOIN_FAILED role=client mode=$Mode",
    "LAN_BUTTON_MAIN role=host mode=$Mode economy=$economy gold=$hostGold flip=False format=36",
    "LAN_BUTTON_MAIN role=client mode=$Mode economy=$economy gold=0 flip=True format=36",
    "LAN_BUTTON_OK role=host mode=$Mode first_join_failed=FALSE",
    "LAN_BUTTON_OK role=client mode=$Mode first_join_failed=TRUE"
)
foreach ($pattern in $expected) {
    if ($combined -notmatch [regex]::Escape($pattern)) {
        throw "LAN button pair missing key line (mode=$Mode): $pattern"
    }
}

Write-Host "LAN button pair OK mode=$Mode"
