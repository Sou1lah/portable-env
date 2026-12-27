#!/usr/bin/env bash
# Called from zsh zshexit / signal traps. Wipes the runtime and RAM copy.
set -uo pipefail
R="${PORTABLE_RUNTIME:-}"
[ -n "$R" ] && [ -d "$R" ] || exit 0
SELF="$$"; PARENT="$PPID"
WATCHER=""
[ -f "$R/watcher.pid" ] && WATCHER="$(cat "$R/watcher.pid" 2>/dev/null || true)"

# Stop tmux server bound to this runtime
if command -v tmux >/dev/null 2>&1 && [ -S "$R/tmux.sock" ]; then
  "$R/bin/tmux" -S "$R/tmux.sock" kill-server >/dev/null 2>&1 || tmux -S "$R/tmux.sock" kill-server >/dev/null 2>&1 || true
fi

# A scan that was cut off stores what it has first (supercheck keeps a tmp/scan.PID file until then).
if [ -f "$PORTABLE_USB/start.sh" ]; then
  for _ in $(seq 60); do
    busy=0
    for f in "$R"/tmp/scan.*; do [ -f "$f" ] && kill -0 "${f##*.}" 2>/dev/null && busy=1; done
    [ "$busy" = 1 ] || break
    sleep 0.2
  done
fi

kill_matching() {
  local sig="$1" pat pid
  for pat in "$R/bin/" "$R/nvim/" "$R/config/" "$R/helpers/" "$R/data/" "$R/private/"; do
    while IFS= read -r pid; do
      [ -n "$pid" ] || continue
      [ "$pid" = "$SELF" ] || [ "$pid" = "$PARENT" ] && continue
      kill "-$sig" "$pid" 2>/dev/null || true
    done < <(pgrep -f -- "$pat" 2>/dev/null || true)
  done
  # Programs that ignore a closed terminal (opencode does) are found by their environment.
  while IFS= read -r pid; do
    pid="${pid#/proc/}"; pid="${pid%/environ}"
    [ "$pid" = "$SELF" ] || [ "$pid" = "$PARENT" ] && continue
    kill "-$sig" "$pid" 2>/dev/null || true
  done < <(grep -lz "^PORTABLE_RUNTIME=$R\$" /proc/[0-9]*/environ 2>/dev/null || true)
}

kill_matching TERM
if [ -n "$WATCHER" ] && [ "$WATCHER" != "$SELF" ] && [ "$WATCHER" != "$PARENT" ] && kill -0 "$WATCHER" 2>/dev/null; then kill -TERM "$WATCHER" 2>/dev/null || true; fi
sleep 0.15
kill_matching KILL

# Shred private files before deleting (on tmpfs this wipes the pages we own)
if [ -d "$R/private" ]; then
  if command -v shred >/dev/null 2>&1; then
    find "$R/private" -type f -exec shred -u {} + >/dev/null 2>&1 || true
  fi
  rm -rf "$R/private"
fi
cd / 2>/dev/null || true
# Go keeps its module folders read-only, which blocks deletion. find does not follow home/host.
find "$R" -type d ! -perm -u+w -exec chmod u+w {} + 2>/dev/null || true
# Dying programs may still write a last file, so try again a few times.
for _ in 1 2 3 4 5; do
  rm -rf "$R" 2>/dev/null && break
  kill_matching KILL
  sleep 0.3
done
if [ -t 1 ]; then
  printf '\n\033[2mSession cleaned — RAM copy and private data removed. No portable traces left.\033[0m\n'
fi
exit 0
