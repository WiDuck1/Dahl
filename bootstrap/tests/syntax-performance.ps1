param(
    [Parameter(Mandatory = $true)][string]$Baseline,
    [string]$Compiler = (Join-Path $PSScriptRoot '..\..\bin\dahlc-native.exe'),
    [string]$WorkDir = (Join-Path $PSScriptRoot '..\..\build\syntax-performance'),
    [ValidateRange(30, 200)][int]$Rounds = 30,
    [ValidateRange(20, 500)][int]$MinimumBatchMs = 80
)

$ErrorActionPreference = 'Stop'
$baselineCompiler = (Resolve-Path -LiteralPath $Baseline).Path
$candidateCompiler = (Resolve-Path -LiteralPath $Compiler).Path
$build = (New-Item -ItemType Directory -Path $WorkDir -Force).FullName
$previousCache = $env:DAHL_CACHE
$env:DAHL_CACHE = '0'

function Build([string]$Tool, [string]$Source, [string]$Mode, [string]$Destination, [int]$Optimization) {
    $options = @()
    if ($Mode -ne 'native') { $options += '--library' }
    & $Tool build $Source @options --opt $Optimization --emit $Mode -o $Destination
    if ($LASTEXITCODE -ne 0) { throw "The build failed for $Destination" }
}

function Assert-Identical([string]$First, [string]$Second) {
    if ((Get-FileHash -LiteralPath $First).Hash -cne (Get-FileHash -LiteralPath $Second).Hash) {
        throw "Artifacts differ. Inspect $First and $Second"
    }
}

function EquivalentIR([string]$Path) {
    $names = @{}
    return [regex]::Replace([IO.File]::ReadAllText($Path), '@\.text\.\d+', {
        param($match)
        if (!$names.ContainsKey($match.Value)) { $names[$match.Value] = $names.Count }
        return '@.text.' + $names[$match.Value]
    })
}

function SpellOut([string]$Code) {
    return $Code.Replace('ref mut Counter', 'ref mutable Counter').
        Replace('borrow mut ', 'borrow mutable ').
        Replace('mut slice<u32>', 'mutableSlice<u32>').
        Replace('mut slice<f32>', 'mutableSlice<f32>').
        Replace('score += value', 'score = score + value').
        Replace('frame += 1', 'frame = frame + 1').
        Replace('amount = 3', '3').
        Replace('.err(.empty)', 'result.err(checkError.empty)').
        Replace('return .err(', 'return result.err(').
        Replace('return .ok(', 'return result.ok(').
        Replace('case .ok(', 'case result.ok(').
        Replace('case .err(', 'case result.err(').
        Replace('value = value, callback = first', 'value, first')
}

function Legacy-Workload([string]$Code, [int]$Scenario) {
    if ($Scenario -eq 1) {
        $fused = @'
pure def bump(value: u32) returns u32:
    return wrappingAdd(value, 1)

def fusedStep(input: slice<u32>, output: mut slice<u32>) uses mutation:
    const once = par.map(par.input(input), bump)
    par.writeInto(par.map(once, bump), move output)

'@
        return [regex]::Replace($Code, '(?s)def fusedStep.*?(?=def fused\()', $fused + [char]10)
    }
    if ($Scenario -eq 2) {
        $pool = @'
pure def bump(value: u32) returns u32:
    return wrappingAdd(value, 1)

def poolStep(workers: ref mut pool, values: ref mut array<u32>, midpoint: usize) uses threads, mutation:
    grain = midpoint
    if grain == 0:
        grain = 1
    par.mapInPlaceOn(move workers, values.asMutableSlice(), bump, grain)

'@
        return [regex]::Replace($Code, '(?s)def bumpChunk.*?(?=def pooled\()', $pool + [char]10)
    }
    return $Code
}

function Measure-Batch([string]$Executable) {
    $start = [Diagnostics.ProcessStartInfo]::new($Executable)
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardOutput = $true
    $process = [Diagnostics.Process]::Start($start)
    try {
        if ($process.StandardOutput.ReadLine() -cne 'ready') { throw "Setup failed for $Executable" }
        $timer = [Diagnostics.Stopwatch]::StartNew()
        $done = $process.StandardOutput.ReadLine()
        $timer.Stop()
        $process.WaitForExit()
        if ($done -cne 'done' -or $process.ExitCode -ne 0) { throw "Workload validation failed for $Executable" }
        return $timer.Elapsed.TotalMilliseconds
    } finally {
        $process.Dispose()
    }
}

function Percentile([double[]]$Values, [double]$P) {
    $sorted = @($Values | Sort-Object)
    return $sorted[[int][Math]::Ceiling($P * $sorted.Count) - 1]
}

function Compare-Timings([double[]]$Before, [double[]]$After, [double]$P, [double]$Threshold) {
    $random = [Random]::new(65)
    $ratios = @(for ($sample = 0; $sample -lt 1000; $sample++) {
        $draw = @(for ($i = 0; $i -lt $Before.Count; $i++) { $random.Next($Before.Count) })
        $a = @(foreach ($i in $draw) { $Before[$i] })
        $b = @(foreach ($i in $draw) { $After[$i] })
        ((Percentile $b $P) / (Percentile $a $P) - 1) * 100
    })
    $lower = Percentile $ratios .025
    $upper = Percentile $ratios .975
    $status = 'inconclusive'
    if ($upper -le $Threshold) { $status = 'within threshold' }
    if ($lower -gt $Threshold) { $status = 'above threshold' }
    "p$([int]($P * 100)): baseline {0:F2} ms, candidate {1:F2} ms, slowdown CI [{2:F1}%, {3:F1}%] ({4})" -f
        (Percentile $Before $P), (Percentile $After $P), $lower, $upper, $status
}

