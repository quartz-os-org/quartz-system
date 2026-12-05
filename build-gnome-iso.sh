#!/usr/bin/env bash
set -euo pipefail

profile=preview
if [[ ${1:-} == --garnet ]]; then
    profile=garnet
    shift
fi

if [[ $# != 5 ]]; then
    echo "Usage: $0 [--garnet] GNOME_RELEASE STATIC_BUSYBOX DEMO_STAGE GEM_CLI OUTPUT_ISO" >&2
    exit 2
fi
if [[ $EUID != 0 ]]; then
    echo 'Run the GNOME ISO build as root to preserve and read the guest file permissions.' >&2
    exit 2
fi

board=$(cd -- "$(dirname -- "$0")/board/gnome" && pwd)
release=$(realpath -- "$1")
busybox=$(realpath -- "$2")
stage=$(realpath -- "$3")
gem=$(realpath -- "$4")
destination=$(realpath -m -- "$5")
preloads=usr/share/quartz/preloaded
for bundle in "$stage/$preloads/"*.gem; do
    id=$("$gem" inspect "$bundle" | sed -n 's/^id: //p')
    if [[ ${bundle##*/} != "$id.gem" ]] || ! awk -v id="$id" \
        '$1 == id { found = 1 } END { exit !found }' "$board/core-gems.tsv"; then
        echo "Unexpected preload: $bundle" >&2
        exit 2
    fi
done
while read -r id desktop; do
    case "$id" in ''|\#*) continue ;; esac
    test -s "$stage/$preloads/$id.gem"
done < "$board/core-gems.tsv"
if ! file -b -- "$busybox" | grep -Eq 'x86-64.*(statically linked|static-pie linked)'; then
    echo 'The live initramfs requires an x86-64 static BusyBox.' >&2
    exit 2
fi
(
    cd "$release"
    sha256sum -c SHA256SUMS
)

mkdir -p -- "$(dirname -- "$destination")"
scratch=$(mktemp -d -- "$(dirname -- "$destination")/.quartz-gnome-iso.XXXXXX")
trap 'rm -rf -- "$scratch"' EXIT
mkdir -p "$scratch/root" "$scratch/media/boot/grub" "$scratch/initramfs"

# Read and preserve the guest numeric IDs and modes, including shadow files.
bash -euo pipefail -c '
    root=$1
    tar --numeric-owner --same-owner --same-permissions -xf "$2" -C "$root"
    test -x "$root/usr/bin/quartz"
    test -x "$root/usr/bin/gem"
    test -x "$root/usr/bin/gem-remote"
    test -s "$root/etc/quartz/vein-public.pem"
    test ! -e "$root/etc/xdg/autostart/quartz-slate-live.desktop"
    rm -rf -- "$root/usr/share/quartz/preloaded"
    tar -C "$4" --owner=0 --group=0 -cf - . |
        tar --numeric-owner --same-owner --no-overwrite-dir -xf - -C "$root"
    install -Dm0644 "$5" "$root/usr/share/quartz/core-gems.tsv"
    install -Dm0755 "$8/seed-gems.sh" "$root/usr/libexec/quartz-seed-gems"
    update-mime-database -n "$root/usr/share/mime"
    # Keep the native integration files needed by the preview desktop while
    # showing the registered gems in the app grid.
    while read -r id desktop; do
        case "$id" in ""|\#*) continue ;; esac
        entry="$root/usr/share/applications/$desktop.desktop"
        if [ -f "$entry" ]; then
            sed -i "/^NoDisplay=/d; /^\[Desktop Entry\]/a NoDisplay=true" "$entry"
        fi
    done < "$5"
    if [[ $6 == preview ]]; then
        sed -i "/^\[daemon\]/a AutomaticLoginEnable=True\nAutomaticLogin=quartz" "$root/etc/gdm/custom.conf"
    else
        test -x "$root/usr/sbin/garnet"
        test -x "$root/usr/libexec/quartz-core"
        test -s "$root/etc/quartz/services.tsv"
        install -Dm0755 "$7/session-env" "$root/usr/libexec/quartz/session-env"
        install -Dm0755 "$7/desktop-session" "$root/usr/libexec/quartz/desktop-session"
        python3 "$7/audit-garnet-root.py" "$root"
    fi
    # The temporary root overlay already makes /var and /home writable.
    : > "$root/etc/fstab"
    sed -i "s/^PRETTY_NAME=.*/PRETTY_NAME=\"quartz GNOME live demo\"/" "$root/etc/os-release"
    sed -i -E "/^wheel:/s/([:,])quartz(,|$)/\1/; /^wheel:/s/,$//" \
        "$root/etc/group" "$root/etc/gshadow"
    mksquashfs "$root" "$3" -comp zstd -Xcompression-level 5 \
        -noappend -processors 4 -no-progress -quiet
' quartz-live "$scratch/root" "$release/rootfs.tar" "$scratch/media/boot/quartz-root.squashfs" \
    "$stage" "$board/core-gems.tsv" "$profile" "$board/../garnet" "$board"

install -Dm0755 "$busybox" "$scratch/initramfs/bin/busybox"
install -m0755 "$board/live-init" "$scratch/initramfs/init"
mkdir "$scratch/initramfs/"{dev,proc,sys,run,newroot}
if [[ $profile == garnet ]]; then
    mkdir "$scratch/initramfs/etc"
    touch "$scratch/initramfs/etc/quartz-garnet-live"
fi
(
    cd "$scratch/initramfs"
    mknod -m 0622 dev/console c 5 1
    find . -print0 | LC_ALL=C sort -z |
        cpio --null --quiet --reproducible -o -H newc | gzip -n
) > "$scratch/media/boot/initramfs.gz"

install -m0644 "$release/kernel" "$scratch/media/boot/linux"
install -m0644 "$board/live-grub.cfg" "$scratch/media/boot/grub/grub.cfg"
grub-mkrescue -o "$scratch/quartz.iso" "$scratch/media"
mv -T -- "$scratch/quartz.iso" "$destination"
