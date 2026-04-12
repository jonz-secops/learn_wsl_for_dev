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

echo "%sudo ALL=(ALL:ALL) ALL" >/etc/sudoers.d/90-big-bus-sudo
chmod 440 /etc/sudoers.d/90-big-bus-sudo

cat >/etc/wsl.conf <<EOF
[boot]
systemd=true

[user]
default=${DEV_USER}
EOF

install_go() {
  local go_arch
  local go_tarball

  case "$(dpkg --print-architecture)" in
    amd64) go_arch="amd64" ;;
    arm64) go_arch="arm64" ;;
    *)
      echo "Unsupported architecture for Go install."
      return 1
      ;;
  esac

  go_tarball="go${GO_VERSION}.linux-${go_arch}.tar.gz"
  curl -fsSL "https://go.dev/dl/${go_tarball}" -o "/tmp/${go_tarball}"

  rm -rf /usr/local/go
  tar -C /usr/local -xzf "/tmp/${go_tarball}"

  ln -sfn /usr/local/go/bin/go /usr/local/bin/go
  ln -sfn /usr/local/go/bin/gofmt /usr/local/bin/gofmt
}

install_zig() {
  local zig_arch
  local zig_tarball

  case "$(dpkg --print-architecture)" in
    amd64) zig_arch="x86_64" ;;
    arm64) zig_arch="aarch64" ;;
    *)
      echo "Unsupported architecture for Zig install."
      return 1
      ;;
  esac

  zig_tarball="zig-linux-${zig_arch}-${ZIG_VERSION}.tar.xz"
  curl -fsSL "https://ziglang.org/download/${ZIG_VERSION}/${zig_tarball}" -o "/tmp/${zig_tarball}"

  rm -rf "/opt/zig-linux-${zig_arch}-${ZIG_VERSION}"
  tar -C /opt -xJf "/tmp/${zig_tarball}"

  ln -sfn "/opt/zig-linux-${zig_arch}-${ZIG_VERSION}/zig" /usr/local/bin/zig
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

append_if_missing() {
  local line="$1"
  local file="$2"
  grep -qxF "$line" "$file" 2>/dev/null || echo "$line" >>"$file"
}

PROFILE="$HOME/.bashrc"
touch "$PROFILE"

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

if command -v cargo >/dev/null 2>&1; then
  cargo install zls --locked || true
fi

append_if_missing 'export NVM_DIR="$HOME/.nvm"' "$PROFILE"
append_if_missing '[ -s "$NVM_DIR/nvm.sh" ] && . "$NVM_DIR/nvm.sh"' "$PROFILE"
append_if_missing 'export PATH="$HOME/.bun/bin:$HOME/.cargo/bin:/usr/local/go/bin:$PATH"' "$PROFILE"
if command -v python3.14 >/dev/null 2>&1; then
  append_if_missing 'alias python=python3.14' "$PROFILE"
fi

echo "User-level language/runtime setup complete."
EOF

chmod +x /tmp/big-bus-user-bootstrap.sh
runuser -l "${DEV_USER}" -c "NVM_VERSION='${NVM_VERSION}' NODE_SPEC='${NODE_SPEC}' PNPM_SPEC='${PNPM_SPEC}' RUST_TOOLCHAIN='${RUST_TOOLCHAIN}' /tmp/big-bus-user-bootstrap.sh"
rm -f /tmp/big-bus-user-bootstrap.sh

echo "== Big Bus bootstrap complete =="
echo "Run from Windows PowerShell: wsl --shutdown"
echo "Then reopen the distro and run the verification command from big-bus.md."
