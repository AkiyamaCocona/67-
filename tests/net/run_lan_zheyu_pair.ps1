# 磨砂 format 37（three_point_seq/events 17 字段、freeze_seq/events 9 字段、
# units[].next_shot_buff / frozen_turns）哲宇三分球与 Q13 B 冻结双进程验收
# 真实命令链路 / 房主 three_point_rng 权威 / 打铁与命中 / 3★ 3 金不耗行动 /
# 击杀自冻 2 回合并禁免费技能 / 伪造命令被拒 resync / 客机按公开事件回放
# 用法：pwsh -File tests/net/run_lan_zheyu_pair.ps1
# 可选：-Godot "F:\godot\Godot_v4.7-stable_win64_console.exe"

param(
    [string]$Godot = "F:\godot\Godot_v4.7-stable_win64_console.exe"
)

$ErrorActionPreference = "Stop"
$project = (Resolve-Path "$PSScriptRoot\..\..").Path

$hostOut = Join-Path $env:TEMP "lan_zheyu_host_out.txt"
$hostErr = Join-Path $env:TEMP "lan_zheyu_host_err.txt"
Remove-Item -LiteralPath $hostOut, $hostErr -ErrorAction SilentlyContinue

Write-Host "Starting LAN zheyu host..."
$hostProc = Start-Process -FilePath $Godot -ArgumentList @(
    "--headless", "--path", $project,
    "res://tests/net/lan_zheyu_pair.tscn", "--", "--role=host"
) -PassThru -NoNewWindow -RedirectStandardOutput $hostOut -RedirectStandardError $hostErr

Start-Sleep -Seconds 2

Write-Host "Starting LAN zheyu client..."
$clientOutput = & $Godot --headless --path $project res://tests/net/lan_zheyu_pair.tscn -- --role=client --delay=0.8 2>&1
$clientCode = $LASTEXITCODE
$clientOutput | Write-Host

if (-not $hostProc.WaitForExit(100000)) {
    $hostProc.Kill()
    throw "LAN zheyu host timed out"
}
# PowerShell 5.1 WaitForExit 后需 Refresh 才能读到子进程 ExitCode（pwsh 7 无妨）。
$hostProc.Refresh()
$hostCode = $hostProc.ExitCode
if ($null -eq $hostCode) { $hostCode = 0 }

Write-Host "host exit=$hostCode client exit=$clientCode"
if ($hostCode -ne 0 -or $clientCode -ne 0) {
    throw "LAN zheyu pair failed"
}

$hostText = ((Get-Content -LiteralPath $hostOut -Raw) + (Get-Content -LiteralPath $hostErr -Raw))
$clientText = ($clientOutput | Out-String)
Write-Host $hostText

if ($hostText -notmatch "LAN_ZHEYU_HOST_SETUP format=37 tp_seq=0 freeze_seq=0") {
    throw "LAN zheyu host did not reach format 37 setup"
}
if ($hostText -notmatch "LAN_ZHEYU_HOST_MISS tp_seq=1 chance=40 roll=43\.96 damage=0") {
    throw "LAN zheyu host did not observe deterministic 1★ miss"
}
if ($hostText -notmatch "LAN_ZHEYU_HOST_CAST tp_seq=2 gold=97 acted=false buff=true") {
    throw "LAN zheyu host did not observe 3★ free 3-gold cast"
}
if ($hostText -notmatch "LAN_ZHEYU_HOST_KILL_FREEZE tp_seq=3 freeze_seq=1 frozen=2") {
    throw "LAN zheyu host did not observe kill self-freeze"
}
if ($hostText -notmatch "LAN_ZHEYU_HOST_FROZEN_REJECT tp_seq=3 freeze_seq=1 gold=97") {
    throw "LAN zheyu host did not reject frozen free skill / attack"
}
if ($hostText -notmatch "LAN_ZHEYU_HOST_EXPIRE freeze_seq=2 frozen=0") {
    throw "LAN zheyu host did not observe freeze tick"
}
if ($clientText -notmatch "LAN_ZHEYU_CLIENT_SAW_SETUP format=37 tp_seq=0 freeze_seq=0") {
    throw "LAN zheyu client did not observe format 37 setup"
}
if ($clientText -notmatch "LAN_ZHEYU_CLIENT_SAW_MISS tp_seq=1 damage=0") {
    throw "LAN zheyu client did not observe miss event"
}
if ($clientText -notmatch "LAN_ZHEYU_CLIENT_SAW_CAST tp_seq=2 gold=97 acted=false") {
    throw "LAN zheyu client did not observe cast event"
}
if ($clientText -notmatch "LAN_ZHEYU_CLIENT_SAW_KILL tp_seq=3 e_kill_removed=true") {
    throw "LAN zheyu client did not observe kill event"
}
if ($clientText -notmatch "LAN_ZHEYU_CLIENT_SAW_FREEZE freeze_seq=1 reason=three_point_kill frozen=2") {
    throw "LAN zheyu client did not observe self-freeze event"
}
$rejectionMatch = [regex]::Match($clientText, "LAN_ZHEYU_CLIENT_SAW_REJECTION resync=(\d+) tp_seq=3 freeze_seq=1")
if (-not $rejectionMatch.Success -or [int]$rejectionMatch.Groups[1].Value -lt 3) {
    throw "LAN zheyu client did not observe forged command rejection resync>=3"
}
if ($clientText -notmatch "LAN_ZHEYU_CLIENT_SAW_EXPIRE freeze_seq=2 frozen=0") {
    throw "LAN zheyu client did not observe freeze expiry"
}
if ($clientText -notmatch "LAN_ZHEYU_CLIENT_REPLAY tp=3 freeze=2") {
    throw "LAN zheyu client replay count mismatch (expected tp=3 freeze=2)"
}
if ($clientText -notmatch "LAN_ZHEYU_CLIENT_FINAL round=2 tp_seq=3 freeze_seq=2 frozen=0") {
    throw "LAN zheyu client did not observe final mirrored state"
}
if ($hostText -notmatch "LAN_ZHEYU_MONITOR_OK role=host tp_seq=3 freeze_seq=2 replay_tp=-1 replay_freeze=-1") {
    throw "LAN zheyu host monitor line missing"
}
if ($clientText -notmatch "LAN_ZHEYU_MONITOR_OK role=client tp_seq=3 freeze_seq=2 replay_tp=3 replay_freeze=2") {
    throw "LAN zheyu client monitor line missing"
}
if ($hostText -notmatch "LAN_ZHEYU_OK role=host") {
    throw "LAN zheyu host missing LAN_ZHEYU_OK"
}
if ($clientText -notmatch "LAN_ZHEYU_OK role=client") {
    throw "LAN zheyu client missing LAN_ZHEYU_OK"
}

Write-Host "LAN zheyu pair OK"
