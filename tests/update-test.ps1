# Updates a running portable copy, checks a broken update changes nothing, and
# runs the installer the way a self-update does. Needs tools/package.ps1 first.
# Everything stays in build/update-test, and the installer entry is removed again.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot; $t = "$root\build\update-test"; $fail = 0
$version = [regex]::Match((Get-Content "$root\src\version.blood" -Raw), 'CURRENT[^"]*"([^"]+)"').Groups[1].Value
$zip = "$root\dist\Bloodmilk-$version-portable.zip"; $setup = "$root\dist\Bloodmilk-$version-setup.exe"
function Test-That($Name, $Good) { "$(if ($Good) { 'pass' } else { 'FAIL'; $script:fail++ })  $Name" }
function Get-Mine($Dir) { Get-Process Bloodmilk -ErrorAction Ignore | Where-Object { $_.Path -and $_.Path.StartsWith($Dir) } }
function Wait-For($Test, $Seconds = 15) { for ($try = 0; $try -lt $Seconds * 5; $try++) { if (& $Test) { return $true }; Start-Sleep -Milliseconds 200 }; $false }
Remove-Item $t -Recurse -Force -ErrorAction Ignore
New-Item -ItemType Directory -Force "$t\new" | Out-Null
& "$env:SystemRoot\System32\tar.exe" -xf $zip -C $t; & "$env:SystemRoot\System32\tar.exe" -xf $zip -C "$t\new"
$p = "$t\Bloodmilk"; New-Item -ItemType Directory -Force "$p\data\scenes" | Out-Null
'{"updates":{"check":false},"audio":{"main":{"on":false}}}' | Set-Content "$p\data\settings.json"
'mine' | Set-Content "$p\data\scenes\keep.txt"
'new file' | Set-Content "$t\new\Bloodmilk\assets\added.txt"
'// changed' | Add-Content "$t\new\Bloodmilk\assets\transitions\fade.glsl"
Compress-Archive "$t\new\Bloodmilk" "$t\update.zip"
'not a zip' | Set-Content "$t\broken.zip"

$bad = Start-Process "$p\Bloodmilk.exe" '--apply-update', "`"$t\broken.zip`"" -PassThru
Start-Sleep 4
Test-That 'a broken update changes nothing and the app stays open' (-not $bad.HasExited -and (Get-FileHash "$p\Bloodmilk.exe").Hash -eq (Get-FileHash "$t\new\Bloodmilk\Bloodmilk.exe").Hash -and -not (Test-Path "$p\assets\added.txt"))
Stop-Process -Id $bad.Id; $bad.WaitForExit()

$old = Start-Process "$p\Bloodmilk.exe" '--apply-update', "`"$t\update.zip`"" -PassThru
Test-That 'the old version closes' $old.WaitForExit(20000)
Test-That 'the new version starts' (Wait-For { Get-Mine $p })
Test-That 'files were replaced' ((Test-Path "$p\assets\added.txt") -and (Get-Content "$p\assets\transitions\fade.glsl" -Raw) -match '// changed')
Test-That 'the user''s files are kept' ((Get-Content "$p\data\scenes\keep.txt") -eq 'mine')
Start-Sleep 2; Get-Mine $p | Stop-Process; Start-Sleep 1
Start-Process "$p\Bloodmilk.exe" '--check' -Wait
Test-That 'old files are cleaned up' (-not (Get-ChildItem $p -Recurse -Filter *.bm-old))

$key = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\{6B1F0C52-7D0B-4D53-9E0F-3D8C1B7A40E1}_is1'
if (Test-Path $key) { 'skip  installer update: Bloodmilk is installed on this PC' } else {
    $i = "$t\installed"
    Start-Process $setup '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', '/NOICONS', "/DIR=`"$i`"" -Wait
    New-Item -ItemType Directory -Force "$i\data" | Out-Null; '' | Set-Content "$i\portable.txt" # keeps this copy away from the real settings
    Copy-Item "$p\data\settings.json" "$i\data"
    $run = Start-Process "$i\Bloodmilk.exe" -PassThru; Start-Sleep 2
    $s = Start-Process $setup '/SILENT', '/NORESTART', '/RELAUNCH=1' -PassThru
    Test-That 'the installer updates over a running copy' ($s.WaitForExit(60000) -and $s.ExitCode -eq 0)
    Test-That 'and starts it again' (Wait-For { Get-Mine $i | Where-Object Id -ne $run.Id })
    Get-Mine $i | Stop-Process; Start-Sleep 1
    Start-Process "$i\unins000.exe" '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART' -Wait
    Test-That 'uninstall removes its entry' (Wait-For { -not (Test-Path $key) })
}
if ($fail) { "$fail failed"; exit 1 } else { 'all passed' }
