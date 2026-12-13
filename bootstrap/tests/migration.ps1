param(
    [string]$Compiler = (Join-Path $PSScriptRoot '..\..\bin\dahlc-native.exe'),
    [string]$WorkDir = (Join-Path $PSScriptRoot '..\..\build\migration-verification')
)

$ErrorActionPreference = 'Stop'
$compilerPath = (Resolve-Path -LiteralPath $Compiler).Path
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..\..')).Path
$null = New-Item -ItemType Directory -Path $WorkDir -Force
$build = (Resolve-Path -LiteralPath $WorkDir).Path
$objdump = $env:DAHL_OBJDUMP
if (-not $objdump) { $objdump = (Get-Command objdump -ErrorAction Stop).Source }

function Invoke-Checked([string]$Command, [string[]]$Arguments) {
    $output = & $Command @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Command exited with status $LASTEXITCODE" }
    return $output
}

function Assert-WindowsImports([string]$Path, [string[]]$Allowed) {
    $dump = Invoke-Checked $objdump @('-p', $Path)
    $imports = @($dump | ForEach-Object { if ($_ -match 'DLL Name:\s*(\S+)') { $Matches[1].ToUpperInvariant() } })
    if ($imports.Count -eq 0 -or ($imports | Where-Object { $_ -notin $Allowed })) {
        throw "Unexpected DLL imports for $Path. $($imports -join ', ')"
    }
    return ($imports -join ', ')
}

Write-Output "Compiler PE imports $(Assert-WindowsImports $compilerPath @('KERNEL32.DLL', 'SHELL32.DLL'))"

function Reject([string]$Name, [string]$Code, [string]$Expected) {
    $source = Join-Path $build "$Name.dahl"
    Set-Content -LiteralPath $source -Value $Code -Encoding ascii
    $diagnostic = Join-Path $build "$Name.stderr"
    $output = Join-Path $build "$Name.ll"
    [IO.File]::WriteAllText($output, "previous output")
    & $compilerPath build $source --emit llvm -o $output 2> $diagnostic
    if ([IO.File]::ReadAllText($output) -cne 'previous output') { throw "$Name replaced an existing output" }
    if ($LASTEXITCODE -eq 0) { throw "$Name unexpectedly compiled" }
    if ((Get-Content -Raw -LiteralPath $diagnostic) -notmatch [regex]::Escape($Expected)) {
        throw "$Name produced an unexpected diagnostic. $(Get-Content -Raw -LiteralPath $diagnostic)"
    }
    Write-Output "Rejected $Name"
}

$examples = [ordered]@{
    hello = 'examples/hello.dahl'
    gameplay = 'examples/gameplay.dahl'
    aggregates = 'bootstrap/examples/aggregates.dahl'
    particles = 'bootstrap/examples/particles.dahl'
    indexed = 'bootstrap/examples/indexed.dahl'
    strings = 'bootstrap/examples/strings.dahl'
    references = 'bootstrap/examples/references.dahl'
    arena = 'bootstrap/examples/arena.dahl'
    workers = 'bootstrap/examples/workers.dahl'
    tasks = 'bootstrap/examples/tasks.dahl'
    cavern = 'examples/shared-bundles/cavern'
    'cavern-file' = 'examples/shared-bundles/cavern/src/main.dahl'
    bundles = 'examples/bundles'
    'loops-tuples' = 'bootstrap/examples/loops-tuples.dahl'
    bindings = 'examples/bindings.dahl'
    'syntax-simplification' = 'bootstrap/tests/syntax-simplification.dahl'
    'syntax-imports' = 'bootstrap/tests/syntax-imports'
    comments = 'bootstrap/examples/comments.dahl'
    'formatted-strings' = 'bootstrap/examples/formatted-strings.dahl'
    'error-handling' = 'examples/error-handling.dahl'
    'reclaimed-names' = 'bootstrap/tests/reclaimed-names'
    'core-pool' = 'examples/core-pool.dahl'
}
foreach ($optimization in 0, 2) {
    foreach ($example in $examples.Keys) {
        $path = Join-Path $build "$example-O$optimization.exe"
        $null = Invoke-Checked $compilerPath @('build', (Join-Path $root $examples[$example]), '--opt', $optimization, '-o', $path)
        $output = Invoke-Checked $path @()
        if ($example -eq 'hello' -and $output -cne 'Health: 70') { throw "Unexpected hello output. $output" }
        if ($example -eq 'error-handling' -and ($output -join '|') -cne 'Doubled port: 16160|Invalid port') { throw "Unexpected error handling example output. $output" }
        if ($example -eq 'core-pool' -and $output -cne '1.5 1.5') { throw "Unexpected pool result. $output" }
        $allowedImports = @('KERNEL32.DLL')
        $imports = Assert-WindowsImports $path $allowedImports
        Write-Output "Ran $example at -O$optimization with PE imports $imports"
    }

    $warningOutput = Join-Path $build "result-warnings-O$optimization.stderr"
    $warningIR = Join-Path $build "result-warnings-O$optimization.ll"
    & $compilerPath build (Join-Path $PSScriptRoot 'result-warnings.dahl') --opt $optimization --emit llvm -o $warningIR 2> $warningOutput
    if ($LASTEXITCODE -ne 0) { throw (Get-Content -Raw $warningOutput) }
    $warnings = Get-Content $warningOutput
    if (@($warnings).Count -ne 3) { throw "Expected three unused result warnings. $warnings" }
    foreach ($line in 8, 10, 12) {
        if (!($warnings -match "result-warnings\.dahl:${line}:5: warning: unused result.*discard")) {
            throw "Missing unused result warning on line $line"
        }
    }
    Write-Output "Verified discarded-result warning locations at -O$optimization"
}

