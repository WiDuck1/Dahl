param(
    [Parameter(Mandatory = $true)][string]$ReleaseDir,
    [string]$WorkDir = (Join-Path $PSScriptRoot '..\build\release-test')
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem
$release = (Resolve-Path -LiteralPath $ReleaseDir).Path
$null = New-Item -ItemType Directory -Path $WorkDir -Force
$work = Join-Path (Resolve-Path -LiteralPath $WorkDir).Path ([guid]::NewGuid().ToString('N'))
$install = Join-Path $work 'Dahl portable'
$versionRoot = Join-Path $install '.dahl\versions'
$toolchainRoot = Join-Path $install '.dahl\toolchains'
$appName = 'dahl-update-windows-x64.zip'
$updater = Join-Path $install 'updatedahl.ps1'
$downloaded = New-Object 'System.Collections.Generic.List[string]'

function Assert($Condition, [string]$Message) {
    if (-not $Condition) { throw $Message }
}

# Emulate the GitHub API and tag-scoped downloads with checksum-bearing local assets.
function Invoke-RestMethod($Uri, $Headers) {
    Assert ($Uri -ceq 'https://api.github.com/repos/WiDuck1/Dahl/releases/latest') "Unexpected release lookup $Uri"
    return @{
        tag_name = "v$latest"
        assets = @(Get-ChildItem -LiteralPath $assets -File | ForEach-Object {
            @{ name = $_.Name; browser_download_url = "https://github.com/WiDuck1/Dahl/releases/download/v$latest/$($_.Name)" }
        })
    }
}

function Invoke-WebRequest($Uri, $Headers, $OutFile, [switch]$UseBasicParsing) {
    $name = $Uri.Substring($Uri.LastIndexOf('/') + 1)
    Assert ($Uri -ceq "https://github.com/WiDuck1/Dahl/releases/download/v$latest/$name") "Unexpected asset download $Uri"
    $downloaded.Add($name)
    Copy-Item -LiteralPath (Join-Path $assets $name) -Destination $OutFile
}

function New-Asset([string]$Contents, [string]$Name) {
    $file = Join-Path $assets $Name
    [IO.Compression.ZipFile]::CreateFromDirectory($Contents, $file)
    [IO.File]::WriteAllText("$file.sha256", (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash)
}

function New-App([string]$Toolchain) {
    $app = Join-Path $work "app-$latest"
    $null = New-Item -ItemType Directory -Path $assets -Force
    [IO.Compression.ZipFile]::ExtractToDirectory((Join-Path $release $appName), $app)
    @{ version = $latest; toolchain = $Toolchain } | ConvertTo-Json -Compress |
        Set-Content -LiteralPath (Join-Path $app 'release.json') -Encoding Ascii
    New-Asset $app $appName
}

function Invoke-RejectedUpdate {
    $failed = $false
    try { & $updater }
    catch {
        Assert ($_.Exception.Message -match 'SHA-256 verification failed') $_.Exception.Message
        $failed = $true
    }
    Assert $failed 'The updater accepted a corrupt archive.'
}

function Invoke-CompilerTrace([string]$Compiler, [string[]]$Arguments, [int]$ExpectedStatus) {
    $ErrorActionPreference = 'Continue'
    $trace = & $Compiler @Arguments 2>&1 | Out-String
    Assert ($LASTEXITCODE -eq $ExpectedStatus) "Compiler exit status $LASTEXITCODE differed from $ExpectedStatus. $trace"
    return $trace
}

$oldPath = $env:PATH
$oldToolchain = $env:DAHL_LLVM_TOOLCHAIN
$oldLibrary = $env:DAHL_LLVM_LIBRARY
$oldTrace = $env:DAHL_LLVM_TRACE
$oldCache = $env:DAHL_CACHE
try {
    [IO.Compression.ZipFile]::ExtractToDirectory((Join-Path $release 'dahl-windows-x64.zip'), $install)
    $env:PATH = "$(Join-Path $install 'bin');$env:SystemRoot\System32;$env:SystemRoot"
    $env:DAHL_LLVM_TOOLCHAIN = 'does-not-exist'
    $env:DAHL_CACHE = '1'
    $original = [IO.File]::ReadAllText((Join-Path $install '.dahl\active.txt')).Trim()
    $parts = [version]$original
    $first = "$($parts.Major).$($parts.Minor).$($parts.Build + 1)"
    $second = "$($parts.Major).$($parts.Minor).$($parts.Build + 2)"
    $third = "$($parts.Major).$($parts.Minor).$($parts.Build + 3)"
    $manifest = Get-Content -Raw -LiteralPath (Join-Path $versionRoot "$original\release.json") | ConvertFrom-Json
    $cached = $manifest.toolchain
    Assert ((dahl --version) -ceq "Dahl $original") 'The PATH launcher could not report the installed version.'

    $sample = Join-Path $install 'examples\hello.dahl'
    $project = Join-Path $install 'my project.dahl'
    $exe = Join-Path $work 'my program.exe'
    Copy-Item -LiteralPath $sample -Destination $project
    $projectHash = (Get-FileHash -LiteralPath $project).Hash
    foreach ($mode in @('llvm', 'optimized-llvm', 'object', 'asm', 'native', 'native')) {
        dahl build $project --emit $mode -o $exe
        Assert ($LASTEXITCODE -eq 0) "Building with --emit $mode failed."
    }
    Assert ((& $exe) -ceq 'Health: 70') 'The portable Hello World gave unexpected output.'
    $native = Join-Path $versionRoot "$original\dahlc-native.exe"
    $runtime = Join-Path $versionRoot "$original\dahl-runtime.a"
    $env:DAHL_LLVM_TOOLCHAIN = Join-Path $toolchainRoot $cached
    $env:DAHL_LLVM_LIBRARY = $null
    $env:DAHL_LLVM_TRACE = '1'
    $generated = 'dahl LLVM: in-process code generation'
    $tracedExe = Join-Path $work 'trace.exe'
    $arguments = @('build', $project, '-o', $tracedExe)
    Assert ((Invoke-CompilerTrace $native $arguments 0).Contains($generated)) 'A cache miss did not invoke LLVM.'
    $firstHash = (Get-FileHash -LiteralPath $tracedExe).Hash
    Assert (-not (Invoke-CompilerTrace $native $arguments 0).Contains($generated)) 'A cache hit invoked LLVM.'
    [IO.File]::WriteAllText("$tracedExe.dahl-object", 'old or corrupt data')
    Assert ((Invoke-CompilerTrace $native $arguments 0).Contains($generated)) 'Invalid cache data was reused.'
    Assert ((Get-FileHash -LiteralPath $tracedExe).Hash -eq $firstHash) 'Replacing a corrupt cache changed the executable.'
    $dll = Join-Path $env:DAHL_LLVM_TOOLCHAIN 'LLVM-C.dll'
    $dllTime = [IO.File]::GetLastWriteTimeUtc($dll)
    [IO.File]::SetLastWriteTimeUtc($dll, $dllTime.AddMinutes(1))
    Assert ((Invoke-CompilerTrace $native $arguments 0).Contains($generated)) 'A changed DLL timestamp reused a stale object.'
    Assert ((Get-FileHash -LiteralPath $tracedExe).Hash -eq $firstHash) 'Regenerating the object changed the executable.'
    [IO.File]::SetLastWriteTimeUtc($dll, $dllTime)
    foreach ($level in '0', '1', '2', '3') {
        $optimized = $arguments + @('--opt', $level)
        Assert ((Invoke-CompilerTrace $native $optimized 0).Contains($generated)) "Changing the optimization level to $level reused a stale object."
        Assert ((& $tracedExe) -ceq 'Health: 70') "The optimized executable at level $level gave unexpected output."
    }
    $object = Join-Path $work 'hello.o'
    $null = Invoke-CompilerTrace $native @('build', $project, '--emit', 'object', '-o', $object) 0
    $env:DAHL_LLVM_LIBRARY = Join-Path $work 'missing-llvm.dll'
    $keptHash = (Get-FileHash -LiteralPath $tracedExe).Hash
    Assert ((Invoke-CompilerTrace $native $arguments 1).Contains('load LLVM')) 'A missing DLL did not report the loader stage.'
    Assert ((Get-FileHash -LiteralPath $tracedExe).Hash -eq $keptHash) 'An LLVM failure overwrote the previous executable.'
    $env:DAHL_LLVM_LIBRARY = Join-Path $env:SystemRoot 'System32\kernel32.dll'
    Assert ((Invoke-CompilerTrace $native $arguments 1).Contains('resolve LLVM symbol: LLVMGetVersion')) 'An incompatible DLL did not report the missing export.'
    $standalone = Join-Path $work 'standalone.exe'
    $env:DAHL_LLVM_LIBRARY = Join-Path $work 'missing-llvm.dll'
    $null = Invoke-CompilerTrace $native @('build', $project, '--emit', 'llvm', '-o', (Join-Path $work 'hello.ll')) 0
    $null = Invoke-CompilerTrace $native @('archive', '-o', (Join-Path $work 'hello.a'), $object) 0
    $null = Invoke-CompilerTrace $native @('link', '-o', $standalone, '--entry', 'dahl_program_start', $runtime, $object) 0
    Assert ((& $standalone) -ceq 'Health: 70') 'The standalone linker gave unexpected output without LLVM.'
    $env:DAHL_LLVM_LIBRARY = $null
    $env:DAHL_LLVM_TRACE = $null
    $env:DAHL_LLVM_TOOLCHAIN = 'does-not-exist'
    $edit = Join-Path $work 'incremental.dahl'
    $linked = Join-Path $work 'incremental.exe'
    $clean = Join-Path $work 'clean.exe'
    Copy-Item -LiteralPath $sample -Destination $edit
    dahl build $edit -o $linked
    Assert ($LASTEXITCODE -eq 0) 'The initial incremental fixture failed.'
    [IO.File]::WriteAllText($edit, [IO.File]::ReadAllText($edit).Replace('Health:', 'Points:'))
    dahl build $edit -o $linked
    Assert ($LASTEXITCODE -eq 0 -and (& $linked) -ceq 'Points: 70') 'The incremental build used stale code.'
    $env:DAHL_CACHE = '0'
    dahl build $edit -o $clean
    Assert ($LASTEXITCODE -eq 0 -and (Get-FileHash -LiteralPath $linked).Hash -eq (Get-FileHash -LiteralPath $clean).Hash) 'The incremental and clean builds differ.'
    $env:DAHL_CACHE = '1'
    $bundle = Join-Path $install 'examples\shared-bundles\cavern'
    dahl build $bundle --target cavern -o (Join-Path $work 'cavern.exe')
    Assert ($LASTEXITCODE -eq 0) 'The portable compiler could not build a bundle executable.'
    $library = Join-Path $install 'examples\shared-bundles\gameMath'
    dahl build $library --library -o (Join-Path $work 'gameMath.a')
    Assert ($LASTEXITCODE -eq 0) 'The portable compiler could not archive a bundle library.'

    $latest = $original
    $assets = $release
    & $updater
    Assert ($downloaded.Count -eq 0) 'The up-to-date installation downloaded an asset.'

    $latest = $first
    $assets = Join-Path $work "release-$latest"
    New-App $cached
    & $updater
    Assert (($downloaded -join ',') -ceq "$appName,$appName.sha256") 'The routine update did not reuse the cached toolchain.'
    Assert ((dahl --version) -ceq "Dahl $first") 'The routine update did not activate the new version.'

    $downloaded.Clear()
    $latest = $second
    $assets = Join-Path $work "release-$latest"
    $changed = $cached -replace '-[0-9]+$', '-9999'
    $toolchain = Join-Path $work 'new-toolchain'
    Copy-Item -LiteralPath (Join-Path $toolchainRoot $cached) -Destination $toolchain -Recurse
    [IO.File]::WriteAllText((Join-Path $toolchain 'toolchain.txt'), $changed)
    $toolAsset = "dahl-toolchain-$changed-windows-x64.zip"
    New-App $changed
    New-Asset $toolchain $toolAsset
    $checksum = [IO.File]::ReadAllText((Join-Path $assets "$toolAsset.sha256"))
    [IO.File]::WriteAllText((Join-Path $assets "$toolAsset.sha256"), ('0' * 64))
    Invoke-RejectedUpdate
    Assert ((dahl --version) -ceq "Dahl $first") 'A failed toolchain download changed the active version.'
    [IO.File]::WriteAllText((Join-Path $assets "$toolAsset.sha256"), $checksum)
    $downloaded.Clear()
    & $updater
    Assert (($downloaded -join ',') -ceq "$appName,$appName.sha256,$toolAsset,$toolAsset.sha256") 'The update did not fetch the changed toolchain exactly once.'
    Assert ((dahl --version) -ceq "Dahl $second") 'The update with a changed toolchain did not activate.'
    $downloaded.Clear()
    & $updater
    Assert ($downloaded.Count -eq 0) 'The toolchain was downloaded again after a successful update.'

    $latest = $third
    $assets = Join-Path $work "release-$latest"
    New-App $changed
    [IO.File]::WriteAllText((Join-Path $assets "$appName.sha256"), ('0' * 64))
    Invoke-RejectedUpdate
    Assert ((dahl --version) -ceq "Dahl $second") 'A failed compiler download changed the active version.'
    Assert ((Get-FileHash -LiteralPath $project).Hash -eq $projectHash) 'An update changed a project file.'
    Assert ($env:DAHL_LLVM_TOOLCHAIN -ceq 'does-not-exist') 'The portable compiler did not restore the environment.'
    Write-Output 'Portable build, in-process LLVM, cache recovery, standalone commands, and updater checks passed.'
} finally {
    $env:PATH = $oldPath
    $env:DAHL_LLVM_TOOLCHAIN = $oldToolchain
    $env:DAHL_LLVM_LIBRARY = $oldLibrary
    $env:DAHL_LLVM_TRACE = $oldTrace
    $env:DAHL_CACHE = $oldCache
}
