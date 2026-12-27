#!/usr/bin/env bash
# Welcome banner for the portable environment.
R="${PORTABLE_RUNTIME:-}"
NAME="$(getent passwd "$(id -u)" 2>/dev/null | cut -d: -f5 | cut -d' ' -f1)"
[ -n "$NAME" ] || NAME="${USER:-${LOGNAME:-there}}"
NAME_UP="$(printf '%s' "$NAME" | tr '[:lower:]' '[:upper:]')"
OS_NAME="$(. /etc/os-release 2>/dev/null && printf '%s' "${PRETTY_NAME:-Linux}")"
[ -n "$OS_NAME" ] || OS_NAME="$(uname -s)"
ARCH="$(uname -m)"
MODE="${PORTABLE_MODE:-ram}"
if [ "$MODE" = "ram" ]; then MODE_TXT="ephemeral (RAM tmpfs)"; else MODE_TXT="ephemeral (cache fallback)"; fi
NVIM_V="$("$R/bin/nvim" --version 2>/dev/null | head -n1 | awk '{print $1" "$2}')"
[ -n "$NVIM_V" ] || NVIM_V="nvim"
[ -t 1 ] || exit 0
. "$(dirname "${BASH_SOURCE[0]}")/ui.sh"

# row TEXT [COLOR]: padded before colouring, so the right border lines up.
row() { printf '%s┃%s %s%-59s%s%s┃%s\n' "$N_PINK" "$N_OFF" "${2:-}" "$1" "$N_OFF" "$N_PINK" "$N_OFF"; }
field() { printf '%s┃%s %s%-13s%s%-46.46s%s┃%s\n' "$N_PINK" "$N_OFF" "$N_CYAN" "$1" "$N_OFF" "$2" "$N_PINK" "$N_OFF"; }
bar="$(printf '━%.0s' {1..60})"

printf '\n%s┏%s┓%s\n' "$N_PINK" "$bar" "$N_OFF"
row "HELLO, $NAME_UP" "$N_BOLD$N_YELLOW"
row "your portable workspace is online" "$N_DIM"
row ""
field HOST "$OS_NAME, $ARCH"
field EDITOR "$NVIM_V, blink.cmp, Copilot"
field RUNTIME "$MODE_TXT, encrypted vault"
row ""
row "F12 menu   help   tools   supercheck   sync   wipe" "$N_GREEN"
printf '%s┗%s┛%s\n\n' "$N_PINK" "$bar" "$N_OFF"
