#!/usr/bin/env bash
# What works on this PC. Changes nothing.
#   preflight.sh host   from the USB, before anything is loaded (start.sh --check)
#   preflight.sh full   from memory, once everything is loaded: also starts each tool once
# Exit code: 0 ready, 1 degraded (works, something is missing), 2 cannot run here.
set -uo pipefail
kind="${1:-host}"; USB="${PORTABLE_USB:?}"; R="${PORTABLE_RUNTIME:-}"
# shellcheck source=ui.sh
. "$USB/helpers/ui.sh"
worst=0; notes=()
row() { # NAME STATE VALUE [NOTE]
  local c="$N_GREEN"
  case "$2" in DEGRADED) c="$N_YELLOW"; [ "$worst" -ge 1 ] || worst=1 ;; FAILED) c="$N_RED"; worst=2 ;; esac
  printf '  %-15s %s%-9s%s %s\n' "$1" "$c" "$2" "$N_OFF" "$3"
  [ -z "${4:-}" ] || notes+=("$1: $4")
}
has() { command -v "$1" >/dev/null 2>&1; }
gb() { awk -v k="$1" 'BEGIN {printf "%.1f GB", k / 1048576}'; }

printf '\n  %sCOMPATIBILITY CHECK%s\n' "$N_CYAN$N_BOLD" "$N_OFF"
os="$(. /etc/os-release 2>/dev/null; printf '%s' "${PRETTY_NAME:-$(uname -s)}")"
if grep -qi microsoft /proc/version 2>/dev/null; then
  row "System" DEGRADED "$os in WSL" "security scans see this Linux system, not Windows itself"
else row "System" READY "$os"; fi
case "$(uname -s)/$(uname -m)" in
  Linux/x86_64) row "Processor" READY "x86_64" ;;
  *) row "Processor" FAILED "$(uname -s) $(uname -m)" "only Linux x86_64 tools are on this USB" ;;
esac
total="$(awk '/^MemTotal/ {print $2}' /proc/meminfo 2>/dev/null)"; free="$(awk '/^MemAvailable/ {print $2}' /proc/meminfo 2>/dev/null)"
if [ "$kind" = full ] || [ "${free:-0}" -ge 3000000 ]; then row "Memory" READY "$(gb "${free:-0}") free of $(gb "${total:-0}")"
else row "Memory" DEGRADED "$(gb "${free:-0}") free of $(gb "${total:-0}")" "about 3 GB must be free to run from memory; otherwise it asks before using this PC's disk"; fi

missing=""
for c in cp tar gzip awk sed grep find stat cksum mktemp df tail; do has "$c" || missing="$missing $c"; done
if [ -n "$missing" ]; then row "Base commands" FAILED "missing:$missing" "install them with the package manager of this PC"
else
  for c in setsid timeout flock pgrep sha256sum ip ss lsblk; do has "$c" || missing="$missing $c"; done
  if [ -n "$missing" ]; then row "Base commands" DEGRADED "missing:$missing" "live progress, cleanup of stray programs or some scans will be limited"; else row "Base commands" READY ""; fi
fi
if has zsh || [ -x "$R/bin/zsh" ]; then row "Shell" READY "zsh"; else row "Shell" DEGRADED "bash" "no zsh on this PC, so no IRIS autocomplete"; fi
if awk '$2 == "00000000" && $8 == "00000000" {ok = 1} END {exit !ok}' /proc/net/route 2>/dev/null; then row "Network" READY "connected"; else row "Network" READY "none, offline mode"; fi
if [ -w "$USB/auth" ]; then row "USB" READY "$(df -Ph "$USB" | awk 'NR == 2 {print $4}') free"; else row "USB" DEGRADED "read-only" "nothing can be saved to it"; fi

if [ "$kind" = full ]; then
  dir="$(mktemp -d "$R/tmp/preflight.XXXXXX")"
  try() { # NAME COMMAND...: does the tool start here?
    local name="$1"; shift
    # setsid: no controlling terminal, so a tool that touches the tty (iris) is not stopped by
    # SIGTTOU. timeout -k: a stopped or stuck child is killed, so the wait below always returns.
    if HOME="$dir" XDG_CONFIG_HOME="$dir" XDG_DATA_HOME="$dir" XDG_STATE_HOME="$dir" XDG_CACHE_HOME="$dir" setsid timeout -k 2 20 "$@" >"$dir/$name.out" 2>&1 </dev/null; then echo READY > "$dir/$name.state"; else echo FAILED > "$dir/$name.state"; fi
  }
  try Neovim "$R/nvim/bin/nvim" --version & try OpenCode "$R/bin/opencode" --version & try IRIS "$R/bin/iris" version &
  try tmux "$R/bin/tmux" -V & try sqlite3 "$R/bin/sqlite3" -version & try age "$R/bin/age" --version & try gitleaks "$R/bin/gitleaks" version &
  try osquery "$R/bin/osqueryi" --version & try trivy "$R/bin/trivy" --version & try ClamAV "$R/bin/clamscan" --version & try nmap "$R/bin/nmap" --version & try git git --version &
  wait
  for t in tmux age sqlite3; do [ "$(cat "$dir/$t.state")" = READY ] || row "$t" FAILED "does not start here" "PORTABLE cannot run without it"; done
  for t in Neovim OpenCode IRIS; do
    if [ "$(cat "$dir/$t.state")" = READY ]; then row "$t" READY "$(grep -m1 -oE '[0-9]+\.[0-9]+(\.[0-9]+)?' "$dir/$t.out" | head -n 1)"; else row "$t" DEGRADED "does not start here"; fi
  done
  bad=""; for t in gitleaks osquery trivy ClamAV nmap git; do [ "$(cat "$dir/$t.state")" = READY ] || bad="$bad $t"; done
  if [ -z "$bad" ]; then row "Scanners" READY "all start"; else row "Scanners" DEGRADED "do not start:$bad" "those scans will end as partial or skipped"; fi
  rm -rf "${dir:?}"
fi
case "$worst" in 0) printf '\n  Environment: %sREADY%s\n' "$N_GREEN$N_BOLD" "$N_OFF" ;; 1) printf '\n  Environment: %sDEGRADED%s, it works with limits\n' "$N_YELLOW$N_BOLD" "$N_OFF" ;; *) printf '\n  Environment: %sFAILED%s\n' "$N_RED$N_BOLD" "$N_OFF" ;; esac
for n in ${notes[@]+"${notes[@]}"}; do printf '    %s%s%s\n' "$N_DIM" "$n" "$N_OFF"; done
exit "$worst"
