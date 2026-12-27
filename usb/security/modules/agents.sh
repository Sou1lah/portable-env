#!/usr/bin/env bash
# Module: AI agent privacy. Which coding agents keep sessions here, how big, who can read them,
# and which kinds of secrets are in them. Read-only.
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/lib.sh"
source "$SC_RUNTIME/security/leaks.sh"
source "$SC_RUNTIME/security/mcp.sh"

sc_have gitleaks || sc_none "gitleaks is missing"
found=0

# Settings and MCP files of each agent, relative to the home folder
settings_of() {
  case "$1" in
    "Claude Code") printf '%s\n' .claude.json .claude/settings.json .claude/settings.local.json ;;
    OpenCode) printf '%s\n' .config/opencode/opencode.json .config/opencode/opencode.jsonc ;;
    Codex) echo .codex/config.toml ;;
    "Gemini and Antigravity") printf '%s\n' .gemini/settings.json .gemini/antigravity/mcp_config.json ;;
    "Copilot CLI") echo .copilot/mcp-config.json ;;
    Cursor) echo .cursor/mcp.json ;;
    "VS Code") echo .config/Code/User/mcp.json ;;
    Windsurf) echo .codeium/windsurf/mcp_config.json ;;
    Continue) echo .continue/config.json ;;
  esac
}

# agent NAME PATH...: paths are relative to the home folder; the ones that exist are scanned.
agent() {
  local name="$1" p paths=() dbs=() size ok=1 old oldkeys keys f; shift
  for p in "$@"; do [ -e "$SC_HOME/$p" ] && paths+=("$SC_HOME/$p"); done
  if [ "${#paths[@]}" -eq 0 ]; then
    # No sessions, but settings can still give an agent too much
    while IFS= read -r f; do [ -n "$f" ] && [ -s "$SC_HOME/$f" ] && paths+=("$f"); done < <(settings_of "$name")
    [ "${#paths[@]}" -gt 0 ] || return 0
    found=$((found + 1)); branch "$name"; permissions "$name"
    for f in "${paths[@]}"; do mcp_check "$name" "$SC_HOME/$f"; done
    branch "  \`-- Sessions: none found"
    return 0
  fi
  found=$((found + 1))
  size="$(SC_SOFT=1 SC_LABEL="$name size" sc_timeout 15 du -shc "${paths[@]}" 2>/dev/null | tail -n 1 | cut -f1)"
  sc_inv "$name" "$size kept in $(printf '%s ' "${paths[@]/#"$SC_HOME"/\~}")"
  echo "  $name: $size"
  for p in "${paths[@]}"; do
    SC_LABEL="$name" leak_scan strict dir "$p" || ok=0
    if sc_exposed "$p"; then
      sc_add high "$name: other users can read its folder" "$p Fix: use the protection center to make it private."
      sc_fix "$p" 700 "$name data is readable by other users"
    fi
  done
  while IFS= read -r -d '' p; do dbs+=("$p"); done < <(find "${paths[@]}" -type f \( -name '*.db' -o -name '*.vscdb' -o -name '*.sqlite' \) \
    -not -path '*browser-profile*' -not -path '*/.codeium/database/*' -not -path '*/node_modules/*' -size +8k -print0 2>/dev/null)
  if [ "${#dbs[@]}" -gt 0 ]; then SC_LABEL="$name databases" leak_scan strict db "${dbs[@]}" || ok=0; fi
  [ "$ok" = 1 ] || { sc_skip "$name:" "$name: some sessions were not checked"; sc_add low "$name check incomplete" "It took too long or failed, so some sessions were not checked."; }
  sc_unreadable "${paths[@]}"
  # Forgotten sessions: older than 90 days, and those of them that hold a possible key
  old="$(SC_SOFT=1 SC_LABEL="$name old sessions" sc_timeout 15 find "${paths[@]}" -type f \( -name '*.jsonl' -o -path '*session*' -o -path '*chat*' -o -path '*history*' \) -mtime +90 -print 2>/dev/null | wc -l)"
  oldkeys="$(cut -f2 "$LEAKS" 2>/dev/null | sort -u | while IFS= read -r f; do [ -f "$f" ] && find "$f" -mtime +90; done | wc -l)"
  keys="$(cut -f1,4 "$LEAKS" 2>/dev/null | sort -u | wc -l)"
  branch "$name"
  permissions "$name"
  while IFS= read -r f; do [ -z "$f" ] || mcp_check "$name" "$SC_HOME/$f"; done < <(settings_of "$name")
  branch "  |-- Sessions: $size on disk, kept until you delete them$([ "$old" = 0 ] || printf ', %s files older than 90 days' "$old")"
  branch "  \`-- Possible keys inside: $keys"
  [ "$oldkeys" = 0 ] || sc_add medium "$name: old sessions with possible keys" "$oldkeys files older than 90 days. Fix: replace those keys, then delete the sessions you do not need."
  leak_report "$name" "revoke and replace the key at its provider first, then delete the old session if you do not need it."
}

agent "Claude Code" .claude .claude.json
agent "OpenCode" .local/share/opencode
agent "Codex" .codex
agent "Gemini and Antigravity" .gemini
agent "Copilot CLI" .copilot
agent "Cursor" .cursor .config/Cursor/User
# Includes Copilot Chat, Cline and Roo Code, which store their chats here.
agent "VS Code" .config/Code/User
agent "Windsurf" .codeium .config/Windsurf/User
agent "Continue" .continue
agent "Aider" .aider.chat.history.md .aider.input.history .aider.conf.yml

# Settings and MCP files: fewer lookalikes, so also use the guessing rule.
checked=0
for f in .claude.json .claude/settings.json .claude/settings.local.json .config/opencode/opencode.json .config/opencode/opencode.jsonc \
  .codex/config.toml .gemini/settings.json .gemini/antigravity/mcp_config.json .cursor/mcp.json .config/Code/User/mcp.json .config/Code/User/settings.json \
  .config/Cursor/User/settings.json .codeium/windsurf/mcp_config.json .continue/config.json .continue/config.yaml .copilot/mcp-config.json; do
  [ -f "$SC_HOME/$f" ] || continue
  checked=$((checked + 1))
  SC_LABEL="agent settings" leak_scan full dir "$SC_HOME/$f" || sc_skip "Agent settings and MCP:" "some agent settings were not checked"
done
leak_report "Agent settings and MCP" "replace the key, and pass the new one through an environment variable instead of writing it in the file."

# Cline and Roo Code live inside VS Code and Cursor; their chats were searched there.
for f in Code Cursor; do
  for d in saoudrizwan.claude-dev:Cline rooveterinaryinc.roo-cline:"Roo Code"; do
    p="$SC_HOME/.config/$f/User/globalStorage/${d%%:*}"
    [ -d "$p" ] || continue
    found=$((found + 1)); branch "${d#*:} (in $f)"
    for g in "$p"/settings/*mcp_settings.json; do mcp_check "${d#*:}" "$g"; done
    branch "  \`-- Sessions: $(find "$p/tasks" -mindepth 1 -maxdepth 1 2>/dev/null | wc -l) tasks kept"
  done
done
leak_repeats
sc_redact < "$MAP" > "$SC_PRIVATE/hostdb/hosts/$SC_HOSTKEY/agents-map.txt"
echo; sed 's/^/  /' "$SC_PRIVATE/hostdb/hosts/$SC_HOSTKEY/agents-map.txt"; echo
sc_inv mcp_servers "${mcp_total:-0}"
sc_inv agents_found "$found"
echo "  $found agents found, $checked settings files checked"
