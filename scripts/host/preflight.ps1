[CmdletBinding()]
param(
    [switch]$RequireDocker
)

$ErrorActionPreference = 'Stop'

function Test-CommandExists {
    param([Parameter(Mandatory = $true)][string]$Name)
    return [bool](Get-Command $Name -ErrorAction SilentlyContinue)
}

Write-Host '== WSL Host Preflight ==' -ForegroundColor Cyan

if (-not (Test-CommandExists -Name 'wsl')) {
    throw 'wsl.exe not found. Install WSL first (wsl --install).'
}

wsl --version
wsl --status
wsl -l -v

if ($RequireDocker) {
    if (-not (Test-CommandExists -Name 'docker')) {
        throw 'Docker CLI not found but -RequireDocker was specified.'
    }
    Write-Host 'Docker detected:' -ForegroundColor Green
    docker version --format '{{.Server.Version}}' 2>$null | Out-Host
}

$homeDrive = [System.IO.Path]::GetPathRoot($HOME)
Write-Host "PowerShell home drive: $homeDrive" -ForegroundColor Yellow

Write-Host 'Preflight checks completed.' -ForegroundColor Green
