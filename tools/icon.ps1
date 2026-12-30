# Draws packaging/bloodmilk.ico. Only needed when the icon changes.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$root = Split-Path $PSScriptRoot
function Get-Picture([int]$n) {
    $b = [Drawing.Bitmap]::new($n, $n); $g = [Drawing.Graphics]::FromImage($b); $g.SmoothingMode = 'AntiAlias'; $g.ScaleTransform($n / 256, $n / 256)
    $back = [Drawing.Drawing2D.GraphicsPath]::new(); $r = 104
    $back.AddArc(4, 4, $r, $r, 180, 90); $back.AddArc(252 - $r, 4, $r, $r, 270, 90); $back.AddArc(252 - $r, 252 - $r, $r, $r, 0, 90); $back.AddArc(4, 252 - $r, $r, $r, 90, 90); $back.CloseFigure()
    $g.FillPath([Drawing.SolidBrush]::new([Drawing.Color]::FromArgb(28, 10, 16)), $back)
    $drop = [Drawing.Drawing2D.GraphicsPath]::new()
    $drop.AddBezier(128, 24, 150, 74, 200, 112, 200, 160); $drop.AddBezier(200, 160, 200, 204, 168, 232, 128, 232)
    $drop.AddBezier(128, 232, 88, 232, 56, 204, 56, 160); $drop.AddBezier(56, 160, 56, 112, 106, 74, 128, 24); $drop.CloseFigure()
    $g.FillPath([Drawing.Drawing2D.LinearGradientBrush]::new([Drawing.Point]::new(0, 20), [Drawing.Point]::new(0, 236), [Drawing.Color]::FromArgb(255, 92, 88), [Drawing.Color]::FromArgb(168, 8, 40)), $drop)
    $g.SetClip($drop)
    $milk = [Drawing.Drawing2D.GraphicsPath]::new() # the milk is a sound wave
    $milk.AddBezier(40, 172, 72, 130, 92, 130, 118, 168); $milk.AddBezier(118, 168, 144, 206, 168, 206, 216, 150); $milk.AddLine(216, 250, 40, 250); $milk.CloseFigure()
    $g.FillPath([Drawing.SolidBrush]::new([Drawing.Color]::FromArgb(255, 244, 230)), $milk); $g.Dispose()
    $m = [IO.MemoryStream]::new(); $b.Save($m, [Drawing.Imaging.ImageFormat]::Png); $b.Dispose(); , $m.ToArray()
}
$sizes = 16, 24, 32, 48, 64, 128, 256
$pics = $sizes | ForEach-Object { , (Get-Picture $_) }
$w = [IO.BinaryWriter]::new([IO.File]::Create("$root\packaging\bloodmilk.ico"))
$w.Write([uint16]0); $w.Write([uint16]1); $w.Write([uint16]$sizes.Count); $at = 6 + 16 * $sizes.Count
for ($i = 0; $i -lt $sizes.Count; $i++) {
    $s = [byte]($sizes[$i] % 256); $w.Write($s); $w.Write($s); $w.Write([uint16]0); $w.Write([uint16]1); $w.Write([uint16]32); $w.Write([uint32]$pics[$i].Length); $w.Write([uint32]$at); $at += $pics[$i].Length
}
$pics | ForEach-Object { $w.Write([byte[]]$_) }; $w.Dispose()
[IO.File]::WriteAllBytes("$root\build\icon.png", $pics[-1])
