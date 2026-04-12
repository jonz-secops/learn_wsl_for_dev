# Big Bus WSL Distro Build (From Scratch)

This is a long-lived polyglot WSL distro baseline intended for daily development across many repos.

Target stack:

- bun
- node.js LTS
- npm
- pnpm
- typescript
- python3.14 (with fallback to system python3 if 3.14 package is unavailable)
- golang
- c++ toolchain
- zig 0.15.2+
- rust
- java LTS (Temurin, no Oracle)
- .NET 10 SDK
- Docker CLI
- must-haves: git, ssh client, curl/wget/tar/xz/zip, jq/yq, clang tooling, cmake/ninja, ripgrep/fd/fzf/tmux/direnv

The implementation script is in [scripts/distro/bootstrap-big-bus.sh](scripts/distro/bootstrap-big-bus.sh).

## 0. Host WSL config sanity check

If you see messages like `Unknown key 'wsl2.swapSizeGB'` or `Unknown key 'wsl2.swapSizeMB'`, or swap-file creation failures, fix `%UserProfile%\\.wslconfig` first.

```powershell
$wslConfigPath = "$env:USERPROFILE\.wslconfig"
New-Item -ItemType Directory -Path 'C:\opt\wsl' -Force | Out-Null

@'
[wsl2]
swap=16GB
swapFile=C:\\opt\\wsl\\swap.vhdx
'@ | Set-Content -LiteralPath $wslConfigPath -Encoding ASCII

wsl --shutdown
```

## 1. Import a clean distro

Use an architecture-matching Ubuntu rootfs tarball. This avoids `Exec format error` when running `/bin/bash`.

```powershell
$ErrorActionPreference = 'Stop'

$archMap = @{
  'AMD64' = 'amd64'
  'ARM64' = 'arm64'
}

$ubuntuArch = $archMap[$env:PROCESSOR_ARCHITECTURE]
if (-not $ubuntuArch) {
  throw "Unsupported host architecture for this guide: $env:PROCESSOR_ARCHITECTURE"
}

$baseUrl = 'https://cloud-images.ubuntu.com/releases/noble/release'
$tarFile = "ubuntu-24.04-server-cloudimg-$ubuntuArch-root.tar.xz"
$tarUrl = "$baseUrl/$tarFile"

$shaResp = Invoke-WebRequest -Uri "$baseUrl/SHA256SUMS" -UseBasicParsing
$shaText = if ($shaResp.Content -is [byte[]]) {
  [System.Text.Encoding]::UTF8.GetString($shaResp.Content)
} else {
  [string]$shaResp.Content
}

$escapedTarFile = [Regex]::Escape($tarFile)
$shaLine = $shaText -split "`n" |
  ForEach-Object { $_.Trim() } |
  Where-Object { $_ -match "^[0-9a-fA-F]{64}\s+\*?${escapedTarFile}$" } |
  Select-Object -First 1

if (-not $shaLine) {
  throw "Could not resolve SHA256 for $tarFile from $baseUrl/SHA256SUMS"
}

$sha256 = ($shaLine -split '\s+')[0]
if ($sha256 -notmatch '^[0-9a-fA-F]{64}$') {
  throw "Resolved SHA256 is invalid: '$sha256'"
}

pwsh -File .\scripts\host\import-from-tarball.ps1 `
  -DistroName big-bus `
  -InstallLocation "$env:USERPROFILE\AppData\Local\WSL\big-bus" `
  -TarPath "$env:USERPROFILE\AppData\Local\wsl\rootfs\$tarFile" `
  -Sha256 $sha256 `
  -TarUrl $tarUrl


```

If you already imported the wrong architecture and saw `execvpe(/bin/bash) failed: Exec format error`, reset and re-import:

```powershell
wsl --terminate big-bus 2>$null
wsl --unregister big-bus
```

## 2. Copy and run the Big Bus bootstrap script

```powershell
Get-Content -LiteralPath .\scripts\distro\bootstrap-big-bus.sh -Raw | wsl -d big-bus -u root -- bash -lc "tr -d '\r' > /tmp/bootstrap-big-bus.sh"
wsl -d big-bus -u root -- bash -lc 'chmod +x /tmp/bootstrap-big-bus.sh && /tmp/bootstrap-big-bus.sh'

```

**Optional** overrides (if you want different defaults):

```powershell
wsl -d big-bus -u root -- bash -lc 'DEV_USER=dev GO_VERSION=1.24.3 ZIG_VERSION=0.15.2 NODE_SPEC=--lts PNPM_SPEC=pnpm@10 /tmp/bootstrap-big-bus.sh'
```

Optional ZLS install (recommended when you actively develop Zig):

