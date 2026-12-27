#!/usr/bin/env bash
# AGENTGUARD, findings that explain themselves, comparing scans, false alarms, the protection center
# with undo, health and privacy. Made-up home folder and keys only.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
T="$(mktemp -d /var/tmp/portable-quality.XXXXXX)"
R="$(mktemp -d /dev/shm/quality.XXXXXX)"  # in memory, like a real session
trap 'rm -rf "${T:?}" "${R:?}"' EXIT
chmod 755 "$T"; H="$T/user"; U="$T/usb"
mkdir -p "$H"/{.claude/projects,.codex,.gemini,.cursor,.config/opencode,.config/Code/User,bin,Documents} "$R"/{home,tmp,private/hostdb,cache,bin,run} "$U/auth"
chmod 755 "$H"; chmod 700 "$R" "$H/.claude" "$H/.codex"
for f in "$ROOT"/vendor/bin/linux-x86_64/*; do ln -s "$f" "$R/bin/"; done
cp -r "$ROOT/usb/security" "$R/security"; cp -r "$ROOT/usb/helpers" "$R/helpers"; ln -s "$H" "$R/home/host"; echo offline > "$R/netmode"
export PORTABLE_RUNTIME="$R" PORTABLE_USB="$U" PORTABLE_HOST_HOME="$H" HOME="$R/home" TMPDIR="$R/tmp" XDG_RUNTIME_DIR="$R/run" PATH="$R/bin:$R/helpers:$PATH"
"$R/bin/age-keygen" -o "$R/private/autosave.key" 2>/dev/null; echo age-encryption.org/v1 > "$U/auth/vault.age"
rnd() { head -c 4000 /dev/urandom | tr -dc 'A-Za-z0-9' | head -c "$1" || true; }
K1="ghp_$(rnd 36)"; K2="Qz$(rnd 30)"
cat > "$H/.claude/settings.json" <<J
{"permissions":{"defaultMode":"bypassPermissions","allow":["Bash","Read(*)"]},"theme":"keep"}
J
cat > "$H/.claude.json" <<J
{"mcpServers":{"files":{"command":"npx","args":["-y","@modelcontextprotocol/server-filesystem","$H"]},
 "pinned":{"command":"npx","args":["-y","good-server@1.2.3"]},"ref":{"command":"$H/bin/srv","env":{"API_KEY":"\${API_KEY}"}},
 "example":{"command":"x","env":{"API_KEY":"YOUR_API_KEY_HERE"}},"off":{"command":"npx","args":["bad"],"disabled":true}},
 "projects":{"/p":{"mcpServers":{"inproject":{"type":"http","url":"http://mcp.test/api?key=$K2"}}}}}
J
touch "$H/bin/srv"; chmod 777 "$H/bin/srv"
printf '{ // comment\n "mcp": {"docker": {"type":"local","command":["docker","run","-v","/:/host","x"],"environment":{"MY_TOKEN":"%s"}},}, }\n' "$K2" > "$H/.config/opencode/opencode.jsonc"
printf 'approval_policy = "never"\n[mcp_servers.tool]\ncommand = "/tmp/run-me"\nargs = ["a"]\n[mcp_servers.tool.env]\nSERVICE_TOKEN = "%s"\n' "$K2" > "$H/.codex/config.toml"
echo '{"general":{"defaultApprovalMode":"yolo"},"mcpServers":{"a":{"command":"b","alwaysAllow":["x","y"]}}}' > "$H/.gemini/settings.json"
echo '{ broken' > "$H/.cursor/mcp.json"
echo "{\"t\":\"$K1\"}" > "$H/.claude/projects/a.jsonl"; echo "{\"t\":\"$K1\"}" > "$H/.codex/history.jsonl"; touch -d '200 days ago' "$H/.codex/history.jsonl"

sc() { setsid bash "$R/security/supercheck" "$@" </dev/null > "$T/out" 2>&1 || true; }
q() { sqlite3 "$R"/private/hostdb/hosts/*/state.db "$1"; }
bad() { echo "FAIL: $1"; tail -n 30 "$T/out"; q 'select severity,status,title from findings'; exit 1; }
is() { if [ "$2" = "$3" ]; then echo "ok: $1"; else bad "$1 (got '$2')"; fi; }
has() { if [ -n "$(q "select 1 from findings where title like '$1' limit 1")" ]; then echo "ok: $1"; else bad "missing $1"; fi; }
hasnt() { if [ -z "$(q "select 1 from findings where title like '$1' limit 1")" ]; then echo "ok: no $1"; else bad "wrong: $1"; fi; }
says() { if grep -qE -e "$2" "$T/out"; then echo "ok: $1"; else bad "$1"; fi; }

