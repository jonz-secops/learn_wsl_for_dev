[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$DistroName,
    [Parameter(Mandatory = $true)][string]$InstallLocation,
    [Parameter(Mandatory = $true)][string]$TarOutputPath,
    [string]$ImageRef = 'ubuntu:24.04',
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

Ensure-Command -Name 'docker'
Ensure-Command -Name 'wsl'

Ensure-Directory -Path (Split-Path -Parent $TarOutputPath)
Ensure-Directory -Path $InstallLocation

$containerName = "wsl_export_$([Guid]::NewGuid().ToString('N').Substring(0, 8))"

Write-Host "Pulling image: $ImageRef" -ForegroundColor Cyan
docker pull $ImageRef | Out-Host

Write-Host "Creating container: $containerName" -ForegroundColor Cyan
docker create --name $containerName $ImageRef /bin/bash | Out-Host

try {
    Write-Host "Exporting container filesystem to: $TarOutputPath" -ForegroundColor Cyan
    docker export $containerName -o $TarOutputPath
}
finally {
    docker rm $containerName | Out-Null
}

$repoDigest = (docker image inspect $ImageRef --format '{{join .RepoDigests ","}}' 2>$null)
if (-not $repoDigest) {
    $repoDigest = 'unknown'
}

Write-Host "Importing to WSL distro: $DistroName" -ForegroundColor Cyan
wsl --import $DistroName $InstallLocation $TarOutputPath --version 2

$tarHash = (Get-FileHash -LiteralPath $TarOutputPath -Algorithm SHA256).Hash

Update-Manifest -Path $ManifestPath -Entry ([ordered]@{
    type            = 'container-export'
    distroName      = $DistroName
    importedAtUtc   = [DateTime]::UtcNow.ToString('o')
    imageRef        = $ImageRef
    imageDigest     = $repoDigest
    tarPath         = (Resolve-Path -LiteralPath $TarOutputPath).Path
    tarSha256       = $tarHash
    installLocation = (Resolve-Path -LiteralPath $InstallLocation).Path
})

Write-Host 'Done. Next: run root bootstrap script as root in the imported distro.' -ForegroundColor Green
