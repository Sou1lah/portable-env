#!/usr/bin/env bash
# Runs next to the session: wipes the runtime when the session ends or the USB disappears.
cd /
echo "$$" > "$PORTABLE_RUNTIME/watcher.pid"
# A pulled USB can still seem to be there for a moment, so also look at its device.
dev="$(df --output=source "$PORTABLE_USB" 2>/dev/null | tail -n 1)"
[ -b "$dev" ] || dev=""
while [ -f "$PORTABLE_USB/start.sh" ] && { [ -z "$dev" ] || [ -b "$dev" ]; } && "$PORTABLE_RUNTIME/bin/tmux" -S "$PORTABLE_RUNTIME/tmux.sock" has-session -t '=hub' 2>/dev/null; do
  sleep 1
done
bash "$PORTABLE_RUNTIME/helpers/cleanup.sh"