before="$(cd "$H" && find . -printf '%p %m %s %T@\n' | sort | sha256sum)"; sc agents
is "the scan changed nothing" "$(cd "$H" && find . -printf '%p %m %s %T@\n' | sort | sha256sum)" "$before"
has 'Claude Code: MCP files can reach all your files'; has 'Claude Code: MCP files downloads code%'; has 'Claude Code: MCP ref runs a program others can change'; has 'Claude Code: MCP inproject uses an unencrypted%'
has 'OpenCode: MCP docker can control this whole PC'; has 'OpenCode: MCP docker keeps a key%'; has 'Codex: MCP tool keeps a key%'; has 'Codex: MCP tool runs from a temporary folder'; has 'Gemini and Antigravity: MCP a uses tools without%'
hasnt '%pinned downloads%'; hasnt '%MCP ref keeps%'; hasnt '%MCP example keeps%'; hasnt '%MCP off %'
for a in 'Claude Code' OpenCode Codex 'Gemini and Antigravity'; do has "$a can act without asking%"; done
has 'Codex: old sessions with possible keys'; has 'Same key in several places: github pat (Claude Code, Codex)'
is "broken settings make it partial" "$(q "select status from runs where module='agents'")" partial; says "and are named" 'mcp.json could not be read'
is "every finding says why and how sure" "$(q "select count(*) from findings where why='' or confidence=''")" 0
says "map shows what is reachable" 'MCP files: files: ~ .*BROAD'
if grep -rqaE "${K1:4:20}|${K2:2:20}" "$R/private" "$R/tmp" "$T/out"; then bad "a key was written down"; else echo "ok: no key written down"; fi
grep -q 'Why it matters' "$R"/private/hostdb/hosts/*/reports/latest.html; grep -q 'What your AI agents can reach' "$R"/private/hostdb/hosts/*/reports/latest.html
bash "$R/security/report-md.sh" "$(ls "$R"/private/hostdb/hosts/*/reports/2*.json | tail -n 1)" > "$T/out"; says "reports explain" 'How sure'; says "and show the map" 'MCP files'

yes y 2>/dev/null | setsid bash "$R/security/supercheck" protect > "$T/out" 2>&1 || true
says "shows the change before doing it" 'Side effect'
is "Claude Code asks again" "$(sqlite3 :memory: "select cast(readfile('$H/.claude/settings.json') as text)->>'\$.permissions.defaultMode'")" default
is "other settings kept" "$(sqlite3 :memory: "select cast(readfile('$H/.claude/settings.json') as text)->>'\$.theme'")" keep
sc actions; says "changes are logged" 'claude-ask.*bypassPermissions.*default.*done'
sc agents; is "a fixed problem is fixed" "$(q "select status from findings where title like 'Claude Code can act%defaultMode%'")" fixed
sc compare; says "compare shows it gone" '- +medium.*Claude Code can act'; says "with a warning for a partial scan" 'not proof'
sc undo; is "undo brings the setting back" "$(sqlite3 :memory: "select cast(readfile('$H/.claude/settings.json') as text)->>'\$.permissions.defaultMode'")" bypassPermissions
sc undo; says "undo only once" 'Nothing to undo'
sc agents; is "a problem that returns is reopened" "$(q "select status from findings where title like 'Claude Code can act%defaultMode%'")" reopened
id="$(q "select id from findings where title like 'Codex: MCP tool runs from%'")"; sc ignore "$id" my own tool; sc agents
is "a false alarm stays hidden, with its reason" "$(q "select status||' '||note from findings where id=$id")" "ignored my own tool"
sc health; says "health names missing data" 'malware +UNAVAILABLE.*signatures'; says "health counts" 'Fully available'
sc privacy; says "privacy check passes" 'Nothing failed'; says "and does not claim zero traces" 'never leaves zero traces'
"$ROOT/vendor/bin/linux-x86_64/sqlite3" "$T/plain.db" 'create table a(b)'; cp "$T/plain.db" "$U/os.db"; sc privacy; says "it notices an unencrypted file" 'FAIL.*unencrypted'
echo "All good."
