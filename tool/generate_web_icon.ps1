$ErrorActionPreference = 'Stop'

Add-Type -AssemblyName System.Drawing

$root = Split-Path -Parent $PSScriptRoot
$sourcePath = Join-Path $root 'assets\icon.jpg'
$outputPath = Join-Path $root 'assets\web_icon.png'
$source = [System.Drawing.Image]::FromFile($sourcePath)

try {
    $iconSize = 1024
    $photoSize = 740
    $photoOffset = 142
    $photo = [System.Drawing.Bitmap]::new(
        $photoSize,
        $photoSize,
        [System.Drawing.Imaging.PixelFormat]::Format32bppArgb
    )

    try {
        $photoGraphics = [System.Drawing.Graphics]::FromImage($photo)
        try {
            $photoGraphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
            $photoGraphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
            $cropSize = [Math]::Min($source.Width, $source.Height)
            $cropX = [int][Math]::Floor(($source.Width - $cropSize) / 2)
            $cropY = [int][Math]::Floor(($source.Height - $cropSize) / 2)
            $sourceBounds = [System.Drawing.Rectangle]::new(
                $cropX,
                $cropY,
                $cropSize,
                $cropSize
            )
            $photoBounds = [System.Drawing.Rectangle]::new(
                0,
                0,
                $photoSize,
                $photoSize
            )
            $photoGraphics.DrawImage(
                $source,
                $photoBounds,
                $sourceBounds,
                [System.Drawing.GraphicsUnit]::Pixel
            )
        }
        finally {
            $photoGraphics.Dispose()
        }

        $canvas = [System.Drawing.Bitmap]::new(
            $iconSize,
            $iconSize,
            [System.Drawing.Imaging.PixelFormat]::Format32bppArgb
        )

        try {
            $graphics = [System.Drawing.Graphics]::FromImage($canvas)
            $goldBrush = [System.Drawing.SolidBrush]::new(
                [System.Drawing.Color]::FromArgb(245, 158, 11)
            )
            $photoBrush = [System.Drawing.TextureBrush]::new($photo)
            $photoBrush.TranslateTransform($photoOffset, $photoOffset)
            $circle = [System.Drawing.Drawing2D.GraphicsPath]::new()
            $outline = [System.Drawing.Pen]::new(
                [System.Drawing.Color]::FromArgb(255, 244, 214),
                5
            )

            try {
                $graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
                $graphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
                $graphics.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
                $graphics.Clear([System.Drawing.Color]::FromArgb(15, 23, 42))

                $outerCircle = [System.Drawing.Rectangle]::new(104, 104, 816, 816)
                $graphics.FillEllipse($goldBrush, $outerCircle)
                $circle.AddEllipse($photoOffset, $photoOffset, $photoSize, $photoSize)
                $graphics.FillPath($photoBrush, $circle)
                $graphics.DrawEllipse(
                    $outline,
                    $photoOffset,
                    $photoOffset,
                    $photoSize,
                    $photoSize
                )
                $canvas.Save(
                    $outputPath,
                    [System.Drawing.Imaging.ImageFormat]::Png
                )
            }
            finally {
                $outline.Dispose()
                $circle.Dispose()
                $photoBrush.Dispose()
                $goldBrush.Dispose()
                $graphics.Dispose()
            }
        }
        finally {
            $canvas.Dispose()
        }
    }
    finally {
        $photo.Dispose()
    }
}
finally {
    $source.Dispose()
}

Write-Output "Generated circular web icon: $outputPath"
