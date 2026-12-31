# 奶茶妹（format 35 引入、当前快照 format 36：heal_seq/heal_events 主动治疗 heal_unit 11 字段 +
# units[].free_ability_used）双进程协议验收：
# 房主权威 / 客机真实 request_use_ability（target=友方 unit_id）/ 1★ 治疗友方非英雄 +5 /
# 2★ 治疗英雄 +2 / 1★ 对英雄 ERR_HERO_NOT_ALLOWED / 敌方目标 ERR_INVALID_TARGET 零副作用 /
# 同回合重复施放被拒 + resync / 伪造命令拒绝 + resync 3 次 / 下个己方回合 free_ability_used 清空
# 用法：pwsh -File tests/net/run_lan_nai_cha_mei_pair.ps1
# 可选：-Godot "F:\godot\Godot_v4.7-stable_win64_console.exe"

param(
    [string]$Godot = "F:\godot\Godot_v4.7-stable_win64_console.exe"
)

$ErrorActionPreference = "Stop"
$project = (Resolve-Path "$PSScriptRoot\..\..").Path

Write-Host "Starting LAN nai_cha_mei host..."
$hostProc = Start-Process -FilePath $Godot -ArgumentList @(
    "--headless", "--path", $project,
    "res://tests/net/lan_nai_cha_mei_pair.tscn", "--", "--role=host"
) -PassThru -NoNewWindow

Start-Sleep -Seconds 2

Write-Host "Starting LAN nai_cha_mei client..."
$clientOutput = & $Godot --headless --path $project res://tests/net/lan_nai_cha_mei_pair.tscn -- --role=client --delay=0.8 2>&1
$clientCode = $LASTEXITCODE
$clientOutput | Write-Host

if (-not $hostProc.WaitForExit(100000)) {
    $hostProc.Kill()
    throw "LAN nai_cha_mei host timed out"
}
# PowerShell 5.1：WaitForExit 后需 Refresh 才能读到子进程 ExitCode（pwsh 7 无需）。
$hostProc.Refresh()
$hostCode = $hostProc.ExitCode
if ($null -eq $hostCode) { $hostCode = 0 }

Write-Host "host exit=$hostCode client exit=$clientCode"
if ($hostCode -ne 0 -or $clientCode -ne 0) {
    throw "LAN nai_cha_mei pair failed"
}

# 客机输出检查：真实链路各阶段 + 正常收尾。
$clientText = ($clientOutput | Out-String)
if ($clientText -notmatch "LAN_NCM_CLIENT_SAW_SETUP format=36 heal_seq=0") {
    throw "LAN ncm client did not observe format 36 setup snapshot"
}
if ($clientText -notmatch "LAN_NCM_CLIENT_SAW_HEAL seq=1 target=e_ally healed=5 hp=55") {
    throw "LAN ncm client did not observe 1★ heal (ally +5)"
}
if ($clientText -notmatch "LAN_NCM_CLIENT_SAW_USED unit=e_ncm1 ability=used") {
    throw "LAN ncm client did not observe public free_ability_used key"
}
if ($clientText -notmatch "LAN_NCM_CLIENT_SAW_HERO_HEAL seq=2 target_is_hero=1 healed=2 hero=28") {
    throw "LAN ncm client did not observe 2★ hero heal +2"
}
if ($clientText -notmatch "LAN_NCM_CLIENT_SAW_REPEAT_REJECTED resync=1 heal_seq=2 hp=55") {
    throw "LAN ncm client did not observe same-turn repeat rejection resync=1"
}
if ($clientText -notmatch "LAN_NCM_CLIENT_SAW_REJECTION resync=3 heal_seq=2 gold=100") {
    throw "LAN ncm client did not observe forged command rejection resync=3"
}
if ($clientText -notmatch "LAN_NCM_CLIENT_SAW_USED_CLEARED round=2 used=0 heal_seq=2") {
    throw "LAN ncm client did not observe free_ability_used clearing on next own turn"
}
if ($clientText -notmatch "LAN_NCM_OK role=client") {
    throw "LAN ncm client missing LAN_NCM_OK"
}

Write-Host "LAN nai_cha_mei pair OK"
