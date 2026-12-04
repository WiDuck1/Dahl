$ErrorActionPreference = 'Stop'
$install = Split-Path -Parent $PSScriptRoot
$version = [IO.File]::ReadAllText((Join-Path $install '.dahl\active.txt')).Trim()
if ($version -cnotmatch '^[0-9]+\.[0-9]+\.[0-9]+$') { throw 'Invalid Dahl installation version.' }
$launcher = Join-Path $install ".dahl\versions\$version\invoke-compiler.ps1"
& $launcher $install @args
exit $LASTEXITCODE
