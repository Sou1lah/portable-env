#!/usr/bin/env bash
# Scan status, network safety, saving and temporary files, with a made-up home folder and a fake USB.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
T="$(mktemp -d /var/tmp/portable-status.XXXXXX)"; SCREEN="portable-status-$$"
term() { tmux -L "$SCREEN" -f /dev/null "$@"; }
trap 'term kill-server 2>/dev/null || true; chmod -R u+rwX "${T:?}"; rm -rf "${T:?}"' EXIT
H="$T/user"; R="$T/run"; U="$T/usb"
mkdir -p "$H"/{Downloads,Documents,code} "$R"/{home,tmp,private/hostdb,cache,bin,run} "$U/auth"; chmod 700 "$R"
for f in "$ROOT"/vendor/bin/linux-x86_64/*; do ln -s "$f" "$R/bin/"; done
cp -r "$ROOT/usb/security" "$R/security"; cp -r "$ROOT/usb/helpers" "$R/helpers"
ln -s "$H" "$R/home/host"; echo offline > "$R/netmode"
export PORTABLE_RUNTIME="$R" PORTABLE_USB="$U" PORTABLE_HOST_HOME="$H" HOME="$R/home" TMPDIR="$R/tmp" XDG_RUNTIME_DIR="$R/run" PATH="$R/bin:$R/helpers:$PATH"
"$R/bin/age-keygen" -o "$R/private/autosave.key" 2>/dev/null
# Anything that would talk to another computer only writes down that it was called.
: > "$T/calls"
for f in nmap curl wget ping; do
  [ ! -L "$R/bin/$f" ] || unlink "$R/bin/$f"
  printf '#!/bin/sh\necho "%s $*" >> "%s"\n' "$f" "$T/calls" > "$R/bin/$f"; chmod +x "$R/bin/$f"
done

sc() { setsid bash "$R/security/supercheck" "$@" </dev/null > "$T/out" 2>&1 || true; }
q() { sqlite3 "$R"/private/hostdb/hosts/*/state.db "$1"; }
last() { q "select status from runs where module='$1' order by id desc limit 1"; }
ok() { echo "ok: $1"; }
bad() { echo "FAIL: $1"; tail -n 25 "$T/out"; q 'select id,module,status,scope,gaps from runs' | tail -n 12; exit 1; }
is() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (got '$2')"; fi; }
says() { if grep -qE "$2" "$T/out"; then ok "$1"; else bad "$1"; fi; }
# Replace a scan by a few lines, and put the real one back
module() {
  [ -f "$T/$1.real" ] || cp "$R/security/modules/$1.sh" "$T/$1.real"
  { echo 'source "$SC_RUNTIME/security/lib.sh"'; cat; } > "$R/security/modules/$1.sh"
}
real() { cp "$T/$1.real" "$R/security/modules/$1.sh"; }
copies=0
saved() { copies=$((copies + 1)); B="$T/back$copies"; mkdir "$B"; "$R/bin/age" -d -i "$R/private/autosave.key" "$U/auth/scans.age" | tar -xzf - -C "$B"; }
rnd() { head -c 4000 /dev/urandom | tr -dc 'A-Za-z0-9' | head -c "$1" || true; }

# ---- status
sc sysinfo; is "a full scan is completed" "$(last sysinfo)" completed; says "one scan is not a complete assessment" 'INCOMPLETE ASSESSMENT'
grep -q 'INCOMPLETE ASSESSMENT' "$R"/private/hostdb/hosts/*/reports/latest.html || bad "HTML does not say it"
is "HTML and JSON say so too" "$(sqlite3 :memory: "select json_extract(cast(readfile('$(ls "$R"/private/hostdb/hosts/*/reports/latest.json)') as text), '\$.complete')")" 0

OLDPATH="$PATH"; PATH="$R/bin:$R/helpers:/usr/bin:/bin"
mv "$R/bin/gitleaks" "$T/"
if command -v gitleaks >/dev/null; then echo "note: this PC has its own gitleaks, so its absence is not tested"; else
  sc agents; is "missing gitleaks: skipped" "$(last agents)" skipped
  sc secrets; is "missing gitleaks: partial" "$(last secrets)" partial; says "and says why" 'gitleaks is missing'
fi
mv "$T/gitleaks" "$R/bin/"; mv "$R/bin/osqueryi" "$T/"
if command -v osqueryi >/dev/null; then echo "note: this PC has its own osquery, so its absence is not tested"; else sc osdb; is "missing osquery: skipped" "$(last osdb)" skipped; fi
mv "$T/osqueryi" "$R/bin/"; PATH="$OLDPATH"

