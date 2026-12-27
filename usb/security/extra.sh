#!/usr/bin/env bash
# Commands of supercheck that do not scan: compare, health, privacy, protect, undo. Sourced by it.

# ── compare [first]: the newest scan of every kind against the one before (or the first) ──────────
compare_scans() {
  local pick=DESC what="the scan before" m new old gaps cn co
  if [ "${1:-}" = first ]; then pick=ASC; what="the first scan"; fi
  echo "${C_BLD}Compared with $what${C_RST}"
  for m in "${ALL_MODULES[@]}"; do
    new="$(sq "SELECT MAX(id) FROM runs WHERE hostkey='$HOSTKEY' AND module='$m' AND COALESCE(scope,'')='' AND status IN ('completed','partial') AND id IN (SELECT run_id FROM run_marks);")"
    [ -n "$new" ] || continue
    old="$(sq "SELECT id FROM runs WHERE hostkey='$HOSTKEY' AND module='$m' AND COALESCE(scope,'')='' AND status IN ('completed','partial') AND id IN (SELECT run_id FROM run_marks) AND id < $new ORDER BY id $pick LIMIT 1;")"
    if [ -z "$old" ]; then echo "  $m: only one scan so far"; continue; fi
    gaps="$(sq "SELECT gaps FROM runs WHERE id=$new;")"
    cn="$(sq "SELECT COUNT(*) FROM run_findings WHERE run_id=$new;")"; co="$(sq "SELECT COUNT(*) FROM run_findings WHERE run_id=$old;")"
    echo "  $m: $co findings then, $cn now"
    sq "SELECT '    + '||r.severity||'  '||f.title FROM run_findings r JOIN findings f USING (fingerprint) WHERE f.hostkey='$HOSTKEY' AND r.run_id=$new AND r.fingerprint NOT IN (SELECT fingerprint FROM run_findings WHERE run_id=$old);"
    sq "SELECT '    - '||r.severity||'  '||f.title FROM run_findings r JOIN findings f USING (fingerprint) WHERE f.hostkey='$HOSTKEY' AND r.run_id=$old AND r.fingerprint NOT IN (SELECT fingerprint FROM run_findings WHERE run_id=$new);"
    [ -z "$gaps" ] || echo "    ${C_YEL}The newest scan was partial, so a missing line is not proof that it is fixed.${C_RST}"
  done
  echo "${C_DIM}+ new   - no longer seen${C_RST}"
}

# ── health: what each scan can do on this PC ──────────────────────────────────────────────────────
scan_health() {
  local m t missing part state c n=0 ok=0 day mode; mode="$("$R/helpers/netmode")"
  echo "${C_BLD}Scanner health${C_RST}: $(. /etc/os-release 2>/dev/null; echo "${PRETTY_NAME:-$(uname -s)}"), $mode"
  for m in "${ALL_MODULES[@]}"; do
    missing=""; part=""; n=$((n + 1))
    for t in $(needs "$m"); do command -v "$t" >/dev/null 2>&1 || missing="$missing $t"; done
    case "$m" in
      malware) command -v clamscan >/dev/null 2>&1 || missing=" clamscan"
        day="$(find "$DB_DIR/clamav" -name '*.c[vl]d' -printf '%TY-%Tm-%Td\n' 2>/dev/null | sort | tail -n 1)"; if [ -n "$day" ]; then part="signatures from $day"; else missing="$missing signatures"; fi ;;
      vuln) if [ "$mode" = offline ]; then day="$(grep -oE '"UpdatedAt":"[0-9-]+' "$DB_DIR/trivy/db/metadata.json" 2>/dev/null | cut -d'"' -f4)"; if [ -n "$day" ]; then part="database from $day"; else missing="$missing offline-database"; fi; fi ;;
      audit) [ "$(id -u)" = 0 ] || part="without root: no sudo rules, some Lynis tests skipped"; [ -e "$R/security/lynis/lynis" ] || part="$part; Lynis is missing" ;;
      osdb) [ "$(id -u)" = 0 ] || part="without root: 5 tables left out" ;;
      net) [ "$(id -u)" = 0 ] || part="without root: some program names hidden" ;;
    esac
    case "$m:$missing" in
      *:) state=AVAILABLE; c="$C_GRN"; case "$part" in without*) state=PARTIAL; c="$C_YEL" ;; *) ok=$((ok + 1)) ;; esac ;;
      osdb:*|agents:*gitleaks*|malware:*|vuln:*|net:*\ ss*) state=UNAVAILABLE; c="$C_RED" ;;
      *) state=PARTIAL; c="$C_YEL" ;;
    esac
    printf '  %-10s %s%-12s%s %s\n' "$m" "$c" "$state" "$C_RST" "${missing:+missing:$missing  }$part"
  done
  echo "  Fully available: $ok of $n"
  if grep -qi microsoft /proc/version 2>/dev/null; then echo "  ${C_YEL}This is WSL: Windows itself is not checked.${C_RST}"; fi
}

