#!/usr/bin/env bash
# Module: facts about this operating system in one SQLite database (osquery), saved per PC.
#   osdb          what this user may read
#   osdb --root   also the tables that need administrator rights, through sudo
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/lib.sh"

sc_have osqueryi || sc_none "osquery is missing"
sc_have sqlite3 || sc_none "sqlite3 is missing"

# A fixed list, so tables that hold secrets (environment, shell history, password hashes) or use the
# network are never read. KEEP THE NAMES a-z and _ only: they become file and table names.
TABLES=(system_info os_version kernel_info uptime memory_info load_average mounts block_devices usb_devices pci_devices
  processes listening_ports process_open_sockets
  users groups user_groups logged_in_users
  startup_items systemd_units crontab suid_bin kernel_modules
  rpm_packages deb_packages yum_sources apt_sources
  interface_addresses interface_details routes arp_cache dns_resolvers etc_hosts
  chrome_extensions firefox_addons vscode_extensions docker_containers selinux_settings)
ROOT_TABLES=(sudoers iptables smbios_tables memory_devices disk_encryption)
# These columns hold command lines, which often contain passwords.
DROP="'cmdline','args','command','environment','security_options','config_entrypoint'"

base="$(cd "$SC_RUNTIME/tmp" && pwd -P)" || exit 1
OUT="$(mktemp -d "$base/osdb.XXXXXXXX")" || exit 1

# Delete our own temporary folder and nothing else: a real folder of ours, directly in the session's
# tmp, with the name mktemp gave it. find does not follow links.
remove_out() {
  local name="${OUT##*/}"
  [ -n "$name" ] && [ "$OUT" = "$base/$name" ] || return 1
  [[ "$name" =~ ^osdb\.[A-Za-z0-9]{8}$ ]] || return 1
  [ -e "$OUT" ] || [ -L "$OUT" ] || return 0
  [ -d "$OUT" ] && [ ! -L "$OUT" ] && [ -O "$OUT" ] && [ "$(cd "$OUT" && pwd -P)" = "$OUT" ] || return 1
  find -P "$OUT" -xdev -depth -delete 2>/dev/null
}
clean() {
  remove_out && return
  sc_gap "temporary files could not be removed: $OUT"
  echo "  Could not remove $OUT; it goes away when the session is wiped"
}
trap clean EXIT

export OUT
OSQ=(osqueryi --json --ephemeral --disable_extensions --disable_events --disable_logging --config_path=/dev/null --logger_min_stderr=3)
mkdir "$OUT/json"
echo "  Reading ${#TABLES[@]} tables"
# One process per table, so a slow one cannot hold up the rest. A failed read never gets its final name.
printf '%s\n' "${TABLES[@]}" > "$OUT/tables"
# shellcheck disable=SC2016
SC_LABEL="osquery" SC_FEED="$OUT/feed" SC_FEED_RE='table: ' sc_timeout 180 xargs -a "$OUT/tables" -P 4 -I{} sh -c '
  t="$1"; shift
  echo "table: $t" >> "$OUT/feed"
  timeout 25 "$@" "SELECT * FROM $t" > "$OUT/$t.part" 2>/dev/null </dev/null && mv "$OUT/$t.part" "$OUT/json/$t"' _ {} "${OSQ[@]}" >/dev/null 2>&1

if [ "$(id -u)" = 0 ] || [ "${1:-}" = --root ]; then
  sudo=()
  if [ "$(id -u)" != 0 ]; then
    echo "  Administrator rights are needed to read: ${ROOT_TABLES[*]}"
    echo "  sudo asks for your password itself; it is not seen or stored here."
    sudo=(sudo --)
  fi
  for t in "${ROOT_TABLES[@]}"; do
    "${sudo[@]}" "$(command -v osqueryi)" "${OSQ[@]:1}" "SELECT * FROM $t" > "$OUT/$t.part" 2>/dev/null && mv "$OUT/$t.part" "$OUT/json/$t"
  done
  TABLES+=("${ROOT_TABLES[@]}")
else
  sc_gap "needs root: ${ROOT_TABLES[*]} (supercheck osdb --root)"
fi

NEW="$OUT/os.db"; stored=0; rows=0; failed=""
for t in "${TABLES[@]}"; do
  f="$OUT/json/$t"
  if [ ! -f "$f" ]; then failed="$failed $t"; continue; fi
  # An empty table is "[\n]"
  [ "$(stat -c %s "$f")" -gt 6 ] || continue
  sc_redact < "$f" > "$OUT/clean.json"
  cols="$(sqlite3 :memory: "SELECT group_concat('value->>''' || k || ''' AS \"' || k || '\"', ', ') FROM (SELECT DISTINCT c.key AS k FROM json_each(CAST(readfile('$OUT/clean.json') AS TEXT)) r, json_each(r.value) c WHERE c.key NOT IN ($DROP))" 2>/dev/null)"
  n="$([ -z "$cols" ] || sqlite3 "$NEW" "CREATE TABLE \"$t\" AS SELECT $cols FROM json_each(CAST(readfile('$OUT/clean.json') AS TEXT)); SELECT COUNT(*) FROM \"$t\";" 2>/dev/null)"
  if [ -z "$n" ]; then failed="$failed $t"; continue; fi
  stored=$((stored + 1)); rows=$((rows + n))
  case "$t" in processes|users|listening_ports|startup_items|rpm_packages|deb_packages) echo "  $t: $n"; sc_inv "$t" "$n" ;; esac
done
[ -z "$failed" ] || sc_gap "osquery could not read:$failed"
[ "$stored" -gt 0 ] || { echo "  osquery could not read anything on this PC"; exit 1; }
sqlite3 "$NEW" "CREATE TABLE snapshot AS SELECT datetime('now') AS taken_at_utc, $stored AS tables, $rows AS row_count;" || exit 1
sc_inv os_database "$stored tables, $rows rows, $(du -h "$NEW" | cut -f1)"
echo "  Stored: $stored tables, $rows rows. Look inside: supercheck sql"
mv -f "$NEW" "$SC_PRIVATE/hostdb/hosts/$SC_HOSTKEY/os.db"
