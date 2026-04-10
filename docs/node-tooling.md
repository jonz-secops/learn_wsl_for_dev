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