$gameExamples = Join-Path $root 'examples/sdl3'
$coreExamples = Join-Path $root 'examples/game-core'
foreach ($optimization in 0, 2) {
    $headless = Join-Path $build "headless-O$optimization.exe"
    $null = Invoke-Checked $compilerPath @('build', (Join-Path $gameExamples 'headless'), '--opt', $optimization, '-o', $headless)
    $null = Invoke-Checked $headless @()
    $null = Assert-WindowsImports $headless @('KERNEL32.DLL')
    $gameCore = Join-Path $build "game-core-O$optimization.exe"
    $null = Invoke-Checked $compilerPath @('build', $coreExamples, '--target', 'checks', '--opt', $optimization, '-o', $gameCore)
    $null = Invoke-Checked $gameCore @()
    $sprite = Join-Path $build "sprite-O$optimization.exe"
    $null = Invoke-Checked $compilerPath @('build', $gameExamples, '--target', 'sprite', '--opt', $optimization, '-o', $sprite)
    $imports = Assert-WindowsImports $sprite @('KERNEL32.DLL', 'SDL3.DLL')
    if ($imports -notmatch 'SDL3\.DLL') { throw 'Missing SDL3 import in the sprite program' }
    Write-Output "Verified headless simulation, game collections, and the SDL3 import at -O$optimization"
}

if ($env:DAHL_SDL3_DLL) {
    $dll = (Resolve-Path -LiteralPath $env:DAHL_SDL3_DLL).Path
    $expected = '132E7F953951944F7628861227ECAEA8C37A5A484F004C2072B7F3A1C343FA73'
    if ((Get-FileHash -LiteralPath $dll).Hash -cne $expected) { throw 'Expected the pinned SDL 3.4.4 Windows x64 DLL' }
    $run = (New-Item -Force -ItemType Directory -Path (Join-Path $build 'sdl')).FullName
    Copy-Item -LiteralPath $dll -Destination (Join-Path $run 'SDL3.dll') -Force
    $video = $env:SDL_VIDEODRIVER
    $audio = $env:SDL_AUDIODRIVER
    $renderer = $env:SDL_RENDER_DRIVER
    Push-Location $run
    try {
        $env:SDL_VIDEODRIVER = 'dummy'
        $env:SDL_AUDIODRIVER = 'dummy'
        $env:SDL_RENDER_DRIVER = 'software'
        foreach ($optimization in 0, 2) {
            foreach ($target in 'smoke', 'files', 'media') {
                $path = Join-Path $run "$target-O$optimization.exe"
                $null = Invoke-Checked $compilerPath @('build', $gameExamples, '--target', $target, '--opt', $optimization, '-o', $path)
                $null = Invoke-Checked $path @()
                Write-Output "Ran SDL3 $target at -O$optimization"
            }
        }
    } finally {
        $env:SDL_VIDEODRIVER = $video
        $env:SDL_AUDIODRIVER = $audio
        $env:SDL_RENDER_DRIVER = $renderer
        Pop-Location
    }
}

