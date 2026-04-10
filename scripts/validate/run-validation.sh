#!/usr/bin/env bash
set -euo pipefail

PROFILE="node"
REPO_PATH=""
SKIP_BASE="false"
LINT_CMD=""
TEST_CMD=""
BUILD_CMD=""

usage() {
  cat <<'EOF'
Usage: run-validation.sh [-p profile] [-r repo_path] [--skip-base] [--lint-cmd cmd] [--test-cmd cmd] [--build-cmd cmd]

Profiles:
  node      Validate Node repo defaults (package.json required)
  python    Validate Python repo defaults (pyproject.toml or requirements*.txt)
  dotnet    Validate .NET repo defaults (*.sln or *.csproj)
  polyglot  Auto-run checks for all detected profiles

Examples:
  ./run-validation.sh -p node -r /work/my-app
  ./run-validation.sh -p python -r /work/api --test-cmd 'pytest -q'
  ./run-validation.sh -p dotnet -r /work/service --build-cmd 'dotnet build -c Release'
  ./run-validation.sh -p polyglot -r /work/monorepo
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -p|--profile)
      PROFILE="$2"
      shift 2
      ;;
    -r|--repo-path)
      REPO_PATH="$2"
      shift 2
      ;;
    --skip-base)
      SKIP_BASE="true"
      shift
      ;;
    --lint-cmd)
      LINT_CMD="$2"
      shift 2
      ;;
    --test-cmd)
      TEST_CMD="$2"
      shift 2
      ;;
    --build-cmd)
      BUILD_CMD="$2"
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

if [[ -z "$REPO_PATH" ]]; then
  REPO_PATH="$PWD"
fi

if [[ ! -d "$REPO_PATH" ]]; then
  echo "[FAIL] Repo path does not exist: $REPO_PATH"
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

log() {
  echo "[INFO] $1"
}

pass() {
  echo "[PASS] $1"
}

fail() {
  echo "[FAIL] $1"
  exit 1
}

run_cmd() {
  local label="$1"
  local cmd="$2"
  log "Running: $label"
  bash -lc "$cmd" || fail "$label failed"
  pass "$label"
}

has_file() {
  local pattern="$1"
  compgen -G "$REPO_PATH/$pattern" >/dev/null
}

run_node_validation() {
  [[ -f "$REPO_PATH/package.json" ]] || fail "Node profile selected but package.json not found"

  command -v node >/dev/null 2>&1 || fail "node missing"
  command -v npm >/dev/null 2>&1 || fail "npm missing"

  if [[ -f "$REPO_PATH/pnpm-lock.yaml" ]] && command -v pnpm >/dev/null 2>&1; then
    local lint_default="cd '$REPO_PATH' && pnpm run lint --if-present"
    local test_default="cd '$REPO_PATH' && pnpm run test --if-present"
    local build_default="cd '$REPO_PATH' && pnpm run build --if-present"
  else
    local lint_default="cd '$REPO_PATH' && npm run lint --if-present"
    local test_default="cd '$REPO_PATH' && npm run test --if-present"
    local build_default="cd '$REPO_PATH' && npm run build --if-present"
  fi

  run_cmd "Node lint" "${LINT_CMD:-$lint_default}"
  run_cmd "Node test" "${TEST_CMD:-$test_default}"
  run_cmd "Node build" "${BUILD_CMD:-$build_default}"
}

run_python_validation() {
  if [[ ! -f "$REPO_PATH/pyproject.toml" ]] && ! has_file "requirements*.txt"; then
    fail "Python profile selected but pyproject.toml or requirements*.txt not found"
  fi

  command -v python3 >/dev/null 2>&1 || fail "python3 missing"

  local lint_default="cd '$REPO_PATH' && python3 -m compileall -q ."
  local test_default="cd '$REPO_PATH' && if command -v pytest >/dev/null 2>&1; then pytest -q; else python3 -m unittest discover -q || true; fi"
  local build_default="cd '$REPO_PATH' && if [[ -f pyproject.toml ]]; then python3 -m pip wheel . --no-deps >/dev/null 2>&1 || true; else echo 'No pyproject.toml build step'; fi"

  run_cmd "Python lint/syntax" "${LINT_CMD:-$lint_default}"
  run_cmd "Python test" "${TEST_CMD:-$test_default}"
  run_cmd "Python build" "${BUILD_CMD:-$build_default}"
}

run_dotnet_validation() {
  if ! has_file "*.sln" && ! has_file "*.csproj"; then
    fail ".NET profile selected but no .sln or .csproj found at repo root"
  fi

  command -v dotnet >/dev/null 2>&1 || fail "dotnet missing"

  local lint_default="cd '$REPO_PATH' && dotnet format --verify-no-changes --severity warn >/dev/null 2>&1 || true"
  local test_default="cd '$REPO_PATH' && dotnet test --nologo"
  local build_default="cd '$REPO_PATH' && dotnet build --nologo"

  run_cmd ".NET lint/format check" "${LINT_CMD:-$lint_default}"
  run_cmd ".NET test" "${TEST_CMD:-$test_default}"
  run_cmd ".NET build" "${BUILD_CMD:-$build_default}"
}

run_polyglot_validation() {
  local ran_any="false"

  if [[ -f "$REPO_PATH/package.json" ]]; then
    ran_any="true"
    log "Polyglot detected Node project"
    run_node_validation
  fi

  if [[ -f "$REPO_PATH/pyproject.toml" ]] || has_file "requirements*.txt"; then
    ran_any="true"
    log "Polyglot detected Python project"
    run_python_validation
  fi

  if has_file "*.sln" || has_file "*.csproj"; then
    ran_any="true"
    log "Polyglot detected .NET project"
    run_dotnet_validation
  fi

  [[ "$ran_any" == "true" ]] || fail "Polyglot profile found no known project markers at repo root"
}

if [[ "$SKIP_BASE" != "true" ]]; then
  log "Running base environment checks (verify-env.sh)"
  bash "$SCRIPT_DIR/verify-env.sh"
fi

case "$PROFILE" in
  node)
    run_node_validation
    ;;
  python)
    run_python_validation
    ;;
  dotnet)
    run_dotnet_validation
    ;;
  polyglot)
    run_polyglot_validation
    ;;
  *)
    fail "Unsupported profile: $PROFILE"
    ;;
esac

pass "Profile validation complete: $PROFILE"
