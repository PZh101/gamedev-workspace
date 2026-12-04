#Requires -Version 7.0

<#
.SYNOPSIS
启动指定 Godot 项目。

.EXAMPLE
./run_game.ps1
./run_game.ps1 -Project AdventureGame -EngineVersion 4.2.2-stable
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

$godot = Get-ChildItem -LiteralPath $engineDir -Filter 'Godot_*_win64.exe' -File -ErrorAction SilentlyContinue |
    Select-Object -First 1 -ExpandProperty FullName
if (-not $godot) {
    throw "找不到 Godot 可执行文件（$engineDir）。请检查 -EngineVersion 是否正确。"
}

$projectFile = Join-Path $projectDir 'project.godot'
if (-not (Test-Path -LiteralPath $projectFile)) {
    throw "找不到 Godot 项目：$projectFile"
}

Write-Host "正在启动 $Project ..." -ForegroundColor Cyan
Write-Host "引擎目录：$engineDir" -ForegroundColor DarkGray
Write-Host "项目目录：$projectDir" -ForegroundColor DarkGray

& $godot --path $projectDir
$code = $LASTEXITCODE
if ($code -ne 0) {
    Write-Warning "Godot 退出码：$code"
}
exit $code
