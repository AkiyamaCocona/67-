# 集成检查统一 runner：逐个启动独立子进程运行 tests/integration/*_check.gd。
# 用法：pwsh -File tests/integration/run_integration_checks.ps1
# 可选：
#   -Godot "F:\godot\Godot_v4.7-stable_win64_console.exe"
#   -TimeoutSeconds 30      单项超时（默认 30 秒，超时强杀并判失败）
#   -Filter main_merge      只跑文件名包含该子串的检查
#
# 每个检查单独进程，任何一个脚本运行错误都不会中断后续检查；
# 失败条件：退出码非 0 / 超时 / 输出中出现 SCRIPT ERROR、Parse Error 等。

param(
    [string]$Godot = "F:\godot\Godot_v4.7-stable_win64_console.exe",
    [int]$TimeoutSeconds = 30,
    [string]$Filter = ""
)

$ErrorActionPreference = "Stop"
$project = (Resolve-Path "$PSScriptRoot\..\..").Path

if (-not (Test-Path -LiteralPath $Godot)) {
    throw "Godot executable not found: $Godot"
}
if ($TimeoutSeconds -le 0) {
    throw "TimeoutSeconds must be positive"
}

$checks = Get-ChildItem -LiteralPath $PSScriptRoot -Filter "*_check.gd" -File |
    Where-Object { $Filter -eq "" -or $_.Name.Contains($Filter) } |
    Sort-Object Name

if (-not $checks) {
    throw "No integration checks found (filter='$Filter')"
}

$errorPattern = 'SCRIPT ERROR|Parse Error|Failed to load script|Cannot infer the type'
$timeoutMs = $TimeoutSeconds * 1000
$results = @()

Write-Host "== Integration checks ($($checks.Count)) =="
foreach ($check in $checks) {
    $name = $check.Name
    $stdoutFile = [System.IO.Path]::GetTempFileName()
    $stderrFile = [System.IO.Path]::GetTempFileName()
    $startedAt = Get-Date
    $timedOut = $false
    $exitCode = -1
    $output = ""
    $stderr = ""

    try {
        $args = @(
            "--headless", "--path", "`"$project`"",
            "-s", "res://tests/integration/$name"
        )
        $proc = Start-Process -FilePath $Godot -ArgumentList $args `
            -PassThru -NoNewWindow `
            -RedirectStandardOutput $stdoutFile `
            -RedirectStandardError $stderrFile
        if (-not $proc.WaitForExit($timeoutMs)) {
            $timedOut = $true
            try { $proc.Kill($true) } catch {}
            try { $proc.WaitForExit(3000) | Out-Null } catch {}
        } else {
            $exitCode = $proc.ExitCode
            $proc.WaitForExit()
        }
        $proc.Dispose()

        $output = Get-Content -LiteralPath $stdoutFile -Raw -Encoding UTF8 -ErrorAction SilentlyContinue
        $stderr = Get-Content -LiteralPath $stderrFile -Raw -Encoding UTF8 -ErrorAction SilentlyContinue
        if ($null -eq $output) { $output = "" }
        if ($null -eq $stderr) { $stderr = "" }
    } finally {
        Remove-Item -LiteralPath $stdoutFile, $stderrFile -Force -ErrorAction SilentlyContinue
    }

    $elapsed = [math]::Round(((Get-Date) - $startedAt).TotalSeconds, 2)
    $combined = $output + "`n" + $stderr
    $scriptErrors = @($combined -split "`r?`n" | Select-String -Pattern $errorPattern)
    $failed = $timedOut -or $exitCode -ne 0 -or $scriptErrors.Count -gt 0

    if ($failed) {
        $reason = if ($timedOut) {
            "timeout after ${TimeoutSeconds}s"
        } elseif ($exitCode -ne 0) {
            "exit=$exitCode"
        } else {
            "script errors in output"
        }
        Write-Host "[FAIL] $name ($reason, ${elapsed}s)" -ForegroundColor Red
        if ($combined.Trim() -ne "") {
            Write-Host "--- output: $name ---"
            Write-Host $output.TrimEnd()
            if ($stderr.Trim() -ne "") {
                Write-Host "--- stderr: $name ---"
                Write-Host $stderr.TrimEnd()
            }
            Write-Host "--- end: $name ---"
        }
        $results += [pscustomobject]@{
            Name = $name
            Status = "FAIL"
            Reason = $reason
            Seconds = $elapsed
        }
    } else {
        Write-Host "[PASS] $name (${elapsed}s)" -ForegroundColor Green
        $results += [pscustomobject]@{
            Name = $name
            Status = "PASS"
            Reason = ""
            Seconds = $elapsed
        }
    }
}

$failedResults = @($results | Where-Object { $_.Status -eq "FAIL" })
$passedCount = $results.Count - $failedResults.Count
Write-Host ""
Write-Host "== summary: $passedCount passed, $($failedResults.Count) failed (timeout ${TimeoutSeconds}s) =="
if ($failedResults.Count -gt 0) {
    foreach ($failure in $failedResults) {
        Write-Host "  - $($failure.Name): $($failure.Reason)"
    }
    exit 1
}
exit 0
