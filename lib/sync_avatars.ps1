Add-Type -AssemblyName System.Drawing

$root = Split-Path -Parent $PSScriptRoot
$dir = Join-Path $root ".data\avatars"
$cacheDir = Join-Path $dir ".cache"

if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }
if (-not (Test-Path $cacheDir)) { New-Item -ItemType Directory -Path $cacheDir | Out-Null }

$files = Get-ChildItem -Path $dir -File | Where-Object { $_.Extension -match '^\.(png|jpg|jpeg|bmp|tga|dds)$' } | Sort-Object Name
$entries = @()
$usedCache = @{}

foreach ($f in $files) {
    $safeBase = ($f.BaseName -replace '[^A-Za-z0-9._-]', '_')
    if ([string]::IsNullOrEmpty($safeBase)) { $safeBase = 'img' }
    $cacheName = "$safeBase.png"
    $n = 1
    while ($usedCache.ContainsKey($cacheName.ToLower())) {
        $cacheName = "${safeBase}_${n}.png"
        $n++
    }
    $usedCache[$cacheName.ToLower()] = $true
    $outPath = Join-Path $cacheDir $cacheName

    $cached = $false
    try {
        $src = [System.Drawing.Image]::FromFile($f.FullName)
        $side = [Math]::Min($src.Width, $src.Height)
        $sx = [int][Math]::Floor(($src.Width - $side) / 2)
        $sy = [int][Math]::Floor(($src.Height - $side) / 2)
        $bmp = New-Object System.Drawing.Bitmap 128, 128
        $g = [System.Drawing.Graphics]::FromImage($bmp)
        $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
        $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
        $g.DrawImage(
            $src,
            (New-Object System.Drawing.Rectangle 0, 0, 128, 128),
            (New-Object System.Drawing.Rectangle $sx, $sy, $side, $side),
            [System.Drawing.GraphicsUnit]::Pixel
        )
        $bmp.Save($outPath, [System.Drawing.Imaging.ImageFormat]::Png)
        $g.Dispose(); $bmp.Dispose(); $src.Dispose()
        $cached = $true
    } catch {
        $cached = $false
    }

    $escapedFile = $f.Name.Replace('\', '\\').Replace('"', '\"')
    if ($cached) {
        $entries += "    { file = `"$escapedFile`", cache = `"$cacheName`", w = 128, h = 128 },"
    } else {
        $entries += "    { file = `"$escapedFile`" },"
    }
}

Get-ChildItem -Path $cacheDir -File | Where-Object { -not $usedCache.ContainsKey($_.Name.ToLower()) } | Remove-Item -Force

$lua = "{`r`n" + ($entries -join "`r`n") + "`r`n}`r`n"
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText((Join-Path $dir "index.lua"), $lua, $utf8NoBom)

Write-Host "Synced $($files.Count) avatar(s) into .data/avatars/index.lua! Reload Direct Messages in-game."
