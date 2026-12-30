# Puts the project's own toolchain on PATH for this process only.
$Root = Split-Path $PSScriptRoot
# Where builds go. Set BLOODMILK_APP to build beside a copy that is running.
$App = $env:BLOODMILK_APP ? $env:BLOODMILK_APP : "$Root\build\app"
$env:BLOOD_CC = "$Root\.tools\llvm\bin\clang.exe"
$env:PATH = "$Root\.tools\blood\bin;$Root\.tools\llvm\bin;$Root\.tools\glslang\bin;$env:PATH"
