#!/usr/bin/env bash
# First-run vault creation. age prompts for the passphrase itself (twice).
# usage: setup-vault.sh [FOLDER]   FOLDER (in memory) is filled with the unlocked contents.
set -euo pipefail
USB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
AGE="$USB_DIR/bin/$(uname -s | tr 'A-Z' 'a-z')-$(uname -m | sed 's/x86_64/x86_64/;s/aarch64/arm64/')/age"
if [ ! -x "$AGE" ]; then AGE="$USB_DIR/bin/linux-x86_64/age"; fi
[ -x "$AGE" ] || { echo "age binary not found"; exit 1; }
# shellcheck source=helpers/pass.sh
. "$USB_DIR/helpers/pass.sh"
VAULT="$USB_DIR/auth/vault.age"
if [ -f "$VAULT" ]; then echo "Vault already exists: $VAULT"; exit 0; fi

mkdir -p "$USB_DIR/auth"
TMPDIR_S="${1:-$(mktemp -d)}"
mkdir -p "$TMPDIR_S"
[ -n "${1:-}" ] || trap 'rm -rf "$TMPDIR_S"' EXIT
cp -R "$USB_DIR/private-template/." "$TMPDIR_S/"
"${AGE}-keygen" -o "$TMPDIR_S/autosave.key" 2>/dev/null  # for helpers/autosave.sh
TAR="$TMPDIR_S.tar.gz"
trap 'rm -f "$TAR" "$TAR.tmp"; [ -n "${1:-}" ] || rm -rf "$TMPDIR_S"' EXIT
tar -czf "$TAR" -C "$TMPDIR_S" .

echo
echo "Choose a strong passphrase for your portable vault."
echo "It encrypts private data (host DB, notes, history, secrets) and is never stored anywhere."
echo "Nobody can open the vault without it. Letters and digits that sit in the same place on every keyboard are safest."
echo
new_pass
lock_vault "$TAR" "$TAR.tmp"
mv -f "$TAR.tmp" "$VAULT"
chmod 644 "$VAULT"
echo "✓ Vault created at $VAULT"
