#!/usr/bin/env bash
set -euo pipefail

INSTALL_NODE="false"
NODE_SPEC="--lts"
PNPM_VERSION="pnpm@10"

usage() {
  cat <<'EOF'
Usage: bootstrap-user.sh [options]

Options:
  -n, --install-node           Install Node via nvm (default Node spec is LTS)
  -l, --lts                    Use latest LTS Node (default)
      --node-spec <spec>       Node version/channel passed to nvm install (for example 22, v22.15.0, lts/*)
  -p, --pnpm-version <pkg>     Corepack package spec for pnpm (default: pnpm@10)
  -h, --help                   Show help
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -n|--install-node)
      INSTALL_NODE="true"
      shift
      ;;
    -l|--lts)
      NODE_SPEC="--lts"
      shift
      ;;
    --node-spec)
      [[ $# -ge 2 ]] || { echo "Missing value for --node-spec"; usage; exit 1; }
      NODE_SPEC="$2"
      shift 2
      ;;
    -p|--pnpm|--pnpm-version)
      [[ $# -ge 2 ]] || { echo "Missing value for $1"; usage; exit 1; }
      PNPM_VERSION="$2"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown argument: $1"
      usage
      exit 1
      ;;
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
  if [[ "$NODE_SPEC" == "--lts" ]]; then
    nvm install --lts
    nvm alias default 'lts/*'
  else
    nvm install "$NODE_SPEC"
    nvm alias default "$NODE_SPEC"
  fi
  nvm use default >/dev/null
fi

if command -v node >/dev/null 2>&1; then
  corepack enable
  corepack prepare "$PNPM_VERSION" --activate
else
  echo "Node not found. Re-run with -n (or --install-node) to install Node first."
  exit 1
fi

echo "User bootstrap complete."
node -v
npm -v
pnpm -v
