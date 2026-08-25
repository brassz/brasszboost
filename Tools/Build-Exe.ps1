# Compila BrasszBoost.exe (um arquivo, dois cliques, UAC do Windows).
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$src = Join-Path $root "src"
$dist = Join-Path $root "dist"
New-Item -ItemType Directory -Path $dist -Force | Out-Null

$csc = Join-Path $env:WINDIR "Microsoft.NET\Framework64\v4.0.30319\csc.exe"
if (-not (Test-Path $csc)) {
    throw "csc.exe nao encontrado. Precisa do .NET Framework 4 (x64)."
}

Add-Type -AssemblyName System.Drawing

$assets = Join-Path $root "assets"
New-Item -ItemType Directory -Path $assets -Force | Out-Null
$logoPng = Join-Path $assets "logo.png"
$logoJpg = Join-Path $assets "logo.jpg"
$logoIcoFile = Join-Path $assets "logo.ico"

function New-BrandBitmap([int]$Size) {
    $bmp = New-Object System.Drawing.Bitmap $Size, $Size
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.Clear([System.Drawing.Color]::FromArgb(255, 5, 5, 5))
    $lime = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 200, 255, 0))
    $pad = [Math]::Max(2, [int]($Size * 0.08))
    $g.FillEllipse($lime, $pad, $pad, $Size - (2 * $pad), $Size - (2 * $pad))
    $fs = [Math]::Max(10, [int]($Size * 0.42))
    $font = New-Object System.Drawing.Font("Segoe UI", $fs, [System.Drawing.FontStyle]::Bold)
    $sf = New-Object System.Drawing.StringFormat
    $sf.Alignment = [System.Drawing.StringAlignment]::Center
    $sf.LineAlignment = [System.Drawing.StringAlignment]::Center
    $ink = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 5, 5, 5))
    $g.DrawString("B", $font, $ink, (New-Object System.Drawing.RectangleF 0, 2, $Size, $Size), $sf)
    $font.Dispose(); $lime.Dispose(); $ink.Dispose(); $g.Dispose()
    return $bmp
}

if (-not (Test-Path $logoPng) -and -not (Test-Path $logoJpg) -and -not (Test-Path $logoIcoFile)) {
    $ph = New-BrandBitmap 256
    $ph.Save($logoPng, [System.Drawing.Imaging.ImageFormat]::Png)
    $ph.Dispose()
    Write-Host "Placeholder criado em assets\logo.png - troque pela logo oficial."
}

$icoPath = Join-Path $src "app.ico"
$canvas = New-Object System.Drawing.Bitmap 64, 64
$cg = [System.Drawing.Graphics]::FromImage($canvas)
$cg.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$cg.Clear([System.Drawing.Color]::FromArgb(255, 5, 5, 5))
$srcLogo = $null
if (Test-Path $logoPng) { $srcLogo = $logoPng }
elseif (Test-Path $logoJpg) { $srcLogo = $logoJpg }
if ($srcLogo) {
    $img = [System.Drawing.Image]::FromFile($srcLogo)
    $cg.DrawImage($img, 2, 2, 60, 60)
    $img.Dispose()
} else {
    $mark = New-BrandBitmap 64
    $cg.DrawImage($mark, 0, 0, 64, 64)
    $mark.Dispose()
}
$cg.Dispose()
$h = $canvas.GetHicon()
$icon = [System.Drawing.Icon]::FromHandle($h)
$fs = [System.IO.File]::Create($icoPath)
$icon.Save($fs)
$fs.Close()
$canvas.Dispose()

$out = Join-Path $dist "BrasszBoost.exe"
$manifest = Join-Path $src "app.manifest"
$cs = Join-Path $src "Launcher.cs"

$ps1 = Join-Path $root "BrasszBoost.ps1"
$tweaks = Join-Path $root "Modules\Tweaks.ps1"
$helper = Join-Path $root "Modules\Helper.ps1"
$license = Join-Path $root "Modules\License.ps1"
$supabase = Join-Path $root "Modules\Supabase.ps1"
$pub = Join-Path $root "Modules\license-public.xml"

$compile = @(
    "/nologo",
    "/optimize+",
    "/target:winexe",
    "/platform:x64",
    "/win32manifest:$manifest",
    "/win32icon:$icoPath",
    "/out:$out",
    "/resource:$ps1,payload.BrasszBoost.ps1",
    "/resource:$tweaks,payload.Tweaks.ps1",
    "/resource:$helper,payload.Helper.ps1",
    "/resource:$license,payload.License.ps1",
    "/resource:$supabase,payload.Supabase.ps1",
    "/resource:$pub,payload.license-public.xml"
)
if (Test-Path $logoPng) { $compile += "/resource:$logoPng,payload.logo.png" }
if (Test-Path $logoJpg) { $compile += "/resource:$logoJpg,payload.logo.jpg" }
if (Test-Path $logoIcoFile) { $compile += "/resource:$logoIcoFile,payload.logo.ico" }
$compile += $cs

& $csc $compile
if ($LASTEXITCODE -ne 0) { throw "Falha ao compilar o EXE." }

$item = Get-Item $out
$priv = Join-Path $root "Tools\private.xml"
if (Test-Path $priv) {
    Copy-Item $priv (Join-Path $dist "private.xml") -Force
    Write-Host "private.xml copiado para dist (so nesta maquina). O ZIP de release NAO leva isso."
}
Write-Host "OK  $($item.FullName)"
Write-Host "Tam $($item.Length) bytes"
Write-Host "Dois cliques no EXE. O Windows pede admin. Quem recebe precisa da key."
