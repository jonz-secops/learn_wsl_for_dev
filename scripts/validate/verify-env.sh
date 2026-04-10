#!/usr/bin/env bash
set -euo pipefail

fail() {
  echo "[FAIL] $1"
  exit 1
}

pass() {
  echo "[PASS] $1"
}

command -v whoami >/dev/null 2>&1 || fail "whoami missing"
command -v sudo >/dev/null 2>&1 || fail "sudo missing"
command -v git >/dev/null 2>&1 || fail "git missing"
command -v node >/dev/null 2>&1 || fail "node missing"
command -v npm >/dev/null 2>&1 || fail "npm missing"
command -v pnpm >/dev/null 2>&1 || fail "pnpm missing"

current_user="$(whoami)"
[[ "$current_user" != "root" ]] || fail "current user should not be root"
pass "non-root default user: $current_user"

sudo -n true >/dev/null 2>&1 || echo "[INFO] sudo requires password as expected"

node -v >/dev/null
npm -v >/dev/null
pnpm -v >/dev/null
pass "node/npm/pnpm available"

node_major="$(node -p 'process.versions.node.split(".")[0]')"
if [[ "$node_major" -lt 20 ]]; then
  fail "node major version must be >= 20 (current: $(node -v))"
fi
pass "node major version is >= 20"

if command -v systemctl >/dev/null 2>&1; then
  systemctl --version >/dev/null && pass "systemd tools available"
else
  echo "[INFO] systemctl not present (systemd may be disabled)"
fi

tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

pushd "$tmp_dir" >/dev/null
npm init -y >/dev/null 2>&1
pnpm install >/dev/null 2>&1 || fail "pnpm install failed in smoke project"
popd >/dev/null

pass "smoke test completed"
echo "Environment verification complete."
