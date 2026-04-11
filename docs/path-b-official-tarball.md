# Path B: Official Tarball Rootfs

This path downloads an Ubuntu 24.04 rootfs tarball directly and imports it into WSL.

## Workflow

1. Download rootfs tarball from a trusted source
2. Verify SHA256 checksum
3. Import tar into WSL as a new distro
4. Record URL and checksum in manifests/base-image-sources.json

## Command example

```powershell
pwsh -File .\scripts\host\import-from-tarball.ps1 `
  -DistroName Ubuntu-24.04-Lab-B `
  -InstallLocation D:\WSL\Ubuntu-24.04-Lab-B `
  -TarPath D:\WSL\rootfs\ubuntu-24.04-rootfs.tar `
  -TarUrl https://example.invalid/ubuntu-24.04-rootfs.tar `
  -Sha256 <EXPECTED_SHA256>
```

## Tradeoffs

Pros:

- Clear provenance path
- No container runtime dependency

Cons:

- You must maintain trusted URL and checksum updates

## Reproducibility note

Treat URL + checksum as locked bootstrap input. If either changes, update manifest and document the reason.
