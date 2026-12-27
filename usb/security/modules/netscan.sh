#!/usr/bin/env bash
# Module: open ports of other devices. Only through "supercheck netscan TARGET", which asks the user
# to confirm that they may scan that target.
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/lib.sh"
target="${1:-}"
[ -n "$target" ] && [ "${SC_AUTHORIZED:-}" = "$target" ] || sc_none "not confirmed; use: supercheck netscan TARGET"
sc_have nmap || sc_none "nmap is missing"

out="$SC_RUNTIME/tmp/sc_netscan_$$.txt"
sc_timeout 300 nmap -sT -T4 -n --top-ports 100 --open -oG "$out" -- "$target" >/dev/null 2>&1
rc=$?
[ "$rc" -eq 0 ] || [ "$rc" -eq 124 ] || sc_gap "nmap failed (exit $rc)"
hosts=0
while IFS= read -r line; do
  ip="$(printf '%s' "$line" | awk '{print $2}')"
  ports="$(printf '%s' "$line" | grep -oE '[0-9]+/open/tcp//[^/]*' | sed -E 's#/open/tcp//#/#' | paste -sd ' ')"
  hosts=$((hosts + 1))
  echo "  $ip: $ports"
  sc_add info "Open ports on $ip" "$ports"
done < <(grep 'Ports: ' "$out" 2>/dev/null)
sc_inv "scanned $target" "$hosts devices with open ports, confirmed by the user $(date -u +%FT%TZ)"
echo "  $hosts devices with open ports (100 most common ports checked)"
rm -f "$out"
[ "$rc" -eq 0 ] || [ "$rc" -eq 124 ]
