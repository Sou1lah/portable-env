#!/usr/bin/env bash
# Build the complete portable environment onto the target USB (or a directory).
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
USB="${1:-/run/media/$(id -un)/PORTABLE}"
[ -d "$USB" ] || { echo "USB mount not found: $USB" >&2; exit 1; }
PLAT="${PLAT:-linux-x86_64}"
STAGE="$ROOT/vendor/stage"
VENDOR_BIN="$ROOT/vendor/bin/$PLAT"
[ -d "$VENDOR_BIN" ] || { echo "Missing vendor binaries: $VENDOR_BIN" >&2; exit 1; }

echo "==> building runtime archive"
bash "$ROOT/scripts/prepare-runtime.sh"

OC="$ROOT/usb/config/xdg/opencode"
if [ ! -d "$OC/node_modules" ]; then
  echo "==> installing the OpenCode plugins"
  npm ci --prefix "$OC" --ignore-scripts
fi

echo "==> staging USB files"
mkdir -p "$USB"/{auth,bin/linux-x86_64,bin/darwin-arm64,bin/darwin-x86_64,config,runtime,security,docs,private-template,reports}
rsync -aL --exclude 'vault.age' --exclude 'vault.age.new' \
  "$ROOT/usb/." "$USB/"

echo "==> copying binaries"
rsync -a "$VENDOR_BIN/" "$USB/bin/$PLAT/"
if [ -x "$ROOT/scripts/prepare-opencode.sh" ]; then bash "$ROOT/scripts/prepare-opencode.sh" "$USB"; fi

echo "==> vendoring lynis into security/"
if [ -d "$ROOT/vendor/lynis" ]; then
  mkdir -p "$USB/security/lynis"
  rsync -aL --exclude '.git' "$ROOT/vendor/lynis/" "$USB/security/lynis/"
  chmod +x "$USB/security/lynis/lynis" 2>/dev/null || true
fi

chmod +x "$USB/start.sh" "$USB/setup-vault.sh" "$USB/unlock.sh" "$USB/sync.sh" 2>/dev/null || true
chmod +x "$USB/helpers/"* "$USB/security/supercheck" "$USB/security/modules/"*.sh 2>/dev/null || true
bash "$ROOT/scripts/manifest.sh" "$USB"
echo "==> done: $USB"
du -sh "$USB"/* 2>/dev/null | sort -h || true