# ── privacy: check our own promises ───────────────────────────────────────────────────────────────
privacy_check() {
  local bad=0 out n f t dir
  good() { printf '  %sPASS%s  %s\n' "$C_GRN" "$C_RST" "$1"; }
  poor() { printf '  %sFAIL%s  %s\n' "$C_RED" "$C_RST" "$1"; bad=$((bad + 1)); }
  dunno() { printf '  %s----%s  %s\n' "$C_YEL" "$C_RST" "$1"; }
  echo "${C_BLD}Privacy check of PORTABLE itself${C_RST}"
  if head -c 21 "$USB/auth/vault.age" 2>/dev/null | grep -q '^age-encryption.org/v1'; then good "the vault on the USB is encrypted"; else poor "the vault is missing or not encrypted"; fi
  if [ -f "$USB/auth/scans.age" ]; then
    if head -c 21 "$USB/auth/scans.age" | grep -q '^age-encryption.org/v1' && "$R/bin/age" -d -i "$PRIV/autosave.key" "$USB/auth/scans.age" 2>/dev/null | tar -tzf - >/dev/null 2>&1; then good "saved scans are encrypted and can be read back"; else poor "saved scans cannot be read back"; fi
  else dunno "no automatically saved scans on the USB yet"; fi
  out="$(find "$USB" -maxdepth 4 \( -name '*.db' -o -name 'os.db' -o -name 'autosave.key' -o -name '*.tar.gz' \) -not -path '*/databases/*' -not -path '*/runtime/*' 2>/dev/null | head -n 3)"
  if [ -z "$out" ]; then good "no unencrypted database, key or archive on the USB"; else poor "unencrypted files on the USB: $out"; fi
  if [ "$(sq 'PRAGMA integrity_check;')" = ok ]; then good "the results database is intact"; else poor "the results database is damaged"; fi
  if command -v gitleaks >/dev/null 2>&1; then
    dir="$(mktemp -d "$R/tmp/privacy.XXXXXXXX")"; cp -r "$HOST_DIR/reports" "$dir/"; "$SQLITE" "$DB" .dump > "$dir/state.sql"
    [ ! -f "$HOST_DIR/os.db" ] || "$SQLITE" "$HOST_DIR/os.db" .dump > "$dir/os.sql"
    out="$dir/found"
    if gitleaks dir "$dir" -c "$SEC_DIR/leaks-strict.toml" --redact --no-banner -l error --exit-code 0 -f csv -r "$out" >/dev/null 2>&1; then
      n="$(tail -n +2 "$out" 2>/dev/null | grep -c .)"; if [ "$n" = 0 ]; then good "no keys found in results, reports and logs"; else poor "$n possible keys in results, reports or logs"; fi
    else dunno "results could not be searched for keys"; fi
    rm -rf -- "${dir:?}"
  else dunno "gitleaks is missing, so results were not searched for keys"; fi
  n="$(stat -c %a "$R")"; if [ "$n" = 700 ]; then good "only you can open this session's files"; else poor "session folder has mode $n"; fi
  t="$(df --output=fstype "$R" 2>/dev/null | tail -n 1)"; if [ "$t" = tmpfs ]; then good "the session lives in memory only"; else poor "the session is on this PC's disk ($t); deleted files may be recoverable"; fi
  out=""; for f in /tmp/portable-* /var/tmp/portable-* "$PORTABLE_HOST_HOME"/.cache/portable-env-* /dev/shm/portable-* "/run/user/$(id -u)"/portable-*; do
    if [ -e "$f" ] && [ -O "$f" ] && [ "$f" != "$R" ]; then out="$out $f"; fi; done
  if [ -z "$out" ]; then good "no other PORTABLE folders on this PC"; else dunno "other PORTABLE folders, maybe from another USB:$out"; fi
  cat <<EOF

${C_BLD}Where your data is${C_RST}
  Encrypted on the USB   notes, history, secrets (when you save), scan results (after each scan)
  Only in memory         the unlocked copy of those, reports, temporary files; gone after Wipe and exit
  May stay on this PC    what this system logs by itself (that a USB was connected, that programs ran),
                         swap if this PC uses it, files you save outside the session, and everything
                         you do in ~/host. PORTABLE cannot remove those, so it never leaves zero traces.
${C_BLD}What leaves this PC${C_RST}
  Offline mode           nothing from supercheck
  Vulnerability scan     online only: names and versions of software packages, to osv.dev
  Offline data           downloads from ghcr.io, grype.anchore.io and database.clamav.net; sends no results
  Another device         connects to the target you typed and confirmed
  OpenCode and editor plugins talk to their own services when you use them online.
EOF
  echo
  if [ "$bad" = 0 ]; then echo "  Nothing failed."; else echo "  ${C_RED}$bad checks failed.${C_RST}"; fi
  [ "$bad" = 0 ]
}

