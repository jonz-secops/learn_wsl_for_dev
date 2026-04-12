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

## 1. Import a clean distro

Use the official tarball path from this repo:

```powershell
pwsh -File .\scripts\host\import-from-tarball.ps1 `
  -DistroName big-bus `
  -InstallLocation "$env:USERPROFILE\AppData\Local\WSL\big-bus" `
  -TarPath "$env:USERPROFILE\AppData\Local\wsl\rootfs\ubuntu-24.04-rootfs.tar.xz" `
  -Sha256 "13dc3c9ed4e76688ce3efaee45551dd4b5d706c2579bd91fd0de5464e34dd777" `
  -TarUrl "https://cloud-images.ubuntu.com/releases/noble/release/ubuntu-24.04-server-cloudimg-amd64-root.tar.xz"
```

## 2. Copy and run the Big Bus bootstrap script

```powershell
wsl -d big-bus -u root -- bash -lc 'cat > /tmp/bootstrap-big-bus.sh' < .\scripts\distro\bootstrap-big-bus.sh
wsl -d big-bus -u root -- bash -lc 'chmod +x /tmp/bootstrap-big-bus.sh && /tmp/bootstrap-big-bus.sh'
```

Optional overrides (if you want different defaults):

```powershell
wsl -d big-bus -u root -- bash -lc 'DEV_USER=dev GO_VERSION=1.24.3 ZIG_VERSION=0.15.2 NODE_SPEC=--lts PNPM_SPEC=pnpm@10 /tmp/bootstrap-big-bus.sh'
```

## 3. Restart WSL to apply default user and systemd config

```powershell
wsl --shutdown
```

## 4. Verify toolchain health

```powershell
wsl -d big-bus -u dev -- bash -lc '
set -e
source ~/.bashrc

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
'
```

## 5. Notes

- Docker CLI is installed in WSL; use Docker Desktop integration on Windows for daemon access.
- If `python3.14` is not available from apt at run time, the script keeps system python3 and installs `uv` via `pipx` as fallback tooling.
- Re-run the script safely when you need to refresh tools or move to newer versions.
