# Neon terminal helpers for start.sh. Colours are off when output is not a terminal.
if [ -t 1 ]; then
  N_CYAN=$'\033[38;2;0;240;255m'; N_PINK=$'\033[38;2;255;42;157m'; N_YELLOW=$'\033[38;2;252;238;10m'
  N_GREEN=$'\033[38;2;57;255;20m'; N_RED=$'\033[38;2;255;51;85m'; N_DIM=$'\033[38;2;143;122;184m'
  N_BOLD=$'\033[1m'; N_OFF=$'\033[0m'
else
  N_CYAN=""; N_PINK=""; N_YELLOW=""; N_GREEN=""; N_RED=""; N_DIM=""; N_BOLD=""; N_OFF=""
fi

# Reveal the logo line by line, fading from cyan to pink.
neon_logo() {
  [ -t 1 ] || return 0
  local n=0 line
  printf '\n'
  while IFS= read -r line; do
    printf '  \033[1;38;2;%d;%d;255m%s\033[0m\n' $((n * 50)) $((240 - n * 38)) "$line"
    n=$((n + 1))
    sleep 0.04
  done <<'LOGO'
█▀█ █▀█ █▀█ ▀█▀ ▄▀█ █▄▄ █   █▀▀
█▀▀ █▄█ █▀▄  █  █▀█ █▄█ █▄▄ ██▄
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━╸
LOGO
  printf '  %s// encrypted workspace, nothing left behind%s\n\n' "$N_DIM" "$N_OFF"
}

# Print each file name as it starts, not in large delayed blocks.
live() { if command -v stdbuf >/dev/null 2>&1; then stdbuf -oL "$@"; else "$@"; fi; }

# step LABEL COMMAND [ARGS...]: run with a live line: time, MB copied so far and the current file.
# COMMAND should print the files it handles (cp -v). The last lines are shown if it fails.
step() {
  local label="$1" log pid rc=0 n=0 start=$SECONDS bar before mb=0 file="" room
  local frames=('▰▱▱▱▱▱' '▰▰▱▱▱▱' '▰▰▰▱▱▱' '▱▰▰▰▱▱' '▱▱▰▰▰▱' '▱▱▱▰▰▰' '▱▱▱▱▰▰' '▱▱▱▱▱▰')
  shift
  if [ ! -t 1 ]; then "$@" >/dev/null; return; fi
  log="$R/tmp/step.log"
  before="$(du -sm "$R" 2>/dev/null | cut -f1)"
  room=$(($(tput cols 2>/dev/null || echo 80) - 54))
  [ "$room" -gt 0 ] || room=0
  "$@" >"$log" 2>&1 &
  pid=$!
  trap 'kill "$pid" 2>/dev/null; printf "\033[?25h\n"; fail "cancelled"' INT
  printf '\033[?25l'
  while kill -0 "$pid" 2>/dev/null; do
    bar="${frames[$((n % 8))]}"
    if [ $((n % 4)) -eq 0 ]; then
      mb="$(du -sm "$R" 2>/dev/null | cut -f1)"
      mb=$((${mb:-0} - ${before:-0}))
      [ "$mb" -ge 0 ] || mb=0
      file="$(tail -n 1 "$log" 2>/dev/null | tr -d "'")"
      file="${file##*/}"
    fi
    printf '\r\033[K  %s%s%s  %-24s %s%3ss %5s MB  %s%s' "$N_PINK" "$bar" "$N_OFF" "$label" "$N_DIM" "$((SECONDS - start))" "$mb" "${file:0:room}" "$N_OFF"
    n=$((n + 1))
    sleep 0.08
  done
  wait "$pid" || rc=$?
  trap - INT
  if [ "$rc" -eq 0 ]; then
    mb="$(du -sm "$R" 2>/dev/null | cut -f1)"
    mb=$((${mb:-0} - ${before:-0}))
    [ "$mb" -ge 0 ] || mb=0
    printf '\r\033[K  %s▰▰▰▰▰▰%s  %-24s %s%3ss %5s MB  %sok%s\n\033[?25h' "$N_CYAN" "$N_OFF" "$label" "$N_DIM" "$((SECONDS - start))" "$mb" "$N_GREEN" "$N_OFF"
  else
    printf '\r\033[K  %s▰▰▰▰▰▰  %s failed%s\n\033[?25h' "$N_RED" "$label" "$N_OFF"
    tail -n 5 "$log"
  fi
  return "$rc"
}
