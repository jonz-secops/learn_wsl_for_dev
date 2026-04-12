#!/usr/bin/env bash
set -euo pipefail

DEV_USER="${DEV_USER:-dev}"
NVM_VERSION="${NVM_VERSION:-v0.40.3}"
NODE_SPEC="${NODE_SPEC:---lts}"
PNPM_SPEC="${PNPM_SPEC:-pnpm@10}"
GO_VERSION="${GO_VERSION:-1.24.3}"
ZIG_VERSION="${ZIG_VERSION:-0.15.2}"
RUST_TOOLCHAIN="${RUST_TOOLCHAIN:-stable}"
JAVA_PACKAGE="${JAVA_PACKAGE:-temurin-21-jdk}"
INSTALL_ZLS="${INSTALL_ZLS:-false}"
ZLS_INSTALL_METHOD="${ZLS_INSTALL_METHOD:-binary}"
ZLS_VERSION="${ZLS_VERSION:-latest}"

if [[ "$(id -u)" -ne 0 ]]; then
  echo "Run this script as root."
  exit 1
fi

export DEBIAN_FRONTEND=noninteractive

echo "== Big Bus bootstrap: base packages =="
apt-get update
apt-get install -y --no-install-recommends \
  apt-transport-https \
  ca-certificates \
  curl \
  wget \
  gnupg \
  lsb-release \
  software-properties-common \
  sudo \
  git \
  openssh-client \
  jq \
  yq \
  unzip \
  zip \
  tar \
  xz-utils \
  file \
  build-essential \
  pkg-config \
  cmake \
  ninja-build \
  gdb \
  lldb \
  clang \
  llvm \
  clangd \
  clang-tidy \
  cppcheck \
  ripgrep \
  fd-find \
  fzf \
  tmux \
  direnv

if command -v fdfind >/dev/null 2>&1; then
  ln -sfn "$(command -v fdfind)" /usr/local/bin/fd
fi

source /etc/os-release

echo "== Big Bus bootstrap: external apt repositories =="

# Deadsnakes for Python 3.14 packages.
add-apt-repository -y ppa:deadsnakes/ppa

# Microsoft packages for .NET SDK.
if [[ ! -f /etc/apt/sources.list.d/microsoft-prod.list ]]; then
  curl -fsSL "https://packages.microsoft.com/config/ubuntu/${VERSION_ID}/packages-microsoft-prod.deb" -o /tmp/packages-microsoft-prod.deb
  dpkg -i /tmp/packages-microsoft-prod.deb
fi

# Docker CLI.
install -m 0755 -d /etc/apt/keyrings
if [[ ! -f /etc/apt/keyrings/docker.gpg ]]; then
  curl -fsSL https://download.docker.com/linux/ubuntu/gpg | gpg --dearmor -o /etc/apt/keyrings/docker.gpg
  chmod a+r /etc/apt/keyrings/docker.gpg
fi
cat >/etc/apt/sources.list.d/docker.list <<EOF
# Docker packages
deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu ${VERSION_CODENAME} stable
EOF

# Eclipse Adoptium (OpenJDK builds, no Oracle).
if [[ ! -f /etc/apt/keyrings/adoptium.gpg ]]; then
  curl -fsSL https://packages.adoptium.net/artifactory/api/gpg/key/public | gpg --dearmor -o /etc/apt/keyrings/adoptium.gpg
  chmod a+r /etc/apt/keyrings/adoptium.gpg
fi
cat >/etc/apt/sources.list.d/adoptium.list <<EOF
# Adoptium packages
deb [signed-by=/etc/apt/keyrings/adoptium.gpg] https://packages.adoptium.net/artifactory/deb ${VERSION_CODENAME} main
EOF

echo "== Big Bus bootstrap: language/runtime packages =="
apt-get update

python_packages=(python3 python3-pip python3-venv pipx)
if apt-cache show python3.14 >/dev/null 2>&1; then
  python_packages+=(python3.14 python3.14-dev python3.14-venv)
else
  echo "[WARN] python3.14 package not found in apt repos; keeping system python3 and uv fallback."
fi

apt-get install -y --no-install-recommends \
  "${python_packages[@]}" \
  docker-ce-cli \
  dotnet-sdk-10.0 \
  "${JAVA_PACKAGE}"

