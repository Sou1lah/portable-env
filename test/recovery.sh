#!/usr/bin/env bash
# Things going wrong: damaged files, two starts at once, closed terminals, killed programs, a lost
# vault, too little memory. PORTABLE must refuse or recover, and leave nothing behind.
set -euo pipefail
# shellcheck source=test/session.sh
. "$(dirname "${BASH_SOURCE[0]}")/session.sh"
RUN() { ls -d "/run/user/$(id -u)/portable-$RID" "/dev/shm/portable-$RID" "$HOME/.cache/portable-env-$RID" 2>/dev/null | head -n 1 || true; }
fail() { echo "FAIL: $1"; term capture-pane -p | grep . | tail -n 25; exit 1; }
start() { open; see "Choose a mode"; term send-keys 2 Enter; }
unlock() { see 'VAULT LOCKED'; term send-keys test-pass Enter; see SESSION; }

open; see 'nter passphrase'; term send-keys test-pass Enter; see onfirm; term send-keys test-pass Enter
see "Choose a mode"; term send-keys 2 Enter; see SESSION; bash "$STICK/start.sh" --wipe; wiped "first launch and wipe"

start; see 'copying the workspace'
if out="$(bash "$STICK/start.sh" --offline 2>&1 </dev/null)"; then fail "a second start was allowed"; fi
grep -q 'already being started' <<< "$out" || fail "second start: $out"; echo "ok: a second start at the same time is refused"
term kill-server; wiped "terminal closed while loading"

cp "$STICK/helpers/help.sh" "$STICK/keep"; echo "# damage" >> "$STICK/helpers/help.sh"
start; see 'integrity.*FAILED'; see 'helpers/help.sh'; see 'Start anyway'; term send-keys n Enter; see LEFT; wiped "damaged file: named, stopped"
mv "$STICK/keep" "$STICK/helpers/help.sh"

start; see 'integrity.*PASS'; see 'Environment:'; unlock; r="$(RUN)"
old="$(cat "$r/watcher.pid")"; kill -9 "$old"; sleep 0.3; term send-keys q; see LEFT; open; see SESSION; sleep 1
new="$(cat "$r/watcher.pid")"; [ "$new" != "$old" ] && kill -0 "$new" || fail "no new watcher"; echo "ok: a killed watcher comes back on rejoining"

# Everything of the session dies at once, as in a crash
kill -9 "$new" $(pgrep -f "$r/" | grep -vx $$ || true) 2>/dev/null || true; sleep 0.5
[ -d "$r/private" ] || fail "nothing was left to recover from"
echo $$ > "$r/launch.pid"   # a number that now belongs to another program
start; see 'did not end properly'; see 'VAULT LOCKED'; echo "ok: leftovers of a crash are removed, and a reused process number does not block"
unlock; mv "$STICK/start.sh" "$STICK/gone"; wiped "unplugged after a crash"; mv "$STICK/gone" "$STICK/start.sh"

sum="$(cksum < "$STICK/auth/vault.age")"; mv "$STICK/auth/vault.age" "$STICK/auth/vault.age.previous"
open; see 'not creating a new vault'; [ ! -e "$STICK/auth/vault.age" ] || fail "made a new vault"; wiped "lost vault: refused to replace it"
mv "$STICK/auth/vault.age.previous" "$STICK/auth/vault.age"; [ "$sum" = "$(cksum < "$STICK/auth/vault.age")" ]

if command -v bwrap >/dev/null; then
  sed -E 's/^(MemAvailable: *)[0-9]+/\1900000/' /proc/meminfo > "$STICK/meminfo"
  term kill-server 2>/dev/null || true; sleep 0.5
  term new-session -d -x 130 -y 38 "bwrap --dev-bind / / --ro-bind '$STICK/meminfo' /proc/meminfo bash '$STICK/start.sh'; echo LEFT; sleep 60"
  see 'Use the disk'; term send-keys Enter; see 'Nothing was written'; see LEFT; wiped "too little memory: asks before using the disk"
fi
echo "All good."
