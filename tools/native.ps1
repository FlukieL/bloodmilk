# Compiles native/src into native/lib/bloodmilk_native.lib. Only changed files
# are rebuilt. Blood limits C flags in package.blood, hence the separate step.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\env.ps1"
$obj = "$Root\build\obj"; $wv = "$Root\.tools\webview2\build\native"
New-Item -ItemType Directory -Force $obj, "$Root\native\lib" | Out-Null
$sdk = Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\Include" -Directory | Where-Object { Test-Path "$($_.FullName)\cppwinrt" } | Sort-Object { [version]$_.Name } | Select-Object -Last 1
$flags = '-c', '-std=c++17', '-O2', '-Wall', '-DUNICODE', '-D_CRT_SECURE_NO_WARNINGS', '-D_SILENCE_CLANG_COROUTINE_MESSAGE', '-fdelayed-template-parsing',
    '-I', "$Root\native\include", '-I', "$Root\.tools\vulkan\include", '-I', "$wv\include", '-I', "$($sdk.FullName)\cppwinrt"
$headers = (Get-ChildItem "$Root\native" -Recurse -Filter *.h | Measure-Object LastWriteTimeUtc -Maximum).Maximum
$sources = Get-ChildItem "$Root\native\src\*.cpp"
$stale = $sources | Where-Object { $o = "$obj\$($_.BaseName).obj"; -not (Test-Path $o) -or (Get-Item $o).LastWriteTimeUtc -lt $_.LastWriteTimeUtc -or (Get-Item $o).LastWriteTimeUtc -lt $headers }
$failed = $stale | ForEach-Object -ThrottleLimit 6 -Parallel {
    $out = & $env:BLOOD_CC @using:flags $_.FullName -o "$using:obj\$($_.BaseName).obj" 2>&1
    if ($LASTEXITCODE) { "$($_.Name)`n$($out -join "`n")" } elseif ($out) { Write-Host ($out -join "`n") }
}
if ($failed) { throw ($failed -join "`n") }
$lib = "$Root\native\lib\bloodmilk_native.lib"
if ($stale -or -not (Test-Path $lib)) {
    & "$Root\.tools\llvm\bin\llvm-lib.exe" /nologo "/out:$lib" @($sources | ForEach-Object { "$obj\$($_.BaseName).obj" }) "$wv\x64\WebView2LoaderStatic.lib"
    if ($LASTEXITCODE) { throw 'llvm-lib failed' }
}
Write-Host "native: $(@($stale).Count) file(s) compiled"
