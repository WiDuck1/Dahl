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
$sources = 'driver', 'runtime', 'startup', 'compiler', 'linker', 'llvm'
$previous = $seedCompiler
$hashes = @{}
foreach ($stage in 1..3) {
    $stageDir = Join-Path $build "stage$stage"
    $null = New-Item -ItemType Directory -Path $stageDir -Force
    foreach ($name in $sources) {
        $source = Join-Path $PSScriptRoot "$name.dahl"
        $mode = if ($name -eq 'compiler') { '--compiler-source' } else { '--platform-source' }
        $ir = Join-Path $stageDir "$name.ll"
        Invoke-Checked $previous @('build', $source, $mode, '--emit', 'llvm', '-o', $ir)
        $hash = (Get-FileHash -LiteralPath $ir -Algorithm SHA256).Hash
        if ($stage -eq 3 -and $hash -ne $hashes[$name]) {
            throw "Compiler generations disagree on $name LLVM IR."
        }
        $hashes[$name] = $hash
        if ($stage -lt 3) {
            Invoke-Checked $previous @('build', $source, $mode, '--emit', 'object', '-o', (Join-Path $stageDir "$name.o"))
        }
    }
    if ($stage -lt 3) {
        $native = Join-Path $stageDir 'dahlc-native.exe'
        $arguments = @('link', '-o', $native, '--entry', 'dahl_compiler_start')
        $arguments += 'driver', 'compiler', 'runtime', 'linker', 'llvm' | ForEach-Object { Join-Path $stageDir "$_.o" }
        Invoke-Checked $previous $arguments
        Invoke-Checked $native @('archive', '-o', (Join-Path $stageDir 'dahl-runtime.a'),
            (Join-Path $stageDir 'runtime.o'), (Join-Path $stageDir 'startup.o'))
        $previous = $native
    }
}
foreach ($name in $sources) { Write-Output "$name LLVM IR SHA-256 $($hashes[$name])" }
Copy-Item -LiteralPath $previous, (Join-Path (Split-Path -Parent $previous) 'dahl-runtime.a') -Destination $build -Force
Write-Output "Generations 2 and 3 agreed. Rebuilt compiler at $(Join-Path $build 'dahlc-native.exe')"
