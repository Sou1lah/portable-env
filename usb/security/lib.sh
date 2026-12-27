#!/usr/bin/env bash
# Shared helpers for supercheck and its modules.
# Modules source this file and call sc_add / sc_inv.

hash_str() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum | awk '{print $1}'
  elif command -v shasum >/dev/null 2>&1; then shasum -a 256 | awk '{print $1}'
  elif command -v openssl >/dev/null 2>&1; then openssl dgst -sha256 | awk '{print $NF}'
  else cksum | awk '{printf "%08x%08x", $1, $2}'
  fi
}

_clean_field() { printf '%s' "$1" | tr '\t\n\r' '   ' | cut -c1-900; }

sc_add() {
  local sev="$1" title="$2" detail="${3:-}"
  printf '%s\t%s\t%s\n' "$(_clean_field "$sev")" "$(_clean_field "$title")" "$(_clean_field "$detail")" >> "${SC_FINDINGS:?SC_FINDINGS not set}"
}

sc_inv() {
  local key="$1" value="$2"
  printf '%s\t%s\n' "$(_clean_field "$key")" "$(_clean_field "$value")" >> "${SC_INVENTORY:?SC_INVENTORY not set}"
}

sc_have() { command -v "$1" >/dev/null 2>&1; }

# The user's real home folder. HOME itself points into the portable session.
SC_HOME="$(cd "${SC_RUNTIME:-/nonexistent}/home/host" 2>/dev/null && pwd -P)"

# Folders that are huge and hold little of the user's own data.
SC_BULKY=(node_modules .cache .cargo .rustup .npm .gradle .var .steam .venv site-packages target .Trash Trash go snap Android VMs Games library postgres .vscode .cursor .antigravity .gemini .dotnet .pub-cache)

# sc_fix PATH MODE WHY: a permission the protection center may offer to tighten. Changes nothing itself.
sc_fix() { printf '%s\t%s\t%s\n' "$1" "$2" "$3" >> "${SC_FIXES:?SC_FIXES not set}"; }

# sc_action ID: a prepared change the protection center may offer (see action() in supercheck).
sc_action() { printf '%s\t-\t-\n' "action:$1" >> "${SC_FIXES:?SC_FIXES not set}"; }

# True when group or others have any access to PATH itself.
sc_loose() { [ ! -L "$1" ] && [ $((0$(stat -c %a "$1" 2>/dev/null || echo 0) & 077)) -ne 0 ]; }

# True when other users can really read PATH: it is readable and every folder above it is open.
sc_exposed() {
  local p="$1" m need
  m="$(stat -Lc %a "$p" 2>/dev/null)" || return 1
  if [ -d "$p" ]; then need=5; else need=4; fi
  [ $((0$m & need)) -eq "$need" ] || return 1
  while [ "$p" != / ] && [ "$p" != . ]; do
    p="$(dirname "$p")"
    m="$(stat -Lc %a "$p" 2>/dev/null)" || return 1
    [ $((0$m & 1)) -eq 1 ] || return 1
  done
}

# yes, no or unknown: is the disk that holds the home folder encrypted?
sc_disk_encrypted() {
  local dev
  dev="$(df --output=source "$SC_HOME" 2>/dev/null | tail -n 1)"
  case "$dev" in /dev/*) ;; *) echo unknown; return ;; esac
  if lsblk -sno TYPE "$dev" 2>/dev/null | grep -q crypt; then echo yes; else echo no; fi
}

# sc_gap WHY: something was not checked, so this scan is partial and never counts as completed.
sc_gap() { _clean_field "$1" >> "${SC_GAPS:?SC_GAPS not set}"; echo >> "$SC_GAPS"; }

# sc_skip PREFIX [WHY]: this tool did not run, so its older findings (titles starting with PREFIX) stay
# open. Give WHY unless it was left out on purpose, such as the online tools in offline mode.
sc_skip() {
  printf '%s\n' "$1" >> "${SC_SKIPPED:?SC_SKIPPED not set}"
  [ -z "${2:-}" ] || sc_gap "$2"
}

# sc_none WHY: the scan could not run at all. Ends the module with status "skipped".
sc_none() { sc_skip "" "$1"; echo "  Skipped: $1"; exit 3; }

# sc_unreadable PATH...: files this user may not open make the scan partial.
sc_unreadable() {
  local d prune=() list n
  for d in "${SC_BULKY[@]}"; do prune+=(-name "$d" -o); done
  list="$(SC_LABEL="unreadable files" sc_timeout 20 find "$@" -xdev -mindepth 1 \( "${prune[@]}" -false \) -prune -o \( -type f -o -type d \) ! -readable -prune -print 2>/dev/null)"
  n="$(printf '%s' "$list" | grep -c .)"
  [ "$n" = 0 ] || sc_gap "$n files or folders could not be read, such as $(printf '%s\n' "$list" | head -n 1)"
}

# Filter: masks passwords and keys. Everything passes through it before it is stored.
sc_redact() {
  sed -E -e 's#(://[^/@:[:space:]]*:)[^@/[:space:]]+@#\1***@#g' \
    -e 's/(gh[pousr]_|github_pat_|glpat-|npm_|hf_|sk-|[rs]k_live_|xox[abeprs]-|AKIA|ASIA|AIza)[A-Za-z0-9_-]{8,}/\1***/g' \
    -e 's/eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_.-]+/eyJ***/g' \
    -e 's/(bearer )[A-Za-z0-9._~+/=-]{8,}/\1***/Ig' \
    -e "s/((password|passwd|pwd|token|secret|api[_-]?key)[\"']?[[:space:]]*[=:][[:space:]]*[\"']?|--(password|token|secret|api-key)[= ])[^[:space:]\"',;]{4,}/\\1***/Ig"
}

