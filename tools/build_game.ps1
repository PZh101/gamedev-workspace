#Requires -Version 7.0

<#
.SYNOPSIS
无头构建：导入资源 -> 运行主场景校验 -> 按平台导出发行/调试版。

.EXAMPLE
./build_game.ps1 -Project HighwayDrive
./build_game.ps1 -Project HighwayDrive -Platform Linux
./build_game.ps1 -Project HighwayDrive -Platform Android -Configuration debug
./build_game.ps1 -Project HighwayDrive -Platform All

.NOTES
Godot 4.2.2 无头模式即使成功也可能返回退出码 1，因此以输出中的 ERROR 为准。
导出预设名：Windows Desktop / Linux/X11 / Android（见项目 export_presets.cfg）。
#>
param(
    [string] $Project = 'AdventureGame',
    [string] $EngineVersion = '4.2.2-stable',
    [ValidateSet('Windows', 'Linux', 'Android', 'All')]
    [string] $Platform = 'Windows',
    [ValidateSet('release', 'debug')]
    [string] $Configuration = 'release',
    [string] $AndroidKeystore = '',
    [string] $AndroidKeystoreUser = '',
    [string] $AndroidKeystorePassword = ''
)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false

$workspace = Split-Path -Parent $PSScriptRoot
$engineDir = Join-Path $workspace "engine/godot-$EngineVersion"
$projectDir = Join-Path $workspace "projects/$Project"
$presets = Join-Path $projectDir 'export_presets.cfg'
$buildDir = Join-Path $workspace "build/$Project"

$godot = Get-ChildItem -LiteralPath $engineDir -Filter 'Godot_*_win64_console.exe' -File -ErrorAction SilentlyContinue |
    Select-Object -First 1 -ExpandProperty FullName
if (-not $godot) {
    throw "找不到 Godot 无头可执行文件（$engineDir）。请检查 -EngineVersion 是否正确。"
}
if (-not (Test-Path -LiteralPath (Join-Path $projectDir 'project.godot'))) {
    throw "找不到 Godot 项目：$projectDir"
}

# 预设名 / 产物名 / 给用户的模板提示
$targets = @{
    Windows = @{
        Preset = 'Windows Desktop'
        File   = "$Project.exe"
        Hint   = 'Windows 导出模板（windows_release_x86_64.exe / windows_debug_x86_64.exe）'
    }
    Linux = @{
        Preset = 'Linux/X11'
        File   = "$Project.x86_64"
        Hint   = 'Linux 导出模板（linux_release.x86_64 / linux_debug.x86_64）'
    }
    Android = @{
        Preset = 'Android'
        File   = "$Project.apk"
        Hint   = 'Android 导出模板（android_release.apk / android_debug.apk），并在编辑器设置里配置 Android SDK 与 JDK'
    }
}

$platforms = if ($Platform -eq 'All') { @('Windows', 'Linux', 'Android') } else { @($Platform) }
$exportFlag = if ($Configuration -eq 'release') { '--export-release' } else { '--export-debug' }
$suffix = if ($Configuration -eq 'release') { '' } else { '-debug' }

