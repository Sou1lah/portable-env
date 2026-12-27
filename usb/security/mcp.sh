#!/usr/bin/env bash
# What AI agents may do: their MCP servers and permission settings. Used by modules/agents.sh.
# Reads settings files only. Values of keys are never printed, only the names of the fields.

MAP="$SC_RUNTIME/tmp/sc_map_$$.txt"; : > "$MAP"
branch() { printf '%s\n' "$1" >> "$MAP"; }
short() { printf '%s' "${1/#"$SC_HOME"/\~}"; }

# mcp_rows FILE: one line per MCP server: name, on/off, program and arguments, address, fields that
# hold a key as plain text, number of tools that run without asking. JSON with comments is fine.
mcp_rows() {
  sqlite3 -batch -noheader -separator $'\x1f' :memory: "
    WITH d(j) AS (SELECT CAST(readfile('$(printf %s "$1" | sed "s/'/''/g")') AS TEXT)),
    s AS (
      SELECT key, value FROM d, json_each(j, '\$.mcpServers') UNION ALL
      SELECT key, value FROM d, json_each(j, '\$.servers') UNION ALL
      SELECT key, value FROM d, json_each(j, '\$.mcp.servers') UNION ALL
      SELECT key, value FROM d, json_each(j, '\$.mcp') WHERE key <> 'servers' UNION ALL
      SELECT m.key, m.value FROM d, json_each(j, '\$.projects') p, json_each(p.value, '\$.mcpServers') m WHERE p.type = 'object')
    SELECT DISTINCT replace(replace(key, char(10), ' '), char(31), ' '),
      CASE WHEN value->>'enabled' = 0 OR value->>'disabled' = 1 THEN 'off' ELSE 'on' END,
      replace(replace(CASE json_type(value, '\$.command') WHEN 'array' THEN (SELECT group_concat(value, ' ') FROM json_each(s.value, '\$.command'))
        ELSE COALESCE(value->>'command', '') || ' ' || COALESCE((SELECT group_concat(value, ' ') FROM json_each(s.value, '\$.args')), '') END, char(10), ' '), char(31), ' '),
      COALESCE(value->>'url', value->>'httpUrl', value->>'serverUrl', ''),
      COALESCE((SELECT group_concat(key, ' ') FROM (SELECT key, value FROM json_each(s.value, '\$.env') UNION ALL SELECT key, value FROM json_each(s.value, '\$.environment') UNION ALL SELECT key, value FROM json_each(s.value, '\$.headers')) e
        WHERE upper(e.key) REGEXP 'TOKEN|KEY|SECRET|PASS|AUTH|CREDENTIAL' AND length(e.value) >= 8 AND e.value NOT LIKE '%\$%' AND e.value NOT LIKE '%{%' AND NOT upper(e.value) REGEXP 'YOUR|REPLACE|XXXX|EXAMPLE|CHANGE.?ME|<'), ''),
      COALESCE(json_array_length(value, '\$.alwaysAllow'), 0) + COALESCE(json_array_length(value, '\$.autoApprove'), 0)
    FROM s WHERE json_valid(value) AND json_type(value) = 'object'" 2>/dev/null
}
# The same for the TOML file of Codex
mcp_rows_toml() {
  awk '
    function out() { if (name != "") printf "%s\x1f%s\x1f%s %s\x1f%s\x1f%s\x1f0\n", name, state, cmd, args, url, keys }
    function val(s) { sub(/^[^=]*=[ \t]*/, "", s); gsub(/^"|"[ \t]*$/, "", s); return s }
    /^\[/ { if ($0 ~ /^\[mcp_servers\.[^]]+\.(env|http_headers)\]/) { env = 1; next }
      env = 0; out(); name = ""; if (match($0, /^\[mcp_servers\.[^]]+\]/)) { name = $0; gsub(/^\[mcp_servers\.|\].*$|"/, "", name) } state = "on"; cmd = args = url = keys = ""; next }
    name == "" { next }
    env { k = $1; v = val($0); if (toupper(k) ~ /TOKEN|KEY|SECRET|PASS|AUTH/ && length(v) >= 8 && v !~ /\$/) keys = keys (keys ? " " : "") k; next }
    /^command/ { cmd = val($0) } /^url/ { url = val($0) } /^enabled *= *false/ { state = "off" }
    /^args/ { args = val($0); gsub(/[][",]/, " ", args) }
    END { out() }' "$1" 2>/dev/null
}

# mcp_check AGENT FILE: findings and map lines for every MCP server in FILE
mcp_check() {
  local agent="$1" file="$2" rows name state cmd url keys auto prog word pkg notes target reach n=0
  [ -s "$file" ] || return 0
  case "$file" in
    *.toml) rows="$(mcp_rows_toml "$file")" ;;
    *) if ! sqlite3 :memory: "SELECT json_error_position(CAST(readfile('$(printf %s "$file" | sed "s/'/''/g")') AS TEXT))" 2>/dev/null | grep -qx 0; then
        sc_gap "$agent: $(short "$file") could not be read as JSON"; return 0; fi
      rows="$(mcp_rows "$file")" ;;
  esac
  while IFS=$'\x1f' read -r name state cmd url keys auto; do
    [ -n "$name" ] || continue
    name="$(printf '%s' "$name" | sc_redact | cut -c1-60)"; n=$((n + 1)); notes=""
    if [ "$state" = off ]; then branch "  |-- MCP $name: turned off"; continue; fi
    set -f; set -- $cmd; set +f
    prog="${1:-}"; reach="runs ${prog##*/} as you"
    if [ -n "$url" ]; then
      target="$(printf '%s' "$url" | sed -E 's#^([a-z]+://)([^/@]*@)?([^/?]+).*#\1\3#')"; reach="sends data to $target"
      case "$url" in
        http://localhost*|http://127.*|http://\[::1\]*) ;;
        http://*) notes="$notes, not encrypted"
          sc_add high "$agent: MCP $name uses an unencrypted connection" "$target in $(short "$file"). Fix: use its https:// address." ;;
      esac
    fi
    if [ -n "$keys" ]; then
      notes="$notes, key in the file"
      if sc_exposed "$file"; then word=critical; else word=medium; fi
      sc_add "$word" "$agent: MCP $name keeps a key in its settings" "Field: $keys, as plain text in $(short "$file"). Fix: put the key in an environment variable or keyring and refer to it there; replace the key if the file was shared."
    fi
    case "${prog##*/}" in npx|bunx|uvx|pnpx)
      pkg=""; for word in "${@:2}"; do case "$word" in -*) ;; *) pkg="$word"; break ;; esac; done
      case "$pkg" in ""|?*@[0-9]*|*==*|/*|./*) ;; *) notes="$notes, newest version each time"
        sc_add low "$agent: MCP $name downloads code when it starts" "${prog##*/} runs $pkg without a fixed version ($(short "$file")). Fix: pin the version you checked, such as $pkg@1.2.3." ;; esac ;;
    esac
    case "$prog" in /*|"~"/*)
      word="${prog/#\~/$SC_HOME}"
      if [ -e "$word" ] && [ $((0$(stat -Lc %a "$word") & 022)) -ne 0 ]; then
        notes="$notes, program others may change"; sc_add high "$agent: MCP $name runs a program others can change" "$(short "$word") has mode $(stat -Lc %a "$word"). Fix: chmod go-w on it."
      fi
      case "$word" in /tmp/*|/var/tmp/*|/dev/shm/*) notes="$notes, from a temporary folder"; sc_add high "$agent: MCP $name runs from a temporary folder" "$word. Any program can put a file there. Fix: move it to a folder of yours." ;; esac ;;
    esac
    case "$cmd" in *filesystem*)
      reach="files:"
      for word in "${@:2}"; do
        word="${word/#\~/$SC_HOME}"; word="${word/#\$HOME/$SC_HOME}"
        case "$word" in /*) reach="$reach $(short "$word")"
          case "${word%/}" in ""|/home|"$SC_HOME") notes="$notes, BROAD access"
            sc_add high "$agent: MCP $name can reach all your files" "It is given $(short "$word") in $(short "$file"), so a manipulated agent could read your keys. Fix: give it only the project folder it needs." ;; esac ;; esac
      done ;;
    esac
    case " $cmd " in *" --privileged "*|*" -v /:"*|*docker.sock*) notes="$notes, FULL control of this PC"
      sc_add high "$agent: MCP $name can control this whole PC" "Its container gets --privileged, the whole disk or the Docker socket ($(short "$file")). Fix: remove that option." ;; esac
    if [ "${auto:-0}" -gt 0 ] 2>/dev/null; then notes="$notes, $auto tools without asking"
      sc_add medium "$agent: MCP $name uses tools without asking" "$auto tools are always allowed in $(short "$file"). Fix: remove the ones that change or send things."; fi
    branch "  |-- MCP $name: $reach${notes:+  [!] ${notes#, }}"
  done <<< "$rows"
  mcp_total=$((${mcp_total:-0} + n))
}

# risky AGENT SETTING FILE EFFECT FIX: one permission that lets an agent act alone
risky() {
  branch "  |-- [!] $2: $4"
  sc_add medium "$1 can act without asking: $2" "Set in $(short "$3"). Effect: $4. Fix: $5"
}
setting() { sqlite3 -batch -noheader :memory: "SELECT $2 FROM (SELECT CAST(readfile('$(printf %s "$1" | sed "s/'/''/g")') AS TEXT) AS j)" 2>/dev/null; }

permissions() {
  local f v
  case "$1" in
    "Claude Code")
      for f in "$SC_HOME/.claude/settings.json" "$SC_HOME/.claude/settings.local.json"; do
        [ -f "$f" ] || continue
        v="$(setting "$f" "j->>'\$.permissions.defaultMode'")"
        case "$v" in bypassPermissions) risky "$1" "permissions.defaultMode = $v" "$f" "every command, file change and web request runs without a question" "set it to default. The protection center can do this."; [ "$f" != "$SC_HOME/.claude/settings.json" ] || sc_action claude-ask ;;
          "") branch "  |-- Permissions: asks (default)" ;; *) branch "  |-- Permissions: $v" ;; esac
        v="$(setting "$f" "(SELECT count(*) FROM json_each(j, '\$.permissions.allow') WHERE value IN ('Bash', 'Bash(*)', 'Bash(*:*)'))")"
        [ "${v:-0}" = 0 ] || risky "$1" "permissions.allow has Bash" "$f" "any shell command runs without a question, with all your rights" "allow single commands instead, such as Bash(git status)."
        v="$(setting "$f" "j->>'\$.enableAllProjectMcpServers'")"
        [ "$v" != 1 ] || risky "$1" "enableAllProjectMcpServers" "$f" "any project you open can start its own MCP programs" "set it to false."
      done ;;
    OpenCode)
      for f in "$SC_HOME/.config/opencode/opencode.json" "$SC_HOME/.config/opencode/opencode.jsonc"; do
        [ -f "$f" ] || continue
        v="$(setting "$f" "COALESCE(json_type(j, '\$.permissions'), json_type(j, '\$.permission'), 'none')")"
        [ "$v" = none ] || { branch "  |-- Permissions: own rules in $(short "$f")"; return; }
      done
      risky "$1" "no permission rules" "$SC_HOME/.config/opencode" "its default also lets it use files outside the project without a question" "add permission rules that ask for shell and external_directory: opencode.ai/docs/permissions" ;;
    Codex)
      f="$SC_HOME/.codex/config.toml"; [ -f "$f" ] || return 0
      v="$(grep -E '^[[:space:]]*(approval_policy[[:space:]]*=[[:space:]]*"never"|sandbox_mode[[:space:]]*=[[:space:]]*"danger-full-access")' "$f" | tr -d ' "' | paste -sd ' ')"
      if [ -n "$v" ]; then risky "$1" "$v" "$f" "commands run without a question or without the sandbox" "use approval_policy = \"on-request\" and sandbox_mode = \"workspace-write\"."; else branch "  |-- Permissions: asks, sandboxed (default)"; fi ;;
    "Gemini and Antigravity")
      f="$SC_HOME/.gemini/settings.json"; [ -f "$f" ] || return 0
      v="$(setting "$f" "COALESCE(j->>'\$.general.defaultApprovalMode', '')")"
      case "$v" in yolo|auto_edit) risky "$1" "general.defaultApprovalMode = $v" "$f" "it changes files without a question" "set it to default." ;; *) branch "  |-- Permissions: ${v:-asks (default)}" ;; esac
      [ "$(setting "$f" "j->>'\$.security.folderTrust.enabled'")" != 0 ] || risky "$1" "security.folderTrust.enabled = false" "$f" "settings inside any folder you open are trusted" "remove that line." ;;
    Cursor|"VS Code")
      f="$SC_HOME/.config/$([ "$1" = Cursor ] && echo Cursor || echo Code)/User/settings.json"; [ -f "$f" ] || return 0
      [ "$(setting "$f" "j->>'\$.\"chat.tools.global.autoApprove\"'")" != 1 ] || risky "$1" "chat.tools.global.autoApprove" "$f" "the chat agent uses every tool without a question" "set it to false."
      [ "$(setting "$f" "j->>'\$.\"security.workspace.trust.enabled\"'")" != 0 ] || risky "$1" "security.workspace.trust.enabled = false" "$f" "code in any folder you open may run at once" "set it to true." ;;
  esac
}
