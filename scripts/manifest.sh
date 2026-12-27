#!/usr/bin/env bash
# Write USB/manifest.sha256: the checksum of every file start.sh loads, under the name it has in memory.
# Run it again after changing anything in config/, helpers/, security/ or bin/ on the USB.
set -euo pipefail
USB="${1:?usage: manifest.sh USB_FOLDER}"
part() { # FOLDER NAME-IN-MEMORY [FIND ARGS...]
  local from="$USB/$1" to="$2"; shift 2
  [ -d "$from" ] || return 0
  (cd "$from" && find . "$@" -type f -print0 | sort -z | xargs -0 -r -P 4 -n 200 sha256sum) | sed "s#  \./#  $to/#"
}
{ part bin/linux-x86_64 bin; part config/xdg config; part config/zsh zsh; part helpers helpers
  part security security -path ./databases -prune -o; } > "$USB/manifest.sha256.new"
mv "$USB/manifest.sha256.new" "$USB/manifest.sha256"
echo "Checksums of $(wc -l < "$USB/manifest.sha256") files written"
