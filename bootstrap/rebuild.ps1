param(
    [string]$Seed = (Join-Path $PSScriptRoot '..\bin\dahlc-native.exe'),
    [string]$WorkDir = (Join-Path $PSScriptRoot '..\build\native-bootstrap')
)

$ErrorActionPreference = 'Stop'

function Invoke-Checked([string]$Command, [string[]]$Arguments) {
    & $Command @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Command exited with status $LASTEXITCODE" }
}

$seedCompiler = (Resolve-Path -LiteralPath $Seed).Path
$null = New-Item -ItemType Directory -Path $WorkDir -Force
$build = (Resolve-Path -LiteralPath $WorkDir).Path
$compilerSource = Join-Path $PSScriptRoot 'compiler.dahl'
$hostSource = Join-Path $PSScriptRoot 'host.c'
$runtimeSource = Join-Path $PSScriptRoot 'runtime.dahl'
$startupSource = Join-Path $PSScriptRoot 'startup.dahl'
$linker = $env:DAHL_LD
if (-not $linker) { $linker = (Get-Command gcc -ErrorAction Stop).Source }

$hostObject = Join-Path $build 'host.o'
Invoke-Checked $linker @('-std=c11', '-O2', '-ffreestanding', '-fno-builtin', '-fno-stack-protector', '-c', $hostSource, '-o', $hostObject)
$runtimeObject = Join-Path $build 'runtime.o'
$startupObject = Join-Path $build 'startup.o'
$runtime = Join-Path $build 'dahl-runtime.a'
$archiver = $env:DAHL_AR
if (-not $archiver) { $archiver = (Get-Command gcc-ar -ErrorAction Stop).Source }
Invoke-Checked $seedCompiler @('build', $runtimeSource, '--platform-source', '--emit', 'object', '-o', $runtimeObject)
Invoke-Checked $seedCompiler @('build', $startupSource, '--platform-source', '--emit', 'object', '-o', $startupObject)
Invoke-Checked $archiver @('rcs', $runtime, $runtimeObject, $startupObject)

$previous = $seedCompiler
$previousHash = $null
foreach ($stage in 1..3) {
    $module = Join-Path $build "stage$stage.ll"
    Invoke-Checked $previous @('build', $compilerSource, '--compiler-source', '--emit', 'llvm', '-o', $module)
    $hash = (Get-FileHash -LiteralPath $module -Algorithm SHA256).Hash
    if ($stage -gt 2 -and $hash -ne $previousHash) { throw "Stage $stage emitted different LLVM IR" }
    if ($stage -ge 2) { $previousHash = $hash }
    if ($stage -lt 3) {
        $object = Join-Path $build "stage$stage.o"
        $nativeCompiler = Join-Path $build "stage$stage.exe"
        Invoke-Checked $previous @('build', $compilerSource, '--compiler-source', '--emit', 'object', '-o', $object)
        Invoke-Checked $linker @('-nostdlib', '-Wl,--entry,dahl_compiler_start', '-Wl,--subsystem,console',
            $object, $hostObject, $runtimeObject, '-lshell32', '-lkernel32', '-lgcc', '-o', $nativeCompiler)
        $previous = $nativeCompiler
    }
    Write-Output "Stage $stage LLVM IR SHA-256 $hash"
}

$delivery = Join-Path $build 'dahlc-native.exe'
$firstRuntime = Join-Path $build 'runtime-first.ll'
$rebuiltRuntime = Join-Path $build 'runtime-rebuilt.ll'
Invoke-Checked (Join-Path $build 'stage1.exe') @('build', $runtimeSource, '--platform-source', '--emit', 'llvm', '-o', $firstRuntime)
Invoke-Checked $previous @('build', $runtimeSource, '--platform-source', '--emit', 'llvm', '-o', $rebuiltRuntime)
if ((Get-FileHash $firstRuntime).Hash -ne (Get-FileHash $rebuiltRuntime).Hash) { throw 'The rebuilt compiler emitted different runtime IR' }
Invoke-Checked $previous @('build', $runtimeSource, '--platform-source', '--emit', 'object', '-o', $runtimeObject)
Invoke-Checked $previous @('build', $startupSource, '--platform-source', '--emit', 'object', '-o', $startupObject)
Invoke-Checked $archiver @('rcs', $runtime, $runtimeObject, $startupObject)
Invoke-Checked $linker @('-nostdlib', '-Wl,--entry,dahl_compiler_start', '-Wl,--subsystem,console',
    (Join-Path $build 'stage2.o'), $hostObject, $runtimeObject, '-lshell32', '-lkernel32', '-lgcc', '-o', $delivery)
Write-Output "Dahl runtime LLVM IR SHA-256 $((Get-FileHash $rebuiltRuntime).Hash)"
Write-Output "Native generations 2 and 3 agreed. Rebuilt compiler at $delivery"
