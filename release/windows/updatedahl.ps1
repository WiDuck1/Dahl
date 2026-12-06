param([string]$InstallRoot)

$ErrorActionPreference = 'Stop'
$version = [IO.File]::ReadAllText((Join-Path $PSScriptRoot '.dahl\active.txt')).Trim()
if ($version -cnotmatch '^[0-9]+\.[0-9]+\.[0-9]+$') { throw 'Invalid Dahl installation version.' }
$updater = Join-Path $PSScriptRoot ".dahl\versions\$version\update.ps1"
if ($InstallRoot) {
    & $updater -InstallRoot (Resolve-Path -LiteralPath $InstallRoot).Path -PackageRoot $PSScriptRoot
} else {
    & $updater -InstallRoot $PSScriptRoot
}
