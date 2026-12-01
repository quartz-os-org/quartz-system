#!/bin/sh
# Stage one application from its trusted patched SDK build.
set -eu

: "${DESTDIR:?run this script through gem build}"
build=$1
source=$2
program=$3
shift 3
meson install --no-rebuild -C "$build"

# Omit individual optional helpers named by the application recipe.
for path do
    [ ! -e "$DESTDIR/$path" ] || unlink "$DESTDIR/$path"
done

binary="$DESTDIR/usr/bin/$program"
private="$DESTDIR/usr/lib/quartz-app"
mkdir -p "$private"
export LD_LIBRARY_PATH="$DESTDIR/usr/lib64:$DESTDIR/usr/lib/x86_64-linux-gnu:$DESTDIR/usr/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
copy_dependencies()
{
    object=$1
    dependencies=$(ldd "$object")
    if printf '%s\n' "$dependencies" | grep -E 'not found|lib(systemd[^ ]*|udev)\.so'; then
        printf '%s\n' "${object##*/}: resolve these dependencies in the app patch stack before packaging" >&2
        exit 1
    fi
    printf '%s\n' "$dependencies" | while read -r name arrow path _; do
        case "$name" in
            libquartz.so.*|libc.so.*|libm.so.*|libdl.so.*|libpthread.so.*|librt.so.*|\
            libresolv.so.*|libutil.so.*|libanl.so.*|ld-linux*.so.*|*/ld-linux*.so.*|linux-vdso.so.*)
                continue ;;
        esac
        if [ "$arrow" != '=>' ] || [ ! -f "$path" ]; then
            printf '%s\n' "${object##*/}: unrecognized ELF dependency $name" >&2
            exit 1
        fi
        install -m0644 "$path" "$private/$name"
    done
}

# Inspect loadable extensions and bundled helper binaries as well as the entry.
find "$DESTDIR/usr" -path "$private" -prune -o -type f \( \
    -path "$DESTDIR/usr/bin/*" -o -path "$DESTDIR/usr/libexec/*" \
    -o -name '*.so' -o -name '*.so.*' \) -print |
while IFS= read -r object; do
    if readelf -d "$object" 2>/dev/null | grep -q '(NEEDED)'; then
        copy_dependencies "$object"
    fi
done

# System policy and service installation belongs to the base deployment.
for directory in etc usr/lib/systemd usr/share/dbus-1/system-services usr/share/polkit-1/actions; do
    if [ -d "$DESTDIR/$directory" ]; then
        rm -rf -- "$DESTDIR/$directory"
    fi
done

schemas="$DESTDIR/usr/share/glib-2.0/schemas"
if [ -d "$schemas" ]; then
    glib-compile-schemas "$schemas"
fi
if [ -f "$source/COPYING" ]; then
    install -Dm0644 "$source/COPYING" "$DESTDIR/usr/share/doc/$program/COPYING"
fi

mv "$binary" "$DESTDIR/usr/bin/.$program"
cat > "$binary" <<EOF
#!/bin/sh
set -eu
root=\$(CDPATH= cd -- "\$(dirname -- "\$0")/.." && pwd)
export LD_LIBRARY_PATH="\$root/lib/quartz-app\${LD_LIBRARY_PATH:+:\$LD_LIBRARY_PATH}"
export XDG_DATA_DIRS="\$root/share:\${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
if [ -d "\$root/share/glib-2.0/schemas" ]; then
    export GSETTINGS_SCHEMA_DIR="\$root/share/glib-2.0/schemas"
fi
exec "\$root/bin/.$program" "\$@"
EOF
chmod 0755 "$binary"
