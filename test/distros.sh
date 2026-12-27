#!/usr/bin/env bash
# The compatibility check and the quality tests on other Linux systems, in containers without network.
# A container shares this PC's kernel and has no desktop, so this does not replace a real PC.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
L="$(mktemp -d)"; trap 'rm -rf "${L:?}"' EXIT
systems=("$@"); [ "$#" -gt 0 ] || systems=(debian:12-slim ubuntu:24.04 archlinux:latest)
for i in "${systems[@]}"; do
  podman run --rm --network none --security-opt label=disable -v "$ROOT:/p:ro" "docker.io/library/$i" bash -c '
    ln -s /p/vendor/bin/linux-x86_64 /tmp/b
    for f in /tmp/b/*; do [ -f "$f" ] && ldd "$f" 2>&1 | grep "not found"; done
    PORTABLE_USB=/p/usb bash /p/usb/helpers/preflight.sh host; c=$?
    [ "$c" -lt 2 ] || { echo "FAIL: preflight says it cannot run here"; exit 1; }
    bash /p/test/quality.sh' > "$L/${i%%:*}" 2>&1 &
done
wait
bad=0
for i in "${systems[@]}"; do
  f="$L/${i%%:*}"
  if tail -n 1 "$f" | grep -qx 'All good.' && ! grep -q 'not found' "$f"; then echo "ok: $i ($(grep -c '^ok' "$f") checks)"; grep -E 'DEGRADED' "$f"
  else bad=1; echo "FAIL: $i"; grep -vE '^ok' "$f" | head -n 40; fi
done
[ "$bad" = 0 ] && echo "All good."
exit "$bad"
