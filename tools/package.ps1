# Builds the installer and the portable zip into dist/. -SkipBuild reuses build/app.
param([switch]$SkipBuild)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\env.ps1"
$version = [regex]::Match((Get-Content "$Root\src\version.blood" -Raw), 'CURRENT[^"]*"([^"]+)"').Groups[1].Value
if (-not $version) { throw 'No version in src/version.blood' }
if (-not $SkipBuild) { & "$PSScriptRoot\build.ps1" }
$stage = "$Root\build\stage"; $dist = "$Root\dist"; $work = "$Root\build\package-data"
Remove-Item $stage, $work -Recurse -Force -ErrorAction Ignore
New-Item -ItemType Directory -Force "$stage\Bloodmilk\cache", "$stage\Bloodmilk\licenses", $dist | Out-Null

# Compile every shader once, so the first start is instant.
Remove-Item "$app\cache" -Recurse -Force -ErrorAction Ignore # it may hold old ones
$check = Start-Process "$app\Bloodmilk.exe" -ArgumentList '--check', '--data', "`"$work`"" -PassThru -Wait
if ($check.ExitCode) { throw "A shipped scene does not compile (exit $($check.ExitCode)). Run Bloodmilk.exe --check to see it." }

$to = "$stage\Bloodmilk"
Copy-Item "$app\Bloodmilk.exe" $to
Copy-Item "$app\assets", "$app\tools" $to -Recurse
# A clean PC lacks the Visual C++ runtime, which both programs need beside them.
# glslang.exe crashes with a runtime older than 14.40, so take the newest here.
$dirs = @(Get-ChildItem "${env:ProgramFiles(x86)}\Microsoft Visual Studio\*\*\VC\Redist\MSVC\*\x64\Microsoft.VC14*.CRT", "$env:ProgramFiles\Microsoft Visual Studio\*\*\VC\Redist\MSVC\*\x64\Microsoft.VC14*.CRT" -Directory -ErrorAction Ignore | ForEach-Object FullName) + "$env:SystemRoot\System32"
$crt = $dirs | Where-Object { Test-Path "$_\msvcp140.dll" } | Sort-Object { (Get-Item "$_\msvcp140.dll").VersionInfo.FileVersionRaw } | Select-Object -Last 1
if (-not $crt -or (Get-Item "$crt\msvcp140.dll").VersionInfo.FileVersionRaw -lt [version]'14.40') { throw 'Install the current Microsoft Visual C++ x64 redistributable first' }
foreach ($dll in 'vcruntime140.dll', 'vcruntime140_1.dll', 'msvcp140.dll') {
    $sig = Get-AuthenticodeSignature "$crt\$dll"
    if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch 'O=Microsoft Corporation') { throw "$dll is not signed by Microsoft" }
    Copy-Item "$crt\$dll" "$to\tools"
    if ($dll -ne 'msvcp140.dll') { Copy-Item "$crt\$dll" $to }
}
New-Item -ItemType Directory -Force "$app\cache" | Out-Null
Copy-Item "$work\cache\*.spv" "$to\cache"
Copy-Item "$work\cache\*.spv" "$app\cache"
Copy-Item "$Root\LICENSE" "$to\LICENSE.txt"
Copy-Item "$Root\docs\SCENES.md" "$to\Making scenes and transitions.md"
Copy-Item "$Root\packaging\licenses\*" "$to\licenses"
Copy-Item "$Root\.tools\blood\LICENSE" "$to\licenses\Blood.txt"
Copy-Item "$Root\.tools\blood\THIRD-PARTY-NOTICES.md" "$to\licenses\Blood third-party notices.md"
Copy-Item "$Root\.tools\webview2\LICENSE.txt" "$to\licenses\WebView2.txt"

# The staged copy must start with no compiling, and must be able to compile a new file.
$try = "$Root\build\package try"; Remove-Item $try -Recurse -Force -ErrorAction Ignore
$first = Start-Process "$to\Bloodmilk.exe" '--check', '--data', "`"$try`"" -PassThru -Wait
if ($first.ExitCode -or (Get-ChildItem "$try\cache" -Filter *.spv)) { throw 'The shipped shader cache is incomplete' }
New-Item -ItemType Directory -Force "$try\transitions" | Out-Null
Set-Content "$try\transitions\packaged.glsl" "// name: Packaged $(Get-Random)`nvec3 transition(vec2 uv, float t) { return mix(from(uv), to(uv), t); }"
$second = Start-Process "$to\Bloodmilk.exe" '--check', '--data', "`"$try`"" -PassThru -Wait
if ($second.ExitCode -or -not (Get-ChildItem "$try\cache" -Filter *.spv)) { throw 'The staged copy cannot compile a new shader' }

& "$Root\.tools\inno\ISCC.exe" /Q "/DVersion=$version" "/DStage=$to" "$Root\packaging\bloodmilk.iss"
if ($LASTEXITCODE) { throw 'The installer did not build' }

Set-Content "$to\portable.txt" 'This file makes Bloodmilk keep its settings in the data folder beside it.'
$zip = "$dist\Bloodmilk-$version-portable.zip"
Remove-Item $zip -ErrorAction Ignore
Compress-Archive "$to" $zip -CompressionLevel Optimal
Get-ChildItem $dist -File | Where-Object Name -like "Bloodmilk-$version-*" | ForEach-Object { '{0}  {1}  {2:n1} MB' -f (Get-FileHash $_).Hash.ToLower(), $_.Name, ($_.Length / 1MB) }