$entryCases = [ordered]@{
    'explicit-zero' = @{ Source = "def main():`n    return 0"; Status = 0 }
    'explicit-one' = @{ Source = "def main() returns i32:`n    return 1"; Status = 1 }
    'conditional-fallthrough' = @{ Source = "def main() returns i32:`n    const status = 0`n    if status != 0:`n        return 1"; Status = 0 }
    'conditional-return' = @{ Source = "def main():`n    const status = 1`n    if status != 0:`n        return 1"; Status = 1 }
}
foreach ($name in $entryCases.Keys) {
    $case = $entryCases[$name]
    $source = Join-Path $build "$name.dahl"
    Set-Content -LiteralPath $source -Value $case.Source -Encoding ascii
    foreach ($optimization in 0, 2) {
        $path = Join-Path $build "$name-O$optimization.exe"
        $null = Invoke-Checked $compilerPath @('build', $source, '--opt', $optimization, '-o', $path)
        $process = Start-Process -FilePath $path -WindowStyle Hidden -Wait -PassThru
        if ($process.ExitCode -ne $case.Status) {
            throw "$name at -O$optimization exited with $($process.ExitCode), expected $($case.Status)"
        }
        Write-Output "Verified $name at -O$optimization exits with $($case.Status)"
    }
}
Reject 'ordinary-function-fallthrough' @'
def helper() returns i32:
    pass
'@ 'type mismatch'

Reject 'bare-entry-return' @'
def main():
    return
'@ 'main must return an i32 exit status'

$archive = Join-Path $build 'gameMath.a'
$null = Invoke-Checked $compilerPath @('build', (Join-Path $root 'examples/shared-bundles/gameMath'), '-o', $archive)
$members = @(Invoke-Checked $objdump @('-a', $archive) | Where-Object { $_ -match '^\S+:\s+file format pe-x86-64$' })
if ($members.Count -ne 1) { throw "Expected one object in gameMath.a, got $($members.Count)" }
Write-Output 'Built and listed gameMath.a'

$stock = (New-Item -Force -ItemType Directory -Path (Join-Path $build 'stock')).FullName
Copy-Item (Join-Path $PSScriptRoot 'stock.dahl') (Join-Path $stock 'main.dahl') -Force
Copy-Item (Join-Path $root 'examples/simulation.dahl') (Join-Path $stock 'simulation.dahl') -Force
Copy-Item (Join-Path $root 'examples/draft10.dahl') (Join-Path $stock 'textCases.dahl') -Force
foreach ($optimization in 0, 2) {
    $path = Join-Path $build "stock-O$optimization.exe"
    $null = Invoke-Checked $compilerPath @('build', (Join-Path $stock 'main.dahl'), '--opt', $optimization, '-o', $path)
    if ((Invoke-Checked $path @()) -cne 'Done') { throw 'Unexpected output from the stock examples' }
    $null = Assert-WindowsImports $path @('KERNEL32.DLL')
    Write-Output "Ran the original simulation and draft10 APIs together at -O$optimization"
}

foreach ($flag in '--workspace', '--artifact', '--output-root') {
    $kept = Join-Path $build 'hello-O2.exe'
    $before = (Get-FileHash -LiteralPath $kept).Hash
    $log = Join-Path $build 'retired-option.stderr'
    & $compilerPath build (Join-Path $root $examples.hello) -o $kept $flag old 2> $log
    if ($LASTEXITCODE -eq 0 -or (Get-Content -Raw -LiteralPath $log) -notmatch 'programmable build outputs were removed') { throw "Expected a diagnostic for $flag" }
    if ((Get-FileHash -LiteralPath $kept).Hash -ne $before) { throw "$flag changed an existing executable" }
    Write-Output "Rejected retired option $flag"
}

$historic = Get-Content -Raw (Join-Path $PSScriptRoot 'rejections.json') | ConvertFrom-Json
foreach ($case in $historic) {
    Reject "spec-$($case.name)" $case.source $case.diagnostic
}
Write-Output "Rejected all $($historic.Count) invalid Dahl source fixtures"

