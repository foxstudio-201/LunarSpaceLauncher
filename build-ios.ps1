$ErrorActionPreference = 'Stop'
Push-Location $PSScriptRoot
try {
    $env:IPHONEOS_DEPLOYMENT_TARGET = '16.0'
    cargo build --release --locked --target aarch64-apple-ios
    if ($LASTEXITCODE) { throw 'Rust build failed' }

    $icons = New-Item -ItemType Directory -Force -Path 'build/icons'
    Add-Type -AssemblyName System.Drawing
    $source = [Drawing.Image]::FromFile((Resolve-Path 'assets/xyostudio.png').Path)
    try {
        foreach ($scale in 2,3) {
            $size = 60 * $scale
            $icon = [Drawing.Bitmap]::new($size,$size,[Drawing.Imaging.PixelFormat]::Format24bppRgb)
            $graphics = [Drawing.Graphics]::FromImage($icon)
            try {
                $graphics.InterpolationMode = [Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
                $graphics.Clear([Drawing.Color]::Black)
                $graphics.DrawImage($source,0,0,$size,$size)
                $icon.Save((Join-Path $icons.FullName "AppIcon60@${scale}x.png"),[Drawing.Imaging.ImageFormat]::Png)
            } finally { $graphics.Dispose(); $icon.Dispose() }
        }
    } finally { $source.Dispose() }

    wsl -d Ubuntu-24.04 -- bash -l ios/package.sh
    if ($LASTEXITCODE) { throw 'iOS packaging failed' }
} finally { Pop-Location }
