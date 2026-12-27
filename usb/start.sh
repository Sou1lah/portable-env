#!/usr/bin/env bash
# portable-env launcher: ephemeral workspace on any Linux x86_64 PC
set -euo pipefail
{ # Read to the end before running, so unplugging the USB cannot cut the script in half.

USB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ORIG_HOME="${PORTABLE_HOST_HOME:-$HOME}"
UID_NUM="$(id -u)"

case "$(uname -s)/$(uname -m)" in
  Linux/x86_64)  PLAT="linux-x86_64" ;;
  Darwin/arm64)  PLAT="darwin-arm64" ;;
  Darwin/x86_64) PLAT="darwin-x86_64" ;;
  *) echo "Unsupported platform: $(uname -s)/$(uname -m)"; exit 1 ;;
esac

BIN_SRC="$USB_DIR/bin/$PLAT"
if [ ! -d "$BIN_SRC" ]; then
  echo "No binaries bundled for $PLAT ($BIN_SRC missing)."
  exit 1
fi

# This session gets its own tmux server, even when started from inside another tmux.
unset TMUX TMUX_PANE
export TERMINFO_DIRS="$ORIG_HOME/.terminfo:/etc/terminfo:/lib/terminfo:/usr/share/terminfo"
if command -v infocmp >/dev/null 2>&1 && ! infocmp "${TERM:-dumb}" >/dev/null 2>&1; then export TERM=xterm-256color; fi

# Wipes everything once the session ends or the USB is unplugged, even if this terminal is closed.
watcher() {
  local run=(setsid); command -v setsid >/dev/null 2>&1 || run=(nohup)
  PORTABLE_RUNTIME="$R" PORTABLE_USB="$USB_DIR" "${run[@]}" bash "$R/helpers/watch.sh" </dev/null >/dev/null 2>&1 8<&- &
}

# Show the session until the user leaves it. Runs from memory, so it never keeps the USB busy.
attach() {
  export R USB_DIR
  export -n PORTABLE_RUNTIME 2>/dev/null || true  # cleanup.sh ends every process that carries it
  exec 8<&-
  exec bash -c '
    cd /
    "$R/bin/tmux" -u -S "$R/tmux.sock" attach-session -t "=hub" ";" select-window -t "=hub:menu"
    if "$R/bin/tmux" -S "$R/tmux.sock" has-session -t "=hub" 2>/dev/null; then
      printf "\n  Session still running and UNLOCKED in memory.\n"
      printf "  Come back, no passphrase:  %s\n" "$USB_DIR/start.sh"
      printf "  Wipe it:                   %s --wipe   (or unplug the USB)\n\n" "$USB_DIR/start.sh"
    else
      for _ in $(seq 100); do [ -d "$R" ] || break; sleep 0.2; done
      if [ -d "$R" ]; then echo "  Warning: some files are left in $R"; else echo "  Session wiped from this PC."; fi
    fi'
}

if [ "${1:-}" = "--check" ]; then PORTABLE_USB="$USB_DIR" bash "$USB_DIR/helpers/preflight.sh" host || exit $?; exit 0; fi

# --online or --offline picks the mode without asking
NETMODE=""
case "${1:-}" in --online|--offline) NETMODE="${1#--}"; shift ;; esac

RID="$(printf '%s' "$USB_DIR" | cksum | awk '{print $1}')"

# One launch at a time. The lock is on this file itself, so nothing is written, and it ends with the process.
exec 8< "$USB_DIR/start.sh"
if command -v flock >/dev/null 2>&1 && ! flock -n 8; then
  echo "PORTABLE is already being started from this USB in another terminal." >&2
  exit 1
fi
# Is process $1 still the one that wrote its number down? Numbers are reused.
alive() { [ -n "$1" ] && kill -0 "$1" 2>/dev/null && tr '\0' ' ' < "/proc/$1/cmdline" 2>/dev/null | grep -qE 'start\.sh|watch\.sh|cleanup\.sh'; }

