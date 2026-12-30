# Every check: Blood tests, every shader, and the real app.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\env.ps1"
& "$PSScriptRoot\build.ps1"
$jobs = @(
    Start-ThreadJob { Set-Location $using:Root; $o = blood test 2>&1; [pscustomobject]@{ Name = 'Blood tests'; Ok = $LASTEXITCODE -eq 0; Text = $o -join "`n" } }
    Start-ThreadJob { $p = Start-Process "$using:Root\build\app\Bloodmilk.exe" '--check', '--data', "`"$using:Root\build\check-data`"" -PassThru -Wait; [pscustomobject]@{ Name = 'Shaders'; Ok = $p.ExitCode -eq 0; Text = "exit $($p.ExitCode)" } }
    Start-ThreadJob { $o = node "$using:Root\tests\app-test.mjs" 2>&1; [pscustomobject]@{ Name = 'App'; Ok = $LASTEXITCODE -eq 0; Text = $o -join "`n" } }
)
$all = $jobs | Receive-Job -Wait -AutoRemoveJob
$all | ForEach-Object { "== $($_.Name): $(if ($_.Ok) { 'passed' } else { 'FAILED' })"; $_.Text }
if ($all.Ok -contains $false) { exit 1 }
