# Builds Bloodmilk into build/app, ready to run. -Dev skips optimisation.
param([switch]$Dev)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\env.ps1"
& "$PSScriptRoot\native.ps1"
New-Item -ItemType Directory -Force $app, "$app\tools" | Out-Null
Push-Location $Root
try {
    $mode = if ($Dev) { , '--dev' } else { @() }
    & blood build @mode -o "$app\Bloodmilk.exe"
    if ($LASTEXITCODE) { throw 'blood build failed' }
} finally { Pop-Location }
robocopy "$Root\assets" "$app\assets" /MIR /NJH /NJS /NP /NFL /NDL | Out-Null
if ($LASTEXITCODE -ge 8) { throw 'copying assets failed' }
Copy-Item "$Root\.tools\glslang\bin\glslang.exe" "$app\tools\glslang.exe" -Force
# Compile the shaders now, so that the first start does not have to.
$made = "$Root\build\shader-data"
$check = Start-Process "$app\Bloodmilk.exe" '--check', '--data', "`"$made`"" -PassThru -Wait
if ($check.ExitCode) { Write-Warning 'A scene does not compile. Run Bloodmilk.exe --check --data build/shader-data to see it.' }
New-Item -ItemType Directory -Force "$app\cache" | Out-Null
Copy-Item "$made\cache\*.spv" "$app\cache"
$global:LASTEXITCODE = 0
Write-Host "built $app\Bloodmilk.exe"
