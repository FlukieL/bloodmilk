# Builds Bloodmilk into build/app, ready to run. -Dev skips optimisation.
param([switch]$Dev)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\env.ps1"
& "$PSScriptRoot\native.ps1"
$app = "$Root\build\app"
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
$global:LASTEXITCODE = 0
Write-Host "built $app\Bloodmilk.exe"
