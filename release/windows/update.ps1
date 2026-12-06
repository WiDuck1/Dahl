param(
    [Parameter(Mandatory = $true)][string]$InstallRoot,
    [string]$PackageRoot
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem
$repo = 'https://github.com/WiDuck1/Dahl/releases/download'
$api = 'https://api.github.com/repos/WiDuck1/Dahl/releases/latest'
$headers = @{ 'User-Agent' = 'Dahl-updater'; Accept = 'application/vnd.github+json' }

function Receive-Archive($Release, [string]$Name, [string]$Stage) {
    foreach ($asset in @($Name, "$Name.sha256")) {
        $url = "$repo/$($Release.tag_name)/$asset"
        $matches = @($Release.assets | Where-Object { $_.name -ceq $asset -and $_.browser_download_url -ceq $url })
        if ($matches.Count -ne 1) { throw "The release is missing $asset." }
        $null = Invoke-WebRequest -UseBasicParsing -Uri $url -Headers @{ 'User-Agent' = 'Dahl-updater' } -OutFile (Join-Path $Stage $asset)
    }

    $archive = Join-Path $Stage $Name
    $expected = [IO.File]::ReadAllText("$archive.sha256").Trim()
    if ($expected -notmatch '^[a-f0-9]{64}$' -or (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash -ne $expected) {
        throw "SHA-256 verification failed for $Name."
    }
    $destination = Join-Path $Stage ($Name -replace '\.zip$', '')
    [IO.Compression.ZipFile]::ExtractToDirectory($archive, $destination)
    return $destination
}

function Test-Toolchain([string]$Directory, [string]$Id) {
    $marker = Join-Path $Directory 'toolchain.txt'
    $dll = Join-Path $Directory 'LLVM-C.dll'
    if (!([IO.File]::Exists($marker) -and [IO.File]::ReadAllText($marker).Trim() -ceq $Id -and
        [IO.File]::Exists($dll) -and [IO.File]::Exists("$dll.sha256"))) { return $false }
    $expected = [IO.File]::ReadAllText("$dll.sha256").Trim()
    return ($expected -cmatch '^[a-f0-9]{64}$' -and (Get-FileHash -LiteralPath $dll -Algorithm SHA256).Hash -eq $expected)
}

function Read-Manifest([string]$Directory, [string]$Version) {
    foreach ($file in @('dahlc-native.exe', 'dahl-runtime.a', 'invoke-compiler.ps1', 'update.ps1')) {
        if (-not [IO.File]::Exists((Join-Path $Directory $file))) { throw "The Dahl package is missing $file." }
    }
    $manifest = Get-Content -Raw -LiteralPath (Join-Path $Directory 'release.json') | ConvertFrom-Json
    if ($manifest.version -cne $Version -or $manifest.toolchain -cnotmatch '^llvm-[0-9]+\.[0-9]+\.[0-9]+-[0-9]+$') {
        throw 'The Dahl package manifest does not match the release.'
    }
    return $manifest
}

$state = Join-Path $InstallRoot '.dahl'
$pointer = Join-Path $state 'active.txt'
$versions = Join-Path $state 'versions'
$toolchains = Join-Path $state 'toolchains'
$lockPath = Join-Path $state 'update.lock'
try {
    $lock = [IO.File]::Open($lockPath, [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::Write, [IO.FileShare]::None)
} catch [IO.IOException] {
    throw 'Cannot acquire the Dahl update lock. Check whether another update is running.'
}

$stage = Join-Path $state ('staging-' + [guid]::NewGuid().ToString('N'))
$tls = [Net.ServicePointManager]::SecurityProtocol
$progress = $ProgressPreference
try {
    [Net.ServicePointManager]::SecurityProtocol = $tls -bor [Net.SecurityProtocolType]::Tls12
    $ProgressPreference = 'SilentlyContinue'
    $installed = [IO.File]::ReadAllText($pointer).Trim()
    if ($installed -cnotmatch '^[0-9]+\.[0-9]+\.[0-9]+$') { throw 'Invalid Dahl installation version.' }
    if ($PackageRoot) {
        $packageState = Join-Path (Resolve-Path -LiteralPath $PackageRoot).Path '.dahl'
        $latest = [IO.File]::ReadAllText((Join-Path $packageState 'active.txt')).Trim()
        if ($latest -cnotmatch '^[0-9]+\.[0-9]+\.[0-9]+$') { throw 'Invalid Dahl portable release version.' }
    } else {
        $release = Invoke-RestMethod -Uri $api -Headers $headers
        if ($release.tag_name -cnotmatch '^v[0-9]+\.[0-9]+\.[0-9]+$') { throw 'The latest Dahl release has an unsupported tag.' }
        $latest = $release.tag_name.Substring(1)
    }
    if ([version]$latest -lt [version]$installed) {
        Write-Host "Dahl $installed is newer than the latest published version ($latest)."
        return
    }
    if ($latest -ceq $installed) {
        $current = Read-Manifest (Join-Path $versions $installed) $installed
        if (Test-Toolchain (Join-Path $toolchains $current.toolchain) $current.toolchain) {
            Write-Host "Dahl $installed is already up to date."
            return
        }
    }

    $null = [IO.Directory]::CreateDirectory($stage)
    if ($PackageRoot) {
        Write-Host "Staging Dahl $latest from the portable release..."
        $payload = Join-Path $stage 'dahl-update-windows-x64'
        Copy-Item -LiteralPath (Join-Path $packageState "versions\$latest") -Destination $payload -Recurse
    } else {
        Write-Host "Downloading Dahl $latest..."
        $payload = Receive-Archive $release 'dahl-update-windows-x64.zip' $stage
    }
    $manifest = Read-Manifest $payload $latest
    $toolchain = Join-Path $toolchains $manifest.toolchain
    if (Test-Toolchain $toolchain $manifest.toolchain) {
        Write-Host "Reusing cached toolchain $($manifest.toolchain)."
    } else {
        if ($PackageRoot) {
            $toolchainStage = Join-Path $stage 'toolchain'
            Copy-Item -LiteralPath (Join-Path $packageState "toolchains\$($manifest.toolchain)") -Destination $toolchainStage -Recurse
        } else {
            Write-Host "Downloading toolchain $($manifest.toolchain)..."
            $toolchainStage = Receive-Archive $release "dahl-toolchain-$($manifest.toolchain)-windows-x64.zip" $stage
        }
        if (-not (Test-Toolchain $toolchainStage $manifest.toolchain)) { throw 'The Dahl toolchain package is incomplete.' }
        $null = [IO.Directory]::CreateDirectory($toolchains)
        if ([IO.Directory]::Exists($toolchain)) {
            [IO.Directory]::Move($toolchain, (Join-Path $stage 'incomplete-toolchain'))
        }
        [IO.Directory]::Move($toolchainStage, $toolchain)
    }

    $sample = Join-Path $stage 'smoke.dahl'
    $program = Join-Path $stage 'smoke.exe'
    [IO.File]::WriteAllLines($sample, @('def main():', '    print("Dahl")'))
    & (Join-Path $payload 'invoke-compiler.ps1') $InstallRoot build $sample -o $program
    if ($LASTEXITCODE -ne 0) { throw 'The new Dahl compiler could not build the test program.' }
    $output = & $program
    if ($LASTEXITCODE -ne 0 -or $output -cne 'Dahl') { throw 'The new Dahl compiler did not pass its smoke test.' }

    $destination = Join-Path $versions $latest
    if (-not [IO.Directory]::Exists($destination)) {
        [IO.Directory]::Move($payload, $destination)
    } else {
        $staged = Read-Manifest $destination $latest
        if ($staged.toolchain -cne $manifest.toolchain) { throw "Dahl $latest was already staged with another toolchain." }
        foreach ($file in @('dahlc-native.exe', 'dahl-runtime.a', 'invoke-compiler.ps1', 'update.ps1')) {
            $installedHash = (Get-FileHash -LiteralPath (Join-Path $destination $file) -Algorithm SHA256).Hash
            $verifiedHash = (Get-FileHash -LiteralPath (Join-Path $payload $file) -Algorithm SHA256).Hash
            if ($installedHash -ne $verifiedHash) { throw "Dahl $latest was already staged with different contents in $file." }
        }
    }

    if ($latest -cne $installed) {
        $next = Join-Path $stage 'active.txt'
        [IO.File]::WriteAllText($next, $latest)
        [IO.File]::Replace($next, $pointer, [NullString]::Value)
        Write-Host "Updated Dahl from $installed to $latest."
    } else {
        Write-Host "Restored the toolchain for Dahl $latest."
    }
} finally {
    $ProgressPreference = $progress
    [Net.ServicePointManager]::SecurityProtocol = $tls
    $lock.Dispose()
    if ([IO.Directory]::Exists($stage) -and [IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($stage)) -eq $state) {
        [IO.Directory]::Delete($stage, $true)
    }
}
