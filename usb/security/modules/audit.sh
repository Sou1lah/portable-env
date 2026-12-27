#!/usr/bin/env bash
# Module: host security audit (baseline checks + Lynis if present)
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/lib.sh"

have() { command -v "$1" >/dev/null 2>&1; }

# ── Firewall ───────────────────────────────────────────────────────
fw="none"
if have firewall-cmd && sc_timeout 5 firewall-cmd --state 2>/dev/null | grep -q running; then fw="firewalld"
elif have ufw && sc_timeout 5 ufw status 2>/dev/null | grep -qi "Status: active"; then fw="ufw"
elif have nft && sc_timeout 5 nft list ruleset 2>/dev/null | grep -q .; then fw="nftables"
elif have systemctl; then
  for s in firewalld ufw nftables iptables; do
    if systemctl is-active --quiet "$s" 2>/dev/null; then fw="$s"; break; fi
  done
fi
sc_inv "firewall" "$fw"
if [ "$fw" = "none" ]; then
  sc_add "medium" "No active firewall detected" "Checked firewalld, ufw, nftables, iptables — none active or readable without root. Fix: the protection center can turn on firewalld or ufw if one is installed."
  sc_action firewall-on
else
  sc_add "info" "Firewall active: $fw" "Detected via service/tool status."
fi

# ── Mandatory access control ───────────────────────────────────────
mac="unknown"
if have getenforce; then mac="$(getenforce 2>/dev/null || echo unknown)"
elif have aa-status; then
  if aa-status --enabled 2>/dev/null; then mac="apparmor-enabled"; else mac="apparmor-disabled"; fi
fi
sc_inv "mac" "$mac"
case "$mac" in
  Enforcing) sc_add "info" "SELinux enforcing" "Mandatory access control active." ;;
  Permissive) sc_add "low" "SELinux is permissive" "SELinux is installed but not enforcing." ;;
  apparmor-enabled) sc_add "info" "AppArmor enabled" "Mandatory access control active." ;;
  apparmor-disabled) sc_add "low" "AppArmor disabled" "AppArmor is present but not enabled." ;;
  Disabled) sc_add "low" "SELinux disabled" "No mandatory access control active." ;;
esac

