#!/usr/bin/env bash
# Decrypt the vault into the runtime private dir.
# usage: unlock.sh <usb_dir> <runtime_dir>
set -euo pipefail
USB_DIR="${1:?usb dir}"; R="${2:?runtime dir}"
PLAT="$(uname -s | tr 'A-Z' 'a-z')-$(uname -m)"
AGE="$USB_DIR/bin/$PLAT/age"
[ -x "$AGE" ] || AGE="$USB_DIR/bin/linux-x86_64/age"
[ -x "$AGE" ] || { echo "age binary not found" >&2; exit 1; }
# shellcheck source=helpers/pass.sh
. "$USB_DIR/helpers/pass.sh"
VAULT="$USB_DIR/auth/vault.age"
TMP="$R/private.tar.gz.tmp"
rm -f "$TMP"
ask_pass "Enter passphrase (? shows what you type): " || exit 1
if ! (umask 077; open_vault "$VAULT" > "$TMP"); then
  rm -f "$TMP"
  echo "  Did not open. Check Caps Lock and the keyboard layout of this PC (AZERTY or QWERTY); type ? to see what you type." >&2
  [ ! -f "$VAULT.previous" ] || echo "  The vault from before the last save is $VAULT.previous" >&2
  exit 1
fi
rm -rf "$R/private"
mkdir -p "$R/private"
chmod 700 "$R/private"
tar -xzf "$TMP" -C "$R/private"
if command -v shred >/dev/null 2>&1; then shred -u "$TMP" 2>/dev/null || rm -f "$TMP"; else rm -f "$TMP"; fi

# Scan results saved automatically since then (see helpers/autosave.sh) replace the older copy.
SCANS="$USB_DIR/auth/scans.age"; KEY="$R/private/autosave.key"
if [ -f "$SCANS" ]; then
  IN="$R/private/restore"
  mkdir -p "$IN"
  if [ -f "$KEY" ] && "$AGE" -d -i "$KEY" "$SCANS" 2>/dev/null | tar -xzf - -C "$IN" 2>/dev/null && [ -d "$IN/hostdb" ]; then
    rm -rf "$R/private/hostdb"
    mv "$IN/hostdb" "$R/private/hostdb"
  else
    ASIDE="$SCANS.unreadable-$(date +%Y%m%d-%H%M%S)"
    mv "$SCANS" "$ASIDE" || true
    echo "  Warning: the automatically saved scans could not be read. Kept as $ASIDE; using the copy in the vault." >&2
  fi
  rm -rf "$IN"
fi