```powershell
# Binary release from zigtools/zls (default method when INSTALL_ZLS=true)
wsl -d big-bus -u root -- bash -lc 'INSTALL_ZLS=true ZLS_INSTALL_METHOD=binary /tmp/bootstrap-big-bus.sh'

# Build from source using zig
wsl -d big-bus -u root -- bash -lc 'INSTALL_ZLS=true ZLS_INSTALL_METHOD=source /tmp/bootstrap-big-bus.sh'

# Auto: try binary release first, then source build fallback
wsl -d big-bus -u root -- bash -lc 'INSTALL_ZLS=true ZLS_INSTALL_METHOD=auto /tmp/bootstrap-big-bus.sh'
```

If Go/Zig downloads are slow on your network, you can increase retries/timeouts:

```powershell
wsl -d big-bus -u root -- bash -lc 'CURL_RETRIES=8 CURL_MAX_TIME=1800 /tmp/bootstrap-big-bus.sh'
```

## 3. Restart WSL to apply default user and systemd config

```powershell
wsl --shutdown
```

## 4. Verify toolchain health

```powershell
$verify = @'
set -euo pipefail
source ~/.profile >/dev/null 2>&1 || true
export PATH="$HOME/.bun/bin:$HOME/.cargo/bin:/usr/local/go/bin:$PATH"
export NVM_DIR="$HOME/.nvm"
if [ -s "$NVM_DIR/nvm.sh" ]; then
  . "$NVM_DIR/nvm.sh"
  nvm use default >/dev/null 2>&1 || true
fi

missing=0
for tool in bun node npm pnpm tsc go g++ zig rustc cargo java dotnet docker; do
  if ! tool_path="$(command -v "$tool" 2>/dev/null)"; then
    echo "[MISSING] $tool"
    missing=1
  else
    echo "[OK] $tool -> $tool_path"
  fi
done

if [ "$missing" -ne 0 ]; then
  echo "[FAIL] One or more required tools are missing. Re-run Step 2 and inspect /root/big-bus-bootstrap.log."
  exit 1
fi

pnpm_path="$(command -v pnpm)"
if printf "%s" "$pnpm_path" | grep -q "^/mnt/c/"; then
  echo "[FAIL] pnpm resolves to Windows path, not Linux path: $pnpm_path"
  exit 1
fi

printf "bun:      "; bun --version
printf "node:     "; node -v
printf "npm:      "; npm -v
printf "pnpm:     "; pnpm -v
printf "tsc:      "; tsc -v
printf "python3:  "; python3 --version
if command -v python3.14 >/dev/null 2>&1; then
  printf "python3.14:"; python3.14 --version
fi
printf "go:       "; go version
printf "g++:      "; g++ --version | head -n 1
printf "zig:      "; zig version
printf "rustc:    "; rustc --version
printf "cargo:    "; cargo --version
printf "java:     "; java -version
printf "dotnet:   "; dotnet --version
printf "docker:   "; docker --version
'@

$verify | wsl -d big-bus -u dev -- bash -lc "tr -d '\r' | bash"

```

This form is intentional for PowerShell: it strips carriage returns before Bash runs the script. A direct multiline `bash -lc '...'` paste from Windows can inject CRLF and produce misleading output such as blank `[OK] ->` lines.

If this check fails with missing bun/node/pnpm, re-run Step 2 and capture output:

```powershell
wsl -d big-bus -u root -- bash -lc '/tmp/bootstrap-big-bus.sh 2>&1 | tee /root/big-bus-bootstrap.log'
```

## 5. Notes

- Docker CLI is installed in WSL; use Docker Desktop integration on Windows for daemon access.
- The bootstrap creates `/workspace` and assigns ownership to `dev`. Use this path for Linux-side git clones and daily repo work.
- WSL inherits your current Windows working directory by default. If you launch from a repo folder in PowerShell, you will start in `/mnt/c/...` inside WSL.
- To always start in Linux home for interactive sessions, use: `wsl -d big-bus --cd ~`.
- For a permanent Windows Terminal profile behavior, set the profile command line to: `wsl.exe -d big-bus --cd ~`.
- If `python3.14` is not available from apt at run time, the script keeps system python3 and installs `uv` via `pipx` as fallback tooling.
- If pinned `GO_VERSION` or `ZIG_VERSION` is unavailable for your architecture, the script now falls back to the latest stable release automatically.
- Go/Zig downloads print progress and use retries/timeouts (`CURL_RETRIES`, `CURL_MAX_TIME`) so stalls fail fast instead of hanging silently.
- `zls` is optional in this bootstrap. Set `INSTALL_ZLS=true` and pick `ZLS_INSTALL_METHOD=binary|source|auto`.
- Re-run the script safely when you need to refresh tools or move to newer versions.
