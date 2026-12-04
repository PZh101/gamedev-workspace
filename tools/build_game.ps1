#Requires -Version 7.0

<#
.SYNOPSIS
无头构建：导入资源 -> 运行主场景校验 -> 导出 Windows 发行版（若配置了导出预设）。

.EXAMPLE
./build_game.ps1
./build_game.ps1 -Project AdventureGame -EngineVersion 4.2.2-stable

.NOTES
Godot 4.2.2 无头模式即使成功也可能返回退出码 1，因此以输出中的 ERROR 为准。
#>
param(
    [string] $Project = 'AdventureGame',
    [string] $EngineVersion = '4.2.2-stable'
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

# 1. 导入资源，GDScript 会在该阶段被解析（自动加载单例可正确识别）
Write-Host "[1/3] 导入资源并解析项目：$Project ..." -ForegroundColor Cyan
Invoke-Godot -Step '资源导入' -Arguments @('--headless', '--path', $projectDir, '--import')

# 2. 短暂运行主场景，校验自动加载与场景脚本
Write-Host "[2/3] 运行主场景校验脚本 ..." -ForegroundColor Cyan
Invoke-Godot -Step '场景校验' -Arguments @('--headless', '--path', $projectDir, '--quit-after', '2')
Write-Host "资源与脚本检查通过。" -ForegroundColor Green

# 3. 若存在导出预设则导出；否则只完成导入与检查
if (Test-Path -LiteralPath $presets) {
    Write-Host "[3/3] 导出 Windows 发行版 ..." -ForegroundColor Cyan
    if (-not (Test-Path -LiteralPath $buildDir)) {
        New-Item -ItemType Directory -Path $buildDir -Force | Out-Null
    }
    $output = Join-Path $buildDir "$Project.exe"
    $exportLog = Invoke-Godot -Step '导出' -Arguments @('--headless', '--path', $projectDir, '--export-release', 'Windows Desktop', $output)
    if (-not (Test-Path -LiteralPath $output)) {
        Write-Host $exportLog
        throw "导出失败，未生成文件：$output。请确认已安装 Windows 导出模板。"
    }
    Write-Host "导出完成：$output" -ForegroundColor Green
} else {
    Write-Host "[3/3] 未找到 export_presets.cfg，跳过导出（已完成资源导入与脚本校验）。" -ForegroundColor Yellow
    Write-Host "如需生成 exe，请在 Godot 中先添加 Windows Desktop 导出预设。" -ForegroundColor DarkGray
}