# ── protection center ─────────────────────────────────────────────────────────────────────────────
record() { # ACTION TARGET BEFORE AFTER RESULT
  sqv "INSERT INTO actions(hostkey,at,action,target,before,after,result) VALUES('$HOSTKEY','$(now_utc)','$(esql "$1")','$(esql "$2")','$(esql "$3")','$(esql "$4")','$5');"
}
CLAUDE_SET="$PORTABLE_HOST_HOME/.claude/settings.json"
desk() { env -u XDG_CONFIG_HOME -u XDG_DATA_HOME -u XDG_CACHE_HOME HOME="$PORTABLE_HOST_HOME" XDG_RUNTIME_DIR="/run/user/$(id -u)" gsettings "$@"; }
fw_unit() { local u; for u in firewalld ufw; do systemctl cat "$u.service" >/dev/null 2>&1 && { echo "$u"; return; }; done; return 1; }
ssh_unit() { local u; for u in sshd ssh; do systemctl is-active --quiet "$u.service" 2>/dev/null && { echo "$u"; return; }; done; return 1; }

# action ID about|state|do|undo. "state" prints what is set now and succeeds when there is nothing to
# do. The commands are written here and never come from scan results.
action() {
  local u
  case "$1:$2" in
    claude-ask:about) echo "Claude Code runs every command without asking
Change: permissions.defaultMode from bypassPermissions to default
File: $CLAUDE_SET (a copy is kept)
Side effect: it asks before running commands again
Needs administrator: no" ;;
    claude-ask:state) u="$("$SQLITE" :memory: "SELECT CAST(readfile('$(esql "$CLAUDE_SET")') AS TEXT)->>'\$.permissions.defaultMode'" 2>/dev/null)"; echo "${u:-default}"; [ "$u" != bypassPermissions ] ;;
    claude-ask:do) [ -f "$CLAUDE_SET" ] && [ ! -L "$CLAUDE_SET" ] || return 1
      cp -p "$CLAUDE_SET" "$HOST_DIR/claude-settings.before" && "$SQLITE" -batch -noheader :memory: "SELECT json_pretty(json_set(CAST(readfile('$(esql "$CLAUDE_SET")') AS TEXT), '\$.permissions.defaultMode', 'default'), '  ')" > "$R/tmp/claude.new" &&
        "$SQLITE" :memory: "SELECT json_valid(CAST(readfile('$(esql "$R/tmp/claude.new")') AS TEXT))" | grep -qx 1 && cat "$R/tmp/claude.new" > "$CLAUDE_SET"; u=$?; rm -f "$R/tmp/claude.new"; return $u ;;
    claude-ask:undo) [ -f "$HOST_DIR/claude-settings.before" ] && cat "$HOST_DIR/claude-settings.before" > "$CLAUDE_SET" ;;
    screen-lock-on:about) echo "The screen does not lock
