#!/usr/bin/env bash
# Save the scan results (private/hostdb) to the USB, encrypted, without asking for the passphrase.
# The key that opens them lives inside the vault, so reading them back still needs the passphrase.
# Runs from memory. The old file is replaced only after the new one was read back.
set -uo pipefail
R="${PORTABLE_RUNTIME:?Run this inside a portable session}"
USB="${PORTABLE_USB:?USB path unknown}"
KEY="$R/private/autosave.key"; OUT="$USB/auth/scans.age"
AGE="$R/bin/age"; KEYGEN="$R/bin/age-keygen"; SQLITE="$R/bin/sqlite3"

no() { echo "NOT saved to the USB: $1"; exit 1; }
[ -d "$R/private/hostdb" ] || exit 0
[ -f "$KEY" ] || no "automatic saving is off. Use Save to vault (v) once to turn it on."
[ -d "$USB/auth" ] || no "the USB is not connected."
exec 9> "$R/autosave.lock"
flock -w 60 9 || no "another save is still running."

stage="$(mktemp -d "$R/tmp/autosave.XXXXXXXX")" || no "no space in memory."
trap 'rm -rf -- "${stage:?}"; rm -f -- "$OUT.new"' EXIT

copy() {
  local db rel
  # Databases may be in use by another scan, so copy them through sqlite.
  tar -C "$R/private" --exclude='state.db*' -cf - hostdb | tar -C "$stage" -xf - || return 1
  for db in "$R"/private/hostdb/hosts/*/state.db; do
    [ -f "$db" ] || continue
    rel="${db#"$R/private/"}"
    "$SQLITE" -cmd '.timeout 15000' "$db" ".backup '$stage/$rel'" || return 1
    # A scan that is still running has not finished as far as this copy knows.
    "$SQLITE" "$stage/$rel" "PRAGMA journal_mode=DELETE; UPDATE runs SET status='cancelled', gaps='it was still running when this was saved' WHERE status='running';" >/dev/null || return 1
  done
}
write() {
  tar -czf - -C "$stage" hostdb | "$AGE" -r "$("$KEYGEN" -y "$KEY")" -o "$OUT.new" &&
    "$AGE" -d -i "$KEY" "$OUT.new" | tar -tzf - >/dev/null &&
    sync -f "$OUT.new" && mv -f "$OUT.new" "$OUT" && sync -f "$OUT"
}
copy 2>/dev/null || no "the results could not be copied."
write 2>/dev/null || { sleep 1; write 2>/dev/null; } || no "the USB could not be written. The previous save is still there."
echo "Saved to the USB, encrypted."
