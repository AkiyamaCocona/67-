# 肾王（format 34：被动「补肾」永久金币上限加成）双进程协议验收：
# 房主权威 / players[].gold_cap_bonus 公开字段 / 单只触发 + 多只叠加 + 永久累加 /
# 1★ 与 2★ 阈值 / 备战席不触发 / 客机真实 end_turn / 越权伪造拒绝 / 断线 /
# 金币总上限封顶 999（bonus 998 时回合开始发放 999 而非 1098；客机镜像一致）
# 用法：pwsh -File tests/net/run_lan_shen_wang_pair.ps1
# 可选：-Godot "F:\godot\Godot_v4.7-stable_win64_console.exe"

param(
    [string]$Godot = "F:\godot\Godot_v4.7-stable_win64_console.exe"
)

$ErrorActionPreference = "Stop"
$project = (Resolve-Path "$PSScriptRoot\..\..").Path

Write-Host "Starting LAN shen_wang host..."
$hostProc = Start-Process -FilePath $Godot -ArgumentList @(
    "--headless", "--path", $project,
    "res://tests/net/lan_shen_wang_pair.tscn", "--", "--role=host"
) -PassThru -NoNewWindow

Start-Sleep -Seconds 2

Write-Host "Starting LAN shen_wang client..."
$clientOutput = & $Godot --headless --path $project res://tests/net/lan_shen_wang_pair.tscn -- --role=client --delay=0.8 2>&1
$clientCode = $LASTEXITCODE
$clientOutput | Write-Host

if (-not $hostProc.WaitForExit(100000)) {
    $hostProc.Kill()
    throw "LAN shen_wang host timed out"
}
# PowerShell 5.1：WaitForExit 后需 Refresh 才能读到子进程 ExitCode（pwsh 7 无需）。
$hostProc.Refresh()
$hostCode = $hostProc.ExitCode
if ($null -eq $hostCode) { $hostCode = 0 }

Write-Host "host exit=$hostCode client exit=$clientCode"
if ($hostCode -ne 0 -or $clientCode -ne 0) {
    throw "LAN shen_wang pair failed"
}

# 客机输出检查：封顶阶段必须真实观察到（gold 999 / bonus 998，bonus 未到 999）且正常收尾。
$clientText = ($clientOutput | Out-String)
if ($clientText -notmatch "LAN_SHENWANG_CLIENT_CAP_FINAL round=5 gold=999 bonus=998") {
    throw "LAN shen_wang client did not observe capped gold 999 (bonus 998)"
}
if ($clientText -notmatch "LAN_SHENWANG_OK role=client") {
    throw "LAN shen_wang client missing LAN_SHENWANG_OK"
}

Write-Host "LAN shen_wang pair OK"
