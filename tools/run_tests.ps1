# K16 TS-1：Windows 原生入口；不依赖当前目录或 PATH 中存在 godot。
$ErrorActionPreference = 'Stop'
$projectDir = Split-Path -Parent $PSScriptRoot
$godotBin = if ($env:GODOT_BIN) { $env:GODOT_BIN } else { 'godot' }
function Invoke-CheckedGodot {
    param([string[]]$Arguments)
    $script:engineError = $false
    & $godotBin @Arguments 2>&1 | ForEach-Object {
        $line = "$_"
        Write-Output $line
        if ($line -match 'SCRIPT ERROR:|ERROR:') { $script:engineError = $true }
    }
    $code = $LASTEXITCODE
    if ($code -ne 0) { exit $code }
    if ($script:engineError) {
        throw '检测到引擎或脚本错误，本次测试失败。'
    }
}
# 0 字节的字体缓存（12-07 线 1：并行重导字体时引擎工作线程崩溃，留下空 fontdata，之后的导入当它已是最新）。
function Get-EmptyFonts {
    $imported = Join-Path $projectDir '.godot/imported'
    if (-not (Test-Path $imported)) { return @() }
    return @(Get-ChildItem -Path $imported -Filter '*.fontdata' -File | Where-Object { $_.Length -eq 0 })
}
# 导入一次；正常结束且日志无错误返回 $true。
function Invoke-ImportAttempt {
    $script:engineError = $false
    & $godotBin '--headless' '--path' $projectDir '--editor' '--import' 2>&1 | ForEach-Object {
        $line = "$_"
        # 用 Write-Host：函数的输出只留布尔结果。
        Write-Host $line
        if ($line -match 'SCRIPT ERROR:|ERROR:') { $script:engineError = $true }
    }
    return ($LASTEXITCODE -eq 0 -and -not $script:engineError)
}
# 导入后有空字体缓存就删掉重导一次；仍为空则失败退出。不静默：删了什么都写进日志。
function Invoke-ProjectImport {
    $stale = Get-EmptyFonts
    if ($stale.Count -gt 0) {
        Write-Warning ("检测到空字体缓存（上次导入中断留下），已删除，本次导入重建：" + ($stale.FullName -join ', '))
        $stale | Remove-Item -Force
    }
    $ok = Invoke-ImportAttempt
    $empty = Get-EmptyFonts
    if ($empty.Count -gt 0) {
        Write-Warning ("检测到空字体缓存，已重导：" + ($empty.FullName -join ', '))
        $empty | Remove-Item -Force
        $ok = Invoke-ImportAttempt
        $empty = Get-EmptyFonts
        if ($empty.Count -gt 0) {
            throw ("重导后字体缓存仍为空，停止：" + ($empty.FullName -join ', '))
        }
    }
    if (-not $ok) { throw '导入失败：引擎退出码非 0 或检测到引擎、脚本错误。' }
}
try {
    $version = & $godotBin --version
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    Write-Output $version
    if ($version -notmatch '^4\.7\.2\.stable\.official\.') {
        throw '需要官方 Godot 4.7.2.stable；请设置 GODOT_BIN。'
    }
    if ($env:NEWKOUKAI2_SKIP_IMPORT -ne '1') {
        Invoke-ProjectImport
    }
    if ($env:NEWKOUKAI2_SCENARIO) {
        Invoke-CheckedGodot -Arguments @('--headless', '--path', $projectDir, '-s', 'tests/scenarios/scenario_runner.gd')
        exit 0
    }
    Invoke-CheckedGodot -Arguments @('--headless', '--path', $projectDir, '-s', 'addons/gut/gut_cmdln.gd', '-gdir=res://tests/unit,res://tests/flows,res://tests/data,res://tests/game', '-ginclude_subdirs', '-gexit')
    exit 0
} catch {
    Write-Error $_ -ErrorAction Continue
    exit 2
}