# ── SSH daemon config ─────────────────────────────────────────────
sshcfg=""
for f in /etc/ssh/sshd_config /etc/ssh/sshd_config.d/*.conf; do [ -r "$f" ] && sshcfg="$sshcfg $f"; done
if [ -n "$sshcfg" ]; then
  root_login="$(cat $sshcfg 2>/dev/null | awk 'tolower($1)=="permitrootlogin" {print tolower($2)}' | tail -n1)"
  pass_auth="$(cat $sshcfg 2>/dev/null | awk 'tolower($1)=="passwordauthentication" {print tolower($2)}' | tail -n1)"
  sc_inv "ssh_permit_root_login" "${root_login:-default(prohibit-password)}"
  sc_inv "ssh_password_authentication" "${pass_auth:-default(yes)}"
  case "$root_login" in
    yes) sc_add "high" "SSH permits root login" "PermitRootLogin yes in sshd config." ;;
  esac
  case "$pass_auth" in
    yes|default*) sc_add "medium" "SSH password authentication enabled" "PasswordAuthentication=${pass_auth:-default} — prefer key-only auth." ;;
  esac
else
  sc_inv "ssh_daemon" "not installed / no readable config"
fi

# ── Extra UID 0 accounts ──────────────────────────────────────────
extra_roots=""
if [ -r /etc/passwd ]; then
  extra_roots="$(awk -F: '$3==0 && $1!="root" {printf "%s ", $1}' /etc/passwd)"
  [ -n "$extra_roots" ] && sc_add "high" "Non-root account with UID 0" "Accounts: $extra_roots"
fi

# ── Passwordless sudo ─────────────────────────────────────────────
nopass=""
for f in /etc/sudoers /etc/sudoers.d/*; do
  [ -r "$f" ] || continue
  grep -q 'NOPASSWD' "$f" 2>/dev/null && nopass="$nopass $f"
done
if [ -n "$nopass" ]; then
  sc_add "medium" "Passwordless sudo entries found" "NOPASSWD in:$nopass"
  sc_inv "sudo_nopasswd_files" "$nopass"
else
  sc_inv "sudo_nopasswd_files" "none-readable"
fi

if [ "$(id -u)" != 0 ]; then
  [ -r /etc/sudoers ] || sc_gap "needs root: the sudo rules"
  if [ -e /etc/ssh/sshd_config ] && [ ! -r /etc/ssh/sshd_config ]; then sc_gap "needs root: the SSH server settings"; fi
  sc_gap "needs root: some Lynis tests"
fi

# ── World-writable files in /etc and /tmp sticky bit ──────────────
ww="$(sc_timeout 15 find /etc -xdev -type f -perm -0002 2>/dev/null | head -n 20 || true)"
if [ -n "$ww" ]; then
  sc_add "medium" "World-writable files in /etc" "$(printf '%s' "$ww" | tr '\n' ' ' | cut -c1-400)"
else
  sc_inv "etc_world_writable" "none"
fi
if [ -d /tmp ]; then
  tmp_perm="$(stat -c '%a' /tmp 2>/dev/null || stat -f '%Lp' /tmp 2>/dev/null)"
  sc_inv "tmp_permissions" "${tmp_perm:-unknown}"
  case "$tmp_perm" in
    1777|1770|1771) ;;
    *) [ -n "$tmp_perm" ] && sc_add "medium" "/tmp lacks sticky bit" "/tmp permissions: $tmp_perm (expected 1777)." ;;
  esac
fi

# ── Automatic updates status (informational) ──────────────────────
if have systemctl; then
  if systemctl is-enabled --quiet dnf-automatic.timer 2>/dev/null || systemctl is-enabled --quiet unattended-upgrades 2>/dev/null; then
    sc_inv "auto_updates" "enabled"
  else
    sc_inv "auto_updates" "not detected"
  fi
fi

# ── Disk, login and screen lock ───────────────────────────────────
enc="$(sc_disk_encrypted)"
sc_inv disk_encrypted "$enc"
[ "$enc" != no ] || sc_add medium "Disk is not encrypted" "Anyone who takes the disk can read your files. Fix: back up, then reinstall with disk encryption (LUKS) or move private files to an encrypted folder."
auto="$(grep -hsE '^[[:space:]]*(AutomaticLogin|User|autologin-user)[[:space:]]*=[[:space:]]*[^[:space:]]' /etc/gdm*/custom.conf /etc/sddm.conf /etc/sddm.conf.d/*.conf /etc/lightdm/lightdm.conf 2>/dev/null | head -n 1)"
[ -z "$auto" ] || sc_add medium "Automatic login is on" "The PC opens without a password. Fix: turn it off in the user settings."
case "${XDG_CURRENT_DESKTOP:-}" in *GNOME*)
  # The session has its own HOME and config folders, so point gsettings at the real ones.
  lock="$(env -u XDG_CONFIG_HOME -u XDG_DATA_HOME -u XDG_CACHE_HOME HOME="$SC_HOME" XDG_RUNTIME_DIR="/run/user/$(id -u)" gsettings get org.gnome.desktop.screensaver lock-enabled 2>/dev/null)"
  sc_inv screen_lock "${lock:-unknown}"
  [ "$lock" != false ] || sc_add medium "Screen lock is off" "Anyone who walks up to this PC can use it. Fix: Settings, Privacy, Screen Lock. The protection center can turn it on."; [ "$lock" != false ] || sc_action screen-lock-on
esac

# ── Lynis, if bundled ─────────────────────────────────────────────
LYNIS=""
for c in "$SC_RUNTIME/security/lynis/lynis" "$SC_RUNTIME/bin/lynis" "$(command -v lynis 2>/dev/null || true)"; do
  [ -n "$c" ] && [ -e "$c" ] && { LYNIS="$c"; break; }
done
if [ -n "$LYNIS" ]; then
  llog="$SC_RUNTIME/tmp/lynis_$$.log"
  lout="$SC_RUNTIME/tmp/lynis_$$.out"
  ldir="$(cd "$(dirname "$LYNIS")" && pwd)"
  lbase="$(basename "$LYNIS")"
  ldat="$SC_RUNTIME/tmp/lynis_$$.dat"
  # No plugins: one verifies the whole system journal, which alone can take minutes.
  # Its own report file must be set, otherwise lynis leaves one in /tmp on this PC.
  # Never look up new lynis versions; offline, also leave out the tests that use the network.
  case "$ldir" in "$SC_RUNTIME"/*)
    {
      echo "skip-upgrade-test=yes"
      if [ "$(sc_netmode)" = offline ]; then
        grep -rhoE 'test-no [A-Z]+-[0-9]+ .*--network YES' "$ldir/include" | awk '{print "skip-test=" $2}' | sort -u
        echo "skip-test=PKGS-7352"
      fi
    } > "$ldir/custom.prf" ;;
  esac
  lrc=0
  ( cd "$ldir" && HOME="$SC_RUNTIME/home" TMPDIR="$SC_RUNTIME/tmp" SC_FEED="$llog" SC_FEED_RE='Performing test ID ' sc_timeout 300 sh "./$lbase" audit system --quick --quiet --no-colors --skip-plugins --logfile "$llog" --report-file "$ldat" ) >"$lout" 2>/dev/null || lrc=$?
  if [ "$lrc" -eq 124 ]; then
    sc_skip "Lynis"
    sc_add "low" "Audit stopped early" "Lynis did not finish in 300s, so the list below is incomplete."
  fi
  if [ -s "$llog" ]; then
    hidx="$(grep -Eo 'Hardening index[^0-9]*[0-9]+' "$lout" "$llog" 2>/dev/null | grep -Eo '[0-9]+$' | tail -n1)"
    [ -n "$hidx" ] && sc_inv "lynis_hardening_index" "$hidx"
    nwarn=0; nshown=0
    # warnings first (right after the timestamp: the log also quotes other programs' text)
    while IFS= read -r w; do
      [ -n "$w" ] || continue
      nwarn=$((nwarn + 1))
      [ "$nshown" -ge 22 ] && continue
      nshown=$((nshown + 1))
      sev="medium"
      printf '%s' "$w" | grep -qiE 'vulnerab|compromis|outdated|end.of.life|no longer supported' && sev="high"
      sc_add "$sev" "Lynis: $(printf '%s' "$w" | cut -c1-110)" "$(printf '%s' "$w" | cut -c1-500)"
    done < <(grep -E '^[0-9-]+ [0-9:]+ Warning: ' "$llog" 2>/dev/null | sed 's/^.*Warning: //' | sed 's/ \[test:/ [test:/' | sort -u)
    # suggestions (a few, low)
    nshown=0
    while IFS= read -r w; do
      [ -n "$w" ] || continue
      nshown=$((nshown + 1))
      [ "$nshown" -gt 8 ] && break
      sc_add "low" "Lynis suggestion: $(printf '%s' "$w" | cut -c1-100)" "$(printf '%s' "$w" | cut -c1-500)"
    done < <(grep -E '^[0-9-]+ [0-9:]+ Suggestion: ' "$llog" 2>/dev/null | sed 's/^.*Suggestion: //' | sort -u)
    echo "  Lynis    : hardening index ${hidx:-?}, warnings ${nwarn}"
    rm -f "$llog" "$lout" "$ldat"
    sc_inv "lynis_ran" "partial/full log $(date -u +%FT%TZ)"
  else
    sc_skip "Lynis" "Lynis produced no results"
    sc_add "low" "Lynis produced no log" "Bundled lynis did not complete (needs a writable log path / root for full audit)."
    rm -f "$lout"
  fi
else
  sc_skip "Lynis" "Lynis is missing"
  sc_add "low" "Lynis not available" "Bundled lynis script missing — baseline checks only."
fi

printf '  Firewall : %s\n' "$fw"
printf '  MAC      : %s\n' "$mac"
