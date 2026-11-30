#!/bin/sh
set -eu

output=$1
release=$2
case "$release" in
    ''|*[!a-zA-Z0-9_-]*) echo "Invalid release name: $release" >&2; exit 1 ;;
esac

mkdir -p "$output/releases"
destination="$output/releases/$release"
temporary=$(mktemp -d "$output/releases/.build.XXXXXX")
trap 'rm -rf -- "$temporary"' EXIT

# Keep the kernel and system tree together as one local release artifact.
cp "$output/images/bzImage" "$temporary/kernel"
cp "$output/images/rootfs.tar" "$temporary/rootfs.tar"
printf '%s\n' "$release" > "$temporary/release"
(
    cd "$temporary"
    sha256sum kernel rootfs.tar release > SHA256SUMS
)

# Refuse to replace an existing release, including a concurrent publication.
mv -T --no-clobber "$temporary" "$destination"
if [ -d "$temporary" ]; then
    echo "Release already exists: $destination" >&2
    exit 1
fi
printf '%s\n' "$destination"
