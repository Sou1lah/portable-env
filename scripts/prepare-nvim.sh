#!/usr/bin/env bash
# Stage the portable Neovim runtime (AstroNvim plugins, treesitter parsers, LSPs).
# Output: vendor/stage/{nvim,data/nvim/...} ready to tar into env-runtime.tar.gz
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="${1:-$ROOT/vendor/stage}"
HOST_DATA="${HOST_NVIM_DATA:-$HOME/.local/share/nvim}"

[ -d "$HOST_DATA/lazy" ] || { echo "Host lazy dir not found: $HOST_DATA/lazy" >&2; exit 1; }
[ -x "$ROOT/vendor/nvim/bin/nvim" ] || { echo "vendor/nvim missing; run scripts/fetch-binaries.sh" >&2; exit 1; }

rm -rf "$OUT"
mkdir -p "$OUT/data/nvim/lazy" "$OUT/data/nvim/mason/packages" "$OUT/data/nvim/mason/bin"

# Plugins: everything except the heavy/unused set removed from the portable config.
EXCLUDES=(
  pipeline.nvim markview.nvim mini.nvim render-markdown.nvim leetcode.nvim
  nvim-tree.lua presence.nvim live-server.nvim vim-wakatime triforce.nvim
  store.nvim nvim-tree-preview.lua windsurf.nvim
)
rsync -a --exclude '.git' \
  $(printf -- "--exclude %s " "${EXCLUDES[@]}") \
  "$HOST_DATA/lazy/" "$OUT/data/nvim/lazy/"

# Mason packages: a focused LSP/formatter set.
KEEP_PKGS=(lua-language-server gopls bash-language-server pyright rust-analyzer stylua shfmt prettier)
for p in "${KEEP_PKGS[@]}"; do
  if [ -d "$HOST_DATA/mason/packages/$p" ]; then
    rsync -a --exclude '.git' "$HOST_DATA/mason/packages/$p" "$OUT/data/nvim/mason/packages/"
  else
    echo "warn: host mason package missing: $p" >&2
  fi
done
# Copy only symlinks whose target stays inside the kept packages.
if [ -d "$HOST_DATA/mason/bin" ]; then
  python3 - "$HOST_DATA/mason/bin" "$OUT/data/nvim/mason/bin" "${KEEP_PKGS[@]}" <<'PY'
import os, sys
src, dst, keep = sys.argv[1], sys.argv[2], set(sys.argv[3:])
os.makedirs(dst, exist_ok=True)
for name in sorted(os.listdir(src)):
    link = os.path.join(src, name)
    if not os.path.islink(link):
        continue
    target = os.readlink(link)
    pkg = None
    parts = target.replace('\\', '/').split('/')
    for i, part in enumerate(parts):
        if part == 'packages' and i + 1 < len(parts):
            pkg = parts[i + 1]
            break
    if pkg not in keep:
        continue
    real = os.path.normpath(os.path.join(src, target))
    if not os.path.exists(real):
        print(f"warn: skipping broken symlink {name} -> {target}", file=sys.stderr)
        continue
    os.symlink(target, os.path.join(dst, name))
PY
fi

# Bundled Neovim tree
cp -a "$ROOT/vendor/nvim" "$OUT/nvim"
echo "staged nvim runtime at $OUT"
du -sh "$OUT/data/nvim/lazy" "$OUT/data/nvim/mason" "$OUT/nvim" 2>/dev/null || true