if ! id "${DEV_USER}" >/dev/null 2>&1; then
  useradd -m -s /bin/bash "${DEV_USER}"
fi
usermod -aG sudo "${DEV_USER}"
getent group docker >/dev/null 2>&1 || groupadd docker
usermod -aG docker "${DEV_USER}"

# Linux-side repository root for daily development.
install -d -m 0755 -o "${DEV_USER}" -g "${DEV_USER}" /workspace

echo "%sudo ALL=(ALL:ALL) ALL" >/etc/sudoers.d/90-big-bus-sudo
chmod 440 /etc/sudoers.d/90-big-bus-sudo

cat >/etc/wsl.conf <<EOF
[boot]
systemd=true

[interop]
appendWindowsPath=false

[user]
default=${DEV_USER}
EOF

CURL_RETRIES="${CURL_RETRIES:-5}"
CURL_CONNECT_TIMEOUT="${CURL_CONNECT_TIMEOUT:-20}"
CURL_MAX_TIME="${CURL_MAX_TIME:-900}"

curl_head_ok() {
  local url="$1"
  curl -fLSI \
    --retry "$CURL_RETRIES" \
    --connect-timeout "$CURL_CONNECT_TIMEOUT" \
    --max-time 60 \
    "$url" >/dev/null 2>&1
}

curl_get_text() {
  local url="$1"
  echo "[INFO] Fetching metadata: $url" >&2
  curl -fsSL \
    --retry "$CURL_RETRIES" \
    --connect-timeout "$CURL_CONNECT_TIMEOUT" \
    --max-time "$CURL_MAX_TIME" \
    "$url"
}

curl_download() {
  local url="$1"
  local out="$2"
  local label="$3"

  echo "[INFO] Downloading $label from: $url"
  curl -fL \
    --retry "$CURL_RETRIES" \
    --connect-timeout "$CURL_CONNECT_TIMEOUT" \
    --max-time "$CURL_MAX_TIME" \
    --progress-bar \
    "$url" -o "$out"

  echo "[INFO] Downloaded $label to: $out"
}

install_go() {
  local go_arch
  local go_tarball
  local go_url
  local latest_tarball

  case "$(dpkg --print-architecture)" in
    amd64) go_arch="amd64" ;;
    arm64) go_arch="arm64" ;;
    *)
      echo "Unsupported architecture for Go install."
      return 1
      ;;
  esac

  go_tarball="go${GO_VERSION}.linux-${go_arch}.tar.gz"
  go_url="https://go.dev/dl/${go_tarball}"
  echo "[INFO] Resolving Go archive for linux/$go_arch"

  if ! curl_head_ok "$go_url"; then
    echo "[WARN] Requested Go version ${GO_VERSION} not found for ${go_arch}; resolving latest stable."
    latest_tarball="$(curl_get_text 'https://go.dev/dl/?mode=json' | jq -r --arg arch "$go_arch" '.[] | .files[]? | select(.os == "linux" and .arch == $arch and .kind == "archive") | .filename' | head -n 1)"

    if [[ -z "$latest_tarball" ]]; then
      echo "[ERROR] Could not resolve a Go archive for linux/$go_arch from go.dev"
      return 1
    fi

    go_tarball="$latest_tarball"
    go_url="https://go.dev/dl/${go_tarball}"
    echo "[INFO] Using Go tarball: ${go_tarball}"
  fi

  curl_download "$go_url" "/tmp/${go_tarball}" "Go"

  rm -rf /usr/local/go
  tar -C /usr/local -xzf "/tmp/${go_tarball}"

  ln -sfn /usr/local/go/bin/go /usr/local/bin/go
  ln -sfn /usr/local/go/bin/gofmt /usr/local/bin/gofmt
}