# Rejoin a session that is still open instead of loading and unlocking again
for R in "/run/user/$UID_NUM/portable-$RID" "/dev/shm/portable-$RID" "$ORIG_HOME/.cache/portable-env-$RID"; do
  if [ -S "$R/tmux.sock" ] && "$R/bin/tmux" -S "$R/tmux.sock" has-session -t '=hub' 2>/dev/null; then
    case "${1:-}" in
      --wipe) exec "$R/bin/tmux" -S "$R/tmux.sock" kill-server ;;
      --exec) echo "A session is open. Run the command inside it, or wipe it first: $0 --wipe" >&2; exit 1 ;;
      *)
        # Without its watcher the session would survive unplugging the USB
        alive "$(cat "$R/watcher.pid" 2>/dev/null)" || watcher
        if [ -n "$NETMODE" ]; then PATH="$R/bin:$R/nvim/bin:$R/data/nvim/mason/bin:$R/helpers:$PATH" PORTABLE_RUNTIME="$R" bash "$R/helpers/netmode" "$NETMODE" || true; fi
        attach ;;
    esac
  fi
  for f in launch.pid watcher.pid; do
    if [ -f "$R/$f" ] && alive "$(cat "$R/$f")"; then
      echo "This USB is already in use in another terminal. Close it there first." >&2
      exit 1
    fi
  done
done
if [ "${1:-}" = "--wipe" ]; then echo "No session is open."; exit 0; fi

MODE="ram"
R=""
RAM_BASE=""
NEED_RAM_KB=2500000
if [ "$(uname -s)" = "Linux" ]; then
  AVAIL_KB="$(awk '/MemAvailable/ {print $2; exit}' /proc/meminfo 2>/dev/null || echo 0)"
  if [ "${AVAIL_KB:-0}" -ge 3000000 ]; then
    for cand in "/run/user/$UID_NUM" /dev/shm; do
      [ -d "$cand" ] && [ -w "$cand" ] || continue
      cand_avail="$(df -Pk "$cand" 2>/dev/null | awk 'NR==2 {print $4}')"
      if [ "${cand_avail:-0}" -ge "$NEED_RAM_KB" ]; then RAM_BASE="$cand"; break; fi
    done
  fi
fi
if [ -n "$RAM_BASE" ]; then MODE="ram"; else
  MODE="disk"
  mkdir -p "$ORIG_HOME/.cache"
  if [ "$(df -Pk "$ORIG_HOME/.cache" | awk 'NR==2 {print $4}')" -lt "$NEED_RAM_KB" ]; then
    echo "Not enough room: PORTABLE needs about 3 GB of free memory, or 2.5 GB on this PC's disk. Close some programs and try again." >&2
    exit 1
  fi
  echo "  Not enough free memory to run from RAM ($((AVAIL_KB / 1024)) MB free, about 3000 needed)."
  echo "  It can use this PC's disk instead. Your unlocked data would then be written there. It is deleted"
  echo "  at the end, but deleted files can sometimes be recovered. Closing programs first is safer."
  REPLY=n
  if [ "${PORTABLE_ALLOW_DISK:-}" = 1 ]; then REPLY=y; elif [ -t 0 ]; then printf '  Use the disk? [y/N] '; read -r REPLY || REPLY=n; fi
  case "$REPLY" in y|Y) ;; *) echo "  Stopped. Nothing was written."; exit 1 ;; esac
fi

if [ "$MODE" = "ram" ]; then R="$RAM_BASE/portable-$RID"; else R="$ORIG_HOME/.cache/portable-env-$RID"; fi

# startup sweep: remove leftovers of previous interrupted sessions for this USB
# (this USB's folders only, wherever that session ran; no session is alive at this point)
for d in "/run/user/$UID_NUM/portable-$RID" "/dev/shm/portable-$RID" "$ORIG_HOME/.cache/portable-env-$RID"; do
  if [ -L "$d" ] || { [ -e "$d" ] && [ ! -O "$d" ]; }; then echo "$d belongs to someone else. Stopped." >&2; exit 1; fi
  [ -e "$d" ] || continue
  echo "  The last session did not end properly. Removing what it left in $d"
  if command -v shred >/dev/null 2>&1; then find "$d/private" -type f -exec shred -u {} + 2>/dev/null || true; fi
  find "$d" -type d ! -perm -u+w -exec chmod u+w {} + 2>/dev/null || true
  rm -rf "${d:?}" || { echo "Could not remove $d. Stopped." >&2; exit 1; }
done

# Until the session runs by itself, leaving for any reason (Ctrl-C, closed terminal, error) removes it.
LOADING=1
undo_load() { [ "$LOADING" = 0 ] || rm -rf "${R:?}" 2>/dev/null || true; }
trap undo_load EXIT
trap 'exit 130' INT TERM HUP

fail() {
  echo "portable-env: $*" >&2
  rm -rf "$R" 2>/dev/null || true
  exit 1
}

