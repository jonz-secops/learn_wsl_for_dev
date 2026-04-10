# Prerequisites

## Host requirements

- Windows 11 (or Windows 10 with supported WSL2 stack)
- Virtualization enabled in BIOS/UEFI
- WSL installed and updated
- Enough disk for imported distro + snapshots
- Administrator PowerShell for first-time setup

## Verify baseline

```powershell
wsl --version
wsl --status
wsl -l -v
```

If WSL is not installed:

```powershell
wsl --install
```

## Storage guidance

Prefer local, non-synced paths for distro install and tar files, for example:

- D:\WSL\distros
- D:\WSL\rootfs
- D:\WSL\snapshots

Avoid OneDrive-backed paths for large WSL VHD/tar operations.

## Optional host tools

For Path A (container export):

- Docker Desktop with Linux container support

For Path B (official tarball):

- curl or Invoke-WebRequest
- checksum tool (Get-FileHash)

## WSL configuration notes

- Per-distro settings are in /etc/wsl.conf
- Global WSL2 VM settings are in %UserProfile%\\.wslconfig
- After config changes, use:

```powershell
wsl --shutdown
```

Then reopen distro.
