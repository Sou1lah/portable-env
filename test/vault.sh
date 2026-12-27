#!/usr/bin/env bash
# Never locked out: vaults made by plain age still open, saving cannot change the passphrase by
# accident, and what these scripts write opens with plain age too. Throwaway vaults only.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
T="$(mktemp -d /dev/shm/vault-test.XXXXXX)"; L="vault-test-$$"
term() { tmux -L "$L" -f /dev/null "$@"; }
trap 'term kill-server 2>/dev/null || true; rm -rf "${T:?}"' EXIT
U="$T/usb"; mkdir -p "$U/bin" "$U/auth" "$T/data/notes"; ln -s "$ROOT/vendor/bin/linux-x86_64" "$U/bin/linux-x86_64"
cp -r "$ROOT"/usb/{helpers,private-template,unlock.sh,sync.sh,setup-vault.sh} "$U/"; echo keep > "$T/data/notes/n"
tar -czf "$T/data.tgz" -C "$T/data" .
AGE="$U/bin/linux-x86_64/age"; export PORTABLE_USB="$U"
# run COMMAND [PROMPT ANSWER]...: answer each prompt when it shows; sets RC
run() {
  local cmd="$1"; shift; rm -f "$T/rc"
  term kill-server 2>/dev/null || true; sleep 0.4
  term new-session -d -x 150 -y 40 "$cmd; echo \$? > $T/rc; sleep 60"
  while [ "$#" -gt 0 ]; do
    for _ in $(seq 100); do term capture-pane -p | grep -qF -- "$1" && break; sleep 0.1; done
    term send-keys -l -- "$2"; term send-keys Enter; shift 2
  done
  for _ in $(seq 200); do [ -s "$T/rc" ] && break; sleep 0.1; done
  RC="$(cat "$T/rc" 2>/dev/null || echo none)"
}
is() { if [ "$2" = "$3" ]; then echo "ok: $1"; else echo "FAIL: $1 (got '$2')"; term capture-pane -p | grep . || true; exit 1; fi; }
new_run() { R="$T/run-$1"; mkdir -p "$R/tmp"; export PORTABLE_RUNTIME="$R"; ln -sfn "$U/helpers" "$R/helpers"; }
unlock() { run "bash $U/unlock.sh $U $R" "Enter passphrase" "$1"; }

n=0
for p in 'plain-Pass1' ' with spaces ' 'é#$"\`%& ù' "it's*?~"; do
  n=$((n + 1)); rm -f "$U/auth/vault.age"; new_run "a$n"
  run "$AGE -p -o $U/auth/vault.age $T/data.tgz" "Enter passphrase" "$p" "Confirm" "$p"; is "vault $n made by plain age" "$RC" 0
  unlock "$p"; is "  opens" "$RC $(cat "$R/private/notes/n")" "0 keep"
  run "bash $U/sync.sh" "of your vault" "$p"; is "  saving asks once" "$RC" 0
  run "$AGE -d -o $R/out $U/auth/vault.age" "Enter passphrase" "$p"; is "  and plain age opens the result" "$RC" 0
done

before="$(sha256sum < "$U/auth/vault.age")"
run "bash $U/sync.sh" "of your vault" "wrong 1" "Nothing was changed" "" "Nothing was changed" "wrong 3"
is "saving with a wrong or empty passphrase is refused" "$RC" 1
is "and the vault is untouched" "$(sha256sum < "$U/auth/vault.age")" "$before"
new_run b; unlock "nope"; is "a wrong passphrase does not open" "$RC" 1
is "and says what to check" "$(term capture-pane -p | grep -c 'Caps Lock')" 1
run "bash $U/unlock.sh $U $R" "Enter passphrase" "?" "now visible" "$p"; is "? shows what is typed" "$RC $(term capture-pane -p | grep -cF "$p")" "0 1"
run "bash $U/sync.sh --change" "of your vault" "$p" "new passphrase" "brand-new" "Confirm" "brand-new"; is "changing it on purpose works" "$RC" 0
new_run c; unlock "brand-new"; is "the new one opens" "$RC" 0
run "$AGE -d -o $R/out $U/auth/vault.age.previous" "Enter passphrase" "$p"; is "the vault before that is kept" "$RC" 0

rm "$U"/auth/vault.age*; new_run d
run "bash $U/setup-vault.sh $R/private" "Enter passphrase" "" "cannot be empty" "first" "Confirm" "typo" "not the same" "first" "Confirm passphrase: " "first"
is "a new vault refuses empty and mistyped passphrases" "$RC" 0
new_run e; unlock "first"; is "and opens" "$RC" 0
if grep -rqaF -e brand-new -e plain-Pass1 "$T"; then echo "FAIL: a passphrase was written to a file"; exit 1; fi; echo "ok: no passphrase in any file"
echo "All good."