VAULT="$USB_DIR/auth/vault.age"
FRESH=0
if [ ! -f "$VAULT" ]; then
  if compgen -G "$USB_DIR/auth/*.age*" >/dev/null; then
    echo "Your vault file is missing, but other saved files are still there:" >&2
    ls "$USB_DIR/auth" >&2
    fail "not creating a new vault over them. Rename vault.age.previous to vault.age to go back to the save before."
  fi
  echo "First launch: setting up the encrypted vault."
  mkdir -p "$R"; chmod 700 "$R"
  bash "$USB_DIR/setup-vault.sh" "$R/private" || fail "vault setup failed"
  FRESH=1
fi

# shellcheck source=helpers/ui.sh
. "$USB_DIR/helpers/ui.sh"
neon_logo

if [ -z "$NETMODE" ]; then
  NETMODE=offline
  if PORTABLE_RUNTIME="$R" bash "$USB_DIR/helpers/netmode" connected; then NETMODE=online; fi
  if [ -t 0 ] && [ "${1:-}" != "--exec" ]; then
    echo "  ${N_CYAN}1${N_OFF} Online    everything: OpenCode, online vulnerability lookup, database downloads"
    echo "  ${N_CYAN}2${N_OFF} Offline   editor, files, git and every scan, using the databases on the USB"
    while :; do
      printf '  Choose a mode, you can switch later from the menu [Enter: %s] ' "$NETMODE"
      read -r REPLY || REPLY=""
      case "$REPLY" in "") break ;; 1) NETMODE=online; break ;; 2) NETMODE=offline; break ;; esac
      echo "  Type 1 or 2, or only Enter. Your passphrase is asked after this."
    done
    echo
  fi
fi

mkdir -p "$R"/{bin,config,zsh,data,state,cache,home,tmp,private,helpers,docs,run,security}
echo "$$" > "$R/launch.pid"
echo "$NETMODE" > "$R/netmode"
chmod 700 "$R" "$R/private" "$R/tmp" "$R/run"
mkdir -p "$R/home"
ln -sfn "$ORIG_HOME" "$R/home/host"

# Hydrate configs and helpers (plain files; exFAT loses permissions, fixed here)
load_config() {
  live cp -Rv "$USB_DIR/config/xdg/." "$R/config/"
  live cp -Rv "$USB_DIR/config/zsh/." "$R/zsh/"
  if [ -f "$USB_DIR/README.md" ]; then cp "$USB_DIR/README.md" "$R/docs/README.md"; fi
  live cp -Rv "$USB_DIR/helpers/." "$R/helpers/"
  chmod +x "$R/helpers/"*.sh "$R/helpers/supercheck" "$R/helpers/netmode" 2>/dev/null || true
}

load_security() {
  [ -d "$USB_DIR/security" ] || return 0
  local item
  for item in "$USB_DIR/security/"*; do
    # Scanner databases are several GB; supercheck reads them from the USB.
    [ "${item##*/}" = databases ] || live cp -Rv "$item" "$R/security/" || return 1
  done
  chmod +x "$R/security/supercheck" "$R/security/modules/"*.sh 2>/dev/null || true
  if [ -d "$R/security/lynis" ]; then
    find "$R/security/lynis" -type f -exec chmod 644 {} + 2>/dev/null || true
    chmod 755 "$R/security/lynis/lynis" 2>/dev/null || true
  fi
}

load_tools() {
  live cp -Rv "$BIN_SRC/." "$R/bin/" || return 1
  find "$R/bin" -type f -exec chmod +x {} + 2>/dev/null || true
}

# nvim, its plugins and LSPs
load_editor() {
  [ ! -f "$USB_DIR/runtime/env-runtime.tar.gz" ] || live tar -xzvf "$USB_DIR/runtime/env-runtime.tar.gz" -C "$R"
}

echo "  ${N_DIM}copying the workspace from the USB into $([ "$MODE" = ram ] && echo RAM || echo "$R")${N_OFF}"
step "Loading config" load_config || fail "could not copy the config"
step "Loading security kit" load_security || fail "could not copy the security kit"
step "Loading tools" load_tools || fail "could not copy the tools"
step "Loading editor" load_editor || fail "could not unpack the editor"