foreach ($optimization in 0, 2) {
    $warningProgram = Join-Path $build "syntax-warnings-O$optimization.exe"
    $warningLog = Join-Path $build "syntax-warnings-O$optimization.stderr"
    & $compilerPath build (Join-Path $PSScriptRoot 'syntax-warnings.dahl') --opt $optimization -o $warningProgram 2> $warningLog
    if ($LASTEXITCODE -ne 0) { throw (Get-Content -Raw -LiteralPath $warningLog) }
    $warnings = @(Get-Content -LiteralPath $warningLog)
    if ($warnings.Count -ne 1 -or $warnings[0] -notmatch "'scroe'.*'score'") {
        throw "Unexpected local spelling warnings. $warnings"
    }
    if ((Invoke-Checked $warningProgram @()) -cne '10 13 30 10 0 10') {
        throw 'A local spelling warning changed the compiled program'
    }
    Write-Output "Verified scoped spelling diagnostics for runtime locals at -O$optimization"
}

$bundles = (New-Item -Force -ItemType Directory -Path (Join-Path $build 'bad-bundles')).FullName
Copy-Item (Join-Path $root 'examples/shared-bundles/*') $bundles -Recurse -Force
$cavern = Join-Path $bundles 'cavern'
$cavernSource = Join-Path $cavern 'src/main.dahl'
$manifest = Join-Path $bundles 'gameMath/bundle.toml'
$cavernCode = Get-Content -Raw $cavernSource
$errorFile = Join-Path $build 'bundle.stderr'
$privateField = $cavernCode.Replace('weights.sample', 'weights.hidden')
Set-Content $cavernSource $privateField -Encoding ascii
& $compilerPath build $cavern --emit llvm -o (Join-Path $build 'bad-bundle.ll') 2> $errorFile
if ($LASTEXITCODE -eq 0 -or (Get-Content -Raw $errorFile) -notmatch 'record field is private or internal') { throw (Get-Content -Raw $errorFile) }
Write-Output 'Rejected a private field read across bundle boundaries'
$privateImport = $cavernCode.Replace('import math.vec2', 'import math.vector.vec2')
Set-Content $cavernSource $privateImport -Encoding ascii
& $compilerPath build $cavern --emit llvm -o (Join-Path $build 'bad-bundle.ll') 2> $errorFile
if ($LASTEXITCODE -eq 0 -or (Get-Content -Raw $errorFile) -notmatch 'private|internal') { throw (Get-Content -Raw $errorFile) }
Write-Output 'Rejected private bundle access'
Add-Content $manifest "`n[dependencies]`ncavern = { path = `"../cavern`" }" -Encoding ascii
& $compilerPath build $cavern --emit llvm -o (Join-Path $build 'bad-bundle.ll') 2> $errorFile
if ($LASTEXITCODE -eq 0 -or (Get-Content -Raw $errorFile) -notmatch 'dependency cycle') { throw (Get-Content -Raw $errorFile) }
Write-Output 'Rejected the bundle dependency cycle'

$audit = (New-Item -ItemType Directory -Path (Join-Path $build ('audit-' + [guid]::NewGuid().ToString('N')))).FullName
$auditCompiler = Join-Path $audit 'dahlc-native.exe'
$auditObject = Join-Path $audit 'runtime.o'
$auditStartup = Join-Path $audit 'startup.o'
$auditArchive = Join-Path $audit 'dahl-runtime.a'
$auditSource = Join-Path $audit 'runtime.dahl'
Copy-Item -LiteralPath $compilerPath -Destination $auditCompiler -Force
$null = Invoke-Checked $compilerPath @('build', (Join-Path $PSScriptRoot 'audit-startup.dahl'), '--platform-source', '--emit', 'object', '-o', $auditStartup)
$runtimeSource = Get-Content -Raw (Join-Path $root 'bootstrap/runtime.dahl')
$auditMode = 0
foreach ($example in 'strings', 'references', 'arena', 'workers', 'tasks', 'formatted-strings', 'result-cleanup', 'core-pool') {
    $auditMode++
    $runtimeSource.Replace('constant auditMode: i32 = 0', "constant auditMode: i32 = $auditMode") |
        Set-Content -LiteralPath $auditSource -Encoding ascii
    $null = Invoke-Checked $compilerPath @('build', $auditSource, '--platform-source', '--emit', 'object', '-o', $auditObject)
    $null = Invoke-Checked $compilerPath @('archive', '-o', $auditArchive, $auditObject, $auditStartup)
    $source = $examples[$example]
    if ($example -eq 'result-cleanup') { $source = 'bootstrap/tests/error-handling.dahl' }
    $allowedImports = @('KERNEL32.DLL')
    foreach ($optimization in 0, 2) {
        $path = Join-Path $audit "$example-O$optimization.exe"
        $null = Invoke-Checked $auditCompiler @('build', (Join-Path $root $source), '--opt', $optimization, '-o', $path)
        $null = Invoke-Checked $path @()
        $null = Assert-WindowsImports $path $allowedImports
        Write-Output "Passed Dahl allocation and concurrency audit for $example at -O$optimization"
    }
}

Reject 'used-after-move' @'
def dispose(a: array<u32>):
    pass
def run(a: array<u32>) returns usize:
    dispose(move a)
    return a.len()
'@ 'after a move'

Reject 'implicit-heap-cleanup' @'
pure def discard(a: array<u32>):
    pass
'@ 'outside its declared bound'

Reject 'effectful-transform' @'
def noisy(value: u32) returns u32:
    print(value)
    return value
def run(a: array<u32>) returns array<u32>:
    return array.mapInPlace(move a, lambda item: noisy(item))
'@ 'effects exceed the callable bound'

Reject 'other-indexed-view' @'
def run(a: array<u32>, b: array<u32>) returns u32:
    left = move a
    right = move b
    with left.indexed() as first:
        with right.indexed() as second:
            match first.validate(0):
                case option.some(index):
                    return second[index]
                case option.none:
                    return 0
'@ 'different indexed view'

Reject 'locked-owner' @'
def run(a: array<u32>) returns usize:
    values = move a
    with values.indexed() as grid:
        return values.len()
'@ 'exclusively borrowed'

Reject 'escaping-validated-index' @'
def run(a: array<u32>):
    values = move a
    with values.indexed() as grid:
        match grid.validate(0):
            case option.some(index):
                return index
            case option.none:
                return
'@ 'cannot be returned'

Reject 'unmatched-enum' @'
enum selection:
    case first
    case second
def run(value: selection) returns i32:
    match value:
        case selection.first:
            return 1
'@ 'non-exhaustive match'

foreach ($example in 'particles', 'indexed') {
    $ir = Join-Path $build "$example-O2.ll"
    $null = Invoke-Checked $compilerPath @('build', (Join-Path $root $examples[$example]), '--emit', 'optimized-llvm', '-o', $ir)
    $name = if ($example -eq 'particles') { 'advance' } else { 'creditDestination' }
    $function = [regex]::Match((Get-Content -Raw -LiteralPath $ir), "(?m)^define[^`n]*@dahl_m0_$name\([\s\S]*?^\}")
    if (-not $function.Success) { throw "Couldn't inspect optimized $name IR" }
    if ($function.Value -match 'dahl_native_(alloc|free)') { throw "$name makes a heap call" }
    Write-Output "Verified $name has no allocation or free calls at -O2"
    if ($example -eq 'particles') {
        $bufferRoundTrip = '(?<address>%\w+) = insertvalue \{ ptr, i64 \} poison, ptr %arg0, 0\s+(?<result>%\w+) = insertvalue \{ ptr, i64 \} \k<address>, i64 %len0, 1\s+ret \{ ptr, i64 \} \k<result>'
        if ($function.Value -notmatch $bufferRoundTrip) { throw 'advance must return its input pointer and length' }
        Write-Output 'Verified advance returns its input pointer and length at -O2'
    } else {
        $comparisons = [regex]::Matches($function.Value, 'icmp u(?:lt|ge) i64 %arg1, %len0|icmp u(?:le|gt) i64 %len0, %arg1')
        $lengthComparisons = [regex]::Matches($function.Value, 'icmp [a-z]+ i64 [^\n]*%len0\b')
        if ($comparisons.Count -ne 1 -or $lengthComparisons.Count -ne 1) {
            throw 'Unexpected number of bounds comparisons in optimized creditDestination'
        }
        Write-Output 'Verified creditDestination compares its destination against the array length once at -O2'
    }
}