Change: gsettings set org.gnome.desktop.screensaver lock-enabled true
Affects: your desktop settings
Side effect: you type your password after a break
Needs administrator: no" ;;
    screen-lock-on:state) u="$(desk get org.gnome.desktop.screensaver lock-enabled 2>/dev/null)"; echo "lock ${u:-unknown}"; [ "$u" = true ] ;;
    screen-lock-on:do) desk set org.gnome.desktop.screensaver lock-enabled true ;;
    screen-lock-on:undo) desk set org.gnome.desktop.screensaver lock-enabled false ;;
    ssh-off:about) echo "Other computers can try to log in to this PC over SSH
Change: sudo systemctl disable --now $(ssh_unit)
Affects: the SSH server on port 22
Side effect: you can no longer log in to this PC from another one. Say no if you use that
Needs administrator: yes, sudo asks for your password itself" ;;
    ssh-off:state) if u="$(ssh_unit)"; then echo "$u running"; return 1; else echo "not running"; fi ;;
    ssh-off:do) u="$(ssh_unit)" && echo "$u" > "$HOST_DIR/ssh-unit" && sudo systemctl disable --now "$u.service" ;;
    ssh-off:undo) case "$(cat "$HOST_DIR/ssh-unit" 2>/dev/null)" in ssh) u=ssh ;; *) u=sshd ;; esac; sudo systemctl enable --now "$u.service" ;;
    firewall-on:about) echo "No firewall is active
Change: $(if [ "$(fw_unit)" = ufw ]; then echo "sudo ufw enable"; else echo "sudo systemctl enable --now firewalld"; fi)
Affects: connections from other computers to this PC
Side effect: sharing, printing or servers on this PC may need an exception
Needs administrator: yes, sudo asks for your password itself" ;;
    firewall-on:state) if ! u="$(fw_unit)"; then echo "no firewall installed"; return 0; fi
      if systemctl is-active --quiet "$u" && { [ "$u" != ufw ] || grep -qs '^ENABLED=yes' /etc/ufw/ufw.conf; }; then echo "$u active"; else echo "$u off"; return 1; fi ;;
    firewall-on:do) if [ "$(fw_unit)" = ufw ]; then sudo ufw --force enable; else sudo systemctl enable --now firewalld; fi ;;
    firewall-on:undo) if [ "$(fw_unit)" = ufw ]; then sudo ufw disable; else sudo systemctl disable --now firewalld; fi ;;
    *) return 2 ;;
  esac
}

