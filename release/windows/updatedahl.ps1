$ErrorActionPreference = 'Stop'
$version = [IO.File]::ReadAllText((Join-Path $PSScriptRoot '.dahl\active.txt')).Trim()
if ($version -cnotmatch '^[0-9]+\.[0-9]+\.[0-9]+$') { throw 'Invalid Dahl installation version.' }
& (Join-Path $PSScriptRoot ".dahl\versions\$version\update.ps1") -InstallRoot $PSScriptRoot
