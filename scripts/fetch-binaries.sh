#!/usr/bin/env bash
# Download static Linux x86_64 tool binaries into vendor/.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VENDOR="$ROOT/vendor/bin/linux-x86_64"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/pe-fetch.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$VENDOR"
UA="portable-env-builder"

get() { curl -fsSL --retry 3 --retry-all-errors -A "$UA" -o "$2" "$1"; }

install_bin() { install -m 0755 "$1" "$VENDOR/$2"; }

fetch_tar() {
  local name="$1" url="$2" rel="$3" binname="$4"
  if [ -x "$VENDOR/$binname" ]; then echo "✓ $binname already present"; return 0; fi
  echo "↓ $name"
  local d="$TMP/$name"; mkdir -p "$d"
  get "$url" "$d/a.tar.gz"
  tar -xzf "$d/a.tar.gz" -C "$d"
  local found="$d/$rel"
  if [ ! -f "$found" ]; then
    found="$(find "$d" -type f -name "$(basename "$rel")" | head -n1)"
  fi
  [ -f "$found" ] || { echo "  ✗ $rel not found in $name archive" >&2; return 1; }
  install_bin "$found" "$binname"
  echo "  → $binname ($(du -h "$VENDOR/$binname" | cut -f1))"
}

fetch_plain() {
  local name="$1" url="$2" binname="$3"
  if [ -x "$VENDOR/$binname" ]; then echo "✓ $binname already present"; return 0; fi
  echo "↓ $name"
  get "$url" "$VENDOR/$binname"
  chmod +x "$VENDOR/$binname"
  echo "  → $binname ($(du -h "$VENDOR/$binname" | cut -f1))"
}

fetch_gz() {
  local name="$1" url="$2" binname="$3"
  if [ -x "$VENDOR/$binname" ]; then echo "✓ $binname already present"; return 0; fi
  echo "↓ $name"
  get "$url" "$TMP/$name.gz"
  gzip -dc "$TMP/$name.gz" > "$VENDOR/$binname"
  chmod +x "$VENDOR/$binname"
  echo "  → $binname ($(du -h "$VENDOR/$binname" | cut -f1))"
}

fetch_zip() {
  local name="$1" url="$2" rel="$3" binname="$4"
  if [ -x "$VENDOR/$binname" ]; then echo "✓ $binname already present"; return 0; fi
  echo "↓ $name"
  local d="$TMP/$name"; mkdir -p "$d"
  get "$url" "$d/a.zip"
  python3 - "$d/a.zip" "$d" <<'PY'
import sys, zipfile
zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])
PY
  local found="$d/$rel"
  [ -f "$found" ] || found="$(find "$d" -type f -name "$binname" | head -n1)"
  [ -f "$found" ] || { echo "  ✗ $rel not found in $name archive" >&2; return 1; }
  install_bin "$found" "$binname"
  echo "  → $binname ($(du -h "$VENDOR/$binname" | cut -f1))"
}

fetch_tar "age" "https://github.com/FiloSottile/age/releases/download/v1.4.0/age-v1.4.0-linux-amd64.tar.gz" "age/age" "age"
fetch_tar "age-keygen" "https://github.com/FiloSottile/age/releases/download/v1.4.0/age-v1.4.0-linux-amd64.tar.gz" "age/age-keygen" "age-keygen"
fetch_tar "age-plugin-batchpass" "https://github.com/FiloSottile/age/releases/download/v1.4.0/age-v1.4.0-linux-amd64.tar.gz" "age/age-plugin-batchpass" "age-plugin-batchpass"
fetch_tar "ripgrep" "https://github.com/BurntSushi/ripgrep/releases/download/16.0.0/ripgrep-16.0.0-x86_64-unknown-linux-musl.tar.gz" "ripgrep-16.0.0-x86_64-unknown-linux-musl/rg" "rg"
fetch_tar "fd" "https://github.com/sharkdp/fd/releases/download/v10.5.2/fd-v10.5.2-x86_64-unknown-linux-musl.tar.gz" "fd-v10.5.2-x86_64-unknown-linux-musl/fd" "fd"
fetch_tar "bat" "https://github.com/sharkdp/bat/releases/download/v0.27.0/bat-v0.27.0-x86_64-unknown-linux-musl.tar.gz" "bat-v0.27.0-x86_64-unknown-linux-musl/bat" "bat"
fetch_tar "eza" "https://github.com/eza-community/eza/releases/download/v0.23.5/eza_x86_64-unknown-linux-gnu.tar.gz" "eza" "eza"
fetch_tar "fzf" "https://github.com/junegunn/fzf/releases/download/v0.77.0/fzf-0.77.0-linux_amd64.tar.gz" "fzf" "fzf"
fetch_tar "zoxide" "https://github.com/ajeetdsouza/zoxide/releases/download/v0.11.0/zoxide-0.11.0-x86_64-unknown-linux-musl.tar.gz" "zoxide" "zoxide"
fetch_tar "starship" "https://github.com/starship/starship/releases/download/v1.28.1/starship-x86_64-unknown-linux-musl.tar.gz" "starship" "starship"
fetch_zip "yazi" "https://github.com/sxyazi/yazi/releases/download/v26.9.1/yazi-x86_64-unknown-linux-musl.zip" "yazi-x86_64-unknown-linux-musl/yazi" "yazi"
if [ ! -x "$VENDOR/ya" ]; then
  d="$TMP/yazi-ya"; mkdir -p "$d"; get "https://github.com/sxyazi/yazi/releases/download/v26.9.1/yazi-x86_64-unknown-linux-musl.zip" "$d/a.zip"
  python3 - "$d/a.zip" "$d" <<'PY'
