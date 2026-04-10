# IF-WINDOWS: Windows Container Dev Environment + Dev Containers (Practical Guide)

## TL;DR

You cannot run a **Windows container image** as a VS Code Dev Container today.

- Dev Containers extension supports Linux containers.
- Windows container images are not supported by Dev Containers.

What works well instead is a **hybrid workflow**:

1. Use a Linux Dev Container for daily coding, tools, and agentic workflows.
2. Use Windows containers on the host (or CI) for Windows-specific build/test validation.

This guide shows exactly how.

## 1. Why hybrid is the right model

Think of it like this:

- Dev Container = your coding cockpit.
- Windows container = your Windows-compat test chamber.

You do most development in the cockpit, then run Windows validation in the test chamber.

This gives you:

- repeatable coding environment
- repeatable Windows runtime validation
- fewer surprises at release time

## 2. Prerequisites (Windows side)

- Windows 11 Pro/Enterprise (recommended for Windows containers)
- Docker Desktop installed
- Docker Desktop can switch between:
  - Linux containers
  - Windows containers
- PowerShell 7 recommended

Check mode:

```powershell
docker version
```

If daemon mode is wrong, switch Docker Desktop mode from tray menu:

- Switch to Linux containers (for Dev Containers)
- Switch to Windows containers (for Windows image build/test)

## 3. Repository structure to add

Suggested files/folders:

- `.devcontainer/devcontainer.json` (Linux dev container for coding)
- `.devcontainer/Dockerfile` (optional Linux tooling image)
- `windows-container/Dockerfile` (Windows runtime/test image)
- `windows-container/smoke-test.ps1` (Windows container validation)
- `scripts/host/windows-container-build-test.ps1` (host orchestrator)

## 4. Dev Container setup (Linux for development)

Use a Linux devcontainer for editing, linting, unit tests, and agent runs.

Example `.devcontainer/devcontainer.json`:

```json
{
  "name": "dev-linux-cockpit",
  "image": "mcr.microsoft.com/devcontainers/base:ubuntu-24.04",
  "features": {
    "ghcr.io/devcontainers/features/node:1": { "version": "lts" }
  },
  "customizations": {
    "vscode": {
      "extensions": [
        "ms-vscode.powershell",
        "github.copilot",
        "github.copilot-chat"
      ]
    }
  }
}
```

This is your daily environment.

## 5. Windows container image setup

Create `windows-container/Dockerfile` for your runtime validation target.

Example (Windows Server Core):

```Dockerfile
# escape=`
FROM mcr.microsoft.com/windows/servercore:ltsc2022

SHELL ["powershell", "-NoLogo", "-NoProfile", "-Command"]

WORKDIR C:\app
COPY . C:\app

# Example placeholder command
CMD ["powershell", "-NoLogo", "-NoProfile", "-File", "C:\app\windows-container\smoke-test.ps1"]
```

Create `windows-container/smoke-test.ps1`:

```powershell
Write-Host "Running Windows container smoke test..."
# Add real checks here: service start, exe launch, integration probe, etc.
Write-Host "Smoke test complete."
```

## 6. Host script to build + run Windows validation

Create `scripts/host/windows-container-build-test.ps1`:

```powershell
param(
  [string]$ImageName = "myapp-win-test",
  [string]$Tag = "local"
)

$ErrorActionPreference = "Stop"

Write-Host "Building Windows image $ImageName:$Tag"
docker build -f .\windows-container\Dockerfile -t "$ImageName`:$Tag" .

Write-Host "Running Windows container test"
docker run --rm "$ImageName`:$Tag"

Write-Host "Windows container validation complete"
```

Run it from host PowerShell when Docker is in Windows mode:

```powershell
pwsh -File .\scripts\host\windows-container-build-test.ps1
```

## 7. Day-to-day workflow

1. Keep Docker in Linux mode.
2. Open repo in Dev Container.
3. Code, lint, unit test, agentic tasks.
4. Before merge/release validation:
5. Switch Docker Desktop to Windows mode.
6. Run Windows container build/test script.
7. Capture results in CI logs and PR checks.

## 8. CI/CD recommendation

Use two jobs:

- Job A (Linux runner): devcontainer-compatible lint/unit/integration workflow.
- Job B (Windows runner): windows-container image build + smoke tests.

This mirrors local hybrid flow and keeps validation honest.

## 9. What to avoid

- Do not try to point `devcontainer.json` to a Windows base image.
- Do not assume Linux container test results prove Windows runtime behavior.
- Do not mix Linux/Windows daemon modes mid-script without explicit checks.

## 10. Optional guardrail checks

Add mode check before build scripts:

```powershell
$osType = (docker info --format '{{.OSType}}')
if ($osType -ne 'windows') {
  throw "Docker daemon is not in Windows container mode. Current OSType: $osType"
}
```

And for devcontainer setup scripts:

```powershell
$osType = (docker info --format '{{.OSType}}')
if ($osType -ne 'linux') {
  throw "Docker daemon should be in Linux mode for Dev Containers. Current OSType: $osType"
}
```

## 11. Summary

If your project needs Windows container runtime validation and Dev Container developer ergonomics:

- Use Dev Containers for Linux-based development experience.
- Use Windows containers as a separate validation stage on host/CI.
- Keep both scripted and repeatable.

That is the reliable, supported path right now.
