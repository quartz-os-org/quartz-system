#!/usr/bin/env bash
set -euo pipefail

project=$(cd -- "$(dirname -- "$0")" && pwd)
images=$(realpath -- "${1:?Usage: bash build-iso.sh BUILDROOT_IMAGES OUTPUT_ISO}")
destination=$(realpath -m -- "${2:?Provide an output ISO path}")
test -s "$images/bzImage"
test -s "$images/rootfs.tar"

mkdir -p -- "$(dirname -- "$destination")"
scratch=$(mktemp -d -- "$(dirname -- "$destination")/.quartz-iso.XXXXXX")
trap 'rm -rf -- "$scratch"' EXIT
mkdir -p "$scratch/root" "$scratch/media/boot/grub"

# Preserve the archive modes and numeric owners without extracting as root.
fakeroot -- bash -euo pipefail -c '
    root=$1
    tar --numeric-owner --same-owner --same-permissions -xf "$2" -C "$root"
    install -m 0755 "$3" "$root/init"
    mkdir -p "$root/dev"
    if [[ ! -e "$root/dev/console" ]]; then
        mknod -m 0622 "$root/dev/console" c 5 1
    fi
    cd "$root"
    find . -print0 | LC_ALL=C sort -z |
        cpio --null --quiet --reproducible -o -H newc | gzip -n
' quartz-initramfs "$scratch/root" "$images/rootfs.tar" "$project/board/iso/init" \
    > "$scratch/media/boot/initramfs.gz"

install -m 0644 "$images/bzImage" "$scratch/media/boot/linux"
install -m 0644 "$project/board/iso/grub.cfg" "$scratch/media/boot/grub/grub.cfg"
grub-mkrescue -o "$scratch/quartz.iso" "$scratch/media"
mv -T -- "$scratch/quartz.iso" "$destination"