try {
    $short = Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot 'syntax-equivalence.dahl')
    $explicit = SpellOut $short
    $source = Join-Path $build 'syntax.dahl'
    foreach ($optimization in 0, 2) {
        foreach ($variant in 'baseline', 'explicit', 'short') {
            $tool = if ($variant -ceq 'baseline') { $baselineCompiler } else { $candidateCompiler }
            $inputCode = if ($variant -ceq 'short') { $short } else { $explicit }
            [IO.File]::WriteAllText($source, $inputCode)
            Build $tool $source 'llvm' (Join-Path $build "$variant-O$optimization.ll") $optimization
            Build $tool $source 'optimized-llvm' (Join-Path $build "$variant-O$optimization.opt.ll") $optimization
            Build $tool $source 'object' (Join-Path $build "$variant-O$optimization.obj") $optimization
        }
        foreach ($variant in 'baseline', 'explicit') {
            foreach ($extension in 'll', 'opt.ll') {
                if ((EquivalentIR (Join-Path $build "$variant-O$optimization.$extension")) -cne
                    (EquivalentIR (Join-Path $build "short-O$optimization.$extension"))) {
                    throw "LLVM IR differs for $variant at -O$optimization"
                }
            }
            Assert-Identical (Join-Path $build "$variant-O$optimization.obj") (Join-Path $build "short-O$optimization.obj")
        }
        "Direct LLVM, optimized LLVM, and COFF agree at -O$optimization"
    }

    $workload = Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot 'syntax-workloads.dahl')
    $names = 'particles', 'fused', 'pooled'
    foreach ($scenario in 0..2) {
        $empty = $workload.Replace('scenario: i32 = 0', "scenario: i32 = $scenario").
            Replace('length: usize = 65536', 'length: usize = 0').
            Replace('iterations: i32 = 512', 'iterations: i32 = 2')
        foreach ($optimization in 0, 2) {
            $output = Join-Path $build "$($names[$scenario])-empty-O$optimization.exe"
            [IO.File]::WriteAllText($source, (Legacy-Workload $empty $scenario))
            Build $baselineCompiler $source 'native' $output $optimization
            $null = Measure-Batch $output
            [IO.File]::WriteAllText($source, $empty)
            Build $candidateCompiler $source 'native' $output $optimization
            $null = Measure-Batch $output
        }
    }

    $samples = foreach ($scenario in 0..2) {
        foreach ($size in 17, 65536, 1048577) {
            $iterations = switch ($size) {
                17 { if ($scenario -eq 2) { 4096 } else { 250000 } }
                65536 { if ($scenario -eq 2) { 1280 } else { 2048 } }
                1048577 { if ($scenario -eq 2) { 96 } else { 72 } }
            }
            $configured = $workload.Replace('scenario: i32 = 0', "scenario: i32 = $scenario").
                Replace('length: usize = 65536', "length: usize = $size")
            $name = "$($names[$scenario])-$size"
            $old = Join-Path $build "$name-baseline.exe"
            $new = Join-Path $build "$name-candidate.exe"
            $short = $configured.Replace('iterations: i32 = 512', "iterations: i32 = $iterations")
            [IO.File]::WriteAllText($source, (Legacy-Workload $short $scenario))
            Build $baselineCompiler $source 'native' $old 2
            $warmup = Measure-Batch $old
            if ($warmup -lt $MinimumBatchMs) {
                $iterations = [int][Math]::Ceiling($iterations * $MinimumBatchMs / [Math]::Max(1.0, $warmup))
                $short = $configured.Replace('iterations: i32 = 512', "iterations: i32 = $iterations")
                [IO.File]::WriteAllText($source, (Legacy-Workload $short $scenario))
                Build $baselineCompiler $source 'native' $old 2
            }
            [IO.File]::WriteAllText($source, $short)
            Build $candidateCompiler $source 'native' $new 2
            $null = Measure-Batch $new
            $before = [Collections.Generic.List[double]]::new()
            $after = [Collections.Generic.List[double]]::new()
            foreach ($round in 1..$Rounds) {
                if ($round % 2 -eq 0) {
                    $before.Add((Measure-Batch $old))
                    $after.Add((Measure-Batch $new))
                } else {
                    $after.Add((Measure-Batch $new))
                    $before.Add((Measure-Batch $old))
                }
            }
            Write-Host "$name ($iterations iterations)"
            Write-Host (Compare-Timings $before.ToArray() $after.ToArray() .50 3)
            Write-Host (Compare-Timings $before.ToArray() $after.ToArray() .95 5)
            $passes = if ($scenario -eq 1) { 2 } else { 1 }
            $items = [double]$size * $iterations * $passes
            Write-Host ('Median throughput in million items/s: baseline {0:F2}, candidate {1:F2}' -f
                ($items / (Percentile $before.ToArray() .50) / 1000), ($items / (Percentile $after.ToArray() .50) / 1000))
            $culture = [Globalization.CultureInfo]::InvariantCulture
            for ($round = 0; $round -lt $Rounds; $round++) {
                [pscustomobject]@{
                    Workload = $name
                    Iterations = $iterations
                    Pair = $round + 1
                    BaselineMs = $before[$round].ToString('R', $culture)
                    CandidateMs = $after[$round].ToString('R', $culture)
                }
            }
        }
    }
    $samples | Export-Csv -LiteralPath (Join-Path $build 'paired-timings.csv')
} finally {
    $env:DAHL_CACHE = $previousCache
}
