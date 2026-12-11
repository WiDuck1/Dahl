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
    & $compilerPath build $source --emit llvm -o (Join-Path $build "$Name.ll") 2> $diagnostic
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
    'effect-rows' = 'examples/effect-rows.dahl'
    'nominal-effect-rows' = 'examples/nominal-effect-rows.dahl'
    'effect-handlers' = 'examples/effect-handlers.dahl'
    reflection = 'examples/reflection.dahl'
    'runtime-reflection' = 'examples/runtime-reflection.dahl'
    parallel = 'examples/parallel.dahl'
    'advanced-language' = 'bootstrap/tests/advanced-language.dahl'
    comptime = 'examples/comptime.dahl'
    'comptime-aggregates' = 'examples/comptime-aggregates.dahl'
    'comptime-enums' = 'examples/comptime-enums.dahl'
    'comptime-floats' = 'examples/comptime-floats.dahl'
    'comptime-arrays' = 'examples/comptime-arrays.dahl'
    'comptime-text' = 'examples/comptime-text.dahl'
    'comptime-strings' = 'examples/comptime-strings.dahl'
    'comptime-interpolation' = 'examples/comptime-interpolation.dahl'
    'quoted-statements' = 'examples/quoted-statements.dahl'
    'statement-splices' = 'examples/statement-splices.dahl'
    'quoted-loops' = 'examples/quoted-loops.dahl'
    'quoted-fields' = 'examples/quoted-fields.dahl'
    derive = 'examples/derive.dahl'
    'nested-handlers' = 'examples/nested-handlers.dahl'
    continuations = 'examples/continuations.dahl'
    'recursive-handlers' = 'examples/recursive-handlers.dahl'
    'shallow-delegation' = 'examples/shallow-delegation.dahl'
    'owned-handler-payload' = 'examples/owned-handler-payload.dahl'
    'owned-handler-arrays' = 'examples/owned-handler-arrays.dahl'
    'borrowed-handler-text' = 'examples/borrowed-handler-text.dahl'
    'floating-handlers' = 'examples/floating-handlers.dahl'
    'build-validation' = 'examples/build-validation.dahl'
    quotation = 'examples/quotation.dahl'
    'build-fixture' = 'bootstrap/tests/build-fixture/main.dahl'
    'effect-aliases' = 'examples/effect-aliases'
    'write-mode' = 'examples/write-mode.dahl'
    'global-views' = 'examples/global-views.dahl'
    'global-callables' = 'examples/global-callables.dahl'
    'parallel-preflight' = 'examples/parallel-preflight.dahl'
    'parallel-pool' = 'examples/parallel-pool.dahl'
    'parallel-fusion' = 'examples/parallel-fusion.dahl'
    'parallel-total-kernels' = 'examples/parallel-total-kernels.dahl'
    'parallel-bounded-kernels' = 'examples/parallel-bounded-kernels.dahl'
    'parallel-prefixes' = 'examples/parallel-prefixes.dahl'
    'parallel-indexed' = 'examples/parallel-indexed.dahl'
    'parallel-structured' = 'examples/parallel-structured.dahl'
    'parallel-tree' = 'examples/parallel-tree.dahl'
}
foreach ($optimization in 0, 2) {
    foreach ($example in $examples.Keys) {
        $path = Join-Path $build "$example-O$optimization.exe"
        $null = Invoke-Checked $compilerPath @('build', (Join-Path $root $examples[$example]), '--opt', $optimization, '-o', $path)
        $output = Invoke-Checked $path @()
        if ($example -eq 'hello' -and $output -cne 'Health: 70') { throw "Unexpected hello output. $output" }
        if ($example -eq 'error-handling' -and ($output -join '|') -cne 'Doubled port: 16160|Invalid port') { throw "Unexpected error handling example output. $output" }
        $allowedImports = @('KERNEL32.DLL')
        if ($example -in 'continuations', 'recursive-handlers', 'shallow-delegation', 'owned-handler-payload', 'owned-handler-arrays', 'borrowed-handler-text', 'floating-handlers', 'syntax-simplification') { $allowedImports += 'KERNELBASE.DLL' }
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

foreach ($optimization in 1, 3) {
    foreach ($example in 'bindings', 'effect-rows', 'nominal-effect-rows', 'effect-handlers', 'reflection', 'runtime-reflection', 'parallel', 'advanced-language', 'comptime', 'comptime-aggregates', 'comptime-enums', 'comptime-floats', 'comptime-arrays', 'comptime-text', 'comptime-strings', 'comptime-interpolation', 'quoted-statements', 'statement-splices', 'quoted-loops', 'quoted-fields', 'derive', 'nested-handlers', 'continuations', 'recursive-handlers', 'shallow-delegation', 'owned-handler-payload', 'owned-handler-arrays', 'borrowed-handler-text', 'floating-handlers', 'build-validation', 'quotation', 'build-fixture', 'effect-aliases', 'write-mode', 'global-views', 'global-callables', 'parallel-preflight', 'parallel-pool', 'parallel-fusion', 'parallel-total-kernels', 'parallel-bounded-kernels', 'parallel-prefixes', 'parallel-indexed', 'parallel-structured', 'parallel-tree') {
        $path = Join-Path $build "$example-O$optimization.exe"
        $null = Invoke-Checked $compilerPath @('build', (Join-Path $root $examples[$example]), '--opt', $optimization, '-o', $path)
        $output = Invoke-Checked $path @()
        if ($example -eq 'effect-rows' -and $output -cne '22') { throw "Unexpected effect-row output. $output" }
        Write-Output "Ran $example at -O$optimization"
    }
}

$advancedSource = Join-Path $root $examples['advanced-language']
$advancedIR = Join-Path $build 'advanced-language.ll'
$null = Invoke-Checked $compilerPath @('build', $advancedSource, '--emit', 'llvm', '-o', $advancedIR)
$once = [regex]::Match((Get-Content -Raw -LiteralPath $advancedIR), '(?m)^define[^\r\n]*@dahl_m0_useOnce\([\s\S]*?^\}')
if (!$once.Success -or $once.Value -match 'alloca i1|@dahl_native_(alloc|free)') {
    throw 'A once callable must need no native ownership flag or heap storage'
}
$null = Invoke-Checked $compilerPath @('build', $advancedSource, '--emit', 'optimized-llvm', '-o', $advancedIR)
$vector = [regex]::Match((Get-Content -Raw -LiteralPath $advancedIR), '(?m)^define[^\r\n]*@dahl_m0_vectorFixture\([\s\S]*?^\}')
if (!$vector.Success -or $vector.Value -notmatch '<[0-9]+ x i32>' -or $vector.Value -match '@dahl_native_(alloc|free|thread)') {
    throw 'The bulk-map fixture must vectorize without allocation or thread calls'
}
Write-Output 'Verified once-callable erasure and vectorized bulk operations'

$continuationIR = Join-Path $build 'continuations.ll'
$null = Invoke-Checked $compilerPath @('build', (Join-Path $root $examples.continuations), '--emit', 'llvm', '-o', $continuationIR)
$continuations = Get-Content -Raw -LiteralPath $continuationIR
$stackHandler = [regex]::Match($continuations, '(?m)^define[^\r\n]*@dahl_m0_throughCalls\([\s\S]*?^\}')
$heapHandler = [regex]::Match($continuations, '(?m)^define[^\r\n]*@dahl_m0_repeated\([\s\S]*?^\}')
if (!$stackHandler.Success -or $stackHandler.Value -notmatch 'switch i64' -or $stackHandler.Value -match '@dahl_native_(alloc|require|free)') {
    throw 'The local handler must dispatch using native blocks and stack-only storage'
}
if (!$heapHandler.Success -or $heapHandler.Value -notmatch 'call ptr @dahl_native_require' -or $heapHandler.Value -notmatch 'call void @dahl_native_free') {
    throw 'The heap handler must allocate and release its frame'
}
Write-Output 'Verified stack-only local continuations and heap frame release in direct LLVM IR'

$validationFile = Join-Path $build 'validation-atomic.dahl'
$validationExe = Join-Path $build 'validation-atomic.exe'
$validationSource = Get-Content -LiteralPath (Join-Path $root $examples['build-validation']) -Raw
[IO.File]::WriteAllText($validationFile, $validationSource)
$null = Invoke-Checked $compilerPath @('build', $validationFile, '-o', $validationExe)
$previous = (Get-FileHash -LiteralPath $validationExe).Hash
[IO.File]::WriteAllText($validationFile, $validationSource.Replace('target.arity() == 1', 'target.arity() == 2'))
$validationDiagnostic = Join-Path $build 'validation-atomic.stderr'
& $compilerPath build $validationFile -o $validationExe 2> $validationDiagnostic
if ($LASTEXITCODE -eq 0 -or (Get-Content -Raw -LiteralPath $validationDiagnostic) -notmatch 'compile-time assertion failed: "calculate must accept one argument"') {
    throw "Unexpected build-validator result. $(Get-Content -Raw -LiteralPath $validationDiagnostic)"
}
if ((Get-FileHash -LiteralPath $validationExe).Hash -ne $previous) {
    throw 'A failed post-check build validator replaced the previous executable'
}
$null = Invoke-Checked $validationExe @()
Write-Output 'Verified that a failed post-check build validator preserves the previous executable'

$workspace = (New-Item -ItemType Directory -Path (Join-Path $build 'workspaces') -Force).FullName
Copy-Item -Path (Join-Path $root 'examples/build-workspaces/*') -Destination $workspace -Force
$workspaceExe = Join-Path $build 'workspace-game.exe'
$previewExe = Join-Path $build 'workspace-preview.exe'
$null = Invoke-Checked $compilerPath @('build', $workspace, '--target', 'game', '-o', $workspaceExe)
$null = Invoke-Checked $workspaceExe @()
$null = Invoke-Checked $compilerPath @('build', $workspace, '--target', 'preview', '-o', $previewExe)
$null = Invoke-Checked $previewExe @()
$workspaceHash = (Get-FileHash -LiteralPath $workspaceExe).Hash
$childTarget = 'preview-check/inspect-check'
$selectedExe = Join-Path $build 'workspace-selected.exe'
$selectedIR = Join-Path $build 'workspace-selected.ll'
$directIR = Join-Path $build 'workspace-direct.ll'
$null = Invoke-Checked $compilerPath @('build', $workspace, '--target', 'game', '--workspace', $childTarget, '-o', $selectedExe)
if ((Invoke-Checked $selectedExe @()) -cne 'Inspection ready') { throw 'Expected the selected nested executable' }
$selectedHash = (Get-FileHash -LiteralPath $selectedExe).Hash
$null = Invoke-Checked $compilerPath @('build', $workspace, '--target', 'game', '--workspace', $childTarget, '--emit', 'llvm', '-o', $selectedIR)
$null = Invoke-Checked $compilerPath @('build', $workspace, '--target', 'inspect', '--emit', 'llvm', '-o', $directIR)
if ((Get-FileHash -LiteralPath $selectedIR).Hash -ne (Get-FileHash -LiteralPath $directIR).Hash) {
    throw 'Workspace selection produced different IR from building the same target directly'
}
$optimizedChild = Join-Path $build 'workspace-child-optimized.ll'
$directO0 = Join-Path $build 'workspace-direct-O0.ll'
$directO3 = Join-Path $build 'workspace-direct-O3.ll'
$null = Invoke-Checked $compilerPath @('build', $workspace, '--target', 'game', '--workspace', $childTarget, '--opt', '3', '--emit', 'optimized-llvm', '-o', $optimizedChild)
$null = Invoke-Checked $compilerPath @('build', $workspace, '--target', 'inspect', '--opt', '0', '--emit', 'optimized-llvm', '-o', $directO0)
$null = Invoke-Checked $compilerPath @('build', $workspace, '--target', 'inspect', '--opt', '3', '--emit', 'optimized-llvm', '-o', $directO3)
$inheritedHash = (Get-FileHash -LiteralPath $optimizedChild).Hash
if ($inheritedHash -cne (Get-FileHash -LiteralPath $directO0).Hash -or $inheritedHash -ceq (Get-FileHash -LiteralPath $directO3).Hash) {
    throw 'The nested artifact must use its nearest optimization override'
}

$sources = @{}
$levels = [ordered]@{ game = 3; preview = 0; inspect = 0; review = 3 }
try {
    foreach ($target in $levels.Keys) {
        $source = Join-Path $workspace "$target.dahl"
        $code = Get-Content -Raw -LiteralPath $source
        $sources[$source] = $code
        if ($target -eq 'game') {
            $code = $code.Replace('"preview", 0)', '"preview", build.optimization() - 3)')
        }
        $check = "comptime def verifyLevel():`n    meta.require(build.optimization() == $($levels[$target]), `"unexpected optimization in $target`")`n`ncomptime build:`n    build.check(verifyLevel)"
        [IO.File]::WriteAllText($source, $code.Replace('comptime build:', $check))
    }
    $null = Invoke-Checked $compilerPath @('build', $workspace, '--target', 'game', '--workspace', $childTarget, '--opt', '3', '--emit', 'optimized-llvm', '-o', $optimizedChild)
} finally {
    foreach ($source in $sources.Keys) {
        [IO.File]::WriteAllText($source, $sources[$source])
    }
}
Write-Output 'Verified workspace optimization inheritance, computed overrides, isolated validators, and selected LLVM settings'
$previewFile = Join-Path $workspace 'preview.dahl'
$previewSource = Get-Content -Raw -LiteralPath $previewFile
$workspaceDiagnostic = Join-Path $build 'workspace.stderr'
& $compilerPath build $workspace --target game --workspace 'preview-check/missing' -o $selectedExe 2> $workspaceDiagnostic
if ($LASTEXITCODE -eq 0 -or (Get-Content -Raw -LiteralPath $workspaceDiagnostic) -notmatch 'workspace path was not registered') {
    throw 'Expected a diagnostic for the missing workspace'
}
$reviewFile = Join-Path $workspace 'review.dahl'
$reviewSource = Get-Content -Raw -LiteralPath $reviewFile
$batchDir = (New-Item -ItemType Directory -Force (Join-Path $build 'batch')).FullName
$batchRoot = Join-Path $batchDir 'game.exe'
$batchChild = Join-Path $batchDir 'inspect.exe'
$batchIR = Join-Path $batchDir 'inspect.ll'
$batchArgs = @('build', $workspace, '--target', 'game', '--opt', '3', '--artifact', '.', 'native', $batchRoot,
    '--artifact', $childTarget, 'native', $batchChild, '--artifact', $childTarget, 'optimized-llvm', $batchIR)
$null = Invoke-Checked $compilerPath $batchArgs
$null = Invoke-Checked $batchRoot @()
if ((Invoke-Checked $batchChild @()) -cne 'Inspection ready' -or (Get-FileHash $batchIR).Hash -cne $inheritedHash) {
    throw 'Batched child artifacts must match individual workspace builds'
}
$previousBatch = @{}
foreach ($file in $batchRoot, $batchChild, $batchIR) { $previousBatch[$file] = (Get-FileHash $file).Hash }
$alias = Join-Path $batchDir '.\INSPECT.LL'
& $compilerPath build $workspace --target game --artifact $childTarget llvm $batchIR --artifact . llvm $alias 2> $workspaceDiagnostic
if ($LASTEXITCODE -eq 0 -or (Get-Content -Raw $workspaceDiagnostic) -notmatch 'duplicate artifact destination') { throw 'Expected rejection of aliased output names' }
Write-Output 'Rejected duplicate artifact destinations'
$newArtifact = Join-Path $batchDir 'new.ll'
& $compilerPath build $workspace --target game --artifact . llvm $batchIR --artifact 'preview-check/missing' llvm $newArtifact 2> $workspaceDiagnostic
if ($LASTEXITCODE -eq 0 -or (Get-Content -Raw $workspaceDiagnostic) -notmatch '\[workspace preview-check/missing\]') { throw 'Expected missing artifact workspace diagnostic' }
$missingDirectory = Join-Path $batchDir 'absent/new.ll'
& $compilerPath build $workspace --target game --artifact . llvm $batchIR --artifact $childTarget llvm $missingDirectory 2> $workspaceDiagnostic
if ($LASTEXITCODE -eq 0 -or (Get-Content -Raw $workspaceDiagnostic) -notmatch 'could not create an output temporary') { throw 'Expected artifact staging to fail' }
$locked = Join-Path $batchDir 'locked.ll'
[IO.File]::WriteAllText($locked, 'original')
$held = [IO.File]::Open($locked, 'Open', 'Read', 'Read')
try {
    & $compilerPath build $workspace --target game --artifact . llvm $batchIR --artifact . llvm $newArtifact --artifact $childTarget llvm $locked 2> $workspaceDiagnostic
    if ($LASTEXITCODE -eq 0 -or (Get-Content -Raw $workspaceDiagnostic) -notmatch 'could not publish artifact batch') { throw (Get-Content -Raw $workspaceDiagnostic) }
} finally {
    $held.Dispose()
}
if ((Test-Path $newArtifact) -or (Get-Content -Raw $locked) -cne 'original' -or @(Get-ChildItem $batchDir -Filter 'dhc*.tmp').Count -ne 0) {
    throw 'A failed publication must roll back new files and clean staging files'
}
foreach ($file in $previousBatch.Keys) {
    if ((Get-FileHash $file).Hash -cne $previousBatch[$file]) { throw "A failed batch changed $file" }
}
Write-Output 'Verified batch staging, nested outputs, and rollback after a locked destination'
[IO.File]::WriteAllText($reviewFile, $reviewSource.Replace('== meta.type<bool>()', '== meta.type<i32>()'))
& $compilerPath @batchArgs 2> $workspaceDiagnostic
if ($LASTEXITCODE -eq 0 -or (Get-Content -Raw $workspaceDiagnostic) -notmatch '\[workspace review-check\]') { throw 'Expected late validation failure for a batch' }
foreach ($file in $previousBatch.Keys) {
    if ((Get-FileHash $file).Hash -cne $previousBatch[$file]) { throw "A failed validator changed $file" }
}
& $compilerPath build $workspace --target game --workspace $childTarget -o $selectedExe 2> $workspaceDiagnostic
if ($LASTEXITCODE -eq 0 -or (Get-Content -Raw -LiteralPath $workspaceDiagnostic) -notmatch '\[workspace review-check\]') {
    throw 'Expected the later workspace validator to fail'
}
if ((Get-FileHash -LiteralPath $selectedExe).Hash -ne $selectedHash) {
    throw 'A failed build replaced the previously selected artifact'
}
[IO.File]::WriteAllText($reviewFile, $reviewSource)
Write-Output 'Verified selected workspace artifacts, direct-target IR equality, and preservation on a late validation failure'

[IO.File]::WriteAllText($previewFile, $previewSource.Replace('== meta.type<u32>()', '== meta.type<i32>()'))
& $compilerPath build $workspace --target game -o $workspaceExe 2> $workspaceDiagnostic
$workspaceError = Get-Content -Raw -LiteralPath $workspaceDiagnostic
if ($LASTEXITCODE -eq 0 -or $workspaceError -notmatch '\[workspace preview-check\]' -or $workspaceError -notmatch 'preview uses its own score type') {
    throw "Unexpected child workspace result. $workspaceError"
}
if ((Get-FileHash -LiteralPath $workspaceExe).Hash -ne $workspaceHash) {
    throw 'A failed child workspace check replaced the previous executable'
}
$null = Invoke-Checked $workspaceExe @()
Write-Output 'Verified child workspace isolation, diagnostics, and preservation of the previous executable'

[IO.File]::WriteAllText($previewFile, $previewSource)
$inspectionFile = Join-Path $workspace 'inspect.dahl'
$inspectionSource = Get-Content -Raw -LiteralPath $inspectionFile
[IO.File]::WriteAllText($inspectionFile, $inspectionSource.Replace('== meta.type<bool>()', '== meta.type<i32>()'))
& $compilerPath build $workspace --target game -o $workspaceExe 2> $workspaceDiagnostic
$workspaceError = Get-Content -Raw -LiteralPath $workspaceDiagnostic
if ($LASTEXITCODE -eq 0 -or $workspaceError -notmatch '\[workspace preview-check/inspect-check\]' -or $workspaceError -notmatch 'inspection uses its own score type') {
    throw "Unexpected nested workspace result. $workspaceError"
}
if ((Get-FileHash -LiteralPath $workspaceExe).Hash -ne $workspaceHash) {
    throw 'A failed nested workspace check replaced the previous executable'
}
[IO.File]::WriteAllText($inspectionFile, $inspectionSource.Replace('build.check(verifyInspection)', 'build.workspace("back", "game")'))
& $compilerPath build $workspace --target game -o $workspaceExe 2> $workspaceDiagnostic
$workspaceError = Get-Content -Raw -LiteralPath $workspaceDiagnostic
if ($LASTEXITCODE -eq 0 -or $workspaceError -notmatch '\[workspace preview-check/inspect-check\]' -or $workspaceError -notmatch 'child workspace cycle selects an ancestor target') {
    throw "Unexpected ancestor cycle result. $workspaceError"
}
$gameFile = Join-Path $workspace 'game.dahl'
$gameSource = Get-Content -Raw -LiteralPath $gameFile
[IO.File]::WriteAllText($gameFile, $gameSource.Replace('"preview-check", "preview"', '"game-check", "game"'))
& $compilerPath build $workspace --target game -o $workspaceExe 2> $workspaceDiagnostic
if ($LASTEXITCODE -eq 0 -or (Get-Content -Raw -LiteralPath $workspaceDiagnostic) -notmatch 'a child workspace cannot select its parent target') {
    throw "Unexpected workspace cycle result. $(Get-Content -Raw -LiteralPath $workspaceDiagnostic)"
}
Write-Output 'Verified nested workspace failure paths and rejection of ancestor cycles and self-targets'

$declaredTest = (New-Item -ItemType Directory -Path (Join-Path $build ("declared-" + [guid]::NewGuid().ToString('N').Substring(0, 8)))).FullName
$declaredBundle = Join-Path $declaredTest 'bundle'
Copy-Item -Recurse (Join-Path $root 'examples/declared-outputs') $declaredBundle
$declaredRoot = Join-Path $declaredTest 'out'
$null = New-Item -ItemType Directory -Path (Join-Path $declaredRoot 'tools')
$declaredArgs = @('build', $declaredBundle, '--target', 'game', '--output-root', $declaredRoot)
$declaredIR = Join-Path $declaredRoot 'preview.ll'
$declaredReport = Join-Path $declaredRoot 'tools/report.exe'
$requestedIR = Join-Path $declaredTest 'preview-requested.ll'
$null = Invoke-Checked $compilerPath ($declaredArgs + @('--artifact', 'preview', 'optimized-llvm', $requestedIR))
if ((Invoke-Checked $declaredReport @()) -cne 'Report ready' -or
    (Get-FileHash -LiteralPath $declaredIR).Hash -ne (Get-FileHash -LiteralPath $requestedIR).Hash) {
    throw 'Declared outputs must use the selected workspace and its effective optimization.'
}
$declaredGame = Join-Path $declaredRoot 'game.ll'
$declaredGameHash = (Get-FileHash -LiteralPath $declaredGame).Hash
$declaredReportHash = (Get-FileHash -LiteralPath $declaredReport).Hash
$declaredGameSource = Join-Path $declaredBundle 'game.dahl'
$declaredGameCode = [IO.File]::ReadAllText($declaredGameSource)
$declaredReportSource = Join-Path $declaredBundle 'report.dahl'
$declaredReportCode = [IO.File]::ReadAllText($declaredReportSource)

function Reject-DeclaredOutput([string[]]$Arguments, [string]$Expected) {
    & $compilerPath @Arguments 2> $workspaceDiagnostic
    $actual = Get-Content -Raw -LiteralPath $workspaceDiagnostic
    if ($LASTEXITCODE -eq 0 -or $actual -notmatch [regex]::Escape($Expected)) {
        throw "Unexpected build.output result. $actual"
    }
}

Reject-DeclaredOutput @('build', $declaredBundle, '--target', 'game', '-o', (Join-Path $declaredTest 'ungranted.exe')) 'build.output requires --output-root DIR'
Reject-DeclaredOutput ($declaredArgs + @('--artifact', '.', 'llvm', $declaredGame)) 'duplicate artifact destination'
$outsideRoot = (New-Item -ItemType Directory -Path (Join-Path $declaredTest 'outside')).FullName
$junctionsAvailable = $true
try {
    $null = New-Item -ItemType Junction -Path (Join-Path $declaredRoot 'outside') -Target $outsideRoot
    $null = New-Item -ItemType Junction -Path (Join-Path $declaredRoot 'inside') -Target (Join-Path $declaredRoot 'tools')
} catch [UnauthorizedAccessException], [ComponentModel.Win32Exception] {
    if ($_.Exception -is [ComponentModel.Win32Exception] -and $_.Exception.NativeErrorCode -notin 5, 1314) {
        throw
    }
    $junctionsAvailable = $false
    Write-Output 'Skipped junction tests because this process cannot create junctions'
}
foreach ($case in @(
    @{ Path = '../escaped.ll'; Error = 'build paths require relative names' }
    @{ Path = 'C:/escaped.ll'; Error = 'build paths require relative names' }
    @{ Path = 'tools//escaped.ll'; Error = 'build paths require nonempty components' }
    @{ Path = 'missing/escaped.ll'; Error = 'could not resolve the build output directory' }
    @{ Path = 'GAME.LL'; Error = 'duplicate artifact destination' }
)) {
    [IO.File]::WriteAllText($declaredReportSource, $declaredReportCode.Replace('tools/report.exe', $case.Path))
    Reject-DeclaredOutput $declaredArgs $case.Error
}
if ($junctionsAvailable) {
    [IO.File]::WriteAllText($declaredReportSource, $declaredReportCode.Replace('tools/report.exe', 'outside/escaped.ll'))
    Reject-DeclaredOutput $declaredArgs '[workspace preview/report] dahlc-native: declared build output resolves outside --output-root'
    [IO.File]::WriteAllText($declaredReportSource, $declaredReportCode.Replace('tools/report.exe', 'inside/report.exe'))
    Reject-DeclaredOutput ($declaredArgs + @('--artifact', 'preview/report', 'native', $declaredReport)) 'duplicate artifact destination'
}
[IO.File]::WriteAllText($declaredReportSource, $declaredReportCode.Replace('build.output("native", "tools/report.exe")', 'pass').Replace('    meta.require', "    build.output(`"native`", `"tools/report.exe`")`n    meta.require"))
Reject-DeclaredOutput $declaredArgs 'build.output can register only in the selected root module'
[IO.File]::WriteAllText($declaredReportSource, $declaredReportCode.Replace('"native"', '"archive"'))
Reject-DeclaredOutput $declaredArgs 'expected a build output format'
[IO.File]::WriteAllText($declaredReportSource, $declaredReportCode.Replace('== 0', '== 3'))
Reject-DeclaredOutput $declaredArgs 'report inherits the preview optimization level'
[IO.File]::WriteAllText($declaredReportSource, $declaredReportCode)
[IO.File]::WriteAllText($declaredGameSource, $declaredGameCode.Replace('Game ready', 'Game rebuilt'))

$declaredLock = [IO.File]::Open($declaredReport, 'Open', 'Read', 'Read')
try {
    Reject-DeclaredOutput $declaredArgs 'could not publish artifact batch'
} finally {
    $declaredLock.Dispose()
}
if ((Get-FileHash -LiteralPath $declaredGame).Hash -ne $declaredGameHash -or
    (Get-FileHash -LiteralPath $declaredReport).Hash -ne $declaredReportHash -or
    (Get-ChildItem -LiteralPath $outsideRoot) -or
    (Get-ChildItem -LiteralPath $declaredRoot, (Join-Path $declaredRoot 'tools') -Filter 'dhc*.tmp')) {
    throw 'A failed build modified declared outputs, escaped its output root, or left staging files.'
}
Write-Output 'Verified declared workspace outputs, path confinement, conflict checks, and publication rollback'

$observerBundle = Join-Path $build 'emission-observers'
Copy-Item -Recurse (Join-Path $root 'examples/emission-observers') $observerBundle
$observerOutput = (New-Item -ItemType Directory -Path (Join-Path $build 'observer-output') -Force).FullName
$observerGame = Join-Path $observerOutput 'game.ll'
$observerReport = Join-Path $observerOutput 'report.exe'
$observerObject = Join-Path $observerOutput 'game.obj'
$observerArgs = @('build', $observerBundle, '--target', 'game', '--opt', '3', '--output-root', $observerOutput)
$null = Invoke-Checked $compilerPath $observerArgs
if ((Invoke-Checked $observerReport @()) -cne 'Report ready') {
    throw 'Unexpected output from the observed executable'
}
$observerGameSource = Join-Path $observerBundle 'game.dahl'
$observerReportSource = Join-Path $observerBundle 'report.dahl'
$observerGameCode = [IO.File]::ReadAllText($observerGameSource)
$observerReportCode = [IO.File]::ReadAllText($observerReportSource)
$escapedReport = $observerReport.Replace('\', '\\')
$inspectGame = @'
comptime def inspectGame():
    meta.require(build.optimization() == 3, "expected the root optimization level")
    meta.require(build.artifactCount() == 2, "expected two game artifacts")
    meta.require(build.artifactFormat(0) == "object", "expected the requested object first")
    meta.require(build.artifactFormat(1) == "llvm", "expected the declared IR second")
'@
$checkedGameCode = [regex]::Replace($observerGameCode, '(?s)comptime def inspectGame\(\):.*?(?=\r?\n\r?\ncomptime build:)', $inspectGame)
$pathCheckedReportCode = $observerReportCode.Replace('build.artifactPath(0).byteLen() > 0', "build.artifactPath(0) == `"$escapedReport`"")
[IO.File]::WriteAllText($observerGameSource, $checkedGameCode)
[IO.File]::WriteAllText($observerReportSource, $pathCheckedReportCode)
$batchObserverArgs = $observerArgs + @('--artifact', '.', 'object', $observerObject)
$null = Invoke-Checked $compilerPath $batchObserverArgs
$reportLength = (Get-Item -LiteralPath $observerReport).Length
$checkedReportCode = $pathCheckedReportCode.Replace('build.artifactSize(0) > 0', "build.artifactSize(0) == $reportLength")
[IO.File]::WriteAllText($observerReportSource, $checkedReportCode)
$null = Invoke-Checked $compilerPath $batchObserverArgs
$observerGameHash = (Get-FileHash -LiteralPath $observerGame).Hash
$observerReportHash = (Get-FileHash -LiteralPath $observerReport).Hash

[IO.File]::WriteAllText($observerGameSource, $checkedGameCode.Replace('Game ready', 'Game rebuilt'))
[IO.File]::WriteAllText($observerReportSource, $checkedReportCode.Replace('build.optimization() == 0', 'build.optimization() == 2'))
$unpublishedObject = Join-Path $observerOutput 'unpublished.obj'
Reject-DeclaredOutput ($observerArgs + @('--artifact', '.', 'object', $unpublishedObject)) 'expected an unoptimized report'
if ((Get-Content -Raw -LiteralPath $workspaceDiagnostic) -notmatch '\[workspace report\].*report\.dahl:[0-9]+:[0-9]+: error: compile-time assertion failed' -or
    (Get-FileHash -LiteralPath $observerGame).Hash -ne $observerGameHash -or
    (Get-FileHash -LiteralPath $observerReport).Hash -ne $observerReportHash -or
    (Test-Path -LiteralPath $unpublishedObject) -or
    (Get-ChildItem -LiteralPath $observerOutput -Filter 'dhc*.tmp')) {
    throw 'A failing child observer must diagnose its workspace and preserve the whole batch'
}

$singleChild = Join-Path $observerOutput 'child.exe'
$singleChildName = $singleChild.Replace('\', '\\')
[IO.File]::WriteAllText($observerGameSource, ($checkedGameCode -replace '(?m)^    build\.output[^\r\n]*\r?\n', ''))
$singleReportCode = $pathCheckedReportCode.Replace($escapedReport, $singleChildName) -replace '(?m)^    build\.output[^\r\n]*\r?\n', ''
[IO.File]::WriteAllText($observerReportSource, $singleReportCode)
$null = Invoke-Checked $compilerPath @('build', $observerBundle, '--target', 'game', '--workspace', 'report', '-o', $singleChild)
if ((Invoke-Checked $singleChild @()) -cne 'Report ready') {
    throw 'Unexpected output from the observed --workspace executable'
}
Write-Output 'Verified emission descriptors, workspace isolation, and preservation after a failing observer'

Reject 'artifact-query-in-validator' @'
comptime def checkPhase():
    meta.require(build.artifactCount() == 0, "no outputs")

comptime build:
    build.check(checkPhase)

def main():
    pass
'@ 'build artifact queries require an emission observer'

Reject 'duplicate-observer' @'
comptime def inspect():
    pass

comptime build:
    build.observe(inspect)
    build.observe(inspect)

def main():
    pass
'@ 'build observer is already registered'

Reject 'observer-out-of-bounds' @'
comptime def inspect():
    meta.require(build.artifactSize(1) == 0, "expected a second artifact")

comptime build:
    build.observe(inspect)

def main():
    pass
'@ 'build artifact index is out of range'

Reject 'observer-registers-output' @'
comptime def inspect():
    build.output("llvm", "extra.ll")

comptime build:
    build.observe(inspect)

def main():
    pass
'@ 'build.output can register only in the selected root module'

$inputBundle = Join-Path $build 'build-inputs'
Copy-Item -Recurse (Join-Path $root 'examples/build-inputs') $inputBundle
$inputSource = Join-Path $inputBundle 'game.dahl'
$inputCode = [IO.File]::ReadAllText($inputSource)
$inputProfile = Join-Path $inputBundle 'config/profile.txt'
$inputExe = Join-Path $build 'profile.exe'
$inputArgs = @('build', $inputBundle, '--target', 'game', '-o', $inputExe)
$savedInputTrace = $env:DAHL_BUILD_INPUT_TRACE
$profileTrace = Join-Path $build 'profile-trace.txt'
try {
    $env:DAHL_BUILD_INPUT_TRACE = '1'
    & $compilerPath @inputArgs 2> $profileTrace
    if ($LASTEXITCODE -ne 0) {
        throw "Declared profile failed. $(Get-Content -Raw -LiteralPath $profileTrace)"
    }
    $profileHash = (Get-FileHash -LiteralPath $inputProfile).Hash.ToLowerInvariant()
    $traceLines = @(Get-Content -LiteralPath $profileTrace)
    if ($traceLines.Count -ne 1 -or $traceLines[0] -cne "dahl build input: config/profile.txt sha256=$profileHash" -or
        (Invoke-Checked $inputExe @()) -cne 'Build profile checked') {
        throw 'Text, bytes, and digest queries should reuse one snapshot and report its SHA-256'
    }
} finally {
    $env:DAHL_BUILD_INPUT_TRACE = $savedInputTrace
}
$previousProfileExe = (Get-FileHash -LiteralPath $inputExe).Hash
$vectors = [System.Collections.Generic.List[string]]::new()
$vectors.Add('comptime build:')
$vectors.Add('    build.input("unused.txt")')
foreach ($size in 0, 1, 3, 55, 56, 63, 64, 65, 119, 120, 127, 128, 129, 1024, 16384) {
    $relative = "config/vector-$size.bin"
    $file = Join-Path $inputBundle $relative
    $content = [byte[]]::new($size)
    for ($index = 0; $index -lt $size; $index++) {
        $content[$index] = ($index * 29 + 255) -band 255
    }
    [IO.File]::WriteAllBytes($file, $content)
    $digest = (Get-FileHash -LiteralPath $file).Hash.ToLowerInvariant()
    $vectors.Add("    build.input(`"$relative`")")
    $vectors.Add("    meta.require(build.inputDigest(`"$relative`") == `"$digest`", `"SHA-256 vector $size`")")
    $vectors.Add("    meta.require(build.readBytes(`"$relative`").len() == $size, `"snapshot size $size`")")
    if ($size -gt 0) {
        $last = $size - 1
        $byte = $content[$last]
        $vectors.Add(('    meta.require(build.readBytes("{0}")[{1}] == {2}u8, "snapshot byte {3}")' -f $relative, $last, $byte, $size))
    }
}
[IO.File]::WriteAllBytes((Join-Path $inputBundle 'config/utf8.txt'), [byte[]](99, 97, 102, 195, 169))
$vectors.Add('    build.input("config/utf8.txt")')
$vectors.Add('    meta.require(build.readText("config/utf8.txt").scalarLen() == 4, "four UTF-8 scalars")')
$vectors.Add('')
$vectors.Add('def main():')
$vectors.Add('    pass')
[IO.File]::WriteAllLines($inputSource, $vectors)
$null = Invoke-Checked $compilerPath @('build', $inputBundle, '--target', 'game', '--emit', 'llvm', '-o', (Join-Path $build 'profile-vectors.ll'))

[IO.File]::WriteAllText($inputSource, ($inputCode -replace '(?m)^    build\.input[^\r\n]*\r?\n', ''))
Reject-DeclaredOutput $inputArgs 'build input must be declared first in this workspace'
[IO.File]::WriteAllText($inputSource, $inputCode.Replace('    build.check(verifyProfile)', "    build.input(`"config/PROFILE.txt`")`n    build.check(verifyProfile)"))
Reject-DeclaredOutput $inputArgs 'build input was already declared'
[IO.File]::WriteAllText($inputSource, $inputCode.Replace('config/profile.txt', '../profile.txt'))
Reject-DeclaredOutput $inputArgs 'build paths require relative names'
[IO.File]::WriteAllText($inputSource, $inputCode.Replace('config/profile.txt', 'config/missing.txt'))
Reject-DeclaredOutput $inputArgs 'could not open the declared build input as a regular file'
[IO.File]::WriteAllText($inputSource, $inputCode.Replace('config/profile.txt', 'config'))
Reject-DeclaredOutput $inputArgs 'could not open the declared build input as a regular file'
[IO.File]::WriteAllText($inputSource, $inputCode.Replace('build.check(verifyProfile)', 'build.observe(verifyProfile)'))
Reject-DeclaredOutput $inputArgs 'build input reads require a build block or registered validator'
[IO.File]::WriteAllText($inputSource, $inputCode)
$initialProfile = [IO.File]::ReadAllBytes($inputProfile)
[IO.File]::WriteAllBytes($inputProfile, [byte[]](255, 0))
Reject-DeclaredOutput $inputArgs 'declared build input is not valid UTF-8 text'
[IO.File]::WriteAllBytes($inputProfile, [byte[]]::new(16385))
Reject-DeclaredOutput $inputArgs 'declared build input exceeds 16384 bytes'
[IO.File]::WriteAllBytes($inputProfile, $initialProfile)
$heldInput = [IO.File]::Open($inputProfile, 'Open', 'Write', 'ReadWrite')
try {
    Reject-DeclaredOutput $inputArgs 'could not open the declared build input as a regular file'
} finally {
    $heldInput.Dispose()
}
if ($junctionsAvailable) {
    $outsideInputs = (New-Item -ItemType Directory -Path (Join-Path $build 'outside-inputs') -Force).FullName
    Copy-Item -LiteralPath $inputProfile -Destination $outsideInputs
    $null = New-Item -ItemType Junction -Path (Join-Path $inputBundle 'outside') -Target $outsideInputs
    $null = New-Item -ItemType Junction -Path (Join-Path $inputBundle 'inside') -Target (Split-Path $inputProfile)
    [IO.File]::WriteAllText($inputSource, $inputCode.Replace('config/profile.txt', 'outside/profile.txt'))
    Reject-DeclaredOutput $inputArgs 'declared build input resolves outside its bundle root'
    [IO.File]::WriteAllText($inputSource, $inputCode.Replace('config/profile.txt', 'inside/profile.txt'))
    $null = Invoke-Checked $compilerPath @('build', $inputBundle, '--target', 'game', '--emit', 'llvm', '-o', (Join-Path $build 'profile-inside.ll'))
}

$inputManifest = Join-Path $inputBundle 'bundle.toml'
[IO.File]::AppendAllText($inputManifest, "`npreview = `"preview.dahl`"`n")
[IO.File]::WriteAllText($inputSource, $inputCode.Replace('    build.check(verifyProfile)', "    build.check(verifyProfile)`n    build.workspace(`"preview`", `"preview`")"))
$previewInput = Join-Path $inputBundle 'preview.dahl'
$previewInputCode = @'
comptime build:
    meta.require(build.readBytes("config/profile.txt").len() == 7, "preview profile size")

def main():
    pass
'@
[IO.File]::WriteAllText($previewInput, $previewInputCode)
Reject-DeclaredOutput $inputArgs 'build input must be declared first in this workspace'
if ((Get-Content -Raw -LiteralPath $workspaceDiagnostic) -notmatch '\[workspace preview\]' -or
    (Get-FileHash -LiteralPath $inputExe).Hash -ne $previousProfileExe) {
    throw 'A child must declare its own inputs and a failed child must preserve the previous output'
}
[IO.File]::WriteAllText($previewInput, $previewInputCode.Replace('comptime build:', "comptime build:`n    build.input(`"config/profile.txt`")"))
$null = Invoke-Checked $compilerPath $inputArgs
Write-Output 'Verified declared build input snapshots, SHA-256 vectors, phase checks, and workspace isolation'

Reject 'build-input-without-bundle' @'
comptime build:
    build.input("config.txt")

def main():
    pass
'@ 'build.input requires an explicit bundle.toml'

$treeIR = Join-Path $build 'stack-tree.ll'
$null = Invoke-Checked $compilerPath @('build', (Join-Path $root $examples['parallel-tree']), '--emit', 'llvm', '-o', $treeIR)
$tree = [regex]::Match((Get-Content -Raw -LiteralPath $treeIR), '(?m)^define internal i32 @dahl\.bulk\.stackTree\.[0-9]+\([^\r\n]*\{[\s\S]*?^\}')
if (!$tree.Success -or $tree.Value -notmatch '@llvm.ctlz.i64' -or $tree.Value -match 'alloca|@dahl_native_') {
    throw 'The depth-first tree helper must use native stack frames without scratch, heap, or pool calls'
}
Write-Output 'Verified depth-first tree lowering in direct LLVM IR'

$graphIR = Join-Path $build 'metadata-graph.ll'
$null = Invoke-Checked $compilerPath @('build', (Join-Path $root $examples.cavern), '--emit', 'llvm', '-o', $graphIR)
$graphCode = Get-Content -Raw -LiteralPath $graphIR
if ($graphCode -match 'verifyImports|axisMetadata|fixedBonus' -or $graphCode -notmatch '(?m)^define [^\r\n]+axisValue\(' -or $graphCode -notmatch '(?m)^define i32 [^\r\n]+addBonus\(') {
    throw 'Compile-time validators and generators must erase while their requested exports are emitted'
}
Write-Output 'Verified compile-time metadata and builder erasure'

$reflectedIR = Join-Path $build 'runtime-reflection.ll'
$null = Invoke-Checked $compilerPath @('build', (Join-Path $root $examples['runtime-reflection']), '--emit', 'llvm', '-o', $reflectedIR)
$reflectedCode = Get-Content -Raw -LiteralPath $reflectedIR
if ([regex]::Matches($reflectedCode, '(?m)^@dahl\.typeinfo\.\d+ = private constant').Count -ne 3 -or
    $reflectedCode -match 'hiddenScore|hiddenFlag|hiddenFromDescriptor' -or
    $reflectedCode -notmatch 'icmp uge i64') {
    throw 'Runtime reflection must emit only opted-in descriptors, omit private names, and check member indexes'
}
Write-Output 'Verified runtime descriptor selection, privacy, and index guards in LLVM IR'

$fusedIR = Join-Path $build 'parallel-fusion.ll'
$null = Invoke-Checked $compilerPath @('build', (Join-Path $root $examples['parallel-fusion']), '--emit', 'optimized-llvm', '-o', $fusedIR)
$fused = [regex]::Match((Get-Content -Raw -LiteralPath $fusedIR), '(?m)^define[^\r\n]*@dahl_m0_fused\([\s\S]*?^\}')
if (!$fused.Success -or $fused.Value -notmatch '<[0-9]+ x i32>' -or $fused.Value -match '@dahl_native_(alloc|free|thread)|\balloca\b') {
    throw 'The fused plan must vectorize without materializing an intermediate allocation'
}
$stagedIR = Join-Path $build 'comptime.ll'
$null = Invoke-Checked $compilerPath @('build', (Join-Path $root $examples['comptime']), '--emit', 'llvm', '-o', $stagedIR)
if ((Get-Content -Raw -LiteralPath $stagedIR) -match '(?m)^define[^\r\n]*@dahl_m0_fibonacci\(') {
    throw 'A compile-time-only definition appeared in runtime LLVM IR'
}
Write-Output 'Verified fused vector lowering and compile-time definition erasure'

$aggregateIR = Join-Path $build 'comptime-aggregates.ll'
$null = Invoke-Checked $compilerPath @('build', (Join-Path $root $examples['comptime-aggregates']), '--emit', 'llvm', '-o', $aggregateIR)
$aggregateCode = Get-Content -Raw -LiteralPath $aggregateIR
$reifiedBody = [regex]::Match($aggregateCode, '(?m)^define[^\r\n]*@dahl_m0_loadActor\([^\r\n]*\{[\s\S]*?^\}')
if ($aggregateCode -match '(?m)^define[^\r\n]*@dahl_m0_(initialActor|points|boxed)\(' -or
    !$reifiedBody.Success -or $reifiedBody.Value -notmatch 'insertvalue' -or $reifiedBody.Value -match '@dahl_native_(alloc|require|free)') {
    throw 'Compile-time aggregates must reify as ordinary inline values without runtime evaluator or heap calls'
}
$modeIR = Join-Path $build 'multiple-modes.ll'
$null = Invoke-Checked $compilerPath @('build', (Join-Path $root $examples['write-mode']), '--emit', 'llvm', '-o', $modeIR)
if ((Get-Content -Raw -LiteralPath $modeIR) -notmatch '(?m)^define[^\r\n]*@dahl_m0_writeTransformed\(ptr %arg0, i64 %len0, ptr %arg1\)') {
    throw 'Mode variables must erase to the existing mutable-slice and callable ABI'
}
Write-Output 'Verified aggregate reification and mixed mode erasure in LLVM IR'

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
    if ($warnings.Count -ne 3 -or $warnings[0] -notmatch "'scroe'.*'score'" -or
        $warnings[1] -notmatch "'toatl'.*'total'" -or $warnings[2] -notmatch "'cuont'.*'count'") {
        throw "Unexpected local spelling warnings. $warnings"
    }
    if ((Invoke-Checked $warningProgram @()) -cne '10 13 30 10 0 10 14') {
        throw 'A local spelling warning changed the compiled program'
    }
    Write-Output "Verified scoped spelling diagnostics for runtime, compile-time, and quoted locals at -O$optimization"
}

$bundles = (New-Item -Force -ItemType Directory -Path (Join-Path $build 'bad-bundles')).FullName
Copy-Item (Join-Path $root 'examples/shared-bundles/*') $bundles -Recurse -Force
$cavern = Join-Path $bundles 'cavern'
$cavernSource = Join-Path $cavern 'src/main.dahl'
$manifest = Join-Path $bundles 'gameMath/bundle.toml'
$cavernCode = Get-Content -Raw $cavernSource
$errorFile = Join-Path $build 'bundle.stderr'
$privateField = $cavernCode.Replace('return splice<i32>(sample)', 'return weights.hidden')
Set-Content $cavernSource $privateField -Encoding ascii
& $compilerPath build $cavern --emit llvm -o (Join-Path $build 'bad-bundle.ll') 2> $errorFile
if ($LASTEXITCODE -eq 0 -or (Get-Content -Raw $errorFile) -notmatch 'record field is private or internal') { throw (Get-Content -Raw $errorFile) }
Write-Output 'Rejected a private field read in a foreign quotation'
$localName = $cavernCode.Replace('const name: text @ global = displayName("Cavern")', 'const owner = f"Cavern{1}"' + "`n    const name = displayName(owner.asText())")
Set-Content $cavernSource $localName -Encoding ascii
& $compilerPath build $cavern --emit llvm -o (Join-Path $build 'bad-bundle.ll') 2> $errorFile
if ($LASTEXITCODE -eq 0 -or (Get-Content -Raw $errorFile) -notmatch "mode 'global' requires program-lifetime backing") { throw (Get-Content -Raw $errorFile) }
Write-Output 'Rejected an imported global call with a locally backed view'
$erasedGlobal = $cavernCode.Replace('const callback = displayName', 'const callback: def(text) returns text = displayName')
Set-Content $cavernSource $erasedGlobal -Encoding ascii
& $compilerPath build $cavern --emit llvm -o (Join-Path $build 'bad-bundle.ll') 2> $errorFile
if ($LASTEXITCODE -eq 0 -or (Get-Content -Raw $errorFile) -notmatch 'a callable cannot add a global requirement to a parameter') { throw (Get-Content -Raw $errorFile) }
Write-Output 'Rejected erasure of an imported callable global parameter'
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
foreach ($example in 'strings', 'references', 'arena', 'workers', 'tasks', 'formatted-strings', 'result-cleanup', 'parallel-pool', 'continuations', 'recursive-handlers', 'parallel-prefixes', 'owned-handler-payload', 'parallel-indexed', 'owned-handler-arrays', 'parallel-structured', 'borrowed-handler-text', 'parallel-tree', 'bindings', 'runtime-reflection', 'floating-handlers') {
    $auditMode++
    $runtimeSource.Replace('constant auditMode: i32 = 0', "constant auditMode: i32 = $auditMode") |
        Set-Content -LiteralPath $auditSource -Encoding ascii
    $null = Invoke-Checked $compilerPath @('build', $auditSource, '--platform-source', '--emit', 'object', '-o', $auditObject)
    $null = Invoke-Checked $compilerPath @('archive', '-o', $auditArchive, $auditObject, $auditStartup)
    $source = $examples[$example]
    if ($example -eq 'result-cleanup') { $source = 'bootstrap/tests/error-handling.dahl' }
    $allowedImports = @('KERNEL32.DLL')
    if ($example -in 'continuations', 'recursive-handlers', 'owned-handler-payload', 'owned-handler-arrays', 'borrowed-handler-text', 'floating-handlers') { $allowedImports += 'KERNELBASE.DLL' }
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
