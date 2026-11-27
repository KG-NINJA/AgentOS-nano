#!/usr/bin/env bash
set -euo pipefail

cd -- "$(dirname -- "${BASH_SOURCE[0]}")"
for image in vmlinuz initramfs disk.img; do
    if [[ ! -r dist/$image ]]; then
        echo 'Missing VM files. Run bash build.sh first.' >&2
        exit 1
    fi
done

exec qemu-system-x86_64 -machine q35 -accel tcg -cpu max -m 768 -smp 2 \
    -kernel dist/vmlinuz -initrd dist/initramfs \
    -append 'console=ttyS0 root=/dev/vda rootfstype=ext4 rw quiet' \
    -drive file=dist/disk.img,format=raw,if=virtio \
    -nic user,model=virtio-net-pci -display none -monitor none -no-reboot \
    -chardev stdio,id=console,signal=off -serial chardev:console
