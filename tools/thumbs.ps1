# Makes the small scene pictures the control panel shows, from a --tour folder.
#   build\app\Bloodmilk.exe --tour build\shots --data build\testdata
#   tools\thumbs.ps1 -In build\shots
# Second layer visuals need a dark scene behind them, so photograph those by hand and add -Only '^layer_'.
param([string]$In = "$PSScriptRoot\..\build\shots", [string]$Only = '^(?!layer_|event_)')
Add-Type -AssemblyName System.Drawing
$out = "$PSScriptRoot\..\assets\ui\thumbs"; New-Item -ItemType Directory -Force $out | Out-Null
$jpeg = [Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object MimeType -eq 'image/jpeg'
$opt = [Drawing.Imaging.EncoderParameters]::new(1); $opt.Param[0] = [Drawing.Imaging.EncoderParameter]::new([Drawing.Imaging.Encoder]::Quality, [long]82)
Get-ChildItem "$PSScriptRoot\..\assets\scenes\*.glsl" | Where-Object Name -match $Only | ForEach-Object {
    $png = Join-Path (Resolve-Path $In) "$($_.BaseName).png"
    if (-not (Test-Path $png)) { Write-Warning "no picture of $($_.BaseName)"; return }
    $img = [Drawing.Image]::FromFile($png); $small = [Drawing.Bitmap]::new(144, 80); $g = [Drawing.Graphics]::FromImage($small)
    $g.InterpolationMode = 'HighQualityBicubic'; $g.DrawImage($img, 0, 0, 144, 81)
    $small.Save((Join-Path (Resolve-Path $out) "$($_.BaseName).jpg"), $jpeg, $opt); $g.Dispose(); $small.Dispose(); $img.Dispose()
}
