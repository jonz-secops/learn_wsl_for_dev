[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$DistroName,
    [ValidateSet('node', 'python', 'dotnet', 'polyglot')][string]$Stack = 'node',
    [Parameter(Mandatory = $true)][string]$RepoPathInWsl,
    [switch]$SkipBase,
    [string]$LintCmd,
    [string]$TestCmd,
    [string]$BuildCmd
)

$ErrorActionPreference = 'Stop'

function Test-CommandAvailable {
    param([Parameter(Mandatory = $true)][string]$Name)
    return [bool](Get-Command $Name -ErrorAction SilentlyContinue)
}

function Convert-WindowsPathToWsl {
    param([Parameter(Mandatory = $true)][string]$WindowsPath)

    $full = (Resolve-Path -LiteralPath $WindowsPath).Path
    $normalized = $full -replace '\\', '/'

    if ($normalized -match '^([A-Za-z]):/(.*)$') {
        $drive = $matches[1].ToLowerInvariant()
        $rest = $matches[2]
        return "/mnt/$drive/$rest"
    }

    throw "Unable to convert path to WSL format: $WindowsPath"
}

if (-not (Test-CommandAvailable -Name 'wsl')) {
    throw 'Required command not found: wsl'
}

$hostRoot = Split-Path -Parent $PSScriptRoot
$verifyScriptWin = Join-Path $hostRoot 'validate\verify-env.sh'
$runScriptWin = Join-Path $hostRoot 'validate\run-validation.sh'

if (-not (Test-Path -LiteralPath $verifyScriptWin)) {
    throw "Missing file: $verifyScriptWin"
}

if (-not (Test-Path -LiteralPath $runScriptWin)) {
    throw "Missing file: $runScriptWin"
}

$verifyScriptWsl = Convert-WindowsPathToWsl -WindowsPath $verifyScriptWin
$runScriptWsl = Convert-WindowsPathToWsl -WindowsPath $runScriptWin

$prepareScript = "set -euo pipefail; cp '$verifyScriptWsl' /tmp/verify-env.sh; cp '$runScriptWsl' /tmp/run-validation.sh; chmod +x /tmp/verify-env.sh /tmp/run-validation.sh"

Write-Host "Preparing validation scripts in distro: $DistroName" -ForegroundColor Cyan
& wsl -d $DistroName -- bash -lc $prepareScript
if ($LASTEXITCODE -ne 0) {
    throw "Failed to prepare validation scripts in distro: $DistroName"
}

$wslArgs = @('-d', $DistroName, '--', '/tmp/run-validation.sh', '-p', $Stack, '-r', $RepoPathInWsl)
if ($SkipBase) { $wslArgs += '--skip-base' }
if ($LintCmd)  { $wslArgs += @('--lint-cmd', $LintCmd) }
if ($TestCmd)  { $wslArgs += @('--test-cmd', $TestCmd) }
if ($BuildCmd) { $wslArgs += @('--build-cmd', $BuildCmd) }

Write-Host "Running validation in distro: $DistroName" -ForegroundColor Cyan
Write-Host "Stack: $Stack" -ForegroundColor Cyan
Write-Host "Repo path in WSL: $RepoPathInWsl" -ForegroundColor Cyan

& wsl @wslArgs
if ($LASTEXITCODE -ne 0) {
    throw "Validation failed in distro: $DistroName"
}

Write-Host 'Validation run complete.' -ForegroundColor Green
