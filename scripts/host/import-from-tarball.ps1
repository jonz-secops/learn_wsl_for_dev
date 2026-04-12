[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$DistroName,
    [Parameter(Mandatory = $true)][string]$InstallLocation,
    [Parameter(Mandatory = $true)][string]$TarPath,
    [string]$TarUrl,
    [Parameter(Mandatory = $true)][string]$Sha256,
    [string]$ManifestPath = '.\manifests\base-image-sources.json'
)

$ErrorActionPreference = 'Stop'

function Ensure-Directory {
    param([Parameter(Mandatory = $true)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) {
        New-Item -ItemType Directory -Path $Path -Force | Out-Null
    }
}

function Ensure-Command {
    param([Parameter(Mandatory = $true)][string]$Name)
    if (-not (Get-Command $Name -ErrorAction SilentlyContinue)) {
        throw "Required command not found: $Name"
    }
}

function Get-HostArchTag {
    $arch = $env:PROCESSOR_ARCHITECTURE
    if (-not $arch) { return 'unknown' }

    switch ($arch.ToUpperInvariant()) {
        'AMD64' { return 'amd64' }
        'ARM64' { return 'arm64' }
        default { return 'unknown' }
    }
}

function Get-RootFsArchHint {
    param([string]$Text)

    if (-not $Text) { return $null }

    if ($Text -match '(?i)(?:^|[^A-Za-z0-9])(amd64|arm64)(?:[^A-Za-z0-9]|$)') {
        return $matches[1].ToLowerInvariant()
    }

    return $null
}

function Assert-ArchitectureCompatibility {
    param(
        [string]$HostArch,
        [string[]]$Candidates
    )

    if ($HostArch -eq 'unknown') {
        Write-Warning 'Host architecture could not be determined. Skipping rootfs architecture compatibility guard.'
        return
    }

    foreach ($candidate in $Candidates) {
        $hint = Get-RootFsArchHint -Text $candidate
        if ($hint -and $hint -ne $HostArch) {
            throw "Rootfs architecture mismatch: host is '$HostArch' but tarball appears to be '$hint' ('$candidate'). Use a tarball matching your host architecture."
        }
    }
}

function Update-Manifest {
    param(
        [string]$Path,
        [hashtable]$Entry
    )

    Ensure-Directory -Path (Split-Path -Parent $Path)

    if (-not (Test-Path -LiteralPath $Path)) {
        $initial = [ordered]@{
            schemaVersion = 1
            updatedAtUtc  = [DateTime]::UtcNow.ToString('o')
            sources       = @()
        }
        ($initial | ConvertTo-Json -Depth 8) | Set-Content -LiteralPath $Path -Encoding UTF8
    }

    $manifest = Get-Content -LiteralPath $Path -Raw | ConvertFrom-Json
    $sources = @($manifest.sources)
    $sources += [pscustomobject]$Entry

    $updated = [ordered]@{
        schemaVersion = $manifest.schemaVersion
        updatedAtUtc  = [DateTime]::UtcNow.ToString('o')
        sources       = $sources
    }

    ($updated | ConvertTo-Json -Depth 8) | Set-Content -LiteralPath $Path -Encoding UTF8
}

Ensure-Command -Name 'wsl'

$hostArch = Get-HostArchTag
Assert-ArchitectureCompatibility -HostArch $hostArch -Candidates @($TarUrl, $TarPath)

if ($TarUrl) {
    Ensure-Directory -Path (Split-Path -Parent $TarPath)
    Write-Host "Downloading tarball: $TarUrl" -ForegroundColor Cyan
    Invoke-WebRequest -Uri $TarUrl -OutFile $TarPath
}

if (-not (Test-Path -LiteralPath $TarPath)) {
    throw "Tar file not found: $TarPath"
}

$actualHash = (Get-FileHash -LiteralPath $TarPath -Algorithm SHA256).Hash.ToLowerInvariant()
$expectedHash = $Sha256.ToLowerInvariant()

if ($actualHash -ne $expectedHash) {
    throw "SHA256 mismatch. Expected: $expectedHash Actual: $actualHash"
}

Ensure-Directory -Path $InstallLocation

Write-Host "Importing to WSL distro: $DistroName" -ForegroundColor Cyan
wsl --import $DistroName $InstallLocation $TarPath --version 2

Update-Manifest -Path $ManifestPath -Entry ([ordered]@{
    type            = 'official-tarball'
    distroName      = $DistroName
    importedAtUtc   = [DateTime]::UtcNow.ToString('o')
    tarUrl          = if ($TarUrl) { $TarUrl } else { 'local-only' }
    tarPath         = (Resolve-Path -LiteralPath $TarPath).Path
    tarSha256       = $actualHash
    installLocation = (Resolve-Path -LiteralPath $InstallLocation).Path
})

Write-Host 'Done. Next: run root bootstrap script as root in the imported distro.' -ForegroundColor Green
