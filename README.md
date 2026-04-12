# learn_wsl_for_dev

A hands-on lab for building a devcontainer-like workflow with WSL rootfs bootstrapping on Windows.

Focus:

- Ubuntu 24.04 based imported WSL distros
- Two rootfs creation paths
  - Path A: container export
  - Path B: official tarball download + checksum verification
- Node workflow using nvm + corepack (npm + pnpm)
- Codex-friendly development readiness checks
- Snapshot and restore lifecycle

## Why this exists

Devcontainers give you repeatable development environments by combining:

- A base OS image
- Deterministic setup steps
- Validation checks

This lab recreates that pattern directly with WSL imports and bootstrap scripts.

## Which path should I choose?

Use both in this lab to learn tradeoffs, but pick one as your default for day-to-day use.

| Decision factor | Path A: container export | Path B: official tarball |
| --- | --- | --- |
| Best for | Fast iteration, devcontainer-like flow | Provenance and auditability |
| Input source | `ubuntu:24.04` image + digest | URL + SHA256-verified tarball |
| Host dependency | Container runtime required | No container runtime required |
| Reproducibility risk | Tag drift if digest is not captured | Lower drift when checksum is pinned |
| Team fit | Teams already using Docker heavily | Teams with stricter compliance controls |

Rule of thumb:

- Prefer Path A when local speed and image workflows matter most.
- Prefer Path B when you need clear supply-chain records and repeatability from fixed artifacts.
- Keep both documented so you can switch based on project policy.

## Repository layout

- docs/: guides and decisions
- scripts/host/: run from Windows PowerShell
- scripts/distro/: run inside the imported distro
- scripts/validate/: health and toolchain checks
- manifests/: provenance and source metadata

## What manifests are for

The `manifests/` folder is the environment provenance ledger for this lab.

The file `manifests/base-image-sources.json` records where each imported distro came from and what cryptographic identity was used at import time.

It is updated by both host import scripts:

- `scripts/host/import-from-container.ps1`: writes image reference, resolved digest, tar path, and tar SHA256.
- `scripts/host/import-from-tarball.ps1`: writes tar URL (or local-only), tar path, and tar SHA256.

Why this matters:

- You can rebuild an equivalent environment later from known-good inputs.
- You can compare two distros and explain exactly why they differ.
- You get lightweight change tracking for environment baselines.

Treat this file like a lockfile for base OS inputs.

## Quick start

1. Run host preflight checks:

```powershell
pwsh -File .\scripts\host\preflight.ps1
```

### Fastest practical approach (verified working)

For a Node development distro with minimal friction:

```powershell
# 1. Import Ubuntu 24.04 tarball
pwsh -File .\scripts\host\import-from-tarball.ps1 `
  -DistroName "ubuntu-dev" `
  -InstallLocation "$env:USERPROFILE\AppData\Local\WSL\ubuntu-dev" `
  -TarPath "$env:USERPROFILE\AppData\Local\wsl\rootfs\ubuntu-24.04-rootfs.tar.xz" `
  -Sha256 "13dc3c9ed4e76688ce3efaee45551dd4b5d706c2579bd91fd0de5464e34dd777" `
  -TarUrl "https://cloud-images.ubuntu.com/releases/noble/release/ubuntu-24.04-server-cloudimg-amd64-root.tar.xz"

# 2. Install baseline packages and create a non-root dev user
wsl -d ubuntu-dev -u root -- bash -lc 'set -e; apt-get update && apt-get install -y sudo curl git build-essential; id -u dev >/dev/null 2>&1 || useradd -m -s /bin/bash dev; usermod -aG sudo dev; printf "[user]\ndefault=dev\n" >/etc/wsl.conf'

# 3. Restart once so default-user config applies
wsl --shutdown

# 4. In Windows VS Code, connect to the distro once:
#    Ctrl+Shift+P -> WSL: Connect to WSL using Distro... -> ubuntu-dev
#    This installs the VS Code Server so `code .` works inside WSL.

# 5. Install Node.js LTS with nvm as dev user
wsl -d ubuntu-dev -u dev -- bash -lc 'curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/v0.40.3/install.sh | bash && export NVM_DIR="$HOME/.nvm" && . "$NVM_DIR/nvm.sh" && nvm install --lts && corepack enable && corepack prepare pnpm@10 --activate'