sc vuln; is "offline without a database: skipped" "$(last vuln)" skipped
mkdir "$H/Documents/locked"; chmod 000 "$H/Documents/locked"
sc personal; is "unreadable folder: partial" "$(last personal)" partial; says "names the folder" 'could not be read.*locked'
chmod 755 "$H/Documents/locked"; sc personal; is "readable again: completed" "$(last personal)" completed

module traces <<< 'sc_add high "old problem" "x"'; sc traces
module traces <<< 'exit 1'; sc traces; is "a crash is failed" "$(last traces)" failed
module traces <<< 'SC_LABEL="slow tool" sc_timeout 1 sleep 9; true'; sc traces; is "a hidden timeout is partial" "$(last traces)" partial
is "neither marks old problems as fixed" "$(q "select status from findings where title='old problem'" | sed 's/known/new/')" new

ALL="sysinfo osdb audit secrets agents personal net malware vuln traces"
for m in $ALL; do module "$m" <<< 'echo fine'; done
sc full; says "all completed: says so" 'every scan completed'
if grep -q 'INCOMPLETE' "$R"/private/hostdb/hosts/*/reports/latest.html; then bad "HTML still says incomplete"; fi
is "a completed scan marks old problems as fixed" "$(q "select status from findings where title='old problem'")" fixed
q "insert into runs(hostkey,module,started_at,finished_at,status,scope) select hostkey,'net','x','x','ok','' from hosts"
sc coverage; says "scans from before this version count as unknown" 'unknown +net'
for m in $ALL; do real "$m"; done

# ---- cancel with Ctrl-C, in a terminal
module traces <<< 'sc_add low "found before the stop" "x"; sc_timeout 60 sleep 51.7; echo NEVER'
term new-session -d -x 120 -y 40 "trap : INT; bash '$R/security/supercheck' traces; echo DONE; sleep 60"; sleep 3; term send-keys C-c
for _ in $(seq 60); do if term capture-pane -p | grep -q DONE; then break; fi; sleep 0.25; done
is "Ctrl-C is cancelled" "$(last traces)" cancelled
is "what it found is kept" "$(q "select count(*) from findings where title='found before the stop'")" 1
if pgrep -f 'sleep 51\.7' >/dev/null; then bad "a tool kept running"; fi
saved; is "and saved" "$(sqlite3 "$B"/hostdb/hosts/*/state.db "select status from runs where module='traces' order by id desc limit 1")" cancelled

# ---- saving
TOKEN="ghp_$(rnd 36)"; WORD="Zq$(rnd 18)"
module traces <<< "sc_add low leaky 'got $TOKEN and password=$WORD x'; sc_inv remote 'https://me:$WORD@host/x'; echo 'curl --token $WORD'"
sc traces
sum="$(sha256sum < "$U/auth/scans.age")"; n="$(q 'select count(*) from runs')"
chmod 500 "$U/auth"
if bash "$R/helpers/autosave.sh" > "$T/out" 2>&1; then bad "saving to a read-only USB"; fi
says "a failed save is reported" 'NOT saved'; is "the previous save is untouched" "$(sha256sum < "$U/auth/scans.age")" "$sum"; chmod 700 "$U/auth"
q "insert into runs(hostkey,module,started_at,status) select hostkey,'net','x','running' from hosts"
bash "$R/helpers/autosave.sh" >/dev/null; bash "$R/helpers/autosave.sh" >/dev/null & bash "$R/helpers/autosave.sh" >/dev/null & wait
saved; is "saving again and at the same time adds nothing" "$(sqlite3 "$B"/hostdb/hosts/*/state.db 'select count(*) from runs')" "$((n + 1))"
is "an unfinished scan is saved as cancelled" "$(sqlite3 "$B"/hostdb/hosts/*/state.db "select count(*) from runs where status='running'")" 0
is "only the encrypted file is on the USB" "$(find "$U" -type f | sed "s#^$U/##" | paste -sd ' ')" auth/scans.age
is "no unfinished work left in tmp" "$(find "$R/tmp" -mindepth 1 | wc -l)" 0
if grep -rqaE "${TOKEN:4:20}|$WORD" "$R/private" "$R/tmp" "$B"; then bad "a password was stored"; else ok "keys and passwords are masked everywhere"; fi
real traces

