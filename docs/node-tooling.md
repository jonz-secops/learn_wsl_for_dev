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
```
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
