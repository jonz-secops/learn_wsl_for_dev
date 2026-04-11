# Path A: Container Export Rootfs

This path uses a container image (ubuntu:24.04), exports its filesystem, and imports that tar into WSL.

## Workflow

1. Pull ubuntu:24.04 image
2. Create throwaway container
3. Export container filesystem to tar
4. Import tar into WSL as a new distro
5. Record source metadata in manifests/base-image-sources.json

## Command example

```powershell
pwsh -File .\scripts\host\import-from-container.ps1 `
  -DistroName Ubuntu-24.04-Lab-A `
  -InstallLocation D:\WSL\Ubuntu-24.04-Lab-A `
  -TarOutputPath D:\WSL\rootfs\ubuntu-24.04-from-container.tar `
  -ImageRef ubuntu:24.04
```

## Tradeoffs

Pros:

- Easy to start
- Familiar image-based workflow

Cons:

- Depends on local container engine
- Provenance must include image digest to stay reproducible

## Reproducibility note

Use the script output to capture the pulled image digest and save it with the tar metadata in the manifest file.
