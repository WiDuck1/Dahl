$ErrorActionPreference = 'Stop'
$install = $args[0]
$arguments = @($args | Select-Object -Skip 1)
$release = Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot 'release.json') | ConvertFrom-Json
if ($arguments.Count -eq 1 -and $arguments[0] -ceq '--version') {
    Write-Output "Dahl $($release.version)"
    exit 0
}
if ($release.toolchain -cnotmatch '^zig-[0-9]+\.[0-9]+\.[0-9]+-[0-9]+$') { throw 'Invalid Dahl toolchain ID.' }
$toolchain = Join-Path $install ".dahl\toolchains\$($release.toolchain)"
$compiler = Join-Path $PSScriptRoot 'dahlc-native.exe'
$zig = Join-Path $toolchain 'zig.exe'
$originalCC = $env:DAHL_CC
$env:DAHL_CC = $zig

try {
    if ($arguments.Count -lt 2 -or $arguments[0] -cne 'build') {
        & $compiler @arguments
        exit $LASTEXITCODE
    }

    $outputIndex = -1
    $emitIndex = -1
    $library = $false
    for ($i = 2; $i -lt $arguments.Count; $i++) {
        switch -CaseSensitive ($arguments[$i]) {
            '-o' { $outputIndex = ++$i }
            '--emit' { $emitIndex = ++$i }
            '--target' { $i++ }
            '--opt' { $i++ }
            '--library' { $library = $true }
        }
    }
    if ($outputIndex -lt 0 -or $outputIndex -ge $arguments.Count -or
        $emitIndex -ge $arguments.Count -or ($emitIndex -ge 0 -and $arguments[$emitIndex] -cne 'native')) {
        & $compiler @arguments
        exit $LASTEXITCODE
    }

    $output = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($arguments[$outputIndex])
    $temporary = Join-Path ([IO.Path]::GetDirectoryName($output)) ('.dahl-' + [guid]::NewGuid().ToString('N'))
    $object = "$temporary.obj"
    $binary = "$temporary.out"
    try {
        $arguments[$outputIndex] = $object
        if ($emitIndex -ge 0) { $arguments[$emitIndex] = 'object' }
        else { $arguments += '--emit', 'object' }

        & $compiler @arguments
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
        if ($library) {
            & $zig ar rcs $binary $object
        } else {
            $link = @('lld-link', '/entry:dahl_program_start', '/subsystem:console', '/nodefaultlib',
                '/alternatename:___chkstk_ms=__chkstk', "/out:$binary", $object,
                (Join-Path $PSScriptRoot 'dahl-runtime.a'), (Join-Path $toolchain 'kernel32.lib'),
                (Join-Path $toolchain 'kernelbase.lib'))
            & $zig @link
        }
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
        if ([IO.File]::Exists($output)) { [IO.File]::Replace($binary, $output, [NullString]::Value) }
        else { [IO.File]::Move($binary, $output) }
        exit 0
    } finally {
        [IO.File]::Delete($object)
        [IO.File]::Delete($binary)
    }
} finally {
    $env:DAHL_CC = $originalCC
}