bad="$(bash "$R/helpers/verify.sh" "$R" "$USB_DIR/manifest.sha256")" && rc=0 || rc=$?
case "$rc" in
  0) echo "  ${N_CYAN}▰▰▰▰▰▰${N_OFF}  USB integrity             ${N_GREEN}PASS${N_OFF}" ;;
  2) echo "  ${N_YELLOW}▰▰▰▰▰▰${N_OFF}  USB integrity             ${N_YELLOW}not checked${N_OFF}, no list on the USB" ;;
  *) echo "  ${N_RED}▰▰▰▰▰▰  USB integrity             FAILED${N_OFF}, damaged or changed files:"
    printf '%s\n' "$bad" | head -n 8 | sed 's/^/    /'
    echo "  Copy the files to the USB again (scripts/deploy.sh). Starting anyway can fail or be unsafe."
    REPLY=n; if [ -t 0 ] && [ "${1:-}" != "--exec" ]; then printf '  Start anyway? [y/N] '; read -r REPLY || REPLY=n; fi
    case "$REPLY" in y|Y) ;; *) fail "stopped because of damaged files" ;; esac ;;
esac
if [ "${1:-}" != "--exec" ]; then
  PORTABLE_USB="$USB_DIR" PORTABLE_RUNTIME="$R" bash "$R/helpers/preflight.sh" full || [ $? = 1 ] || fail "this PC cannot run PORTABLE"
fi

# Unlock encrypted private data (a fresh vault is already unlocked)
if [ "$FRESH" -eq 1 ]; then
  chmod 700 "$R/private"
else
  ATTEMPT=0
  while true; do
    printf '\n  %s▰▰ VAULT LOCKED%s  enter your passphrase\n' "$N_YELLOW$N_BOLD" "$N_OFF"
    if bash "$USB_DIR/unlock.sh" "$USB_DIR" "$R"; then break; fi
    ATTEMPT=$((ATTEMPT + 1))
    if [ "$ATTEMPT" -ge 3 ]; then fail "too many failed attempts"; fi
    echo "Try again."
  done
fi

# Restore any synced atuin history into the runtime data dir
if [ -d "$R/private/atuin" ]; then
  mkdir -p "$R/data/atuin"
  cp -R "$R/private/atuin/." "$R/data/atuin/" 2>/dev/null || true
fi
for d in history hostdb notes secrets git copilot; do
  mkdir -p "$R/private/$d"
done

export PORTABLE_USB="$USB_DIR"
export PORTABLE_RUNTIME="$R"
export PORTABLE_MODE="$MODE"
export PORTABLE_HOST_HOME="$ORIG_HOME"
export HOME="$R/home"
export ZDOTDIR="$R/zsh"
export XDG_CONFIG_HOME="$R/config"
export XDG_DATA_HOME="$R/data"
export XDG_STATE_HOME="$R/state"
export XDG_CACHE_HOME="$R/cache"
export XDG_RUNTIME_DIR="$R/run"
export TMPDIR="$R/tmp"
export PATH="$R/bin:$R/nvim/bin:$R/data/nvim/mason/bin:$R/helpers:$PATH"
export EDITOR="nvim"
export VISUAL="nvim"
export PAGER="${PAGER:-less}"
ulimit -c 0 2>/dev/null || true

cd "$HOME"
if [ "${1:-}" = "--exec" ]; then
  shift
  trap 'PORTABLE_RUNTIME="$R" bash "$R/helpers/cleanup.sh"' EXIT
  trap 'exit 130' INT TERM HUP
  rc=0
  bash "$R/helpers/shell.sh" -c "${1:-true}" || rc=$?
  exit "$rc"
fi

if [ ! -f "$R/private/autosave.key" ] && [ -t 0 ]; then
  printf '\n  %sAUTOMATIC SAVING IS OFF%s  scans are lost at the end unless you save them.\n' "$N_YELLOW$N_BOLD" "$N_OFF"
  printf '  Turn it on? Type your passphrase once more, only this time. [Y/n] '
  read -r REPLY || REPLY=n
  case "$REPLY" in n|N) ;; *) bash "$USB_DIR/sync.sh" || echo "  Not turned on. Your vault was not changed." ;; esac
fi

# Everything runs in a private tmux server: the menu is window one, each item opens another.
export HUB_CONFIG="$R/helpers/menu.toml"
OS_LABEL="$(. /etc/os-release 2>/dev/null; printf '%s' "${NAME:-$(uname -s)} ${VERSION_ID:-}")"
MENU_LOOP='while :; do portable-menu --menu "$@" "NET=$(netmode)"; sleep 1; done'
"$R/bin/tmux" -u -S "$R/tmux.sock" -f "$R/config/tmux/tmux.conf" new-session -d -s hub -n menu \
  sh -c "$MENU_LOOP" menu "HOST=$(uname -n)" "OS=$OS_LABEL" "MODE=$MODE" "VAULT=unlocked" 8<&- \
  || fail "could not start the menu"

watcher
LOADING=0
attach
exit 0
}