# 6. Verify
wsl -d ubuntu-dev -u dev -- bash -lc 'whoami && node --version && pnpm --version && git --version'
```

This skips script execution issues and dpkg lock contention by running bash commands directly.

### Common first-run gotchas

1. `code: command not found` inside WSL
   - Cause: VS Code Server has not been installed into that distro yet.
   - Fix from Windows VS Code: `Ctrl+Shift+P` -> `WSL: Connect to WSL using Distro...` -> select your distro.
   - After first connect, `code .` works from inside that distro.

2. `node -v` shows `v18.x`
   - Cause: distro/global Node from apt is first on PATH, or your shell did not load nvm.
   - Fix inside WSL:

```bash
export NVM_DIR="$HOME/.nvm"
source "$NVM_DIR/nvm.sh"
nvm install 20
nvm use 20
node -v
corepack enable
pnpm -v
```

Recommended order of operations:

1. Connect via VS Code Remote once (installs VS Code Server).
2. Configure Node 20+ with nvm and enable corepack/pnpm.
3. Run your project install (`pnpm install`).

### Detailed documentation approach

1. Choose one rootfs path:

Path A (container export):

```powershell
pwsh -File .\scripts\host\import-from-container.ps1 `
  -DistroName Ubuntu-24.04-Lab-A `
  -InstallLocation D:\WSL\Ubuntu-24.04-Lab-A `
  -TarOutputPath D:\WSL\rootfs\ubuntu-24.04-from-container.tar
```

Path B (official tarball):

```powershell
pwsh -File .\scripts\host\import-from-tarball.ps1 `
  -DistroName Ubuntu-24.04-Lab-B `
  -InstallLocation D:\WSL\Ubuntu-24.04-Lab-B `
  -TarPath D:\WSL\rootfs\ubuntu-24.04-rootfs.tar `
  -Sha256 <EXPECTED_SHA256>
```

1. Bootstrap distro as root:

```powershell
Get-Content -LiteralPath .\scripts\distro\bootstrap-root.sh -Raw | wsl -d Ubuntu-24.04-Lab-A -u root -- bash -lc "tr -d '\r' > /tmp/bootstrap-root.sh"
wsl -d Ubuntu-24.04-Lab-A -u root -- bash /tmp/bootstrap-root.sh -u dev
```

1. Bootstrap user tooling:

```powershell
Get-Content -LiteralPath .\scripts\distro\bootstrap-user.sh -Raw | wsl -d Ubuntu-24.04-Lab-A -- bash -lc "tr -d '\r' > /tmp/bootstrap-user.sh"
wsl -d Ubuntu-24.04-Lab-A -- bash /tmp/bootstrap-user.sh -n --lts
```

1. Validate environment:

```powershell
Get-Content -LiteralPath .\scripts\validate\verify-env.sh -Raw | wsl -d Ubuntu-24.04-Lab-A -- bash -lc "tr -d '\r' > /tmp/verify-env.sh"
wsl -d Ubuntu-24.04-Lab-A -- bash /tmp/verify-env.sh
```

1. Run profile-aware repo validation:

```powershell
Get-Content -LiteralPath .\scripts\validate\run-validation.sh -Raw | wsl -d Ubuntu-24.04-Lab-A -- bash -lc "tr -d '\r' > /tmp/run-validation.sh"
wsl -d Ubuntu-24.04-Lab-A -- bash -lc 'chmod +x /tmp/run-validation.sh && /tmp/run-validation.sh -p node -r /path/to/repo'
```

1. Or run validation from Windows in one command:

```powershell
pwsh -File .\scripts\host\run-validation-in-wsl.ps1 `
  -DistroName Ubuntu-24.04-Lab-A `
  -Stack node `
  -RepoPathInWsl /home/dev/my-repo
