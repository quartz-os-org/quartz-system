#!/bin/sh
set -eu

source=/usr/share/quartz/preloaded
receipt=$HOME/.local/state/quartz/preloaded-gems
suite=/usr/share/quartz/core-gems.tsv
if [ -f "$suite" ]; then
    receipt=$receipt-suite
    # Validate every required payload before installing the first app.
    while read -r id desktop; do
        case "$id" in ''|\#*) continue ;; esac
        if [ ! -s "$source/$id.gem" ]; then
            printf 'Missing demo gem %s\n' "$id" >&2
            exit 1
        fi
    done < "$suite"
else
    [ -d "$source" ] || exit 0
fi
[ ! -e "$receipt" ] || exit 0

# Use the same registration path as an offline install by the user.
if [ -f "$suite" ]; then
    while read -r id desktop; do
        case "$id" in ''|\#*) continue ;; esac
        /usr/bin/gem install "$source/$id.gem"
    done < "$suite"
else
    for bundle in "$source"/*.gem; do
        [ -f "$bundle" ] || continue
        /usr/bin/gem install "$bundle"
    done
fi
mkdir -p "$(dirname "$receipt")"
touch "$receipt"
