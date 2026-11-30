#!/bin/sh
set -eu

# The Wayland socket needs a private writable directory on the read-only guest.
XDG_RUNTIME_DIR=$(mktemp -d /run/quartz-desktop.XXXXXX)
export XDG_RUNTIME_DIR
trap 'rm -rf -- "$XDG_RUNTIME_DIR"' EXIT

# The serial console has no local VT. The VM uses libseat's embedded backend.
LIBSEAT_BACKEND=builtin SEATD_VTBOUND=0 \
    weston --backend=drm --renderer=pixman --config=/etc/quartz/weston.ini
