param(
    [Parameter(Mandatory = $true)][ValidatePattern('^[0-9]+\.[0-9]+\.[0-9]+$')][string]$Version,
    [string]$OutputDir = (Join-Path $PSScriptRoot '..\build\release'),
    [string]$ToolchainCache = (Join-Path $PSScriptRoot '..\build\release-cache'),
    [ValidateRange(1, 9999)][int]$ToolchainRevision = 1,
    [string]$ZigDirectory
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem
$root = Split-Path -Parent $PSScriptRoot
$scripts = Join-Path $PSScriptRoot 'windows'
$zigVersion = '0.15.2'
$zigChecksum = '3a0ed1e8799a2f8ce2a6e6290a9ff22e6906f8227865911fb7ddedc3cc14cb0c'
$id = "zig-$zigVersion-$ToolchainRevision"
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

function Invoke-Zig([string]$Command, [string[]]$Arguments) {
    & $Command @Arguments
    if ($LASTEXITCODE -ne 0) { throw "Zig exited with status $LASTEXITCODE." }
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
        $upstream = $ZigDirectory
        if (-not $upstream) {
            $name = "zig-x86_64-windows-$zigVersion"
            $download = Join-Path $stage "$name.zip"
            $null = [IO.Directory]::CreateDirectory($stage)
            $tls = [Net.ServicePointManager]::SecurityProtocol
            $progress = $ProgressPreference
            try {
                [Net.ServicePointManager]::SecurityProtocol = $tls -bor [Net.SecurityProtocolType]::Tls12
                $ProgressPreference = 'SilentlyContinue'
                $null = Invoke-WebRequest -UseBasicParsing -Uri "https://ziglang.org/download/$zigVersion/$name.zip" -OutFile $download
            } finally {
                $ProgressPreference = $progress
                [Net.ServicePointManager]::SecurityProtocol = $tls
            }
            if ((Get-FileHash -LiteralPath $download -Algorithm SHA256).Hash -ne $zigChecksum) {
                throw 'The Zig release ZIP has an invalid checksum.'
            }
            $unpacked = Join-Path $stage 'upstream'
            [IO.Compression.ZipFile]::ExtractToDirectory($download, $unpacked)
            $upstream = Join-Path $unpacked $name
        }

        $toolchain = Join-Path $stage 'toolchain'
        $null = [IO.Directory]::CreateDirectory($toolchain)
        $zig = Join-Path (Resolve-Path -LiteralPath $upstream).Path 'zig.exe'
        $actual = & $zig version
        if ($LASTEXITCODE -ne 0 -or $actual -cne $zigVersion) { throw "Expected Zig $zigVersion." }
        Copy-Item -LiteralPath $zig, (Join-Path $upstream 'LICENSE') -Destination $toolchain

        $mingw = Join-Path $upstream 'lib\libc\mingw'
        Copy-Item -LiteralPath (Join-Path $mingw 'COPYING') -Destination (Join-Path $toolchain 'LICENSE-mingw-w64.txt')
        Copy-Item -LiteralPath (Join-Path $upstream 'lib\libcxx\LICENSE.TXT') -Destination (Join-Path $toolchain 'LICENSE-LLVM.txt')
        $definitions = Join-Path $stage 'kernel32.def'
        Invoke-Zig $zig @('-cc1', '-triple', 'x86_64-unknown-windows-gnu', '-E', '-P', '-x', 'c',
            '-I', (Join-Path $mingw 'def-include'), '-o', $definitions, (Join-Path $mingw 'lib-common\kernel32.def.in'))
        Invoke-Zig $zig @('dlltool', '-m', 'i386:x86-64', '-d', $definitions, '-l', (Join-Path $toolchain 'kernel32.lib'))

        # LLVM's Windows GNU x64 stack probe uses the same calling convention as
        # __chkstk exported by KernelBase. The linker adds the import only when used.
        $definitions = Join-Path $stage 'kernelbase.def'
        [IO.File]::WriteAllLines($definitions, @('LIBRARY KERNELBASE.dll', 'EXPORTS', '__chkstk'))
        Invoke-Zig $zig @('dlltool', '-m', 'i386:x86-64', '-d', $definitions, '-l', (Join-Path $toolchain 'kernelbase.lib'))

        [IO.File]::WriteAllText((Join-Path $toolchain 'toolchain.txt'), $id)
        Copy-Item -LiteralPath (Join-Path $scripts 'THIRD-PARTY.txt') -Destination $toolchain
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
    # The separate archive retains these two files for the 0.26 updater.
    Remove-Item -LiteralPath (Join-Path $bundledToolchain 'kernel32.lib'), (Join-Path $bundledToolchain 'kernelbase.lib')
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