protect() {
  local path mode why old now id answer n=0 log="$HOST_DIR/undo.tsv"
  echo "${C_BLD}Protection center${C_RST}: ${HOSTNAME_LBL}"
  echo "${C_DIM}Nothing changes without your yes. It shows each change first, checks it afterwards and can undo it. It never deletes files or keys.${C_RST}"
  while IFS=$'\t' read -r path mode why <&3; do
    case "$path" in
      action:*) id="${path#action:}"
        old="$(action "$id" state)"; case $? in 1) ;; *) continue ;; esac
        n=$((n + 1)); echo; action "$id" about | sed '1!s/^/  /'
        printf '  Now: %s\n  Do it? [y/N, q: stop] ' "$old"
        read -r answer || break
        case "$answer" in
          y|Y) printf 'action\t%s\n' "$path" >> "$log"
            action "$id" do; now="$(action "$id" state)"
            if [ $? = 0 ]; then echo "  ${C_GRN}done and checked: $now${C_RST}"; record "$id" "$id" "$old" "$now" done
            else echo "  ${C_RED}it did not work, still: $now${C_RST}"; record "$id" "$id" "$old" "$now" failed; fi ;;
          q|Q) break ;;
        esac
        continue ;;
    esac
    [ -e "$path" ] && [ ! -L "$path" ] && [ -O "$path" ] || continue
    old="$(stat -c %a "$path")"
    # Already as private as the fix would make it
    [ $((0$old & ~0$mode & 077)) -ne 0 ] || continue
    n=$((n + 1))
    printf '\n%s\n  Problem: %s\n  Change: permission %s to %s (only you)\n  Side effect: other accounts and services such as a web server can no longer read it\n  Needs administrator: no\n  Do it? [y/N, q: stop] ' "$path" "$why" "$old" "$mode"
    read -r answer || break
    case "$answer" in
      y|Y) if printf '%s\t%s\n' "$old" "$path" >> "$log" && chmod "$mode" "$path" && now="$(stat -c %a "$path")" && [ "$now" = "$mode" ]; then
          echo "  ${C_GRN}done and checked: now $now${C_RST}"; record chmod "$path" "$old" "$now" done
        else echo "  ${C_RED}could not change it${C_RST}"; record chmod "$path" "$old" "$(stat -c %a "$path")" failed; fi ;;
      q|Q) break ;;
    esac
  done 3< <(cat "$HOST_DIR"/fixes-*.tsv 2>/dev/null | sort -u)
  [ "$n" -gt 0 ] || printf '\nNothing it can change right now (run a complete check first if you have not).\n'
  printf '\n%sYou need to do these yourself:%s\n' "$C_BLD" "$C_RST"
  sq "SELECT upper(severity)||'  '||title||char(10)||'      '||substr(detail, instr(detail,'Fix: ')+5) FROM findings
      WHERE hostkey='$(esql "$HOSTKEY")' AND ignored=0 AND status IN ('new','known','reopened') AND severity IN ('critical','high','medium') AND instr(detail,'Fix: ')>0
      ORDER BY CASE severity WHEN 'critical' THEN 1 WHEN 'high' THEN 2 ELSE 3 END, module, id;" | sed 's/^/  /'
  printf '\n%sA replaced key cannot be undone: create the new key first, change it everywhere it is used, then revoke the old one.\nUndo changes: supercheck undo   What was changed: supercheck actions   Then scan again to see the result.%s\n' "$C_DIM" "$C_RST"
}

undo_fixes() {
  local log="$HOST_DIR/undo.tsv" old path id left="$R/tmp/undo.left" keep now
  [ -s "$log" ] || { echo "Nothing to undo on this PC."; return 0; }
  : > "$left"
  # Newest first, so the oldest permission wins when a file was changed twice.
  while IFS=$'\t' read -r old path <&3; do
    keep=1
    case "$old" in
      action) id="${path#action:}"; if action "$id" undo && now="$(action "$id" state || true)"; then echo "  undone: $id, now $now"; record "undo $id" "$id" "" "$now" done; keep=0; fi ;;
      *) if [ ! -e "$path" ] || [ -L "$path" ]; then keep=0; elif chmod "$old" "$path"; then echo "  $old  $path"; record "undo chmod" "$path" "" "$old" done; keep=0; fi ;;
    esac
    if [ "$keep" = 1 ]; then echo "  ${C_RED}not undone: $path${C_RST}"; printf '%s\t%s\n' "$old" "$path" >> "$left"; fi
  done 3< <(tac "$log")
  # What failed stays on the list
  tac "$left" > "$log"; rm -f "$left"
}

print_actions() {
  echo "${C_BLD}Changes made on this PC${C_RST}"
  "$SQLITE" -header -column "$DB" "SELECT substr(at,1,16) AS utc, action, target, before, after, result FROM actions WHERE hostkey='$HOSTKEY' ORDER BY id;" | grep . || echo "  none"
}
