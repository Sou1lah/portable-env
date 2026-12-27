#!/usr/bin/env bash
# Build portable-menu: a static binary of the hub menu, so it runs on any Linux x86_64 PC.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="${HUB_SRC:-$ROOT/menu}"
OUT="$ROOT/vendor/bin/linux-x86_64/portable-menu"
podman run --rm --security-opt label=disable -v "$SRC:/src" -w /src -e CARGO_TARGET_DIR=/src/target/static \
  docker.io/library/rust:alpine sh -c 'apk add -q musl-dev && cargo build --release --locked'
install -m 755 "$SRC/target/static/release/hub" "$OUT"
file "$OUT"
