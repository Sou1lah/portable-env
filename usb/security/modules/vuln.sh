#!/usr/bin/env bash
# Module: vulnerability scan. trivy walks the files once and lists the packages (SBOM);
# the list is then checked, which is far faster than walking again.
#   --online   osv.dev looks the packages up; no database needed (sends package names and versions)
#   --offline  the trivy and grype databases on the USB; nothing leaves this PC
#   (neither)  follows the session (netmode command)
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/lib.sh"

have() { command -v "$1" >/dev/null 2>&1; }

mode=""
case "${1:-}" in --online|--offline) mode="${1#--}"; shift ;; esac
[ -n "$mode" ] || mode="$(sc_netmode)"
# The tools of the other mode do not run, so their findings must not be marked fixed.
if [ "$mode" = online ]; then sc_skip "trivy"; sc_skip "grype"; else sc_skip "osv"; fi
# Same when only one folder is scanned.
if [ -n "${1:-}" ]; then sc_skip "trivy"; sc_skip "grype"; sc_skip "osv"; fi

target="${1:-$SC_RUNTIME/home/host}"
if [ ! -e "$target" ]; then
  sc_none "no such folder: $target"
fi
target_real="$(cd "$target" 2>/dev/null && pwd -P || printf '%s' "$target")"
echo "  Mode     : $mode"
echo "  Target   : $target_real (caches and media folders skipped)"

# Caches, dependencies and disk images: huge, and lockfiles already cover them.
SKIP=(node_modules .cache .local .cargo .rustup .npm .gradle .var .steam .mozilla .config go snap Android VMs Games library postgres Music Videos Pictures
  .vscode .vscode.bak .cursor .antigravity .claude .codex .copilot .pub-cache .dotnet .git)

add_tool_failure() {
  local tool="$1" rc="$2" log="$3"
  sc_skip "${tool%-scanner}" "$tool did not finish"
  if [ "$rc" -eq 124 ]; then
    sc_add "low" "$tool scan timed out" "Timed out on $target_real — rerun with a narrower path: supercheck vuln <dir>"
  else
    local why
    why="$(grep -iE -m1 'error|timeout|denied' "$log" 2>/dev/null || tail -n 2 "$log" 2>/dev/null | tr '\n' ' ')"
    sc_add "low" "$tool scan failed (exit $rc)" "$(printf '%s' "$why" | cut -c1-400)"
  fi
}

# ── package list, and trivy's own check when offline ──────────────
sbom="$SC_RUNTIME/tmp/sc_sbom_$$.cdx.json"
skip_args=()
for d in "${SKIP[@]}"; do skip_args+=(--skip-dirs "**/$d"); done
# trivy contacts its maker by default, even with --offline-scan.
skip_args+=(--skip-version-check --disable-telemetry)
count_packages() {
  local count
  count="$(grep -c '"purl"' "$sbom" 2>/dev/null || true)"
  sc_inv "sbom_package_count" "${count:-0} ($target_real)"
  echo "  packages : ${count:-0} found"
}

if ! have trivy; then
  sc_none "trivy is missing"
elif [ "$mode" = online ]; then
  log="$SC_RUNTIME/tmp/sc_trivy_$$.log"
  sc_timeout 300 trivy fs "${skip_args[@]}" --offline-scan --quiet --format cyclonedx -o "$sbom" --cache-dir "$SC_RUNTIME/cache/trivy" "$target_real" >"$log" 2>&1
  rc=$?
  if [ "$rc" -eq 0 ]; then count_packages; else add_tool_failure "trivy" "$rc" "$log"; sc_skip "osv"; echo "  packages : listing failed (exit $rc)"; fi
  rm -f "$log"
elif [ ! -f "$SC_DB_DIR/trivy/db/trivy.db" ]; then
  echo "  trivy    : no offline database (menu: Offline data)"
  sc_skip "trivy" "no offline database for trivy"
  sc_add "low" "Offline database missing" "Run: supercheck update, or use supercheck vuln --online"
else
  day="$(grep -oE '"UpdatedAt":"[0-9-]+' "$SC_DB_DIR/trivy/db/metadata.json" 2>/dev/null | cut -d'"' -f4)"
  sc_inv vulnerability_database_date "${day:-unknown}"
  echo "  database : from ${day:-unknown date}"
  if [ -n "$day" ] && [ "$(( ($(date +%s) - $(date -d "$day" +%s)) / 86400 ))" -gt 30 ]; then sc_add low "Vulnerability database is old" "From $day. Fix: supercheck update trivy"; fi
  json="$SC_RUNTIME/tmp/sc_trivy_$$.json"
  log="$SC_RUNTIME/tmp/sc_trivy_$$.log"
  sc_timeout 300 trivy fs "${skip_args[@]}" --skip-db-update --offline-scan --quiet --scanners vuln --list-all-pkgs --format json -o "$json" --cache-dir "$SC_DB_DIR/trivy" "$target_real" >"$log" 2>&1
  rc=$?
  if [ "$rc" -eq 0 ]; then
    trivy convert --quiet --format table --severity HIGH,CRITICAL "$json" >"$log" 2>/dev/null
    trivy convert --quiet --format cyclonedx -o "$sbom" "$json" 2>/dev/null
    count_packages
  fi
  rm -f "$json"
  if [ "$rc" -eq 0 ] || [ "$rc" -eq 1 ]; then
    n=0; shown=0
    while IFS= read -r line; do
      case "$line" in *CVE-*|*GHSA-*|*OSV-*) ;; *) continue ;; esac
      n=$((n + 1))
      [ "$shown" -ge 40 ] && continue
      shown=$((shown + 1))
      clean="$(printf '%s' "$line" | sed 's/[│|]/ /g; s/  */ /g; s/^ //; s/ $//')"
      cve="$(printf '%s' "$clean" | grep -Eo '(CVE|GHSA|OSV)-[A-Za-z0-9-]+' | head -n1)"
      sc_add "high" "trivy: ${cve:-vulnerability}" "$clean"
    done < <(grep -E 'CVE-|GHSA-|OSV-' "$log" 2>/dev/null | sort -u)
    if [ "$n" -gt 40 ]; then
      sc_add "medium" "trivy: additional vulnerabilities omitted" "$((n - 40)) more rows in scan of $target_real"
    fi
    sc_inv "trivy_findings_hint" "$n vulnerabilities (high/critical) in $target_real"
    echo "  trivy    : $n high/critical rows"
    rm -f "$log"
  else
    add_tool_failure "trivy" "$rc" "$log"
    echo "  trivy    : failed (exit $rc)"
  fi
