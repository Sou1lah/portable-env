#!/usr/bin/env bash
# Secret search shared by the secrets and agents modules. Only the type, file and line of a match
# are ever written down, never the secret or the text around it.

LEAKS="$SC_RUNTIME/tmp/sc_leaks_$$.tsv"
LEAK_TEMPLATE="$SC_RUNTIME/tmp/sc_leaks_$$.tmpl"
# The fingerprint only tells whether two places hold the same key. Its salt is new for every scan and
# is never stored, so the fingerprint is useless afterwards. The key itself is never written.
printf '{{range .}}{{.RuleID}}\t{{.File}}\t{{.StartLine}}\t{{printf "%s%%s" .Secret | sha256sum | trunc 20}}\n{{end}}' "$(head -c 24 /dev/urandom | sha256sum | cut -c1-48)" > "$LEAK_TEMPLATE"
SAME="$SC_RUNTIME/tmp/sc_same_$$.tsv"
trap 'rm -f "$LEAKS" "$LEAKS".* "$LEAK_TEMPLATE" "$SAME" "${MAP:-$SAME}"' EXIT

# leak_scan strict|full dir|git PATH, or: leak_scan strict|full db FILE...   Adds to $LEAKS.
leak_scan() {
  local rules="$SC_RUNTIME/security/leaks.toml" kind="$2" rc=0 opts part="$LEAKS.part"
  [ "$1" != strict ] || rules="$SC_RUNTIME/security/leaks-strict.toml"
  shift 2
  opts=(-c "$rules" --max-decode-depth 0 --ignore-gitleaks-allow -i /dev/null --no-banner -l error
    --max-target-megabytes "${LEAK_MAX_MB:-50}" --exit-code 0 -f template --report-template "$LEAK_TEMPLATE" -r "$part")
  rm -f "$part"
  if [ "$kind" = db ]; then
    # immutable: read the file without creating or touching anything next to it.
    # shellcheck disable=SC2016
    # .dump writes each row on one line, so the rows can be dealt out to four searches at once.
    PART="$part" RULES="$rules" TEMPLATE="$LEAK_TEMPLATE" SHELL=/bin/sh sc_timeout 180 bash -c 'set -o pipefail
      for f in "$@"; do sqlite3 "file:$(printf %s "$f" | sed "s/%/%25/g;s/?/%3f/g;s/#/%23/g")?immutable=1" .dump 2>/dev/null; done |
        split -n r/4 --filter="gitleaks stdin -c \"\$RULES\" --max-decode-depth 0 --ignore-gitleaks-allow -i /dev/null --no-banner -l error --exit-code 0 -f template --report-template \"\$TEMPLATE\" -r \"\$PART.\$FILE\"" - ""' \
      _ "$@" >/dev/null 2>&1 || rc=$?
    cat "$part".* > "$part" 2>/dev/null
    [ ! -s "$part" ] || awk -F '\t' -v n="$#" -v f="$1" '{print $1 "\t" f (n > 1 ? " and " n - 1 " more databases" : "") "\t\t" $4}' "$part" >> "$LEAKS"
  else
    sc_timeout 180 gitleaks "$kind" "$1" "${opts[@]}" >/dev/null 2>&1 || rc=$?
    [ ! -s "$part" ] || cat "$part" >> "$LEAKS"
  fi
  rm -f "$part" "$part".*
  return "$rc"
}

# leak_report PREFIX ADVICE: one finding per type of secret in $LEAKS, then empty it.
leak_report() {
  local prefix="$1" advice="$2" rule n files file line where sev sure name
  while read -r n rule; do
    [ -n "$rule" ] || continue
    files="$(awk -F '\t' -v r="$rule" '$1 == r {print $2}' "$LEAKS" | sort -u)"
    where="$(awk -F '\t' -v r="$rule" '$1 == r && !seen[$2]++ {print $2 ($3 ? ":" $3 : "")}' "$LEAKS" | head -n 4 | sed "s#^$SC_HOME#~#" | paste -sd ' ' | cut -c1-380)"
    case "$rule" in
      generic-api-key|jwt|curl-auth-*|aws-access-token) sev=medium; sure="low, may be a lookalike" ;;
      *) sev=high; sure=high ;;
    esac
    name="stored as plain text, private to this user"
    while IFS= read -r file; do
      if sc_exposed "$file"; then [ "$sev" = high ] && sev=critical || sev=high; name="stored as plain text, and OTHER USERS of this PC can read it"; break; fi
    done < <(printf '%s\n' "$files" | head -n 100)
    sc_add "$sev" "$prefix: ${rule//-/ }" "$n matches in $(printf '%s\n' "$files" | wc -l) places, $name. Confidence: $sure. Where: $where Fix: $advice"
  done < <(cut -f1 "$LEAKS" 2>/dev/null | sort | uniq -c | sort -rn)
  if [ -s "$LEAKS" ]; then awk -F '\t' -v who="$prefix" '$4 != "" {print $4 "\t" $1 "\t" who}' "$LEAKS" | sort -u >> "$SAME"; fi
  rm -f "$LEAKS"
}

# leak_repeats: the same key found under several names (agents, code, history)
leak_repeats() {
  local rule n who
  [ -s "$SAME" ] || return 0
  while IFS=$'\t' read -r rule n who; do
    sc_add medium "Same key in several places: ${rule//-/ } ($who)" "$n different keys of this type each sit in all of these: $who. Fix: replace each key once at its provider, then give every program its own key."
  done < <(sort -u "$SAME" | awk -F '\t' '$2 !~ /^(jwt|curl-auth|generic)/ {r[$1] = $2; c[$1]++; w[$1] = w[$1] (w[$1] ? ", " : "") $3} END {for (k in c) if (c[k] > 1) print r[k] "\t" w[k]}' | sort | uniq -c | awk '{n = $1; sub(/^ *[0-9]+ /, ""); split($0, a, "\t"); print a[1] "\t" n "\t" a[2]}')
}
