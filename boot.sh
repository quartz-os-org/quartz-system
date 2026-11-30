#!/bin/sh
set -eu

project=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
images="${1:-$project/out}/images"

# Expose graphics in a window and keep the guest's serial console in this terminal.
# The disk is read-only at the virtual device as well as at the root mount.
exec qemu-system-x86_64 -name Quartz -M pc -m 512 \
    -serial stdio -vga none -device virtio-vga -device virtio-tablet-pci \
    -kernel "$images/bzImage" \
    -drive "file=$images/rootfs.ext2,if=virtio,format=raw,readonly=on" \
    -append "rootwait root=/dev/vda ro console=ttyS0" \
    -nic user,model=virtio-net-pci
