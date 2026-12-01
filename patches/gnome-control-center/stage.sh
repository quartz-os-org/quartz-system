#!/bin/sh
exec sh "$(dirname -- "$0")/../stage-gnome-gem.sh" "$@" gnome-control-center
