#!/usr/bin/env bash
set -euo pipefail

INSTALL_NODE="false"
NODE_SPEC="--lts"
PNPM_VERSION="pnpm@10"

while getopts ":nlp:" opt; do
  case "$opt" in
    n) INSTALL_NODE="true" ;;
    l) NODE_SPEC="--lts" ;;
    p) PNPM_VERSION="$OPTARG" ;;
    *) echo "Usage: $0 [-n] [-l] [-p pnpm@10]"; exit 1 ;;
  esac
done

if [[ "$(id -u)" -eq 0 ]]; then
  echo "Run this script as non-root user."
  exit 1
fi

export NVM_DIR="$HOME/.nvm"

if [[ ! -s "$NVM_DIR/nvm.sh" ]]; then
  curl -fsSL https://raw.githubusercontent.com/nvm-sh/nvm/v0.40.3/install.sh | bash
fi

# shellcheck disable=SC1090
source "$NVM_DIR/nvm.sh"

if [[ "$INSTALL_NODE" == "true" ]]; then
  nvm install $NODE_SPEC
  nvm alias default "$NODE_SPEC"
fi

if command -v node >/dev/null 2>&1; then
  corepack enable
  corepack prepare "$PNPM_VERSION" --activate
else
  echo "Node not found. Re-run with -n to install Node first."
  exit 1
fi

echo "User bootstrap complete."
node -v
npm -v
pnpm -v
