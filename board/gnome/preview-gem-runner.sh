#!/bin/sh
# Run verified GNOME preview bundles without a privileged launcher.
set -eu

bundle=$1
app=$2
entry=$3
case "$app:$entry" in
    org.gnome.console:usr/bin/kgx|org.gnome.nautilus:usr/bin/nautilus|\
    org.gnome.calculator:usr/bin/gnome-calculator|org.gnome.diskutility:usr/bin/gnome-disks|\
    org.gnome.settings:usr/bin/gnome-control-center|\
    org.freedesktop.malcontentcontrol:usr/bin/malcontent-control|\
    org.gnome.systemmonitor:usr/bin/gnome-system-monitor|org.gnome.texteditor:usr/bin/gnome-text-editor|\
    org.gnome.logs:usr/bin/gnome-logs|org.gnome.baobab:usr/bin/baobab|org.gnome.clocks:usr/bin/gnome-clocks|\
    org.gnome.software:usr/bin/gnome-software|\
    org.quartz.gcc:bin/gcc|org.quartz.slate:usr/bin/slate) ;;
    *) echo 'This app is unavailable in the preview runner.' >&2; exit 1 ;;
esac
base=${XDG_DATA_HOME:-"$HOME/.local/share"}/quartz/preview-runner
if [ -f "/usr/share/quartz/preview-runner/$app.sha256" ]; then
    base=/usr/share/quartz/preview-runner
fi
expected=$(cat "$base/$app.sha256")
scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT
cp -- "$bundle" "$scratch/app.gem"
printf '%s  %s\n' "$expected" "$scratch/app.gem" | sha256sum -c --status
unsquashfs -quiet -no-progress -processors 1 -d "$scratch/app" "$scratch/app.gem"
root="$scratch/app/usr"

if [ "$app" = org.gnome.console ]; then
    export LD_LIBRARY_PATH="$root/lib/console:$base"
    export GSETTINGS_SCHEMA_DIR="$root/share/glib-2.0/schemas"
    export XDG_DATA_DIRS="$root/share:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
fi
shift 3
"$scratch/app/$entry" "$@"
