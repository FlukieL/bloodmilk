# Downloads the pinned build tools into .tools and checks each against its SHA-256.
# Safe to run again: finished parts are skipped. Nothing outside .tools is changed.
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$root = Split-Path $PSScriptRoot; $tools = "$root\.tools"; $dl = "$tools\dl"
New-Item -ItemType Directory -Force $dl | Out-Null
$tar = "$env:SystemRoot\System32\tar.exe"

function Get-Checked([string]$Url, [string]$File, [string]$Sha) {
    if (-not (Test-Path $File) -or (Get-FileHash $File).Hash -ne $Sha) {
        Write-Host "downloading $(Split-Path $File -Leaf)"
        New-Item -ItemType Directory -Force (Split-Path $File) | Out-Null
        Invoke-WebRequest $Url -OutFile $File
        if ((Get-FileHash $File).Hash -ne $Sha) { Remove-Item $File; throw "$Url does not match its expected SHA-256" }
    }
}
function Expand-Tool([string]$File, [string]$To, [string]$Probe, [string[]]$More = @()) {
    if (Test-Path "$To\$Probe") { return }
    New-Item -ItemType Directory -Force $To | Out-Null
    & $tar -xf $File -C $To @More
    if ($LASTEXITCODE -or -not (Test-Path "$To\$Probe")) { throw "Could not unpack $File" }
}

$blood = "$dl\blood-0.0.28-windows-x86_64.zip"
Get-Checked 'https://github.com/anomalyco/blood/releases/download/v0.0.28/blood-0.0.28-windows-x86_64.zip' $blood '096ab95093b94792736121437f43f5eed7a240d14030196c126db79dd1f6aa0b'
if (-not (Test-Path "$tools\blood\bin\blood.exe")) {
    $new = "$tools\blood-new"
    New-Item -ItemType Directory -Force $new | Out-Null
    & $tar -xf $blood -C $new
    $exe = Get-ChildItem $new -Recurse -Filter blood.exe | Select-Object -First 1
    if (-not $exe) { throw 'Could not unpack Blood' }
    Move-Item $exe.Directory.Parent.FullName "$tools\blood"
    if (Test-Path $new) { Remove-Item $new -Recurse -Force }
}

if (-not (Test-Path "$tools\llvm\bin\clang.exe")) {
    $llvm = "$dl\clang+llvm-23.1.7-x86_64-pc-windows-msvc.tar.xz"
    Get-Checked 'https://github.com/llvm/llvm-project/releases/download/llvmorg-23.1.7/clang%2Bllvm-23.1.7-x86_64-pc-windows-msvc.tar.xz' $llvm '3e54d03209f260e806a303304766ce1c8451b931f846fbfb94938416c632eac0'
    $want = @('clang', 'clang++', 'clang-cl', 'lld-link', 'lld', 'llvm-ar', 'llvm-lib', 'llvm-rc', 'llvm-mt' | ForEach-Object { "*/bin/$_.exe" }) + '*/lib/clang/*'
    Expand-Tool $llvm "$tools\llvm" 'bin\clang.exe' (@('--strip-components=1') + $want)
}

$glslang = "$dl\glslang-16.7.0-windows-x86_64-release.zip"
Get-Checked 'https://github.com/KhronosGroup/glslang/releases/download/16.7.0/glslang-16.7.0-windows-x86_64-release.zip' $glslang '33ac52645145fe2f31f4d7bd451d9b5b8843a38d43efb8945aab49cc9fe28ae1'
Expand-Tool $glslang "$tools\glslang" 'bin\glslang.exe'

$webview = "$dl\microsoft.web.webview2.1.0.4443.33.nupkg"
Get-Checked 'https://api.nuget.org/v3-flatcontainer/microsoft.web.webview2/1.0.4443.33/microsoft.web.webview2.1.0.4443.33.nupkg' $webview 'a570cb0767db31c525040c4f889aa32cedbd71ff92d5fc2e0e98b85f9530d44b'
Expand-Tool $webview "$tools\webview2" 'build\native\include\WebView2.h'

foreach ($line in Get-Content "$PSScriptRoot\vulkan-headers.sha256") {
    $sha, $file = $line -split '\s+', 2
    Get-Checked "https://raw.githubusercontent.com/KhronosGroup/Vulkan-Headers/v1.4.372/include/$file" "$tools\vulkan\include\$($file -replace '/', '\')" $sha
}

$inno = "$dl\innosetup-7.1.1-x64.exe"
Get-Checked 'https://github.com/jrsoftware/issrc/releases/download/is-7_1_1/innosetup-7.1.1-x64.exe' $inno '8a5a6711c3766a6e5fb74f280ba0e3551e719ce94538d901fdbd1f8f9920b3f0'
if (-not (Test-Path "$tools\inno\ISCC.exe")) {
    # Portable mode writes no registry entries or shortcuts.
    $p = Start-Process $inno '/PORTABLE=1', '/CURRENTUSER', '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', "/DIR=`"$tools\inno`"" -PassThru -Wait
    if ($p.ExitCode) { throw 'Inno Setup did not unpack' }
}
if (-not (Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\Include\*\cppwinrt" -ErrorAction Ignore)) { Write-Warning 'No Windows SDK was found. Install Visual Studio Build Tools with the C++ workload.' }
Write-Host 'The build tools are ready. Next: tools\build.ps1'
