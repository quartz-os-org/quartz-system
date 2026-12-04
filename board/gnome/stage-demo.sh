#!/usr/bin/env bash
set -euo pipefail

if [[ $# != 4 ]]; then
    echo "Usage: $0 GEM_CLI CORE_GEM_DIRECTORY VERIFIED_GCC_GEM STAGE" >&2
    exit 2
fi

board=$(cd -- "$(dirname -- "$0")" && pwd)
system=$(cd -- "$board/../.." && pwd)
gem=$(realpath -- "$1")
bundles=$(realpath -- "$2")
gcc=$(realpath -- "$3")
stage=$(realpath -m -- "$4")
mkdir -- "$stage"

pins="$stage/usr/share/quartz/preview-runner"
preloads="$stage/usr/share/quartz/preloaded"
icons="$stage/usr/share/quartz/gem-icons"
install -d "$pins" "$preloads" "$icons"
while read -r id desktop; do
    case "$id" in ''|\#*) continue ;; esac
    bundle="$bundles/$id.gem"
    test "$("$gem" inspect "$bundle" | sed -n 's/^id: //p')" = "$id"
    install -m0644 "$bundle" "$preloads/$id.gem"
    # Use the upstream app artwork from the same payload we preload.
    unsquashfs -cat "$bundle" "usr/share/icons/hicolor/scalable/apps/$desktop.svg" \
        > "$icons/$id.svg"
    test -s "$icons/$id.svg"
    sha256sum -- "$bundle" | cut -d ' ' -f 1 > "$pins/$id.sha256"
done < "$board/core-gems.tsv"

# Trust the signed vein release at launch without putting its binary on media.
test "$("$gem" inspect "$gcc" | sed -n 's/^id: //p')" = org.quartz.gcc
sha256sum -- "$gcc" | cut -d ' ' -f 1 > "$pins/org.quartz.gcc.sha256"
install -Dm0755 "$board/preview-gem-runner.sh" "$stage/usr/bin/quartz-gem-runner"
python3 "$system/patches/patchctl.py" stage-adapter gnome-gem "$stage"
install -Dm0755 "$system/../libquartz/build/libquartz.so.0" "$stage/usr/lib64/libquartz.so.0"
install -Dm0644 "$board/quartz-demo-mimeapps.list" "$stage/etc/xdg/mimeapps.list"
install -Dm0755 "$board/quartz-demo-shell" "$stage/usr/libexec/quartz-demo-shell"
install -Dm0644 "$board/quartz-demo-shell.desktop" \
    "$stage/usr/share/applications/quartz-demo-shell.desktop"
install -Dm0755 "$board/quartz-demo-gcc" "$stage/usr/bin/quartz-demo-gcc"
