#!/usr/bin/env bash
set -euo pipefail

DEV_USER="dev"
ENABLE_SYSTEMD="true"

while getopts ":u:s:" opt; do
  case "$opt" in
    u) DEV_USER="$OPTARG" ;;
    s) ENABLE_SYSTEMD="$OPTARG" ;;
    *) echo "Usage: $0 [-u dev_user] [-s true|false]"; exit 1 ;;
  esac
done

if [[ "$(id -u)" -ne 0 ]]; then
  echo "This script must run as root."
  exit 1
fi

export DEBIAN_FRONTEND=noninteractive

# Recover from any interrupted apt/dpkg processes
echo "Checking for interrupted dpkg processes..."
if command -v fuser >/dev/null 2>&1; then
  while fuser /var/lib/dpkg/lock* /var/lib/apt/lists/lock /var/cache/apt/archives/lock 2>/dev/null; do
    echo "Waiting for dpkg/apt lock to be released..."
    sleep 1
  done
else
  echo "fuser not found; skipping active lock wait and continuing with dpkg recovery."
fi

dpkg --configure -a 2>/dev/null || true

apt-get update
apt-get install -y --no-install-recommends \
  sudo \
  ca-certificates \
  curl \
  git \
  build-essential \
  unzip \
  zip \
  xz-utils \
  gnupg \
  jq

if ! id "$DEV_USER" >/dev/null 2>&1; then
  useradd -m -s /bin/bash "$DEV_USER"
fi

usermod -aG sudo "$DEV_USER"

# Allow sudo with password for explicit elevation behavior.
echo "%sudo ALL=(ALL:ALL) ALL" >/etc/sudoers.d/90-lab-sudo
chmod 440 /etc/sudoers.d/90-lab-sudo

if ! grep -q "^\[user\]" /etc/wsl.conf 2>/dev/null; then
  cat >>/etc/wsl.conf <<EOF
[user]
default=$DEV_USER
EOF
else
  if grep -q "^default=" /etc/wsl.conf; then
    sed -i "s/^default=.*/default=$DEV_USER/" /etc/wsl.conf
  else
    awk -v user="$DEV_USER" '
      BEGIN { inserted=0 }
      /^\[user\]/ {
        print
        print "default=" user
        inserted=1
        next
      }
      { print }
      END {
        if (!inserted) {
          print "[user]"
          print "default=" user
        }
      }
    ' /etc/wsl.conf >/tmp/wsl.conf && mv /tmp/wsl.conf /etc/wsl.conf
  fi
fi

if [[ "$ENABLE_SYSTEMD" == "true" ]]; then
  if ! grep -q "^\[boot\]" /etc/wsl.conf; then
    cat >>/etc/wsl.conf <<EOF

[boot]
systemd=true
EOF
  else
    if grep -q "^systemd=" /etc/wsl.conf; then
      sed -i 's/^systemd=.*/systemd=true/' /etc/wsl.conf
    else
      awk '
        BEGIN { inserted=0 }
        /^\[boot\]/ {
          print
          print "systemd=true"
          inserted=1
          next
        }
        { print }
        END {
          if (!inserted) {
            print "[boot]"
            print "systemd=true"
          }
        }
      ' /etc/wsl.conf >/tmp/wsl.conf && mv /tmp/wsl.conf /etc/wsl.conf
    fi
  fi
fi

echo "Root bootstrap complete for user: $DEV_USER"
echo "Run from Windows PowerShell: wsl --shutdown"
echo "Then re-open distro so default user and systemd changes apply."
