param(
    [string]$Compiler = (Join-Path $PSScriptRoot '..\..\bin\dahlc-native.exe'),
    [string]$WorkDir = (Join-Path $PSScriptRoot '..\..\build\float-verification')
)

$ErrorActionPreference = 'Stop'
$compilerPath = (Resolve-Path -LiteralPath $Compiler).Path
$build = (New-Item -Force -ItemType Directory -Path $WorkDir).FullName
$culture = [Globalization.CultureInfo]::InvariantCulture
$program = [System.Collections.Generic.List[string]]::new()
$cases = [System.Collections.Generic.List[object]]::new()
$program.Add('def main() returns i32:')

function Add-Sample([string]$Literal, [bool]$Single, [long]$Bits) {
    $suffix = if ($Single) { 'f32' } else { 'f64' }
    $program.Add("    print($Literal$suffix)")
    $cases.Add(@{ Single = $Single; Bits = $Bits; Literal = "$Literal$suffix" })
}

function Measure-SignificantDigits([string]$Number) {
    $mantissa = ($Number -split '[eE]', 2)[0] -replace '[-+.]', ''
    return [Math]::Max(1, $mantissa.Trim('0').Length)
}

Add-Sample '1.000000059604644775390625' $true 0x3f800000
Add-Sample '1.000000059604644775390625000000000001' $true 0x3f800001
Add-Sample '1.00000000000000011102230246251565404236316680908203125' $false 0x3ff0000000000000
Add-Sample '1.00000000000000011102230246251565404236316680908203126' $false 0x3ff0000000000001
Add-Sample '1.7976931348623157e308' $false 0x7fefffffffffffff
Add-Sample '4.9406564584124654e-324' $false 1
Add-Sample '1.401298464324817e-45' $true 1
Add-Sample '-1e-1000' $false ([long]::MinValue)
Add-Sample '-0.0' $true ([int]::MinValue)

$random = [Random]::new(524287)
foreach ($single in $true,$false) {
    $bytes = [byte[]]::new($(if ($single) { 4 } else { 8 }))
    $count = 0
    while ($count -lt 144) {
        $random.NextBytes($bytes)
        if ($single) {
            $value = [BitConverter]::ToSingle($bytes)
            if ([single]::IsNaN($value) -or [single]::IsInfinity($value)) { continue }
            $bits = [BitConverter]::ToInt32($bytes)
        } else {
            $value = [BitConverter]::ToDouble($bytes)
            if ([double]::IsNaN($value) -or [double]::IsInfinity($value)) { continue }
            $bits = [BitConverter]::ToInt64($bytes)
        }
        Add-Sample ($value.ToString('R', $culture)) $single $bits
        $count++
    }
}

$program.Add('    print(0.0f64, -0.0f64, 1.0f64 / 0.0f64, -1.0f64 / 0.0f64, 0.0f64 / 0.0f64, 0.1f64, 0.1f32)')
$program.Add('    return 0')
$source = Join-Path $build 'float-round-trip.dahl'
$program | Set-Content -LiteralPath $source -Encoding ascii
foreach ($opt in 0,2) {
    $exe = Join-Path $build "float-O$opt.exe"
    & $compilerPath build $source --opt $opt -o $exe
    if ($LASTEXITCODE -ne 0) { throw 'Could not build the float probe' }
    $actual = @(& $exe)
    if ($LASTEXITCODE -ne 0 -or $actual.Count -ne $cases.Count + 1) { throw 'The float probe did not print all samples' }
    for ($i = 0; $i -lt $cases.Count; $i++) {
        $sample = $cases[$i]
        $bits = if ($sample.Single) {
            [BitConverter]::SingleToInt32Bits([single]::Parse($actual[$i], $culture))
        } else {
            [BitConverter]::DoubleToInt64Bits([double]::Parse($actual[$i], $culture))
        }
        if ($bits -ne $sample.Bits) { throw "Wrong round trip for $($sample.Literal). Printed $($actual[$i])" }
        $baseline = if ($sample.Single) {
            [BitConverter]::Int32BitsToSingle([int]$sample.Bits).ToString('R', $culture)
        } else {
            [BitConverter]::Int64BitsToDouble($sample.Bits).ToString('R', $culture)
        }
        if ((Measure-SignificantDigits $actual[$i]) -gt (Measure-SignificantDigits $baseline)) {
            throw "Extra significant digits for $($sample.Literal). Printed $($actual[$i])"
        }
    }
    if ($actual[-1] -cne '0 -0 inf -inf nan 0.1 0.1') { throw "Unexpected IEEE special values. $($actual[-1])" }
    Write-Output "Verified $($cases.Count) IEEE literal/print round trips and special values at -O$opt"
}
