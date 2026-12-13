# 场景冒烟：无头加载 main.tscn 并立即退出，检查脚本错误
# 用法：pwsh -File tests/smoke/run_scene_smoke.ps1
# 可选：-Godot "F:\godot\Godot_v4.7-stable_win64_console.exe" -Scene main.tscn
#
# 单元测试不会加载完整主场景；拆分文件或改接线后必须补跑这一条。

param(
    [string]$Godot = "F:\godot\Godot_v4.7-stable_win64_console.exe",
    [string]$Scene = "main.tscn"
)

$ErrorActionPreference = "Stop"
$project = (Resolve-Path "$PSScriptRoot\..\..").Path

Write-Host "Scene smoke: $Scene"
$output = & $Godot --headless --path $project $Scene --quit 2>&1
$code = $LASTEXITCODE
$output | Write-Host

$errors = $output | Select-String -Pattern 'SCRIPT ERROR|Parse Error|Failed to load script|Cannot infer the type'
if ($code -ne 0 -or $errors) {
    throw "Scene smoke failed (exit=$code): $Scene"
}

Write-Host "Scene smoke OK"