# Android 发行包必须签名。没传 release keystore 时退回本机的 debug.keystore，
# 产物可侧载测试，但不能用于应用商店；正式发布请显式传入自己的 keystore。
if ($platforms -contains 'Android' -and $Configuration -eq 'release') {
    if ([string]::IsNullOrWhiteSpace($AndroidKeystore)) {
        $fallback = Join-Path $env:USERPROFILE '.android/debug.keystore'
        if (Test-Path -LiteralPath $fallback) {
            $AndroidKeystore = $fallback
            $AndroidKeystoreUser = 'androiddebugkey'
            $AndroidKeystorePassword = 'android'
            Write-Warning '未提供 -AndroidKeystore，发行包将使用 debug.keystore 签名：可侧载测试，不能上架。'
        } else {
            throw '导出 Android 发行包需要 release keystore：请用 -AndroidKeystore / -AndroidKeystoreUser / -AndroidKeystorePassword 指定，或先用 -Configuration debug。'
        }
    }
    if (-not (Test-Path -LiteralPath $AndroidKeystore)) {
        throw "找不到 Android 密钥库：$AndroidKeystore"
    }
    if ([string]::IsNullOrWhiteSpace($AndroidKeystoreUser) -or [string]::IsNullOrWhiteSpace($AndroidKeystorePassword)) {
        throw '使用 -AndroidKeystore 时必须同时提供 -AndroidKeystoreUser 与 -AndroidKeystorePassword。'
    }
    $env:GODOT_ANDROID_KEYSTORE_RELEASE_PATH = (Resolve-Path -LiteralPath $AndroidKeystore).Path
    $env:GODOT_ANDROID_KEYSTORE_RELEASE_USER = $AndroidKeystoreUser
    $env:GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD = $AndroidKeystorePassword
}

function Invoke-Godot {
    param([string[]] $Arguments, [string] $Step)

    $output = & $godot @Arguments 2>&1 | Out-String
    $errors = @($output -split "`r?`n" | Where-Object { $_ -match '^\s*(SCRIPT ERROR|ERROR:|Parse Error)' })
    if ($errors.Count -gt 0) {
        Write-Host $output
        throw "$Step 失败：`n$($errors -join "`n")"
    }
    return $output
}

function Resolve-OutputPath {
    param([string] $TargetPlatform)

    $file = $targets[$TargetPlatform].File
    if ($suffix -ne '') {
        $file = [System.IO.Path]::GetFileNameWithoutExtension($file) + $suffix +
                [System.IO.Path]::GetExtension($file)
    }
    return Join-Path $buildDir $file
}

# 1. 导入资源，GDScript 会在该阶段被解析（自动加载单例可正确识别）
Write-Host "[1/3] 导入资源并解析项目：$Project ..." -ForegroundColor Cyan
Invoke-Godot -Step '资源导入' -Arguments @('--headless', '--path', $projectDir, '--import')

# 2. 短暂运行主场景，校验自动加载与场景脚本
Write-Host "[2/3] 运行主场景校验脚本 ..." -ForegroundColor Cyan
Invoke-Godot -Step '场景校验' -Arguments @('--headless', '--path', $projectDir, '--quit-after', '2')
Write-Host "资源与脚本检查通过。" -ForegroundColor Green

# 3. 按平台导出；没有 export_presets.cfg 时只做导入与检查
if (-not (Test-Path -LiteralPath $presets)) {
    Write-Host "[3/3] 未找到 export_presets.cfg，跳过导出（已完成资源导入与脚本校验）。" -ForegroundColor Yellow
    Write-Host "如需生成产物，请在 Godot 中先添加导出预设。" -ForegroundColor DarkGray
    exit 0
}

if (-not (Test-Path -LiteralPath $buildDir)) {
    New-Item -ItemType Directory -Path $buildDir -Force | Out-Null
}

$produced = @()
foreach ($targetPlatform in $platforms) {
    $presetName = $targets[$targetPlatform].Preset
    $output = Resolve-OutputPath -TargetPlatform $targetPlatform

    Write-Host "[3/3] 导出 $targetPlatform（$Configuration，预设：$presetName）..." -ForegroundColor Cyan
    $exportLog = Invoke-Godot -Step "导出 $targetPlatform" -Arguments @(
        '--headless', '--path', $projectDir, $exportFlag, $presetName, $output
    )
    if (-not (Test-Path -LiteralPath $output)) {
        Write-Host $exportLog
        throw "导出失败，未生成文件：$output。请确认已安装 $($targets[$targetPlatform].Hint)。"
    }
    $produced += $output
    Write-Host "导出完成：$output" -ForegroundColor Green
}

Write-Host "全部完成：" -ForegroundColor Green
$produced | ForEach-Object { Write-Host "  $_" -ForegroundColor Green }
