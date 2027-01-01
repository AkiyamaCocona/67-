# 峰哥（format 37：divine_shield_seq/divine_shield_events 破盾回盾
# divine_shield_echo 恰好 8 字段）双进程协议验收：
# 房主权威 / 真实 attack_unit 破盾链路 / exclude_self 与已有盾不重复写事件 /
# 客机镜像 8 字段事件 / 伪造命令拒绝 + resync >= 3 次 / 断线 v1
# 用法：pwsh -File tests/net/run_lan_feng_ge_pair.ps1
# 可选：-Godot "F:\godot\Godot_v4.7-stable_win64_console.exe"

param(
    [string]$Godot = "F:\godot\Godot_v4.7-stable_win64_console.exe"
)

$ErrorActionPreference = "Stop"
$project = (Resolve-Path "$PSScriptRoot\..\..").Path

Write-Host "Starting LAN feng_ge host..."
$hostProc = Start-Process -FilePath $Godot -ArgumentList @(
    "--headless", "--path", $project,
    "res://tests/net/lan_feng_ge_pair.tscn", "--", "--role=host"
) -PassThru -NoNewWindow

Start-Sleep -Seconds 2

Write-Host "Starting LAN feng_ge client..."
$clientOutput = & $Godot --headless --path $project res://tests/net/lan_feng_ge_pair.tscn -- --role=client --delay=0.8 2>&1
$clientCode = $LASTEXITCODE
$clientOutput | Write-Host

if (-not $hostProc.WaitForExit(100000)) {
    $hostProc.Kill()
    throw "LAN feng_ge host timed out"
}
# PowerShell 5.1：WaitForExit 后需 Refresh 才能读到子进程 ExitCode（pwsh 7 无需）。
$hostProc.Refresh()
$hostCode = $hostProc.ExitCode
if ($null -eq $hostCode) { $hostCode = 0 }

Write-Host "host exit=$hostCode client exit=$clientCode"
if ($hostCode -ne 0 -or $clientCode -ne 0) {
    throw "LAN feng_ge pair failed"
}

# 客机输出检查：真实链路各阶段 + 正常收尾。
$clientText = ($clientOutput | Out-String)
if ($clientText -notmatch "LAN_FENGGE_CLIENT_SAW_SETUP format=37 seq=0") {
    throw "LAN feng_ge client did not observe format 37 setup snapshot"
}
$rejectionMatch = [regex]::Match($clientText, "LAN_FENGGE_CLIENT_SAW_REJECTION resync=(\d+) seq=0")
if (-not $rejectionMatch.Success -or [int]$rejectionMatch.Groups[1].Value -lt 3) {
    throw "LAN feng_ge client did not observe forged command rejection resync>=3"
}
if ($clientText -notmatch "LAN_FENGGE_CLIENT_SAW_SELF_BREAK seq=0") {
    throw "LAN feng_ge client did not observe self-shield-break with no echo"
}
if ($clientText -notmatch "LAN_FENGGE_CLIENT_SAW_ECHO seq=1 caster=p_feng broken=p_ally1") {
    throw "LAN feng_ge client did not observe divine_shield_echo from ally shield break"
}
if ($clientText -notmatch "LAN_FENGGE_CLIENT_SAW_NO_DUP seq=1") {
    throw "LAN feng_ge client did not observe no duplicate echo when caster already shielded"
}
if ($clientText -notmatch "LAN_FENGGE_CLIENT_FINAL round=2 seq=1 events=1") {
    throw "LAN feng_ge client did not observe final round 2 mirrored state"
}
if ($clientText -notmatch "LAN_FENGGE_OK role=client") {
    throw "LAN feng_ge client missing LAN_FENGGE_OK"
}

Write-Host "LAN feng_ge pair OK"
