#!/bin/sh
# Run in the Fedora GNOME demo SDK with the pinned app RPM installed.
set -eu

package=$1
root=$2
patched_binary=${3:-}
case "$package" in
    gnome-calculator) id=org.gnome.calculator; name=Calculator; program=gnome-calculator ;;
    gnome-disk-utility) id=org.gnome.diskutility; name=Disks; program=gnome-disks ;;
    gnome-control-center) id=org.gnome.settings; name=Settings; program=gnome-control-center ;;
    malcontent-control) id=org.freedesktop.malcontentcontrol; name='Parental Controls'; program=malcontent-control ;;
    gnome-system-monitor) id=org.gnome.systemmonitor; name='System Monitor'; program=gnome-system-monitor ;;
    gnome-text-editor) id=org.gnome.texteditor; name='Text Editor'; program=gnome-text-editor ;;
    gnome-logs) id=org.gnome.logs; name=Logs; program=gnome-logs ;;
    baobab) id=org.gnome.baobab; name='Disk Usage Analyzer'; program=baobab ;;
    gnome-clocks) id=org.gnome.clocks; name=Clocks; program=gnome-clocks ;;
    *) echo "Unsupported preview app: $package" >&2; exit 2 ;;
esac
version=$(rpm -q --qf '%{VERSION}' "$package")
mkdir -p "$root/usr/bin" "$root/usr/lib/quartz-app"

rpm -ql "$package" | while IFS= read -r path; do
    case "$path" in
        "/usr/bin/$program"|/usr/share/*)
            [ ! -f "$path" ] || cp --parents "$path" "$root"
            ;;
    esac
done
binary=/usr/bin/$program
if [ -n "$patched_binary" ]; then
    test -x "$patched_binary"
    install -m0755 "$patched_binary" "$root/usr/bin/$program"
    binary=$patched_binary
fi
test -x "$root/usr/bin/$program"

# These libraries belong to the current Fedora preview base. Production
# recipes must replace service dependencies with quartz API integrations.
ldd "$binary" > "$root/dependencies.txt"
while read -r soname arrow path rest; do
    case "$soname" in
        linux-vdso.so.*|*/ld-linux*.so.*|libc.so.*|libm.so.*|libdl.so.*|libpthread.so.*|\
        librt.so.*|libresolv.so.*|libutil.so.*|libanl.so.*|libsystemd.so.*|libudev.so.*|\
        libmount.so.*|libblkid.so.*|libselinux.so.*|libquartz.so.*) continue ;;
    esac
    if [ "$arrow" != '=>' ] || [ ! -f "$path" ]; then
        echo "Unresolved preview application library: $soname $arrow $path $rest" >&2
        exit 1
    fi
    install -m0644 "$path" "$root/usr/lib/quartz-app/$soname"
done < "$root/dependencies.txt"
rm "$root/dependencies.txt"

schemas="$root/usr/share/glib-2.0/schemas"
if [ -d "$schemas" ]; then
    glib-compile-schemas --strict "$schemas"
fi
mv "$root/usr/bin/$program" "$root/usr/bin/.$program"
cat > "$root/usr/bin/$program" <<EOF
#!/bin/sh
set -eu
root=\$(CDPATH= cd -- "\$(dirname -- "\$0")/.." && pwd)
export LD_LIBRARY_PATH="\$root/lib/quartz-app"
export XDG_DATA_DIRS="\$root/share:\${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
export GSETTINGS_SCHEMA_DIR="\$root/share/glib-2.0/schemas"
exec "\$root/bin/.$program" "\$@"
EOF
chmod 0755 "$root/usr/bin/$program"
cat > "$root/gem.scm" <<EOF
(gem
  (format 1)
  (id "$id")
  (version "$version")
  (name "$name")
  (entry "main" "usr/bin/$program"))
EOF