# online or offline, as chosen in start.sh and changed with the netmode command.
sc_netmode() { cat "$SC_RUNTIME/netmode" 2>/dev/null || echo offline; }

# What a running tool (session leader $1) is doing: the newest line of $SC_FEED matching $SC_FEED_RE,
# or the newest file it has open.
sc_activity() {
  local p f hit=""
  if [ -n "${SC_FEED:-}" ]; then
    grep -E "${SC_FEED_RE:-.}" "$SC_FEED" 2>/dev/null | tail -n 1 | sed -E "s/^.*(${SC_FEED_RE:-.})//"
    return
  fi
  for p in $(pgrep -s "$1" 2>/dev/null); do
    for f in /proc/"$p"/fd/*; do
      f="$(readlink "$f" 2>/dev/null)" || continue
      case "$f" in "$SC_RUNTIME"/*|"$SC_DB_DIR"/*|/dev/*|/proc/*|/sys/*|/*' (deleted)') ;; /*) hit="$f" ;; esac
    done
  done
  printf '%s' "$hit"
}

# Processor time and MB read so far by a running tool. Proof of work even when it prints nothing.
sc_work() {
  local p
  for p in $(pgrep -s "$1" 2>/dev/null); do cat "/proc/$p/io" 2>/dev/null; sed 's/.*) /stat /' "/proc/$p/stat" 2>/dev/null; done |
    awk '/^rchar/ {n += $2} /^stat/ {c += $13 + $14 + $15 + $16} END {printf "%ds CPU, %d MB read", c / 100, n / 1048576}'
}

# A tool that ran out of time leaves a gap, and nothing may be called fixed. SC_SOFT=1: only a detail, ignore.
_sc_timed_out() {
  case "$1" in 124|137) [ -n "${SC_SOFT:-}" ] || sc_skip "" "$2 was stopped after $3s" ;; esac
}

# Run a command with a time limit. On a terminal it shows the command, a scrolling list of what the
# tool is working on, and a status line with the time and the MB read, so a scan never looks frozen.
sc_timeout() {
  local secs="$1" pid rc=0 start=$SECONDS name n=0 cols room now="" last="" work="starting"; shift
  name="${SC_LABEL:-${1##*/}}"
  [ "$name" != sh ] || name="$(basename "${2:-sh}")"
  if ! { : >/dev/tty; } 2>/dev/null; then
    if command -v timeout >/dev/null 2>&1; then timeout -k 5 "$secs" "$@" || rc=$?; else "$@" || rc=$?; fi
    _sc_timed_out "$rc" "$name" "$secs"
    return "$rc"
  fi
  local frames=('▰▱▱▱▱' '▰▰▱▱▱' '▰▰▰▱▱' '▱▰▰▰▱' '▱▱▰▰▰' '▱▱▱▰▰' '▱▱▱▱▰')
  cols="$( { stty size </dev/tty; } 2>/dev/null | cut -d' ' -f2)"
  [ "${cols:-0}" -gt 20 ] || cols=80
  room=$((cols - 6))
  now="$*"
  printf '\r\033[K  \033[38;2;0;240;255m$ %s\033[0m\n' "${now:0:room}" >/dev/tty
  now=""
  # Own session: a tool that touches the terminal (lynis does) would otherwise be stopped forever.
  local run=()
  if command -v setsid >/dev/null 2>&1; then run=(setsid); fi
  if command -v timeout >/dev/null 2>&1; then run+=(timeout -k 5 "$secs"); fi
  "${run[@]}" "$@" </dev/null &
  pid=$!
  trap 'kill "$pid" 2>/dev/null; printf "\r\033[K" >/dev/tty; exit 130' INT TERM HUP
  while kill -0 "$pid" 2>/dev/null; do
    if [ $((n % 3)) -eq 2 ]; then
      now="$(sc_activity "$pid" | tr -d '[:cntrl:]')"
      now="${now/#"${PORTABLE_HOST_HOME:-/nonexistent}"/\~}"
      if [ -n "$now" ] && [ "$now" != "$last" ]; then
        printf '\r\033[K    \033[2m%s\033[0m\n' "${now:0:room}" >/dev/tty
        last="$now"
      fi
      work="$(sc_work "$pid")"
    fi
    if [ $((SECONDS - start)) -ge 1 ]; then
      printf '\r\033[K  \033[38;2;255;42;157m%s\033[0m %s  %ss of max %ss, %s' "${frames[$((n % 7))]}" "$name" "$((SECONDS - start))" "$secs" "$work" >/dev/tty
    fi
    n=$((n + 1))
    sleep 0.2
  done
  wait "$pid" || rc=$?
  trap - INT TERM HUP
  printf '\r\033[K' >/dev/tty
  _sc_timed_out "$rc" "$name" "$secs"
  return "$rc"
}
