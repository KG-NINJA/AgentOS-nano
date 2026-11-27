#!/usr/bin/env bash
set -euo pipefail

if [[ $(uname -s) != Linux || $(uname -m) != aarch64 || $(getconf LONG_BIT) != 64 ]]; then
    echo 'This profile requires 64-bit Raspberry Pi OS Lite on a Pi Zero 2 W or newer Arm64 board.' >&2
    exit 1
fi
if (( EUID != 0 )); then
    echo 'Install system packages with sudo bash pi/install.sh.' >&2
    exit 1
fi

cd -- "$(dirname -- "${BASH_SOURCE[0]}")"
mapfile -t packages < packages
apt-get update
DEBIAN_FRONTEND=noninteractive apt-get install --no-install-recommends -y "${packages[@]}"

echo 'Installed system dependencies. Reboot if swap is not active yet.'