install_zig() {
  local zig_key
  local zig_json
  local zig_tarball_url
  local zig_tarball
  local zig_dir
  local fallback_version

  case "$(dpkg --print-architecture)" in
    amd64)
      zig_key="x86_64-linux"
      ;;
    arm64)
      zig_key="aarch64-linux"
      ;;
    *)
      echo "Unsupported architecture for Zig install."
      return 1
      ;;
  esac

  echo "[INFO] Resolving Zig archive for $zig_key"
  zig_json="$(curl_get_text 'https://ziglang.org/download/index.json')"

  if ! printf '%s' "$zig_json" | jq -e . >/dev/null 2>&1; then
    echo "[ERROR] Zig metadata response is not valid JSON (network/proxy/intermediate page likely)."
    echo "[ERROR] Response head: $(printf '%s' "$zig_json" | head -c 200 | tr '\n' ' ')"
    return 1
  fi

  zig_tarball_url="$(printf '%s' "$zig_json" | jq -r --arg version "$ZIG_VERSION" --arg key "$zig_key" '.[$version][$key].tarball // empty')"

  if [[ -z "$zig_tarball_url" ]]; then
    echo "[WARN] Requested Zig version ${ZIG_VERSION} not found for ${zig_key}; resolving latest stable."
    fallback_version="$(printf '%s' "$zig_json" | jq -r 'keys[] | select(. != "master")' | sort -V | tail -n 1)"
    zig_tarball_url="$(printf '%s' "$zig_json" | jq -r --arg version "$fallback_version" --arg key "$zig_key" '.[$version][$key].tarball // empty')"

    if [[ -z "$zig_tarball_url" ]]; then
      echo "[ERROR] Could not resolve a Zig tarball for ${zig_key}"
      return 1
    fi

    echo "[INFO] Using Zig version: ${fallback_version}"
  fi

  zig_tarball="${zig_tarball_url##*/}"
  zig_dir="${zig_tarball%.tar.xz}"

  curl_download "$zig_tarball_url" "/tmp/${zig_tarball}" "Zig"

  rm -rf "/opt/${zig_dir}"
  tar -C /opt -xJf "/tmp/${zig_tarball}"

  ln -sfn "/opt/${zig_dir}/zig" /usr/local/bin/zig
}

echo "== Big Bus bootstrap: Go and Zig binaries =="
install_go
install_zig

cat >/tmp/big-bus-user-bootstrap.sh <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

NVM_VERSION="${NVM_VERSION:-v0.40.3}"
NODE_SPEC="${NODE_SPEC:---lts}"
PNPM_SPEC="${PNPM_SPEC:-pnpm@10}"
RUST_TOOLCHAIN="${RUST_TOOLCHAIN:-stable}"
INSTALL_ZLS="${INSTALL_ZLS:-false}"
ZLS_INSTALL_METHOD="${ZLS_INSTALL_METHOD:-binary}"
ZLS_VERSION="${ZLS_VERSION:-latest}"

append_if_missing() {
  local line="$1"
  local file="$2"
  grep -qxF "$line" "$file" 2>/dev/null || echo "$line" >>"$file"
}

install_zls_from_release() {
  local zls_key
  local api_url
  local release_json
  local asset_url
  local asset_name
  local tmpdir
  local extracted_bin

  case "$(uname -m)" in
    x86_64) zls_key="x86_64-linux" ;;
    aarch64|arm64) zls_key="aarch64-linux" ;;
    *)
      echo "[WARN] Unsupported architecture for zls release install: $(uname -m)"
      return 1
      ;;
  esac

  if [[ "$ZLS_VERSION" == "latest" ]]; then
    api_url="https://api.github.com/repos/zigtools/zls/releases/latest"
  else
    api_url="https://api.github.com/repos/zigtools/zls/releases/tags/${ZLS_VERSION}"
  fi

  echo "[INFO] Resolving zls release (${ZLS_VERSION}) for ${zls_key}"
  release_json="$(curl -fsSL "$api_url")"

  asset_url="$(printf '%s' "$release_json" | jq -r --arg key "$zls_key" '.assets[]? | select((.name | ascii_downcase | contains($key)) and ((.name | endswith(".tar.xz")) or (.name | endswith(".tar.gz")) or (.name | endswith(".zip")))) | .browser_download_url' | head -n 1)"

  if [[ -z "$asset_url" ]]; then
    echo "[WARN] Could not find a matching zls binary release asset for ${zls_key}"
    return 1
  fi

  asset_name="${asset_url##*/}"
  tmpdir="$(mktemp -d)"

  curl -fL --retry 4 --connect-timeout 20 --max-time 1200 "$asset_url" -o "$tmpdir/$asset_name"

  case "$asset_name" in
    *.tar.xz) tar -C "$tmpdir" -xJf "$tmpdir/$asset_name" ;;
    *.tar.gz) tar -C "$tmpdir" -xzf "$tmpdir/$asset_name" ;;
    *.zip) unzip -q "$tmpdir/$asset_name" -d "$tmpdir" ;;
    *)
      echo "[WARN] Unsupported zls release asset archive type: $asset_name"
      rm -rf "$tmpdir"
      return 1
      ;;
  esac

  extracted_bin="$(find "$tmpdir" -type f -name zls -perm -u+x | head -n 1)"
  if [[ -z "$extracted_bin" ]]; then
    echo "[WARN] zls binary not found in release archive"
    rm -rf "$tmpdir"
    return 1
  fi

  install -m 0755 -d "$HOME/.local/bin"
  install -m 0755 "$extracted_bin" "$HOME/.local/bin/zls"
  rm -rf "$tmpdir"
  echo "[INFO] Installed zls from release to $HOME/.local/bin/zls"
}

