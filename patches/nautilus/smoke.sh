#!/bin/sh
# Run inside a compatible preview userspace.
set -eu

bundle=${1:?usage: sh smoke.sh FILES.gem}
scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT
unsquashfs -quiet -no-progress -processors 1 -d "$scratch/app" "$bundle"
root="$scratch/app/usr"

# Resolve exactly the libraries the packaged entry will use.
deps=$(LD_LIBRARY_PATH="$root/lib/quartz-app" ldd "$root/bin/.nautilus")
if printf '%s\n' "$deps" | grep -E 'not found|lib(systemd[^ ]*|udev|mount|colord)\.so'; then
    echo 'Files has an unexpected dynamic dependency' >&2
    exit 1
fi
printf '%s\n' "$deps" | while read -r name arrow path _; do
    case "$name" in
        libc.so.*|libm.so.*|libdl.so.*|libpthread.so.*|librt.so.*|\
        libresolv.so.*|libutil.so.*|libanl.so.*|ld-linux*.so.*|*/ld-linux*.so.*|linux-vdso.so.*)
            continue ;;
    esac
    case "$path" in
        "$root/lib/quartz-app/"*) ;;
        *) printf '%s\n' "Unbundled dependency: $name" >&2; exit 1 ;;
    esac
done
test -x "$root/bin/nautilus"
echo 'Files dependency closure verified'
