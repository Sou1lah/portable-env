#!/usr/bin/env bash
# Automatic saving in a real session: an older vault gets its save key, scans survive a wipe,
# also when the wipe comes in the middle of a scan, and a damaged save is kept aside.
set -euo pipefail
# shellcheck source=test/session.sh
. "$(dirname "${BASH_SOURCE[0]}")/session.sh"
cp -r "$ROOT/vendor/lynis" "$STICK/security/"; bash "$ROOT/scripts/manifest.sh" "$STICK" >/dev/null
AGE="$STICK/bin/linux-x86_64/age"
unlock() { open; see "Choose a mode"; term send-keys 2 Enter; see 'VAULT LOCKED'; term send-keys save-test Enter; }
run_dir() { ls -d "/run/user/$(id -u)/portable-$RID" "/dev/shm/portable-$RID" "$HOME/.cache/portable-env-$RID" 2>/dev/null | head -n 1 || true; }
q() { sqlite3 "$(run_dir)"/private/hostdb/hosts/*/state.db "$1"; }
is() { if [ "$2" = "$3" ]; then echo "ok: $1"; else echo "FAIL: $1 (got '$2')"; term capture-pane -p | grep . | tail -n 25; exit 1; fi; }

# A vault from before automatic saving
mkdir -p "$STICK/old/hostdb" "$STICK/old/notes"; echo keep-me > "$STICK/old/notes/n.txt"
tar -czf "$STICK/old.tgz" -C "$STICK/old" .
term new-session -d -x 130 -y 38 "'$AGE' -p -o '$STICK/auth/vault.age' '$STICK/old.tgz'; echo LEFT; sleep 60"
see 'nter passphrase'; term send-keys save-test Enter; see onfirm; term send-keys save-test Enter; see LEFT

unlock; see 'Turn it on'; term send-keys n Enter; see SESSION; sleep 1; term send-keys 5; see 'NOT saved to the USB'
is "without the key it says so and writes nothing" "$(ls "$STICK/auth")" vault.age
bash "$STICK/start.sh" --wipe; wiped "wipe"

unlock; see 'Turn it on'; term send-keys y Enter; see 'passphrase of your vault'; term send-keys other-pass Enter
see 'does not open your vault'; echo "ok: a different passphrase is refused"; term send-keys save-test Enter; see SESSION
is "the older vault kept its data" "$(cat "$(run_dir)/private/notes/n.txt")" keep-me
sleep 1; term send-keys 5; see 'Saved to the USB, encrypted'; bash "$STICK/start.sh" --wipe; wiped "wipe after a scan"

unlock; see SESSION
is "the scan is back, without asking again" "$(q "select group_concat(module||' '||status) from runs")" "net partial"
sleep 1; term send-keys 1; see 'audit.* started'; sleep 3; bash "$STICK/start.sh" --wipe; wiped "wipe in the middle of a scan"

unlock; see SESSION
is "the interrupted scan is back as cancelled, nothing twice" "$(q "select group_concat(module||' '||status) from runs")" "net partial,sysinfo completed,audit cancelled"
bash "$STICK/start.sh" --wipe; wiped "wipe"

head -c 300 /dev/urandom > "$STICK/auth/scans.age"
unlock; see SESSION
is "a damaged save is kept aside and the vault still opens" "$(ls "$STICK/auth" | grep -c unreadable)" 1
echo "All good."
