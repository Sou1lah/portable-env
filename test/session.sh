# Shared by smoke.sh, save.sh and recovery.sh: a throwaway copy of the USB, driven through tmux.
# Needs a finished build in vendor/ and usb/runtime/, plus tmux on this PC. Never touches a real USB.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
STICK="$(mktemp -d "$HOME/.cache/portable-smoke.XXXXXX")"
SCREEN="portable-smoke-$$"
RID="$(printf '%s' "$STICK" | cksum | awk '{print $1}')"

term() { tmux -L "$SCREEN" -f /dev/null "$@"; }
finish() {
  [ ! -f "$STICK/start.sh" ] || bash "$STICK/start.sh" --wipe >/dev/null 2>&1 || true
  term kill-server 2>/dev/null || true
  rm -rf "${STICK:?}"
}
trap finish EXIT
open() {
  term kill-server 2>/dev/null || true; sleep 0.5
  term new-session -d -x 130 -y 48 "bash '$STICK/start.sh'; echo LEFT; sleep 60"
}
see() {
  for _ in $(seq 150); do
    if term capture-pane -p | grep -q "$1"; then return 0; fi
    sleep 0.2
  done
  echo "FAIL: never saw '$1'"; term capture-pane -p; exit 1
}
wiped() {
  for _ in $(seq 60); do
    if ! compgen -G "/run/user/$(id -u)/portable-$RID" >/dev/null && ! compgen -G "/dev/shm/portable-$RID" >/dev/null \
      && [ ! -e "$HOME/.cache/portable-env-$RID" ]; then echo "ok: $1"; return 0; fi
    sleep 0.25
  done
  echo "FAIL: files left after: $1"; exit 1
}

cp -r "$ROOT/usb/." "$STICK/"
mkdir -p "$STICK/bin" "$STICK/auth"
cp -r "$ROOT/vendor/bin/linux-x86_64" "$STICK/bin/"
rm -f "$STICK/auth/vault.age"
bash "$ROOT/scripts/manifest.sh" "$STICK" >/dev/null
