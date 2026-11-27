#!/usr/bin/env bash
set -euo pipefail

cd -- "$(dirname -- "${BASH_SOURCE[0]}")"
if [[ $(uname -m) != x86_64 || $(uname -s) != Linux ]]; then
    echo 'Build on x86_64 Linux or x86_64 WSL2.' >&2
    exit 1
fi
if (( EUID != 0 )); then
    exec unshare --map-root-user -- bash "$PWD/build.sh"
fi

alpine_version=3.23.8
alpine_sha256=56e2810205c17a5dff78cdd7b2c2af4ccdef16f18d765d5bb0f527438b136676
codex_version=0.172.0
codex_sha256=63e3b00065ed7f62166d0522e17f663cb866a31d80d03e63365482ed34a1d991
alpine_archive=".work/downloads/alpine-minirootfs-${alpine_version}-x86_64.tar.gz"
codex_archive=".work/downloads/codex-package-${codex_version}-x86_64-unknown-linux-musl.tar.gz"

mkdir -p .work/downloads
if [[ -e dist || -L dist ]]; then
    echo 'Move the existing dist directory aside before rebuilding. It contains the VM disk.' >&2
    exit 1
fi
scratch=$(mktemp -d .work/build.XXXXXXXX)
trap 'rm -rf -- "$scratch"' EXIT
root="$scratch/root"
images="$scratch/images"
mkdir -p "$root" "$images"

fetch() {
    local url=$1 archive=$2 digest=$3
    if printf '%s  %s\n' "$digest" "$archive" | sha256sum --check --status; then
        return
    fi
    curl --fail --silent --show-error --location --retry 3 --max-time 300 \
        -o "$scratch/download" "$url"
    printf '%s  %s\n' "$digest" "$scratch/download" | sha256sum --check
    mv -- "$scratch/download" "$archive"
}

fetch "https://dl-cdn.alpinelinux.org/alpine/v${alpine_version%.*}/releases/x86_64/${alpine_archive##*/}" \
    "$alpine_archive" "$alpine_sha256"
fetch "https://github.com/openai/codex/releases/download/rust-v${codex_version}/codex-package-x86_64-unknown-linux-musl.tar.gz" \
    "$codex_archive" "$codex_sha256"

tar --no-same-owner -xzf "$alpine_archive" -C "$root"
# Use the host's resolver and CA bundle only while fetching signed Alpine packages.
cp -L /etc/resolv.conf "$root/etc/resolv.conf"
cp -L /etc/ssl/certs/ca-certificates.crt "$root/tmp/build-ca.pem"
SSL_CERT_FILE=/tmp/build-ca.pem chroot "$root" apk add --no-cache --no-scripts \
    bash bubblewrap ca-certificates-bundle git kmod linux-virt mkinitfs
rm -- "$root/tmp/build-ca.pem"
: > "$root/etc/resolv.conf"

modules=("$root"/lib/modules/*-virt)
kernel_version=${modules[0]##*/}
chroot "$root" depmod "$kernel_version"
chroot "$root" mkinitfs -F 'base ext4 virtio' -o /boot/initramfs-virt "$kernel_version"
mv -- "$root/boot/vmlinuz-virt" "$images/vmlinuz"
mv -- "$root/boot/initramfs-virt" "$images/initramfs"

mkdir -p "$root/opt/codex"
tar --no-same-owner --exclude='codex-resources/voice' \
    -xzf "$codex_archive" -C "$root/opt/codex"
ln -s /opt/codex/bin/codex "$root/usr/local/bin/codex"
ln -s /opt/codex/codex-path/rg "$root/usr/local/bin/rg"
chroot "$root" addgroup -g 1000 codex
chroot "$root" adduser -D -H -u 1000 -G codex -s /bin/bash codex

install -Dm755 guest/agentos "$root/etc/agentos"
cat > "$root/etc/inittab" <<'INITTAB'
::sysinit:/etc/agentos boot
ttyS0::once:/etc/agentos session
::shutdown:/etc/agentos shutdown
INITTAB

chmod 0644 "$images/vmlinuz" "$images/initramfs"
truncate -s 6G "$images/disk.img"
chmod 0600 "$images/disk.img"
mkfs.ext4 -q -F -m 0 -d "$root" "$images/disk.img"
mv -T --no-clobber -- "$images" dist
if [[ -d $images ]]; then
    echo 'Another build created dist. Its files were preserved.' >&2
    exit 1
fi
printf 'Built AgentOS-nano with Codex %s in dist/.\n' "$codex_version"
