# ELI5: Build Your Own WSL Dev Box (Path B Tarball)

This guide explains the process like you are setting up a new toy box:

- First, pick what toys you need (runtime and packages).
- Next, build a clean toy box (Ubuntu from a tarball).
- Then, test it.
- Finally, use it for real project work.

## 1. Big picture in plain words

Think of this as making a reusable Linux workspace on Windows.

- Windows is your house.
- WSL is a room inside the house.
- Ubuntu tarball is the empty room kit.
- Bootstrap scripts are your furniture setup instructions.
- Validation scripts are the checklist that says "everything works".

## 2. Decide your app environment first

Before building the room, decide what kind of app you are building.

Common profiles:

- Node app: node, npm, pnpm, build tools.
- Python app: python3, venv, pip, pytest.
- .NET app: dotnet sdk, restore, test tools.
- Polyglot app: mix of the above.

Use this rule:

- Put machine-level tools in root bootstrap.
- Put user-level tools in user bootstrap.
- Put "does it work" checks in validation scripts.

## 3. Files you customize

Start from these files:

- scripts/distro/bootstrap-root.sh
- scripts/distro/bootstrap-user.sh
- scripts/validate/verify-env.sh
- scripts/validate/run-validation.sh

What each file does:

- bootstrap-root.sh: installs Linux packages and sets default user/system config.
- bootstrap-user.sh: installs runtime tools for the dev user.
- verify-env.sh: checks baseline environment health.
- run-validation.sh: runs app-profile checks (node/python/dotnet/polyglot).

## 4. Customize by runtime (ELI5 examples)

### Node project

In root bootstrap, keep/add:

- build-essential
- curl
- git
- python3 (useful for native module builds)

In user bootstrap, keep:

- nvm install
- Node LTS install
- corepack enable
- pnpm activation

In validation:

- node -v
- npm -v
- pnpm -v
- app lint/test/build commands

### Python project

In root bootstrap, add:

- python3
- python3-venv
- python3-pip

In user bootstrap, optionally add:

- pipx
- poetry or uv

In validation:

- python3 --version
- create venv
- install dependencies
- run tests

### .NET project

In root bootstrap, add:

- Microsoft package feed setup
- dotnet-sdk

In validation:

- dotnet --info
- dotnet restore
- dotnet test

## 5. Build Path B tarball environment (step by step)

Path B means: get an Ubuntu tarball, verify it, import it into WSL.

### Step 1: Run host preflight

Run:

```powershell
pwsh -File .\scripts\host\preflight.ps1
```

This confirms WSL is ready.

### Step 2: Get trusted tarball + SHA256

You need:

- tarball file path (or URL)
- expected SHA256 hash

### Step 3: Import using Path B script

Run:

```powershell
pwsh -File .\scripts\host\import-from-tarball.ps1 `
  -DistroName Ubuntu-24.04-Dev-PathB `
  -InstallLocation D:\WSL\Ubuntu-24.04-Dev-PathB `
  -TarPath D:\WSL\rootfs\ubuntu-24.04-rootfs.tar `
  -Sha256 <EXPECTED_SHA256>
```

Optional if downloading in-script:

- add -TarUrl <trusted_url>

What this gives you:

- a new distro imported in WSL 2
- a provenance record in manifests/base-image-sources.json

### Step 4: Run root bootstrap in the new distro

Run:

```powershell
Get-Content -LiteralPath .\scripts\distro\bootstrap-root.sh -Raw | wsl -d Ubuntu-24.04-Dev-PathB -u root -- bash -lc "tr -d '\r' > /tmp/bootstrap-root.sh"
wsl -d Ubuntu-24.04-Dev-PathB -u root -- bash /tmp/bootstrap-root.sh -u dev
```

Then restart WSL:

```powershell
wsl --shutdown
```

### Step 5: Run user bootstrap

Run:

```powershell
Get-Content -LiteralPath .\scripts\distro\bootstrap-user.sh -Raw | wsl -d Ubuntu-24.04-Dev-PathB -- bash -lc "tr -d '\r' > /tmp/bootstrap-user.sh"
wsl -d Ubuntu-24.04-Dev-PathB -- bash /tmp/bootstrap-user.sh -n --lts
```

### Step 6: Validate baseline

Run:

```powershell
Get-Content -LiteralPath .\scripts\validate\verify-env.sh -Raw | wsl -d Ubuntu-24.04-Dev-PathB -- bash -lc "tr -d '\r' > /tmp/verify-env.sh"
wsl -d Ubuntu-24.04-Dev-PathB -- bash /tmp/verify-env.sh
```

### Step 7: Validate app profile

From Windows, one-command helper:

```powershell
pwsh -File .\scripts\host\run-validation-in-wsl.ps1 `
  -DistroName Ubuntu-24.04-Dev-PathB `
  -Stack node `
  -RepoPathInWsl /home/dev/my-repo
```

Change -Stack to python or dotnet as needed.

## 6. How this helps a real development project

This setup gives your project a repeatable Linux environment on every machine.

### Daily use flow

1. Open project in WSL distro.
2. Run profile validation before coding.
3. Code, run tests, and build in same distro.
4. Re-run validation before commit.

### Team use flow

1. Team shares same bootstrap scripts.
2. Team uses same base tarball + SHA256 policy.
3. Everyone validates with same commands.
4. Fewer "works on my machine" problems.

### Agentic development use flow

For Codex-like agent runs, this gives:

- stable Linux runtime
- known package versions
- clear validation gate before/after changes
- easier debugging with provenance logs

## 7. Quick troubleshooting

- Hash mismatch on import:
  - Wrong tarball or wrong SHA256. Re-download and verify.
- Imported distro starts as root:
  - Run bootstrap-root.sh and set default user in wsl.conf.
- Commands work in one distro but not another:
  - Re-run bootstrap scripts and compare manifests/base-image-sources.json entries.

## 8. One-page checklist

1. Customize bootstrap and validation scripts for your runtime.
2. Import Ubuntu using Path B tarball + SHA256.
3. Run root bootstrap.
4. Run user bootstrap.
5. Run baseline verify.
6. Run profile validation for your app.
7. Start coding in that distro.