import sys, zipfile
zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])
PY
  f="$(find "$d" -type f -name ya | head -n1)"; install_bin "$f" "ya"; echo "  → ya"
fi
fetch_tar "lazygit" "https://github.com/jesseduffield/lazygit/releases/download/v0.69.0/lazygit_0.69.0_linux_x86_64.tar.gz" "lazygit" "lazygit"
fetch_tar "btop" "https://github.com/aristocratos/btop/releases/download/v1.4.8/btop-x86_64-unknown-linux-musl.tar.gz" "btop" "btop"
fetch_tar "atuin" "https://github.com/atuinsh/atuin/releases/download/v18.29.0/atuin-x86_64-unknown-linux-musl.tar.gz" "atuin" "atuin"
fetch_gz "tmux" "https://github.com/mjakob-gh/build-static-tmux/releases/download/v3.7b/tmux.linux-amd64.gz" "tmux"
fetch_tar "trivy" "https://github.com/aquasecurity/trivy/releases/download/v0.77.0/trivy_0.77.0_Linux-64bit.tar.gz" "trivy" "trivy"
fetch_tar "grype" "https://github.com/anchore/grype/releases/download/v0.124.0/grype_0.124.0_linux_amd64.tar.gz" "grype" "grype"
fetch_tar "syft" "https://github.com/anchore/syft/releases/download/v1.58.0/syft_1.58.0_linux_amd64.tar.gz" "syft" "syft"
fetch_plain "osv-scanner" "https://github.com/google/osv-scanner/releases/download/v2.8.1/osv-scanner_linux_amd64" "osv-scanner"

# ── Neovim tree (needs its share/ runtime; lives in runtime archive under nvim/) ──
if [ ! -x "$ROOT/vendor/nvim/bin/nvim" ]; then
  echo "↓ neovim v0.13.0"
  d="$TMP/nvim"; mkdir -p "$d"
  get "https://github.com/neovim/neovim/releases/download/v0.13.0/nvim-linux-x86_64.tar.gz" "$d/n.tar.gz"
  tar -xzf "$d/n.tar.gz" -C "$d"
  rm -rf "$ROOT/vendor/nvim"
  mv "$d/nvim-linux-x86_64" "$ROOT/vendor/nvim"
  echo "  → vendor/nvim ($(du -sh "$ROOT/vendor/nvim" | cut -f1))"
else
  echo "✓ neovim already present"
fi

# ── Lynis (script + includes; installed under security/lynis) ─────
if [ ! -f "$ROOT/vendor/lynis/lynis" ]; then
  echo "↓ lynis 3.1.7"
  d="$TMP/lynis"; mkdir -p "$d"
  get "https://github.com/CISOfy/lynis/archive/refs/tags/3.1.7.tar.gz" "$d/l.tar.gz"
  tar -xzf "$d/l.tar.gz" -C "$d"
  rm -rf "$ROOT/vendor/lynis"
  mv "$d/lynis-3.1.7" "$ROOT/vendor/lynis"
  chmod +x "$ROOT/vendor/lynis/lynis"
  echo "  → vendor/lynis ($(du -sh "$ROOT/vendor/lynis" | cut -f1))"
