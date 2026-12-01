#!/bin/sh
set -eu

source=/usr/share/quartz/preloaded
receipt=$HOME/.local/state/quartz/preloaded-gems
[ -d "$source" ] || exit 0
[ ! -e "$receipt" ] || exit 0

# Use the same registration path as an offline install by the user.
for bundle in "$source"/*.gem; do
    [ -f "$bundle" ] || continue
    /usr/bin/gem install "$bundle"
done
mkdir -p "$(dirname "$receipt")"
touch "$receipt"
