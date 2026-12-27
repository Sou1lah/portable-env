#!/usr/bin/env bash
# Privacy scans against a made-up home folder with made-up keys: they must be found, must never be
# written to the database, reports or logs, the scan must change nothing, and fixes must be undoable.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
T="$(mktemp -d /var/tmp/portable-scan.XXXXXX)"
trap 'rm -rf "${T:?}"' EXIT
chmod 755 "$T"
H="$T/user"; R="$T/run"; Q="$T/query"
mkdir -p "$H"/{.ssh,Downloads,Documents,code/app,.claude/projects/p,.local/share/opencode,.cursor} "$R"/{home,tmp,private,cache} "$T/usb"
chmod 755 "$H"; chmod 700 "$R"
rnd() { head -c 4000 /dev/urandom | tr -dc 'A-Za-z0-9' | head -c "$1"; }
CHAT="ghp_$(rnd 36)"; DBKEY="ghp_$(rnd 36)"; HIST="ghp_$(rnd 36)"; CODE="ghp_$(rnd 36)"; OLD="ghp_$(rnd 36)"
echo "{\"text\":\"use $CHAT please\"}" > "$H/.claude/projects/p/s.jsonl"; chmod 700 "$H/.claude"
echo "{\"text\":\"use $CHAT please\"}" > "$H/.cursor/open.json"
sqlite3 "$H/.local/share/opencode/opencode.db" "create table m(t); insert into m values('token $DBKEY'), (hex(randomblob(9000)));"
echo "export T=$HIST" > "$H/.bash_history"
ssh-keygen -q -t ed25519 -N '' -f "$H/.ssh/id_test"; chmod 644 "$H/.ssh/id_test"
ssh-keygen -q -t ed25519 -N '' -f "$H/.ssh/id_open"
touch "$H/Downloads/Passport scan.pdf" "$H/Documents/passwords.txt" "$H/Documents/compass guide.pdf"
G=(git -C "$H/code/app" -c user.name=t -c user.email=t@example.com -c commit.gpgsign=false)
git init -q "$H/code/app"; echo "A=1" > "$H/code/app/.env"; echo "k='$OLD'" > "$H/code/app/old.py"
"${G[@]}" add -f .env old.py; "${G[@]}" commit -qm a; "${G[@]}" rm -q old.py; echo "k='$CODE'" > "$H/code/app/main.py"
"${G[@]}" add main.py; "${G[@]}" commit -qm b

cp -r "$ROOT/usb/security" "$R/security"; cp -r "$ROOT/usb/helpers" "$R/helpers"
ln -s "$ROOT/vendor/bin/linux-x86_64" "$R/bin"; ln -s "$H" "$R/home/host"; echo offline > "$R/netmode"
export PORTABLE_RUNTIME="$R" PORTABLE_USB="$T/usb" PORTABLE_HOST_HOME="$H" HOME="$R/home" TMPDIR="$R/tmp" PATH="$R/bin:$R/helpers:$PATH"
state() { (cd "$H" && find . -printf '%p %m %s %T@\n' | sort | sha256sum); }
sc() { setsid bash "$R/security/supercheck" "$@" </dev/null; }
q() { sqlite3 "$R"/private/hostdb/hosts/*/state.db "$1"; }
has() { [ -n "$(q "select 1 from findings where title like '$1' limit 1")" ] && echo "ok: $1" || { echo "FAIL: missing $1"; q 'select severity, title from findings'; exit 1; }; }
hasnt() { [ -z "$(q "select 1 from findings where title like '$1' or detail like '$1' limit 1")" ] && echo "ok: no $1" || { echo "FAIL: found $1"; exit 1; }; }

before="$(state)"
for m in secrets agents personal traces; do sc "$m" > "$T/$m.log" 2>&1 || { cat "$T/$m.log"; exit 1; }; done
[ "$before" = "$(state)" ] || { echo "FAIL: a scan changed the home folder"; exit 1; }
echo "ok: scans changed nothing"
has 'Claude Code: github pat'; has 'OpenCode: github pat'; has 'Shell history: github pat'; has 'Code folders: github pat'
has 'SSH key with weak permissions: id_test'; has 'SSH key without a passphrase: id_open'; has '.env saved in git%'
has 'Identity documents'; has 'Files that look like saved passwords'; hasnt '%compass%'
if [ "$(q "select severity from findings where title = 'Cursor: github pat'")" = critical ]; then echo "ok: readable by others is critical"; else echo FAIL "ok: readable by others is critical"; exit 1; fi
if [ "$(q "select severity from findings where title = 'Claude Code: github pat'")" = high ]; then echo "ok: private is high"; else echo FAIL "ok: private is high"; exit 1; fi
sc secrets "$H/code/app" > "$T/repo.log" 2>&1; has 'app: github pat'
q "select detail from findings where title = 'app: github pat'" | grep -q 'old.py' || { echo "FAIL: git history"; exit 1; }
for k in "$CHAT" "$DBKEY" "$HIST" "$CODE" "$OLD"; do
  if grep -rqaF "${k:4:20}" "$R/private" "$R/tmp" "$T"/*.log; then echo "FAIL: a key was written down"; exit 1; fi
done
echo "ok: no key in the database, reports or logs"

yes y | setsid bash "$R/security/supercheck" protect > "$T/protect.log" 2>&1 || true
if [ "$(stat -c %a "$H/.ssh/id_test")" = 600 ]; then echo "ok: fix applied"; else echo FAIL "ok: fix applied"; exit 1; fi
sc undo >/dev/null
if [ "$(stat -c %a "$H/.ssh/id_test")" = 644 ]; then echo "ok: undo"; else echo "FAIL: undo"; exit 1; fi
f="$(ls "$R"/private/hostdb/hosts/*/reports/2*.json | tail -n 1)"
bash "$R/security/report-md.sh" "$f" > "$T/r.md"; grep -q '^- \*\*Fix:\*\*' "$T/r.md"; grep -q 'INCOMPLETE ASSESSMENT' "$T/r.md"; grep -q 'malware: not run' "$T/r.md"; echo "ok: report"
echo "All good."
