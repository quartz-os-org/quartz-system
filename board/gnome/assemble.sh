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

if [ "$#" -gt 0 ]; then
    gem=$(realpath "$1")
    shift
    if [ "$#" -eq 0 ]; then
        echo "Provide at least one preloaded gem with the gem CLI." >&2
        exit 2
    fi
    preload="$temporary/overlay/usr/share/quartz/preloaded"
    install -d "$preload"
    install -Dm0755 "$gem" "$temporary/overlay/usr/bin/gem"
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
        -C "$temporary/overlay" usr/bin/gem usr/share/quartz/preloaded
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
