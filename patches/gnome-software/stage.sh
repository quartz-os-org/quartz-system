#!/bin/sh
set -eu

: "${DESTDIR:?run this recipe through gem build}"
build=$1
source=$2
meson install --no-rebuild -C "$build"

root="$DESTDIR/usr"
private="$root/lib/quartz-app"
mkdir -p "$private"
export LD_LIBRARY_PATH="$root/lib64/gnome-software:$root/lib/gnome-software:$root/lib/x86_64-linux-gnu/gnome-software${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"

# Keep the software loader and app-private libraries with the store.
# The reference demo supplies its libc and system-service client libraries.
find "$root" -type f ! -path "$private/*" \
    \( -path "$root/bin/gnome-software" -o -name '*.so' -o -name '*.so.*' \) -print |
while IFS= read -r object; do
    dependencies=$(ldd "$object")
    printf '%s\n' "$dependencies" | while read -r name arrow path rest; do
        case "$name" in
            linux-vdso.so.*|*/ld-linux*.so.*|libquartz.so.*|libc.so.*|libm.so.*|libdl.so.*|\
            libpthread.so.*|librt.so.*|libresolv.so.*|libutil.so.*|libanl.so.*|\
            libsystemd.so.*|libudev.so.*|libmount.so.*|libblkid.so.*|libselinux.so.*) continue ;;
        esac
        if [ "$arrow" != '=>' ] || [ ! -f "$path" ]; then
            echo "Unresolved Software dependency: $name $arrow $path $rest" >&2
            exit 1
        fi
        install -m0644 "$path" "$private/$name"
    done
done

glib-compile-schemas --strict "$root/share/glib-2.0/schemas"
install -Dm0644 "$source/COPYING" "$root/share/doc/gnome-software/COPYING"
mv "$root/bin/gnome-software" "$root/bin/.gnome-software"
cat > "$root/bin/gnome-software" <<'WRAPPER'
#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
for plugins in "$root"/lib*/gnome-software/plugins-* "$root"/lib/*/gnome-software/plugins-*; do
    if [ -f "$plugins/libgs_plugin_quartz.so" ]; then
        export QUARTZ_SOFTWARE_PLUGIN_DIR="$plugins"
        break
    fi
done
: "${QUARTZ_SOFTWARE_PLUGIN_DIR:?missing quartz store plugin}"
export LD_LIBRARY_PATH="$root/lib/quartz-app"
export GSETTINGS_SCHEMA_DIR="$root/share/glib-2.0/schemas"
export XDG_DATA_DIRS="$root/share:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
exec "$root/bin/.gnome-software" "$@"
WRAPPER
chmod 0755 "$root/bin/gnome-software"
