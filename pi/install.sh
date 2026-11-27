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

version=0.172.0
digest=faf17b8071927f33346a805dc8cb45de4e08c0d75cf0e5e68cecddca28b8861e
archive=codex-package-aarch64-unknown-linux-musl.tar.gz
prefix=/opt/agentos-nano
release="$prefix/$version"
link=/usr/local/bin/codex
target="$prefix/current/bin/codex"

mkdir -p "$prefix" /usr/local/bin
exec 9>"$prefix/.install.lock"
flock 9
if [[ -e $link || -L $link ]] && [[ $(readlink -- "$link") != "$target" ]]; then
    printf 'Existing Codex installation at %s was left in place.\n' "$link" >&2
    exit 1
fi

apt-get update
DEBIAN_FRONTEND=noninteractive apt-get install --no-install-recommends -y \
    bash bubblewrap ca-certificates curl git rpi-swap

stage=$(mktemp -d "$prefix/.install.XXXXXXXX")
trap 'rm -rf -- "$stage"' EXIT
if [[ ! -e $release ]]; then
    curl --fail --silent --show-error --location --retry 3 --max-time 300 \
        -o "$stage/$archive" "https://github.com/openai/codex/releases/download/rust-v$version/$archive"
    printf '%s  %s\n' "$digest" "$stage/$archive" | sha256sum --check
    mkdir -m 0755 "$stage/package"
    tar --no-same-owner --exclude='codex-resources/voice' \
        -xzf "$stage/$archive" -C "$stage/package"
    test "$("$stage/package/bin/codex" --version)" = "codex-cli $version"
    "$stage/package/codex-path/rg" --version >/dev/null
    mv -T -- "$stage/package" "$release"
fi

test "$("$release/bin/codex" --version)" = "codex-cli $version"
ln -s -- "$version" "$stage/current"
mv -Tf -- "$stage/current" "$prefix/current"
if [[ ! -L $link ]]; then
    ln -s -- "$target" "$link"
fi
printf 'Installed Codex %s. Run it as a normal user. Reboot if swap is not active yet.\n' "$version"
