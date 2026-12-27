#!/usr/bin/env bash
# Module: network exposure of this PC. Reads local state only and sends nothing.
# Scanning other devices is a separate, confirmed command: supercheck netscan TARGET
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/lib.sh"

have() { command -v "$1" >/dev/null 2>&1; }

# Interfaces
if have ip; then
  ifaces="$(ip -br addr 2>/dev/null)"
  gw="$(ip route 2>/dev/null | awk '/^default/ {print $3; exit}')"
elif have ifconfig; then
  ifaces="$(ifconfig 2>/dev/null | grep -E '^[a-z0-9]+:' | tr '\n' '; ')"
  gw="$(netstat -rn 2>/dev/null | awk '/^default|^0\.0\.0\.0/ {print $2; exit}')"
else
  ifaces="unknown"; gw=""
fi
sc_inv "interfaces" "$(printf '%s' "$ifaces" | tr '\n' ';' | cut -c1-800)"
sc_inv "default_gateway" "${gw:-none}"

vpn="$(ip -br link 2>/dev/null | awk '$1 ~ /^(tun|tap|wg|tailscale|zt|proton|nordlynx)/ {print $1}' | paste -sd ' ')"
sc_inv "vpn_interfaces" "${vpn:-none}"

# DNS
if [ -r /etc/resolv.conf ]; then
  dns="$(awk '/^nameserver/ {printf "%s ", $2}' /etc/resolv.conf)"
  sc_inv "dns_servers" "${dns:-none}"
fi

# Listening sockets
listen_out=""
if have ss; then
  listen_out="$(ss -tulpn 2>/dev/null)"
elif have netstat; then
  listen_out="$(netstat -tulpn 2>/dev/null)"
else
  sc_skip "" "ss is missing, so open ports were not checked"
fi
if [ -n "$listen_out" ]; then
  listen_lines="$(printf '%s\n' "$listen_out" | awk 'NR>1 {print $0}' | sed 's/  */ /g' | cut -c1-160)"
  nlisten="$(printf '%s\n' "$listen_lines" | grep -c . || true)"
  sc_inv "listening_sockets_count" "$nlisten"
  sc_inv "listening_sockets" "$(printf '%s' "$listen_lines" | tr '\n' ';' | cut -c1-900)"

  if [ "$(id -u)" != 0 ] && printf '%s\n' "$listen_lines" | grep -qv 'users:('; then
    sc_gap "needs root: the program behind some open ports"
  fi

  # Exposed sockets (not loopback/localhost-only) on risky ports
  exposed=""
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    addr="$(printf '%s' "$line" | awk '{print $5}')"
    case "$addr" in
      127.0.0.1:*|\[::1\]:*|*127.0.0.53*|::1:*) continue ;;
    esac
    port="${addr##*:}"
    case "$port" in
      23|21|25|110|135|139|445|1433|3389|5900|512|513|514)
        exposed="${exposed}${port} "
        sc_add "high" "Risky service listening on port $port" "$line"
        ;;
    esac
  done <<< "$listen_lines"
  # Everything else other devices could reach, unless the firewall stops it
  while read -r proto _ _ _ addr _ proc; do
    case "$proto $addr" in tcp\ 127.*|tcp\ \[::1\]*|udp*) continue ;; tcp*) ;; *) continue ;; esac
    prog="$(printf '%s' "$proc" | sed -nE 's/.*\(\("([^"]+)".*/\1/p')"
    port="${addr##*:}"
    case "$port" in
      22) what="SSH remote login"; sc_action ssh-off ;; 3389|5900|5901|5938|7070) what="remote desktop" ;;
      3000|3001|4200|5000|5173|8000|8080|8888) what="development server" ;;
      2375|3306|5432|6379|9200|27017) what="database or Docker" ;; *) what="service" ;;
    esac
    sc_add low "Port $port open to the network${prog:+: $prog}" "$what on $addr. The firewall may still block it. Fix: stop it if unused, or make it listen on 127.0.0.1."
  done <<< "$listen_lines"
  # one informational finding summarising listeners
  sc_add "info" "Listening sockets snapshot" "$(printf '%s' "$listen_lines" | tr '\n' ';' | cut -c1-600)"
fi

printf '  Gateway  : %s\n' "${gw:-none}"
printf '  DNS      : %s\n' "${dns:-none}"
