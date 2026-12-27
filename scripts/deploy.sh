#!/usr/bin/env bash
# Copy a finished build to the USB, in two steps. The vault, saved scans and databases are never touched.
#   deploy.sh stage         collect the files in staged/ and list what differs from the USB
#   deploy.sh copy          copy them; refuses while a session from that USB is open
# USB=/path picks another USB folder.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
USB="${USB:-/run/media/$(id -un)/PORTABLE}"
STAGED="$ROOT/staged"
[ -f "$USB/start.sh" ] || { echo "No portable USB at $USB"; exit 1; }
differs() { (cd "$STAGED" && find . -type f | sort | sed 's#^\./##') | while read -r f; do cmp -s "$STAGED/$f" "$USB/$f" || echo "$f"; done; }

case "${1:-}" in
  stage)
    mkdir -p "$STAGED/security" "$STAGED/bin/linux-x86_64"
    rsync -aL --delete --exclude /auth --exclude /reports --exclude /runtime --exclude /bin --exclude /security --exclude node_modules "$ROOT/usb/" "$STAGED/"
    rsync -aL --delete --exclude /lynis --exclude /databases "$ROOT/usb/security/" "$STAGED/security/"
    rsync -aL --delete "$ROOT/vendor/bin/linux-x86_64/" "$STAGED/bin/linux-x86_64/"
    echo "Different on the USB:"; differs ;;
  copy)
    [ -d "$STAGED" ] || { echo "Run: $0 stage"; exit 1; }
    rid="$(printf '%s' "$USB" | cksum | awk '{print $1}')"
    for r in "/run/user/$(id -u)/portable-$rid" "/dev/shm/portable-$rid" "$HOME/.cache/portable-env-$rid"; do
      [ ! -e "$r" ] || { echo "A session from this USB is open. Choose Wipe and exit first. Nothing was copied."; exit 1; }
    done
    list="$(differs)"
    if [ -z "$list" ]; then
      [ -f "$USB/manifest.sha256" ] || bash "$ROOT/scripts/manifest.sh" "$USB"
      echo "Nothing to copy."; exit 0
    fi
    old="$ROOT/usb-backup-$(date +%Y%m%d-%H%M%S)"; mkdir "$old"
    while read -r f; do [ ! -f "$USB/$f" ] || install -D "$USB/$f" "$old/$f"; done <<< "$list"
    vault="$(cksum < "$USB/auth/vault.age" 2>/dev/null || true)"
    # start.sh last: a half-copied USB must not start with the new launcher
    printf '%s\n' "$list" | grep -vx start.sh | rsync -a --modify-window=2 --files-from=- "$STAGED/" "$USB/" || true
    if printf '%s\n' "$list" | grep -qx start.sh; then rsync -a --modify-window=2 "$STAGED/start.sh" "$USB/start.sh"; fi
    bash "$ROOT/scripts/manifest.sh" "$USB"
    sync -f "$USB"
    left="$(differs)"
    [ -z "$left" ] || { printf 'NOT copied correctly:\n%s\n' "$left"; exit 1; }
    [ "$vault" = "$(cksum < "$USB/auth/vault.age" 2>/dev/null || true)" ] || { echo "The vault changed!"; exit 1; }
    printf 'Copied and checked:\n%s\nPrevious versions: %s\n' "$list" "$old" ;;
  *) sed -n '2,5p' "$0"; exit 1 ;;
esac