fi

# ── grype ──────────────────────────────────────────────────────────
# Optional: its database is about 4 GB, so it only runs if you downloaded it.
if [ "$mode" = offline ] && have grype && [ -f "$SC_DB_DIR/grype/6/vulnerability.db" ]; then
  if [ -s "$sbom" ]; then args=("sbom:$sbom"); else args=("dir:$target_real"); fi
  log="$SC_RUNTIME/tmp/sc_grype_$$.log"
  GRYPE_DB_AUTO_UPDATE=false GRYPE_DB_VALIDATE_AGE=false GRYPE_DB_CACHE_DIR="$SC_DB_DIR/grype" sc_timeout 300 grype "${args[@]}" -o table 2>"$log.err" >"$log"
  rc=$?
  if [ "$rc" -eq 0 ]; then
    n=0; shown=0
    while IFS= read -r line; do
      case "$line" in *CVE-*|*GHSA-*) ;; *) continue ;; esac
      n=$((n + 1))
      [ "$shown" -ge 40 ] && continue
      shown=$((shown + 1))
      clean="$(printf '%s' "$line" | sed 's/  */ /g')"
      cve="$(printf '%s' "$clean" | grep -Eo '(CVE|GHSA)-[A-Za-z0-9-]+' | head -n1)"
      # trivy already reported it
      if [ -n "$cve" ] && grep -qF "trivy: $cve" "$SC_FINDINGS" 2>/dev/null; then continue; fi
      sc_add "high" "grype: ${cve:-vulnerability}" "$clean"
    done < <(grep -Ei 'CVE-|GHSA-' "$log" 2>/dev/null | grep -Ei 'critical|high' | sort -u)
    if [ "$n" -gt 40 ]; then
      sc_add "medium" "grype: additional vulnerabilities omitted" "$((n - 40)) more rows in scan of $target_real"
    fi
    sc_inv "grype_findings_hint" "$n vulnerabilities (high/critical) in $target_real"
    echo "  grype    : $n high/critical rows"
    rm -f "$log" "$log.err"
  else
    add_tool_failure "grype" "$rc" "$log.err"
    echo "  grype    : failed (exit $rc)"
  fi
fi

[ -f "$SC_DB_DIR/grype/6/vulnerability.db" ] || sc_skip "grype"

# ── osv-scanner ────────────────────────────────────────────────────
if [ "$mode" = online ] && [ -s "$sbom" ] && have osv-scanner; then
  log="$SC_RUNTIME/tmp/sc_osv_$$.log"
  sc_timeout 300 osv-scanner scan source --format table -L "$sbom" >"$log" 2>&1
  rc=$?
  # osv-scanner exits 1 when vulnerabilities are found
  if [ "$rc" -le 1 ]; then
    n=0
    while IFS= read -r line; do
      n=$((n + 1))
      clean="$(printf '%s' "$line" | sed 's/[│|]/ /g; s/  */ /g; s/^ //; s/ $//')"
      id="$(printf '%s' "$clean" | grep -Eo '(CVE|GHSA|OSV)-[A-Za-z0-9-]+' | head -n1)"
      sev="medium"
      printf '%s' "$clean" | grep -qiE 'critical|high' && sev="high"
      score="$(printf '%s' "$clean" | awk '{for(i=1;i<=NF;i++) if($i ~ /^[0-9]+(\.[0-9]+)?$/) {print $i; exit}}')"
      awk -v s="${score:-0}" 'BEGIN{exit !(s+0>=7)}' && sev="high"
      sc_add "$sev" "osv: ${id:-vulnerability}" "$clean"
    done < <(grep -E 'CVE-|GHSA-|OSV-' "$log" 2>/dev/null | grep -viE '^[[:space:]]*$' | sort -u | head -n 60)
    total="$(grep -cE 'CVE-|GHSA-|OSV-' "$log" 2>/dev/null || true)"
    if [ "${total:-0}" -gt "$n" ]; then
      sc_add "medium" "osv: additional vulnerabilities omitted" "$((total - n)) more rows in scan of $target_real"
      n="$total"
    fi
    sc_inv "osv_findings_hint" "$n vulnerabilities in lockfiles under $target_real"
    echo "  osv      : $n rows"
    rm -f "$log"
  else
    add_tool_failure "osv-scanner" "$rc" "$log"
    echo "  osv      : failed (exit $rc), it needs internet access to osv.dev"
  fi
fi

[ "$mode" = offline ] || have osv-scanner || sc_skip "osv" "osv-scanner is missing"
rm -f "$sbom"
if [ "$mode" = offline ] && [ ! -f "$SC_DB_DIR/trivy/db/trivy.db" ] && [ ! -f "$SC_DB_DIR/grype/6/vulnerability.db" ]; then exit 3; fi
exit 0
