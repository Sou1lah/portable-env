#!/usr/bin/env bash
# Build sqlite3 as a static program. The official download needs glibc 2.38, which Debian 12 lacks.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
URL=https://sqlite.org/2026/sqlite-amalgamation-3550000.zip
SHA3=d1ae05ff834bde94ce8d795034d3727ea12fae09711b96703539ba580b824214
OUT="$ROOT/vendor/bin/linux-x86_64/sqlite3"
T="$(mktemp -d)"; trap 'rm -rf "${T:?}"' EXIT
curl -fsSL "$URL" -o "$T/a.zip"
openssl dgst -sha3-256 "$T/a.zip" | grep -q " $SHA3\$" || { echo "sqlite source has the wrong checksum" >&2; exit 1; }
unzip -qj "$T/a.zip" -d "$T/src"
podman run --rm --network none --security-opt label=disable -v "$T/src:/src" -w /src docker.io/library/rust:alpine \
  gcc -O2 -static -DSQLITE_DQS=0 -DSQLITE_THREADSAFE=1 -DSQLITE_ENABLE_FTS5 -DSQLITE_ENABLE_RTREE -DSQLITE_ENABLE_MATH_FUNCTIONS \
  -DSQLITE_ENABLE_DBSTAT_VTAB -DSQLITE_ENABLE_DBPAGE_VTAB shell.c sqlite3.c -o sqlite3
# Keep the one it replaces
if [ -f "$OUT" ]; then mkdir -p "$ROOT/vendor/old"; mv -n "$OUT" "$ROOT/vendor/old/sqlite3-$(date +%Y%m%d-%H%M%S)"; fi
install -m 755 "$T/src/sqlite3" "$OUT"
file "$OUT"; "$OUT" :memory: "select sqlite_version(), 'ab' regexp 'a.', json_pretty('[1]')"