```

## Recommended host assumptions

- Windows 11 with WSL 2
- PowerShell 7 (recommended) or Windows PowerShell 5.1
- Admin rights for initial WSL setup
- Docker Desktop (for Path A)
- Storage outside OneDrive-synced folders for distro VHD and tar artifacts

## Configurable files and how to adapt them

This lab is intentionally script-first, so different app stacks only require editing a few files.

### Host-side configuration

- `scripts/host/preflight.ps1`
  - Add checks for required host tools by stack.
  - Example: add `python`, `dotnet`, `go`, or `java` checks for your target projects.

- `scripts/host/import-from-container.ps1`
  - Change `-ImageRef` to pin a different base image tag.
  - If you maintain internal images, point to your private registry and keep digest capture enabled.

- `scripts/host/import-from-tarball.ps1`
  - Supply your internal artifact URL via `-TarUrl` and enforce `-Sha256`.
  - Use this path for stricter release pipelines.

- `scripts/host/run-validation-in-wsl.ps1`
  - Copies validation scripts to `/tmp` in the target distro and executes profile checks.
  - Use for one-command validation from Windows terminals or CI-like local checks.
  - Accepts profile and optional command overrides.

Host helper examples:

```powershell
# Node defaults.
pwsh -File .\scripts\host\run-validation-in-wsl.ps1 -DistroName Ubuntu-24.04-Lab-A -Stack node -RepoPathInWsl /home/dev/my-node-app

# Python with explicit test command.
pwsh -File .\scripts\host\run-validation-in-wsl.ps1 -DistroName Ubuntu-24.04-Lab-A -Stack python -RepoPathInWsl /home/dev/my-api -TestCmd 'pytest -q'

# .NET with release build override.
pwsh -File .\scripts\host\run-validation-in-wsl.ps1 -DistroName Ubuntu-24.04-Lab-A -Stack dotnet -RepoPathInWsl /home/dev/my-service -BuildCmd 'dotnet build -c Release --nologo'

# Polyglot validation, skip base environment check if already verified.
pwsh -File .\scripts\host\run-validation-in-wsl.ps1 -DistroName Ubuntu-24.04-Lab-A -Stack polyglot -RepoPathInWsl /home/dev/monorepo -SkipBase
```

- `manifests/base-image-sources.json`
  - Keep one entry per import event.
  - Add fields if your org needs ticket IDs, approver IDs, or build pipeline IDs.

### Distro bootstrap configuration

- `scripts/distro/bootstrap-root.sh`
  - Baseline OS packages: update the apt package list for each stack.
  - User defaults: adjust `-u` for naming conventions.
  - systemd behavior: toggle with `-s true|false`.

Common package additions by environment:

- Node-heavy: `pkg-config`, `python3`, `make`, `g++` for native modules.
- Python: `python3`, `python3-venv`, `python3-pip`, `pipx`.
- .NET: Microsoft package feed bootstrap + `dotnet-sdk-*`.
- Java: `openjdk-21-jdk`, `maven` or `gradle`.
- Go: distro Go package or tarball install strategy.

- `scripts/distro/bootstrap-user.sh`
  - Node policy: adjust NVM install version, default Node channel, and pnpm version.
  - Package manager policy: keep corepack enabled, set pinned pnpm version for team consistency.

### Validation configuration

- `scripts/validate/verify-env.sh`
  - Add stack-specific checks and smoke tests.
  - Examples:
    - Python: `python3 --version`, virtualenv create, `pip install -r requirements.txt`.
    - .NET: `dotnet --info`, restore/build a sample solution.
    - Java: `java -version`, `mvn -v`, run `mvn -q test` in a sample project.
    - Go: `go version`, `go test ./...` in a sample module.

- `scripts/validate/run-validation.sh`
  - Profile-aware wrapper around base environment checks + repo checks.
  - Profiles: `node`, `python`, `dotnet`, `polyglot`.
  - Optional overrides: `--lint-cmd`, `--test-cmd`, `--build-cmd`.
  - Skip base environment check when needed with `--skip-base`.

Validation wrapper examples:

```bash
# Node repo using default lint/test/build scripts.
./scripts/validate/run-validation.sh -p node -r /workspace/my-node-app

# Python repo with explicit test command override.
./scripts/validate/run-validation.sh -p python -r /workspace/my-api --test-cmd 'pytest -q'

