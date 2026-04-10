# Node Tooling Strategy

Default strategy: nvm + corepack.

## Why

- nvm handles Node versions per user
- corepack manages package manager shims (pnpm, yarn)
- npm ships with Node; pnpm activated via corepack

## Hybrid reproducibility policy

Strict:

- Base rootfs input provenance (digest/checksum)

Practical:

- Pin Node channel (for example LTS)
- Pin pnpm major (for example pnpm@10)
- Revisit pins on regular cadence

## Bootstrap: Proven Working Steps

After distro import, set up Node tooling from PowerShell (tested and verified):

### 1. Install system packages

```powershell
wsl -d your-distro -- bash -c "apt-get update && apt-get install -y curl git build-essential"
```

### 2. Install nvm (Node Version Manager)

```powershell
wsl -d your-distro -- bash -c "curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/v0.40.1/install.sh | bash"
```

### 3. Install Node.js 20 LTS and enable corepack/pnpm

```powershell
wsl -d your-distro -- bash -c "export NVM_DIR=/root/.nvm && . /root/.nvm/nvm.sh && nvm install 20 && npm install -g corepack && corepack enable"
```

### 4. Verify

```powershell
wsl -d your-distro -- bash -c "node --version && npm --version && pnpm --version"
```

Result:

```text
v20.20.2
10.8.2
10.33.0
```

## Typical commands inside distro

```bash
export NVM_DIR="$HOME/.nvm"
source "$NVM_DIR/nvm.sh"

nvm install --lts
nvm alias default 'lts/*'

corepack enable
corepack prepare pnpm@10 --activate

node -v
npm -v
pnpm -v
```

## Common WSL gotchas

### 1. `code` command not found inside distro

Cause:

- VS Code Server is not installed in that WSL distro yet.

Fix (from Windows VS Code):

1. Press `Ctrl+Shift+P`.
2. Run `WSL: Connect to WSL using Distro...`.
3. Pick your distro.

After first connection, VS Code installs its server in the distro and `code .` works from WSL.

### 2. Node 18 is active instead of Node 20+

Cause:

- Ubuntu package Node (often 18.x) is active, or nvm was not loaded in the shell.

Fix (inside WSL):

```bash
export NVM_DIR="$HOME/.nvm"
source "$NVM_DIR/nvm.sh"
nvm install 20
nvm use 20
node -v  # should be v20.x
corepack enable
pnpm -v
```

Recommended order for new distros:

1. Connect from Windows VS Code to install VS Code Server.
2. Install/use Node 20+ with nvm.
3. Enable corepack and verify pnpm.
