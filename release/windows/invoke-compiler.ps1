$ErrorActionPreference = 'Stop'
$install = $args[0]
$arguments = @($args | Select-Object -Skip 1)
$release = Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot 'release.json') | ConvertFrom-Json
if ($arguments.Count -eq 1 -and $arguments[0] -ceq '--version') {
    Write-Output "Dahl $($release.version)"
    exit 0
}
if ($release.toolchain -cnotmatch '^llvm-[0-9]+\.[0-9]+\.[0-9]+-[0-9]+$') { throw 'Invalid Dahl toolchain ID.' }
$toolchain = Join-Path $install ".dahl\toolchains\$($release.toolchain)"
$originalToolchain = $env:DAHL_LLVM_TOOLCHAIN
$originalLibrary = $env:DAHL_LLVM_LIBRARY
$env:DAHL_LLVM_TOOLCHAIN = $toolchain
$env:DAHL_LLVM_LIBRARY = $null
try {
    & (Join-Path $PSScriptRoot 'dahlc-native.exe') @arguments
    exit $LASTEXITCODE
} finally {
    $env:DAHL_LLVM_TOOLCHAIN = $originalToolchain
    $env:DAHL_LLVM_LIBRARY = $originalLibrary
}