else
  echo "✓ lynis already present"
fi

fetch_tar "gitleaks" "https://github.com/gitleaks/gitleaks/releases/download/v8.30.1/gitleaks_8.30.1_linux_x64.tar.gz" "gitleaks" "gitleaks"

# Official packages that need a library or data folder next to them. Needs rpm2cpio and cpio.
unpack_rpm() { mkdir -p "$TMP/$1"; get "$2" "$TMP/$1.rpm"; (cd "$TMP/$1" && rpm2cpio "../$1.rpm" | cpio -idm --quiet); }
if [ ! -x "$VENDOR/clamscan" ]; then
  echo "↓ clamav"
  unpack_rpm clamav "https://github.com/Cisco-Talos/clamav/releases/download/clamav-1.5.5/clamav-1.5.5.linux.x86_64.rpm"
  mkdir -p "$VENDOR/clamav"
  # The USB has no symlinks, so each library is stored under the name the programs ask for.
  for lib in libclamav.so.12 libfreshclam.so.4 libclammspack.so.0 libclamunrar.so.12 libclamunrar_iface.so.12; do cp -L "$TMP/clamav/usr/local/lib64/$lib" "$VENDOR/clamav/$lib"; done
  cp "$VENDOR/clamav/libclamunrar_iface.so.12" "$VENDOR/clamav/libclamunrar_iface.so"
  cp -r "$TMP/clamav/usr/local/etc/certs" "$VENDOR/clamav/certs"
  for prog in clamscan freshclam; do
    cp "$TMP/clamav/usr/local/bin/$prog" "$VENDOR/clamav/$prog"
    # shellcheck disable=SC2016
    printf '#!/usr/bin/env bash\nd="$(dirname "$(readlink -f "$0")")/clamav"\n# Built elsewhere, so it does not know where this PC keeps its web certificates.\nfor f in /etc/ssl/certs/ca-certificates.crt /etc/pki/tls/certs/ca-bundle.crt /etc/pki/ca-trust/extracted/pem/tls-ca-bundle.pem /etc/ssl/ca-bundle.pem; do [ ! -r "$f" ] || { export CURL_CA_BUNDLE="$f"; break; }; done\nCVD_CERTS_DIR="$d/certs" LD_LIBRARY_PATH="$d" exec "$d/%s" --cvdcertsdir="$d/certs" "$@"\n' "$prog" > "$VENDOR/$prog"
    chmod +x "$VENDOR/$prog" "$VENDOR/clamav/$prog"
  done
fi
if [ ! -x "$VENDOR/nmap" ]; then
  echo "↓ nmap"
  unpack_rpm nmap "https://nmap.org/dist/nmap-7.993-1.x86_64.rpm"
  mkdir -p "$VENDOR/nmap-data"
  cp "$TMP/nmap/usr/bin/nmap" "$VENDOR/nmap-data/nmap"
  find "$TMP/nmap/usr/share/nmap" -maxdepth 1 -type f -exec cp {} "$VENDOR/nmap-data/" \;
  # shellcheck disable=SC2016
  printf '#!/usr/bin/env bash\nd="$(dirname "$(readlink -f "$0")")/nmap-data"\nNMAPDIR="$d" exec "$d/nmap" "$@"\n' > "$VENDOR/nmap"
  chmod +x "$VENDOR/nmap" "$VENDOR/nmap-data/nmap"
fi

if [ ! -x "$VENDOR/osqueryi" ]; then
  echo "↓ osquery"
  mkdir -p "$TMP/osquery"
  get "https://github.com/osquery/osquery/releases/download/5.24.1/osquery-5.24.1_1.linux_x86_64.tar.gz" "$TMP/osquery/a.tar.gz"
  echo "31435ee69c43449eba612d0f3df3f2bccfe59805ab9a14fadc550bdc34814f2e  $TMP/osquery/a.tar.gz" | sha256sum -c --quiet
  tar -xzf "$TMP/osquery/a.tar.gz" -C "$TMP/osquery"
  strip -o "$VENDOR/osqueryi" "$TMP/osquery/opt/osquery/bin/osqueryd"
  chmod +x "$VENDOR/osqueryi"
fi

echo
echo "Vendor binaries:"
ls -lh "$VENDOR" | awk 'NR>1 {printf "  %-30s %s\n", $9, $5}'
