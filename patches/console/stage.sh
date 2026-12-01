#!/bin/sh
set -eu

if [ "$#" -ne 2 ]; then
    echo 'usage: sh stage.sh MESON_BUILD_DIR CONSOLE_SOURCE_DIR' >&2
    exit 2
fi
: "${DESTDIR:?run this recipe through gem build}"

meson install --no-rebuild -C "$1"
glib-compile-schemas "$DESTDIR/usr/share/glib-2.0/schemas"
install -Dm0644 "$2/COPYING" "$DESTDIR/usr/share/doc/console/COPYING"

library_dir="$DESTDIR/usr/lib/console"
mkdir -p "$library_dir"

# Resolve the trusted build's ELF dependencies in the selected SDK. Keep the
# libc family and libquartz in the base even if they are present in that SDK.
dependencies=$(ldd "$DESTDIR/usr/bin/kgx")
if printf '%s\n' "$dependencies" | grep -q 'not found'; then
    printf '%s\n' "$dependencies" >&2
    exit 1
fi
printf '%s\n' "$dependencies" | while read -r name arrow path _; do
    case "$name" in
        libsystemd*.so.*|libudev.so.*)
            printf 'console: %s requires an application compatibility decision\n' "$name" >&2
            exit 1 ;;
        libquartz.so.*|libc.so.*|libm.so.*|libdl.so.*|libpthread.so.*|librt.so.*|\
        libresolv.so.*|libutil.so.*|libanl.so.*|ld-linux*.so.*|*/ld-linux*.so.*|linux-vdso.so.*)
            continue ;;
    esac
    if [ "$arrow" != '=>' ] || [ ! -f "$path" ]; then
        printf 'console: unrecognized library dependency %s\n' "$name" >&2
        exit 1
    fi
    install -m0644 "$path" "$library_dir/$name"
done
