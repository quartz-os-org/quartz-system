#!/bin/sh
set -eu

plan=/usr/share/quartz/default-gems.tsv
state=${XDG_STATE_HOME:-"$HOME/.local/state"}/quartz/default-gems
[ -r "$plan" ] || exit 0
mkdir -p "$state"

# Record each completed install separately so retries retain user removals.
status=0
while read -r id version; do
    case "$id" in ''|\#*) continue ;; esac
    [ ! -e "$state/$id" ] || continue
    if /usr/bin/gem install "$id" "$version"; then
        touch "$state/$id"
    else
        status=1
    fi
done < "$plan"
exit "$status"
