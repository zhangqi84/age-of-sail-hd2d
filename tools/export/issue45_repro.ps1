# #45 Windows：Mobile 渲染器首次启动异常的复现脚本（只读诊断，不改工程）。
# 原记录：同一导出程序先跑 Forward+，随后第一次 --rendering-method mobile 启动时，日志为空、
# 退出码 0xc000041d，应用事件 1000 记同进程 0xc0000005。之后复跑均通过。
# 本脚本每轮先清空本游戏的着色器缓存，复现“冷缓存首启”，再按 Forward+ → Mobile ×N 顺序启动，
# 记录退出码、日志关键行、耗时与同时段的应用崩溃事件。
#
# 用法（PowerShell，窗口移到屏幕外，不打扰桌面）：
#   powershell -NoProfile -ExecutionPolicy Bypass -File issue45_repro.ps1 `
#     -Exe E:\NewKoukai2-tools\issue45\NewKoukai2.exe -Out E:\NewKoukai2-tools\issue45\run1 -Rounds 10
# 可选：-Drivers vulkan,d3d12（默认只测 vulkan）；-MobileRuns 3（每轮冷启动后再连跑几次 Mobile）。
# 结果：<Out>\summary.csv 与每次启动的日志；控制台末尾打印各组合的失败次数。
param(
    [Parameter(Mandatory = $true)][string]$Exe,
    [Parameter(Mandatory = $true)][string]$Out,
    [int]$Rounds = 10,
    [int]$MobileRuns = 3,
    [string[]]$Drivers = @("vulkan"),
    [int]$TimeoutSeconds = 90
)

$ErrorActionPreference = "Stop"
New-Item -ItemType Directory -Force -Path $Out | Out-Null
# user:// 由 custom_user_dir_name 固定为 %APPDATA%\Godot\app_userdata\NewKoukai2（改名前的默认目录）。
$userDir = Join-Path $env:APPDATA "Godot\app_userdata\NewKoukai2"
$cache = Join-Path $userDir "shader_cache"
$rows = @()

function Invoke-Launch([string]$Label, [string[]]$Extra) {
    $log = Join-Path $Out ("{0}.log" -f $Label)
    $arguments = @("--position", "-20000,-20000", "--log-file", $log) + $Extra + @("--", "--smoke-title")
    $since = Get-Date
    $watch = [Diagnostics.Stopwatch]::StartNew()
    $process = Start-Process -FilePath $Exe -ArgumentList $arguments -PassThru
    if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
        $process.Kill()
        $code = "timeout"
    } else {
        $code = "0x{0:x8}" -f $process.ExitCode
    }
    $watch.Stop()
    $text = if (Test-Path $log) { Get-Content $log -Raw } else { "" }
    $ready = $text -match "NK2_SMOKE_TITLE_READY"
    $renderer = ([regex]::Match($text, "(Vulkan|D3D12|Direct3D 12)[^\r\n]*")).Value
    $events = @(Get-WinEvent -FilterHashtable @{ LogName = "Application"; Id = 1000; StartTime = $since } `
            -ErrorAction SilentlyContinue | Where-Object { $_.Message -match "NewKoukai2" } |
        ForEach-Object { ($_.Message -split "`n")[0..6] -join " | " })
    $row = [pscustomobject]@{
        label    = $Label
        exit     = $code
        ready    = $ready
        seconds  = [math]::Round($watch.Elapsed.TotalSeconds, 2)
        logbytes = $text.Length
        renderer = $renderer
        crash    = ($events -join " || ")
    }
    # 进度用 Write-Host：Write-Output 会混进函数返回值。
    Write-Host ("{0,-28} exit={1} ready={2} {3}s log={4}B {5} {6}" -f `
            $row.label, $row.exit, $row.ready, $row.seconds, $row.logbytes, $row.renderer, $row.crash)
    return $row
}

foreach ($driver in $Drivers) {
    for ($round = 1; $round -le $Rounds; $round++) {
        # 冷缓存：只删本游戏的着色器缓存，不碰显卡驱动缓存与其他程序。
        if (Test-Path $cache) { Remove-Item -Recurse -Force $cache }
        $rows += Invoke-Launch ("{0}-r{1:d2}-0-forward" -f $driver, $round) @("--rendering-driver", $driver)
        for ($run = 1; $run -le $MobileRuns; $run++) {
            $rows += Invoke-Launch ("{0}-r{1:d2}-{2}-mobile" -f $driver, $round, $run) `
                @("--rendering-method", "mobile", "--rendering-driver", $driver)
        }
        # 另测“冷缓存直接 Mobile”（不先跑 Forward+）。
        if (Test-Path $cache) { Remove-Item -Recurse -Force $cache }
        $rows += Invoke-Launch ("{0}-r{1:d2}-cold-mobile" -f $driver, $round) `
            @("--rendering-method", "mobile", "--rendering-driver", $driver)
    }
}

$rows | Export-Csv -NoTypeInformation -Encoding UTF8 (Join-Path $Out "summary.csv")
Write-Output "---- 失败汇总（exit 非 0x00000000 或未出现标题就绪） ----"
$rows | Group-Object { ($_.label -replace "-r\d+", "") } | ForEach-Object {
    $bad = @($_.Group | Where-Object { $_.exit -ne "0x00000000" -or -not $_.ready }).Count
    Write-Output ("{0,-22} {1}/{2}" -f $_.Name, $bad, $_.Count)
}
