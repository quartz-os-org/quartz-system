#!/bin/sh
exec sh "$(dirname -- "$0")/../stage-gnome-gem.sh" "$@" nautilus \
    usr/bin/nautilus-autorun-software usr/share/applications/nautilus-autorun-software.desktop
