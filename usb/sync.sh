#!/usr/bin/env bash
# Explicit save: re-encrypt the private runtime state back to the USB vault.
# The passphrase stays the same: it must open the current vault first. sync.sh --change sets a new one.
# Run from inside the portable session (uses PORTABLE_USB / PORTABLE_RUNTIME).
set -euo pipefail
USB_DIR="${PORTABLE_USB:-}"
R="${PORTABLE_RUNTIME:-}"
[ -n "$USB_DIR" ] && [ -d "$USB_DIR" ] || { echo "Not inside a portable session (PORTABLE_USB unset)."; exit 1; }
[ -n "$R" ] && [ -d "$R/private" ] || { echo "Portable runtime not found."; exit 1; }
PLAT="$(uname -s | tr 'A-Z' 'a-z')-$(uname -m)"
AGE="$USB_DIR/bin/$PLAT/age"
[ -x "$AGE" ] || AGE="$USB_DIR/bin/linux-x86_64/age"
[ -x "$AGE" ] || { echo "age binary not found."; exit 1; }

# shellcheck source=helpers/pass.sh
. "$USB_DIR/helpers/pass.sh"

# Copy atuin history into private snapshot
if [ -d "$R/data/atuin" ]; then
  mkdir -p "$R/private/atuin"
  cp -R "$R/data/atuin/." "$R/private/atuin/" 2>/dev/null || true
fi
# Trim empty transient files? keep everything under private/
# The key for automatic saving (helpers/autosave.sh). It is only used once it is safely in the vault.
KEY="$R/private/autosave.key"; PENDING="$KEY.pending"
rm -f "$PENDING"
if [ ! -f "$KEY" ]; then "${AGE}-keygen" -o "$PENDING" 2>/dev/null || { echo "Could not create the save key."; exit 1; }; fi
TAR="$R/sync-snapshot.tar.gz"
trap 'rm -f "$TAR" "$PENDING"' EXIT
rm -f "$TAR"
tar -czf "$TAR" --transform='s/autosave\.key\.pending$/autosave.key/' -C "$R/private" .
NEW="$USB_DIR/auth/vault.age.new"
OLD="$USB_DIR/auth/vault.age"
rm -f "$NEW"
if [ -f "$OLD" ]; then
  n=0
  until ask_pass "Enter passphrase of your vault (? shows what you type): " && open_vault "$OLD" >/dev/null 2>&1; do
    n=$((n + 1)); echo "That does not open your vault. Nothing was changed."
    [ "$n" -lt 3 ] || exit 1
  done
fi
if [ ! -f "$OLD" ] || [ "${1:-}" = --change ]; then echo "Choose the new passphrase."; new_pass || exit 1; fi
if ! lock_vault "$TAR" "$NEW"; then
  rm -f "$NEW" "$TAR"
  echo "Sync cancelled."
  exit 1
fi
if [ ! -s "$NEW" ]; then echo "Encryption produced empty vault; aborting."; rm -f "$NEW" "$TAR"; exit 1; fi
sync -f "$NEW"
# One step back
[ ! -f "$OLD" ] || cp "$OLD" "$OLD.previous"
mv -f "$NEW" "$OLD"
sync -f "$OLD"
[ ! -f "$PENDING" ] || mv "$PENDING" "$KEY"
bash "$R/helpers/autosave.sh" || true
rm -f "$TAR"
echo "✓ Synced private state to $OLD"