install_zls_from_source() {
  local tmpdir
  local bin_path

  echo "[INFO] Building zls from source with zig"
  tmpdir="$(mktemp -d)"

  git clone --depth 1 https://github.com/zigtools/zls.git "$tmpdir/zls-src"
  (
    cd "$tmpdir/zls-src"
    zig build -Doptimize=ReleaseSafe
  )

  bin_path="$tmpdir/zls-src/zig-out/bin/zls"
  if [[ ! -x "$bin_path" ]]; then
    echo "[WARN] zls binary not produced by source build"
    rm -rf "$tmpdir"
    return 1
  fi

  install -m 0755 -d "$HOME/.local/bin"
  install -m 0755 "$bin_path" "$HOME/.local/bin/zls"
  rm -rf "$tmpdir"
  echo "[INFO] Installed zls from source to $HOME/.local/bin/zls"
}

install_zls() {
  case "$ZLS_INSTALL_METHOD" in
    binary)
      install_zls_from_release
      ;;
    source)
      install_zls_from_source
      ;;
    auto)
      install_zls_from_release || install_zls_from_source
      ;;
    *)
      echo "[ERROR] Unsupported ZLS_INSTALL_METHOD: $ZLS_INSTALL_METHOD (use binary|source|auto)"
      return 1
      ;;
  esac
}

PROFILE_BASHRC="$HOME/.bashrc"
PROFILE_LOGIN="$HOME/.profile"
touch "$PROFILE_BASHRC" "$PROFILE_LOGIN"

if [[ ! -s "$HOME/.nvm/nvm.sh" ]]; then
  curl -fsSL "https://raw.githubusercontent.com/nvm-sh/nvm/${NVM_VERSION}/install.sh" | bash
fi

# shellcheck disable=SC1091
source "$HOME/.nvm/nvm.sh"

if [[ "$NODE_SPEC" == "--lts" ]]; then
  nvm install --lts
  nvm alias default 'lts/*'
else
  nvm install "$NODE_SPEC"
  nvm alias default "$NODE_SPEC"
fi
nvm use default >/dev/null

corepack enable
corepack prepare "$PNPM_SPEC" --activate
npm install -g typescript tsx

if [[ ! -x "$HOME/.bun/bin/bun" ]]; then
  curl -fsSL https://bun.sh/install | bash
fi

if [[ ! -x "$HOME/.cargo/bin/rustup" ]]; then
  curl -fsSL https://sh.rustup.rs | sh -s -- -y --profile default
fi
"$HOME/.cargo/bin/rustup" toolchain install "$RUST_TOOLCHAIN"
"$HOME/.cargo/bin/rustup" default "$RUST_TOOLCHAIN"

if command -v pipx >/dev/null 2>&1; then
  pipx ensurepath >/dev/null || true
  if ! command -v uv >/dev/null 2>&1; then
    pipx install uv >/dev/null 2>&1 || true
  fi
fi

export PATH="/usr/local/go/bin:$HOME/.cargo/bin:$HOME/.bun/bin:$PATH"