# ---- network
sc net; sc quick; is "no scan contacted another computer" "$(cat "$T/calls")" ""
if grep -rn 'ifconfig.me' "$ROOT/usb/security" "$ROOT/usb/helpers"; then bad "ifconfig.me is still used"; fi
sc netscan 192.0.2.5; says "netscan refuses without a terminal" 'needs a terminal'
ask() { # TARGET [ANSWER]
  term kill-server 2>/dev/null || true; sleep 0.3
  term new-session -d -x 120 -y 40 "bash '$R/security/supercheck' netscan $1; echo DONE; sleep 60"; sleep 1.2
  [ -z "${2:-}" ] || term send-keys "$2" Enter
  for _ in $(seq 60); do if term capture-pane -p | grep -q DONE; then break; fi; sleep 0.25; done
  term capture-pane -p > "$T/out"
}
for wrong in 192.0.2.0/16 -iL 300.1.1.1 "'a;id'" 1.2.3; do ask "$wrong"; says "refuses $wrong" 'Not a valid'; done
ask 192.0.2.5 n; says "offline: asks to switch first" 'needs internet'; echo online > "$R/netmode"
ask 192.0.2.5 yes; says "a plain yes is not enough" 'Not confirmed'; is "still nothing sent" "$(cat "$T/calls")" ""
ask 192.0.2.5 192.0.2.5; is "confirmed: one call, for that target" "$(grep -c -- '-- 192.0.2.5$' "$T/calls")/$(wc -l < "$T/calls")" 1/1
echo offline > "$R/netmode"
SC_FINDINGS="$T/f" SC_INVENTORY="$T/i" SC_SKIPPED="$T/s" SC_GAPS="$T/g" SC_RUNTIME="$R" bash "$R/security/modules/netscan.sh" 192.0.2.9 >/dev/null || true
is "the module alone refuses" "$(wc -l < "$T/calls")" 1

# ---- osquery temporary files. Everything here is inside $T.
mkdir "$T/victim"; echo keep > "$T/victim/file"; echo keep > "$R/tmp/other"
unlink "$R/bin/osqueryi"
fake() { { echo '#!/bin/bash'; cat; echo "echo '[{\"a\":\"1\",\"cmdline\":\"x\"}]'"; } > "$R/bin/osqueryi"; chmod +x "$R/bin/osqueryi"; }
left() { find "$R/tmp" -maxdepth 1 -name 'osdb.*' | wc -l; }
fake <<< "ln -sfn '$T/victim' \"\$OUT/link\"; ln -sfn '$T/victim/file' \"\$OUT/json/evil\"; touch \"\$OUT/-rf\" \"\$OUT/a b\" \"\$OUT/\"\$'new\\nline' \"\$OUT/json/..x\" \"\$OUT/json/'; drop\""
sc osdb; is "odd names and links: folder removed" "$(left)" 0; is "what the links point to is untouched" "$(cat "$T/victim/file" "$R/tmp/other" | paste -sd ' ')" "keep keep"
fake <<< "mv -T \"\$OUT\" '$T/moved' 2>/dev/null && ln -s '$T/victim' \"\$OUT\""
sc osdb; is "folder swapped for a link: not followed" "$(cat "$T/victim/file")" keep; says "and reported" 'Could not remove'
find "$R/tmp" -maxdepth 1 -name 'osdb.*' -type l -exec unlink {} \;
fake <<< 'mkdir -p "$OUT/stuck/in"; chmod 000 "$OUT/stuck"'
sc osdb; is "a cleanup failure is partial" "$(last osdb)" partial; says "and names the folder" 'temporary files could not be removed'
fake <<< 'exit 1'; sc osdb; is "osquery failing is failed" "$(last osdb)" failed

# The guard itself, with "find" replaced by a note: nothing can be deleted here, whatever it decides.
sed -n '/^remove_out() {/,/^}/p' "$R/security/modules/osdb.sh" > "$T/guard"; grep -q 'find -P' "$T/guard"
guard() { ( find() { echo "$*" >> "$T/deleted"; }; . "$T/guard"; base="$R/tmp"; OUT="$1"; remove_out ) || true; }
mkdir "$R/tmp/osdb.AAAAAAAA" "$R/tmp/osdb.BBBB"; : > "$T/deleted"
for p in "" "$R/tmp" "$R/tmp/" "$R/tmp/.." "$R/tmp/../../victim" "$R/tmp/osdb.AAAAAAAA/../../../victim" "$R/tmp/other" "$R/tmp/osdb.BBBB" "$T/victim"; do guard "$p"; done
is "the cleanup refuses every path but its own" "$(cat "$T/deleted")" ""
guard "$R/tmp/osdb.AAAAAAAA"; is "and accepts its own" "$(cat "$T/deleted")" "-P $R/tmp/osdb.AAAAAAAA -xdev -depth -delete"
echo "All good."
