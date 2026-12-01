#!/bin/sh
set -eu

if [ "$#" -ne 2 ]; then
    echo 'usage: sh smoke.sh CONSOLE.gem BASE_LIBQUARTZ_DIRECTORY' >&2
    exit 2
fi

bundle=$(realpath "$1")
base=$(realpath "$2")
staging=$(mktemp -d)
app=
cleanup() {
    if [ -n "$app" ]; then
        kill "$app" 2>/dev/null || :
        wait "$app" 2>/dev/null || :
    fi
    rm -rf -- "$staging"
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM
ulimit -c 0

unsquashfs -processors 1 -d "$staging/app" "$bundle" > /dev/null
payload="$staging/app"
private="$payload/usr/lib/console"
export LD_LIBRARY_PATH="$private:$base"
export GSETTINGS_SCHEMA_DIR="$payload/usr/share/glib-2.0/schemas"
export XDG_DATA_DIRS="$payload/usr/share"
export GSETTINGS_BACKEND=memory GTK_A11Y=none GSK_RENDERER=cairo GDK_BACKEND=wayland
test -f "$private/libvte-2.91-gtk4.so.0"
test -f "$private/libappstream.so.5"
test -f "$private/libgtk-4.so.1"
for name in libquartz.so.0 libc.so.6 ld-linux-x86-64.so.2 libsystemd.so.0 libudev.so.1; do
    test ! -e "$private/$name"
done
ldd "$payload/usr/bin/kgx" > "$staging/libraries"
awk -v private="$private/" -v quartz="$base/" '
    /not found/ || /libsystemd|libudev/ { exit 1 }
    $2 != "=>" { next }
    $1 == "libquartz.so.0" {
        if (index($3, quartz) != 1) exit 1
        found = 1
        next
    }
    $1 ~ /^(libc|libm|libdl|libpthread|librt|libresolv|libutil|libanl)\.so\./ { next }
    { if (index($3, private) != 1) exit 1 }
    END { if (!found) exit 1 }
' "$staging/libraries"
"$payload/usr/bin/kgx" --version

expected=$(getent passwd "$(id -u)" | cut -d: -f7)
test -n "$expected"
expected=$(realpath "$expected")
export SHELL=/quartz-smoke-invalid-shell WAYLAND_DEBUG=client
"$payload/usr/bin/kgx" > "$staging/wayland" 2>&1 &
app=$!
attempt=0
while [ "$attempt" -lt 60 ] && kill -0 "$app" 2>/dev/null; do
    if grep -q 'xdg_toplevel.*configure(' "$staging/wayland"; then
        for child in $(ps -o pid= --ppid "$app"); do
            if [ "$(readlink "/proc/$child/exe" 2>/dev/null || :)" = "$expected" ]; then
                printf 'Console opened on Wayland and started the configured shell (%s)\n' "$expected"
                exit 0
            fi
        done
    fi
    attempt=$((attempt + 1))
    sleep 0.15
done
tail -65 "$staging/wayland" >&2
exit 1
