# Joins a --tour folder into one labelled picture.
param([string]$In, [string]$Out, [int]$Columns = 5, [int]$Width = 400, [string]$Filter = '*.png')
Add-Type -AssemblyName System.Drawing
$files = @(Get-ChildItem $In -Filter *.png | Where-Object { $_.Name -like $Filter } | Sort-Object Name)
$h = [int]($Width * 9 / 16); $rows = [math]::Ceiling($files.Count / $Columns)
$sheet = [Drawing.Bitmap]::new($Columns * $Width, $rows * ($h + 22)); $g = [Drawing.Graphics]::FromImage($sheet)
$g.InterpolationMode = 'HighQualityBicubic'; $font = [Drawing.Font]::new('Segoe UI', 10)
for ($i = 0; $i -lt $files.Count; $i++) {
    $img = [Drawing.Image]::FromFile($files[$i].FullName); $x = ($i % $Columns) * $Width; $y = [math]::Floor($i / $Columns) * ($h + 22)
    $g.DrawImage($img, $x, $y, $Width, $h); $g.DrawString($files[$i].BaseName, $font, [Drawing.Brushes]::White, $x + 4, $y + $h + 1); $img.Dispose()
}
$sheet.Save($Out); $g.Dispose(); $sheet.Dispose()
