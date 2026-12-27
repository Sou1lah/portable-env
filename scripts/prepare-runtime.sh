#!/usr/bin/env bash
# Build runtime/env-runtime.tar.gz from the staged Neovim runtime.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
STAGE="$ROOT/vendor/stage"
OUT="$ROOT/usb/runtime/env-runtime.tar.gz"
HOST_NVIM_DATA="${HOST_NVIM_DATA:-$HOME/.local/share/nvim}" bash "$ROOT/scripts/prepare-nvim.sh" "$STAGE"
mkdir -p "$(dirname "$OUT")"
rm -f "$OUT"
tar -czf "$OUT" -C "$STAGE" nvim data
ls -lh "$OUT"