if command -v go >/dev/null 2>&1; then
  go install golang.org/x/tools/gopls@latest
  go install github.com/go-delve/delve/cmd/dlv@latest
  go install github.com/golangci/golangci-lint/cmd/golangci-lint@latest || true
fi

if [[ "$INSTALL_ZLS" == "true" ]]; then
  install_zls
else
  echo "[INFO] Skipping zls install (set INSTALL_ZLS=true to enable; method via ZLS_INSTALL_METHOD=binary|source|auto)."
fi

append_if_missing 'export NVM_DIR="$HOME/.nvm"' "$PROFILE_BASHRC"
append_if_missing '[ -s "$NVM_DIR/nvm.sh" ] && . "$NVM_DIR/nvm.sh"' "$PROFILE_BASHRC"
append_if_missing 'export PATH="$HOME/.local/bin:$HOME/.bun/bin:$HOME/.cargo/bin:/usr/local/go/bin:$PATH"' "$PROFILE_BASHRC"

append_if_missing 'export NVM_DIR="$HOME/.nvm"' "$PROFILE_LOGIN"
append_if_missing '[ -s "$NVM_DIR/nvm.sh" ] && . "$NVM_DIR/nvm.sh"' "$PROFILE_LOGIN"
append_if_missing 'export PATH="$HOME/.local/bin:$HOME/.bun/bin:$HOME/.cargo/bin:/usr/local/go/bin:$PATH"' "$PROFILE_LOGIN"

if command -v python3.14 >/dev/null 2>&1; then
  append_if_missing 'alias python=python3.14' "$PROFILE_BASHRC"
fi

echo "User-level language/runtime setup complete."
EOF

chmod +x /tmp/big-bus-user-bootstrap.sh
runuser -l "${DEV_USER}" -c "NVM_VERSION='${NVM_VERSION}' NODE_SPEC='${NODE_SPEC}' PNPM_SPEC='${PNPM_SPEC}' RUST_TOOLCHAIN='${RUST_TOOLCHAIN}' INSTALL_ZLS='${INSTALL_ZLS}' ZLS_INSTALL_METHOD='${ZLS_INSTALL_METHOD}' ZLS_VERSION='${ZLS_VERSION}' /tmp/big-bus-user-bootstrap.sh"

cat >/tmp/big-bus-user-verify.sh <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

export PATH="$HOME/.local/bin:$HOME/.bun/bin:$HOME/.cargo/bin:/usr/local/go/bin:$PATH"
export NVM_DIR="$HOME/.nvm"

if [[ -s "$NVM_DIR/nvm.sh" ]]; then
  # shellcheck disable=SC1091
  source "$NVM_DIR/nvm.sh"
  nvm use default >/dev/null
fi

required_user_tools=(bun node npm pnpm tsc rustc cargo)
for tool in "${required_user_tools[@]}"; do
  command -v "$tool" >/dev/null || { echo "[ERROR] User-level tool missing after bootstrap: $tool"; exit 1; }
done

if [[ ! -d /workspace || ! -w /workspace ]]; then
  echo "[ERROR] /workspace is missing or not writable by user."
  exit 1
fi

if [[ "${INSTALL_ZLS:-false}" == "true" ]]; then
  command -v zls >/dev/null || { echo "[ERROR] zls requested but not found after install"; exit 1; }
fi

command -v pnpm
EOF

chmod +x /tmp/big-bus-user-verify.sh
if ! pnpm_path="$(runuser -l "${DEV_USER}" -c "INSTALL_ZLS='${INSTALL_ZLS}' /tmp/big-bus-user-verify.sh")"; then
  echo "[ERROR] User-level tool verification failed."
  exit 1
fi

if [[ "$pnpm_path" == /mnt/c/* ]]; then
  echo "[ERROR] pnpm resolves to Windows PATH ($pnpm_path). Re-run after WSL restart so appendWindowsPath=false takes effect."
  exit 1
fi

rm -f /tmp/big-bus-user-bootstrap.sh
rm -f /tmp/big-bus-user-verify.sh

echo "== Big Bus bootstrap complete =="
echo "Run from Windows PowerShell: wsl --shutdown"
echo "Then reopen the distro and run the verification command from big-bus.md."
