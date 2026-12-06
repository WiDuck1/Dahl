param(
    [Parameter(Mandatory = $true)][ValidatePattern('^[0-9]+\.[0-9]+\.[0-9]+$')][string]$Version,
    [string]$OutputDir = (Join-Path $PSScriptRoot '..\build\release'),
    [string]$ToolchainCache = (Join-Path $PSScriptRoot '..\build\release-cache'),
    [ValidateRange(1, 9999)][int]$ToolchainRevision = 1,
    [string]$LLVMDirectory
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem
$root = Split-Path -Parent $PSScriptRoot
$scripts = Join-Path $PSScriptRoot 'windows'
$llvmVersion = '20.1.2'
$llvmDllHash = '1cd5211bdf572e0fba30990dc7ad2f187f80b0cab3387e76d514f71f73323570'
$llvmLicenseHash = '8d85c1057d742e597985c7d4e6320b015a9139385cff4cbae06ffc0ebe89afee'
$id = "llvm-$llvmVersion-$ToolchainRevision"
$toolchainName = "dahl-toolchain-$id-windows-x64.zip"
$null = New-Item -ItemType Directory -Path $OutputDir, $ToolchainCache -Force
$out = (Resolve-Path -LiteralPath $OutputDir).Path
$cache = (Resolve-Path -LiteralPath $ToolchainCache).Path
$stage = Join-Path $out ('.dahl-package-' + [guid]::NewGuid().ToString('N'))
$toolchainZip = Join-Path $cache $toolchainName

function Write-Checksum([string]$Path) {
    $hash = (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
    [IO.File]::WriteAllText("$Path.sha256", $hash + [Environment]::NewLine)
}

function Publish-Archive([string]$Contents, [string]$Name) {
    $archive = Join-Path $stage $Name
    [IO.Compression.ZipFile]::CreateFromDirectory($Contents, $archive)
    Write-Checksum $archive
    Copy-Item -LiteralPath $archive, "$archive.sha256" -Destination $out -Force
}

try {
    if ([IO.File]::Exists($toolchainZip) -and [IO.File]::Exists("$toolchainZip.sha256")) {
        $expected = [IO.File]::ReadAllText("$toolchainZip.sha256").Trim()
        if ((Get-FileHash -LiteralPath $toolchainZip -Algorithm SHA256).Hash -ne $expected) {
            throw "The release toolchain cache has an invalid checksum for $toolchainName."
        }
    } else {
        if (!$LLVMDirectory) {
            throw "The pinned Windows LLVM $llvmVersion toolchain is missing from the cache. Supply -LLVMDirectory with the verified upstream DLL and license."
        }
        $upstream = (Resolve-Path -LiteralPath $LLVMDirectory).Path
        $dll = Join-Path $upstream 'bin\LLVM-C.dll'
        $license = Join-Path $upstream 'LICENSE.TXT'
        if ((Get-FileHash -LiteralPath $dll -Algorithm SHA256).Hash.ToLowerInvariant() -cne $llvmDllHash) {
            throw "Expected the pinned upstream Windows x64 LLVM $llvmVersion DLL."
        }
        if ((Get-FileHash -LiteralPath $license -Algorithm SHA256).Hash.ToLowerInvariant() -cne $llvmLicenseHash) {
            throw "Expected the license from upstream LLVM $llvmVersion."
        }
        $toolchain = Join-Path $stage 'toolchain'
        $null = New-Item -ItemType Directory -Path $toolchain -Force
        Copy-Item -LiteralPath $dll, $license, (Join-Path $scripts 'THIRD-PARTY.txt') -Destination $toolchain
        Write-Checksum (Join-Path $toolchain 'LLVM-C.dll')
        [IO.File]::WriteAllText((Join-Path $toolchain 'toolchain.txt'), $id)
        $archive = Join-Path $stage $toolchainName
        [IO.Compression.ZipFile]::CreateFromDirectory($toolchain, $archive)
        Write-Checksum $archive
        Copy-Item -LiteralPath $archive, "$archive.sha256" -Destination $cache -Force
    }

    $app = Join-Path $stage 'app'
    $null = [IO.Directory]::CreateDirectory($app)
    Copy-Item -LiteralPath (Join-Path $root 'bin\dahlc-native.exe'), (Join-Path $root 'bin\dahl-runtime.a'),
        (Join-Path $scripts 'invoke-compiler.ps1'), (Join-Path $scripts 'update.ps1') -Destination $app
    @{ version = $Version; toolchain = $id } | ConvertTo-Json -Compress |
        Set-Content -LiteralPath (Join-Path $app 'release.json') -Encoding Ascii

    $full = Join-Path $stage 'portable'
    $state = Join-Path $full '.dahl'
    $versionDir = Join-Path $state "versions\$Version"
    $bundledToolchain = Join-Path $state "toolchains\$id"
    $launchers = Join-Path $full 'bin'
    $null = [IO.Directory]::CreateDirectory($versionDir)
    $null = [IO.Directory]::CreateDirectory($launchers)
    [IO.Compression.ZipFile]::ExtractToDirectory($toolchainZip, $bundledToolchain)
    Copy-Item -Path (Join-Path $app '*') -Destination $versionDir
    Copy-Item -LiteralPath (Join-Path $scripts 'dahl.ps1') -Destination $launchers
    Copy-Item -LiteralPath (Join-Path $scripts 'updatedahl.ps1'), (Join-Path $scripts 'README.txt') -Destination $full
    Copy-Item -LiteralPath (Join-Path $root 'examples') -Recurse -Destination $full
    [IO.File]::WriteAllText((Join-Path $state 'active.txt'), $Version)

    $hello = Join-Path $stage 'hello.exe'
    & (Join-Path $launchers 'dahl.ps1') build (Join-Path $full 'examples\hello.dahl') -o $hello
    if ($LASTEXITCODE -ne 0) { throw 'The packaged Dahl compiler failed to build Hello World.' }
    $output = & $hello
    if ($LASTEXITCODE -ne 0 -or $output -cne 'Health: 70') { throw 'The packaged Hello World failed.' }

    Publish-Archive $app 'dahl-update-windows-x64.zip'
    Publish-Archive $full 'dahl-windows-x64.zip'
    Copy-Item -LiteralPath $toolchainZip, "$toolchainZip.sha256" -Destination $out -Force
    Get-ChildItem -LiteralPath $out -File -Filter 'dahl-*'
} finally {
    if ([IO.Directory]::Exists($stage) -and [IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($stage)) -eq $out) {
        [IO.Directory]::Delete($stage, $true)
    }
}
