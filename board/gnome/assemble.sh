#!/bin/sh
set -eu

if [ "$#" -lt 5 ]; then
    echo "Usage: $0 FEDORA_IMAGE KERNEL OUTPUT RELEASE PASSWORD_FILE [GEM_CLI FILE.gem ...]" >&2
    exit 2
fi

board=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
base_image=$1
kernel=$(realpath "$2")
mkdir -p "$3"
output=$(realpath "$3")
release=$4
password_file=$(realpath "$5")
shift 5
if [ -n "${QUARTZ_SLATE_GEM:-}" ]; then
    : "${QUARTZ_CLI_STAGE:?the live installer requires the staged gem client}"
    test -z "${QUARTZ_DEFAULT_GEMS:-}"
    test "$#" -eq 0
    slate=$(realpath "$QUARTZ_SLATE_GEM")
    test "$("$QUARTZ_CLI_STAGE/usr/bin/gem" inspect "$slate" | sed -n 's/^id: //p')" = org.quartz.slate
fi
if [ -n "${QUARTZ_INSTALL_PAYLOAD:-}" ]; then
    : "${QUARTZ_SLATE_GEM:?an install payload requires the slate live profile}"
    payload=$(realpath "$QUARTZ_INSTALL_PAYLOAD")
    for file in kernel rootfs.tar release SHA256SUMS; do test -s "$payload/$file"; done
fi
if [ -n "${QUARTZ_DEFAULT_GEMS:-}" ]; then
    : "${QUARTZ_CLI_STAGE:?default gems require the staged CLI and gem client}"
    test "$#" -eq 0
    python3 "$board/validate-default-gems.py" "$QUARTZ_DEFAULT_GEMS"
fi
case "$release" in
    ''|*[!a-zA-Z0-9_-]*) echo "Invalid release name: $release" >&2; exit 1 ;;
esac
if [ -e "$output/$release" ]; then
    echo "Release already exists: $output/$release" >&2
    exit 1
fi

image=quartz-gnome-preview:45
docker build --platform linux/amd64 --build-arg "FEDORA_IMAGE=$base_image" \
    -t "$image" -f "$board/Containerfile" "$board"

temporary=$(mktemp -d "$output/.build.XXXXXX")
container=
cleanup() {
    if [ -n "$container" ]; then
        docker rm "$container" >/dev/null
    fi
    rm -rf -- "$temporary"
}
trap cleanup EXIT

container=$(docker create -i --network none \
    --env "QUARTZ_INSTALLER_LIVE=${QUARTZ_SLATE_GEM:+1}" \
    --mount "type=bind,source=$board,target=/quartz-gnome,readonly" \
    "$image" /bin/sh /quartz-gnome/configure-root.sh)
docker start -ai "$container" < "$password_file"
test "$(docker inspect --format '{{.State.ExitCode}}' "$container")" = 0

docker export "$container" > "$temporary/rootfs.tar"
# Docker mounts its own hostname file. Populate the guest's file in the
# archive after export so the installed system gets the Quartz hostname.
mkdir -p "$temporary/overlay/etc"
printf '%s\n' quartz > "$temporary/overlay/etc/hostname"
tar --append --file "$temporary/rootfs.tar" --owner=0 --group=0 \
    -C "$temporary/overlay" etc/hostname

if [ -n "${QUARTZ_CLI_STAGE:-}" ]; then
    cli=$(realpath "$QUARTZ_CLI_STAGE")
    tar --append --file "$temporary/rootfs.tar" --owner=0 --group=0 \
        -C "$cli" usr/bin/quartz usr/bin/gem usr/bin/gem-remote usr/share/licenses/quartz-cli/tinyscheme
    install -Dm0644 "$board/vein-public.pem" "$temporary/overlay/etc/quartz/vein-public.pem"
    tar --append --file "$temporary/rootfs.tar" --owner=0 --group=0 \
        -C "$temporary/overlay" etc/quartz/vein-public.pem
    rm -- "$temporary/overlay/etc/quartz/vein-public.pem"
    rmdir "$temporary/overlay/etc/quartz"
fi

