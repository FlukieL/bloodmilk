# Puts the project's own toolchain on PATH for this process only.
$Root = Split-Path $PSScriptRoot
$env:BLOOD_CC = "$Root\.tools\llvm\bin\clang.exe"
$env:PATH = "$Root\.tools\blood\bin;$Root\.tools\llvm\bin;$Root\.tools\glslang\bin;$env:PATH"
