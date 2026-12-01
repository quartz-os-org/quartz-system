#!/bin/sh
set -eu

if [ "$#" -ne 4 ]; then
    echo "Usage: $0 LINUX_SOURCE_ARCHIVE BASELINE_CONFIG CROSS_COMPILE_PREFIX OUTPUT" >&2
    exit 2
fi

board=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
archive=$(realpath "$1")
baseline=$(realpath "$2")
compiler=$3
host_tools=$(dirname -- "$(dirname -- "$compiler")")
host_cc="gcc -isystem $host_tools/include -L$host_tools/lib -Wl,-rpath,$host_tools/lib"
mkdir -p "$4"
output=$(realpath "$4")
source="$output/linux-source"
objects="$output/linux-build"

# Share the verified sources and toolchain with Buildroot, while keeping
# all GNOME kernel outputs separate from the Weston build.
if [ ! -f "$source/Makefile" ]; then
    mkdir -p "$source"
    tar -xf "$archive" --strip-components=1 -C "$source"
fi

mkdir -p "$objects"
cd "$source"
ARCH=x86 scripts/kconfig/merge_config.sh -m -O "$objects" "$baseline" "$board/kernel.config"
make O="$objects" ARCH=x86 CROSS_COMPILE="$compiler" olddefconfig
make -j "${QUARTZ_KERNEL_JOBS:-8}" O="$objects" ARCH=x86 \
    CROSS_COMPILE="$compiler" HOSTCC="$host_cc" bzImage
cp "$objects/arch/x86/boot/bzImage" "$output/kernel"