if [ -n "${QUARTZ_SLATE_GEM:-}" ]; then
    live="$temporary/live"
    install -Dm0644 "$slate" "$live/usr/share/quartz/preloaded/slate.gem"
    install -Dm0755 "$board/preview-gem-runner.sh" "$live/usr/bin/quartz-gem-runner"
    install -Dm0644 "$board/quartz-slate-live.desktop" "$live/etc/xdg/autostart/quartz-slate-live.desktop"
    mkdir -p "$live/usr/share/quartz/preview-runner"
    sha256sum -- "$slate" | cut -d ' ' -f 1 > "$live/usr/share/quartz/preview-runner/org.quartz.slate.sha256"
    tar --append --file "$temporary/rootfs.tar" --owner=0 --group=0 -C "$live" \
        usr/share/quartz/preloaded usr/share/quartz/preview-runner \
        usr/bin/quartz-gem-runner etc/xdg/autostart/quartz-slate-live.desktop
    rm -r -- "$live"
    if [ -n "${QUARTZ_INSTALL_PAYLOAD:-}" ]; then
        tar --append --file "$temporary/rootfs.tar" --owner=0 --group=0 -C "$payload" \
            --transform='s,^,usr/share/quartz/install/release/,' kernel rootfs.tar release SHA256SUMS
    fi
fi

if [ -n "${QUARTZ_DEFAULT_GEMS:-}" ]; then
    install -Dm0644 "$QUARTZ_DEFAULT_GEMS" "$temporary/overlay/usr/share/quartz/default-gems.tsv"
    install -Dm0755 "$board/install-default-gems.sh" "$temporary/overlay/usr/libexec/quartz-install-default-gems"
    install -Dm0644 "$board/quartz-default-gems.desktop" "$temporary/overlay/etc/xdg/autostart/quartz-default-gems.desktop"
    tar --append --file "$temporary/rootfs.tar" --owner=0 --group=0 \
        -C "$temporary/overlay" usr/share/quartz/default-gems.tsv \
        usr/libexec/quartz-install-default-gems etc/xdg/autostart/quartz-default-gems.desktop
    rm -- "$temporary/overlay/usr/share/quartz/default-gems.tsv" \
        "$temporary/overlay/usr/libexec/quartz-install-default-gems" \
        "$temporary/overlay/etc/xdg/autostart/quartz-default-gems.desktop"
    rmdir "$temporary/overlay/usr/share/quartz" "$temporary/overlay/usr/share" \
        "$temporary/overlay/usr/libexec" "$temporary/overlay/usr" \
        "$temporary/overlay/etc/xdg/autostart" "$temporary/overlay/etc/xdg"
fi

if [ "$#" -gt 0 ]; then
    gem=$(realpath "$1")
    shift
    if [ "$#" -eq 0 ]; then
        echo "Provide at least one preloaded gem with the gem CLI." >&2
        exit 2
    fi
    preload="$temporary/overlay/usr/share/quartz/preloaded"
    install -d "$preload"
    if [ -n "${QUARTZ_CLI_STAGE:-}" ]; then
        cmp "$gem" "$cli/usr/bin/gem"
    else
        install -Dm0755 "$gem" "$temporary/overlay/usr/bin/gem"
        tar --append --file "$temporary/rootfs.tar" --owner=0 --group=0 \
            -C "$temporary/overlay" usr/bin/gem
    fi
    for bundle do
        name=$(basename -- "$bundle")
        case "$name" in
            *.gem) ;;
            *) echo "Expected a .gem bundle: $bundle" >&2; exit 2 ;;
        esac
        test ! -e "$preload/$name"
        "$gem" inspect "$bundle" >/dev/null
        install -m0644 "$bundle" "$preload/$name"
    done
    tar --append --file "$temporary/rootfs.tar" --owner=0 --group=0 \
        -C "$temporary/overlay" usr/share/quartz/preloaded
    rm -r -- "$temporary/overlay/usr"
fi
rm -- "$temporary/overlay/etc/hostname"
rmdir "$temporary/overlay/etc" "$temporary/overlay"
cp "$kernel" "$temporary/kernel"
printf '%s\n' "$release" > "$temporary/release"
(
    cd "$temporary"
    sha256sum kernel rootfs.tar release > SHA256SUMS
)

mv -T --no-clobber "$temporary" "$output/$release"
if [ -d "$temporary" ]; then
    echo "Release already exists: $output/$release" >&2
    exit 1
fi
printf '%s\n' "$output/$release"