# .NET repo with release build override.
./scripts/validate/run-validation.sh -p dotnet -r /workspace/my-service --build-cmd 'dotnet build -c Release --nologo'

# Monorepo auto-detection for Node/Python/.NET markers.
./scripts/validate/run-validation.sh -p polyglot -r /workspace/monorepo
```

### Documentation as code

- `docs/node-tooling.md`: tune version pin policy and upgrade cadence.
- `docs/provisioning.md`: encode your team's first-boot standards.
- `docs/snapshots-and-recovery.md`: define snapshot naming and retention for each app family.

## Suggested profiles by framework

Use these as quick starting conventions.

### Node web apps (Next.js, Express, Nest)

- Keep current defaults (`nvm + corepack + pnpm`).
- Add native build deps in root bootstrap.
- Add validation smoke test that installs dependencies and runs the app test command.

### Python services (FastAPI, Django)

- Add Python toolchain in root bootstrap.
- Add user bootstrap steps for `pipx` and `poetry` or `uv` if desired.
- Replace Node smoke test with venv create + dependency install + test run.

### .NET services (ASP.NET Core)

- Add Microsoft package feed and `dotnet-sdk` install in root bootstrap.
- Add validation with `dotnet restore` and `dotnet test`.
- Keep manifest policy unchanged for rootfs provenance.

### Polyglot monorepos

- Keep root bootstrap minimal and split language-specific setup into optional scripts.
- Extend validation script with profile flags per stack.
- Track each imported distro baseline in `base-image-sources.json` to compare environment drift.

## CI guardrails

This repo now includes `.github/workflows/validation.yml` to enforce baseline quality checks on pull requests and pushes to `master`.

Checks included:

- Bash syntax parse for all `*.sh` scripts.
- PowerShell parser checks for all `*.ps1` scripts.
- Documentation guardrails for PowerShell command formatting.
- Behavioral checks to ensure Python validation fails on real test/build failures and passes on healthy repos.

Local equivalents:

```powershell
# PowerShell parser check
$files = git ls-files '*.ps1'
foreach ($file in $files) {
  [System.Management.Automation.Language.Parser]::ParseFile($file, [ref]$null, [ref]$null) | Out-Null
}

# Shell syntax check (from Windows host)
wsl -- bash -lc "cd /mnt/c/Users/<you>/path/to/learn_wsl_for_dev && git ls-files '*.sh' | while read -r f; do bash -n \"$f\"; done"
```

## Key references

- big-bus.md
- docs/prerequisites.md
- docs/path-a-container-export.md
- docs/path-b-official-tarball.md
- docs/provisioning.md
- docs/node-tooling.md
- docs/snapshots-and-recovery.md

## Troubleshooting

### dpkg lock contention on bootstrap retry

If you see `E: Could not get lock /var/lib/dpkg/lock-frontend`, the distro has an interrupted apt process.

**Fix:**

```powershell
wsl -d your-distro -- bash -c "dpkg --configure -a && apt-get update"
```

Or restart WSL cleanly:

```powershell
wsl --shutdown
wsl -d your-distro -- bash -c "apt-get update && apt-get install -y package-name"
```

### "Failed to translate C:\" warnings after wsl --shutdown

These come from a bloated inherited PATH. Clean the distro's environment:

```bash
wsl -d your-distro -- bash -c "echo 'PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin' | sudo tee /etc/environment"
wsl --shutdown
```

Then verify:

```powershell
wsl -d your-distro -- bash -c "echo \$PATH"
```

### Script execution fails but bash commands work

Direct bash commands from PowerShell are more reliable than shell scripts in WSL when apt is in flux:

**Instead of:**

```powershell
wsl -d distro -- bash /tmp/bootstrap.sh
```

**Use:**

```powershell
wsl -d distro -- bash -c "apt-get update && apt-get install -y package1 package2"
```

The scripts are good for reference and idempotent operations, but direct commands avoid script execution context issues.

### Verify your distro is ready for development

```powershell
wsl -d ubuntu-dev -- bash -c "
echo '=== System ==='; whoami; id
echo '=== Node ==='; node --version && pnpm --version
echo '=== Tools ==='; git --version && curl --version && gcc --version
"
```
