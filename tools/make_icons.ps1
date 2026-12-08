#Requires -Version 5.1

<#
.SYNOPSIS
生成 HighwayDrive 的桌面图标与 Android 启动图标（纯 System.Drawing，无需外部素材）。

.OUTPUTS
projects/<Project>/assets/icons/
  icon_512.png        桌面/项目图标
  icon_192.png        Android 传统启动图标
  icon_fg_432.png     Android 自适应图标前景（透明底）
  icon_bg_432.png     Android 自适应图标背景

.EXAMPLE
./tools/make_icons.ps1
./tools/make_icons.ps1 -ProjectDir projects/HighwayDrive
#>
param(
    [string] $ProjectDir = (Join-Path (Split-Path -Parent $PSScriptRoot) 'projects/HighwayDrive')
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$outDir = Join-Path $ProjectDir 'assets/icons'
New-Item -ItemType Directory -Force -Path $outDir | Out-Null

$navyTop = [System.Drawing.Color]::FromArgb(255, 16, 26, 51)
$navyBottom = [System.Drawing.Color]::FromArgb(255, 30, 58, 95)
$roadColor = [System.Drawing.Color]::FromArgb(255, 74, 85, 104)
$roadEdge = [System.Drawing.Color]::FromArgb(255, 36, 44, 58)
$lineColor = [System.Drawing.Color]::FromArgb(255, 255, 209, 102)
$sunColor = [System.Drawing.Color]::FromArgb(255, 255, 176, 92)

function Add-RoundedRect {
    param(
        [System.Drawing.Drawing2D.GraphicsPath] $Path,
        [float] $X, [float] $Y, [float] $W, [float] $H, [float] $R
    )
    $d = $R * 2
    $Path.AddArc($X, $Y, $d, $d, 180, 90)
    $Path.AddArc($X + $W - $d, $Y, $d, $d, 270, 90)
    $Path.AddArc($X + $W - $d, $Y + $H - $d, $d, $d, 0, 90)
    $Path.AddArc($X, $Y + $H - $d, $d, $d, 90, 90)
    $Path.CloseFigure()
}

function New-Canvas {
    param([int] $Size, [bool] $Transparent)
    $bmp = New-Object System.Drawing.Bitmap($Size, $Size, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    if ($Transparent) {
        $g.Clear([System.Drawing.Color]::Transparent)
    }
    else {
        $g.Clear($navyTop)
        $rect = New-Object System.Drawing.Rectangle(0, 0, $Size, $Size)
        $brush = New-Object System.Drawing.Drawing2D.LinearGradientBrush($rect, $navyTop, $navyBottom, 90.0)
        $path = New-Object System.Drawing.Drawing2D.GraphicsPath
        Add-RoundedRect -Path $path -X 0 -Y 0 -W $Size -H $Size -R ($Size * 0.19)
        $g.FillPath($brush, $path)
        $brush.Dispose()
        $path.Dispose()
    }
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    return @{ Bitmap = $bmp; Graphics = $g }
}

# 在 512 坐标系里画图案，再按目标尺寸整体缩放。
function Draw-Emblem {
    param([System.Drawing.Graphics] $G, [float] $Scale, [float] $Offset)
    $state = $G.Save()
    $G.TranslateTransform($Offset, $Offset)
    $G.ScaleTransform($Scale, $Scale)

    # 地平线以下的路面
    $road = New-Object System.Drawing.Drawing2D.GraphicsPath
    $road.AddPolygon([System.Drawing.PointF[]]@(
        (New-Object System.Drawing.PointF(64, 512)),
        (New-Object System.Drawing.PointF(448, 512)),
        (New-Object System.Drawing.PointF(300, 286)),
        (New-Object System.Drawing.PointF(212, 286))
    ))
    $roadBrush = New-Object System.Drawing.SolidBrush($roadColor)
    $G.FillPath($roadBrush, $road)
    $roadBrush.Dispose()

    # 路缘
    $edgePen = New-Object System.Drawing.Pen($roadEdge, 10)
    $G.DrawPolygon($edgePen, [System.Drawing.PointF[]]@(
        (New-Object System.Drawing.PointF(64, 512)),
        (New-Object System.Drawing.PointF(212, 286))
    ))
    $G.DrawPolygon($edgePen, [System.Drawing.PointF[]]@(
        (New-Object System.Drawing.PointF(448, 512)),
        (New-Object System.Drawing.PointF(300, 286))
    ))
    $edgePen.Dispose()
    $road.Dispose()

    # 落日
    $sunBrush = New-Object System.Drawing.SolidBrush($sunColor)
    $G.FillEllipse($sunBrush, 186, 128, 140, 140)
    $sunBrush.Dispose()

    # 远处的地平线
    $horizonPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(220, 255, 209, 102), 8)
    $G.DrawLine($horizonPen, 70, 284, 442, 284)
    $horizonPen.Dispose()

    # 中央虚线：越近越宽
    $lineBrush = New-Object System.Drawing.SolidBrush($lineColor)
    $dashes = @(
        @{ Y = 300; H = 30; W = 9 },
        @{ Y = 352; H = 40; W = 12 },
        @{ Y = 418; H = 52; W = 16 },
        @{ Y = 496; H = 62; W = 22 }
    )
    foreach ($d in $dashes) {
        $half = $d.W / 2.0
        $G.FillRectangle($lineBrush, 256 - $half, $d.Y, $d.W, $d.H)
    }
    $lineBrush.Dispose()

    $G.Restore($state)
}

function Save-Icon {
    param([string] $Path, [int] $Size, [bool] $Transparent, [bool] $Emblem)
    $canvas = New-Canvas -Size $Size -Transparent $Transparent
    try {
        if ($Emblem) {
            # 自适应前景把图案收进中间 66% 安全区
            if ($Transparent) {
                Draw-Emblem -G $canvas.Graphics -Scale ($Size * 0.66 / 512.0) -Offset ($Size * 0.17)
            }
            else {
                Draw-Emblem -G $canvas.Graphics -Scale ($Size / 512.0) -Offset 0
            }
        }
        $canvas.Bitmap.Save($Path, [System.Drawing.Imaging.ImageFormat]::Png)
    }
    finally {
        $canvas.Graphics.Dispose()
        $canvas.Bitmap.Dispose()
    }
    Write-Host "WROTE $Path"
}

Save-Icon -Path (Join-Path $outDir 'icon_512.png') -Size 512 -Transparent $false -Emblem $true
Save-Icon -Path (Join-Path $outDir 'icon_192.png') -Size 192 -Transparent $false -Emblem $true
Save-Icon -Path (Join-Path $outDir 'icon_fg_432.png') -Size 432 -Transparent $true -Emblem $true
Save-Icon -Path (Join-Path $outDir 'icon_bg_432.png') -Size 432 -Transparent $false -Emblem $false

Write-Host "图标已生成：$outDir" -ForegroundColor Green
